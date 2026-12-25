# Testing Handshake with FinnOS before release

This guide is for pre-production testing. It shows how to add the Handshake
surface to a test checkout of FinnOS so Quick Settings, Settings, Finn Files
and incoming offers can be checked before anything goes into an official
FinnOS release.

The two license boundaries stay separate:

- The GPL-3.0-or-later application, daemon, CLI, browser UI and native
  `finn-share-ui` live at the repository root and in `src/`, `apps/`, `pages/`
  and `tests/`.
- The MIT FinnOS integration files live in `finnos-integration/` under
  `finnos-integration/LICENSE`. They cover the Settings page, Quick Settings
  entries, the Finn Files action, the bridge library, the hidden desktop
  entry, icons, the systemd user unit, the installer and a FinnOS patch. The
  directory is staged here temporarily for pre-production testing (review
  target 2026-12-24). It is not part of the GPL application and must not
  contain GPL code.

The integration talks to Handshake only through the daemon Unix socket, the
`finn-share-ui` process and `systemctl --user`. No GPL code or library is
linked into FinnOS.

## What the FinnOS integration adds

| Surface | Result |
|---|---|
| Settings | A Handshake page that reads and writes settings through the daemon API, shows AirDrop hardware status, exports diagnostics and clears history |
| Quick Settings | A Share button with the Handshake symbol, plus an AirPlay button that appears only when an AirPlay sender engine is available |
| Finn Files | A "Share with Handshake" context action that passes the selected files to `finn-share-ui --share` |
| Incoming offers | `finnshared` starts `finn-share-ui --offer <id>` as a separate process |
| Session setup | Hidden `NoDisplay=true` desktop entry, icons and a hardened `finnshared` systemd user unit |

## Before you start

You need:

- A FinnOS test checkout with FinnSDK and Qt 6, for example
  `https://github.com/Finn-Technologies/FinnOS`. Use a branch or a fork, not
  `main`, for the test build.
- The MIT integration files in `finnos-integration/` from this repository,
  including the patch for a FinnOS test checkout.
- The external Handshake engines you want to test (Owly for AirDrop,
  doubletake for AirPlay send, UxPlay or Shairport Sync for AirPlay receive).
  None of these are required to test the Settings, Quick Settings or Files
  integration.
- A separate test account or VM. The steps below install a user service and
  files under `~/.config`, `~/.local/share` and `/usr/local`.

## 1. Build and install the GPL application

From this repository:

```bash
python3 -m venv .venv
.venv/bin/pip install -e '.[test]'
```

The native UI needs the FinnOS FinnSDK and Qt 6 WebEngine/WebChannel:

```bash
cmake -S apps/finn-share-ui -B build/finn-share-ui
cmake --build build/finn-share-ui -j2
sudo cmake --install build/finn-share-ui
```

The desktop entry and the systemd unit expect `finnshared` and
`finn-share-ui` in a path visible to the user session. With a virtualenv, run
the daemon from the checkout for a quick UI test:

```bash
.venv/bin/finnshared
```

For the systemd unit, install the Python package into a location that provides
`/usr/bin/finnshared`, or point `ExecStart` in your test unit at
`.venv/bin/finnshared`. Do not change `ReadWritePaths` blindly; the unit must
be allowed to write to the configured download folder, config folder and
state folder.

## 2. Apply the MIT integration files to the FinnOS test checkout

Clone a test checkout of FinnOS and apply the MIT patch from
`finnos-integration/patches/`:

```bash
git clone https://github.com/Finn-Technologies/FinnOS.git finnos-test
cd finnos-test
git checkout -b finnshare-test 8a72b4cc5aa8cbd482bcbaa09b76c9c6bfe954f3
git apply /path/to/Share/finnos-integration/patches/finnshare-finnos-handshake.patch
```

The patch is based on FinnOS commit `8a72b4cc`. If `finnos-test` already has
newer commits, rebase the test branch or apply the changes on a fresh branch
from that base. The patch changes these FinnOS source files:

- `apps/settings/ui/FinnSharePage.qml`, `apps/settings/ui/SettingsApp.qml`
  and `apps/settings/settings_controller.{hpp,cpp}`
- `apps/files/ui/FilesApp.qml` and
  `apps/files/files_controller.{hpp,cpp}`
- `src/common/finnshare_integration.{hpp,cpp}`
- `src/shell/core/shell_corona.{hpp,cpp}` and
  `src/shell/ui/desktop/ControlCenterPopover.qml`
- `assets/icons/shell/finnshare.svg`
- `src/ui/i18n/en.json`, `src/ui/i18n/tr.json` and `src/ui/i18n/de.json`
- `src/ui/qml/finn_qml_app.cpp`, which removes the session
  `QT_STYLE_OVERRIDE=finn` value for QML apps so `QtQuick.Controls` does not
  look for a QML module named `finn`
- the matching tests in `tests/test_settings_pages.py` and
  `tests/test_qml_app_dialogs.py`

The packaging part of `finnos-integration/` contains:

- `files/usr/share/applications/org.finnos.FinnShare.desktop`
- `files/usr/share/icons/hicolor/scalable/apps/org.finnos.FinnShare.svg`
  and `org.finnos.FinnShare-symbolic.svg`
- `files/usr/lib/systemd/user/finnshared.service`
- `scripts/install-user.sh`
- `LICENSE` and `docs/licensing.md`

Keep these files in `finnos-integration/` with the MIT license file. Do not
copy the GPL application code into that directory and do not link GPL
libraries into FinnOS.

Build the FinnOS components on the test branch:

```bash
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build -j"$(nproc)"
sudo cmake --install build
```

When you change a shared FinnUI/Qt library, build and install the full tree,
not only one app target. Otherwise an installed app can load a different
library version and fail at start.

Install the desktop entry, icons and systemd unit for the current user from
`finnos-integration/`:

```bash
cd /path/to/Share/finnos-integration
./scripts/install-user.sh
systemctl --user daemon-reload
systemctl --user enable --now finnshared
```

`install-user.sh` expects `finnshared` in `PATH`. If your test install uses a
prefix other than `/usr/bin`, adjust the test desktop entry and user unit to
that path before enabling them.

Restart the shell or log out and back in so the Quick Settings popover loads
the updated QML.

## 3. Check the integrated surfaces

Quick Settings:

- Open the Quick Settings popover. The Share button must show the Handshake
  symbol and start `finn-share-ui --share`.
- The AirPlay button must stay hidden when no AirPlay sender engine is
  installed and appear when one is available. It starts
  `finn-share-ui --mode airplay`.

Settings:

- Open Settings -> Network -> Handshake.
- Change the alias or a toggle and save. The change must be written through
  the daemon API and only the affected backends should restart.
- Export the diagnostics report. It must appear as
  `~/Downloads/finnshare-diagnostics.txt` without keys, tokens, paths or file
  names.
- Clear the history and confirm that the history file is removed when history
  persistence is disabled.

Finn Files:

- Select one or more files, open the context menu and click
  "Share with Handshake".
- A running `finn-share-ui` process should receive the file list, or a new
  process should start with `--share <paths>`.

Incoming offers:

- Send a file from another device on the same network.
- `finnshared` should start `finn-share-ui --offer <id>` as a child process.
- Accepting should save the file to the configured download folder. Declining
  should close the offer window.

## 4. Keep the test build out of the official release

Use a branch or fork for the FinnOS test changes. Do not open a pull request
against the official FinnOS `main` until the hardware tests in
`docs/HARDWARE-TESTS.md` pass and `docs/HARDWARE-TEST-REPORT.md` has real
results instead of `NOT RUN`.

To remove the test integration, stop and disable the user service, remove the
installed desktop entry and icons, and switch the FinnOS test checkout back
to its base branch:

```bash
systemctl --user disable --now finnshared
rm -f ~/.local/share/applications/org.finnos.FinnShare.desktop
rm -f ~/.local/share/icons/hicolor/scalable/apps/org.finnos.FinnShare*.svg
rm -f ~/.config/systemd/user/finnshared.service
systemctl --user daemon-reload
```

## Troubleshooting

- `finn-files: failed to load FilesApp.qml` with a QML warning about module
  `finn`: apply the `finn_qml_app.cpp` change from the MIT integration patch.
  The session sets `QT_STYLE_OVERRIDE=finn` for the Qt Widgets style, and
  `QtQuick.Controls` reads it as a QML style name. The patch includes the fix
  in `src/ui/qml/finn_qml_app.cpp`.
- Quick Settings buttons missing after an install: restart the shell. Check
  that `finn-share-ui` resolves in the session `PATH` and that
  `$XDG_RUNTIME_DIR/finnshare/finnshared.sock` exists.
- `finnshared` cannot write downloads or state: check the `ReadWritePaths`
  list in the user unit against the configured folders.
- Hardware results are still open. Do not treat a working VM test as proof
  that AirDrop, Quick Share or AirPlay works with a physical device.
- The integration directory is temporary pre-production staging. Review it on
  or before 2026-12-24 and either move it into FinnOS after the tests pass or
  remove it from this repository.
