"""Owly diagnostics/radio policy (pure functions, no radio or Wi-Fi touched)."""

from finnshare import airdrop_policy as p


def test_version_check():
    assert p.parse_version("v0.5.0") == (0, 5, 0)
    assert p.version_supported("0.5.0")
    assert p.version_supported("0.6.1")
    assert not p.version_supported("0.4.3")
    assert not p.version_supported(None)


def test_classify_hardware():
    assert p.classify_hardware({"hardware": False, "missing": [{"id": "hardware"}]}) == "unsupported"
    assert p.classify_hardware({"hardware": True, "missing": [{"id": "hardware", "say":
        "set allow_untested = true"}]}) == "limited"
    assert p.classify_hardware({"hardware": True, "missing": [], "station": "wlo1",
                                "mode": "shared", "status": "tested"}) == "supported"
    assert p.classify_hardware({"hardware": True, "missing": [], "station": "wlo1",
                                "mode": "concurrent"}) == "limited"
    assert p.classify_hardware({}) == "unknown"


DOCTOR_SHARED = {
    "station": "wlo1", "driver": "mt7925e", "device": "14c3:0717", "status": "tested",
    "mode": "shared", "channel": 44,
    "card": {"phy": "phy0", "channels": [{"channel": 6}, {"channel": 44}]},
    "hardware": True, "missing": [], "issues": [],
}

DOCTOR_CONCURRENT = {
    "station": "wlo1", "driver": "rtw89_8922ae", "device": "10ec:8922", "status": "untested",
    "mode": "concurrent", "channel": 6,
    "card": {"phy": "phy0", "channels": [{"channel": 6}]},
    "hardware": True, "missing": [], "issues": ["Concurrent transfer completion unverified."],
}


def test_shared_mode_no_channel_switch_needed_on_airdrop_channel():
    assert p.needs_channel_switch("shared", 5220) is False
    assert p.needs_channel_switch("shared", 6375) is True
    assert p.needs_channel_switch("shared", None) is True


def test_concurrent_and_exclusive_never_need_channel_switch():
    assert p.needs_channel_switch("concurrent", 6375) is False
    assert p.needs_channel_switch("exclusive", 6375) is False
    assert p.needs_channel_switch("active-monitor", 6375) is False


def test_concurrent_is_always_experimental_and_explained():
    d = p.build_diagnostics({"backend": "owl", "version": "0.5.0", "contract": "0.10.0",
                             "hardware": True, "missing": []}, DOCTOR_CONCURRENT)
    assert d["mode"] == "concurrent"
    assert d["experimental"] is True
    assert d["keeps_wifi"] is True
    assert d["needs_channel_switch"] is False
    assert d["hardware_status"] == "limited"
    assert d["driver"] == "rtw89_8922ae"
    assert any("experimental" in x.lower() for x in d["limitations"])
    text = p.format_diagnostics(d)
    assert "rtw89_8922ae" in text and "experimentell" in text.lower()


def test_shared_diagnostics_supported_and_pinned_version():
    d = p.build_diagnostics({"backend": "owl", "version": "v0.5.0", "hardware": True,
                             "missing": []}, DOCTOR_SHARED)
    assert d["hardware_status"] == "supported"
    assert d["version_supported"] is True
    assert d["pinned_version"] == p.OWLY_VERSION
    assert d["keeps_wifi"] is True
    assert d["experimental"] is False


def test_old_owly_version_is_flagged():
    d = p.build_diagnostics({"backend": "owl", "version": "0.4.3", "hardware": True,
                             "missing": []}, DOCTOR_SHARED)
    assert d["version_supported"] is False
    assert any("older than" in x for x in d["limitations"])


def test_unsupported_hardware_reports_missing_reason():
    d = p.build_diagnostics(
        {"backend": "owl", "version": "0.5.0", "hardware": False,
         "missing": [{"id": "hardware", "say": "Owly is known not to work on this card."}]}, {})
    assert d["hardware_status"] == "unsupported"
    assert "known not to work" in p.format_diagnostics(d)


def test_diagnostics_includes_actionable_hints():
    d = p.build_diagnostics({"backend": "owl", "version": "0.5.0", "hardware": True,
                             "missing": []}, DOCTOR_SHARED)
    hints = " ".join(d["hints"])
    assert "finnshare-firewall-awdl.sh" in hints and "polkit" in hints
    text = p.format_diagnostics(d)
    assert "Hinweis:" in text and "finnshare-firewall-awdl.sh" in text
