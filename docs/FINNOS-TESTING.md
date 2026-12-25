# Testing Handshake with FinnOS before release

This guide sets up a FinnOS test checkout and checks the Handshake surfaces: Settings, Quick Settings, Finn Files and incoming offers. The integration is pre-production and stays out of the official FinnOS release until the checks and hardware tests pass.

Two license boundaries stay separate:

- The GPL-3.0-or-later application lives in the repository root, `src/`, `apps/`, `pages/` and `tests/`.
- The MIT integration lives in `finnos-integration/` under `finnos-integration/LICENSE`. It contains the Qt Settings patch, Quick Settings entries, the Finn Files action, the bridge library, desktop entry, icons, systemd user unit, installer and patch file. It must not contain GPL code.

The integration talks to Handshake only through the daemon Unix socket, the `finn-share-ui` process and `systemctl --user`. No GPL code or library is linked into FinnOS.

## What the integration adds

| Surface | Result |
|---|---|
| Settings | A Handshake page that reads and writes settings through the daemon API, shows AirDrop status, exports diagnostics and clears history |
| Quick Settings | A Share action with the Handshake symbol, plus an AirPlay action that appears only when an AirPlay sender engine is installed |
| Finn Files | A Share with Handshake context action that passes selected files to `finn-share-ui --share` |
| Incoming offers | `finnshared` starts `finn-share-ui --offer <id>` as a separate process |
| Session setup | Hidden `NoDisplay=true` desktop entry, icons and a hardened `finnshared` systemd user unit |

The native Rust Settings workspace in current FinnOS main also has a Handshake page with id `handshake`. The Share UI opens that page by passing `handshake` first and also passes `--page finnshare` for the older Qt Settings app.

## Before you start

- A FinnOS test checkout with FinnSDK and Qt 6, for example `https://github.com/Finn-Technologies/FinnOS`. Use a branch or fork, not `main`.
- The MIT integration files from this repository, including the patch for the FinnOS test checkout.
- Optional engines for the parts you want to test: Owly for AirDrop, doubletake for AirPlay send, UxPlay or Shairport Sync for AirPlay receive. The Settings, Quick Settings and Files surfaces work without them.
- A test account or VM. The steps install a user service and files under `~/.config`, `~/.local/share` and `/usr/local`.

## 1. Build and install the application

```bash
python3 -m venv .venv
.venv/bin/pip install -e '.[test]'
```

The native window needs the FinnOS FinnSDK and Qt 6 WebEngine/WebChannel:

```bash
cmake -S apps/finn-share-ui -B build/finn-share-ui
cmake --build build/finn-share-ui -j2
sudo cmake --install build/finn-share-ui
```

The desktop entry and systemd unit expect `finnshared` and `finn-share-ui` on the session `PATH`. For a quick UI test from a checkout, run the daemon directly:

```bash
.venv/bin/finnshared
```

For the user unit, install the Python package somewhere that provides `/usr/bin/finnshared`, or point `ExecStart` in the test unit at `.venv/bin/finnshared`. Check `ReadWritePaths` against the configured download, config and state folders.

## 2. Apply the MIT patch to the FinnOS checkout

```bash
git clone https://github.com/Finn-Technologies/FinnOS.git finnos-test
cd finnos-test
git checkout -b handshake-test 8a72b4cc5aa8cbd482bcbaa09b76c9c6bfe954f3
git apply /path/to/Share/finnos-integration/patches/finnshare-finnos-handshake.patch
```

The patch is based on FinnOS commit `8a72b4cc`. If the checkout is newer, rebase the branch or apply the patch on a fresh branch from that base and resolve conflicts.

The patch changes these FinnOS files:

- `apps/settings/ui/FinnSharePage.qml`, `apps/settings/ui/SettingsApp.qml` and `apps/settings/settings_controller.{hpp,cpp}`
- `apps/files/ui/FilesApp.qml` and `apps/files/files_controller.{hpp,cpp}`
- `src/common/finnshare_integration.{hpp,cpp}`
- `src/shell/core/shell_corona.{hpp,cpp}` and `src/shell/ui/desktop/ControlCenterPopover.qml`
- `assets/icons/shell/finnshare.svg` and `assets/icons/check.svg`
- `src/ui/i18n/en.json`, `src/ui/i18n/tr.json` and `src/ui/i18n/de.json`
- `src/ui/qml/finn_qml_app.cpp`, which removes `QT_STYLE_OVERRIDE=finn` for QML apps so `QtQuick.Controls` does not look for a QML module named `finn`
- `tests/test_settings_pages.py` and `tests/test_qml_app_dialogs.py`

Packaging files in `finnos-integration/`:

- `files/usr/share/applications/org.finnos.FinnShare.desktop`
- `files/usr/share/icons/hicolor/scalable/apps/org.finnos.FinnShare.svg` and `org.finnos.FinnShare-symbolic.svg`
- `files/usr/lib/systemd/user/finnshared.service`
- `scripts/install-user.sh`
- `LICENSE` and `docs/licensing.md`

Keep these files in `finnos-integration/` with the MIT license. Do not copy GPL application code there and do not link GPL libraries into FinnOS.

Build and install the FinnOS test tree:

```bash
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build -j"$(nproc)"
sudo cmake --install build
```

When a shared FinnUI or Qt library changes, build and install the full tree, not one app target. Otherwise an installed app can load a different library version and fail at start.

Install the desktop entry, icons and user service:

```bash
cd /path/to/Share/finnos-integration
./scripts/install-user.sh
systemctl --user daemon-reload
systemctl --user enable --now finnshared
```

`install-user.sh` expects `finnshared` on `PATH`. If the test install uses another prefix, update the test desktop entry and user unit first. Restart the shell or log out and back in so the shell loads the new QML and the updated desktop entry.

## 3. Check the surfaces

Quick Settings:

- Open the popover. The Share action shows the Handshake symbol and starts `finn-share-ui --share`.
- The AirPlay action stays hidden without an AirPlay sender engine and appears when one is installed. It opens `finn-share-ui --mode airplay`.

Settings:

- Open Settings, Network, Handshake.
- Change the alias or a toggle and save. The daemon API writes the change and restarts only affected backends.
- Export diagnostics. The file appears at `~/Downloads/finnshare-diagnostics.txt` without keys, tokens, paths or file names.
- Clear history and confirm that the history file is removed when history persistence is off.

Finn Files:

- Select files, open the context menu and choose Share with Handshake.
- The running `finn-share-ui` process receives the file list, or a new process starts with `--share <paths>`.

Incoming offers:

- Send a file from another device on the same network.
- `finnshared` starts `finn-share-ui --offer <id>` as a child process.
- Accepting saves the file to the download folder. Declining closes the offer window.

Reload check:

- Open the Handshake window and click the settings gear. It must open the Handshake page in the native Settings app (`handshake`) or in the older Qt Settings page (`--page finnshare`).

## 4. Keep the test build out of the official release

Use a branch or fork. Do not open a pull request against FinnOS `main` until the hardware tests in `docs/HARDWARE-TESTS.md` pass and `docs/HARDWARE-TEST-REPORT.md` has results instead of `NOT RUN`.

To remove the test integration:

```bash
systemctl --user disable --now finnshared
rm -f ~/.local/share/applications/org.finnos.FinnShare.desktop
rm -f ~/.local/share/icons/hicolor/scalable/apps/org.finnos.FinnShare*.svg
rm -f ~/.config/systemd/user/finnshared.service
systemctl --user daemon-reload
```

Then switch the FinnOS test checkout back to its base branch.

## Troubleshooting

- `finn-files: failed to load FilesApp.qml` with a QML warning about module `finn`: apply the `finn_qml_app.cpp` change from the patch. The session sets `QT_STYLE_OVERRIDE=finn` for the Qt Widgets style, and `QtQuick.Controls` reads it as a QML style name.
- Quick Settings actions missing after installation: restart the shell. Check that `finn-share-ui` resolves on the session `PATH` and that `$XDG_RUNTIME_DIR/finnshare/finnshared.sock` exists.
- `finnshared` cannot write downloads or state: compare the `ReadWritePaths` list in the unit with the configured folders.
- The settings gear opens the About page or nothing: check that the installed `finn-settings` is the expected version. The Share UI passes `handshake` and `--page finnshare`; the native Settings takes `handshake`, the older Qt Settings takes `--page finnshare`.
- A VM pass does not prove AirDrop, Quick Share or AirPlay works with a physical device. Record hardware results in `docs/HARDWARE-TEST-REPORT.md`.
