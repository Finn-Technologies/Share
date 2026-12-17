"""AirPlay receiver manager: all profiles, conflict prevention, lifecycle."""

import pytest

from finnshare import airplay_receiver as ar
from finnshare.core import TransferError


def test_receiver_capabilities_are_beta_and_limited():
    caps = ar.airplay_receiver_capabilities().to_dict()
    assert caps["protocol"] == "airplay_receiver"
    assert caps["can_receive_video"] and caps["can_receive_audio"]
    assert caps["stability"] == "beta"
    assert any("Shairport" in x for x in caps["limitations"])


def test_missing_engine_is_actionable(make_config, monkeypatch):
    cfg = make_config("pc")
    monkeypatch.setattr(ar, "_find_binary", lambda profile: None)
    with pytest.raises(TransferError, match="engine missing"):
        ar.ReceiverManager(cfg).start("mirror")
    with pytest.raises(TransferError, match="Shairport Sync"):
        ar.ReceiverManager(cfg).start("audio")


def test_receiver_conflict_and_lifecycle(make_config, monkeypatch):
    cfg = make_config("pc")
    monkeypatch.setattr(ar, "_find_binary", lambda profile: "sleep")
    monkeypatch.setattr(ar, "receiver_command",
                        lambda profile, binary, name: [binary, "30"])
    manager = ar.ReceiverManager(cfg)
    state = manager.start("mirror")
    assert state["profile"] == "mirror" and state["stability"] == "beta"
    status = ar.receiver_status(cfg)
    assert status["active"]["profile"] == "mirror"
    assert status["capabilities"]["protocol"] == "airplay_receiver"

    # Same profile is idempotent; a competing receiver is refused.
    assert manager.start("mirror")["pid"] == state["pid"]
    with pytest.raises(TransferError, match="already running"):
        manager.start("audio")

    assert manager.stop() is True
    assert ar.receiver_status(cfg)["active"] is None
    assert manager.stop() is False


def test_service_name_and_command():
    argv = ar.receiver_command("mirror", "/usr/bin/uxplay", "FinnShare")
    assert argv == ["/usr/bin/uxplay", "-n", "FinnShare"]
    argv = ar.receiver_command("audio", "/usr/bin/shairport-sync", "FinnShare")
    assert argv == ["/usr/bin/shairport-sync", "--service-name", "FinnShare"]
    with pytest.raises(TransferError):
        ar.receiver_command("bogus", "/bin/x", "x")


def test_sender_engines_include_throwbeam_candidate():
    from finnshare.airplay_engines import sender_status
    status = sender_status()
    assert status["capabilities"]["protocol"] == "airplay_sender"
    assert "doubletake" in status["engines"] and "raop" in status["engines"]
    tb = status["engines"]["throwbeam"]
    assert tb["stability"] == "experimental"
