"""AirDrop radio policy derived from Owly's diagnostics (read-only).

The adapter never changes Wi-Fi or radio configuration here. It interprets
Owly's probe/doctor JSON, classifies hardware support, explains the radio
mode and decides whether an explicit channel switch would be needed.

Pinned engine: Owly v0.5.0 (commit 9d4b0fe23ba0625922eb500115093a0d738da749).
The issue #39 reporter tested Owly 0.5.0 with a custom RTL8922AE concurrent
profile; discovery works there, transfer completion is unresolved, so
concurrent mode is always reported as experimental.
"""

from __future__ import annotations

OWLY_VERSION = "v0.5.0"
OWLY_COMMIT = "9d4b0fe23ba0625922eb500115093a0d738da749"
OWLY_MIN_VERSION = (0, 5, 0)

AIRDROP_FREQS = {2437: 6, 5220: 44, 5745: 149}
MODES = ("shared", "concurrent", "exclusive", "active-monitor")
MODE_LABELS = {
    "shared": "Shared (WLAN bleibt verbunden, AP auf Kanal 6/44/149)",
    "concurrent": "Concurrent (WLAN bleibt verbunden, experimentell)",
    "exclusive": "Exclusive (WLAN wird während der Sitzung getrennt)",
    "active-monitor": "Active Monitor (WLAN wird während der Sitzung getrennt)",
}


def parse_version(value: str | None) -> tuple[int, ...]:
    if not value:
        return ()
    raw = str(value).strip().lstrip("vV")
    parts = []
    for piece in raw.split(".")[:3]:
        digits = "".join(c for c in piece if c.isdigit())
        if not digits:
            break
        parts.append(int(digits))
    return tuple(parts)


def version_supported(value: str | None) -> bool:
    parsed = parse_version(value)
    return bool(parsed) and parsed >= OWLY_MIN_VERSION


def _missing_says(missing: list) -> str:
    out = []
    for item in missing:
        if isinstance(item, dict):
            out.append(str(item.get("say") or item.get("id") or item))
        else:
            out.append(str(item))
    return " ".join(out)


def classify_hardware(report: dict) -> str:
    """supported | limited | unsupported | unknown."""
    missing = report.get("missing") or []
    says = _missing_says(missing).lower()
    hardware = report.get("hardware")
    if hardware is False:
        return "unsupported"
    if missing:
        if "allow_untested" in says or "opt-in" in says or "experimental" in says:
            return "limited"
        if any(m.get("id") == "hardware" for m in missing if isinstance(m, dict)):
            return "unsupported"
        return "limited"
    status = str(report.get("status") or "").lower()
    mode = str(report.get("mode") or "").lower()
    if status in ("untested", "broken") or mode == "concurrent":
        return "limited"
    if report.get("station") or hardware is True:
        return "supported"
    return "unknown"


def select_radio_mode(report: dict) -> dict:
    """Explain the mode Owly will use and its consequences for Wi-Fi."""
    mode = str(report.get("mode") or "").lower() or None
    channel = report.get("channel")
    ap_freq = report.get("ap_freq")
    keeps_wifi = mode in ("shared", "concurrent")
    channel_switch = False
    if mode == "shared":
        # Shared mode needs the AP on 6/44/149; only if the AP runs elsewhere
        # may moving to another AP of the same network help.
        if ap_freq is not None:
            channel_switch = int(ap_freq) not in AIRDROP_FREQS
        else:
            channel_switch = True
    note = MODE_LABELS.get(mode or "", "Modus unbekannt – Owly-Diagnose nötig")
    if mode == "concurrent":
        note += "; Discovery auf RTL8922AE belegt, Transferabschluss nicht validiert"
    return {
        "mode": mode,
        "mode_label": note,
        "channel": channel,
        "keeps_wifi": keeps_wifi,
        "needs_channel_switch": channel_switch,
        "experimental": mode == "concurrent",
        "interrupts_wifi": mode in ("exclusive", "active-monitor"),
    }


def needs_channel_switch(mode: str | None, ap_freq: int | None = None) -> bool:
    """Would the shared-mode Wi-Fi pin help? Concurrent/exclusive never need it."""
    if mode == "concurrent":
        return False
    if mode in ("exclusive", "active-monitor"):
        return False
    if mode == "shared":
        return ap_freq is None or int(ap_freq) not in AIRDROP_FREQS
    # Unknown mode: preserve the old explicit user choice.
    return True


def build_diagnostics(probe: dict | None, doctor: dict | None = None) -> dict:
    """Normalize Owly probe + `owly doctor --json` into one report."""
    probe = probe or {}
    doctor = doctor or {}
    merged = {**doctor, **{k: v for k, v in probe.items()
                           if k in ("hardware", "missing", "version", "contract", "backend")}}
    if doctor.get("missing"):
        merged["missing"] = doctor["missing"]
    mode_info = select_radio_mode(merged)
    version = probe.get("version") or doctor.get("version")
    support = classify_hardware(merged)
    limitations = []
    hints = []
    if support in ("supported", "limited"):
        hints.append("Allow only AirDrop's receiver port on awdl0: "
                     "sudo tools/finnshare-firewall-awdl.sh install")
        hints.append("If starting AirDrop fails with a permission error, check that "
                     "owlyd/Owly's polkit policy is installed and run from an active "
                     "local session.")
    if mode_info["experimental"]:
        limitations.append(
            "Concurrent mode is experimental: discovery has been reported on "
            "RTL8922AE, but file transfer completion is unresolved.")
    if mode_info["interrupts_wifi"]:
        limitations.append(
            "Exclusive/active-monitor mode disconnects normal Wi-Fi during the session.")
    if mode_info["mode"] == "shared" and mode_info["needs_channel_switch"]:
        limitations.append(
            "Shared mode needs the access point on channel 6, 44 or 149.")
    if support == "limited":
        limitations.append(
            "Hardware is supported only with limitations or opt-in (allow_untested).")
    if not version_supported(version):
        limitations.append(
            f"Owly version {version or 'unknown'} is older than the pinned minimum "
            f"{OWLY_VERSION}.")
    card = merged.get("card") if isinstance(merged.get("card"), dict) else {}
    channels = card.get("channels") if isinstance(card.get("channels"), list) else []
    return {
        "backend": probe.get("backend") or "owl",
        "owly_version": version,
        "pinned_version": OWLY_VERSION,
        "pinned_commit": OWLY_COMMIT,
        "version_supported": version_supported(version),
        "contract": probe.get("contract") or doctor.get("contract"),
        "hardware_status": support,
        "station": merged.get("station"),
        "driver": merged.get("driver"),
        "device": merged.get("device"),
        "device_status": merged.get("status"),
        "mode": mode_info["mode"],
        "mode_label": mode_info["mode_label"],
        "channel": merged.get("channel"),
        "keeps_wifi": mode_info["keeps_wifi"],
        "needs_channel_switch": mode_info["needs_channel_switch"],
        "experimental": mode_info["experimental"],
        "card": card,
        "channels": channels,
        "missing": merged.get("missing") or [],
        "issues": merged.get("issues") or [],
        "limitations": limitations,
        "hints": hints,
    }


def format_diagnostics(d: dict) -> str:
    """Human-readable diagnostic block (German UI/CLI wording)."""
    lines = [
        f"Handshake AirDrop-Diagnose (Owly {d.get('owly_version') or 'unbekannt'}, "
        f"gepinnt {d.get('pinned_version')})",
        f"Hardwarestatus: {d.get('hardware_status')}",
    ]
    if d.get("station"):
        card = d.get("driver") or "?"
        if d.get("device"):
            card += f", {d['device']}"
        status = f", {d['device_status']}" if d.get("device_status") else ""
        lines.append(f"WLAN-Schnittstelle: {d['station']} ({card}){status}")
    if d.get("mode"):
        ch = f", Kanal {d['channel']}" if d.get("channel") else ""
        lines.append(f"Radio-Modus: {d['mode']}{ch} – {d['mode_label']}")
        lines.append(f"WLAN bleibt verbunden: {'ja' if d['keeps_wifi'] else 'nein'}")
        lines.append(f"Kanalwechsel nötig: {'ja' if d['needs_channel_switch'] else 'nein'}")
    if d.get("channels"):
        chans = []
        for c in d["channels"]:
            if isinstance(c, dict):
                why = c.get("why")
                chans.append(f"{c.get('channel')} {'ok' if not why else why}")
        if chans:
            lines.append("Kanäle: " + ", ".join(chans))
    for issue in d.get("issues") or []:
        lines.append(f"Hinweis: {issue}")
    for limitation in d.get("limitations") or []:
        lines.append(f"Einschränkung: {limitation}")
    for hint in d.get("hints") or []:
        lines.append(f"Hinweis: {hint}")
    for item in d.get("missing") or []:
        say = item.get("say") if isinstance(item, dict) else str(item)
        lines.append(f"Fehlt: {say}")
    return "\n".join(lines)
