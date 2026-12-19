# Handshake architecture

Handshake provides nearby file sharing and AirPlay through one daemon, a CLI,
a web/PWA UI and the native FinnUI dialog `finn-share-ui`.

## Components

- `finnshared` (Python asyncio daemon) owns transfer state, incoming offers,
  history, paired devices, notifications, the local HTTP/JSON API, the web UI
  and the browser pairing bridge.
- `finnshare` (CLI) talks to the running daemon through the local API and
  falls back to a direct run with `--direct`.
- Backends implement `finnshare.core.Backend` with `start(on_offer, on_event)`,
  `stop()`, `discover(timeout)` and `send(...)`. They report
  `BackendCapabilities` through `/api/status` and CLI `info`.
- `finn-share-ui` is the Qt 6, C++20 and QML desktop window. It links the MIT
  FinnUI SDK, talks to the daemon API over the Unix socket and hosts a hidden
  Qt WebEngine page for Wireweave Internet P2P.
- The FinnOS Settings page, Quick Settings actions and Finn Files action speak
  to the daemon API and start `finn-share-ui`. They live in the MIT
  `finnos-integration/` directory and do not link GPL code.

## Daemon API and settings

The API listens on a user-private Unix socket
`$XDG_RUNTIME_DIR/finnshare/finnshared.sock` and on 127.0.0.1 with a token in
`$XDG_RUNTIME_DIR/finnshare/web-token` or the state directory. It checks the
Host header, Origin and CSRF rules and sets `Cache-Control: no-store`.

Important endpoints:

- `GET /api/status`, `GET /api/capabilities`
- `GET /api/settings`, `PATCH /api/settings`
- `GET /api/diagnostics`, `DELETE /api/history`
- `GET/POST/DELETE /api/paired`
- `GET /api/devices`, `GET /api/offers`, `POST /api/offer/...`
- `POST /api/send`, `GET /api/jobs`, `POST /api/job/...`
- AirPlay sender and receiver endpoints
- browser bridge endpoints under `/api/bridge/` and `/pair`

The daemon is the only writer for `~/.config/finnshare/config.toml`.
`PATCH /api/settings` validates the fields, writes atomically and restarts only
the backends affected by the change. Active transfers block conflicting
changes.

V1 settings include `enabled`, `visible_at_lock_screen`,
`background_receive`, `start_at_login`, `internet_p2p`, `browser_download_qr`,
`relay_fallback` (`ask`, `never`, `paired`), `auto_accept_paired` (off by
default, cryptographic fingerprints only), `web_share_url` (base address of
the browser app used in desktop pairing QR codes), `open_download_after_transfer`
and history persistence. `GET /api/diagnostics` returns redacted JSON and a text
`report` without keys, tokens, pairing codes, paths or file names.

## Backends

### LocalSend

Protocol v2.2 over UDP multicast and HTTPS, with mDNS discovery, `.part`
writes, announced-size checks and SHA-256 verification. It stays the LAN
fallback.

### Quick Share

The baseline from MultiDrop uses mDNS/zeroconf, TCP/UKEY2, BLE wake-up and a
QR flow. An optional separate Rust bridge process
(`tools/rqs-bridge`, pinned open-quickshare v0.21.0) can be enabled with
`quickshare.engine = "rqs"` or `"auto"`. The baseline remains the default and
fallback until real-device comparisons pass.

### AirDrop

`airdrop_radio.py` drives Owly v0.5.0 through
`/usr/lib/omdrop/omdrop-discoverable` when present or through the native `owly`
CLI. `airdrop_policy.py` reads `owly doctor --json` or a probe and classifies
the radio mode: shared, concurrent, exclusive or active-monitor. It explains
whether Wi-Fi stays connected and marks concurrent mode experimental.
`finnshare airdrop doctor [--json]` is read-only. The GUI never forces
`--switch-channel`; only shared mode can request a channel switch when the
access point is outside channels 6, 44 and 149.

### AirPlay

Send runs doubletake v0.5.0 as a separate process and uses PipeWire RAOP for
audio. Receive uses `airplay_receiver.py` with one active profile at a time:
UxPlay 1.73.7 for screen mirroring and audio, or Shairport Sync for audio only.
The profiles conflict on ports, so the manager never starts both.

## Native UI and Wireweave

`finn-share-ui` has Share and AirPlay modes, a file picker and drag-and-drop,
grouped devices, transfer progress, cancel, incoming-offer windows, relay
consent, Quick Share QR, browser-download QR/PIN and AirPlay controls. A
single-instance socket at `$XDG_RUNTIME_DIR/finnshare/ui.sock` sends later
activations to the running process. Closing the window leaves the daemon and
active transfers running.

Internet P2P uses an invisible local `QWebEngineView` page
(`pages/native-wire.html`) with Wireweave 0.3.64 and locally bundled
`nostr-tools`, `xstate` and `qrcode-generator`. The same `pages/wire.js`
transport runs in the published Handshake Web page, so a desktop app and a
browser join the same pairing room or nearby room. Pairing uses a 6-digit code:
the host approves the joiner, then sends the shared zone secret over the
encrypted data channel. A desktop host persists the accepted browser in the
zone and in the daemon paired list, so both sides can exchange direct WebRTC
transfers or consent to the encrypted relay fallback over the same relays.
Scanning the desktop pairing QR opens `daemon.web_share_url` with `#pair=<code>`
and joins the browser automatically. The QWebChannel bridge is limited to
status, pairing, file metadata, opaque file ids, chunks up to 256 KiB,
accept/decline and relay consent. JavaScript cannot run shell commands or
choose arbitrary URLs or local paths. Receive checks names with
`receiveNameExists` like the File System Access API, writes chunks through
native C++ into `.part` files with unique names and SHA-256, and renames the
partial file to its final name without colliding with itself. Direct WebRTC is
preferred; relay fallback asks for consent according to `relay_fallback`.

## Browser bridge

The local browser bridge is separate from Handshake Web. A browser on the same
computer asks for access with a single-use 6-digit code (2 minute TTL,
rate-limited) at `http://127.0.0.1:<web_port>/pair`. The local user approves or
declines in the CLI or UI. The bridge issues a short-lived token (default 10
minutes) that can list devices, upload files to send and poll its own jobs. It
cannot request local paths or raw protocol actions. Loopback origins are
allowed by default; other origins must be listed in `daemon.bridge_origins`.

## Paths and service

- Config: `~/.config/finnshare/config.toml`
- State and keys: `~/.local/share/finnshare/`
- Runtime socket and activation socket: `$XDG_RUNTIME_DIR/finnshare/`
- Downloads: `~/Downloads/finnshare`
- Legacy `MULTIDROP_CONFIG` is still read as a fallback
- Systemd user unit: `data/systemd/finnshared.service` and the hardened copy
  in the MIT `finnos-integration/` directory

## Security model

Incoming files go to `*.part`, are checked for announced size and SHA-256 and
are renamed atomically. Existing files are never overwritten. Path traversal,
absolute paths, `..`, control characters and Windows device names are
sanitized. Nothing is opened or executed automatically. The local API uses a
0700 Unix socket and a 0600 token. Incoming offers need explicit approval;
auto-accept is off by default and only available for cryptographically paired
peers. Locked-screen and background-disabled offers are rejected with a
reason. External engines run as separate processes; the core keeps
confirmation, download folder and security policy.
