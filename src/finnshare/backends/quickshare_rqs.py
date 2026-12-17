"""Quick Share alternative backend driven by open-quickshare's rqs_lib.

The Rust protocol core runs in its own process (``finnshare-rqs-bridge``),
never in the daemon: it speaks JSON lines on stdin/stdout. This keeps the
proven baseline backend untouched as the default; enabling ``engine = "rqs"``
(or ``"auto"`` when the bridge binary is installed) selects this adapter.

Everything here is experimental until real-device tests (Pixel/Xiaomi/
Samsung/Windows 11) show at least the same reliability as the baseline.
"""

from __future__ import annotations

import asyncio
import json
import logging
import os
import secrets
import shutil
from pathlib import Path

from finnshare.config import Config
from finnshare.core import (Backend, BackendCapabilities, Device, EventHandler,
                            IncomingOffer, OfferFile, OfferHandler, TransferError,
                            _noop_event, collect_files)

log = logging.getLogger(__name__)


def bridge_path() -> str | None:
    """Locate the separately built rqs bridge binary."""
    env = os.environ.get("FINNSHARE_RQS_BRIDGE")
    if env and Path(env).is_file() and os.access(env, os.X_OK):
        return env
    local = Path.home() / ".local/lib/finnshare/rqs-bridge/finnshare-rqs-bridge"
    if local.is_file() and os.access(local, os.X_OK):
        return str(local)
    found = shutil.which("finnshare-rqs-bridge")
    if found:
        return found
    repo = Path(__file__).resolve().parents[3] / "build" / "rqs" / "finnshare-rqs-bridge"
    if repo.is_file() and os.access(repo, os.X_OK):
        return str(repo)
    return None


class QuickShareRqsBackend(Backend):
    name = "quickshare"
    engine = "rqs"
    partial_accept = "none"

    CAPABILITIES = BackendCapabilities(
        protocol="quickshare",
        can_discover=True, can_send_files=True, can_receive_files=True,
        transports=["LAN", "BLE", "WIFI_DIRECT"],
        requires_same_lan=False,
        stability="experimental",
        limitations=[
            "Uses open-quickshare rqs_lib in a separate process (experimental).",
            "BLE / Wi-Fi Direct / Hotspot paths are not yet verified on real devices.",
            "All-or-nothing consent; no partial file selection.",
            "Text/QR sending stays on the baseline engine.",
            "Baseline backend remains the fallback (quickshare.engine = baseline/auto).",
        ],
    )

    def __init__(self, config: Config):
        self.config = config
        self.qs = config.quickshare
        self.port = self.qs.port
        self._proc: asyncio.subprocess.Process | None = None
        self._reader: asyncio.Task | None = None
        self._stderr_task: asyncio.Task | None = None
        self._stderr: list[str] = []
        self._ready: asyncio.Future | None = None
        self._write_lock = asyncio.Lock()
        self._devices: dict[str, Device] = {}
        self._jobs: dict[str, asyncio.Future] = {}
        self._job_handlers: dict[str, EventHandler] = {}
        self._on_offer: OfferHandler | None = None
        self._on_event: EventHandler = _noop_event
        self._offer_tasks: set[asyncio.Task] = set()
        self._started = False

    # -- bridge process ---------------------------------------------------

    async def _spawn(self, visible: bool) -> None:
        bridge = bridge_path()
        if not bridge:
            raise TransferError(
                "rqs bridge is not installed: run tools/build-rqs-bridge.sh or set "
                "FINNSHARE_RQS_BRIDGE; keep [quickshare] engine = \"baseline\" as fallback")
        argv = [bridge, "serve", "--name", self.config.alias,
                "--port", str(self.qs.port or 0),
                "--dir", str(self.config.download_dir)]
        if not self.qs.ble:
            argv.append("--no-ble")
        if not visible:
            argv.append("--invisible")
        self.config.download_dir.mkdir(parents=True, exist_ok=True)
        try:
            self._proc = await asyncio.create_subprocess_exec(
                *argv, stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE, limit=4 * 1024 * 1024)
        except OSError as e:
            raise TransferError(f"cannot start rqs bridge: {e}") from e
        self._stderr = []
        self._ready = asyncio.get_running_loop().create_future()
        self._reader = asyncio.ensure_future(self._read_loop())
        self._stderr_task = asyncio.ensure_future(self._read_stderr())
        try:
            await asyncio.wait_for(asyncio.shield(self._ready), 15)
        except TimeoutError as e:
            await self.stop()
            raise TransferError("rqs bridge did not answer in time") from e
        except TransferError:
            await self.stop()
            raise
        self._started = True

    async def _read_stderr(self) -> None:
        proc = self._proc
        if proc is None or proc.stderr is None:
            return
        while line := await proc.stderr.readline():
            self._stderr.append(line.decode(errors="replace").rstrip())
            del self._stderr[:-20]

    async def _send_cmd(self, obj: dict) -> None:
        proc = self._proc
        if proc is None or proc.stdin is None or proc.returncode is not None:
            raise TransferError("rqs bridge is not running")
        data = (json.dumps(obj, ensure_ascii=False) + "\n").encode()
        async with self._write_lock:
            proc.stdin.write(data)
            await proc.stdin.drain()

    async def _read_loop(self) -> None:
        proc = self._proc
        if proc is None or proc.stdout is None:
            return
        while line := await proc.stdout.readline():
            try:
                data = json.loads(line.decode(errors="replace"))
            except ValueError:
                continue
            if not isinstance(data, dict):
                continue
            try:
                await self._dispatch(data)
            except Exception as e:   # never kill the reader on one bad event
                log.debug("rqs bridge event error: %s", e)
        if self._ready is not None and not self._ready.done():
            detail = self._stderr[-1] if self._stderr else "bridge exited"
            self._ready.set_exception(TransferError(f"rqs bridge stopped: {detail}"))

    async def _dispatch(self, data: dict) -> None:
        kind = data.get("type")
        if kind == "ready":
            if data.get("port"):
                self.port = int(data["port"])
            if self._ready is not None and not self._ready.done():
                self._ready.set_result(self.port)
        elif kind == "device":
            d = data.get("device") or {}
            dev = Device(
                protocol="quickshare", id=str(d.get("id", "")),
                name=str(d.get("name") or f"hidden device {d.get('id')}"),
                address=str(d.get("address") or ""), port=int(d.get("port") or 0),
                device_type=d.get("device_type"),
                extra={"transport": d.get("transport", "lan")})
            if dev.id and dev.address:
                self._devices[dev.id] = dev
        elif kind == "device_lost":
            self._devices.pop(str(data.get("id", "")), None)
        elif kind == "devices":
            for d in data.get("devices") or []:
                await self._dispatch({"type": "device", "device": d})
        elif kind == "offer":
            task = asyncio.ensure_future(self._handle_offer(data))
            self._offer_tasks.add(task)
            task.add_done_callback(self._offer_tasks.discard)
        elif kind == "event":
            name = str(data.get("event") or "")
            job = data.get("job")
            details = {k: v for k, v in data.items()
                       if k not in ("type", "event", "job")}
            try:
                if job:
                    handler = self._job_handlers.get(str(job))
                    if handler is not None:
                        handler(name, details)
                else:
                    self._on_event(name, details)
            except Exception as e:
                log.debug("rqs event handler failed: %s", e)
            fut = self._jobs.get(str(job)) if job else None
            if fut is not None and not fut.done():
                if name in ("done", "session_done"):
                    fut.set_result(True)
                elif name in ("failed", "cancelled", "rejected"):
                    fut.set_exception(TransferError(
                        str(details.get("error") or name)))

    async def _handle_offer(self, data: dict) -> None:
        offer_id = str(data.get("id", ""))
        raw_files = data.get("files") or []
        total = int(data.get("total_size") or 0)
        if raw_files:
            names = [str(x) for x in raw_files]
            if len(names) == 1:
                files = [OfferFile(id="0", name=names[0], size=total)]
            else:
                files = [OfferFile(id=str(i), name=n, size=0, size_known=False)
                         for i, n in enumerate(names)]
            offer = IncomingOffer("quickshare", str(data.get("from") or "Quick Share peer"),
                                  str(data.get("address") or ""), files,
                                  total_size_hint=total or None)
        else:
            text = str(data.get("text") or data.get("preview") or "")
            offer = IncomingOffer(
                "quickshare", str(data.get("from") or "Quick Share peer"),
                str(data.get("address") or ""),
                [OfferFile(id="0", name="Text", size=0, size_known=False, text=text)],
                total_size_hint=total or None)
        accepted = False
        if self._on_offer is not None:
            try:
                chosen = await self._on_offer(offer)
                accepted = bool(chosen)
            except Exception as e:
                log.warning("rqs offer handler failed: %s", e)
                accepted = False
        try:
            await self._send_cmd({"cmd": "accept", "id": offer_id, "accept": accepted})
        except TransferError:
            pass

    # -- Backend interface ------------------------------------------------

    async def start(self, on_offer: OfferHandler | None = None,
                    on_event: EventHandler = _noop_event) -> None:
        self._on_offer = on_offer
        self._on_event = on_event
        if self._proc is not None and self._proc.returncode is None:
            return
        await self._spawn(visible=True)

    async def stop(self) -> None:
        proc, self._proc = self._proc, None
        if proc is not None and proc.returncode is None:
            try:
                if proc.stdin is not None:
                    proc.stdin.write(b'{"cmd":"stop"}\n')
                    await proc.stdin.drain()
            except (OSError, ConnectionError):
                pass
            try:
                await asyncio.wait_for(proc.wait(), 5)
            except TimeoutError:
                proc.terminate()
                try:
                    await asyncio.wait_for(proc.wait(), 5)
                except TimeoutError:
                    proc.kill()
                    await proc.wait()
        for task in (self._reader, self._stderr_task):
            if task is not None:
                task.cancel()
        for task in list(self._offer_tasks):
            task.cancel()
        await asyncio.gather(*(t for t in [self._reader, self._stderr_task,
                                           *self._offer_tasks] if t),
                             return_exceptions=True)
        self._reader = self._stderr_task = None
        self._started = False
        for fut in self._jobs.values():
            if not fut.done():
                fut.set_exception(TransferError("rqs bridge stopped"))
        self._jobs.clear()
        self._job_handlers.clear()

    async def discover(self, timeout: float = 4.0) -> list[Device]:
        temporary = self._proc is None or self._proc.returncode is not None
        if temporary:
            await self._spawn(visible=False)
        try:
            await self._send_cmd({"cmd": "discover", "timeout": timeout})
            await asyncio.sleep(max(0.1, timeout))
            return sorted(self._devices.values(), key=lambda d: d.name.lower())
        finally:
            if temporary:
                await self.stop()

    async def resolve(self, address: str, port: int | None) -> Device:
        port = port or 53318
        return Device(protocol="quickshare", id=f"{address}:{port}",
                      name=f"{address}:{port}", address=address, port=port)

    async def send(self, device: Device, paths: list[Path],
                   on_event: EventHandler = _noop_event, text: str | None = None) -> None:
        if text and not paths:
            raise TransferError("rqs engine cannot send text; use engine = 'baseline'")
        entries = collect_files(paths) if paths else []
        if not entries:
            raise TransferError("nothing to send")
        if self._proc is None or self._proc.returncode is not None:
            raise TransferError("rqs backend is not started")
        job = secrets.token_hex(6)
        fut: asyncio.Future = asyncio.get_running_loop().create_future()
        self._jobs[job] = fut
        self._job_handlers[job] = on_event
        try:
            await self._send_cmd({
                "cmd": "send", "id": job, "name": device.name,
                "address": device.address, "port": device.port,
                "files": [str(p) for p, _ in entries],
                "ble": device.extra.get("transport") == "ble",
            })
            await fut
        finally:
            self._jobs.pop(job, None)
            self._job_handlers.pop(job, None)

    async def send_qr(self, paths: list[Path], on_event: EventHandler = _noop_event,
                      text: str | None = None, timeout: float = 120.0) -> Device:
        raise TransferError(
            "QR sending is only implemented in the baseline Quick Share engine; "
            "set [quickshare] engine = \"baseline\"")
