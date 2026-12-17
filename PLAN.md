# FinnShare – Umsetzungsplan

Grundlage: `FinnShare_Konzept_KI-Agent.md` (Version 1.0). Dieser Plan übersetzt das
Konzept in konkrete, prüfbare Arbeitspakete. Der Fork liegt in `finnshare/`
(Basis: MultiDrop `60119f5d32ae2c68ca755c04776e0d62b6a43489`, GPL-3.0-or-later);
`upstream/multidrop/` ist die unveränderte Audit-Kopie.

## Leitprinzipien

- Erst messen/prüfen, dann ändern: bestehende Backends bleiben als Fallback erhalten.
- Keine Hardware-Kompatibilität behaupten, die nicht auf realer Hardware getestet wurde.
- Keine erfundenen Erfolge: alle physischen Gerätetests stehen auf
  `NOT RUN – awaiting user hardware validation`, bis der Nutzer sie zurückmeldet.
- Kleine, testbare Schritte; bestehende Testsuite bleibt durchgehend grün.
- Lizenzen und Herkunft jeder übernommenen Komponente dokumentieren.

## Phase 0 – Audit (abgeschlossen)

- [x] MultiDrop klonen (inkl. Submodul `pages/vendor/wireweave`, gepinnt auf `a71f179`).
- [x] Commit `60119f5` dokumentieren; Upstream-Stand ist älter als Issue #39 / PR #38
      (beide noch offen, nicht upstream gemergt).
- [x] Architektur, Backend-Schnittstelle, lokale API, Sicherheitsmodell, systemd-Unit,
      Desktop-App und CLI gelesen.
- [x] Baseline-Tests: `212 passed, 8 skipped` (Python 3.14, venv).
- [x] Abhängigkeiten/Lizenzen erfassen (`docs/AUDIT.md`, `docs/LICENSE-INVENTORY.md`,
      SBOM-Generator `tools/generate-sbom.py`).
- [x] Owly-Version recherchiert und gepinnt: **v0.5.0**, Commit
      `9d4b0fe23ba0625922eb500115093a0d738da749` (nicht 0.5.0 starr aus dem Issue,
      sondern aktuelles stabiles Release zum Implementierungszeitpunkt).
- [x] Hardwarekontext des Nutzers (iPad Air M3) als manuellen Testablauf vorbereiten.

## Phase 1 – FinnShare-Fork, Branding, Paketierung

- [x] Fork `finnshare/` mit Upstream-Remote; Paket/Importe auf `finnshare` umbenennen.
- [x] CLI/Daemon: `finnshare`, `finnshared`, `finnshare-windows`; Konfigurations-,
      State-, Runtime- und Downloadpfade auf FinnShare umstellen; Alt-Env
      `MULTIDROP_CONFIG` bleibt als Fallback lesbar.
- [x] App-ID `org.finnos.FinnShare`, Desktop-Datei, Symbole/Icons, Web-UI-Titel,
      systemd-User-Unit `finnshared.service`.
- [x] `tools/install-desktop.sh` auf FinnShare-Pfade/Namen; Dateimanager-Aktionen
      „Mit FinnShare teilen“.
- [x] `THIRD_PARTY_NOTICES.md` aktualisieren (MultiDrop/Herkunft erhalten, Owly MIT,
      Engine-Pinning in `packaging/engines.toml`).
- [x] Logo/Brand-Assets (SVG/PNG/ICO, Banner) unter `branding/` und `data/icons/`.
- [x] Offizielles FinnOS-Integrationspaket separat unter `finnos-integration/`
      (MIT, nur Desktop-Unit/Icons/Installer, kein GPL-Code) plus Lizenzdoku.
- [x] Installations-/Starttest im venv, CLI-Info, Daemon-API-Smoke.

## Phase 2 – Backend-Fähigkeiten und Ereignisse

- [x] `BackendCapabilities`-Datenmodell gemäß Konzept (Protokoll, Discover/Send/Receive,
      Audio/Video, Transports, LAN-/Hardware-/Pairing-Anforderungen, Einschränkungen).
- [x] Fähigkeiten an LocalSend, Quick Share, AirDrop deklarieren und über
      `/api/status` sowie CLI `info` ausgeben.
- [x] Daemon-Ereignisse `backend_started`, `backend_error`, `backend_stopped`
      ergänzen; ein fehlerhaftes Backend stoppt die anderen nicht.
- [x] AirPlay-Engine-Status (Sender: DoubleTake/RAOP; Empfänger: UxPlay/Shairport Sync)
      mit expliziten Stabilitäts-/Teststatus deklarieren.
- [x] Tests für Capabilities und Ereignisse.

## Phase 3 – Baseline-Interoperabilität & LocalSend

- [x] Bestehendes LocalSend-Backend behalten; Protokollstand im Audit dokumentieren
      (v2.2, HTTPS/TLS, mDNS/UDP, `.part`-Ablage, Größen-/SHA-256-Prüfung).
- [x] Lokale Loopback-/Interop-Tests der Baseline laufen lassen (keine Regression).
- [x] Reale Gerätetests (LocalSend App) als `NOT RUN` markieren (kein Gerät verfügbar).

## Phase 4 – AirDrop: Owly-Adapter & Issue #39

- [x] Owly v0.5.0 reproduzierbar pinnen; Build-/Paketierskript
      `tools/build-owly.sh` mit `libev.a;m`-Fix, Version/Commit in
      `packaging/engines.toml`.
- [x] `airdrop_radio.py`: Kompatibilität mit Owly-`omdrop-discoverable` beibehalten,
      Owly-Version/Contract im Probe prüfen, verständliche Fehler.
- [x] Neues Modul `airdrop_policy.py`: Hardware-/Modusbewertung aus `owly doctor --json`
      bzw. Probe (shared/concurrent/exclusive/active-monitor), Status
      „unterstützt / eingeschränkt / nicht unterstützt / unbekannt“,
      Kanalwechsel-Bedarf, Concurrent als **experimentell** kennzeichnen
      (RTL8922AE: Discovery belegt, Transferabschluss ungelöst).
- [x] `finnshare airdrop doctor [--json]` (auch `finnshare doctor`) als reine
      Diagnose ohne WLAN-Änderung; zeigt Version, Chip, Treiber, Modus, Kanäle,
      Einschränkungen, Firewall-/Berechtigungshinweise.
- [x] GUI-Parität: Desktop-App erzwingt kein `--switch-channel` mehr; Kanalwechsel
      nur noch explizit per CLI-Flag und nur wenn Modus/AP es brauchen.
- [x] NetworkManager-Lokalisierung: `LC_ALL=C` ausschließlich für den `nmcli`-
      Subprozess; tolerantes Parsen; Regressionstest mit französischer Locale
      (`oui`) und Fake-Runner.
- [x] Session-Lifecycle: sauberes Cleanup bei Ablauf/Abbruch, sofortige erneute
      Aktivierung, alte Fehlermeldungen werden bei neuer Sitzung verworfen;
      Desktopdialog erklärt Exclusive-Modus (WLAN-Unterbrechung) korrekt.
- [x] Firewall-Hilfsskript nur für `awdl0`/TCP 8771 (kein pauschales Abschalten).
- [x] `docs/ISSUE-39.md`: Anforderung-für-Anforderung-Abgleich inkl. offener Punkte.
- [x] `docs/HARDWARE-TEST-REPORT.md`: iPad-Air-M3-Tests als
      `NOT RUN – awaiting user hardware validation`.
- [x] `docs/HARDWARE-TESTS.md`: manueller Testablauf + abzufragende WLAN-Diagnose.

## Phase 5 – Quick Share: Baseline + rqs_lib-Vergleich

- [x] MultiDrop-Quick-Share-Backend unverändert als Baseline behalten (Samsung-
      Sonderfälle, mDNS/BLE, QR-Flow) und als Fallback dokumentieren.
- [x] `open-quickshare`/`rqs_lib` als Kandidat in `packaging/engines.toml` und
      `docs/DECISIONS.md` festhalten (Version-/Lizenzprüfung GPL-3.0, ohne UI).
- [x] `rqs_lib`-Adapter als separater Prozess eingebunden: Python-Backend
      (`backends/quickshare_rqs.py`), Rust-Bridge (`tools/rqs-bridge/`),
      Buildskript `tools/build-rqs-bridge.sh` (open-quickshare v0.21.0 gepinnt),
      Konfiguration `quickshare.engine = baseline|rqs|auto`, Tests mit Fake-Bridge.
- [ ] Hardwarematrix-Vergleich rqs_lib ↔ Baseline auf Pixel/Xiaomi/Samsung/
      Windows 11 (NOT RUN – awaiting user hardware validation; Baseline bleibt
      bis dahin Standard/Fallback).

## Phase 6 – AirPlay Senden/Empfangen

- [x] Bestehende Sender-Pfade (DoubleTake als separater Prozess, PipeWire-RAOP)
      erhalten und in den Fähigkeiten/Status als getrennte Richtungen ausweisen.
- [x] `airplay_receiver.py`: Receiver-Manager mit Profilen (Bildschirm: UxPlay,
      Audio-only: Shairport Sync), Konfliktverhinderung (nie zwei Receiver mit
      gleichem Dienstnamen/Ports), Zustandsprüfung und klarer Stabilitätskennzeichnung.
- [x] CLI `finnshare airplay receivers|receiver start|stop|status`; Start/Stop nur
      als expliziter Nutzerbefehl, keine automatische Aufnahme.
- [x] Engine-Pinning (UxPlay stabil 1.73.7, Shairport Sync, DoubleTake v0.5.0)
      dokumentiert; keine Hardware-Tests vorgetäuscht.

## Phase 7 – Web/PWA & sichere Bridge

- [x] Bestehende Web/PWA-Struktur (`pages/`, Daemon-Web-UI) behalten und gebrandet.
- [x] Bestehende Token-/Unix-Socket-/Origin-Schutzmechanismen in Audit dokumentieren;
      keine ungesicherte Localhost-API öffnen.
- [x] QR-/One-Time-Pairing Bridge Browser ↔ Daemon: `bridge.py` (Einmalcode,
      2 min TTL, Rate-Limit, sichtbare Bestätigung, kurzlebiges Token),
      API-Endpunkte inkl. CORS/Origin-Schutz, Upload-only-Sendepfad ohne lokale
      Pfade, CLI `finnshare pair`, `/pair`-Seite, Web-UI-Panel, Tests.
- [ ] TURN-/Relay-Fallback für die Webedition: bewusst zurückgestellt (bestehende
      WebRTC-/Nostr-Signalisierung bleibt; Relay nur mit Zustimmung/Kosten).

## Phase 8 – Produktreife, Dokumentation, Tests

- [x] Regressionstests: bestehende Suite + neue Tests für Capabilities, Policy,
      Doctor, Locale-Fix, Session-Reset, Receiver-Manager, Configpfade.
- [x] Dokumentation: `docs/AUDIT.md`, `docs/DECISIONS.md`, `docs/ISSUE-39.md`,
      `docs/HARDWARE-TESTS.md`, `docs/HARDWARE-TEST-REPORT.md`,
      `docs/LICENSE-INVENTORY.md`, `THIRD_PARTY_NOTICES.md`, `README.md`.
- [x] SBOM-/Lizenzinventar-Generator und erzeugte Dateien (`sbom/`).
- [x] Logo/Branding entwickelt (`branding/`, Icons, Banner, `docs/banner.png`).
- [x] MIT-FinnOS-Integration getrennt (`finnos-integration/`) inkl. Lizenzgrenze.
- [x] Abschlussprüfung: `pytest` → **246 passed, 8 skipped** (17.12.2026),
      `compileall` ok, CLI-`--version`/`info`/`doctor`/`airplay receivers` ok,
      Daemon-Smoke ok (`/api/status` mit Capabilities/AirPlay, falscher Token → 401).
      Rust-rqs-Bridge gegen open-quickshare v0.21.0 kompiliert (`cargo build --release`).

## Abnahmekriterien (Auszug)

- Keine stillen Überschreibungen, keine ungefragte Annahme, `.part` + atomare Ablage
  und Größen-/SHA-256-Prüfung bleiben erhalten (bestehende Tests).
- Nicht unterstützte AirDrop-Hardware blockiert LocalSend/Quick Share nicht.
- GUI erzwingt keinen Kanalwechsel; Modi werden hardwareabhängig erklärt.
- Concurrent-Mode ist überall als experimentell gekennzeichnet, bis Transfers
  in beide Richtungen auf realer Hardware nachgewiesen sind.
- Alle Hardwaretests mit Apple-Geräten bleiben `NOT RUN`, bis der Nutzer sie ausführt
  und Ergebnisse zurückmeldet.
