# Handshake implementation plan and status

Basis: `Handshake_Konzept_KI-Agent.md` (version 1.0) and
`Handshake_Konzepterweiterung_V1_Systemintegration.md` (version 1.0,
2026-12-17). The fork is based on MultiDrop commit
`60119f5d32ae2c68ca755c04776e0d62b6a43489` (GPL-3.0-or-later).

## Principles

- Measure and test interoperability first. Existing backends stay as the
  fallback until a replacement proves at least the same result on real
  hardware.
- Do not claim hardware compatibility without a physical test.
- Every physical device test stays `NOT RUN - awaiting user hardware
  validation` until the user reports results.
- Keep steps small and keep the existing test suite green.
- Document the license and origin of every component.

## Phase 0: audit (done)

- [x] Clone MultiDrop, including the `pages/vendor/wireweave` submodule at
      `a71f179`.
- [x] Document commit `60119f5`; upstream predates Issue #39 and PR #38, both
      still open upstream.
- [x] Read architecture, backend interface, local API, security model,
      systemd unit, desktop app and CLI.
- [x] Baseline tests: `212 passed, 8 skipped` in a Python 3.14 venv.
- [x] Record dependencies and licenses in `docs/AUDIT.md`,
      `docs/LICENSE-INVENTORY.md` and `tools/generate-sbom.py`.
- [x] Research and pin Owly v0.5.0, commit
      `9d4b0fe23ba0625922eb500115093a0d738da749`.
- [x] Prepare the manual Apple/iPad test procedure.

## Phase 1: Handshake fork, identity and packaging (done)

- [x] Rename package and imports to `finnshare`; CLI entry points
      `finnshare`, `finnshared` and `finnshare-windows`.
- [x] Use Handshake config, state, runtime and download paths; keep legacy
      `MULTIDROP_CONFIG` readable.
- [x] App id `org.finnos.FinnShare`, desktop file, web UI title and
      `finnshared.service`.
- [x] Update `tools/install-desktop.sh`; add file manager share action.
- [x] Update `THIRD_PARTY_NOTICES.md` and pin engines in
      `packaging/engines.toml`.
- [x] Remove old logo and banner assets. The supplied
      `finnshare-symbolic.svg` is now the Handshake symbol for Quick Settings,
      Settings, app icons, web/PWA icons and the native UI header.
- [x] Keep the MIT FinnOS integration files separate in the FinnOS integration
      tree, with their own license note and no GPL code in FinnOS.
- [x] Test the venv install, CLI info, daemon API smoke test and native UI
      build.

## Phase 2: backend capabilities and events (done)

- [x] Add the `BackendCapabilities` model: protocol, discover, send, receive,
      audio, video, transports, LAN, hardware and pairing requirements, limits.
- [x] Declare capabilities for LocalSend, Quick Share, AirDrop and AirPlay,
      and expose them through `/api/status` and CLI `finnshare info`.
- [x] Add daemon events `backend_started`, `backend_error` and
      `backend_stopped`; one failing backend does not stop the others.
- [x] Report separate AirPlay send and receive directions with stability and
      test status.
- [x] Add tests for capabilities and events.

## Phase 3: baseline interoperability and LocalSend (done)

- [x] Keep the LocalSend backend and document protocol v2.2, HTTPS/TLS,
      mDNS/UDP, `.part`, size and SHA-256 checks.
- [x] Run loopback and interoperability tests of the baseline with no
      regression.
- [x] Mark physical LocalSend tests as NOT RUN.

## Phase 4: AirDrop with Owly and Issue #39 (done where no hardware is needed)

- [x] Pin Owly v0.5.0 and add `tools/build-owly.sh` with the `libev.a;m` fix.
- [x] Keep the omdrop-discoverable helper contract in `airdrop_radio.py`, check
      the Owly version and return clear errors.
- [x] Add `airdrop_policy.py`: hardware and mode evaluation from
      `owly doctor --json` or probe (shared, concurrent, exclusive,
      active-monitor), support status, channel switch need, and concurrent
      marked experimental.
- [x] Add read-only `finnshare airdrop doctor [--json]` and `finnshare doctor`.
- [x] Never force `--switch-channel` from the GUI; only use it explicitly on
      the CLI when the mode and access point need it.
- [x] Run `LC_ALL=C` only in the `nmcli` child process and accept localized
      scan output; add a regression test with French `oui` and a fake runner.
- [x] Clean up the session on timeout or cancel; discard old errors on a new
      session; explain exclusive mode and Wi-Fi interruption in the UI.
- [x] Limit the firewall helper to `awdl0` and TCP 8771.
- [x] Map Issue #39 in `docs/ISSUE-39.md`; record hardware tests as NOT RUN.
- [x] Write `docs/HARDWARE-TESTS.md` and `docs/HARDWARE-TEST-REPORT.md`.

## Phase 5: Quick Share baseline and rqs_lib comparison

- [x] Keep the MultiDrop Quick Share backend as the baseline and fallback.
- [x] Record `open-quickshare`/`rqs_lib` as a candidate in
      `packaging/engines.toml` and `docs/DECISIONS.md`.
- [x] Add the separate Rust bridge process, Python adapter,
      `tools/build-rqs-bridge.sh`, `quickshare.engine = baseline|rqs|auto`
      and fake-bridge tests.
- [ ] Device matrix comparison of rqs_lib and baseline on Pixel, Xiaomi,
      Samsung and Windows 11: NOT RUN, awaiting hardware. The baseline stays
      default until then.

## Phase 6: AirPlay send and receive (done where no hardware is needed)

- [x] Keep doubletake as a separate send process and PipeWire RAOP, and report
      separate directions in capabilities and status.
- [x] Add `airplay_receiver.py`: receiver manager with UxPlay (screen) and
      Shairport Sync (audio only), conflict prevention, state checks and
      stability labels.
- [x] Add CLI `finnshare airplay receivers` and
      `finnshare airplay receiver start|stop|status`.
- [x] Pin UxPlay 1.73.7, Shairport Sync and doubletake v0.5.0; do not claim
      hardware tests.

## Phase 7: web/PWA and browser bridge (done except TURN fallback)

- [x] Keep `pages/` and the daemon web UI, renamed for Handshake.
- [x] Keep the token, Unix socket and origin protections; do not open an
      unauthenticated localhost API.
- [x] Add QR and one-time-code pairing between browser and daemon: `bridge.py`,
      2 minute TTL, rate limit, visible confirmation, short-lived token,
      CORS/origin checks, upload-only send path, CLI `finnshare pair`, `/pair`
      page, web UI panel and tests.
- [ ] TURN and relay fallback for the web edition: deliberately deferred.
      Existing WebRTC and Nostr signalling stays; relay requires consent and
      cost disclosure.

## Phase 8: documentation, tests and SBOM (done)

- [x] Regression tests for capabilities, policy, doctor, locale, session
      reset, receiver manager and config paths.
- [x] Update `docs/AUDIT.md`, `docs/DECISIONS.md`, `docs/ISSUE-39.md`,
      `docs/HARDWARE-TESTS.md`, `docs/HARDWARE-TEST-REPORT.md`,
      `docs/LICENSE-INVENTORY.md`, `THIRD_PARTY_NOTICES.md` and `README.md`.
- [x] Add SBOM and license inventory generator and generated files in `sbom/`.
- [x] Document the license boundary in `docs/LICENSING.md` and
      `docs/FINNOS-TESTING.md`; stage the MIT integration in
      `finnos-integration/` temporarily for pre-production testing.
- [x] Final automated check on 2026-12-17: `262 passed, 8 skipped`;
      `compileall` ok; CLI and daemon smoke tests ok; Rust rqs bridge compiled
      against open-quickshare v0.21.0.
- [x] Update OpenAPI / API docs? No separate OpenAPI file exists; endpoints are
      documented in `README.md` and covered by tests.

## Phase 9: FinnOS system integration (done in the VM, MIT files separate)

- [x] Add a Handshake page to FinnOS Settings through the MIT integration tree.
- [x] Add Quick Settings actions Share and optional AirPlay in the control
      center.
- [x] Add the MIT bridge `src/common/finnshare_integration.{hpp,cpp}`; it only
      starts `finnshare`, `finn-share-ui` and `systemctl --user` and never links
      GPL code into FinnOS.
- [x] Let the Settings page control alias, download folder, protocol order,
      visibility per protocol, AirDrop hardware status, AirPlay receiver,
      privacy, browser bridge and paired devices through the daemon API.
- [x] Fix `finnshared.service` hardening paths so the daemon can write to
      downloads, config, state and runtime directories.
- [x] Add the native `finn-share-ui` window and single-instance activation.
- [x] Add Finn Files "Share with Handshake" with multi-selection.
- [x] Fix Finn Files start under the FinnOS session by removing
      `QT_STYLE_OVERRIDE=finn` for QML apps in `FinnQmlApp`.
- [x] Verify the surfaces in the VM and record results in
      `docs/HARDWARE-TEST-REPORT.md`.
- [ ] Repeat the integration tests on physical hardware after the release is
      ready; see `docs/HARDWARE-TESTS.md`.

## V1 phases E1 to E7 (done)

- [x] E1: V1 config fields, `GET/PATCH /api/settings`, `/api/capabilities`,
      `/api/diagnostics`, `/api/paired`, `/api/history`, affected-backend
      restart, redacted diagnostics and tests.
- [x] E2: enabled state, background receive, start at login, lock screen
      visibility, Internet P2P and QR download switches, paired-device store,
      relay policy, open download folder after transfer, and tests.
- [x] E3: Settings page and Quick Settings over the daemon API, AirDrop
      hardware status, AirPlay sender availability, diagnostics export,
      translations en/de/tr.
- [x] E4: native `finn-share-ui` with Share and AirPlay modes, file picker and
      drag-and-drop, device groups, progress, cancel, incoming-offer window,
      relay consent, Quick Share QR, browser QR and single-instance socket.
- [x] E5: Finn Files context action, multi-selection and activation through
      the same UI process.
- [x] E6: hidden Qt WebEngine and QWebChannel Wireweave transport with locally
      bundled dependencies, strict bridge contract, `.part` receive and
      SHA-256; relay fallback requires consent.
- [x] E7: AirPlay sender and receiver UI, diagnostics and history, GPL/MIT
      license boundary, notices, SBOM and acceptance checks.

## Accept criteria

- No silent overwrite, no automatic accept, `.part` writes, size and SHA-256
  checks stay in place.
- Unsupported AirDrop hardware does not block LocalSend or Quick Share.
- The GUI never forces a channel switch; modes are explained according to the
  detected hardware.
- Concurrent mode is marked experimental until two-way transfers pass on real
  hardware.
- Every hardware test with Apple, Android or Windows devices stays NOT RUN
  until the user reports a result.
- Incoming files need approval. Auto-accept is at most for cryptographically
  paired devices and off by default.
- Relay fallback never happens silently.
- Internet P2P uses Wireweave only. No parallel P2P stack is added.
- FinnOS stays MIT and Handshake stays GPL-3.0-or-later. Notices and SBOM stay
  complete.

## Follow-up work

- Run the physical hardware tests in `docs/HARDWARE-TESTS.md` and report
  results.
- Test two-device WebRTC and relay transfers between two physical machines.
- Compare the rqs_lib Quick Share bridge with the baseline on real devices.
- Review the open Owly pull requests listed in `docs/OWLY-PR-REVIEW.md` after
  they are merged upstream.
- Move the MIT integration into FinnOS only after the pre-production tests in
  `docs/FINNOS-TESTING.md` and the hardware tests pass.
