"""finnshared core: runs the backends, holds pending offers and send jobs,
and fans events out to API clients (web UI) and desktop notifications.

Front ends never talk to backends directly. They read `history`/`subscribe()`
for events, answer offers with `answer()` and start transfers with `send()`.
"""

from __future__ import annotations

import asyncio
import itertools
import json
import logging
import os
import secrets
import re
import shutil
import socket
import subprocess
import time
from collections import deque
from dataclasses import dataclass, field
from pathlib import Path

from finnshare.backends import create_backends
from finnshare.config import Config, affected_protocols, apply_patch
from finnshare.core import Backend, Device, IncomingOffer, PinRequired, TransferError
from finnshare.paired import PairedStore

log = logging.getLogger(__name__)

PROGRESS_INTERVAL = 0.25   # seconds between progress events per file
HISTORY = 300
# Seconds a device stays listed after the last scan that found it.
DEVICE_TTL = 90.0

# Events written to the history file: what the user wants to see after a
# restart. Not: progress, QR codes and codes of past transfers, job_started
# (a restored job would look as if it were still running).
PERSISTED = {"offer", "offer_accepted", "offer_rejected", "offer_expired", "offer_withdrawn",
             "file_received", "message", "session_done", "failed", "file_failed", "cancelled",
             "rejected", "job_done", "job_failed", "job_cancelled", "qr_scanned",
             "share_started", "share_visit", "share_download", "share_wrong_pin",
             "share_stopped"}


@dataclass
class PendingOffer:
    id: str
    protocol: str
    offer: IncomingOffer
    future: asyncio.Future
    pin: str | None = None
    partial: str = "none"           # Backend.partial_accept
    created: float = field(default_factory=time.time)

    def to_dict(self, accepted: set[str] | None = None) -> dict:
        o = self.offer
        files = o.files if accepted is None else [f for f in o.files if f.id in accepted]
        total = o.total_size if accepted is None else sum(f.size for f in files)
        return {"id": self.id, "protocol": self.protocol, "from": o.sender_name,
                "address": o.sender_address, "pin": self.pin, "created": self.created,
                "total_size": total, "partial": self.partial,
                "offered": len(o.files),
                "size_unknown": not all(f.size_known for f in files),
                "files": [{"id": f.id, "name": f.name,
                           "size": f.size if f.size_known else None, "text": f.text}
                          for f in files]}


def device_key(d: Device) -> str:
    return f"{d.protocol}:{d.id}"


class Daemon:
    def __init__(self, config: Config, notifier=None,
                 backends: list[Backend] | None = None):
        self.config = config
        self.notifier = notifier
        if backends is None:
            self.backends: dict[str, Backend] = (
                {b.name: b for b in create_backends(config)} if config.enabled else {})
        else:
            self.backends = {b.name: b for b in backends}
        self.backend_errors: dict[str, str] = {}
        self.paired = PairedStore(config.state_dir / "paired.json")
        self.offers: dict[str, PendingOffer] = {}
        self.jobs: dict[str, dict] = {}
        self.devices: dict[str, Device] = {}
        self._seen: dict[str, float] = {}       # device key -> monotonic time last found
        self.history: deque[dict] = deque(maxlen=HISTORY)
        self.outgoing_dir = config.state_dir / "outgoing"
        self._subscribers: set[asyncio.Queue] = set()
        self._history_file = config.daemon.history_path() if config.daemon.history else None
        self._history_lines = 0
        self._load_history()
        self._seq = itertools.count(max((e["seq"] for e in self.history), default=0) + 1)
        self._pins: dict[tuple[str, str], str] = {}
        self._last_progress: dict[tuple, float] = {}
        self._discovery: asyncio.Task | None = None
        self._tasks: set[asyncio.Task] = set()
        self._job_tasks: dict[str, asyncio.Task] = {}
        self.share = None                  # running WebShare, if any
        self.selection: list[str] = []     # files handed over to send from the UI
        self._share_cleanup: Path | None = None
        from finnshare.bridge import BridgeManager
        self.bridge = BridgeManager(emit=self._bridge_event)

    def _bridge_event(self, event: str, **data) -> None:
        self.emit(event, **data)

    # -- lifecycle --------------------------------------------------------

    async def start(self) -> None:
        self.config.download_dir.mkdir(parents=True, exist_ok=True)
        shutil.rmtree(self.outgoing_dir, ignore_errors=True)  # leftovers of a crash
        if not self.config.enabled:
            self.emit("started", protocols={}, failed={}, enabled=False)
            return
        failed = {}
        started = []
        for name, b in list(self.backends.items()):
            try:
                await b.start(self._offer_handler(name), self._event_handler(name))
                log.info("%s listening on port %s", name, b.port)
                started.append((name, b))
                self.backend_errors.pop(name, None)
            except (TransferError, OSError) as e:
                # One protocol failing (e.g. AirDrop without awdl0) must not
                # take the others down.
                log.warning("%s not started: %s", name, e)
                failed[name] = str(e)
                self.backend_errors[name] = str(e)
                self.emit("backend_error", protocol=name, error=str(e))
                del self.backends[name]
        if not self.backends and failed:
            raise TransferError("no protocol could be started: " + "; ".join(failed.values()))
        self.emit("started", protocols=self.status()["protocols"], failed=failed)
        for name, b in started:
            self.emit("backend_started", protocol=name, port=b.port,
                      capabilities=b.capabilities())

    async def _stop_backend(self, name: str) -> None:
        b = self.backends.pop(name, None)
        if b is None:
            return
        try:
            await b.stop()
        except Exception as e:  # keep stopping the others
            log.debug("stop %s: %s", name, e)
        self.emit("backend_stopped", protocol=name)

    async def _start_backend(self, name: str) -> bool:
        if not self.config.enabled:
            return False
        if name not in ("localsend", "quickshare", "airdrop"):
            return False
        # create_backends(via=...) raises when that protocol is disabled; a
        # disabled protocol is simply not running, not a start failure.
        if not getattr(self.config, name).enabled:
            self.backend_errors.pop(name, None)
            return False
        try:
            created = create_backends(self.config, via=name)
        except TransferError as e:
            self.backend_errors[name] = str(e)
            self.emit("backend_error", protocol=name, error=str(e))
            return False
        if not created:
            return False
        b = created[0]
        try:
            await b.start(self._offer_handler(name), self._event_handler(name))
        except (TransferError, OSError) as e:
            log.warning("%s not started: %s", name, e)
            self.backend_errors[name] = str(e)
            self.emit("backend_error", protocol=name, error=str(e))
            try:
                await b.stop()
            except Exception:
                pass
            return False
        self.backends[name] = b
        self.backend_errors.pop(name, None)
        self.emit("backend_started", protocol=name, port=b.port,
                  capabilities=b.capabilities())
        return True

    async def restart_backends(self, names: set[str] | None = None) -> dict:
        """Stop and start only the requested protocols (or all when None)."""
        targets = set(names) if names is not None else {"localsend", "quickshare", "airdrop"}
        restarted: list[str] = []
        warnings: list[str] = []
        for name in sorted(targets):
            await self._stop_backend(name)
            self.backend_errors.pop(name, None)
        if self.config.enabled:
            for name in sorted(targets):
                if await self._start_backend(name):
                    restarted.append(name)
                elif name in self.backend_errors:
                    warnings.append(f"{name}: {self.backend_errors[name]}")
        return {"restarted": restarted, "warnings": warnings}

    def _running_protocols(self) -> set[str]:
        return {info.get("protocol") for info in self.jobs.values()
                if info.get("state") == "running"}

    async def stop(self) -> None:
        await self.stop_share("daemon stopped")
        for t in list(self._tasks):
            t.cancel()
        for p in list(self.offers.values()):
            if not p.future.done():
                p.future.set_result(set())
        for name in list(self.backends):
            await self._stop_backend(name)

    def status(self) -> dict:
        return {"enabled": self.config.enabled,
                "visible_at_lock_screen": self.config.visible_at_lock_screen,
                "alias": self.config.alias,
                "download_dir": str(self.config.download_dir),
                "accept": self.config.daemon.accept,
                "background_receive": self.config.daemon.background_receive,
                "prefer": self.config.prefer,
                "protocols": {n: {"port": b.port, "capabilities": b.capabilities()}
                              for n, b in self.backends.items()},
                "backend_errors": dict(self.backend_errors),
                "paired_count": len(self.paired.list()),
                "airplay": self.airplay_status(),
                "bridge": self.bridge.status()}

    def airplay_status(self) -> dict:
        """Sender/receiver directions separately; engines may be absent."""
        from finnshare.airplay_receiver import receiver_status
        from finnshare.airplay_engines import sender_status
        return {"sender": sender_status(self.config),
                "receiver": receiver_status(self.config)}

    # -- V1 settings, capabilities, diagnostics, paired devices ----------

    def public_settings(self) -> dict:
        from finnshare import __version__
        data = self.config.to_dict()
        # Pairing PINs are secrets and not part of a settings view.
        if isinstance(data.get("localsend"), dict):
            data["localsend"].pop("pin", None)
        return {"version": __version__, **data}

    def wire_transport_status(self) -> dict:
        """Status of the native Wireweave transport helper (finn-share-ui)."""
        import json as _json
        import shutil as _shutil
        state = {}
        path = self.config.state_dir / "wire-transport.json"
        try:
            data = _json.loads(path.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                state = data
        except (OSError, ValueError):
            state = {}
        ui = _shutil.which("finn-share-ui")
        # The helper bundle ships inside the GPL package; without the UI binary
        # there is no running hidden WebEngine transport.
        available = bool(ui)
        reason = "" if available else "finn-share-ui is not installed"
        if available and not self.config.daemon.internet_p2p:
            reason = "Internet P2P is disabled in settings"
        return {
            "available": available,
            "running": bool(available and self.config.daemon.internet_p2p
                            and state.get("connected")),
            "reason": reason,
            "relays": int(state.get("relays") or 5),
            "relay_connected": int(state.get("relay_connected") or 0),
            "peers": int(state.get("peers") or 0),
        }

    def capabilities(self) -> dict:
        from finnshare.backends import PROTOCOLS, capabilities_for
        protocols = {}
        for name in PROTOCOLS:
            running = name in self.backends
            item = {
                "enabled": bool(getattr(self.config, name).enabled) and self.config.enabled,
                "running": running,
                "capabilities": (self.backends[name].capabilities() if running
                                 else capabilities_for(name)),
            }
            if name in self.backend_errors:
                item["error"] = self.backend_errors[name]
            protocols[name] = item
        wire = self.wire_transport_status()
        return {
            "protocols": protocols,
            "internet_p2p": {
                "enabled": self.config.daemon.internet_p2p,
                "available": wire["available"],
                "running": wire["running"],
                "reason": wire["reason"],
                "relay_fallback": self.config.daemon.relay_fallback,
                "relays": wire["relays"],
                "relay_connected": wire["relay_connected"],
                "transport": "wireweave",
            },
            "airplay": self.airplay_status(),
            "browser_download_qr": self.config.daemon.browser_download_qr,
            "paired_devices": len(self.paired.list()),
        }

    @staticmethod
    def _redact_text(value: object) -> str:
        """Remove local paths/URLs from diagnostic text before it is shown."""
        return re.sub(r"(?<![\w])/(?:[^\s'\"]+)", "<path>", str(value or ""))

    def _multicast_status(self) -> dict:
        group = self.config.localsend.multicast_group
        port = self.config.localsend.multicast_port
        info = {"group": group, "port": port, "available": False}
        sock = None
        try:
            sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
            sock.bind(("", 0))
            mreq = socket.inet_aton(group) + socket.inet_aton("0.0.0.0")
            sock.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, mreq)
            info["available"] = True
        except OSError as exc:
            info["error"] = self._redact_text(exc)
        finally:
            if sock is not None:
                sock.close()
        return info

    def _diagnostics_report(self, data: dict) -> str:
        lines = [
            f"Handshake diagnostics {data.get('version', '')}".strip(),
            "Platform: %s %s (%s), Python %s" % (
                data["platform"]["system"], data["platform"]["release"],
                data["platform"]["machine"], data["platform"]["python"]),
            f"Sharing enabled: {'yes' if data['enabled'] else 'no'}",
        ]
        ifaces = ", ".join(
            f"{i['name']} ({'wireless' if i['wireless'] else 'ethernet'}, {i['state']})"
            for i in data["interfaces"]) or "none"
        lines.append(f"Interfaces: {ifaces}")
        mc = data["multicast"]
        lines.append("Multicast: %s%s" % (
            "available" if mc.get("available") else "unavailable",
            f" ({mc.get('error')})" if mc.get("error") else ""))
        lines.append(f"Bluetooth available: {'yes' if data['bluetooth']['available'] else 'no'}")
        air = data.get("airplay", {})
        sender = air.get("sender", {})
        receiver = air.get("receiver", {})
        lines.append("AirPlay sender: %s; receiver: %s" % (
            "available" if sender.get("available") else "unavailable",
            "available" if receiver.get("available") else "unavailable"))
        p2p = data.get("internet_p2p", {})
        lines.append("Internet P2P: %s (%s), relays %s/%s" % (
            "available" if p2p.get("available") else "unavailable",
            p2p.get("reason") or "ok", p2p.get("relay_connected", 0), p2p.get("relays", 0)))
        for name, item in sorted(data.get("capabilities", {}).get("protocols", {}).items()):
            state = "running" if item.get("running") else "stopped"
            if item.get("error"):
                state += f": {self._redact_text(item['error'])}"
            lines.append(f"Protocol {name}: {state}")
        bridge = data.get("bridge", {})
        lines.append("Browser bridge: %s pending, %s active session(s)" % (
            bridge.get("pending", 0), bridge.get("sessions", 0)))
        lines.append(f"Paired devices: {data.get('paired_devices', 0)}")
        if data.get("recent_errors"):
            lines.append("Recent errors:")
            for err in data["recent_errors"]:
                lines.append("- " + " ".join(
                    str(err.get(k)) for k in ("event", "protocol", "error") if err.get(k)))
        return "\n".join(lines)

    def diagnostics(self) -> dict:
        """Redacted diagnostics: no tokens, pairing codes, keys or filenames."""
        import platform
        from finnshare import __version__
        interfaces = []
        try:
            for entry in sorted(Path("/sys/class/net").iterdir()):
                try:
                    state = (entry / "operstate").read_text().strip()
                except OSError:
                    state = "unknown"
                interfaces.append({"name": entry.name, "state": state,
                                   "wireless": (entry / "wireless").exists()})
        except OSError:
            pass
        errors = []
        for item in list(self.history)[-200:]:
            if item.get("event") in ("backend_error", "job_failed", "failed"):
                err = {k: item.get(k) for k in ("time", "event", "protocol", "error")
                       if item.get(k) is not None}
                if "error" in err:
                    err["error"] = self._redact_text(err["error"])
                errors.append(err)
                if len(errors) >= 10:
                    break
        bridge = self.bridge.status()
        caps = self.capabilities()
        data = {
            "version": __version__,
            "platform": {"system": platform.system(), "release": platform.release(),
                         "machine": platform.machine(),
                         "python": platform.python_version()},
            "enabled": self.config.enabled,
            "interfaces": interfaces,
            "multicast": self._multicast_status(),
            "bluetooth": {"available": Path("/sys/class/bluetooth").exists()},
            "capabilities": caps,
            "internet_p2p": caps.get("internet_p2p", {}),
            "airplay": {"sender": caps.get("airplay", {}).get("sender", {}),
                        "receiver": caps.get("airplay", {}).get("receiver", {})},
            "bridge": {"pairing_active": bridge.get("pairing_active", False),
                       "pending": len(bridge.get("pending") or []),
                       "sessions": len(bridge.get("sessions") or [])},
            "paired_devices": len(self.paired.list()),
            "recent_errors": errors,
        }
        data["report"] = self._diagnostics_report(data)
        return data

    async def apply_settings(self, patch: dict) -> dict:
        before = self.config.to_dict()
        candidate = apply_patch(self.config, patch)
        after = candidate.to_dict()
        targets = affected_protocols(before, after)
        running = self._running_protocols()
        busy = sorted(targets & running)
        if busy:
            raise TransferError(
                "active transfer using " + ", ".join(busy)
                + "; finish or cancel it before changing those settings")
        # Persist first so a failed write does not mutate the live config.
        candidate.save(getattr(self.config, "config_path", None))
        # Keep the same nested objects so already-created backends see the
        # new values before we restart the affected ones.
        for field_name in ("enabled", "visible_at_lock_screen", "alias", "download_dir",
                           "state_dir", "prefer"):
            setattr(self.config, field_name, getattr(candidate, field_name))
        for section in ("localsend", "quickshare", "airdrop", "daemon"):
            getattr(self.config, section).__dict__.update(
                getattr(candidate, section).__dict__)
        if hasattr(candidate, "config_path"):
            self.config.config_path = candidate.config_path
        self.config.download_dir.mkdir(parents=True, exist_ok=True)
        old_history_file = self._history_file
        if self.config.daemon.history:
            self._history_file = self.config.daemon.history_path()
        else:
            self._history_file = None
            if old_history_file is not None:
                try:
                    old_history_file.unlink()
                except OSError:
                    pass
        result = {"settings": self.public_settings(), "restarted": [], "warnings": []}
        if targets:
            restarted = await self.restart_backends(targets)
            result["restarted"] = restarted["restarted"]
            result["warnings"] = restarted["warnings"]
        self.emit("settings_changed", changed=sorted(patch.keys()))
        return result

    def clear_history(self) -> None:
        self.emit("history_cleared")
        self.history.clear()
        self._history_lines = 0
        self._rewrite_history()

    def paired_devices(self) -> list[dict]:
        return self.paired.list()

    def add_paired(self, record: dict) -> dict:
        record = self.paired.add(record)
        self.emit("paired_added", id=record["id"], name=record["name"])
        return record

    def revoke_paired(self, ident: str) -> bool:
        ok = self.paired.revoke(ident)
        if ok:
            self.emit("paired_revoked", id=ident)
        return ok

    def select(self, paths: list[Path]) -> None:
        """Add files to send (Windows Explorer's "Send to"); the UI picks the device."""
        self.selection += [str(p) for p in paths if str(p) not in self.selection]
        self.emit("selection", count=len(self.selection))

    def clear_selection(self) -> None:
        self.selection.clear()
        self.emit("selection", count=0)

    # -- history file -----------------------------------------------------

    def _load_history(self) -> None:
        """Last HISTORY persisted events; continues their seq numbers so
        clients' `since` keeps working."""
        path = self._history_file
        if path is None or not path.exists():
            return
        try:
            with open(path, encoding="utf-8") as f:
                for line in f:
                    try:
                        item = json.loads(line)
                    except json.JSONDecodeError:
                        continue          # torn last line after a crash
                    if isinstance(item, dict) and isinstance(item.get("seq"), int):
                        self.history.append({**item, "restored": True})
        except OSError as e:
            log.warning("history %s not readable: %s", path, e)
            return
        self._rewrite_history()

    @staticmethod
    def _stored_form(item: dict) -> dict | None:
        if item["event"] not in PERSISTED:
            return None
        drop = {"restored"} | ({"url"} if item["event"] == "share_started" else set())
        return {k: v for k, v in item.items() if k not in drop}   # url: holds the secret key

    def _rewrite_history(self) -> None:
        path = self._history_file
        lines = [json.dumps(s, default=str) + "\n"
                 for s in map(self._stored_form, self.history) if s is not None]
        try:
            path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
            tmp = path.with_name(path.name + ".tmp")
            fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
            with os.fdopen(fd, "w", encoding="utf-8") as f:
                f.writelines(lines)
            os.replace(tmp, path)
            self._history_lines = len(lines)
        except OSError as e:
            log.warning("history %s not writable: %s", path, e)
            self._history_file = None

    def _persist(self, item: dict) -> None:
        stored = self._stored_form(item)
        if self._history_file is None or stored is None:
            return
        if self._history_lines >= 2 * HISTORY:
            self._rewrite_history()          # the deque already holds the item
            return
        try:
            if not self._history_lines:
                self._history_file.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
            fd = os.open(self._history_file, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
            with os.fdopen(fd, "a", encoding="utf-8") as f:
                f.write(json.dumps(stored, default=str) + "\n")
            self._history_lines += 1
        except OSError as e:
            log.warning("history %s not writable: %s", self._history_file, e)
            self._history_file = None

    # -- events -----------------------------------------------------------

    def emit(self, event: str, **data) -> None:
        item = {"seq": next(self._seq), "time": time.time(), "event": event, **data}
        if event != "progress":
            self.history.append(item)
            self._persist(item)
        for q in list(self._subscribers):
            try:
                q.put_nowait(item)
            except asyncio.QueueFull:   # a stuck client; it reconnects with history
                self._subscribers.discard(q)
        if self.notifier is not None:
            self.notifier.on_event(item)

    def subscribe(self) -> asyncio.Queue:
        q: asyncio.Queue = asyncio.Queue(maxsize=1000)
        self._subscribers.add(q)
        return q

    def unsubscribe(self, q: asyncio.Queue) -> None:
        self._subscribers.discard(q)

    def close_subscribers(self) -> None:
        """End all event streams (None = end of stream)."""
        for q in list(self._subscribers):
            try:
                q.put_nowait(None)
            except asyncio.QueueFull:
                pass
        self._subscribers.clear()

    def _forward(self, protocol: str, event: str, d: dict, job: str | None = None) -> None:
        if event == "progress":
            key = (protocol, job, d.get("file"))
            now = time.monotonic()
            if d.get("done") != d.get("size") and \
                    now - self._last_progress.get(key, 0) < PROGRESS_INTERVAL:
                return
            self._last_progress[key] = now
        if event == "qr":
            from finnshare.backends.quickshare.qr import svg_qr
            d = {**d, "svg": svg_qr(d["url"])}
        if event == "file_received" and self.config.daemon.open_download_after_transfer:
            self._schedule_open_download()
        if event == "pin" and "from" in d:
            self._pins[(protocol, d["from"])] = d["pin"]
        extra = {"job": job} if job else {}
        self.emit(event, protocol=protocol, **extra, **{k: _jsonable(v) for k, v in d.items()})

    def _schedule_open_download(self) -> None:
        """Open the receive folder once per transfer, only when enabled."""
        import time as _time
        now = _time.monotonic()
        if now - getattr(self, "_last_open_download", 0.0) < 2.0:
            return
        self._last_open_download = now
        try:
            loop = asyncio.get_running_loop()
        except RuntimeError:
            return
        loop.create_task(self._open_download_folder())

    async def _open_download_folder(self) -> None:
        import shutil
        opener = shutil.which("xdg-open")
        if not opener or not self.config.download_dir.exists():
            return
        try:
            proc = await asyncio.create_subprocess_exec(
                opener, str(self.config.download_dir),
                stdout=asyncio.subprocess.DEVNULL,
                stderr=asyncio.subprocess.DEVNULL)
            # Do not block receipt on the file manager; reap quietly.
            asyncio.ensure_future(proc.wait())
        except OSError as e:
            log.debug("open download folder: %s", e)

    def _event_handler(self, protocol: str):
        return lambda event, d: self._forward(protocol, event, d)

    # -- incoming offers --------------------------------------------------

    def _offer_handler(self, protocol: str):
        async def handle(offer: IncomingOffer) -> set[str]:
            return await self._handle_offer(protocol, offer)
        return handle

    async def _handle_offer(self, protocol: str, offer: IncomingOffer) -> set[str]:
        daemon_cfg = self.config.daemon

        def reject(reason: str) -> set[str]:
            self.emit("offer_rejected", protocol=protocol, reason=reason,
                      offer={"from": offer.sender_name, "protocol": protocol,
                             "files": len(offer.files), "total_size": offer.total_size})
            return set()

        if not self.config.enabled:
            return reject("sharing disabled")
        if not daemon_cfg.background_receive:
            return reject("background receive disabled")
        if not self.config.visible_at_lock_screen and _screen_locked():
            return reject("screen locked")
        too_many = daemon_cfg.max_files > 0 and len(offer.files) > daemon_cfg.max_files
        too_big = daemon_cfg.max_bytes > 0 and offer.total_size > daemon_cfg.max_bytes
        if too_many or too_big:
            return reject("file count limit" if too_many else "size limit")
        everything = {f.id for f in offer.files}
        backend = self.backends.get(protocol)
        pending = PendingOffer(secrets.token_hex(6), protocol, offer,
                               asyncio.get_running_loop().create_future(),
                               self._pins.pop((protocol, offer.sender_name), None),
                               getattr(backend, "partial_accept", "none"))
        paired = (self.paired.find_by_fingerprint(offer.peer_fingerprint)
                  if daemon_cfg.auto_accept_paired else None)
        if daemon_cfg.accept == "all" or paired:
            self.emit("offer_accepted", offer=pending.to_dict(), auto=True,
                      paired=bool(paired))
            return everything
        self.offers[pending.id] = pending
        self.emit("offer", offer=pending.to_dict())
        accepted: set[str] = set()
        try:
            accepted = await asyncio.wait_for(asyncio.shield(pending.future),
                                              self.config.daemon.ask_timeout)
        except TimeoutError:
            self.emit("offer_expired", id=pending.id)
        except asyncio.CancelledError:      # the sender gave up
            self.emit("offer_withdrawn", id=pending.id)
            raise
        finally:
            self.offers.pop(pending.id, None)
        if accepted:
            self.emit("offer_accepted", id=pending.id, offer=pending.to_dict(accepted),
                      partial=accepted != everything)
        else:
            self.emit("offer_rejected", id=pending.id, offer=pending.to_dict())
        return accepted

    def answer(self, offer_id: str, accept: bool, files: list[str] | None = None) -> bool:
        """Accept or reject; `files` (ids) accepts only those, where the
        protocol allows it (PendingOffer.partial != "none")."""
        p = self.offers.get(offer_id)
        if p is None or p.future.done():
            return False
        everything = {f.id for f in p.offer.files}
        chosen = everything if files is None else set(map(str, files))
        if not chosen <= everything:
            raise ValueError("unknown file id")
        if accept and chosen != everything and p.partial == "none":
            raise ValueError(f"{p.protocol}: only all files or none")
        p.future.set_result(chosen if accept else set())
        return True

    # -- discovery --------------------------------------------------------

    async def discover(self, timeout: float = 3.0) -> list[Device]:
        """Concurrent callers share one discovery run."""
        if self._discovery is None or self._discovery.done():
            self._discovery = asyncio.ensure_future(self._discover(timeout))
        return await asyncio.shield(self._discovery)

    async def _discover(self, timeout: float) -> list[Device]:
        async def one(b: Backend) -> list[Device]:
            try:
                return await b.discover(timeout)
            except Exception as e:
                log.warning("%s discovery failed: %s", b.name, e)
                return []
        found = [d for r in await asyncio.gather(*(one(b) for b in self.backends.values()))
                 for d in r]
        self._merge(found)
        return found

    def _merge(self, found: list[Device], now: float | None = None) -> None:
        """Phones answer only some scans (their mDNS answer comes a few seconds
        after the BLE wake-up and stops again), so a device stays listed until
        it has been missing for DEVICE_TTL instead of vanishing after one miss."""
        now = time.monotonic() if now is None else now
        for d in found:
            key = device_key(d)
            self.devices[key] = d
            self._seen[key] = now
        for key in [k for k, t in self._seen.items() if now - t > DEVICE_TTL]:
            self._seen.pop(key, None)
            self.devices.pop(key, None)

    def device_groups(self) -> list[dict]:
        """Devices grouped only by verifiable identity, never by name alone.

        Same display name on two different addresses (or protocols with a
        different address) stays two entries: merging two different phones
        would silently hide one. Same name and same address is the same
        endpoint seen over multiple protocols; those targets are ordered by
        `prefer` so the UI can show which paths are available.
        """
        rank = {p: i for i, p in enumerate(self.config.prefer)}
        groups: dict[tuple[str, str], list[Device]] = {}
        for d in self.devices.values():
            groups.setdefault((d.name.lower(), d.address), []).append(d)
        out = []
        for ds in groups.values():
            ds.sort(key=lambda d: rank.get(d.protocol, len(rank)))
            out.append({"name": ds[0].name, "type": ds[0].device_type,
                        "address": ds[0].address,
                        "targets": [{"key": device_key(d), "protocol": d.protocol,
                                     "id": d.id, "model": d.model,
                                     "address": d.address, "port": d.port,
                                     "capabilities": self.capabilities_for(d.protocol)}
                                    for d in ds]})
        return sorted(out, key=lambda g: (g["name"].lower(), g["address"]))

    def capabilities_for(self, protocol: str) -> dict:
        from finnshare.backends import capabilities_for
        if protocol in self.backends:
            return self.backends[protocol].capabilities()
        return capabilities_for(protocol)

    # -- sending ----------------------------------------------------------

    async def resolve_target(self, target: dict) -> tuple[Backend, Device | None]:
        """target: {"key": ...} from device_groups, {"protocol", "address",
        "port"}, or {"qr": true} (Quick Share QR code, device found later).
        Without "protocol" an address is tried as LocalSend, then (only
        with a port) as Quick Share, like `finnshare send --to IP[:PORT]`."""
        if target.get("qr"):
            return self._backend("quickshare"), None
        if "key" in target:
            device = self.devices.get(target["key"])
            if device is None:
                raise TransferError("unknown device, search again")
            return self._backend(device.protocol), device
        port = int(target["port"]) if target.get("port") else None
        address = str(target["address"])
        if target.get("protocol"):
            backend = self._backend(target["protocol"])
            return backend, await backend.resolve(address, port)
        errors = []
        for name in ("localsend", "quickshare") if port else ("localsend",):
            if name in self.backends:
                try:
                    return self.backends[name], await self.backends[name].resolve(address, port)
                except TransferError as e:
                    errors.append(str(e))
        raise TransferError("; ".join(errors) or f"nothing reachable at {address}")

    def _backend(self, name: str) -> Backend:
        if name not in self.backends:
            raise TransferError(f"protocol not available: {name or '?'}")
        return self.backends[name]

    def new_upload_dir(self) -> tuple[str, Path]:
        job = secrets.token_hex(6)
        d = self.outgoing_dir / job
        d.mkdir(parents=True, mode=0o700)
        return job, d

    async def send(self, target: dict, paths: list[Path], text: str | None = None,
                   pin: str | None = None, job: str | None = None,
                   cleanup: Path | None = None) -> str:
        """Start a send job in the background; returns its id."""
        try:
            backend, device = await self.resolve_target(target)
        except Exception:
            if cleanup:
                shutil.rmtree(cleanup, ignore_errors=True)
            raise
        job = job or secrets.token_hex(6)
        info = {"id": job, "protocol": backend.name,
                "to": device.name if device else "QR",
                "items": [p.name for p in paths] + (["(text)"] if text else []),
                "state": "running"}
        self.jobs[job] = info
        task = asyncio.ensure_future(self._run_job(job, backend, device, paths, text,
                                                   pin, cleanup))
        self._tasks.add(task)
        self._job_tasks[job] = task
        task.add_done_callback(self._tasks.discard)
        task.add_done_callback(lambda _: self._job_tasks.pop(job, None))
        self.emit("job_started", job=job, info=dict(info))
        return job

    async def _run_job(self, job, backend, device, paths, text, pin, cleanup) -> None:
        def on_event(event, d):
            self._forward(backend.name, event, d, job)
        try:
            if device is None:
                found = await backend.send_qr(paths, on_event, text=text)
                self.jobs[job]["to"] = found.name
            else:
                kwargs = {"text": text}
                if backend.name == "localsend":
                    kwargs["pin"] = pin
                await backend.send(device, paths, on_event, **kwargs)
            self.jobs[job]["state"] = "done"
            self.emit("job_done", job=job, info=dict(self.jobs[job]))
        except (TransferError, OSError) as e:
            self.jobs[job]["state"] = "failed"
            extra = {"pin_required": True} if isinstance(e, PinRequired) else {}
            self.emit("job_failed", job=job, error=str(e), info=dict(self.jobs[job]), **extra)
        except asyncio.CancelledError:
            self.jobs[job]["state"] = "cancelled"
            self.emit("job_cancelled", job=job, info=dict(self.jobs[job]))
            raise
        finally:
            if cleanup:
                shutil.rmtree(cleanup, ignore_errors=True)

    def cancel_job(self, job: str) -> bool:
        task = self._job_tasks.get(job)
        if task is None or task.done():
            return False
        task.cancel()
        return True


    # -- browser download (LocalSend download API) ------------------------

    async def start_share(self, paths: list[Path], pin: str | None = "",
                          minutes: float = 15, cleanup: Path | None = None,
                          address: str | None = None, https: bool = False) -> dict:
        """Share files for download in a browser; replaces a running share."""
        from finnshare.backends.localsend.webshare import WebShare
        from finnshare.backends.quickshare.qr import svg_qr
        await self.stop_share("replaced")
        try:
            share = WebShare(paths, alias=self.config.alias, pin=pin, minutes=minutes,
                             port=self.config.localsend.share_port,
                             host=self.config.localsend.share_bind,
                             public_address=address, https=https,
                             on_event=lambda e, d: self._share_event(share, e, d))
            await share.start()
        except BaseException:
            if cleanup:
                shutil.rmtree(cleanup, ignore_errors=True)
            raise
        self.share, self._share_cleanup = share, cleanup
        return {**share.status(), "svg": svg_qr(share.url)}

    def share_status(self) -> dict | None:
        if self.share is None:
            return None
        from finnshare.backends.quickshare.qr import svg_qr
        return {**self.share.status(), "svg": svg_qr(self.share.url)}

    async def stop_share(self, reason: str = "stopped") -> bool:
        if self.share is None:
            return False
        await self.share.stop(reason)
        return True

    def _share_event(self, share, event: str, d: dict) -> None:
        if event == "share_stopped" and share is self.share:
            self.share = None
            if self._share_cleanup:
                shutil.rmtree(self._share_cleanup, ignore_errors=True)
                self._share_cleanup = None
        if event in ("share_started", "share_moved"):
            d = {k: v for k, v in d.items() if k != "pin"}   # PIN only via API
        self.emit(event, protocol="localsend", **{k: _jsonable(v) for k, v in d.items()})


def _screen_locked() -> bool:
    """Best-effort lock check for V1: never auto-answer at a locked screen."""
    override = os.environ.get("FINN_SCREEN_LOCKED")
    if override is not None:
        return override.strip().lower() in ("1", "yes", "true", "on")
    try:
        out = subprocess.run(
            ["loginctl", "show-session", "self", "-p", "LockedHint", "--value"],
            capture_output=True, text=True, timeout=0.7, check=False)
        return out.stdout.strip().lower() == "yes"
    except (OSError, subprocess.SubprocessError):
        return False


def _jsonable(v):
    if isinstance(v, (str, int, float, bool)) or v is None:
        return v
    if isinstance(v, (list, tuple)):
        return [_jsonable(x) for x in v]
    if isinstance(v, dict):
        return {str(k): _jsonable(x) for k, x in v.items()}
    return str(v)
