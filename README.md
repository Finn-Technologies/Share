<h1 align="center"><img src="assets/finnshare-symbolic.svg" width="72" height="72" alt="Handshake symbol"> Handshake</h1>

<p align="center">File sharing and AirPlay for FinnOS</p>

Handshake lets a FinnOS computer exchange files with nearby phones, tablets and PCs, and use AirPlay for screen and audio. It speaks the protocols those devices already support: AirDrop, Quick Share, LocalSend and AirPlay. Handshake Web and internet P2P over Wireweave cover browser to browser and browser to desktop transfers when a local network is not enough.

The daemon runs in the background. FinnOS reaches it from Settings, Quick Settings, Finn Files and incoming-file windows. The same service provides a CLI, a browser UI and a native window for testing and other Linux systems.

This repository is the pre-production home for Handshake. The official FinnOS release does not include it yet. The MIT integration files live in [`finnos-integration/`](finnos-integration/), so a tester can clone one project and try the full FinnOS setup. The steps are in [docs/FINNOS-TESTING.md](docs/FINNOS-TESTING.md).

Handshake is a GPL-3.0-or-later fork of [MultiDrop](https://github.com/digitaldanis/multidrop), pinned at commit `60119f5d32ae2c68ca755c04776e0d62b6a43489`.

## Features

| Feature | What it does | Status |
|---|---|---|
| LocalSend | Works with the LocalSend app on Android, iOS, Windows and Linux. Acts as the LAN fallback. | Baseline |
| Quick Share | Android and Samsung phones see the PC in their share menu. Includes BLE wake-up and a QR fallback. | Default |
| Quick Share via `rqs_lib` | Optional second Quick Share engine from open-quickshare, running as a separate process. | Experimental |
| AirDrop | Works with iPhone, iPad and Mac through Owly v0.5.0. Needs a supported Wi-Fi adapter and radio mode. | Beta |
| AirPlay send | Sends screen and audio to an Apple TV or AirPlay receiver through doubletake and PipeWire. | Beta |
| AirPlay receive | Receives screen and audio with UxPlay, or audio only with Shairport Sync. | Beta |
| Desktop to browser | Handshake Web and the native app pair with one 6-digit code or find each other on the local network. Files move both ways over WebRTC, with an encrypted relay fallback for paired devices. | Implemented, VM and Chromium transfer passed |
| Local browser bridge | A browser on the same computer asks for access with a one-time code or QR. The local user confirms before the daemon issues a short-lived token. | Implemented |
| Internet P2P | Wireweave handles direct WebRTC transfers and a consent-based Nostr relay fallback between networks. | Implemented, two-device transfer not tested |
| Native window | `finn-share-ui` provides Share and AirPlay modes, incoming offers, QR codes and relay approval. | Implemented, VM tested |
| FinnOS integration | Adds Settings, Quick Settings actions and a Finn Files action. | Implemented, VM tested |

Device tests with Apple, Android and Windows hardware are still open. Run the procedure in [docs/HARDWARE-TESTS.md](docs/HARDWARE-TESTS.md) and record results in [docs/HARDWARE-TEST-REPORT.md](docs/HARDWARE-TEST-REPORT.md).

## Interface

The native window, the FinnOS Settings page, the Quick Settings launcher and both web interfaces use the same design: Fixel Text and Fixel Display, one FinnOS blue accent (`#0066DB`), pill buttons, 24 px cards and temporary windows, 16 px file strips and inputs, and hand gesture art for each transfer stage. Light and dark themes share the layout. Reduced motion swaps the hand animation for a still pose.

### Handshake Web

`pages/` is the installable browser app for browser to browser and browser to desktop sharing. Open the pairing panel on both devices, show a code on one side and enter it on the other, or scan the desktop QR. Nearby devices on the same network appear on the radar without pairing. The page works as a PWA and deploys to GitHub Pages through `.github/workflows/pages.yml`.

Set `daemon.web_share_url` in `config.toml` when the page is not hosted at `https://finn-technologies.github.io/Share/`. The desktop pairing QR encodes `<web_share_url>#pair=<code>` so the browser joins directly.

![Handshake Web](docs/screenshots/handshake-web-light.png)

### Share window

- **Share and AirPlay** sit in a centered switch at the top. AirPlay covers receivers, mirroring and audio output on this device.
- **Layout** keeps chosen files at the top, nearby devices in the middle and the primary actions plus browser share, code entry and web UI links at the bottom.
- **Empty state** asks for files first with the waving hand. Nearby devices appear after a file or folder is chosen.
- **File and folder picker** is an in-window chooser with places on the left, a path bar, filter and multi-select list. Lists scroll and support keyboard navigation.
- **Nearby devices** use a flat 2D radar for up to six devices. More devices continue in the icon grid, so lists of 10 or more stay reachable without a separate mode. Several devices can be selected at once; selected devices turn blue with a check badge.
- **Sending and sent views** are borderless stages: hand gesture, target, progress, remaining time and background/cancel actions. The gesture moves from receiving to sending through a handshake, then the paper plane and OK hand take over.
- **Popups** (pairing code, code entry, browser QR, Quick Share QR, relay consent) are glass cards with one task each, centered content and a thin scrollbar when needed. Code pairing from Quick Settings opens as a compact sheet without the main window behind it.
- **Background transfers and incoming offers** use separate 24 px frosted glass windows with backdrop blur. Completion, failure and service messages use native desktop notifications. There is no notice window.
- **Web interfaces** use the same hand mark, Fixel fonts, blue accent, pill buttons and radius scale, with a flat radar and a column layout on narrow screens.

### FinnOS integration

- **Settings** opens a Handshake page with the device banner and the everyday sections: Sharing, Who can send files, and When receiving. Protocol order, background receiving, relays, paired devices and diagnostics sit under Advanced.
- **Quick Settings** has a Share action with four items: Send files, Show code, Enter code and Open Handshake. AirPlay is a separate action and appears only when an AirPlay engine is installed.
- **Finn Files** has a Share with Handshake action that passes the selected files to the same native window.

### Screenshots from the FinnOS VM

| Handshake Share window, files selected | Empty state |
|---|---|
| ![Handshake Share window with three files selected](docs/screenshots/share-files.png) | ![Empty Handshake Share window](docs/screenshots/share-empty.png) |

| Browser sharing with QR and access code | Pairing code entry |
|---|---|
| ![Browser sharing sheet](docs/screenshots/browser-share.png) | ![Pairing code entry sheet](docs/screenshots/pairing-enter.png) |

| Quick Settings launcher | Handshake Settings page |
|---|---|
| ![Quick Settings Share launcher](docs/screenshots/quick-settings-share.png) | ![Handshake Settings page](docs/screenshots/settings.png) |

| AirPlay page |
|---|
| ![Handshake AirPlay page](docs/screenshots/airplay.png) |

The screenshots come from the installed build in the FinnOS test VM. Wire-based pairing and discovery need a second Handshake peer. The interfaces were tested, but no second physical device was available for these captures.

## How it fits together

| Part | What it does | License |
|---|---|---|
| `finnshared` | Runs transfers, incoming offers, history, paired devices, notifications and the local API | GPL-3.0-or-later |
| `finnshare` | CLI for devices, sending, receiving, settings, diagnostics, pairing and AirPlay | GPL-3.0-or-later |
| `finn-share-ui` | Native Qt 6 and FinnUI window for Share, AirPlay, offers and relay consent | GPL-3.0-or-later |
| Web UI and PWA | Browser interface, pairing panel and QR download | GPL-3.0-or-later |
| `finnos-integration/` | Settings patch, Quick Settings, Finn Files action, bridge, desktop entry, icons, user service and installer | MIT |

External engines run as separate programs and keep their own licenses. Pinned versions are in [`packaging/engines.toml`](packaging/engines.toml).

## Using it on FinnOS

- **Settings**: set the alias, download folder, protocol order, visibility, AirDrop status, AirPlay receiver, paired devices, diagnostics and history.
- **Quick Settings**: Share opens Send files, Show code, Enter code and Open Handshake. AirPlay appears only with an installed AirPlay sender.
- **Finn Files**: select files, open the context menu and choose Share with Handshake.

Incoming files always open an approval window first. Auto-accept is off by default and only enabled for paired devices.

## Test the FinnOS integration

The MIT integration lives in [`finnos-integration/`](finnos-integration/) under its own [MIT license](finnos-integration/LICENSE). It holds the patch for FinnOS commit `8a72b4cc`, the desktop entry, icons, hardened systemd user unit and a per-user installer. It is pre-production staging.

```bash
# Build the application and native window
python3 -m venv .venv
.venv/bin/pip install -e '.[test]'
cmake -S apps/finn-share-ui -B build/finn-share-ui
cmake --build build/finn-share-ui -j2
sudo cmake --install build/finn-share-ui

# Apply the MIT patch to a FinnOS test checkout
git clone https://github.com/Finn-Technologies/FinnOS.git finnos-test
cd finnos-test
git checkout -b finnshare-test 8a72b4cc5aa8cbd482bcbaa09b76c9c6bfe954f3
git apply /path/to/Share/finnos-integration/patches/finnshare-finnos-handshake.patch
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build -j"$(nproc)"
sudo cmake --install build

# Install the desktop entry, icons and user service
cd /path/to/Share/finnos-integration
./scripts/install-user.sh
systemctl --user daemon-reload
systemctl --user enable --now finnshared
```

Restart the shell or log in again after installation. The full guide, checks, cleanup and troubleshooting are in [docs/FINNOS-TESTING.md](docs/FINNOS-TESTING.md).

## Build and run from source

```bash
git clone --recurse-submodules https://github.com/Finn-Technologies/Share.git
cd Share
python3 -m venv .venv
.venv/bin/pip install -e '.[test]'
.venv/bin/finnshare info
.venv/bin/finnshare doctor
.venv/bin/finnshare devices
.venv/bin/finnshare receive --accept ask
.venv/bin/finnshared
```

The detailed build steps for the Python app, native window, web UI and optional engines are in [docs/BUILD.md](docs/BUILD.md). `finnshare doctor` and `finnshare airdrop doctor` are read-only and show the detected hardware, radio mode and installed engines.

### Files and paths

| Path | Purpose |
|---|---|
| `~/.config/finnshare/config.toml` | Settings; the daemon is the only writer |
| `~/.local/share/finnshare/` | State, keys, paired devices and Wireweave data |
| `$XDG_RUNTIME_DIR/finnshare/` | Local API socket, UI activation socket and runtime files |
| `~/Downloads/finnshare` | Received files |

`FINNSHARE_CONFIG` overrides the config path. The legacy `MULTIDROP_CONFIG` variable is still read.

## Settings and diagnostics

The daemon exposes a local API over a user-private Unix socket and a token-protected loopback address. The CLI, web UI, native window and FinnOS Settings page all use it, so they never write `config.toml` directly.

```bash
finnshare settings
finnshare settings --json
finnshare settings --alias "My PC" --download-dir ~/Downloads/finnshare \
  --prefer quickshare,airdrop,localsend --airdrop on --accept ask
finnshare pair --status
finnshare airplay receivers --json
```

The diagnostics report is redacted: version, platform, interfaces, engine state and recent errors, without keys, tokens, pairing codes, paths or file names. Settings exports it to `~/Downloads/finnshare-diagnostics.txt`.

## Security

- Received files write to `*.part`, pass size and SHA-256 checks and move into place atomically. Existing files are never overwritten.
- Path traversal, absolute paths, `..`, control characters and Windows device names are sanitized.
- Incoming offers need explicit approval. Auto-accept is off by default and only available for cryptographically paired devices.
- Browser tokens are short-lived and upload-only.
- External engines run as separate processes.
- Relay fallback in Wireweave asks for consent and follows the configured `relay_fallback` policy.

## Development and tests

```bash
.venv/bin/python -m compileall -q src/finnshare
.venv/bin/python -m pytest -q
.venv/bin/python tools/generate-sbom.py
```

The Python suite runs on Linux and Windows in CI. Hardware tests remain `NOT RUN` until someone runs the manual steps on real devices. Coding agents should read [AGENTS.md](AGENTS.md) before editing.

## Documentation

| Document | Content |
|---|---|
| [AGENTS.md](AGENTS.md) | Short guide for coding agents |
| [docs/BUILD.md](docs/BUILD.md) | Build steps for the app, native window, web UI and engines |
| [docs/FINNOS-TESTING.md](docs/FINNOS-TESTING.md) | FinnOS test setup and checks |
| [finnos-integration/README.md](finnos-integration/README.md) | How to apply the MIT integration |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Technical architecture |
| [docs/LICENSING.md](docs/LICENSING.md) | GPL and MIT boundary |
| [docs/HARDWARE-TESTS.md](docs/HARDWARE-TESTS.md) | Manual device test procedure |
| [docs/HARDWARE-TEST-REPORT.md](docs/HARDWARE-TEST-REPORT.md) | Current test results |
| [docs/OWLY-PR-REVIEW.md](docs/OWLY-PR-REVIEW.md) | Review of open Owly pull requests |
| [docs/LICENSE-INVENTORY.md](docs/LICENSE-INVENTORY.md) | Generated license inventory |
| [PLAN.md](PLAN.md) | Implementation phases and status |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Development and pull request rules |
| [CREDITS.md](CREDITS.md) | Upstream projects and libraries |

## Credits and license

Handshake is mainly a fork of [MultiDrop](https://github.com/digitaldanis/multidrop) by digitaldanis. [CREDITS.md](CREDITS.md) lists all upstream projects, including Owly, omdrop-plugin, NearDrop, LocalSend, open-quickshare, doubletake, UxPlay, Shairport Sync, PipeWire, Wireweave, FinnOS and FinnUI.

The application is GPL-3.0-or-later; see [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Files inside `finnos-integration/` are MIT licensed under [finnos-integration/LICENSE](finnos-integration/LICENSE).

AirDrop and AirPlay are trademarks of Apple Inc. Quick Share is a trademark of Google LLC and Samsung Electronics. Handshake is not affiliated with or endorsed by them.
