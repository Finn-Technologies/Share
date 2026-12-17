# FinnShare

Nearby file sharing and AirPlay for FinnOS: **AirDrop**, **Quick Share**,
**LocalSend**, **Internet P2P (Wireweave)** and **AirPlay** (send *and*
receive) with a shared daemon, CLI, browser/PWA UI and the native FinnUI glass
dialog `finn-share-ui`. The GTK/tray app (`finnshare-desktop`) remains only as
a legacy fallback outside FinnOS; on FinnOS the visible surface is Settings →
Network → FinnShare, two Quick Settings actions (Teilen / AirPlay), Finn Files
and incoming-offer windows.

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
`src/shell`). FinnShare itself remains GPL-3.0-or-later. `finn-share-ui` links the MIT
FinnUI SDK at build time, but the resulting executable is GPL-3.0-or-later.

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
| Native UI `finn-share-ui` | implemented (VM-verified) | FinnUI/QML glass dialog, files/devices/progress, incoming offer window, relay consent, AirPlay mode, Quick Share QR, browser QR, single-instance activation |
| Internet P2P (native) | implemented (relay/bridge VM-verified; two-device transfer NOT TESTED) | Hidden Qt WebEngine + QWebChannel Wireweave transport, local bundles, paired-device store, direct WebRTC first, consent-gated NIP-59 relay |
| FinnOS Settings / Quick Settings / Files | implemented (VM-verified) | Settings page via daemon API, Quick Settings „Share“ and optional „AirPlay“, Files context action |

**Hardware tests with Apple devices (iPad Air M3) and other physical devices
are NOT RUN** until the user performs `docs/HARDWARE-TESTS.md` and reports
results; see `docs/HARDWARE-TEST-REPORT.md`.

## Logo and brand assets

The supplied `finnshare-symbolic.svg` is the FinnShare symbol (broadcast/share
arcs and dot). It is used as the Quick Settings and Settings navigation icon,
as the app/web/PWA icon source (`pages/icons/`, `data/icons/`,
`apps/finn-share-ui/icons/`), and shipped as `assets/finnshare-symbolic.svg`.
No Apple/Google/Samsung logos or trademarks are used.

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

### Settings (V1 daemon API)

The daemon is the single writer for `~/.config/finnshare/config.toml`.
`finnshare settings`, the web UI and the FinnOS Settings page all use the
validated local API over the private Unix socket:

- `GET /api/settings`, `PATCH /api/settings` (atomically persisted, only
  affected backends restart, active transfers block conflicting changes);
- `GET /api/capabilities`, `GET /api/diagnostics` (redacted JSON + text
  `report`), `GET/POST/DELETE /api/paired`, `DELETE /api/history`;
- AirPlay sender/receiver endpoints and the existing device/offer/job/share
  API.

```bash
finnshare settings                  # show effective settings
finnshare settings --json           # machine-readable
finnshare settings --alias "My PC" --download-dir ~/Downloads/finnshare \
  --prefer quickshare,airdrop,localsend --airdrop on --accept ask
finnshare settings --localsend off  # visibility per protocol
```

V1 fields: `enabled`, `visible_at_lock_screen`, `background_receive`,
`start_at_login`, `internet_p2p`, `browser_download_qr`, `relay_fallback`
(`ask|never|paired`), `auto_accept_paired` (off by default, only cryptographic
fingerprints), `open_download_after_transfer` and history persistence.

On FinnOS the same settings live in **Settings → Network → FinnShare**; the
page only talks to the daemon API and `systemctl --user` (never writes TOML).
Quick Settings offers **Share** (`finn-share-ui --share`) and, when an AirPlay
engine is installed, **AirPlay** (`--mode airplay`). Finn Files has **Share
with FinnShare** with multi-selection. Default protocol order is Quick Share,
AirDrop, LocalSend; LocalSend stays the fallback.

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

### Native UI (`finn-share-ui`)

`finn-share-ui` is a compact Qt 6 / QML / FinnUI glass window (no sidebar,
no normal launcher entry; hidden `NoDisplay=true` desktop entry only). It has
a **Teilen** and an **AirPlay** mode, drag-and-drop/file picker, grouped
protocol devices, progress/cancel, incoming-offer window, relay consent
dialog, Quick Share QR, browser-download QR/PIN and AirPlay sender/receiver
panels. Closing the window keeps the daemon and active transfers alive; a
single-instance local socket hands later Quick Settings/Files/offer
activations to the running UI process.

Build on FinnOS (needs the FinnOS FinnSDK and Qt 6 WebEngine/WebChannel):

```bash
cmake -S apps/finn-share-ui -B build/finn-share-ui
cmake --build build/finn-share-ui -j2
cmake --install build/finn-share-ui   # installs finn-share-ui (GPL-3.0-or-later)
finn-share-ui --share ~/Downloads      # or --mode airplay; --offer <id> from daemon
```

Internet P2P uses an invisible local `QWebEngineView` page
(`pages/native-wire.html`, Wireweave 0.3.64 plus locally bundled
`nostr-tools`, `xstate`, `qrcode-generator`). The QWebChannel bridge is
strictly limited to status, pairing, files by opaque id with ≤256 KiB chunks,
receive writes into `.part` files with unique names and SHA-256, and no
shell/URL/path control from JavaScript. Direct WebRTC is preferred; relay
fallback requires consent according to `relay_fallback` and is never silent.
Two-device WebRTC/relay transfers still need physical validation (see
`docs/HARDWARE-TEST-REPORT.md`).

### AirPlay

- **Send:** AirPlay mode in `finn-share-ui` (same mode as Share) using
  doubletake (`tools/fetch-doubletake.sh`, pinned v0.5.0) and PipeWire RAOP
  audio; ThrowBeam is detected as an experimental comparison candidate.
  Settings has a separate **AirPlay sender** section and an **Open AirPlay**
  button.
- **Receive:** `finnshare airplay receivers`,
  `finnshare airplay receiver start mirror|audio`, `... stop`, `... status`,
  Settings → **AirPlay receiver**, or the AirPlay mode in `finn-share-ui`.
  Only one receiver profile runs at a time (conflicting AirPlay ports).

### Diagnostics

```bash
finnshare doctor                    # AirDrop + AirPlay overview (read-only)
finnshare airdrop doctor --json     # machine-readable Owly/radio report
finnshare airplay receivers --json
finnshare pair --status --json
```

`GET /api/diagnostics` returns redacted JSON and a plain-text `report`
(version, platform, interfaces, multicast probe, Bluetooth, AirPlay engines,
Internet P2P/relay state, protocol state, browser bridge, paired-device count,
sanitized recent errors — no keys, tokens, pairing codes, paths or file
names). Settings → Diagnose can **Export report** to
`~/Downloads/finnshare-diagnostics.txt` and **Clear history**.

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
- Incoming offers in the native UI go through the same approval window;
  auto-accept is off by default and only possible for cryptographically
  paired peers. Locked-screen or background-disabled offers are rejected with
  an explicit reason.
- Wireweave receive writes chunks only through native C++ into `.part` files
  (unique names, no traversal, SHA-256 reported), never into arbitrary JS
  paths.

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
