"""AirPlay receiver manager (iPhone/iPad/Mac -> FinnOS).

Profiles:
  * ``mirror`` – screen mirroring + audio through UxPlay (GPL-3.0)
  * ``audio``  – audio only through Shairport Sync (optional)

Both receivers claim the AirPlay service ports, so the manager runs at most
one profile at a time and gives it an explicit service name derived from the
FinnShare alias. Nothing starts automatically; only an explicit user command
(or UI click) starts/stop a receiver, and incoming playback is never recorded
without consent. External programs run as separate processes.
"""

from __future__ import annotations

import json
import os
import shutil
import signal
import subprocess
import time
from pathlib import Path

from finnshare.config import Config
from finnshare.core import BackendCapabilities, TransferError

PROFILES = ("mirror", "audio")
BINARIES = {"mirror": ("uxplay", "UxPlay"), "audio": ("shairport-sync",)}
PINS = {"mirror": "uxplay 1.73.7 (stable release pinned)",
        "audio": "shairport-sync (distribution package, pin at packaging time)"}


def airplay_receiver_capabilities() -> BackendCapabilities:
    return BackendCapabilities(
        protocol="airplay_receiver",
        can_receive_audio=True,
        can_receive_video=True,
        can_discover=False,
        transports=["AIRPLAY"],
        requires_same_lan=True,
        requires_user_pairing=True,
        stability="beta",
        limitations=[
            "Screen mirroring receiver uses UxPlay as a separate process (beta).",
            "Audio-only receiver uses Shairport Sync and cannot run at the same time "
            "as the mirroring receiver (same AirPlay service ports).",
            "UxPlay's experimental mDNS mode is not used; pin a stable release.",
            "No recording or playback starts without an explicit user action.",
        ],
    )


def _find_binary(profile: str) -> str | None:
    for name in BINARIES[profile]:
        found = shutil.which(name)
        if found:
            return found
    return None


def _state_file(config: Config) -> Path:
    return config.state_dir / "airplay-receiver" / "state.json"


def _pid_alive(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except (OSError, ValueError):
        return False
    return True


def _read_state(config: Config) -> dict | None:
    path = _state_file(config)
    try:
        data = json.loads(path.read_text())
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict) or not isinstance(data.get("pid"), int):
        return None
    if not _pid_alive(data["pid"]):
        path.unlink(missing_ok=True)
        return None
    return data


def _write_state(config: Config, data: dict) -> None:
    path = _state_file(config)
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    path.write_text(json.dumps(data))


def receiver_status(config: Config) -> dict:
    active = _read_state(config)
    engines = {}
    for profile in PROFILES:
        binary = _find_binary(profile)
        engines[profile] = {"available": binary is not None, "path": binary,
                            "pinned": PINS[profile]}
    return {
        "capabilities": airplay_receiver_capabilities().to_dict(),
        "engines": engines,
        "active": active,
        "available": any(e["available"] for e in engines.values()),
    }


def receiver_command(profile: str, binary: str, name: str) -> list[str]:
    """Fixed argv per profile; no shell, no user-supplied flags."""
    if profile == "mirror":
        return [binary, "-n", name]
    if profile == "audio":
        # Shairport Sync's --service-name sets the AirPlay receiver name.
        return [binary, "--service-name", name]
    raise TransferError(f"unknown AirPlay receiver profile: {profile}")


def service_name(config: Config, profile: str) -> str:
    label = "Bildschirm" if profile == "mirror" else "Audio"
    return f"{config.alias} – FinnShare {label}"


class ReceiverManager:
    def __init__(self, config: Config, popen=subprocess.Popen):
        self.config = config
        self.popen = popen

    def start(self, profile: str, name: str | None = None) -> dict:
        if profile not in PROFILES:
            raise TransferError(f"unknown AirPlay receiver profile: {profile}")
        active = _read_state(self.config)
        if active is not None:
            if active.get("profile") == profile:
                return active
            raise TransferError(
                f"AirPlay receiver '{active.get('profile')}' is already running; "
                "stop it first (two receivers would fight over the AirPlay ports)")
        binary = _find_binary(profile)
        if binary is None:
            hint = ("install UxPlay (e.g. your distribution's 'uxplay' package)"
                    if profile == "mirror" else
                    "install Shairport Sync (e.g. 'shairport-sync')")
            raise TransferError(f"AirPlay receiver engine missing: {hint}")
        argv = receiver_command(profile, binary, name or service_name(self.config, profile))
        log_dir = self.config.state_dir / "airplay-receiver"
        log_dir.mkdir(parents=True, exist_ok=True, mode=0o700)
        log_path = log_dir / f"{profile}.log"
        with open(log_path, "ab") as log:
            proc = self.popen(argv, stdin=subprocess.DEVNULL, stdout=log,
                              stderr=subprocess.STDOUT, start_new_session=True)
        state = {"profile": profile, "pid": proc.pid, "name": argv[-1],
                 "started": time.time(), "stability": "beta",
                 "engine": PINS[profile]}
        _write_state(self.config, state)
        return state

    def stop(self) -> bool:
        active = _read_state(self.config)
        if active is None:
            return False
        pid = active["pid"]
        try:
            os.kill(pid, signal.SIGTERM)
        except OSError:
            pass
        deadline = time.time() + 5
        while time.time() < deadline and _pid_alive(pid):
            time.sleep(0.1)
        if _pid_alive(pid):
            try:
                os.kill(pid, getattr(signal, "SIGKILL", signal.SIGTERM))
            except OSError:
                pass
        _state_file(self.config).unlink(missing_ok=True)
        return True


async def command(args, config: Config) -> int:
    sub = args.airplay_command
    if sub == "receivers":
        status = receiver_status(config)
        if args.json:
            print(json.dumps(status, ensure_ascii=False, indent=2))
        else:
            caps = status["capabilities"]
            print("AirPlay empfangen – Bildschirm + Audio (UxPlay), Audio-only (Shairport Sync)")
            print(f"Stabilität: {caps['stability']}; aktive Profile: 1 (Konfliktschutz)")
            for profile, info in status["engines"].items():
                state = "installiert" if info["available"] else "nicht installiert"
                print(f"  {profile:7s} {state:20s} {info['pinned']}")
            active = status["active"]
            print(f"  aktiv: {active['profile']} (pid {active['pid']})" if active else "  aktiv: keiner")
        return 0
    if sub == "receiver":
        action = args.receiver_command
        if action == "status":
            status = receiver_status(config)
            if args.json:
                print(json.dumps(status, ensure_ascii=False, indent=2))
            else:
                active = status["active"]
                print(f"aktiv: {active['profile']} (pid {active['pid']}, {active['name']})"
                      if active else "aktiv: keiner")
            return 0
        if action == "start":
            from finnshare.core import TransferError as TE
            try:
                state = ReceiverManager(config).start(args.profile, args.name)
            except TE as e:
                raise TE(str(e)) from e
            print(f"AirPlay-Empfänger gestartet: {state['profile']} als „{state['name']}“ "
                  f"(pid {state['pid']}, beta)")
            return 0
        if action == "stop":
            stopped = ReceiverManager(config).stop()
            print("AirPlay-Empfänger gestoppt" if stopped else "kein AirPlay-Empfänger aktiv")
            return 0
    return 2
