"""Protocol backends."""

from __future__ import annotations

from finnshare.config import Config
from finnshare.core import Backend, TransferError

PROTOCOLS = ("localsend", "quickshare", "airdrop")


def capabilities_for(protocol: str) -> dict:
    """Declared capabilities of a protocol, also when it is not started."""
    if protocol == "localsend":
        from finnshare.backends.localsend import LocalSendBackend
        return LocalSendBackend.CAPABILITIES.to_dict()
    if protocol == "quickshare":
        from finnshare.backends.quickshare import QuickShareBackend
        return QuickShareBackend.CAPABILITIES.to_dict()
    if protocol == "airdrop":
        from finnshare.backends.airdrop import AirDropBackend
        return AirDropBackend.CAPABILITIES.to_dict()
    if protocol == "airplay_sender":
        from finnshare.airplay_engines import airplay_sender_capabilities
        return airplay_sender_capabilities().to_dict()
    if protocol == "airplay_receiver":
        from finnshare.airplay_receiver import airplay_receiver_capabilities
        return airplay_receiver_capabilities().to_dict()
    raise TransferError(f"unknown protocol: {protocol}")


def create_backends(cfg: Config, via: str | None = None) -> list[Backend]:
    """The enabled backends (only `via` if given), not started yet."""
    out: list[Backend] = []
    if via in (None, "localsend") and cfg.localsend.enabled:
        from finnshare.backends.localsend import LocalSendBackend
        out.append(LocalSendBackend(cfg))
    if via in (None, "quickshare") and cfg.quickshare.enabled:
        engine = cfg.quickshare.engine
        if engine == "auto":
            from finnshare.backends.quickshare_rqs import bridge_path
            engine = "rqs" if bridge_path() else "baseline"
        if engine == "rqs":
            from finnshare.backends.quickshare_rqs import QuickShareRqsBackend
            out.append(QuickShareRqsBackend(cfg))
        else:
            from finnshare.backends.quickshare import QuickShareBackend
            out.append(QuickShareBackend(cfg))
    if via in (None, "airdrop") and cfg.airdrop.enabled:
        from finnshare.backends.airdrop import AirDropBackend
        out.append(AirDropBackend(cfg))
    if not out:
        raise TransferError("no protocol enabled")
    return out
