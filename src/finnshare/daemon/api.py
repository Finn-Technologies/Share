"""HTTP/JSON API of finnshared.

The same aiohttp app is served twice:

* on a Unix socket in $XDG_RUNTIME_DIR/finnshare (directory mode 0700), for
  local tools; only the user can connect, so no token is needed;
* on 127.0.0.1 for the web UI. There every /api request needs the token
  (header X-FinnShare-Token; EventSource cannot set headers, so /api/events
  also takes ?t=). The Host header must be 127.0.0.1/localhost with our port
  (DNS rebinding) and a foreign Origin is refused (CSRF). The static UI files
  contain no secrets; the token reaches the page in the URL fragment.

Endpoints:
  GET  /api/status                 alias, ports, accept policy
  GET  /api/settings               redacted effective settings (V1)
  PATCH /api/settings              validated partial settings update
  GET  /api/capabilities           backend/engine capability matrix
  GET  /api/diagnostics            redacted diagnostics report
  GET  /api/paired                 cryptographically paired internet-P2P peers
  DELETE /api/paired/{id}          revoke a paired peer
  GET  /api/devices[?refresh=1]    devices grouped by name, protocols by preference
  GET  /api/airplay[?timeout=3]     AirPlay receivers: name, ip, model, screen, audio
  GET  /api/offers                 pending incoming offers
  POST /api/offers/{id}            {"accept": true|false, "files": [ids]?}; files
                                   only where the offer's "partial" is not "none"
  GET  /api/history[?since=SEQ]    recent events (only those after SEQ)
  GET  /api/events[?since=SEQ]     Server-Sent Events (history first, then live)
  GET  /api/jobs                   send jobs
  POST /api/jobs/{id}/cancel
  GET|POST|DELETE /api/share       browser download (LocalSend download API):
                                   status / start (like send, no target; pin,
                                   no_pin, minutes, address) / stop
  GET|POST|DELETE /api/selection   files waiting to be sent from the UI: list /
                                   add {"paths": [absolute paths]} / clear
  POST /api/show                   ask the desktop app to bring its window up
                                   (event "show_ui"; second start on Windows)
  POST /api/send                   JSON {"target", "paths", "text", "pin"} or
                                   multipart: fields target (JSON), text, pin,
                                   and per file a "path" field then a "file" part
"""

from __future__ import annotations

import asyncio
import ipaddress
import json
import logging
import secrets
import shutil
import socket
from pathlib import Path

from aiohttp import web

from finnshare.bridge import BridgeError, BridgeSession
from finnshare.core import TransferError, safe_relative_path, unique_path

from .service import Daemon

log = logging.getLogger(__name__)

WEB_DIR = Path(__file__).with_name("web")
TOKEN_HEADER = "X-FinnShare-Token"
CSP = ("default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; "
       "connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'")
DAEMON = web.AppKey("daemon", Daemon)
TOKEN = web.AppKey("token", str)
WEB_PORT = web.AppKey("web_port", list)   # [port], set once the TCP site runs
BRIDGE_SESSION = web.RequestKey("bridge_session", BridgeSession)


def _via_unix_socket(request: web.Request) -> bool:
    sock = request.transport.get_extra_info("socket") if request.transport else None
    unix = getattr(socket, "AF_UNIX", None)     # missing on Windows
    return sock is not None and unix is not None and sock.family == unix


def _json_error(status: int, message: str) -> web.Response:
    return web.json_response({"error": message}, status=status)


def _bridge_origin_allowed(request: web.Request, origin: str) -> bool:
    if origin.startswith(("http://127.0.0.1:", "http://localhost:")):
        return True
    extra = getattr(request.app[DAEMON].config.daemon, "bridge_origins", None) or []
    return origin in extra


def _cors_headers(request: web.Request) -> dict:
    origin = request.headers.get("Origin")
    if origin and _bridge_origin_allowed(request, origin):
        return {"Access-Control-Allow-Origin": origin,
                "Access-Control-Allow-Headers": "Content-Type, X-FinnShare-Bridge",
                "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
                "Access-Control-Max-Age": "60", "Vary": "Origin"}
    return {}


def _bridge_session(request: web.Request) -> BridgeSession | None:
    sess = request.get(BRIDGE_SESSION)
    if sess is not None:
        return sess
    token = request.headers.get("X-FinnShare-Bridge")
    return request.app[DAEMON].bridge.authorize(token, request.headers.get("Origin"))


@web.middleware
async def guard(request: web.Request, handler):
    bridge = request.path.startswith("/api/bridge/")
    unix = _via_unix_socket(request)
    if not unix:
        port = request.app[WEB_PORT][0]
        hosts = {f"127.0.0.1:{port}", f"localhost:{port}"}
        if request.host not in hosts:
            return _json_error(403, "bad host")
        origin = request.headers.get("Origin")
        if bridge:
            if origin is not None and not _bridge_origin_allowed(request, origin):
                return _json_error(403, "bad origin")
            if request.method == "OPTIONS":
                return web.Response(status=204, headers=_cors_headers(request))
            admin = request.path.startswith("/api/bridge/admin/")
            public = request.path == "/api/bridge/request"
            if admin:
                given = request.headers.get(TOKEN_HEADER)
                if not given or not secrets.compare_digest(given, request.app[TOKEN]):
                    return _json_error(401, "token required")
            elif not public:
                token = request.headers.get("X-FinnShare-Bridge")
                sess = request.app[DAEMON].bridge.authorize(token, origin)
                if sess is None:
                    return _json_error(401, "bridge token required")
                request[BRIDGE_SESSION] = sess
        else:
            if origin is not None and origin not in {f"http://{h}" for h in hosts}:
                return _json_error(403, "bad origin")
            if request.path.startswith("/api/"):
                given = request.headers.get(TOKEN_HEADER)
                if given is None and request.path == "/api/events":
                    given = request.query.get("t")
                if not given or not secrets.compare_digest(given, request.app[TOKEN]):
                    return _json_error(401, "token required")
    response = await handler(request)
    response.headers.setdefault("Cache-Control", "no-store")
    response.headers.setdefault("X-Content-Type-Options", "nosniff")
    response.headers.setdefault("Referrer-Policy", "no-referrer")
    if bridge and not unix:
        for k, v in _cors_headers(request).items():
            response.headers.setdefault(k, v)
    return response


async def _static(request: web.Request) -> web.StreamResponse:
    name = request.match_info.get("name") or "index.html"
    if name not in ("index.html", "app.js", "pair.html", "pair.js", "style.css"):
        raise web.HTTPNotFound()
    resp = web.FileResponse(WEB_DIR / name)
    resp.headers["Content-Security-Policy"] = CSP
    return resp


async def _pair_page(request: web.Request) -> web.StreamResponse:
    resp = web.FileResponse(WEB_DIR / "pair.html")
    resp.headers["Content-Security-Policy"] = CSP
    return resp


WEB_FONTS = {
    "FixelText-Regular.woff2", "FixelText-Medium.woff2", "FixelText-SemiBold.woff2",
    "FixelDisplay-Medium.woff2", "FixelDisplay-SemiBold.woff2",
}


async def _font(request: web.Request) -> web.StreamResponse:
    name = request.match_info.get("name") or ""
    if name not in WEB_FONTS:
        raise web.HTTPNotFound()
    resp = web.FileResponse(WEB_DIR / "fonts" / name)
    resp.headers["Content-Security-Policy"] = CSP
    resp.headers["Cache-Control"] = "public, max-age=86400"
    return resp


async def status(request: web.Request) -> web.Response:
    return web.json_response(request.app[DAEMON].status())


async def settings_get(request: web.Request) -> web.Response:
    return web.json_response(request.app[DAEMON].public_settings())


async def settings_patch(request: web.Request) -> web.Response:
    d = request.app[DAEMON]
    try:
        body = await _json_body(request)
    except web.HTTPBadRequest as e:
        return _json_error(400, e.reason)
    try:
        result = await d.apply_settings(body)
    except ValueError as e:
        return _json_error(400, str(e))
    except TransferError as e:
        return _json_error(409, str(e))
    except OSError as e:
        return _json_error(500, f"could not save settings: {e.strerror or e}")
    return web.json_response(result)


async def capabilities_get(request: web.Request) -> web.Response:
    return web.json_response(request.app[DAEMON].capabilities())


async def diagnostics_get(request: web.Request) -> web.Response:
    return web.json_response(request.app[DAEMON].diagnostics())


async def paired_get(request: web.Request) -> web.Response:
    return web.json_response(request.app[DAEMON].paired_devices())


async def paired_post(request: web.Request) -> web.Response:
    """Persist a paired device from the native Wireweave transport."""
    try:
        body = await _json_body(request)
    except web.HTTPBadRequest as e:
        return _json_error(400, e.reason)
    try:
        record = request.app[DAEMON].add_paired(body)
    except ValueError as e:
        return _json_error(400, str(e))
    return web.json_response({"device": record}, status=201)


async def paired_delete(request: web.Request) -> web.Response:
    if not request.app[DAEMON].revoke_paired(request.match_info["id"]):
        return _json_error(404, "no such paired device")
    return web.json_response({"ok": True})


async def history_clear(request: web.Request) -> web.Response:
    request.app[DAEMON].clear_history()
    return web.json_response({"ok": True})



async def airplay_senders(request: web.Request) -> web.Response:
    """AirPlay sender capabilities, doubletake devices/streams and RAOP sinks."""
    from finnshare.airplay_engines import sender_status
    from finnshare.desktop import ApiError, Mirror, Speakers
    d = request.app[DAEMON]
    sender = sender_status(d.config)
    mirror_info = {"devices": [], "streams": [], "error": ""}
    mirror = Mirror()
    try:
        if mirror.alive():
            mirror_info["streams"] = mirror.request("status", timeout=5).get("streams") or []
            mirror_info["devices"] = mirror.request("devices", timeout=5).get("devices") or []
    except ApiError as e:
        mirror_info["error"] = str(e)
    speakers = Speakers()
    speaker_info = {"available": bool(speakers.ok), "sinks": [], "default": ""}
    if speakers.ok:
        try:
            # Only started when the AirPlay screen asks; the process is
            # idempotent and belongs to the RAOP fallback.
            speakers.ensure(d.config.state_dir / "logs")
            sinks, default = speakers.state()
            speaker_info["sinks"] = sinks
            speaker_info["default"] = default
        except Exception as e:  # pw-dump unavailable/broken must not fail the page
            speaker_info["error"] = str(e)
    return web.json_response({
        "sender": sender, "mirror": mirror_info, "speakers": speaker_info,
        "receiver": d.airplay_status()["receiver"],
    })


async def airplay_mirror(request: web.Request) -> web.Response:
    from finnshare.desktop import ApiError, Mirror
    if request.method == "GET":
        mirror = Mirror()
        try:
            status = mirror.request("status", timeout=5) if mirror.alive() else {"ok": True, "streams": []}
            devices = mirror.request("devices", timeout=5).get("devices") if mirror.alive() else []
            return web.json_response({"mirror": {"streams": status.get("streams") or [],
                                                 "devices": devices or []}})
        except ApiError as e:
            return web.json_response({"mirror": {"streams": [], "devices": [], "error": str(e)}})
    body = await _json_body(request)
    action = body.get("action")
    d = request.app[DAEMON]
    mirror = Mirror()
    try:
        if action == "connect":
            ip = str(body.get("ip") or "")
            if not ip:
                return _json_error(400, "ip is required")
            mirror.ensure(d.config.state_dir / "logs")
            result = mirror.request("connect", target=ip, port=body.get("port"),
                                    pin=body.get("pin"))
        elif action == "disconnect":
            result = mirror.request("disconnect", target=body.get("ip"))
        elif action == "stop":
            mirror.stop()
            result = {"ok": True}
        else:
            return _json_error(400, "action must be connect, disconnect or stop")
    except ApiError as e:
        return _json_error(400, str(e))
    if not result.get("ok", True):
        return _json_error(400, str(result.get("error") or "mirror request failed"))
    return web.json_response(result)


async def airplay_speakers(request: web.Request) -> web.Response:
    from finnshare.desktop import Speakers
    d = request.app[DAEMON]
    speakers = Speakers()
    if not speakers.ok:
        return _json_error(503, "PipeWire RAOP tools are not installed")
    body = await _json_body(request)
    action = body.get("action")
    try:
        speakers.ensure(d.config.state_dir / "logs")
        if action in (None, "list"):
            sinks, default = speakers.state()
            return web.json_response({"sinks": sinks, "default": default})
        if action == "play":
            sinks, _ = speakers.state()
            try:
                sink_id = int(body.get("id"))
            except (TypeError, ValueError):
                return _json_error(400, "id must be a sink id")
            sink = next((s for s in sinks if s["id"] == sink_id), None)
            if sink is None:
                return _json_error(404, "AirPlay speaker not found")
            speakers.play_on(sink)
            return web.json_response({"ok": True, "sink": sink})
        if action == "pc":
            speakers.back_to_pc()
            return web.json_response({"ok": True})
        return _json_error(400, "action must be list, play or pc")
    except Exception as e:
        return _json_error(400, str(e))


async def airplay_receiver(request: web.Request) -> web.Response:
    from finnshare.airplay_receiver import ReceiverManager
    d = request.app[DAEMON]
    manager = ReceiverManager(d.config)
    if request.method == "GET":
        return web.json_response(manager.status() if hasattr(manager, "status") else d.airplay_status()["receiver"])
    body = await _json_body(request)
    action = body.get("action")
    try:
        if action == "start":
            result = manager.start(str(body.get("profile") or ""), body.get("name"))
            return web.json_response({"ok": True, "active": result})
        if action == "stop":
            stopped = manager.stop()
            return web.json_response({"ok": True, "stopped": stopped})
    except TransferError as e:
        return _json_error(400, str(e))
    return _json_error(400, "action must be start or stop")


def _timeout(request: web.Request, longest: float) -> float:
    try:
        timeout = float(request.query.get("timeout", 3))
    except ValueError:
        raise web.HTTPBadRequest(text="timeout: seconds") from None
    if timeout != timeout:              # nan slips through min/max
        raise web.HTTPBadRequest(text="timeout: seconds")
    return min(max(timeout, 0.5), longest)


async def devices(request: web.Request) -> web.Response:
    d = request.app[DAEMON]
    if request.query.get("refresh"):
        await d.discover(_timeout(request, 15))
    return web.json_response(d.device_groups())


async def airplay(request: web.Request) -> web.Response:
    """AirPlay receivers and what they can do (screen, audio), from mDNS."""
    from finnshare.airplay_scan import scan
    timeout = _timeout(request, 10)
    d = request.app[DAEMON]
    return web.json_response(await scan(timeout, d.config.quickshare.mdns_addresses or None))


async def offers(request: web.Request) -> web.Response:
    return web.json_response([p.to_dict() for p in request.app[DAEMON].offers.values()])


async def answer_offer(request: web.Request) -> web.Response:
    body = await _json_body(request)
    if not isinstance(body.get("accept"), bool):
        return _json_error(400, "accept must be true or false")
    files = body.get("files")
    if files is not None and not (isinstance(files, list)
                                  and all(isinstance(f, str) for f in files)):
        return _json_error(400, "files must be a list of file ids")
    try:
        ok = request.app[DAEMON].answer(request.match_info["id"], body["accept"], files)
    except ValueError as e:
        return _json_error(400, str(e))
    if not ok:
        return _json_error(404, "no such pending offer")
    return web.json_response({"ok": True})


async def history(request: web.Request) -> web.Response:
    try:
        since = int(request.query.get("since", -1))
    except ValueError:
        return _json_error(400, "since: an event number")
    return web.json_response([e for e in request.app[DAEMON].history if e["seq"] > since])


async def jobs(request: web.Request) -> web.Response:
    return web.json_response(list(request.app[DAEMON].jobs.values()))


async def cancel_job(request: web.Request) -> web.Response:
    if not request.app[DAEMON].cancel_job(request.match_info["id"]):
        return _json_error(404, "no such running job")
    return web.json_response({"ok": True})


async def events(request: web.Request) -> web.StreamResponse:
    d = request.app[DAEMON]
    try:
        since = int(request.query.get("since", 0) or 0)
    except ValueError:
        return _json_error(400, "since: an event number")
    resp = web.StreamResponse(headers={"Content-Type": "text/event-stream",
                                       "Cache-Control": "no-store"})
    await resp.prepare(request)
    q = d.subscribe()
    try:
        for item in list(d.history):
            if item["seq"] > since:
                await resp.write(_sse(item))
        while True:
            try:
                item = await asyncio.wait_for(q.get(), 15)
            except TimeoutError:
                await resp.write(b": keep-alive\n\n")
                continue
            if item is None:            # daemon shutting down
                break
            if item["seq"] > since:
                await resp.write(_sse(item))
    except (ConnectionResetError, asyncio.CancelledError):
        pass
    finally:
        d.unsubscribe(q)
    return resp


def _sse(item: dict) -> bytes:
    return f"id: {item['seq']}\ndata: {json.dumps(item, default=str)}\n\n".encode()


async def _json_body(request: web.Request) -> dict:
    try:
        body = await request.json()
    except (json.JSONDecodeError, UnicodeDecodeError):
        raise web.HTTPBadRequest(text="invalid JSON") from None
    if not isinstance(body, dict):
        raise web.HTTPBadRequest(text="expected a JSON object")
    return body


def _paths(value) -> list[Path]:
    """A JSON "paths" value: a list of existing absolute paths (or nothing)."""
    if value is None:
        return []
    if not isinstance(value, list) or not all(isinstance(p, str) for p in value):
        raise ValueError("paths: a list of strings")
    paths = [Path(p).expanduser() for p in value]
    for p in paths:
        if not p.is_absolute() or not p.exists():
            raise ValueError(f"not an existing absolute path: {p}")
    return paths


async def send(request: web.Request) -> web.Response:
    d = request.app[DAEMON]
    try:
        if request.content_type.startswith("multipart/"):
            job = await _send_upload(request, d)
        else:
            body = await _json_body(request)
            paths = _paths(body.get("paths"))
            if not paths and not body.get("text"):
                return _json_error(400, "nothing to send")
            job = await d.send(_target(body.get("target")), paths,
                               text=body.get("text") or None, pin=body.get("pin") or None)
    except (TransferError, ValueError, KeyError) as e:
        return _json_error(400, str(e) or type(e).__name__)
    return web.json_response({"job": job})


def _target(value) -> dict:
    if isinstance(value, str):
        value = json.loads(value)
    if not isinstance(value, dict):
        raise ValueError("target must be an object")
    return value


async def _send_upload(request: web.Request, d: Daemon) -> str:
    """Send uploaded files; the top-level entries are sent, so dropped
    folders keep their structure."""
    job, root = d.new_upload_dir()
    try:
        fields, paths = await _receive_upload(request, root)
        if not paths and not fields.get("text"):
            raise ValueError("nothing to send")
        return await d.send(_target(fields.get("target")), paths,
                            text=fields.get("text") or None, pin=fields.get("pin") or None,
                            job=job, cleanup=root)
    except BaseException:
        shutil.rmtree(root, ignore_errors=True)
        raise


async def _receive_upload(request: web.Request, root: Path) -> tuple[dict[str, str], list[Path]]:
    """Store multipart files under root; returns the other fields and the
    top-level paths."""
    fields: dict[str, str] = {}
    top: list[str] = []
    rel_name: str | None = None
    reader = await request.multipart()
    while (part := await reader.next()) is not None:
        if part.name == "file":
            rel = safe_relative_path(rel_name or part.filename or "unnamed")
            rel_name = None
            dest = unique_path(root / rel)
            dest.parent.mkdir(parents=True, exist_ok=True)
            with open(dest, "xb") as f:
                while chunk := await part.read_chunk(1 << 20):
                    f.write(chunk)
            first = dest.relative_to(root).parts[0]
            if first not in top:
                top.append(first)
        elif part.name == "path":
            rel_name = await part.text()
        else:
            fields[part.name] = await part.text()
    return fields, [root / t for t in top]


async def share_get(request: web.Request) -> web.Response:
    return web.json_response(request.app[DAEMON].share_status())


async def share_stop(request: web.Request) -> web.Response:
    if not await request.app[DAEMON].stop_share():
        return _json_error(404, "nothing shared")
    return web.json_response({"ok": True})


async def share_start(request: web.Request) -> web.Response:
    """Like /api/send, without target; options: pin ("" = random, PIN),
    no_pin (true), minutes, https (true)."""
    d = request.app[DAEMON]
    if not d.config.daemon.browser_download_qr:
        return _json_error(403, "browser download via QR is disabled")
    try:
        if request.content_type.startswith("multipart/"):
            _, root = d.new_upload_dir()
            try:
                opts, paths = await _receive_upload(request, root)
                result = await d.start_share(paths, **_share_options(opts), cleanup=root)
            except BaseException:
                shutil.rmtree(root, ignore_errors=True)
                raise
        else:
            opts = await _json_body(request)
            paths = _paths(opts.get("paths"))
            if not paths:
                return _json_error(400, "nothing to share")
            result = await d.start_share(paths, **_share_options(opts))
    except (TransferError, ValueError, OSError) as e:
        return _json_error(400, str(e) or type(e).__name__)
    return web.json_response(result)


def _share_options(opts: dict) -> dict:
    no_pin = opts.get("no_pin") in (True, "1", "true")
    pin = str(opts.get("pin") or "")
    if pin and not (pin.isdigit() and 4 <= len(pin) <= 12):
        raise ValueError("PIN: 4 to 12 digits")
    try:
        minutes = float(opts.get("minutes") or 15)
    except (TypeError, ValueError):
        raise ValueError("minutes: a number") from None
    if not 0 < minutes <= 24 * 60:
        raise ValueError("minutes: more than 0, at most 1440")
    address = str(opts.get("address") or "") or None
    if address:
        try:
            ipaddress.ip_address(address)
        except ValueError:
            raise ValueError("address: an IP address") from None
    https = opts.get("https") in (True, "1", "true")
    return {"pin": None if no_pin else pin, "minutes": minutes, "address": address,
            "https": https}


async def selection_get(request: web.Request) -> web.Response:
    return web.json_response({"paths": request.app[DAEMON].selection})


async def selection_add(request: web.Request) -> web.Response:
    d = request.app[DAEMON]
    body = await _json_body(request)
    try:
        paths = _paths(body.get("paths"))
    except ValueError as e:
        return _json_error(400, str(e))
    if not paths:
        return _json_error(400, "paths: a non-empty list")
    d.select(paths)
    return web.json_response({"paths": d.selection})


async def selection_clear(request: web.Request) -> web.Response:
    request.app[DAEMON].clear_selection()
    return web.json_response({"paths": []})


async def show_ui(request: web.Request) -> web.Response:
    request.app[DAEMON].emit("show_ui")
    return web.json_response({})



# -- browser pairing bridge ------------------------------------------------

async def bridge_pair_start(request: web.Request) -> web.Response:
    d = request.app[DAEMON]
    body = {}
    if request.can_read_body:
        try:
            data = await request.json()
            if isinstance(data, dict):
                body = data
        except (json.JSONDecodeError, UnicodeDecodeError):
            return _json_error(400, "invalid JSON")
    try:
        minutes = int(body.get("minutes", 10))
    except (TypeError, ValueError):
        return _json_error(400, "minutes: a number")
    result = d.bridge.start_pairing(minutes)
    port = request.app[WEB_PORT][0]
    url = f"http://127.0.0.1:{port}/pair#code={result['code']}"
    from finnshare.backends.quickshare.qr import svg_qr
    return web.json_response({**result, "url": url, "svg": svg_qr(url)})


async def bridge_pair_pending(request: web.Request) -> web.Response:
    return web.json_response(request.app[DAEMON].bridge.status())


async def bridge_pair_decide(request: web.Request) -> web.Response:
    d = request.app[DAEMON]
    try:
        body = await _json_body(request)
    except web.HTTPBadRequest as e:
        return _json_error(400, e.reason)
    request_id = body.get("request_id")
    allow = body.get("allow")
    if not isinstance(request_id, str) or not isinstance(allow, bool):
        return _json_error(400, "request_id and allow (bool) required")
    minutes = body.get("minutes")
    if minutes is not None:
        try:
            minutes = int(minutes)
        except (TypeError, ValueError):
            return _json_error(400, "minutes: a number")
    try:
        result = d.bridge.decide(request_id, allow, minutes)
    except BridgeError as e:
        return _json_error(404, str(e))
    return web.json_response(result)


async def bridge_revoke(request: web.Request) -> web.Response:
    d = request.app[DAEMON]
    body = {}
    if request.can_read_body:
        try:
            data = await request.json()
            if isinstance(data, dict):
                body = data
        except (json.JSONDecodeError, UnicodeDecodeError):
            return _json_error(400, "invalid JSON")
    token = body.get("token") if isinstance(body.get("token"), str) else None
    return web.json_response({"revoked": d.bridge.revoke(token)})


async def _bridge_origin(request: web.Request) -> str:
    return request.headers.get("Origin") or "local"


async def bridge_request(request: web.Request) -> web.Response:
    d = request.app[DAEMON]
    try:
        body = await _json_body(request)
    except web.HTTPBadRequest as e:
        return _json_error(400, e.reason)
    browser = body.get("browser") or request.headers.get("User-Agent", "Browser")
    try:
        result = await d.bridge.request(body.get("code", ""), str(browser),
                                        await _bridge_origin(request))
    except BridgeError as e:
        return _json_error(403, str(e))
    status = 200 if result.get("allowed") else 403
    return web.json_response(result, status=status)


async def bridge_session_status(request: web.Request) -> web.Response:
    sess = _bridge_session(request)
    if sess is None:
        return _json_error(401, "bridge token required")
    return web.json_response({"browser": sess.browser, "origin": sess.origin,
                              "created": sess.created, "expires": sess.expires,
                              "jobs": sorted(sess.jobs)})


async def bridge_logout(request: web.Request) -> web.Response:
    sess = _bridge_session(request)
    if sess is None:
        return _json_error(401, "bridge token required")
    request.app[DAEMON].bridge.revoke(sess.token)
    return web.json_response({"ok": True})


async def bridge_devices(request: web.Request) -> web.Response:
    if _bridge_session(request) is None:
        return _json_error(401, "bridge token required")
    d = request.app[DAEMON]
    if request.query.get("refresh"):
        await d.discover(_timeout(request, 15))
    return web.json_response(d.device_groups())


async def bridge_send(request: web.Request) -> web.Response:
    sess = _bridge_session(request)
    if sess is None:
        return _json_error(401, "bridge token required")
    d = request.app[DAEMON]
    if not request.content_type.startswith("multipart/"):
        return _json_error(400, "multipart upload required (no local paths)")
    job, root = d.new_upload_dir()
    try:
        fields, paths = await _receive_upload(request, root)
        if not paths and not fields.get("text"):
            raise ValueError("nothing to send")
        job = await d.send(_target(fields.get("target")), paths,
                           text=fields.get("text") or None,
                           pin=fields.get("pin") or None,
                           job=job, cleanup=root)
    except (TransferError, ValueError, KeyError, json.JSONDecodeError) as e:
        shutil.rmtree(root, ignore_errors=True)
        return _json_error(400, str(e) or type(e).__name__)
    except BaseException:
        shutil.rmtree(root, ignore_errors=True)
        raise
    sess.jobs.add(job)
    return web.json_response({"job": job})


async def bridge_job(request: web.Request) -> web.Response:
    sess = _bridge_session(request)
    if sess is None:
        return _json_error(401, "bridge token required")
    job = request.match_info["id"]
    if job not in sess.jobs:
        return _json_error(404, "no such bridge job")
    info = request.app[DAEMON].jobs.get(job)
    if info is None:
        return _json_error(404, "job expired")
    return web.json_response(info)


def build_app(daemon: Daemon, token: str) -> web.Application:
    app = web.Application(middlewares=[guard])
    app[DAEMON] = daemon
    app[TOKEN] = token
    app[WEB_PORT] = [0]

    async def end_streams(app):
        daemon.close_subscribers()
    app.on_shutdown.append(end_streams)
    app.add_routes([
        web.get("/", _static),
        web.get("/pair", _pair_page),
        web.get("/{name:(app\\.js|style\\.css|pair\\.js)}", _static),
        web.get("/fonts/{name:(FixelText-Regular\\.woff2|FixelText-Medium\\.woff2|FixelText-SemiBold\\.woff2|FixelDisplay-Medium\\.woff2|FixelDisplay-SemiBold\\.woff2)}", _font),
        web.get("/api/status", status),
        web.get("/api/settings", settings_get),
        web.patch("/api/settings", settings_patch),
        web.get("/api/capabilities", capabilities_get),
        web.get("/api/diagnostics", diagnostics_get),
        web.get("/api/paired", paired_get),
        web.post("/api/paired", paired_post),
        web.delete("/api/paired/{id}", paired_delete),
        web.get("/api/devices", devices),
        web.get("/api/airplay", airplay),
        web.get("/api/airplay/senders", airplay_senders),
        web.get("/api/airplay/mirror", airplay_mirror),
        web.post("/api/airplay/mirror", airplay_mirror),
        web.post("/api/airplay/speakers", airplay_speakers),
        web.get("/api/airplay/receiver", airplay_receiver),
        web.post("/api/airplay/receiver", airplay_receiver),
        web.get("/api/offers", offers),
        web.post("/api/offers/{id}", answer_offer),
        web.get("/api/history", history),
        web.delete("/api/history", history_clear),
        web.get("/api/events", events),
        web.get("/api/jobs", jobs),
        web.post("/api/jobs/{id}/cancel", cancel_job),
        web.post("/api/send", send),
        web.get("/api/share", share_get),
        web.post("/api/share", share_start),
        web.delete("/api/share", share_stop),
        web.get("/api/selection", selection_get),
        web.post("/api/selection", selection_add),
        web.delete("/api/selection", selection_clear),
        web.post("/api/show", show_ui),
        web.post("/api/bridge/request", bridge_request),
        web.get("/api/bridge/session", bridge_session_status),
        web.post("/api/bridge/logout", bridge_logout),
        web.get("/api/bridge/devices", bridge_devices),
        web.post("/api/bridge/send", bridge_send),
        web.get("/api/bridge/job/{id}", bridge_job),
        web.post("/api/bridge/admin/pair/start", bridge_pair_start),
        web.get("/api/bridge/admin/pair/pending", bridge_pair_pending),
        web.post("/api/bridge/admin/pair/decide", bridge_pair_decide),
        web.post("/api/bridge/admin/revoke", bridge_revoke),
    ])
    return app
