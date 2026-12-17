# FinnShare

Nearby file sharing and AirPlay for FinnOS: **AirDrop**, **Quick Share**,
**LocalSend**, **AirPlay** (send *and* receive) and a browser/PWA mode in one
application with a shared daemon, CLI, web UI and GTK desktop app.

FinnShare is a GPL-3.0-or-later fork of
[MultiDrop](https://github.com/digitaldanis/multidrop) (commit
`60119f5d32ae2c68ca755c04776e0d62b6a43489`). The common daemon, transfer logic,
UI, CLI and tests come from MultiDrop and remain the stable baseline; FinnShare
adds FinnOS paths and app identity, machine-readable backend capabilities, the Owly
v0.5.0 AirDrop adapter with diagnostics and radio-mode policy, a safe AirPlay
receiver manager, an optional `rqs_lib` Quick Share bridge, a secure browser
pairing bridge, engine pinning, SBOM generation and documented hardware tests.

The MIT-licensed FinnOS integration files (desktop entry, hardened systemd
user unit, installer) are kept separate in `../finnos-integration/`; the
FinnOS Settings page and Quick Settings entry live in the FinnOS tree as an
MIT bridge (`src/common/finnshare_integration.*`, `apps/settings`,
`src/shell`). FinnShare itself remains GPL-3.0-or-later.

## Status

| Function | State | Notes |
|---|---|---|
| LocalSend | baseline | Protocol v2.2, LAN fallback |
| Quick Share (baseline) | default / beta | Wi-Fi LAN + BLE wake-up + QR flow |
| Quick Share (`rqs_lib`) | experimental adapter | open-quickshare v0.21.0 via separate `finnshare-rqs-bridge` process; `engine = "rqs"` or `"auto"`; baseline stays fallback until device tests |
| AirDrop | beta | Owly v0.5.0 (omdrop helper or native `owly` CLI); hardware-dependent; concurrent mode experimental |
| AirPlay send | beta | doubletake v0.5.0 (separate process) + PipeWire RAOP; ThrowBeam as comparison candidate |
| AirPlay receive | beta | UxPlay 1.73.7 (screen+audio) or Shairport Sync (audio-only), one profile at a time |
| Browser ↔ FinnShare | implemented | One-time code/QR, explicit local approval, short-lived token, upload-only send endpoint, `/pair` page, CLI `finnshare pair`, web UI panel |
| Browser ↔ Browser (PWA) | baseline | Existing web edition/PWA; TURN/relay fallback is a deliberate later step |

**Hardware tests with Apple devices (iPad Air M3) and other physical devices
are NOT RUN** until the user performs `docs/HARDWARE-TESTS.md` and reports
results; see `docs/HARDWARE-TEST-REPORT.md`.

## Logo and brand assets

No logo, app icon or banner assets are bundled yet. Custom assets will be
added once supplied.

## Quick start (development / FinnOS)

```bash
python3 -m venv .venv
.venv/bin/pip install -e '.[test]'
.venv/bin/finnshare info
.venv/bin/finnshare doctor            # read-only hardware/engine diagnostics
.venv/bin/finnshare devices           # find nearby devices
.venv/bin/finnshare receive --accept ask
.venv/bin/finnshared                  # background daemon (systemd unit in data/systemd/)
```

Configuration lives in `~/.config/finnshare/config.toml`
(`FINNSHARE_CONFIG` overrides; legacy `MULTIDROP_CONFIG` is still read).
Downloads go to `~/Downloads/finnshare`; state and keys live under
`~/.local/share/finnshare/`.

### AirDrop (Owly v0.5.0)

```bash
tools/build-owly.sh                 # builds a distro package in build/airdrop/
sudo dnf install ./build/airdrop/owly-*.rpm   # or sudo apt install ./build/airdrop/owly_*_amd64.deb
finnshare airdrop doctor            # chipset, driver, mode, channels, limitations, hints
finnshare airdrop check             # backend probe + session status (read-only)
```

`--switch-channel` is optional and only used when the detected mode is
`shared` and the access point is not on channel 6/44/149. It is never used in
`concurrent` mode, and the GUI never forces it. Concurrent mode is marked
**experimental** (discovery reported on RTL8922AE, transfer completion
unresolved). Only allow TCP 8771 on `awdl0`:
`sudo tools/finnshare-firewall-awdl.sh install`.
Details: `docs/INSTALL-ROOT.md`, `docs/ISSUE-39.md`.

### Quick Share with rqs_lib (optional, experimental)

```bash
tools/build-rqs-bridge.sh           # clones pinned open-quickshare v0.21.0, builds bridge
# ~/.config/finnshare/config.toml:
# [quickshare]
# engine = "auto"                   # "baseline" (default), "rqs", or "auto"
```

The Rust bridge lives in `tools/rqs-bridge/` and is driven over JSON lines as
a separate process. `finnshare info` and `/api/status` report the active
engine and capabilities. The baseline backend remains the default and fallback
until real-device comparison tests pass.

### Settings

```bash
finnshare settings                  # show effective settings
finnshare settings --json           # machine-readable
finnshare settings --alias "My PC" --download-dir ~/Downloads/finnshare \
  --prefer quickshare,airdrop,localsend --airdrop on --accept ask
finnshare settings --localsend off  # visibility per protocol
```

On FinnOS the same settings are available in **Settings → Network →
FinnShare** and from the Quick Settings footer (globe icon). The page edits
`~/.config/finnshare/config.toml` through the CLI, controls
`finnshared.service` via `systemctl --user`, shows AirDrop diagnostics,
manages the AirPlay receiver and opens the local web UI/browser bridge. Default
protocol order is Quick Share, AirDrop, LocalSend; LocalSend stays the LAN
fallback.

### Browser pairing

```bash
finnshare pair                      # prints QR + 6-digit code, waits for request
finnshare pair --status
finnshare pair --revoke
finnshare ui --open                 # open the local web UI (pairing panel + QR)
```

The browser opens `http://127.0.0.1:<port>/pair#code=…` (also reachable from
the daemon web UI “Pair a local browser” panel), requests access, and the
local user explicitly allows or declines in the CLI/UI. Only then is a
short-lived token (default 10 min) issued. The token can list devices, upload
files to send, and poll its own jobs – it can never request local paths or
raw protocol actions. Origins other than loopback must be listed in
`[daemon] bridge_origins = ["https://…"]`.

### AirPlay

- **Send:** desktop app / doubletake (`tools/fetch-doubletake.sh`, pinned
  v0.5.0) and PipeWire RAOP audio fallback; ThrowBeam is detected as an
  experimental comparison candidate.
- **Receive:** `finnshare airplay receivers`,
  `finnshare airplay receiver start mirror|audio`, `... stop`, `... status` or
  the desktop tray menu “Receive AirPlay”. Only one receiver profile runs at a
  time (conflicting AirPlay ports).

### Diagnostics

```bash
finnshare doctor                    # AirDrop + AirPlay overview (read-only)
finnshare airdrop doctor --json     # machine-readable Owly/radio report
finnshare airplay receivers --json
finnshare pair --status --json
```

## Security properties (preserved from MultiDrop)

- Incoming files always go to `*.part`, are checked for announced size and
  SHA-256, and are atomically renamed; existing files are never overwritten.
- Path traversal, absolute paths, `..`, control characters and Windows device
  names are sanitised; nothing is opened or executed automatically.
- The local API is bound to a user-private Unix socket (0700) and 127.0.0.1
  with a token (0600), Host/Origin/CSRF checks and `Cache-Control: no-store`.
- Browser pairing uses a single-use 6-digit code (2 min TTL, rate-limited),
  explicit local confirmation, in-memory short-lived bridge tokens and an
  upload-only send endpoint (no arbitrary local filesystem actions).
- External engines (Owly, doubletake, UxPlay, Shairport Sync, rqs bridge) run
  as separate processes; the core keeps confirmation, download folder and
  security policy.

## Documentation

- [PLAN.md](PLAN.md) – implementation plan and status
- [docs/AUDIT.md](docs/AUDIT.md) – upstream audit, test baseline, dependencies
- [docs/DECISIONS.md](docs/DECISIONS.md) – component decisions and open evaluations
- [docs/ISSUE-39.md](docs/ISSUE-39.md) – requirement-by-requirement mapping
- [docs/HARDWARE-TESTS.md](docs/HARDWARE-TESTS.md) – manual test procedure (iPad Air M3 etc.)
- [docs/HARDWARE-TEST-REPORT.md](docs/HARDWARE-TEST-REPORT.md) – results (currently NOT RUN)
- [docs/LICENSE-INVENTORY.md](docs/LICENSE-INVENTORY.md) and `sbom/finnshare-sbom.json`
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)

## License

GPL-3.0-or-later (see [LICENSE](LICENSE)). Third-party notices:
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
AirDrop and AirPlay are trademarks of Apple Inc.; Quick Share of Google LLC /
Samsung Electronics. FinnShare is not affiliated with or endorsed by them.

Upstream MultiDrop: <https://github.com/digitaldanis/multidrop>.
