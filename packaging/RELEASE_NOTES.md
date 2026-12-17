# FinnShare release notes

FinnShare is in pre-production testing. The files in this repository are the
GPL-3.0-or-later application and native UI. The MIT FinnOS integration files
stay in a separate FinnOS integration tree.

## Current status

- Daemon and CLI with LocalSend, Quick Share, AirDrop through Owly v0.5.0,
  AirPlay send and receive, browser pairing and the local settings API.
- Native `finn-share-ui` for FinnOS with Share and AirPlay modes, incoming
  offer windows, Quick Share QR, browser QR/PIN and the hidden Wireweave
  transport.
- Pre-production FinnOS integration for Settings, Quick Settings and Finn
  Files, verified in a VM. Not part of the official FinnOS release.
- Hardware tests with Apple, Android and Windows devices are `NOT RUN` until
  the user runs the procedure in `docs/HARDWARE-TESTS.md`.

## Earlier upstream notes

Earlier 0.2.x notes came from the MultiDrop-based Windows build and describe
the legacy `FinnShare-Setup.exe`, Explorer "Send to", winget and GTK fallback
features. They do not describe the current FinnOS native integration. See
`README.md`, `docs/HARDWARE-TEST-REPORT.md` and
`docs/FINNOS-TESTING.md` for the current state.
