<p align="center">
  <img src="assets/finnshare-symbolic.svg" width="72" height="72" alt="FinnShare symbol">
</p>

<h1 align="center">FinnShare</h1>

<p align="center">Nearby file sharing and AirPlay for FinnOS</p>

FinnShare is the pre-production system component for file sharing and AirPlay
on FinnOS. One daemon serves the CLI, the browser/PWA UI, the native Qt 6 and
FinnUI window, and the FinnOS surfaces in Settings, Quick Settings and Finn
Files.

It is a GPL-3.0-or-later fork of
[MultiDrop](https://github.com/digitaldanis/multidrop), pinned at commit
`60119f5d32ae2c68ca755c04776e0d62b6a43489`. FinnShare keeps the MultiDrop
backends, security model and test suite as the baseline and adds FinnOS
packaging, the Owly v0.5.0 AirDrop adapter, AirPlay receiver management,
machine-readable capabilities, the V1 daemon API, the native UI and the
Wireweave Internet P2P transport.

The official FinnOS release does not include the integration yet. The MIT
integration files are staged in
[`finnos-integration/`](finnos-integration/) for pre-production testing, with
a review target of 2026-12-24. See
[docs/FINNOS-TESTING.md](docs/FINNOS-TESTING.md).

## Capabilities

| Surface | State | Notes |
|---|---|---|
| LocalSend | baseline | Protocol v2.2, LAN fallback, `.part` writes and SHA-256 checks |
| Quick Share baseline | default | Wi-Fi LAN, BLE wake-up, mDNS and QR flow |
| Quick Share `rqs_lib` | experimental | open-quickshare v0.21.0 through the separate `finnshare-rqs-bridge` process; `engine = "rqs"` or `"auto"` |
| AirDrop | beta | Owly v0.5.0 through the omdrop helper or native `owly` CLI; concurrent mode is experimental and hardware dependent |
| AirPlay send | beta | doubletake v0.5.0 as a separate process and PipeWire RAOP audio |
| AirPlay receive | beta | UxPlay 1.73.7 for screen and audio, or Shairport Sync for audio only; one active profile at a time |
| Browser to FinnShare | implemented | One-time code and QR, local approval, short-lived token, upload-only send endpoint and `/pair` page |
| Internet P2P | implemented, VM bridge tested | Hidden Qt WebEngine with Wireweave 0.3.64, local JS bundles, direct WebRTC and consent-gated NIP-59 relay fallback |
| Native UI `finn-share-ui` | implemented, VM verified | Share and AirPlay modes, incoming offer window, relay consent, Quick Share QR, browser QR/PIN and single-instance activation |
| FinnOS integration | implemented, VM verified | Settings page, Quick Settings Share and AirPlay actions, Finn Files action; MIT files live in `finnos-integration/` |
| Browser to browser PWA | baseline | TURN and relay fallback for the web edition remain deferred |

Hardware tests with Apple, Android and Windows devices are `NOT RUN` until the
manual procedure in [docs/HARDWARE-TESTS.md](docs/HARDWARE-TESTS.md) is
executed. See [docs/HARDWARE-TEST-REPORT.md](docs/HARDWARE-TEST-REPORT.md).

## Components

| Component | Entry point | Role | License |
|---|---|---|---|
| Daemon | `finnshared` | Transfer state, incoming offers, history, paired devices, local API, notifications, web UI and browser bridge | GPL-3.0-or-later |
| CLI | `finnshare` | Device discovery, send and receive, settings, diagnostics, pairing and AirPlay controls | GPL-3.0-or-later |
| Native UI | `finn-share-ui` | Qt 6, C++20 and QML window with Share and AirPlay modes, offers and hidden Wireweave transport | GPL-3.0-or-later |
| Web and PWA | `pages/` and daemon web UI | Browser UI, pairing panel, QR download and Wireweave web client | GPL-3.0-or-later |
| FinnOS integration | `finnos-integration/` | Settings page, Quick Settings, Finn Files action, bridge library, desktop entry, icons, user unit, installer and FinnOS patch | MIT |
| External engines | `packaging/engines.toml` | Owly, doubletake, UxPlay, Shairport Sync and open-quickshare as separate processes | own licenses |

## FinnOS integration

The MIT integration is staged inside this repository so a tester can clone one
project and test the complete FinnOS surface:

- [`finnos-integration/patches/finnshare-finnos-4862b78d.patch`](finnos-integration/patches/finnshare-finnos-4862b78d.patch):
  Settings page, Quick Settings actions, Finn Files action, bridge library,
  icon, translations, tests and the QML style environment fix for FinnOS
  commit `4862b78d`
- [`finnos-integration/files/`](finnos-integration/files/): hidden desktop
  entry, icons and hardened `finnshared` systemd user unit
- [`finnos-integration/scripts/install-user.sh`](finnos-integration/scripts/install-user.sh):
  per-user install without root
- [`finnos-integration/LICENSE`](finnos-integration/LICENSE): MIT license for
  the integration directory

The integration speaks to FinnShare only through the daemon Unix socket,
`finn-share-ui` and `systemctl --user`. FinnOS remains MIT; no GPL code or
library is linked into it. The application and the MIT directory keep separate
licenses. See [docs/LICENSING.md](docs/LICENSING.md) and
[finnos-integration/README.md](finnos-integration/README.md).

Quick test setup:

```bash
# 1. Build FinnShare and the native UI
python3 -m venv .venv
.venv/bin/pip install -e '.[test]'
cmake -S apps/finn-share-ui -B build/finn-share-ui
cmake --build build/finn-share-ui -j2
sudo cmake --install build/finn-share-ui

# 2. Apply the MIT patch to a FinnOS test checkout
git clone https://github.com/Finn-Technologies/FinnOS.git finnos-test
cd finnos-test
git checkout -b finnshare-test 4862b78d0f5dbcff5db3a1b5ce53c7b9c5b713a7
git am /path/to/Share/finnos-integration/patches/finnshare-finnos-4862b78d.patch
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build -j"$(nproc)"
sudo cmake --install build

# 3. Install the user integration files
cd /path/to/Share/finnos-integration
./scripts/install-user.sh
systemctl --user daemon-reload
systemctl --user enable --now finnshared
```

Restart the shell or log in again after installation. Full checks, cleanup and
troubleshooting are in [docs/FINNOS-TESTING.md](docs/FINNOS-TESTING.md).

## Quick start

```bash
git clone https://github.com/Finn-Technologies/Share.git
cd Share
python3 -m venv .venv
.venv/bin/pip install -e '.[test]'
.venv/bin/finnshare info
.venv/bin/finnshare doctor            # read-only hardware and engine diagnostics
.venv/bin/finnshare devices
.venv/bin/finnshare receive --accept ask
.venv/bin/finnshared                  # background daemon
```

Configuration and state paths:

| Path | Purpose |
|---|---|
| `~/.config/finnshare/config.toml` | Daemon settings; `FINNSHARE_CONFIG` overrides; legacy `MULTIDROP_CONFIG` is still read |
| `~/.local/share/finnshare/` | State, keys, paired devices and Wireweave data |
| `$XDG_RUNTIME_DIR/finnshare/` | Local API socket, UI activation socket and runtime files |
| `~/Downloads/finnshare` | Received files |

## Settings API

The daemon is the only writer for `config.toml`. The CLI, web UI, native UI
and FinnOS Settings page use the local API over the private Unix socket. The
endpoint is also bound to 127.0.0.1 with a token, Host/Origin checks and
`Cache-Control: no-store`.

| Endpoint | Purpose |
|---|---|
| `GET /api/status`, `GET /api/capabilities` | Protocol state, engines and capabilities |
| `GET /api/settings`, `PATCH /api/settings` | Read and update V1 settings; restarts only affected backends |
| `GET /api/diagnostics` | Redacted JSON and plain-text report |
| `GET/POST/DELETE /api/paired` | Paired cryptographic identities and revocation |
| `DELETE /api/history` | Clear transfer history |
| `/api/airplay/*` | Sender and receiver control |
| `/api/bridge/*`, `/pair` | Browser pairing and upload-only bridge |

```bash
finnshare settings
finnshare settings --json
finnshare settings --alias "My PC" --download-dir ~/Downloads/finnshare \
  --prefer quickshare,airdrop,localsend --airdrop on --accept ask
```

V1 settings include `enabled`, `visible_at_lock_screen`, `background_receive`,
`start_at_login`, `internet_p2p`, `browser_download_qr`, `relay_fallback`
(`ask`, `never`, `paired`), `auto_accept_paired` (off by default, fingerprints
only), `open_download_after_transfer` and history persistence.

## Engines and diagnostics

External engines are pinned in
[`packaging/engines.toml`](packaging/engines.toml):

| Engine | Use | Pin |
|---|---|---|
| Owly | AirDrop and AWDL radio service | v0.5.0 `9d4b0fe23ba0` |
| doubletake | AirPlay screen and audio sender | v0.5.0 `e18f85d` |
| UxPlay | AirPlay screen and audio receiver | v1.73.7 |
| Shairport Sync | Optional audio-only AirPlay receiver | 5.8.2 |
| open-quickshare | Experimental Quick Share bridge | v0.21.0 `112495ebb0dc` |

```bash
finnshare doctor
finnshare airdrop doctor [--json]
finnshare airplay receivers --json
finnshare pair --status --json
```

`finnshare doctor` and `finnshare airdrop doctor` are read-only. AirDrop uses
Owly v0.5.0 and explains shared, concurrent, exclusive and active-monitor modes
from the detected adapter. The GUI never forces `--switch-channel`; the CLI
only uses it for a shared-mode access point outside channels 6, 44 and 149.

## Security model

- Incoming files write to `*.part`, pass size and SHA-256 checks and move into
  place atomically. Existing files are never overwritten.
- Path traversal, absolute paths, `..`, control characters and Windows device
  names are sanitized.
- The local API uses a 0700 Unix socket, a 0600 token, Host/Origin checks and
  `Cache-Control: no-store`.
- Incoming offers require approval. Auto-accept is off by default and only
  available for cryptographically paired peers.
- Browser tokens are short-lived and upload-only. The bridge cannot request
  local paths or raw protocol actions.
- External engines run as separate processes. Relay fallback in Wireweave asks
  for consent and follows `relay_fallback`.
- Wireweave writes chunks through native C++ into `.part` files with SHA-256.
  JavaScript has no shell, URL or arbitrary path control.

## Testing

```bash
.venv/bin/python -m compileall -q src/finnshare
.venv/bin/pytest -q
.venv/bin/python tools/generate-sbom.py
```

Current status on 2026-12-17: `262 passed, 8 skipped`. The FinnOS test tree
passes `tests/test_settings_pages.py` (17 tests) and
`tests/test_qml_app_dialogs.py` (2 tests). CMake builds of `finn-share-ui`,
`finn-settings`, `finn-files` and `finn-shell` passed in the VM. Hardware and
two-device tests remain `NOT RUN` or `NOT TESTED`; see
[docs/HARDWARE-TEST-REPORT.md](docs/HARDWARE-TEST-REPORT.md).

## Documentation

| Document | Content |
|---|---|
| [docs/FINNOS-TESTING.md](docs/FINNOS-TESTING.md) | Pre-production FinnOS setup and Quick Settings checks |
| [docs/LICENSING.md](docs/LICENSING.md) | GPL and MIT boundary, FinnUI and third-party notes |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Daemon, backends, native UI and Wireweave design |
| [docs/AUDIT.md](docs/AUDIT.md) | Upstream audit, baseline and dependencies |
| [docs/DECISIONS.md](docs/DECISIONS.md) | Component decisions and deferred work |
| [docs/ISSUE-39.md](docs/ISSUE-39.md) | AirDrop Issue #39 mapping |
| [docs/HARDWARE-TESTS.md](docs/HARDWARE-TESTS.md) | Manual hardware test procedure |
| [docs/HARDWARE-TEST-REPORT.md](docs/HARDWARE-TEST-REPORT.md) | VM and hardware results |
| [docs/OWLY-PR-REVIEW.md](docs/OWLY-PR-REVIEW.md) | Open Owly pull request review |
| [docs/LICENSE-INVENTORY.md](docs/LICENSE-INVENTORY.md) and `sbom/finnshare-sbom.json` | Generated license inventory and SBOM |
| [PLAN.md](PLAN.md) | Implementation phases and current status |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Issue reports, development setup and pull request rules |
| [CREDITS.md](CREDITS.md) | Upstream projects, libraries and references |

## Credits and license

FinnShare is mainly a fork of
[MultiDrop](https://github.com/digitaldanis/multidrop) by digitaldanis.
[CREDITS.md](CREDITS.md) lists the upstream projects, including Owly,
omdrop-plugin, NearDrop, LocalSend, open-quickshare, doubletake, UxPlay,
Shairport Sync, PipeWire, Wireweave, FinnOS and FinnUI.

The application is licensed under GPL-3.0-or-later; see [LICENSE](LICENSE) and
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Files inside
`finnos-integration/` are MIT licensed under
[finnos-integration/LICENSE](finnos-integration/LICENSE).

AirDrop and AirPlay are trademarks of Apple Inc. Quick Share is a trademark of
Google LLC and Samsung Electronics. FinnShare is not affiliated with or
endorsed by them.
