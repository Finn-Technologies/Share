# Handshake hardware test report

Every physical-device row stays at `NOT RUN - awaiting user hardware validation` until someone runs `docs/HARDWARE-TESTS.md` and reports the result. The development agent has no physical access to Apple, Android or Windows devices.

| Test | Status | Device or hardware | Result |
|---|---|---|---|
| Identify Wi-Fi chipset | NOT RUN - awaiting user | unknown (`lspci -nnk`, `lsusb`, `iw`) | user runs the diagnostic |
| `finnshare airdrop doctor` (read-only) | NOT RUN - awaiting user | target hardware | user runs the command |
| AirDrop iPad to FinnOS | NOT RUN - awaiting user | iPad Air (M3) | user runs test A |
| AirDrop FinnOS to iPad | NOT RUN - awaiting user | iPad Air (M3) | user runs test B |
| AirDrop with normal Wi-Fi (shared/concurrent) | NOT RUN - awaiting user | Wi-Fi chipset unknown | user runs test C |
| AirDrop large file (50 to 200 MB) | NOT RUN - awaiting user | iPad Air (M3) | user runs test D |
| AirDrop RTL8922AE concurrent (discovery) | NOT RUN - awaiting user | Lenovo Yoga 7 16AGP11 / `rtw89_8922ae` reference profile | only if hardware is available |
| AirDrop RTL8922AE concurrent (transfer both directions) | NOT RUN - awaiting user / unresolved in issue | RTL8922AE | stays experimental until PASS |
| LocalSend with Handshake (Android, iOS, Windows, Linux) | NOT RUN - awaiting user | various | user runs the tests |
| Quick Share with Handshake (Pixel, Xiaomi, Samsung, Windows 11) | NOT RUN - awaiting user | various | user runs the tests |
| Handshake to Handshake (LAN, 1 GB, folder, Unicode) | NOT RUN - awaiting user | two Linux machines | user runs the tests |
| AirPlay send (Apple TV or AirPlay receiver) | NOT RUN - awaiting user | Apple TV or third-party receiver | user runs the tests |
| AirPlay receive (iPhone, iPad or Mac to FinnOS, UxPlay) | NOT RUN - awaiting user | iPad Air (M3), UxPlay 1.73.7 | user runs the tests |
| AirPlay audio-only receive (Shairport Sync) | NOT RUN - awaiting user | iPad or Mac, Shairport Sync | user runs the tests |
| Browser to browser (Chrome, Edge, Firefox, Safari) | NOT RUN - awaiting user | desktop and mobile | user runs the tests |
| Browser to Handshake bridge (pairing, upload send) | implemented; browser smoke test NOT RUN - awaiting user | local browser | unit and API tests PASS; manual browser test open |
| Desktop and Handshake Web browser (pairing and file transfer) | PASS (VM + Chromium) | Handshake VM `finn-share-ui`, Chromium on host with the local `pages/` app | 6-digit pairing, WebRTC file transfer desktop to browser and browser to desktop in both directions, incoming offer window raised in front, saved file contents checked; relay fallback path not exercised in this run |

## V1 system integration and native UI (VM tests, no device hardware)

These tests ran in the libvirt VM `finnos` with an Ultramarine-based FinnOS Wayland session, Ethernet `enp2s0`, no Wi-Fi/AWDL and no Bluetooth. They show that the integration works in that VM. They do not replace device or radio tests.

| Test | Status | Result and environment |
|---|---|---|
| Settings, Handshake over the daemon API (save, alias, `enabled`, `background_receive`, `start_at_login`, clear history, paired CRUD) | PASS | values persisted, affected backends restarted, `systemctl --user` enabled and disabled |
| Diagnostics report (redacted) and export to `~/Downloads/finnshare-diagnostics.txt` | PASS | text report without paths, file names or secrets exported through the UI button |
| AirDrop hardware status in Settings | PASS (VM) | read-only check reports `unsupported` on Ethernet hardware; toggle stays off |
| Quick Settings: Share (symbol icon) and AirPlay | PASS | both actions start or activate `finn-share-ui` in the correct mode |
| Single-instance activation (Quick Settings, Files, CLI) | PASS | second invocation exits with code 0; one UI process switches mode and receives file paths |
| Native share window (FinnUI glass window, files, devices, progress) | PASS | window 720x640, symbol in the header, Unicode and multi-file transfer |
| Incoming offer to native offer window (daemon activation) | PASS | `finnshared` starts `finn-share-ui --offer <id>` as a child process (PPID checked); accept writes the file to the download folder; decline closes the offer-only process; no main window in offer-only mode |
| Quick Share QR fallback in the native UI | PASS | QR visible, job starts; cancel ends the job (`job_cancelled`) |
| Browser download QR/PIN and browser pairing | PASS (API and UI panel) | existing bridge API; manual browser smoke test open |
| Internet P2P transport (hidden WebEngine, local bundles) | PASS (bridge) | Wireweave loads, connects 3 to 5 Nostr relays, no CDN imports; writes `wire-transport.json` |
| Wireweave two-device pairing, WebRTC and relay transfer | PARTIAL | desktop to browser pairing and WebRTC transfer passed; relay fallback and two physical networks still need a real test |
| AirPlay mode UI (send and receive status, UxPlay, Shairport, doubletake, RAOP) | PASS (UI) | separate directions, missing engines shown clearly; real playback NOT RUN |
| AirPlay real mirroring and audio (Apple TV, iPhone, iPad) | NOT RUN | awaiting user hardware |
| Finn Files Share with Handshake | PASS (VM) | context menu shows the action; it opens `finn-share-ui --share /home/finn/Downloads/offer-test.txt`. Earlier start failure fixed: session `QT_STYLE_OVERRIDE=finn` made `QtQuick.Controls` look for a QML module `finn`; `FinnQmlApp::configureEnvironment` removes the variable for QML apps (regression test in `tests/test_qml_app_dialogs.py`) |
| License and SBOM update (FinnUI, Qt, Wireweave, npm bundles, symbol) | PASS | `docs/LICENSE-INVENTORY.md`, `sbom/finnshare-sbom.json`, `THIRD_PARTY_NOTICES.md` |

## Automated tests (not hardware)

Loopback, unit, mock and CI tests do not replace hardware validation. The last recorded full Python run on 2026-12-17 was `262 passed, 8 skipped` with `compileall` ok. In the FinnOS test tree, `tests/test_settings_pages.py` passed 17 tests and `tests/test_qml_app_dialogs.py` passed 2 tests. CMake builds of `finn-share-ui`, `finn-settings`, `finn-files` and `finn-shell` succeeded in the VM, and CLI and daemon smoke tests passed. Details are in `PLAN.md` and `docs/AUDIT.md`. Run the current suite for a fresh count.
