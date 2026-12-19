"""V1 system-integration API: settings, capabilities, diagnostics, paired peers."""

import asyncio
import json

import pytest

from finnshare.config import Config, apply_patch, affected_protocols
from finnshare.core import IncomingOffer, OfferFile
from finnshare.daemon.service import Daemon
from finnshare.paired import PairedStore

from test_daemon import daemon, daemon_cfg, get, post  # noqa: F401


def test_v1_defaults_are_safe():
    cfg = Config()
    assert cfg.enabled is True
    assert cfg.visible_at_lock_screen is False
    assert cfg.daemon.background_receive is True
    assert cfg.daemon.internet_p2p is True
    assert cfg.daemon.relay_fallback == "ask"
    assert cfg.daemon.auto_accept_paired is False
    assert cfg.daemon.open_download_after_transfer is False
    assert cfg.daemon.browser_download_qr is True
    assert cfg.daemon.web_share_url == "https://finn-technologies.github.io/Share/"


def test_apply_patch_validates_and_persists(tmp_path):
    cfg = Config()
    cfg.config_path = tmp_path / "config.toml"
    patched = apply_patch(cfg, {
        "alias": "Desk",
        "enabled": False,
        "daemon": {"relay_fallback": "never", "auto_accept_paired": True,
                   "web_share_url": "https://share.example/"},
        "quickshare": {"enabled": False},
    })
    assert patched.alias == "Desk" and patched.enabled is False
    assert patched.daemon.relay_fallback == "never"
    assert patched.daemon.auto_accept_paired is True
    assert patched.daemon.web_share_url == "https://share.example/"
    assert affected_protocols(cfg.to_dict(), patched.to_dict()) >= {
        "quickshare", "localsend", "airdrop"}
    patched.save()
    loaded = Config.load(tmp_path / "config.toml")
    assert loaded.enabled is False and loaded.daemon.relay_fallback == "never"
    with pytest.raises(ValueError, match="unknown setting"):
        apply_patch(cfg, {"daemon": {"nope": True}})
    with pytest.raises(ValueError, match="relay_fallback"):
        apply_patch(cfg, {"daemon": {"relay_fallback": "always"}})
    with pytest.raises(ValueError, match="must be true or false"):
        apply_patch(cfg, {"enabled": "yes"})
    with pytest.raises(ValueError, match="unique list"):
        apply_patch(cfg, {"prefer": ["localsend", "localsend"]})


def test_paired_store_requires_cryptographic_identity(tmp_path):
    store = PairedStore(tmp_path / "paired.json")
    assert store.list() == []
    with pytest.raises(ValueError, match="fingerprint"):
        store.add({"id": "x", "name": "Phone"})
    rec = store.add({"id": "p1", "name": "Phone", "fingerprint": "sha256:abc"})
    assert rec["fingerprint"] == "sha256:abc"
    assert store.find_by_fingerprint("sha256:abc")["name"] == "Phone"
    assert store.revoke("p1") and store.list() == []
    assert not store.revoke("p1")


async def test_auto_accept_only_for_paired_fingerprint(make_config, tmp_path):
    cfg = make_config("pc")
    cfg.config_path = tmp_path / "config.toml"
    cfg.daemon.accept = "ask"
    cfg.daemon.auto_accept_paired = True
    d = Daemon(cfg, backends=[])
    d.add_paired({"id": "p1", "name": "Laptop", "fingerprint": "fp-1"})
    offer = IncomingOffer("wireweave", "Laptop", "203.0.113.4",
                          [OfferFile("0", "a.txt", 3)], peer_fingerprint="fp-1")
    accepted = await d._handle_offer("wireweave", offer)
    assert accepted == {"0"}
    # A display name alone is never enough.
    stranger = IncomingOffer("wireweave", "Laptop", "203.0.113.5",
                             [OfferFile("0", "a.txt", 3)], peer_fingerprint="fp-2")
    task = asyncio.ensure_future(d._handle_offer("wireweave", stranger))
    await asyncio.sleep(0)
    assert d.offers  # waiting for explicit user approval
    for p in list(d.offers.values()):
        p.future.set_result(set())
    assert await task == set()


async def test_background_receive_and_lock_screen_reject_offers(make_config, tmp_path,
                                                               monkeypatch):
    cfg = make_config("pc")
    cfg.config_path = tmp_path / "config.toml"
    cfg.daemon.background_receive = False
    d = Daemon(cfg, backends=[])
    offer = IncomingOffer("quickshare", "Phone", "10.0.0.2", [OfferFile("0", "a", 1)])
    assert await d._handle_offer("quickshare", offer) == set()
    assert any(e["event"] == "offer_rejected" and e["reason"] == "background receive disabled"
               for e in d.history)
    cfg.daemon.background_receive = True
    monkeypatch.setenv("FINN_SCREEN_LOCKED", "1")
    assert await d._handle_offer("quickshare", offer) == set()
    assert any(e["event"] == "offer_rejected" and e["reason"] == "screen locked"
               for e in d.history)


async def test_settings_capabilities_diagnostics_api(daemon):
    cfg, _url, sess = daemon
    cfg.config_path = cfg.state_dir.parent / "config.toml"
    status, body = await get(sess, "/api/settings")
    assert status == 200 and body["enabled"] is True
    assert body["daemon"]["relay_fallback"] == "ask"
    assert "pin" not in body["localsend"]

    async with sess.patch("/api/settings", json={
            "alias": "Desk", "daemon": {"background_receive": False},
            "quickshare": {"enabled": False}}) as r:
        assert r.status == 200
        data = await r.json()
        assert data["settings"]["alias"] == "Desk"
        assert data["settings"]["daemon"]["background_receive"] is False
        assert "localsend" in data["restarted"]
        assert "quickshare" not in data["restarted"]
        assert not any("airdrop" in warning for warning in data["warnings"])
    assert "quickshare" not in (await get(sess, "/api/status"))[1]["protocols"]
    saved = Config.load(cfg.config_path)
    assert saved.alias == "Desk" and saved.quickshare.enabled is False
    # Unknown / invalid settings are rejected without changing state.
    async with sess.patch("/api/settings", json={"daemon": {"relay_fallback": "x"}}) as r:
        assert r.status == 400
    async with sess.patch("/api/settings", json={"nope": 1}) as r:
        assert r.status == 400

    status, caps = await get(sess, "/api/capabilities")
    assert status == 200 and "localsend" in caps["protocols"]
    assert caps["internet_p2p"]["available"] is False
    status, diag = await get(sess, "/api/diagnostics")
    assert status == 200 and diag["version"]
    assert "fake" not in json.dumps(diag)  # no file names/tokens
    assert isinstance(diag["interfaces"], list)
    assert isinstance(diag["multicast"]["available"], bool)
    assert "report" in diag and "Internet P2P" in diag["report"]
    assert "airplay" in diag and "internet_p2p" in diag

    # Paired CRUD through the API.
    assert (await get(sess, "/api/paired"))[1] == []
    async with sess.post("/api/paired", json={"id": "x"}) as r:
        assert r.status == 400
    async with sess.post("/api/paired", json={
            "id": "peer-1", "name": "Phone", "fingerprint": "nostr:abc"}) as r:
        assert r.status == 201
        assert (await r.json())["device"]["fingerprint"] == "nostr:abc"
    assert len((await get(sess, "/api/paired"))[1]) == 1
    assert (await sess.delete("/api/paired/peer-1")).status == 200
    assert (await sess.delete("/api/paired/nope")).status == 404

    # AirPlay sender/receiver status and validation.
    status, senders = await get(sess, "/api/airplay/senders")
    assert status == 200 and "mirror" in senders and "speakers" in senders
    assert "engines" in senders["sender"]
    async with sess.post("/api/airplay/mirror", json={"action": "bogus"}) as r:
        assert r.status == 400
    async with sess.post("/api/airplay/receiver", json={"action": "bogus"}) as r:
        assert r.status == 400
    status, receiver = await get(sess, "/api/airplay/receiver")
    assert status == 200 and "engines" in receiver

    # History can be cleared.
    async with sess.delete("/api/history") as r:
        assert r.status == 200
    assert (await get(sess, "/api/history"))[1] == []


async def test_settings_patch_breaks_off_active_transfer(daemon):
    cfg, _url, sess = daemon
    cfg.config_path = cfg.state_dir.parent / "config.toml"
    # Simulate an active send job on LocalSend.
    # The running app is hidden behind aiohttp; use the Unix API to verify the
    # real daemon path by pointing a fake active job in a direct instance too.
    d = Daemon(cfg, backends=[])
    d.jobs["j1"] = {"id": "j1", "protocol": "localsend", "state": "running"}
    with pytest.raises(Exception, match="active transfer"):
        await d.apply_settings({"localsend": {"port": 1234}})
    assert d.config.localsend.port != 1234


async def test_share_disabled_returns_403(daemon, tmp_path):
    cfg, _url, sess = daemon
    cfg.config_path = cfg.state_dir.parent / "config.toml"
    async with sess.patch("/api/settings", json={"daemon": {"browser_download_qr": False}}) as r:
        assert r.status == 200
    f = tmp_path / "a.txt"
    f.write_text("a")
    async with sess.post("/api/share", json={"paths": [str(f)]}) as r:
        assert r.status == 403


async def test_diagnostics_report_redacts_paths_and_has_status(make_config, tmp_path):
    cfg = make_config("pc")
    cfg.config_path = tmp_path / "config.toml"
    d = Daemon(cfg, backends=[])
    d.emit("job_failed", job="j1", protocol="localsend",
           error="cannot open /home/finn/private/secret.pdf")
    diag = d.diagnostics()
    dumped = json.dumps(diag)
    assert "/home/finn" not in dumped and "secret.pdf" not in dumped
    assert "<path>" in diag["report"]
    assert "Multicast:" in diag["report"]
    assert "AirPlay sender:" in diag["report"]
    assert "Internet P2P:" in diag["report"]
    assert "Protocol localsend:" in diag["report"]


async def test_disabling_history_removes_persisted_history(make_config, tmp_path):
    cfg = make_config("pc")
    cfg.config_path = tmp_path / "config.toml"
    cfg.daemon.history = True
    hist = tmp_path / "history.jsonl"
    hist.write_text('{"seq": 1, "event": "job_done"}\n')
    cfg.daemon.history_file = str(hist)
    d = Daemon(cfg, backends=[])
    await d.apply_settings({"daemon": {"history": False}})
    assert not hist.exists()
    assert d._history_file is None


async def test_open_download_folder_after_transfer(make_config, tmp_path):
    cfg = make_config("pc")
    cfg.config_path = tmp_path / "config.toml"
    cfg.daemon.open_download_after_transfer = True
    d = Daemon(cfg, backends=[])
    opened = asyncio.Event()

    async def fake_open():
        opened.set()

    d._open_download_folder = fake_open
    d._forward("localsend", "file_received", {"file": "a.txt", "path": "/tmp/a.txt"})
    await asyncio.wait_for(opened.wait(), 1)
    # The folder opener is throttled per transfer burst.
    assert d._last_open_download > 0
