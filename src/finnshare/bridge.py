"""Short-lived browser <-> FinnShare daemon pairing sessions.

Security model:
* A pairing code is 6 digits, single-use, expires after 2 minutes (120 s).
* A browser requests access with the code; the request stays pending until a
  local user explicitly allows or denies it (CLI prompt or web UI button).
* Only after approval is a random session token issued (default 10 minutes).
  The token is kept in memory only, sent as `X-FinnShare-Bridge` header and
  scoped to bridge endpoints (devices, uploaded-file send, job status).
* Bridge sending only accepts uploaded multipart files; it can never ask the
  daemon to read arbitrary local paths.
* Failed code guesses are rate-limited and invalidate the code after 10 tries.
"""

from __future__ import annotations

import asyncio
import hmac
import secrets
import time
from dataclasses import dataclass, field


class BridgeError(Exception):
    pass


@dataclass
class BridgeRequest:
    id: str
    browser: str
    origin: str
    created: float
    minutes: int
    future: asyncio.Future
    decided: bool = False


@dataclass
class BridgeSession:
    token: str
    browser: str
    origin: str
    created: float
    expires: float
    jobs: set[str] = field(default_factory=set)


class BridgeManager:
    def __init__(self, emit=None, clock=time.time):
        self._emit = emit or (lambda event, **kw: None)
        self._clock = clock
        self._code: str | None = None
        self._code_expires = 0.0
        self._code_minutes = 10
        self._failed = 0
        self._requests: dict[str, BridgeRequest] = {}
        self._sessions: dict[str, BridgeSession] = {}

    # -- cleanup ----------------------------------------------------------

    def _cleanup(self) -> None:
        now = self._clock()
        if self._code and self._code_expires <= now:
            self._code = None
        for sid, req in list(self._requests.items()):
            if not req.future.done() and req.created + 120 <= now:
                req.decided = True
                req.future.set_result({"allowed": False, "reason": "expired"})
            if req.decided and (req.future.done() or req.created + 180 <= now):
                self._requests.pop(sid, None)
        for token, sess in list(self._sessions.items()):
            if sess.expires <= now:
                self._sessions.pop(token, None)
                self._emit("bridge_revoked", browser=sess.browser,
                           origin=sess.origin, reason="expired")

    # -- pairing ----------------------------------------------------------

    def start_pairing(self, minutes: int = 10) -> dict:
        self._cleanup()
        minutes = max(1, min(60, int(minutes)))
        self._code = f"{secrets.randbelow(1_000_000):06d}"
        self._code_expires = self._clock() + 120
        self._code_minutes = minutes
        self._failed = 0
        return {"code": self._code, "expires": self._code_expires,
                "code_ttl": 120, "minutes": minutes}

    async def request(self, code: str, browser: str, origin: str = "") -> dict:
        self._cleanup()
        if not isinstance(code, str) or not code.strip():
            raise BridgeError("pairing code required")
        if self._code is None:
            raise BridgeError("no active pairing code")
        if not hmac.compare_digest(code.strip(), self._code):
            self._failed += 1
            if self._failed >= 10:
                self._code = None
            raise BridgeError("pairing code invalid or expired")
        # Consume the code immediately (single use) before waiting.
        self._code = None
        self._failed = 0
        req_id = secrets.token_hex(8)
        fut = asyncio.get_running_loop().create_future()
        req = BridgeRequest(req_id, str(browser or "Browser")[:120],
                            str(origin or "local")[:200], self._clock(),
                            self._code_minutes, fut)
        self._requests[req_id] = req
        self._emit("bridge_pair_requested", request_id=req_id,
                   browser=req.browser, origin=req.origin)
        try:
            result = await asyncio.wait_for(asyncio.shield(fut), 90)
        except TimeoutError:
            req.decided = True
            self._requests.pop(req_id, None)
            raise BridgeError("pairing request was not confirmed") from None
        self._requests.pop(req_id, None)
        return result

    def decide(self, request_id: str, allow: bool, minutes: int | None = None) -> dict:
        self._cleanup()
        req = self._requests.get(request_id)
        if req is None or req.decided:
            raise BridgeError("no such pending pairing request")
        req.decided = True
        if not allow:
            if not req.future.done():
                req.future.set_result({"allowed": False})
            self._emit("bridge_denied", browser=req.browser, origin=req.origin)
            return {"allowed": False}
        ttl_minutes = max(1, min(60, int(minutes or req.minutes)))
        token = secrets.token_urlsafe(32)
        now = self._clock()
        sess = BridgeSession(token=token, browser=req.browser, origin=req.origin,
                             created=now, expires=now + ttl_minutes * 60)
        self._sessions[token] = sess
        result = {"allowed": True, "token": token, "expires": sess.expires,
                  "minutes": ttl_minutes}
        if not req.future.done():
            req.future.set_result(result)
        self._emit("bridge_paired", browser=req.browser, origin=req.origin,
                   minutes=ttl_minutes)
        return {"allowed": True, "browser": req.browser, "origin": req.origin,
                "expires": sess.expires, "minutes": ttl_minutes}

    # -- sessions ---------------------------------------------------------

    def authorize(self, token: str | None, origin: str | None = None) -> BridgeSession | None:
        self._cleanup()
        if not token:
            return None
        sess = self._sessions.get(token)
        if sess is None:
            return None
        if origin and not (origin == sess.origin or origin.startswith("http://127.0.0.1")
                           or origin.startswith("http://localhost")):
            return None
        return sess

    def revoke(self, token: str | None = None) -> int:
        self._cleanup()
        if token is None:
            n = len(self._sessions)
            for sess in self._sessions.values():
                self._emit("bridge_revoked", browser=sess.browser,
                           origin=sess.origin, reason="admin")
            self._sessions.clear()
            return n
        sess = self._sessions.pop(token, None)
        if sess is None:
            return 0
        self._emit("bridge_revoked", browser=sess.browser, origin=sess.origin,
                   reason="logout")
        return 1

    def status(self) -> dict:
        self._cleanup()
        now = self._clock()
        return {
            "pairing_active": self._code is not None,
            "pairing_expires": self._code_expires if self._code else None,
            "pending": [
                {"request_id": r.id, "browser": r.browser, "origin": r.origin,
                 "created": r.created, "minutes": r.minutes}
                for r in self._requests.values() if not r.decided],
            "sessions": [
                {"browser": s.browser, "origin": s.origin, "created": s.created,
                 "expires": s.expires, "expires_in": max(0, int(s.expires - now))}
                for s in self._sessions.values()],
        }
