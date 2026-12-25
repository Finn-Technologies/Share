# Handshake release notes

Handshake is in pre-production testing. This repository contains the GPL-3.0-or-later application and native UI. The MIT FinnOS integration files stay in the separate `finnos-integration/` tree.

## Current status

- Daemon and CLI with LocalSend, Quick Share, AirDrop through Owly v0.5.0, AirPlay send and receive, browser pairing and the local settings API.
- Native `finn-share-ui` for FinnOS with Share and AirPlay modes, incoming offer windows, Quick Share QR, browser QR/PIN and the hidden Wireweave transport.
- Pre-production FinnOS integration for Settings, Quick Settings and Finn Files, checked in a VM. It is not part of the official FinnOS release.
- Hardware tests with Apple, Android and Windows devices are `NOT RUN` until the procedure in `docs/HARDWARE-TESTS.md` is run.

## Earlier upstream notes

Earlier 0.2.x notes came from the MultiDrop-based Windows build and describe the legacy `FinnShare-Setup.exe`, Explorer "Send to", winget and GTK fallback features. They do not describe the current FinnOS integration. See `README.md`, `docs/HARDWARE-TEST-REPORT.md` and `docs/FINNOS-TESTING.md` for the current state.
