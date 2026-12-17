"""AirPlay sender engines: capabilities and installation status.

AirPlay sending is a separate direction from receiving and is never
auto-started by the daemon. Engines run as their own processes:

* doubletake (LGPL-3.0-or-later) for screen + audio mirroring
* PipeWire's RAOP module for audio-only speakers

The capabilities below describe the direction as a whole. Availability is
reported per engine; a missing engine means the action is unavailable, not
that the UI should pretend it works.
"""

from __future__ import annotations

import os
import shutil
from pathlib import Path

from finnshare.config import Config
from finnshare.core import BackendCapabilities

PINS = {
    "doubletake": "v0.5.0",
    "owly": "v0.5.0",
    "uxplay": "1.73.7",
    "shairport-sync": "distribution package (pin at packaging time)",
}


def doubletake_path() -> str | None:
    local = Path.home() / ".local/lib/finnshare/doubletake/doubletake"
    if local.is_file() and shutil.which(str(local)):
        return str(local)
    return shutil.which("doubletake")


def throwbeam_path() -> str | None:
    """Experimental comparison engine (not the default sender)."""
    env = os.environ.get("FINNSHARE_THROWBEAW")
    if env and Path(env).is_file():
        return env
    local = Path.home() / ".local/lib/finnshare/throwbeam/throwbeam"
    if local.is_file() and shutil.which(str(local)):
        return str(local)
    return shutil.which("throwbeam")


def _raop_available() -> bool:
    """PipeWire with libpipewire-module-raop-discover is the RAOP fallback."""
    return bool(shutil.which("pipewire") or shutil.which("pw-cli"))


def airplay_sender_capabilities() -> BackendCapabilities:
    return BackendCapabilities(
        protocol="airplay_sender",
        can_discover=True,
        can_send_audio=True,
        can_send_video=True,
        transports=["AIRPLAY", "RAOP"],
        requires_same_lan=True,
        requires_user_pairing=True,
        stability="beta",
        limitations=[
            "Screen mirroring via doubletake runs as a separate process and is beta.",
            "RAOP audio-only is a legacy fallback and does not replace AirPlay 2 audio.",
            "Multiple simultaneous targets stay disabled until sync/stability is tested.",
            "Hardware encoders must be detected; software fallback is labelled.",
        ],
    )


def sender_status(config: Config | None = None) -> dict:
    dt = doubletake_path()
    raop = _raop_available()
    tb = throwbeam_path()
    return {
        "capabilities": airplay_sender_capabilities().to_dict(),
        "engines": {
            "doubletake": {"available": dt is not None, "path": dt,
                           "pinned": PINS["doubletake"], "stability": "beta"},
            "raop": {"available": raop, "pinned": "PipeWire distribution package",
                     "stability": "experimental"},
            "throwbeam": {"available": tb is not None, "path": tb,
                          "pinned": "candidate (not adopted without device comparison)",
                          "stability": "experimental"},
        },
        "available": dt is not None or raop,
    }
