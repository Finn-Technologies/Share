"""Configuration, read from a TOML file.

Lookup order for the file: explicit path, $FINNSHARE_CONFIG,
$XDG_CONFIG_HOME/finnshare/config.toml. A missing file means defaults.

Example::

    alias = "Laptop"
    download_dir = "~/Downloads/finnshare"
    # Protocol order for devices that speak several (first wins).
    prefer = ["quickshare", "airdrop", "localsend"]

    [localsend]
    port = 53317
    https = true
    pin = "123456"

    [quickshare]
    port = 53318

    [daemon]
    web_port = 53319     # web UI, always bound to 127.0.0.1
    accept = "ask"       # or "all"
    history = true       # keep the history in ~/.local/state/finnshare/history.jsonl
    relay_fallback = "ask"   # ask | never | paired (internet P2P)

V1 system settings (main switch, privacy and background behaviour):

    enabled = true
    visible_at_lock_screen = false
    [daemon]
    background_receive = true
    start_at_login = true
    browser_download_qr = true
    web_share_url = "https://finn-technologies.github.io/Share/"
    internet_p2p = true
    auto_accept_paired = false
    open_download_after_transfer = false
"""

from __future__ import annotations

import os
import socket
import tomllib
import json
from dataclasses import asdict, dataclass, field, fields
from pathlib import Path


def _xdg(var: str, fallback: str) -> Path:
    return Path(os.environ.get(var) or Path.home() / fallback)


WINDOWS = os.name == "nt"


def runtime_dir() -> Path:
    """Per-user directory for the daemon socket and the web UI URL (mode 0700).
    $XDG_RUNTIME_DIR wins everywhere, like the other XDG paths."""
    base = os.environ.get("XDG_RUNTIME_DIR")
    if WINDOWS and not base:
        base = os.environ.get("LOCALAPPDATA") or str(Path.home() / "AppData" / "Local")
        return Path(base) / "finnshare" / "run"
    base = base or f"/tmp/finnshare-{os.getuid()}"
    return Path(base) / "finnshare"


def default_config_path() -> Path:
    env = os.environ.get("FINNSHARE_CONFIG") or os.environ.get("MULTIDROP_CONFIG")
    if env:
        return Path(env)
    return _xdg("XDG_CONFIG_HOME", ".config") / "finnshare" / "config.toml"


# Concept default: Quick Share for Android/Samsung, AirDrop for Apple devices
# (only when enabled and AWDL is available), LocalSend as LAN fallback.
DEFAULT_PREFER = ("quickshare", "airdrop", "localsend")


@dataclass
class LocalSendConfig:
    enabled: bool = True
    port: int = 53317
    https: bool = True
    bind: str = "0.0.0.0"
    multicast_group: str = "224.0.0.167"
    multicast_port: int = 53317
    # IPv4 address of the interface used for multicast. 0.0.0.0 lets the
    # kernel pick (normally the default-route interface).
    multicast_interface: str = "0.0.0.0"
    pin: str | None = None
    # Browser download ("finnshare share"): plain HTTP, only while sharing.
    share_port: int = 53320
    share_bind: str = "0.0.0.0"


@dataclass
class QuickShareConfig:
    enabled: bool = True
    # "baseline" = built-in Wi-Fi LAN backend; "rqs" = open-quickshare
    # rqs_lib bridge (experimental, separate process); "auto" = rqs when
    # the bridge binary is installed, else baseline.
    engine: str = "baseline"
    # Fixed so a firewall rule is possible. If it is taken, a random free
    # port is used instead (logged); 0 = always random.
    port: int = 53318   # = quickshare.frames.DEFAULT_PORT
    bind: str = "0.0.0.0"
    # IPv4 addresses to announce over mDNS. Empty = the default-route address.
    mdns_addresses: list[str] = field(default_factory=list)
    mdns: bool = True
    # BLE "wake up" advertisement so Android devices publish themselves.
    ble: bool = True


@dataclass
class AirDropConfig:
    # Off by default: needs the AWDL radio (OWL, root, see docs/INSTALL-ROOT.md).
    enabled: bool = False
    interface: str = "awdl0"
    port: int = 8771
    # Empty = the IPv6 link-local address of `interface` (never all interfaces).
    bind: str = ""
    # Shown on iPhones; a Mac model gets the laptop icon.
    model: str = "MacBookPro18,3"
    mdns: bool = True
    # mDNS instance name. Empty = random, kept in state_dir. "mac" = the
    # interface MAC as hex, which omdrop-owl's announcement helper uses (then
    # set mdns = false and let the helper announce).
    service_id: str = ""
    # Addresses for mDNS; empty = the bind address.
    mdns_addresses: list[str] = field(default_factory=list)
    # While visible, repeat the mDNS announcement: `announce_burst` copies
    # every `announce_interval` seconds (0 = off), see airdrop/mdns.py.
    announce_interval: float = 3.0
    announce_burst: int = 3
    # Sending: wake iPhones with Apple's BLE AirDrop advertisement first
    # (BlueZ over D-Bus as a normal user, like Quick Share's FE2C wake-up).
    ble: bool = True
    ble_shape: str = "os26"        # or "published" (older iOS), see airdrop/ble.py
    ble_connectable: bool = False  # Apple's own adverts are connectable


@dataclass
class DaemonConfig:
    # The web UI only ever listens on 127.0.0.1; if the port is taken a
    # random one is used (see `finnshare ui`).
    web_port: int = 53319
    accept: str = "ask"          # "ask" (notification / web UI) or "all"
    ask_timeout: float = 300.0   # unanswered offers are rejected after this
    notifications: bool = True
    # Unix socket for the local API. Empty = $XDG_RUNTIME_DIR/finnshare/finnshared.sock
    socket: str = ""
    # Keep the event history (web UI "Verlauf") across restarts, mode 0600.
    history: bool = True
    # Empty = $XDG_STATE_HOME/finnshare/history.jsonl (~/.local/state/...)
    history_file: str = ""
    # Extra browser origins allowed for the loopback pairing bridge, e.g.
    # "https://finnshare.example". Loopback origins are always allowed.
    bridge_origins: list[str] = field(default_factory=list)
    # Offer limits checked before the user is asked (0 disables a limit).
    max_files: int = 1000
    max_bytes: int = 64 * 1024 * 1024 * 1024
    # V1 system integration (Konzepterweiterung V1).
    background_receive: bool = True
    start_at_login: bool = True
    browser_download_qr: bool = True
    # Public Handshake Web address used in pairing QR codes. The web app reads
    # #pair=<code>, so scanning the desktop code opens the browser and joins.
    web_share_url: str = "https://finn-technologies.github.io/Share/"
    internet_p2p: bool = True
    relay_fallback: str = "ask"        # ask | never | paired
    auto_accept_paired: bool = False   # only cryptographically paired peers
    open_download_after_transfer: bool = False

    def history_path(self) -> Path:
        return Path(self.history_file).expanduser() if self.history_file \
            else _xdg("XDG_STATE_HOME", ".local/state") / "finnshare" / "history.jsonl"


@dataclass
class Config:
    enabled: bool = True
    visible_at_lock_screen: bool = False
    alias: str = field(default_factory=socket.gethostname)
    download_dir: Path = field(
        default_factory=lambda: Path.home() / "Downloads" / "finnshare")
    state_dir: Path = field(
        default_factory=lambda: _xdg("XDG_DATA_HOME", ".local/share") / "finnshare")
    localsend: LocalSendConfig = field(default_factory=LocalSendConfig)
    quickshare: QuickShareConfig = field(default_factory=QuickShareConfig)
    prefer: list[str] = field(default_factory=lambda: list(DEFAULT_PREFER))
    airdrop: AirDropConfig = field(default_factory=AirDropConfig)
    daemon: DaemonConfig = field(default_factory=DaemonConfig)

    def to_dict(self) -> dict:
        def plain(value):
            if isinstance(value, Path):
                return str(value)
            if isinstance(value, dict):
                return {k: plain(v) for k, v in value.items()}
            if isinstance(value, (list, tuple)):
                return [plain(v) for v in value]
            return value
        return plain(asdict(self))

    def save(self, path: Path | None = None) -> Path:
        """Write the known settings as TOML, atomically and user-private."""
        path = path or getattr(self, "config_path", None) or default_config_path()
        data = self.to_dict()
        lines: list[str] = []

        def value(v) -> str:
            if isinstance(v, bool):
                return "true" if v else "false"
            if isinstance(v, (int, float)):
                return repr(v)
            if isinstance(v, str):
                return json.dumps(v, ensure_ascii=False)
            if isinstance(v, list):
                return "[" + ", ".join(value(x) for x in v) + "]"
            raise TypeError(f"unsupported config value: {v!r}")

        def emit_table(table: dict, prefix: str = "") -> None:
            for key, v in table.items():
                if isinstance(v, dict) or v is None:
                    continue
                lines.append(f"{key} = {value(v)}")
            for key, v in table.items():
                if isinstance(v, dict):
                    lines.append("")
                    full = f"{prefix}{key}"
                    lines.append(f"[{full}]")
                    emit_table(v, prefix=f"{full}.")

        emit_table(data)
        text = "\n".join(lines).strip() + "\n"
        path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        tmp = path.with_name(path.name + ".tmp")
        tmp.write_text(text, encoding="utf-8")
        try:
            tmp.chmod(0o600)
        except OSError:
            pass
        tmp.replace(path)
        return path

    @classmethod
    def load(cls, path: Path | None = None) -> "Config":
        path = path or default_config_path()
        data = {}
        if path.exists():
            with open(path, "rb") as f:
                data = tomllib.load(f)
        cfg = cls.from_dict(data)
        cfg.config_path = Path(path)
        return cfg

    @classmethod
    def from_dict(cls, data: dict) -> "Config":
        cfg = cls()
        ls_data = data.get("localsend", {})
        known_ls = {f.name for f in fields(LocalSendConfig)}
        cfg.localsend = LocalSendConfig(
            **{k: v for k, v in ls_data.items() if k in known_ls})
        qs_data = data.get("quickshare", {})
        known_qs = {f.name for f in fields(QuickShareConfig)}
        cfg.quickshare = QuickShareConfig(
            **{k: v for k, v in qs_data.items() if k in known_qs})
        ad_data = data.get("airdrop", {})
        known_ad = {f.name for f in fields(AirDropConfig)}
        cfg.airdrop = AirDropConfig(**{k: v for k, v in ad_data.items() if k in known_ad})
        d_data = data.get("daemon", {})
        known_d = {f.name for f in fields(DaemonConfig)}
        cfg.daemon = DaemonConfig(**{k: v for k, v in d_data.items() if k in known_d})
        if cfg.daemon.accept not in ("ask", "all"):
            raise ValueError(f"daemon.accept must be 'ask' or 'all', not {cfg.daemon.accept!r}")
        if cfg.daemon.relay_fallback not in ("ask", "never", "paired"):
            raise ValueError("daemon.relay_fallback must be 'ask', 'never' or 'paired'")
        if cfg.quickshare.engine not in ("baseline", "rqs", "auto"):
            raise ValueError("quickshare.engine must be 'baseline', 'rqs' or 'auto'")
        if "enabled" in data:
            if not isinstance(data["enabled"], bool):
                raise ValueError("enabled must be true or false")
            cfg.enabled = data["enabled"]
        if "visible_at_lock_screen" in data:
            if not isinstance(data["visible_at_lock_screen"], bool):
                raise ValueError("visible_at_lock_screen must be true or false")
            cfg.visible_at_lock_screen = data["visible_at_lock_screen"]
        if "alias" in data:
            cfg.alias = str(data["alias"])
        if "download_dir" in data:
            cfg.download_dir = Path(data["download_dir"]).expanduser()
        if "prefer" in data:
            cfg.prefer = [str(p) for p in data["prefer"]]
        if "state_dir" in data:
            cfg.state_dir = Path(data["state_dir"]).expanduser()
        return cfg


# -- V1 settings API helpers -------------------------------------------------

_BOOL_FIELDS = {
    ("config", "enabled"), ("config", "visible_at_lock_screen"),
    ("localsend", "enabled"), ("localsend", "https"),
    ("quickshare", "enabled"), ("quickshare", "mdns"), ("quickshare", "ble"),
    ("airdrop", "enabled"), ("airdrop", "mdns"), ("airdrop", "ble"),
    ("airdrop", "ble_connectable"),
    ("daemon", "notifications"), ("daemon", "history"),
    ("daemon", "background_receive"), ("daemon", "start_at_login"),
    ("daemon", "browser_download_qr"), ("daemon", "internet_p2p"),
    ("daemon", "auto_accept_paired"), ("daemon", "open_download_after_transfer"),
}
_INT_FIELDS = {
    ("localsend", "port"), ("localsend", "multicast_port"), ("localsend", "share_port"),
    ("quickshare", "port"), ("airdrop", "port"),
    ("daemon", "web_port"), ("daemon", "max_files"), ("daemon", "max_bytes"),
}
_FLOAT_FIELDS = {
    ("daemon", "ask_timeout"), ("airdrop", "announce_interval"),
}
_STR_FIELDS = {
    ("config", "alias"), ("config", "download_dir"), ("config", "state_dir"),
    ("localsend", "bind"), ("localsend", "multicast_group"),
    ("localsend", "multicast_interface"), ("localsend", "share_bind"),
    ("quickshare", "engine"), ("quickshare", "bind"),
    ("airdrop", "interface"), ("airdrop", "bind"), ("airdrop", "model"),
    ("airdrop", "service_id"), ("airdrop", "ble_shape"),
    ("daemon", "accept"), ("daemon", "relay_fallback"), ("daemon", "web_share_url"),
    ("daemon", "socket"), ("daemon", "history_file"),
}
_LIST_FIELDS = {
    ("config", "prefer"), ("quickshare", "mdns_addresses"),
    ("airdrop", "mdns_addresses"), ("daemon", "bridge_origins"),
}
# Fields a settings API client may change. Paths such as state_dir/socket are
# intentionally left out: they need a daemon restart and are install-time data.
_EDITABLE = {
    "config": {"enabled", "visible_at_lock_screen", "alias", "download_dir", "prefer"},
    "localsend": {"enabled", "port", "https", "bind", "multicast_group",
                  "multicast_port", "multicast_interface", "share_port", "share_bind"},
    "quickshare": {"enabled", "engine", "port", "bind", "mdns_addresses", "mdns", "ble"},
    "airdrop": {"enabled", "interface", "port", "bind", "model", "mdns",
                "mdns_addresses", "announce_interval", "announce_burst",
                "ble", "ble_shape", "ble_connectable"},
    "daemon": {"accept", "ask_timeout", "notifications", "history",
               "bridge_origins", "max_files", "max_bytes",
               "background_receive", "start_at_login", "browser_download_qr",
               "internet_p2p", "relay_fallback", "web_share_url", "auto_accept_paired",
               "open_download_after_transfer"},
}
_PREFER = ("quickshare", "airdrop", "localsend")


def _coerce(section: str, key: str, value):
    kind = (section, key)
    if kind in _BOOL_FIELDS:
        if not isinstance(value, bool):
            raise ValueError(f"{section}.{key} must be true or false")
        return value
    if kind in _INT_FIELDS:
        if isinstance(value, bool) or not isinstance(value, int):
            raise ValueError(f"{section}.{key} must be an integer")
        if kind[-1] in ("port", "web_port", "share_port", "multicast_port") and not 0 <= value <= 65535:
            raise ValueError(f"{section}.{key} must be between 0 and 65535")
        if kind[-1] in ("max_files", "max_bytes") and value < 0:
            raise ValueError(f"{section}.{key} must not be negative")
        return value
    if kind in _FLOAT_FIELDS:
        if isinstance(value, bool) or not isinstance(value, (int, float)):
            raise ValueError(f"{section}.{key} must be a number")
        value = float(value)
        if key == "ask_timeout" and value <= 0:
            raise ValueError("daemon.ask_timeout must be greater than 0")
        if key == "announce_interval" and value < 0:
            raise ValueError("airdrop.announce_interval must not be negative")
        return value
    if kind in _STR_FIELDS:
        if not isinstance(value, str):
            raise ValueError(f"{section}.{key} must be a string")
        if key in ("alias", "download_dir") and not value.strip():
            raise ValueError(f"{section}.{key} must not be empty")
        return value
    if kind in _LIST_FIELDS:
        if not isinstance(value, list) or not all(isinstance(x, str) for x in value):
            raise ValueError(f"{section}.{key} must be a list of strings")
        return list(value)
    raise ValueError(f"{section}.{key} is not editable")


def apply_patch(cfg: Config, patch: dict) -> Config:
    """Return a validated copy of `cfg` with a partial settings JSON applied."""
    if not isinstance(patch, dict):
        raise ValueError("settings patch must be an object")
    data = cfg.to_dict()
    top_fields = _EDITABLE["config"]
    for section, values in patch.items():
        if section == "version":
            continue
        if section in top_fields:
            # Convenience: PATCH {"alias": "..."} works like {"config": {...}}.
            section, values = "config", {section: values}
        elif section not in _EDITABLE:
            raise ValueError(f"unknown setting: {section}")
        if not isinstance(values, dict):
            raise ValueError(f"{section} must be an object")
        known = _EDITABLE[section]
        target = data if section == "config" else data.setdefault(section, {})
        for key, value in values.items():
            if key not in known:
                raise ValueError(f"unknown setting: {section}.{key}")
            target[key] = _coerce(section, key, value)
    # Validate combined constraints on the candidate before accepting it.
    candidate = Config.from_dict(data)
    if candidate.daemon.relay_fallback not in ("ask", "never", "paired"):
        raise ValueError("daemon.relay_fallback must be 'ask', 'never' or 'paired'")
    if candidate.quickshare.engine not in ("baseline", "rqs", "auto"):
        raise ValueError("quickshare.engine must be 'baseline', 'rqs' or 'auto'")
    prefer = list(candidate.prefer)
    if len(set(prefer)) != len(prefer) or any(p not in _PREFER for p in prefer):
        raise ValueError("prefer must be a unique list of: quickshare, airdrop, localsend")
    for p in _PREFER:
        if p not in prefer:
            prefer.append(p)
    candidate.prefer = prefer
    if hasattr(cfg, "config_path"):
        candidate.config_path = cfg.config_path
    return candidate


def affected_protocols(before: dict, after: dict) -> set[str]:
    """Which backends must be restarted after a settings change."""
    changed: set[str] = set()
    for key in ("enabled", "alias"):
        if before.get(key) != after.get(key):
            return {"localsend", "quickshare", "airdrop"}
    for proto in ("localsend", "quickshare", "airdrop"):
        if before.get(proto) != after.get(proto):
            changed.add(proto)
    return changed
