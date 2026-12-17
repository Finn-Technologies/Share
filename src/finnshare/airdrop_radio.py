"""Use omdrop-owl's packaged radio helper as a separate program.

Only the explicit `airdrop run` command changes the radio. Normal daemon
startup never invokes pkexec. The upstream helper owns profiles, AWDL,
announcements, its time limit and Wi-Fi restoration.
"""

from __future__ import annotations

import asyncio
import copy
import json
import shutil
from pathlib import Path

from finnshare.airdrop_policy import (build_diagnostics, format_diagnostics,
                                      needs_channel_switch, version_supported)
from finnshare.config import Config
from finnshare.core import TransferError

HELPER = Path("/usr/lib/omdrop/omdrop-discoverable")
AWDL_SYSFS = Path("/sys/class/net/awdl0")


class OwlRadio:
    """Radio adapter: uses the omdrop-discoverable helper when present,
    otherwise drives Owly's own CLI (`owly radio up`, v0.5.0) as a separate
    process. Both paths keep Wi-Fi restoration in Owly's radio service."""

    def __init__(self):
        self.owned = False
        self._proc = None          # native `owly radio up` process

    def use_native_cli(self) -> bool:
        return not HELPER.is_file() and shutil.which("owly") is not None

    async def _call(self, *args: str, privileged: bool = False,
                    timeout: float = 5) -> tuple[int, str]:
        if not HELPER.is_file():
            raise TransferError("omdrop-owl is not installed: install the .deb first "
                                "(see docs/INSTALL-ROOT.md)")
        argv = [str(HELPER), *args]
        if privileged:
            if not shutil.which("pkexec"):
                raise TransferError("pkexec is missing; install omdrop-owl's dependencies")
            argv.insert(0, "pkexec")
        try:
            proc = await asyncio.create_subprocess_exec(
                *argv, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
        except OSError as e:
            raise TransferError(f"cannot run omdrop-owl: {e}") from e
        try:
            stdout, stderr = await asyncio.wait_for(proc.communicate(), timeout)
        except (TimeoutError, asyncio.CancelledError) as e:
            if proc.returncode is None:
                proc.kill()
            await proc.communicate()
            if isinstance(e, asyncio.CancelledError):
                raise
            raise TransferError(f"omdrop-owl {args[0]} did not answer in time") from e
        if proc.returncode not in (0, 5) or (proc.returncode == 5 and args[0] != "start"):
            detail = stderr.decode(errors="replace").strip() or stdout.decode(errors="replace").strip()
            raise TransferError(f"omdrop-owl {args[0]} failed ({proc.returncode}): {detail}")
        return proc.returncode, stdout.decode(errors="replace")

    async def _json(self, command: str) -> dict:
        _, raw = await self._call(command, "--json")
        try:
            data = json.loads(raw)
            if not isinstance(data, dict):
                raise ValueError("expected object")
        except ValueError as e:
            raise TransferError(f"invalid omdrop-owl {command} response") from e
        return data

    async def _owly_version(self) -> str | None:
        if not shutil.which("owly"):
            return None
        try:
            proc = await asyncio.create_subprocess_exec(
                "owly", "--version", stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE)
            out, _ = await asyncio.wait_for(proc.communicate(), 10)
            text = out.decode(errors="replace").strip()
            # "owly 0.5.0"
            return text.split()[-1] if text else None
        except (OSError, TimeoutError, asyncio.CancelledError):
            return None

    async def probe(self) -> dict:
        if not HELPER.is_file():
            if shutil.which("owly"):
                doctor = await self._owly_doctor()
                if doctor is not None:
                    version = await self._owly_version()
                    out = {
                        "backend": "owl",
                        "version": version,
                        "contract": doctor.get("contract"),
                        "hooks": 1,
                        "hardware": bool(doctor.get("hardware", False)),
                        "missing": doctor.get("missing") or [],
                    }
                    return out
            raise TransferError(
                "OmDrop/Owly radio backend is not installed: install the .deb "
                "(Owly v0.5.0 or newer) — see docs/INSTALL-ROOT.md")
        data = await self._json("probe")
        if data.get("backend") != "owl":
            raise TransferError("installed radio backend is not omdrop-owl")
        if not isinstance(data.get("missing"), list) or not isinstance(data.get("hardware"), bool):
            raise TransferError("invalid omdrop-owl probe response")
        return data

    async def status(self) -> dict:
        if not HELPER.is_file() and self._proc is not None:
            alive = self._proc.returncode is None and AWDL_SYSFS.exists()
            return {"visible": bool(alive)}
        if not HELPER.is_file():
            return {"visible": False}
        data = await self._json("status")
        if not isinstance(data.get("visible"), bool):
            raise TransferError("invalid omdrop-owl status response")
        return data

    async def _owly_doctor(self) -> dict | None:
        """`owly doctor --json` (read-only, no root); None when unavailable."""
        if not shutil.which("owly"):
            return None
        try:
            proc = await asyncio.create_subprocess_exec(
                "owly", "doctor", "--json",
                stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
            stdout, _ = await asyncio.wait_for(proc.communicate(), 10)
            if proc.returncode not in (0, 1):
                return None
            data = json.loads(stdout.decode(errors="replace"))
            return data if isinstance(data, dict) else None
        except (OSError, TimeoutError, ValueError, asyncio.CancelledError):
            return None

    async def diagnose(self) -> dict:
        """Combine probe and `owly doctor --json`; never changes the radio."""
        probe = None
        error = None
        if HELPER.is_file():
            try:
                probe = await self.probe()
            except TransferError as e:
                error = e
        doctor = await self._owly_doctor()
        if probe is None and doctor is None:
            if error is not None:
                raise error
            if not HELPER.is_file():
                raise TransferError(
                    "Owly is not installed: install Owly (v0.5.0 or newer, see "
                    "docs/INSTALL-ROOT.md) or the omdrop compatibility package")
            raise TransferError("no Owly diagnostics available")
        return build_diagnostics(probe, doctor)

    async def _start_native(self, seconds: int) -> None:
        proc = await asyncio.create_subprocess_exec(
            "owly", "radio", "up", "--for", str(seconds),
            stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
        self._proc = proc
        # Wait until awdl0 exists or the process reports a failure.
        loop = asyncio.get_running_loop()
        deadline = loop.time() + 120
        while loop.time() < deadline:
            if proc.returncode is not None:
                out, err = await proc.communicate()
                detail = (err or out).decode(errors="replace").strip()
                self._proc = None
                raise TransferError(f"owly radio up failed ({proc.returncode}): "
                                    + (detail or "no detail"))
            if AWDL_SYSFS.exists():
                self.owned = True
                return
            await asyncio.sleep(0.5)
        proc.terminate()
        try:
            await asyncio.wait_for(proc.wait(), 10)
        except TimeoutError:
            proc.kill()
        self._proc = None
        raise TransferError("owly radio up did not bring awdl0 up in time")

    async def _stop_native(self) -> None:
        proc, self._proc = self._proc, None
        if proc is None or proc.returncode is not None:
            self.owned = False
            return
        proc.terminate()
        try:
            await asyncio.wait_for(proc.wait(), 15)
        except TimeoutError:
            proc.kill()
            await proc.wait()
        self.owned = False

    async def start(self, seconds: int) -> None:
        if not 60 <= seconds <= 3600:
            raise TransferError("AirDrop window must be 1..60 minutes")
        probe = await self.probe()
        if probe.get("version") and not version_supported(probe.get("version")):
            raise TransferError(
                f"Owly {probe['version']} is older than the required v0.5.0; "
                "update the AirDrop backend")
        if probe["missing"] or not probe["hardware"]:
            reasons = [str(item.get("say", item)) for item in probe["missing"]]
            raise TransferError("; ".join(reasons) or "no supported AirDrop radio")
        if (await self.status())["visible"]:
            raise TransferError("AirDrop radio is already in use; stop the existing session first")
        if not HELPER.is_file():
            await self._start_native(seconds)
            return
        # On failure the upstream helper rolls back partial setup. Its own
        # finite supervisor window also survives a crash of finnshare.
        code, _ = await self._call("start", str(seconds), privileged=True, timeout=120)
        if code == 5:
            # Another process won the start race; do not tear its session down.
            raise TransferError("AirDrop radio was started by another process")
        self.owned = True

    async def stop(self) -> None:
        if not HELPER.is_file():
            await self._stop_native()
            return
        if self.owned:
            await self._call("stop", privileged=True, timeout=90)
            self.owned = False


def session_config(config: Config) -> Config:
    cfg = copy.deepcopy(config)
    # These must agree with omdrop-discoverable's raw mDNS announcer.
    cfg.airdrop.enabled = True
    cfg.airdrop.interface = "awdl0"
    cfg.airdrop.bind = ""
    cfg.airdrop.port = 8771
    cfg.airdrop.service_id = "mac"
    cfg.airdrop.mdns = False
    cfg.airdrop.mdns_addresses = []
    return cfg


async def _watch(radio: OwlRadio, stop: asyncio.Event, seconds: int) -> None:
    deadline = asyncio.get_running_loop().time() + seconds
    while not stop.is_set():
        try:
            await asyncio.wait_for(stop.wait(), timeout=2)
            return
        except TimeoutError:
            pass
        if asyncio.get_running_loop().time() >= deadline or not (await radio.status())["visible"]:
            stop.set()


async def run_session(config: Config, minutes: int, open_ui: bool = False,
                      wifi=None) -> None:
    """`wifi`: a wifi_channel.WifiPin that moves the station to an AirDrop
    channel of the same network first and back afterwards. Only when the user
    asked for it (`--switch-channel`); None leaves the Wi-Fi alone."""
    from finnshare import daemon

    # Check BEFORE starting the radio. An existing daemon owns the API and
    # receiver ports; silently falling back would leave AirDrop unserved.
    try:
        daemon._check_not_running(daemon.socket_path(config))
    except daemon.AlreadyRunning as e:
        raise TransferError(f"{e}; stop finnshared before `finnshare airdrop run`") from e
    radio = OwlRadio()
    stop = asyncio.Event()
    started = asyncio.get_running_loop().create_future()
    tasks = []
    server = None
    try:
        if wifi is not None:
            note = await wifi.prepare(minutes)
            if note:
                print(note, flush=True)
        print("Starting omdrop-owl; Wi-Fi may reconnect. Keep this terminal open.", flush=True)
        await radio.start(minutes * 60)
        cfg = session_config(config)
        if radio.use_native_cli():
            # Without omdrop-discoverable's supervisor nobody else announces:
            # our own AirDrop backend does the mDNS announcements on awdl0.
            cfg = copy.deepcopy(cfg)
            cfg.airdrop.mdns = True
            cfg.airdrop.mdns_addresses = []
        # Construct the daemon only now: awdl0's MAC is our service identity.
        server = asyncio.create_task(daemon.run(cfg, stop=stop, started=started))
        tasks.append(server)
        done, _ = await asyncio.wait([server, started], return_when=asyncio.FIRST_COMPLETED)
        if server in done:
            await server
            raise TransferError("AirDrop receiver stopped before startup")
        # daemon.run tolerates individual backend errors. Verify that AirDrop
        # actually made it, rather than showing a working LocalSend-only UI.
        from finnshare.daemon.client import DaemonClient
        async with DaemonClient(daemon.socket_path(cfg)) as client:
            status = await client.get("/api/status")
        if "airdrop" not in status["protocols"]:
            raise TransferError("AirDrop receiver failed to start; see the daemon log")
        url = started.result()
        print(f"AirDrop ready for {minutes} min. Web UI: {url}", flush=True)
        if open_ui:
            daemon.open_ui(url)
        watcher = asyncio.create_task(_watch(radio, stop, minutes * 60))
        tasks.append(watcher)
        done, _ = await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
        for task in done:
            await task
    finally:
        stop.set()
        for task in tasks:
            if task is not server:
                task.cancel()
        # Let daemon.run finish its own shutdown. Cancelling it after the
        # stop event fired can interrupt its finally block and leak sockets.
        await asyncio.gather(*tasks, return_exceptions=True)
        started.cancel()
        try:
            await radio.stop()
        finally:
            if wifi is not None:
                await wifi.restore()


async def command(args, cfg: Config) -> int:
    sub = args.airdrop_command
    if sub == "run":
        wifi = None
        if args.switch_channel:
            from finnshare.wifi_channel import WifiPin
            mode = None
            try:
                diag = await OwlRadio().diagnose()
                mode = diag.get("mode")
                needed = needs_channel_switch(mode)
            except TransferError as e:
                needed = True
                print(f"warning: radio diagnostics unavailable ({e}); "
                      "keeping the explicit channel-switch attempt", flush=True)
            if needed:
                wifi = WifiPin()
            else:
                print(f"Radio mode {mode or 'unknown'} needs no channel switch; "
                      "Wi-Fi is left untouched.", flush=True)
        await run_session(cfg, args.minutes, args.open, wifi)
        return 0
    radio = OwlRadio()
    if sub == "doctor":
        diag = await radio.diagnose()
        if args.json:
            print(json.dumps(diag, ensure_ascii=False, indent=2))
        else:
            print(format_diagnostics(diag))
        return 0
    probe = await radio.probe()
    status = await radio.status()
    print(json.dumps({"probe": probe, "status": status}, ensure_ascii=False, indent=2))
    return 0 if probe["hardware"] and not probe["missing"] else 1
