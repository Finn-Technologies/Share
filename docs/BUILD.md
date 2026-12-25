# Build and run Handshake

This guide covers the Python application, the native window, the web UI and the optional helper engines. Every command starts from the repository root.

## Requirements

- Python 3.11 or newer
- A C++20 compiler and CMake 3.22 or newer for `finn-share-ui`
- Qt 6 with Core, Gui, Widgets, Qml, Quick, QuickControls2, Network, Svg, WebChannel, WebEngineQuick and WebEngineWidgets
- The FinnOS FinnSDK (`find_package(FinnSDK REQUIRED)`)
- Git with submodule support

The native window build was tested in the FinnOS VM with the FinnSDK and Qt 6 from that image. On other Linux distributions, install the matching Qt 6 development packages and point CMake at the FinnSDK.

## Python application

```bash
git clone --recurse-submodules https://github.com/Finn-Technologies/Share.git
cd Share
python3 -m venv .venv
.venv/bin/pip install -e '.[test]'
.venv/bin/finnshare info
.venv/bin/finnshare doctor
```

Useful entry points:

| Command | Purpose |
|---|---|
| `.venv/bin/finnshare` | CLI for devices, sending, receiving, settings, pairing and AirPlay |
| `.venv/bin/finnshared` | Background daemon, local API and web UI |
| `.venv/bin/finnshare ui --open` | Print and open the local web UI |
| `.venv/bin/python -m pytest -q` | Run the Python test suite |

The CLI uses a running `finnshared` over the Unix socket. Add `--direct` when you want a one-off transfer without the daemon.

## Native window `finn-share-ui`

```bash
cmake -S apps/finn-share-ui -B build/finn-share-ui
cmake --build build/finn-share-ui -j2
sudo cmake --install build/finn-share-ui
```

During development you can skip the install and run the binary from the build directory:

```bash
./build/finn-share-ui/finn-share-ui
```

The UI starts in Share mode. `--airplay` opens the AirPlay page, `--share <paths>` preselects files, and `--pair-show` or `--pair-enter` opens the compact pairing sheet.

The window talks to `$XDG_RUNTIME_DIR/finnshare/finnshared.sock`. If the daemon is not running, start `.venv/bin/finnshared` in another terminal first.

## Web UI and PWA

The self-hosted web UI is served by `finnshared` on `127.0.0.1:53319` by default. Run `.venv/bin/finnshare ui` to print the address with its token.

The public Handshake Web app lives in `pages/`. Serve it as a static directory with any HTTP server and open it over HTTPS or localhost so WebRTC and the service worker work:

```bash
python3 -m http.server 8080 --directory pages
```

The GitHub workflow `.github/workflows/pages.yml` publishes `pages/` to GitHub Pages on pushes to `main`.

## Optional engines

| Engine | Install | Used for |
|---|---|---|
| Owly v0.5.0 | `tools/build-owly.sh` then install the package | AirDrop radio |
| doubletake v0.5.0 | `tools/fetch-doubletake.sh` | AirPlay screen and audio send |
| UxPlay 1.73.7 | Distribution package or source | AirPlay mirroring and audio receive |
| Shairport Sync | Distribution package | AirPlay audio-only receive |
| open-quickshare bridge | `tools/build-rqs-bridge.sh` | Experimental Quick Share engine |

`finnshare doctor` and `finnshare airdrop doctor` show what is installed without changing network settings.

## Tests and checks

```bash
.venv/bin/python -m compileall -q src/finnshare
.venv/bin/python -m pytest -q
.venv/bin/python tools/generate-sbom.py
git diff --check
```

The Python suite runs on Linux and Windows in CI. Hardware checks are manual; see `docs/HARDWARE-TESTS.md`. A VM pass is not a substitute for those tests.

## FinnOS test build

The MIT patch in `finnos-integration/patches/finnshare-finnos-handshake.patch` applies to FinnOS `main` at `8a72b4cc`. `docs/FINNOS-TESTING.md` lists the full setup, the checks on each surface and the cleanup steps.
