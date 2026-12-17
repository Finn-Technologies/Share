"""Quick Share rqs_lib bridge adapter, with a fake bridge process."""

import asyncio
import json
import sys

import pytest

from finnshare import config as config_mod
from finnshare.backends import create_backends
from finnshare.backends import quickshare_rqs as rqs
from finnshare.core import Device, TransferError

pytestmark = pytest.mark.skipif(sys.platform != "linux", reason="bridge test uses POSIX script")


@pytest.fixture
def fake_bridge(tmp_path, monkeypatch):
    script = tmp_path / "finnshare-rqs-bridge"
    log = tmp_path / "bridge.log"
    script.write_text('''#!/usr/bin/env python3
import sys, os, json
args = sys.argv[1:]
log = os.environ.get("FAKE_BRIDGE_LOG")
def note(s):
    if log:
        open(log, "a").write(s + "\\n")
def emit(o):
    print(json.dumps(o), flush=True)
invisible = "--invisible" in args
emit({"type": "ready", "port": 4343 if invisible else 4242})
if os.environ.get("FAKE_BRIDGE_OFFER"):
    emit({"type": "offer", "id": "t1", "from": "Pixel 9",
          "files": ["foto.jpg"], "text": None, "total_size": 123, "pin": "42"})
for line in sys.stdin:
    try:
        cmd = json.loads(line)
    except ValueError:
        continue
    name = cmd.get("cmd")
    if name == "discover":
        dev = {"id": "p1", "name": "Pixel 9", "address": "127.0.0.1", "port": 5555,
               "device_type": "Phone", "transport": "lan"}
        emit({"type": "device", "device": dev})
        emit({"type": "devices", "devices": [dev]})
    elif name == "send":
        note("send " + json.dumps({k: cmd.get(k) for k in
                                   ("id", "address", "port", "files", "ble")}))
        emit({"type": "event", "event": "progress", "job": cmd["id"],
              "file": "x.txt", "done": 5, "size": 10})
        emit({"type": "event", "event": "done", "job": cmd["id"], "files": 1})
    elif name == "accept":
        note("accept " + json.dumps({"id": cmd["id"], "accept": cmd["accept"]}))
        if cmd["accept"]:
            emit({"type": "event", "event": "file_received", "file": "foto.jpg",
                  "path": "/tmp/inbox/foto.jpg"})
            emit({"type": "event", "event": "session_done", "files": 1})
    elif name == "stop":
        break
''')
    script.chmod(0o755)
    log.write_text("")
    monkeypatch.setenv("FINNSHARE_RQS_BRIDGE", str(script))
    monkeypatch.setenv("FAKE_BRIDGE_LOG", str(log))
    return script, log


async def test_capabilities_and_missing_bridge(make_config, monkeypatch, tmp_path):
    cfg = make_config("pc")
    b = rqs.QuickShareRqsBackend(cfg)
    caps = b.capabilities()
    assert caps["protocol"] == "quickshare"
    assert caps["stability"] == "experimental"
    assert "WIFI_DIRECT" in caps["transports"]
    monkeypatch.delenv("FINNSHARE_RQS_BRIDGE", raising=False)
    monkeypatch.setattr(rqs, "bridge_path", lambda: None)
    with pytest.raises(TransferError, match="tools/build-rqs-bridge.sh"):
        await b.start()


def test_engine_selection(make_config, monkeypatch):
    cfg = make_config("pc")
    monkeypatch.setattr(rqs, "bridge_path", lambda: "/bin/true")
    cfg.quickshare.engine = "baseline"
    assert create_backends(cfg, "quickshare")[0].engine == "baseline"
    cfg.quickshare.engine = "rqs"
    assert create_backends(cfg, "quickshare")[0].engine == "rqs"
    cfg.quickshare.engine = "auto"
    assert create_backends(cfg, "quickshare")[0].engine == "rqs"
    monkeypatch.setattr(rqs, "bridge_path", lambda: None)
    assert create_backends(cfg, "quickshare")[0].engine == "baseline"
    with pytest.raises(ValueError):
        config_mod.Config.from_dict({"quickshare": {"engine": "bogus"}})


async def test_discover_send_and_stop(make_config, fake_bridge, tmp_path):
    script, log = fake_bridge
    cfg = make_config("pc")
    b = rqs.QuickShareRqsBackend(cfg)
    devices = await b.discover(0.2)
    assert [d.name for d in devices] == ["Pixel 9"]
    assert b.port == 4343          # temporary invisible discovery bridge
    events = []
    await b.start(lambda o: asyncio.sleep(0, set()), lambda e, d: events.append((e, d)))
    assert b.port == 4242
    src = tmp_path / "x.txt"
    src.write_bytes(b"x" * 10)
    dev = Device(protocol="quickshare", id="p1", name="Pixel 9",
                 address="127.0.0.1", port=5555)
    await b.send(dev, [src], lambda e, d: events.append((e, d)))
    assert any(e[0] == "progress" for e in events)
    assert any(e[0] == "done" for e in events)
    await b.stop()
    lines = log.read_text().splitlines()
    send = next(json.loads(x[5:]) for x in lines if x.startswith("send "))
    assert send["address"] == "127.0.0.1" and send["port"] == 5555
    assert send["files"] == [str(src)] and send["ble"] is False


async def test_offer_is_confirmed_and_events_forwarded(make_config, fake_bridge, monkeypatch):
    script, log = fake_bridge
    monkeypatch.setenv("FAKE_BRIDGE_OFFER", "1")
    cfg = make_config("pc")
    b = rqs.QuickShareRqsBackend(cfg)
    seen_offers = []
    events = []

    async def on_offer(offer):
        seen_offers.append(offer)
        return {f.id for f in offer.files}

    await b.start(on_offer, lambda e, d: events.append((e, d)))
    for _ in range(50):
        if any(x.startswith("accept ") for x in log.read_text().splitlines()):
            break
        await asyncio.sleep(0.05)
    assert seen_offers and seen_offers[0].sender_name == "Pixel 9"
    assert seen_offers[0].total_size == 123
    assert any(e == "file_received" for e, _ in events)
    accept = next(json.loads(x[7:]) for x in log.read_text().splitlines()
                  if x.startswith("accept "))
    assert accept == {"id": "t1", "accept": True}
    await b.stop()
