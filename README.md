# FinnShare

Nearby file sharing and AirPlay for FinnOS: AirDrop, Quick Share, LocalSend,
Internet P2P (Wireweave) and AirPlay send/receive, with one daemon, a CLI, a
browser/PWA UI and the native FinnUI dialog `finn-share-ui`. On FinnOS the
visible surface is Settings -> Network -> FinnShare, two Quick Settings
actions (Share and AirPlay), Finn Files and incoming-offer windows. The legacy
GTK/tray app `finnshare-desktop` stays outside FinnOS as a fallback.

This repository is the pre-production test home for FinnShare. The official
FinnOS release does not include the integration yet. The MIT integration files
are staged temporarily in [`finnos-integration/`](finnos-integration/) so
testers can clone one repository and try the full FinnOS surface. See
[docs/FINNOS-TESTING.md](docs/FINNOS-TESTING.md) for the test setup.

FinnShare is a GPL-3.0-or-later fork of
[MultiDrop](https://github.com/digitaldanis/multidrop) (commit
`60119f5d32ae2c68ca755c04776e0d62b6a43489`). The daemon, transfer logic, CLI
and tests come from MultiDrop and remain the baseline. FinnShare adds FinnOS
paths and app identity, machine-readable backend capabilities, the Owly v0.5.0
AirDrop adapter with diagnostics and radio-mode policy, a safe AirPlay receiver
manager, an optional `rqs_lib` Quick Share bridge, secure browser pairing,
engine pinning, SBOM generation and documented hardware tests.

The MIT-licensed FinnOS integration files (Settings page, Quick Settings, Finn
Files action, bridge library, hidden desktop entry, systemd user unit,
installer and icons) live in [`finnos-integration/`](finnos-integration/)
under their own [MIT license](finnos-integration/LICENSE). This is a temporary
pre-production staging area for about one week (review target 2026-12-24),
not the final home of the FinnOS integration. The GPL application and the MIT
integration directory stay clearly separated; FinnOS stays MIT because the
integration only talks to FinnShare over the daemon Unix socket, the
`finn-share-ui` process and `systemctl --user`. The native `finn-share-ui`
links the MIT FinnUI SDK at build time, and the combined executable is
GPL-3.0-or-later. See [docs/LICENSING.md](docs/LICENSING.md).

## Status

| Function | State | Notes |
|---|---|---|
| LocalSend | baseline | Protocol v2.2, LAN fallback |
| Quick Share (baseline) | default / beta | Wi-Fi LAN, BLE wake-up and QR flow |
| Quick Share (`rqs_lib`) | experimental adapter | open-quickshare v0.21.0 through the separate `finnshare-rqs-bridge` process; `engine = "rqs"` or `"auto"`; baseline stays fallback until device tests pass |
| AirDrop | beta | Owly v0.5.0 (omdrop helper or native `owly` CLI); hardware dependent; concurrent mode experimental |
| AirPlay send | beta | doubletake v0.5.0 as a separate process plus PipeWire RAOP; ThrowBeam is a comparison candidate |
| AirPlay receive | beta | UxPlay 1.73.7 (screen and audio) or Shairport Sync (audio only), one profile at a time |
| Browser to FinnShare | implemented | One-time code and QR, local approval, short-lived token, upload-only send endpoint, `/pair` page, CLI `finnshare pair`, web UI panel |
| Browser to browser (PWA) | baseline | Existing web edition and PWA; TURN relay fallback is a later step |
| Native UI `finn-share-ui` | implemented, VM verified | FinnUI/QML glass dialog, files, devices, progress, incoming offers, relay consent, AirPlay mode, Quick Share QR, browser QR, single-instance activation |
| Internet P2P (native) | implemented, relays verified in VM; two-device transfer NOT TESTED | Hidden Qt WebEngine and QWebChannel Wireweave transport, local bundles, paired-device store, direct WebRTC first, consent-gated NIP-59 relay |
| FinnOS integration | implemented, VM verified; pre-production | Settings page over the daemon API, Quick Settings Share and optional AirPlay, Finn Files context action; MIT files live in `finnos-integration/` for testing, not in official FinnOS yet |

Hardware tests with Apple devices (iPad Air M3) and other physical devices are
still `NOT RUN` until someone runs `docs/HARDWARE-TESTS.md` and reports
results. See `docs/HARDWARE-TEST-REPORT.md`.

## Symbol

The supplied `finnshare-symbolic.svg` is the FinnShare symbol (share arcs and
dot). It is used as the Quick Settings and Settings navigation icon, as the
app, web and PWA icon source (`pages/icons/`, `data/icons/`,
`apps/finn-share-ui/icons/`), and shipped as `assets/finnshare-symbolic.svg`.
No Apple, Google or Samsung logos are used.

## Quick start (development)

```bash
git clone https://github.com/Finn-Technologies/Share.git
cd Share
python3 -m venv .venv
.venv/bin/pip install -e '.[test]'
.venv/bin/finnshare info
.venv/bin/finnshare doctor            # read-only hardware and engine diagnostics
.venv/bin/finnshare devices           # find nearby devices
.venv/bin/finnshare receive --accept ask
.venv/bin/finnshared                  # background daemon
```

Configuration lives in `~/.config/finnshare/config.toml` (`FINNSHARE_CONFIG`
overrides; legacy `MULTIDROP_CONFIG` is still read). Downloads go to
`~/Downloads/finnshare`. State and keys live under
`~/.local/share/finnshare/`.

## AirDrop with Owly v0.5.0

```bash
tools/build-owly.sh                 # builds a distribution package in build/airdrop/
sudo dnf install ./build/airdrop/owly-*.rpm
# Debian/Ubuntu:
sudo apt install ./build/airdrop/owly_*_amd64.deb
finnshare airdrop doctor            # chipset, driver, mode, channels, limits, hints
finnshare airdrop check             # backend probe and session status (read-only)
```

`--switch-channel` is optional and only used when the detected mode is
`shared` and the access point is not on channel 6, 44 or 149. It is never
used in `concurrent` mode, and the GUI never forces it. Concurrent mode is
marked experimental. Discovery was reported on RTL8922AE, while transfer
completion is still unresolved. Only allow TCP 8771 on `awdl0`:

```bash
sudo tools/finnshare-firewall-awdl.sh install
```

Details are in `docs/INSTALL-ROOT.md` and `docs/ISSUE-39.md`.

## Quick Share with rqs_lib (optional, experimental)

```bash
tools/build-rqs-bridge.sh           # clones pinned open-quickshare v0.21.0 and builds the bridge
# ~/.config/finnshare/config.toml:
# [quickshare]
# engine = "auto"                   # "baseline" (default), "rqs" or "auto"
```

The Rust bridge lives in `tools/rqs-bridge/` and runs as a separate process
over JSON lines. `finnshare info` and `/api/status` report the active engine
and capabilities. The baseline backend stays the default and fallback until
real-device comparison tests pass.

## Settings API

The daemon is the single writer for `~/.config/finnshare/config.toml`.
`finnshare settings`, the web UI and the FinnOS Settings page use the validated
local API over the private Unix socket:

- `GET /api/settings`, `PATCH /api/settings`: atomically persisted, restarts
  only affected backends, blocks conflicting changes during active transfers
- `GET /api/capabilities`, `GET /api/diagnostics`: redacted JSON plus a text
  `report`
- `GET/POST/DELETE /api/paired`, `DELETE /api/history`
- AirPlay sender and receiver endpoints, plus the existing device, offer, job
  and share API

```bash
finnshare settings                  # show effective settings
finnshare settings --json           # machine-readable
finnshare settings --alias "My PC" --download-dir ~/Downloads/finnshare \
  --prefer quickshare,airdrop,localsend --airdrop on --accept ask
finnshare settings --localsend off  # visibility per protocol
```

V1 fields: `enabled`, `visible_at_lock_screen`, `background_receive`,
`start_at_login`, `internet_p2p`, `browser_download_qr`, `relay_fallback`
(`ask`, `never` or `paired`), `auto_accept_paired` (off by default, only for
cryptographic fingerprints), `open_download_after_transfer` and history
persistence.

On FinnOS the same settings live in Settings -> Network -> FinnShare. That
page only talks to the daemon API and `systemctl --user`; it never writes TOML
directly. Quick Settings offers Share (`finn-share-ui --share`) and, when an
AirPlay engine is installed, AirPlay (`--mode airplay`). Finn Files has "Share
with FinnShare" with multi-selection. The default protocol order is Quick
Share, AirDrop, LocalSend; LocalSend stays the fallback.

## Browser pairing

```bash
finnshare pair                      # prints QR and 6-digit code, waits for request
finnshare pair --status
finnshare pair --revoke
finnshare ui --open                 # open the local web UI with pairing panel and QR
```

The browser opens `http://127.0.0.1:<port>/pair#code=...` and requests access.
The local user allows or declines in the CLI or UI. Only then is a short-lived
token issued (default 10 minutes). The token can list devices, upload files to
send and poll its own jobs. It can never request local paths or raw protocol
actions. Origins other than loopback must be listed in
`[daemon] bridge_origins = ["https://..."]`.

## Native UI (`finn-share-ui`)

`finn-share-ui` is a compact Qt 6, QML and FinnUI glass window. It has a Share
mode and an AirPlay mode, drag-and-drop and a file picker, grouped protocol
devices, progress and cancel, an incoming-offer window, a relay consent
dialog, Quick Share QR, browser-download QR/PIN and AirPlay sender/receiver
panels. Closing the window keeps the daemon and active transfers alive. A
single-instance local socket hands later Quick Settings, Files or offer
activations to the running UI process.

Build on FinnOS (needs the FinnOS FinnSDK and Qt 6 WebEngine/WebChannel):

```bash
cmake -S apps/finn-share-ui -B build/finn-share-ui
cmake --build build/finn-share-ui -j2
cmake --install build/finn-share-ui   # installs finn-share-ui (GPL-3.0-or-later)
finn-share-ui --share ~/Downloads      # or --mode airplay; --offer <id> from daemon
```

Internet P2P uses an invisible local `QWebEngineView` page
(`pages/native-wire.html`, Wireweave 0.3.64 plus locally bundled `nostr-tools`,
`xstate` and `qrcode-generator`). The QWebChannel bridge is limited to status,
pairing and files by opaque id with chunks up to 256 KiB. Receive writes into
`.part` files with unique names and SHA-256. JavaScript cannot control shell
commands, URLs or paths. Direct WebRTC is preferred. Relay fallback requires
consent according to `relay_fallback` and never runs silently. Two-device
WebRTC and relay transfers still need physical validation.

## AirPlay

Send: AirPlay mode in `finn-share-ui` uses doubletake
(`tools/fetch-doubletake.sh`, pinned v0.5.0) and PipeWire RAOP audio.
ThrowBeam is detected as an experimental comparison candidate. Settings has a
separate AirPlay sender section and an Open AirPlay button.

Receive: use `finnshare airplay receivers`,
`finnshare airplay receiver start mirror|audio`, `finnshare airplay receiver stop`,
`finnshare airplay receiver status`, Settings -> AirPlay receiver, or the
AirPlay mode in `finn-share-ui`. Only one receiver profile runs at a time
because the profiles use conflicting AirPlay ports.

## Diagnostics

```bash
finnshare doctor                    # AirDrop and AirPlay overview (read-only)
finnshare airdrop doctor --json     # machine-readable Owly/radio report
finnshare airplay receivers --json
finnshare pair --status --json
```

`GET /api/diagnostics` returns redacted JSON and a plain-text `report` with
version, platform, interfaces, multicast probe, Bluetooth, AirPlay engines,
Internet P2P and relay state, protocol state, browser bridge and paired-device
count. Recent errors are sanitized and contain no keys, tokens, pairing codes,
paths or file names. Settings -> Diagnostics can export the report to
`~/Downloads/finnshare-diagnostics.txt` and clear the history.

## Security properties

Incoming files always go to `*.part`, are checked for the announced size and
SHA-256, and are renamed atomically. Existing files are never overwritten.
Path traversal, absolute paths, `..`, control characters and Windows device
names are sanitized. Nothing is opened or executed automatically.

The local API is bound to a user-private Unix socket (0700) and 127.0.0.1
with a token (0600), Host/Origin/CSRF checks and `Cache-Control: no-store`.
Browser pairing uses a single-use 6-digit code (2 minute TTL, rate-limited),
explicit local confirmation, in-memory short-lived bridge tokens and an
upload-only send endpoint with no arbitrary filesystem actions.

External engines (Owly, doubletake, UxPlay, Shairport Sync, the rqs bridge)
run as separate processes. The core keeps confirmation, download folder and
security policy. Incoming offers use the same approval window. Auto-accept is
off by default and only available for cryptographically paired peers.
Locked-screen or background-disabled offers are rejected with an explicit
reason. Wireweave receive writes chunks only through native C++ into `.part`
files with unique names and SHA-256, never into arbitrary JavaScript paths.

## Documentation

- [PLAN.md](PLAN.md): implementation plan and status
- [docs/FINNOS-TESTING.md](docs/FINNOS-TESTING.md): test FinnShare with FinnOS before release
- [docs/LICENSING.md](docs/LICENSING.md): GPL/MIT boundary and third-party components
- [finnos-integration/README.md](finnos-integration/README.md): apply the MIT integration to a FinnOS test checkout
- [docs/AUDIT.md](docs/AUDIT.md): upstream audit, test baseline, dependencies
- [docs/DECISIONS.md](docs/DECISIONS.md): component decisions and open evaluations
- [docs/ISSUE-39.md](docs/ISSUE-39.md): requirement-by-requirement mapping
- [docs/HARDWARE-TESTS.md](docs/HARDWARE-TESTS.md): manual test procedure
- [docs/HARDWARE-TEST-REPORT.md](docs/HARDWARE-TEST-REPORT.md): current results
- [docs/LICENSE-INVENTORY.md](docs/LICENSE-INVENTORY.md) and
  `sbom/finnshare-sbom.json`
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- [docs/OWLY-PR-REVIEW.md](docs/OWLY-PR-REVIEW.md)
- [CREDITS.md](CREDITS.md): upstream projects, libraries and references

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Contributions go to this repository
under GPL-3.0-or-later. Keep MIT FinnOS integration files in
`finnos-integration/` under the MIT license.

## Credits

FinnShare is mainly a fork of [MultiDrop](https://github.com/digitaldanis/multidrop).
The full list of upstream projects, libraries and references is in
[CREDITS.md](CREDITS.md), with license texts in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## License

GPL-3.0-or-later for the application; see [LICENSE](LICENSE) and
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Files inside
`finnos-integration/` are MIT licensed under
[finnos-integration/LICENSE](finnos-integration/LICENSE). AirDrop and AirPlay are
trademarks of Apple Inc.; Quick Share is a trademark of Google LLC and Samsung
Electronics. FinnShare is not affiliated with or endorsed by them.
