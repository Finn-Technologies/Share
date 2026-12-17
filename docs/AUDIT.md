# FinnShare – Auditbericht (Phase 0)

Stand: 17. Dezember 2026. Grundlage: MultiDrop Upstream, geklont nach
`upstream/multidrop/`, Arbeitsfork in `finnshare/`.

## 1. Ausgangspunkt

- Repository: <https://github.com/digitaldanis/multidrop>
- Commit: `60119f5d32ae2c68ca755c04776e0d62b6a43489` (2026-10-21)
- Submodul `pages/vendor/wireweave`: `a71f179cc5352964bc014deea166969938705e61`
- Lizenz Anwendung: GPL-3.0-or-later
- Sprache: Python 3.11+ (asyncio), optionale GTK4/libadwaita-App, Web/PWA
- Upstream-Stand ist älter als Issue #39 (2026-12-16) und PR #38 (2026-12-14);
  beide waren zum Implementierungszeitpunkt **offen** (PR #38 nicht gemergt,
  Issue #39 offen). Die Punkte wurden daher im Fork umgesetzt, soweit ohne
  reale Hardware möglich.

## 2. Architektur (Audit-Ergebnis)

- `finnshared`: asyncio-Daemon mit zentraler Transfer-/Angebots-/History-Logik
  (`daemon/service.py`), HTTP/JSON-API auf Unix-Socket + 127.0.0.1
  (`daemon/api.py`), Benachrichtigungen (`daemon/notify.py`), Web-UI.
- Backend-Schnittstelle `finnshare.core.Backend`:
  `start(on_offer, on_event)`, `stop()`, `discover(timeout)`, `send(...)`.
- Drei Datei-Backends: LocalSend (UDP-Multicast + HTTPS), Quick Share
  (mDNS/zeroconf + TCP/UKEY2 + BLE-Wake-up + QR), AirDrop (HTTPS auf `awdl0`,
  BLE-Wake-up). AirDrop-Radio über `/usr/lib/omdrop/omdrop-discoverable`.
- AirPlay: doubletake als separater Prozess (Bildschirm+Ton), PipeWire-RAOP für
  Audio. Kein Receiver im Upstream.
- Sicherheitsmechanismen vorhanden: `safe_relative_path`, `unique_path`,
  `IncomingFileWriter` (`.part`, Größenprüfung, SHA-256, atomarer Rename),
  Token-Datei 0600, Unix-Socket-Verzeichnis 0700, Host-/Origin-/Token-Prüfung,
  `Cache-Control: no-store`, keine automatische Ausführung.
- Fix aus Issue #30/PR #31 (nicht-numerische Timeout-Parameter → 400) ist im
  Upstream-Stand bereits enthalten (`_timeout` in `api.py`).

### Erkannte Lücken gegenüber dem Konzept

1. Keine FinnShare-Umbenennung/Branding/Paketierung (Config-, State-, Socket-,
   Desktop-ID, systemd-Unit noch MultiDrop).
2. Keine maschinenlesbaren Backend-Fähigkeiten (`BackendCapabilities`) und
   keine Backend-Lifecycle-Ereignisse.
3. Gerätegruppierung im Daemon nur nach Anzeigename (Konzept 1.3 verbietet
   Zusammenführung allein anhand des Namens).
4. AirDrop-Radio: alter `omdrop-owl 0.1.0`-Pfad, `--switch-channel` von der GUI
   erzwungen, nur English/German `nmcli`-Parsing (`yes`/`ja`), kein
   Hardware-Doctor/Modus-Erklärung, kein native Owly-CLI-Pfad, keine
   Session-Fehlerbereinigung.
5. Kein AirPlay-Receiver/Receiver-Manager, keine getrennten AirPlay-Richtungen
   in Fähigkeiten/Status.
6. Keine gepinnte Engine-Übersicht, kein SBOM-/Lizenzinventar-Generator, keine
   Hardware-Testberichte/Anleitungen.
7. Quick-Share- und LocalSend-Baseline sind vorhanden; Alternativen
   (`open-quickshare`/`rqs_lib`, LocalSend-Protokoll v2.2) waren noch nicht
   gegen reale Geräte verglichen. Umgesetzt: rqs_lib als optionaler separater
   Bridge-Prozess (experimentell), LocalSend v2.2 unverändert als Baseline.
8. Browser↔Daemon-Pairing ergänzt; FinnOS-Integration liegt getrennt (MIT)
   in `../finnos-integration/`.

## 3. Baseline-Tests

Ausgeführt am 17.12.2026 in Python 3.14 venv gegen den unveränderten Fork
(Commit `60119f5`):

```
212 passed, 8 skipped in 85.86s
```

Die 8 Skips sind plattform-/umgebungsbedingt (Windows-/Display-Tests etc.).
Nach den FinnShare-Änderungen siehe Abschlussbericht in `PLAN.md` bzw. die
Testausführung am Ende der Umsetzung.

## 4. Abhängigkeiten und Lizenzen (Kurzfassung)

Python (Laufzeit, aus `pyproject.toml`): aiohttp (Apache-2.0), cryptography
(Apache-2.0/BSD-3), protobuf (BSD-3), zeroconf (LGPL-2.1+), dbus-fast (MIT),
segno (BSD-3). Test: pytest (MIT), pytest-asyncio (Apache-2.0).

Externe Engines (gepinnt in `packaging/engines.toml`):

| Komponente | Pin | Lizenz | Status |
|---|---|---|---|
| Owly (`owlyd`/`owly`/omdrop hooks) | v0.5.0 `9d4b0fe23ba0` | MIT | integriert (Adapter) |
| doubletake | v0.5.0 `e18f85d` | LGPL-3.0+/GPL-3.0 (Release prüfen) | bestehender Sender |
| UxPlay | v1.73.7 | GPL-3.0 | Receiver-Manager |
| Shairport Sync | 5.8.2 (Distro-Paket pinnen) | gemischt (Notices prüfen) | optionaler Audio-Receiver |
| open-quickshare (`rqs_lib`) | v0.21.0 `112495ebb0dc` | GPL-3.0 | Kandidat, nicht aktiviert |
| LocalSend Protokoll | v2.2 `62bd3406ec80` | Referenz | Baseline |
| wireweave | `a71f179cc535` (0.3.64) | MIT | Web- und versteckter nativer Transport; `nostr-tools` 2.25.2, `xstate` 5.33.3, `qrcode-generator` 1.4.4 lokal gebündelt |
| FinnUI (FinnOS SDK) | FinnOS MIT-Quelle | MIT | Wird als permissive Bibliothek in das GPL-Programm `finn-share-ui` gelinkt; FinnOS selbst bleibt MIT |

Vollständige erzeugte Listen: `docs/LICENSE-INVENTORY.md`,
`sbom/finnshare-sbom.json` (Generator `tools/generate-sbom.py`).

Hinweis: Dies ist keine Rechtsberatung. Bei öffentlicher Distribution sind
GPL-/LGPL-Kopplung, Quellcode-Angebot und Notices abschließend zu prüfen.

## 5. Bekannte Probleme / Grenzen

- Concurrent-Mode auf RTL8922AE: Discovery funktioniert laut Issue #39,
  Transferabschluss ist ungelöst → überall als **experimentell** markiert.
- Owly v0.5.0 unterstützt Concurrent standardmäßig nur für Intel `8086:51f0`;
  andere Profile (z. B. RTL8922AE) benötigen `/etc/owly/drivers.toml` und sind
  ungetestet.
- Quick Share: Baseline nur Wi-Fi-LAN + BLE/QR; kein Wi-Fi Direct/Hotspot.
- LocalSend: offizielle App nicht als Bibliothek eingebettet; Interop mit
  realen Geräten steht aus.
- Web/PWA: Browser ↔ nativer Daemon Pairing-Bridge implementiert (loopback;
  statische PWA-Origins müssen in `daemon.bridge_origins` freigegeben werden;
  HTTPS-PWA ↔ http-Loopback kann Browser-Mixed-Content-Regeln unterliegen).
- Alle Hardwaretests mit Apple-/Android-/Windows-Geräten: **NOT RUN**.

## 6. Reproduzierbarer Build / Test

```bash
cd finnshare
python3 -m venv .venv
.venv/bin/pip install -e '.[test]'
.venv/bin/python -m pytest -q
.venv/bin/python tools/generate-sbom.py
```

## 7. Ergebnis nach Umsetzung

Automatisierte Prüfung (17.12.2026): `246 passed, 8 skipped` (vorher 212/8).
Die optionale Rust-Bridge (`tools/rqs-bridge`) wurde gegen open-quickshare
v0.21.0 mit `cargo build --release` erfolgreich kompiliert (kein Gerätetest).
`compileall` für `src/finnshare` ok; CLI-/Daemon-Smoke ok (`/api/status` liefert
Capabilities und getrennte AirPlay-Richtungen, falscher Token → HTTP 401,
sauberer Daemon-Exit 0). Hardwaretests bleiben NOT RUN.
