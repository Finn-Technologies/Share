"""Backend capabilities, daemon events and identity-safe device grouping."""

import asyncio

import pytest

from finnshare.backends import PROTOCOLS, capabilities_for
from finnshare.core import (Backend, BackendCapabilities, Device, EventHandler,
                            OfferHandler, TransferError, _noop_event)
from finnshare.daemon.service import Daemon


@pytest.mark.parametrize("protocol", PROTOCOLS)
def test_every_protocol_declares_required_capability_fields(protocol):
    caps = capabilities_for(protocol)
    required = {
        "protocol", "can_discover", "can_send_files", "can_receive_files",
        "can_send_audio", "can_send_video", "can_receive_audio", "can_receive_video",
        "transports", "requires_same_lan", "requires_special_wifi_hardware",
        "requires_user_pairing", "limitations",
    }
    assert required <= set(caps)
    assert caps["protocol"] == protocol
    assert caps["can_send_files"] and caps["can_receive_files"]
    assert caps["limitations"]


def test_airplay_directions_are_separate_capabilities():
    sender = capabilities_for("airplay_sender")
    receiver = capabilities_for("airplay_receiver")
    assert sender["protocol"] == "airplay_sender"
    assert receiver["protocol"] == "airplay_receiver"
    assert sender["can_send_video"] and sender["can_send_audio"]
    assert receiver["can_receive_video"] and receiver["can_receive_audio"]
    assert sender["stability"] in ("beta", "experimental")
    assert receiver["stability"] in ("beta", "experimental")
    # AirDrop must declare its hardware limitation and experimental concurrent note.
    airdrop = capabilities_for("airdrop")
    assert airdrop["requires_special_wifi_hardware"] is True
    assert any("concurrent" in x.lower() for x in airdrop["limitations"])


class _GoodBackend(Backend):
    name = "good"
    CAPABILITIES = BackendCapabilities(
        protocol="good", can_discover=True, can_send_files=True,
        can_receive_files=True, transports=["LAN"])

    def __init__(self):
        self.port = 12345
        self.stopped = False

    async def start(self, on_offer: OfferHandler, on_event: EventHandler = _noop_event):
        return None

    async def stop(self):
        self.stopped = True

    async def discover(self, timeout: float) -> list[Device]:
        return []

    async def send(self, device: Device, paths, on_event: EventHandler = _noop_event):
        return None


class _BadBackend(_GoodBackend):
    name = "bad"
    CAPABILITIES = BackendCapabilities(protocol="bad")

    async def start(self, on_offer: OfferHandler, on_event: EventHandler = _noop_event):
        raise TransferError("radio missing")


async def test_daemon_reports_capabilities_and_backend_events(make_config):
    good, bad = _GoodBackend(), _BadBackend()
    d = Daemon(make_config("pc"), backends=[good, bad])
    q = d.subscribe()
    await d.start()
    events = []
    while not q.empty():
        events.append(q.get_nowait())
    names = [e["event"] for e in events]
    assert "backend_started" in names and "backend_error" in names
    started = next(e for e in events if e["event"] == "backend_started")
    assert started["protocol"] == "good"
    assert started["capabilities"]["protocol"] == "good"
    error = next(e for e in events if e["event"] == "backend_error")
    assert error["protocol"] == "bad" and "radio missing" in error["error"]

    status = d.status()
    assert status["protocols"]["good"]["capabilities"]["transports"] == ["LAN"]
    assert "airplay" in status
    assert status["airplay"]["sender"]["capabilities"]["protocol"] == "airplay_sender"
    assert status["airplay"]["receiver"]["capabilities"]["protocol"] == "airplay_receiver"

    await d.stop()
    rest = []
    while not q.empty():
        rest.append(q.get_nowait())
    assert any(e["event"] == "backend_stopped" and e["protocol"] == "good" for e in rest)
    assert good.stopped


def test_devices_are_not_merged_by_name_alone(make_config):
    d = Daemon(make_config("pc"))
    a = Device(protocol="localsend", id="a1", name="Phone", address="10.0.0.7", port=53317)
    b = Device(protocol="quickshare", id="b1", name="Phone", address="10.0.0.8", port=4000)
    d._merge([a, b], now=100.0)
    groups = d.device_groups()
    assert len(groups) == 2, "same display name on different addresses must stay separate"
    assert {g["address"] for g in groups} == {"10.0.0.7", "10.0.0.8"}

    # Same name and same address is the same endpoint over two protocols.
    c = Device(protocol="quickshare", id="a2", name="Phone", address="10.0.0.7", port=4000)
    d._merge([c], now=101.0)
    groups = d.device_groups()
    same = next(g for g in groups if g["address"] == "10.0.0.7")
    assert {t["protocol"] for t in same["targets"]} == {"localsend", "quickshare"}
    assert all("capabilities" in t for t in same["targets"])
