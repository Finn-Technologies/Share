# FinnShare

Nearby file sharing and AirPlay for FinnOS: **AirDrop**, **Quick Share**,
**LocalSend**, **AirPlay** (send and receive) and a browser/PWA mode in one
application with a shared daemon, CLI, web UI and GTK desktop app.

FinnShare is a GPL-3.0-or-later fork of
[MultiDrop](https://github.com/digitaldanis/multidrop) (commit
`60119f5d32ae2c68ca755c04776e0d62b6a43489`). The common daemon, transfer
logic, UI, CLI and tests come from MultiDrop and remain the stable baseline;
FinnShare adds FinnOS branding/paths, machine-readable backend capabilities,
the Owly v0.5.0 AirDrop adapter with diagnostics and radio-mode policy, a
safe AirPlay receiver manager, engine pinning, SBOM generation and a documented
hardware-test plan.

## Status

| Function | State | Notes |
|---|---|---|
| LocalSend | baseline | Protocol v2.2, LAN fallback |
| Quick Share | baseline (beta) | Wi-Fi LAN + BLE wake-up + QR flow; `rqs_lib` candidate not enabled yet |
| AirDrop | beta | Owly v0.5.0 (helper or native `owly` CLI); hardware-dependent |
| AirPlay send | beta | doubletake v0.5.0 (separate process) + PipeWire RAOP fallback |
| AirPlay receive | beta | UxPlay 1.73.7 (screen+audio) or Shairport Sync (audio-only), one at a time |
| Web/PWA | baseline | Static web edition; browser ↔ native pairing bridge is a later step |
| Browser ↔ native bridge | planned | Requires own security review; not enabled |

**Hardware tests with Apple devices (iPad Air M3) are NOT RUN** until the user
performs the steps in [docs/HARDWARE-TESTS.md](docs/HARDWARE-TESTS.md) and
reports results; see [docs/HARDWARE-TEST-REPORT.md](docs/HARDWARE-TEST-REPORT.md).

## Quick start (development / FinnOS)

```bash
python3 -m venv .venv
.venv/bin/pip install -e '.[test]'
.venv/bin/finnshare info
.venv/bin/finnshare doctor            # read-only hardware/engine diagnostics
.venv/bin/finnshare devices           # find nearby devices
.venv/bin/finnshare receive --accept ask
.venv/bin/finnshared                  # background daemon (systemd --user unit in data/systemd/)
```

Configuration lives in `~/.config/finnshare/config.toml`
(`FINNSHARE_CONFIG` overrides; legacy `MULTIDROP_CONFIG` is still read).
Downloads go to `~/Downloads/finnshare`; state and keys live under
`~/.local/share/finnshare/`.

### AirDrop (Owly)

Install Owly v0.5.0 (pinned commit in `packaging/engines.toml`):

```bash
tools/build-owly.sh                 # builds a distro package in build/airdrop/
sudo dnf install ./build/airdrop/owly-*.rpm   # or sudo apt install ./build/airdrop/owly_*_amd64.deb
finnshare airdrop doctor            # chipset, driver, mode, channels, limitations
finnshare airdrop check             # backend probe + session status (read-only)
```

`--switch-channel` is optional and only used when the detected mode is
`shared` and the access point is not on channel 6/44/149. It is never used in
`concurrent` mode, and the GUI never forces it. Concurrent mode is marked
**experimental** (discovery reported on RTL8922AE, transfer completion
unresolved). Only allow TCP 8771 on `awdl0`:
`sudo tools/finnshare-firewall-awdl.sh install`.
Details: [docs/INSTALL-ROOT.md](docs/INSTALL-ROOT.md),
[docs/ISSUE-39.md](docs/ISSUE-39.md).

### AirPlay

- **Send:** desktop app / doubletake (`tools/fetch-doubletake.sh`, pinned
  v0.5.0) and PipeWire RAOP audio fallback.
- **Receive:** `finnshare airplay receivers`,
  `finnshare airplay receiver start mirror|audio`, `... stop`, `... status`.
  Only one receiver profile runs at a time (conflicting AirPlay ports).

### Diagnostics

```bash
finnshare doctor                    # AirDrop + AirPlay overview (read-only)
finnshare airdrop doctor --json     # machine-readable Owly/radio report
finnshare airplay receivers --json
```

## Security properties (preserved from MultiDrop)

- Incoming files always go to `*.part`, are checked for announced size and
  SHA-256, and are atomically renamed; existing files are never overwritten
  (`unique_path`).
- Path traversal, absolute paths, `..`, control characters and Windows device
  names are sanitised by `safe_relative_path`; symlinks/names are never opened
  or executed automatically.
- The local API is bound to a user-private Unix socket (0700) and 127.0.0.1
  with a token (0600), Host/Origin/CSRF checks and `Cache-Control: no-store`.
- Scanning software is only started by an explicit user action; no auto-accept
  unless `daemon.accept = "all"` is configured.
- External engines (Owly, doubletake, UxPlay, Shairport Sync) run as separate
  processes; the core keeps confirmation, download folder and security policy.

## Documentation

- [PLAN.md](PLAN.md) – implementation plan and status
- [docs/AUDIT.md](docs/AUDIT.md) – upstream audit, test baseline, dependency inventory
- [docs/DECISIONS.md](docs/DECISIONS.md) – component decisions and open evaluations
- [docs/ISSUE-39.md](docs/ISSUE-39.md) – requirement-by-requirement mapping
- [docs/HARDWARE-TESTS.md](docs/HARDWARE-TESTS.md) – manual test procedure (iPad Air M3 etc.)
- [docs/HARDWARE-TEST-REPORT.md](docs/HARDWARE-TEST-REPORT.md) – results (currently NOT RUN)
- [docs/LICENSE-INVENTORY.md](docs/LICENSE-INVENTORY.md) and `sbom/finnshare-sbom.json`
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)

## License

GPL-3.0-or-later (see [LICENSE](LICENSE)). Third-party notices:
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). AirDrop and AirPlay are
trademarks of Apple Inc.; Quick Share of Google LLC / Samsung Electronics.
FinnShare is not affiliated with or endorsed by them.

Upstream MultiDrop: <https://github.com/digitaldanis/multidrop>.
