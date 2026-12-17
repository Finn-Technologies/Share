"""Browser <-> FinnShare pairing bridge: one-time code, explicit confirmation,
short-lived token, scoped upload-only send endpoint, CORS/rate limits."""

import asyncio
import json

import aiohttp
import pytest

from conftest import WINDOWS
from finnshare.bridge import BridgeError, BridgeManager
from finnshare.daemon import run


async def test_bridge_manager_single_use_code_and_rate_limit():
    events = []
    clock = [1000.0]
    bm = BridgeManager(emit=lambda e, **kw: events.append(e), clock=lambda: clock[0])
    p = bm.start_pairing(5)
    assert len(p["code"]) == 6 and p["code"].isdigit()

    for _ in range(9):
        with pytest.raises(BridgeError):
            await bm.request("000000" if p["code"] != "000000" else "111111", "b")
    # 10th wrong guess invalidates the code
    with pytest.raises(BridgeError):
        await bm.request("999999" if p["code"] != "999999" else "888888", "b")
    with pytest.raises(BridgeError):
        await bm.request(p["code"], "b")


async def test_bridge_manager_approval_deny_and_expiry():
    clock = [5000.0]
    bm = BridgeManager(clock=lambda: clock[0])
    p = bm.start_pairing(5)
    task = asyncio.ensure_future(bm.request(p["code"], "Firefox", "http://127.0.0.1:1"))
    for _ in range(50):
        if bm.status()["pending"]:
            break
        await asyncio.sleep(0.01)
    req = bm.status()["pending"][0]
    # code is single use immediately
    with pytest.raises(BridgeError):
        await bm.request(p["code"], "Other")
    res = bm.decide(req["request_id"], True, minutes=5)
    assert res["allowed"] is True and res["minutes"] == 5
    result = await task
    token = result["token"]
    assert bm.authorize(token).browser == "Firefox"
    assert bm.authorize(token, "https://evil.example") is None
    assert bm.authorize("wrong") is None
    assert bm.revoke(token) == 1
    assert bm.authorize(token) is None

    p2 = bm.start_pairing(2)
    task2 = asyncio.ensure_future(bm.request(p2["code"], "Edge", "local"))
    for _ in range(50):
        if bm.status()["pending"]:
            break
        await asyncio.sleep(0.01)
    req2 = bm.status()["pending"][0]
    bm.decide(req2["request_id"], False)
    assert (await task2)["allowed"] is False

    # expiry uses the injected clock
    bm2 = BridgeManager(clock=lambda: clock[0])
    p3 = bm2.start_pairing(1)
    assert p3["code"]
    clock[0] += 121
    with pytest.raises(BridgeError, match="no active pairing code"):
        await bm2.request(p3["code"], "b")


@pytest.fixture
async def daemon_bridge(make_config, tmp_path, monkeypatch):
    monkeypatch.setenv("XDG_RUNTIME_DIR", str(tmp_path / "rt"))
    (tmp_path / "rt").mkdir(mode=0o700)
    cfg = make_config("bridgepc")
    cfg.quickshare.bind = "127.0.0.1"
    cfg.daemon.web_port = 0
    started = asyncio.get_running_loop().create_future()
    stop = asyncio.Event()
    task = asyncio.ensure_future(run(cfg, notifications=False, started=started, stop=stop))
    url = await asyncio.wait_for(asyncio.shield(started), 10)
    base, token = url.split("/#t=")
    base = base.rstrip("/")
    try:
        yield cfg, base, token
    finally:
        stop.set()
        await asyncio.wait_for(task, 10)


async def test_pairing_flow_over_http(daemon_bridge):
    cfg, base, token = daemon_bridge
    origin = base
    headers = {"X-FinnShare-Token": token}
    async with aiohttp.ClientSession() as s:
        # /pair page and script need no daemon token
        async with s.get(base + "/pair") as r:
            assert r.status == 200 and "pair.js" in await r.text()
        async with s.get(base + "/pair.js") as r:
            assert r.status == 200

        # admin endpoint requires the daemon token
        async with s.post(base + "/api/bridge/admin/pair/start", json={}) as r:
            assert r.status == 401
        async with s.post(base + "/api/bridge/admin/pair/start", json={"minutes": 5},
                          headers=headers) as r:
            assert r.status == 200
            data = await r.json()
        code = data["code"]
        assert data["url"].endswith(f"/pair#code={code}")
        assert data["svg"].lstrip().startswith("<svg")

        # disallowed origin is refused, allowed loopback origin gets CORS
        async with s.options(base + "/api/bridge/request",
                             headers={"Origin": "https://evil.example",
                                      "Access-Control-Request-Method": "POST"}) as r:
            assert r.status == 403
        async with s.options(base + "/api/bridge/request",
                             headers={"Origin": origin,
                                      "Access-Control-Request-Method": "POST"}) as r:
            assert r.status == 204
            assert r.headers.get("Access-Control-Allow-Origin") == origin
            assert "X-FinnShare-Bridge" in r.headers.get("Access-Control-Allow-Headers", "")

        # wrong code refused
        async with s.post(base + "/api/bridge/request",
                          json={"code": "000000" if code != "000000" else "111111"},
                          headers={"Origin": origin}) as r:
            assert r.status == 403

        # browser request long-polls; local user explicitly allows it
        req_task = asyncio.ensure_future(s.post(base + "/api/bridge/request",
                                                json={"code": code, "browser": "TestBrowser"},
                                                headers={"Origin": origin}))
        request_id = None
        for _ in range(100):
            async with s.get(base + "/api/bridge/admin/pair/pending", headers=headers) as r:
                st = await r.json()
            if st["pending"]:
                request_id = st["pending"][0]["request_id"]
                assert st["pending"][0]["browser"] == "TestBrowser"
                assert st["pending"][0]["origin"] == origin
                break
            await asyncio.sleep(0.05)
        assert request_id
        async with s.post(base + "/api/bridge/admin/pair/decide",
                          json={"request_id": request_id, "allow": True, "minutes": 3},
                          headers=headers) as r:
            assert r.status == 200
            decided = await r.json()
            assert decided["allowed"] is True and "token" not in decided
        async with await asyncio.wait_for(req_task, 5) as r:
            assert r.status == 200
            assert r.headers.get("Access-Control-Allow-Origin") == origin
            result = await r.json()
        assert result["allowed"] is True and result["token"]

        bridge_headers = {"X-FinnShare-Bridge": result["token"], "Origin": origin}
        # authorized session info
        async with s.get(base + "/api/bridge/session", headers=bridge_headers) as r:
            assert r.status == 200
            info = await r.json()
            assert info["browser"] == "TestBrowser"
        # missing/wrong bridge token
        async with s.get(base + "/api/bridge/devices") as r:
            assert r.status == 401
        async with s.get(base + "/api/bridge/devices",
                         headers={"X-FinnShare-Bridge": "wrong"}) as r:
            assert r.status == 401
        # devices list
        async with s.get(base + "/api/bridge/devices", headers=bridge_headers) as r:
            assert r.status == 200
            assert isinstance(await r.json(), list)
        # local paths are refused: bridge only accepts uploaded multipart files
        async with s.post(base + "/api/bridge/send", headers=bridge_headers,
                          json={"paths": ["/etc/passwd"], "target": {}}) as r:
            assert r.status == 400
            assert "multipart" in (await r.json())["error"]
        # upload and send to an unreachable target -> job fails cleanly
        form = aiohttp.FormData()
        form.add_field("target", json.dumps({"protocol": "quickshare",
                                             "address": "127.0.0.1", "port": 9}))
        form.add_field("file", b"hello bridge", filename="hello.txt",
                       content_type="text/plain")
        async with s.post(base + "/api/bridge/send", headers=bridge_headers,
                          data=form) as r:
            assert r.status == 200
            job = (await r.json())["job"]
        state = None
        for _ in range(200):
            async with s.get(base + f"/api/bridge/job/{job}", headers=bridge_headers) as r:
                assert r.status == 200
                state = (await r.json())["state"]
            if state in ("failed", "done", "cancelled"):
                break
            await asyncio.sleep(0.05)
        assert state == "failed"
        # unknown job is not exposed
        async with s.get(base + "/api/bridge/job/doesnotexist",
                         headers=bridge_headers) as r:
            assert r.status == 404
        # logout invalidates the token
        async with s.post(base + "/api/bridge/logout", headers=bridge_headers) as r:
            assert r.status == 200
        async with s.get(base + "/api/bridge/session", headers=bridge_headers) as r:
            assert r.status == 401
