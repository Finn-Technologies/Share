# Handshake component decisions

Rule: measure and test interoperability first, then replace a component.
Existing backends stay as the fallback until a replacement proves at least the
same interoperability on real hardware.

| Feature | Current decision | Fallback or candidate | Reason |
|---|---|---|---|
| AirDrop | Owly v0.5.0 adapter (omdrop-discoverable helper or native `owly radio up`), mode and hardware diagnostics | old helper contract still works; old omdrop-owl 0.1.0 packaging removed | Owly 0.5.0 is the current stable release (2026-12-02), MIT licensed, supports shared, exclusive, active-monitor and concurrent modes, and provides `owly doctor` |
| Quick Share | MultiDrop backend stays default; open-quickshare/rqs_lib v0.21.0 runs as an optional separate bridge process (`engine = rqs` or `auto`) | baseline fallback stays default | keeps the Samsung edge cases, mDNS, BLE and QR behavior of the baseline; rqs_lib is experimental and needs device tests first (Pixel, Xiaomi, Samsung, Windows 11) |
| LocalSend | own backend based on protocol v2.2 | official app as interoperability reference | no second app frontend; LAN fallback without special hardware |
| AirPlay send | doubletake v0.5.0 as a separate process plus PipeWire RAOP | doubletake v0.7.0 and ThrowBeam as evaluation candidates | keeps the existing stable path; the maintainer security note is documented |
| AirPlay receive | UxPlay 1.73.7 (video and audio), Shairport Sync 5.8.2 optional (audio only) | none | the receiver manager allows one active profile because the profiles conflict on ports |
| Web and PWA | functional Handshake Web P2P page plus the local browser bridge and daemon web UI | PairDrop and FilePizza as UX references | browser to browser and desktop to browser share the Wireweave transport; TURN fallback still needs its own security review |
| Device identity | group only when name and address both match; otherwise keep separate entries | later verified identity through a protocol id | avoids merging two devices by display name alone |
| AirDrop firewall | `tools/finnshare-firewall-awdl.sh`: only TCP 8771 on `awdl0` | manual nftables rule | no blanket firewall shutdown |
| Translation and locale | `LC_ALL=C` only in the `nmcli` child process plus tolerant parsing | NetworkManager D-Bus API as a later option | keeps the global process environment unchanged (Issue #39 and PR #38) |

## Deliberately deferred

- `rqs_lib` hardware comparison: the adapter and bridge are integrated, but the
  baseline stays default until real-device comparison tests pass.
- TURN and relay fallback for the web edition: only with visible consent and
  cost information. Browser to Handshake pairing is implemented in two ways:
  the local loopback bridge (one-time code, confirmation, short-lived token,
  upload-only send path, `/pair` page, CLI `finnshare pair`) and desktop to
  browser pairing through the shared Wireweave transport used by Handshake Web
  (`#pair=<code>` links, direct WebRTC or recurring relay consent).
- Contact and Google account trust modes: not implemented, and the project
  does not pretend to use those identities.
- AirPlay multi-target output: disabled until synchronization and stability are
  tested on real devices.
