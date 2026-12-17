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
- [x] App-ID `org.finnos.FinnShare`, Desktop-Datei, Web-UI-Titel,
      systemd-User-Unit `finnshared.service`.
- [x] `tools/install-desktop.sh` auf FinnShare-Pfade/Namen; Dateimanager-Aktionen
      „Mit FinnShare teilen“.
- [x] `THIRD_PARTY_NOTICES.md` aktualisieren (MultiDrop/Herkunft erhalten, Owly MIT,
      Engine-Pinning in `packaging/engines.toml`).
- [ ] Logo/Banner-Assets: vorerst entfernt; eigenes Logo/Banner folgt vom Nutzer.
- [x] Offizielles FinnOS-Integrationspaket separat unter `finnos-integration/`
      (MIT, nur Desktop-Unit/Installer, kein GPL-Code) plus Lizenzdoku.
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

- [x] Bestehende Web/PWA-Struktur (`pages/`, Daemon-Web-UI) behalten und auf FinnShare umbenannt.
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
- [ ] Logo/Branding: vorerst entfernt; eigenes Asset folgt vom Nutzer.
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

## Phase 9 – FinnOS-Systemintegration (Settings und Quick Settings)

- [x] Einstellungen als FinnShare-Seite in der FinnOS-Systemeinstellungen-App
      (`apps/settings/ui/FinnSharePage.qml`, Navigation unter Netzwerk).
- [x] Quick-Settings-Eintrag im Desktop-Shell-Control-Center (`ControlCenterPopover.qml`)
      öffnet dieselbe FinnShare-Seite.
- [x] MIT-Brücke `src/common/finnshare_integration.{hpp,cpp}`: startet nur
      `finnshare`/`finnshare-desktop`/`finnshare ui`/`systemctl --user`,
      keine GPL-Bibliothek wird gelinkt.
- [x] Seite deckt Gerätename, Downloadordner, Protokollpriorität, Sichtbarkeit
      je Protokoll, AirDrop-Hardwarediagnose, AirPlay-Empfänger, Datenschutz sowie
      Web/PWA- und Browser-Bridge-Status ab; Speichern nutzt die FinnShare-CLI.
- [x] `finnshared.service` Hardening-Fix: fehlende Unterordner unter read-only
      Home blockierten den Dienst (ReadWritePaths auf vorhandene Elternordner).
- [x] In der VM gebaut und geprüft: Öffnen über Quick Settings, Anzeige der Werte,
      Toggle + Speichern (Config-Datei geändert, Dienst neu gestartet),
      Stop/Start des Dienstes, Erfolgsmeldung und Persistenz.
- [ ] Reale Hardwaretests bleiben offen (siehe Phase 4).

---

# Teil II – Konzepterweiterung V1: Systemintegration, FinnUI und Wireweave

Grundlage: `FinnShare_Konzepterweiterung_V1_Systemintegration.md` (Version 1.0,
17.12.2026). Leitentscheidung: FinnShare wird als FinnOS-Systemfunktion
umgesetzt. Der Daemon und die bestehenden Backends bleiben die technische
Basis; die sichtbare Oberfläche wird auf FinnUI (Qt 6 / C++20 / QML)
umgestellt, die GTK-/Tray-App verschwindet aus dem normalen Nutzerfluss.
Internet-P2P nutzt ausschließlich die vorhandene MultiDrop-Wireweave-Integration.

## Bestandsaufnahme (17.12.2026)

Vorhanden und wiederverwendbar:
- `finnshared` mit LocalSend-, Quick-Share-, AirDrop-Backends, sicheren
  Dateischreibregeln, History, Benachrichtigungen und lokaler HTTP/JSON-API
  auf Unix-Socket + Loopback (Token/Host/Origin-Schutz).
- AirPlay-Empfänger-Manager (UxPlay/Shairport Sync) und bestehende Senderpfade
  (doubletake/PipeWire-RAOP), inklusive Fähigkeits-/Stabilitätsstatus.
- FinnOS-Systemsettings-Seite `FinnSharePage.qml` und Quick-Settings-Footer-
  Eintrag (Phase 9) sowie MIT-Brücke `src/common/finnshare_integration.*`.
- Web/PWA und Wireweave-Submodul `pages/vendor/wireweave` (`pages/wire.js`,
  `pages/app.js`), inklusive Pairing- und Relay-Fallback-Logik im Browser.

Lücken gegenüber der Konzepterweiterung:
- Settings schreibt noch über die CLI/Configdatei statt über die zentrale
  Daemon-API; es fehlen `GET/PATCH /api/settings`, `/api/capabilities` und
  `/api/diagnostics`.
- V1-Einstellfelder (Hauptschalter, Hintergrundempfang, Autostart,
  Sperrbildschirm, Internet-P2P, QR-Download, gekoppelte Geräte, Relay-Regeln,
  Auto-Annahme nur gekoppelter Geräte, Verlauf löschen, Empfangsordner öffnen)
  fehlen teilweise in Config/API/Daemon.
- FinnShare hat weiterhin eine GTK-/Tray-App und einen normalen
  App-Launcher-Eintrag; das native FinnUI-Glasfenster `finn-share-ui` mit
  Datei-/Geräteauswahl, Fortschritt, Angebotsannahme und Relay-Bestätigung
  existiert noch nicht.
- Quick Settings hat bisher nur einen Einstellungs-Eintrag, nicht die zwei
  Aktionen „Teilen“ und „AirPlay“.
- Finn Files hat noch keine Kontextaktion „Mit FinnShare teilen“.
- Wireweave läuft nur im Browser, noch nicht als versteckter lokaler
  WebEngine-/QWebChannel-Transportprozess für die native App.
- AirPlay-Sende-/EmpfangsUI und die vollständige V1-Diagnose/Verlaufsansicht
  fehlen in der nativen Oberfläche.

## Phasen und Aufgaben

### Phase E1 – Daemon-API und Settings-Modell (V1)

- [ ] Konfigurationsmodell um die V1-Felder erweitern (u. a. `enabled`,
      `background_receive`, `start_at_login`, `visible_at_lock_screen`,
      `internet_p2p`, `browser_download_qr`, `relay_fallback`,
      `auto_accept_paired`, `open_download_after_transfer`) und Defaults
      gemäß Sicherheitsvorgaben setzen (Auto-Annahme aus, Relay fragen,
      Sperrbildschirm aus).
- [ ] `GET /api/settings`, `PATCH /api/settings` (validiert, atomar, nur
      erlaubte Felder, verständliche Fehler) sowie `GET /api/capabilities`
      und `GET /api/diagnostics` (redigiert) am Unix-Socket/Token-geschützten
      Loopback-Endpunkt ergänzen.
- [ ] Nur betroffene Backends neu starten; aktive Transfers nicht ungefragt
      abbrechen; keine parallelen TOML-Schreibvorgänge aus UI-Prozessen.
- [ ] `finnshare settings`/Web-UI auf dieselbe API umstellen; Tests für
      Validierung, Rechte, Redaktion, Persistenz und Backend-Neustart.

### Phase E2 – FinnShare-Kernfunktionen für V1 nachziehen

- [ ] Hauptschalter „FinnShare aktivieren“, Hintergrundempfang, Autostart,
      Sichtbarkeit am Sperrbildschirm und getrennte Sichtbarkeits-/Annahme-
      Regeln im Daemon wirksam machen.
- [ ] Internet-P2P-/QR-Download-Schalter und gekoppelte Geräte mit
      Vertrauenswiderruf persistieren (`paired devices`, kryptografische
      Identität statt Anzeigename); Relay-Policy
      (`ask`/`never`/`paired`) im Sendepfad erzwingen.
- [ ] Verlauf löschen und „Empfangsordner nach Transfer öffnen“ sicher
      implementieren; Empfangsordner-Änderungen für alle Backends wirksam
      machen.
- [ ] Tests für Defaults, Auto-Annahme nur gekoppelter Geräte, Relay-Zustimmung
      und Konflikt-/Abbruchverhalten.

### Phase E3 – FinnOS-Settings und Quick Settings auf V1 bringen

- [ ] `finn-settings`-FinnShare-Seite auf die dokumentierte lokale Daemon-API
      umstellen (keine CLI-/Configdatei-Schreibpfade aus der MIT-UI).
- [ ] Seite gemäß Abschnitt 6.1 strukturieren: Übersicht/Statuskarte,
      Allgemein/Sichtbarkeit, Protokolle inkl. Internet-P2P und QR-Download,
      gekoppelte Geräte, Empfangen/Dateien, AirPlay senden/empfangen,
      Diagnose/Verlauf; jede sichtbare Funktion ist real angebunden.
- [ ] Quick Settings: maximal zwei Aktionen „Teilen“ und „AirPlay“ (AirPlay
      ausblenden/deaktivieren, wenn nicht verfügbar) im bestehenden
      Control-Center-Muster; keine Protokollschalter in Quick Settings.
- [ ] Adaptive Darstellung auf Desktop/Tablet/Mobile prüfen; Übersetzungen
      en/de/tr ergänzen; `tests/test_settings_pages.py` und VM-Test erweitern.

### Phase E4 – Natives FinnShare-Glasfenster (`finn-share-ui`)

- [ ] C++20/Qt-6/QML-Programm mit FinnUI (`FinnApplicationWindow`,
      `FinnGlassPanel`, `FinnButton`, `FinnToggle`, `FinnBadge`,
      `FinnEmptyState`, `FinnToast`) erstellen; kompakter Glasdialog ohne
      Seitenleiste, kein normales App-Launcher-Icon (`NoDisplay=true` nur für
      versteckte Aktivierung).
- [ ] Ansichten: Datei-/Geräteauswahl (Drop + Dateiauswahl), Protokoll-Badges,
      Verbindungsart (lokal/direkt/Relay), Suche/leer/Fehler, Transferfortschritt,
      Abbrechen, Ergebnis, AirPlay-Modus.
- [ ] Kompakte native Angebotsansicht für eingehende Transfers (Absender,
      Protokoll, Dateien/Größen, Timeout, Annehmen/Ablehnen, Mehrfachauswahl),
      unabhängig vom Hauptfenster; Schließen beendet weder Dienst noch
      Transfers.
- [ ] Relay-Fallback-Dialog mit exaktem Warntext und „Über Relay senden“ /
      „Abbrechen“; nie stiller Relay-Wechsel.
- [ ] GTK-/Tray-App aus dem normalen Nutzerfluss entfernen und
      `finnshare-desktop`/Launcher-Einträge entsprechend umstellen;
      bestehende Funktionen (AirDrop, QR, Browser-Pairing) im neuen Modus
      anbinden.

### Phase E5 – Finn Files und System-Aktivierung

- [ ] Kontextaktion „Mit FinnShare teilen“ in Finn Files (MIT) ergänzen;
      Mehrfachauswahl, Ordner, Unicode/lange Pfade über einen abgesicherten
      lokalen Aufruf an `finn-share-ui` übergeben (keine Duplizierung).
- [ ] Session-/Aktivierungsweg für „Teilen“ und „AirPlay“ aus Quick Settings,
      Finn Files und eingehenden Angeboten auf denselben UI-Prozess legen.
- [ ] Fähigkeitsprüfung: AirPlay-Aktion nur anzeigen, wenn Engine/Receiver
      tatsächlich verfügbar; keine nicht unterstützten Optionen anbieten.

### Phase E6 – Wireweave-Internet-P2P im nativen Transport

- [ ] Bestehende `pages/wire.js`-/`pages/app.js`-Logik und Wireweave-Submodul
      (Commit gepinnt) als Referenz nehmen; keine neue P2P-Technologie und
      keine Laufzeit-CDN-Abhängigkeiten.
- [ ] Versteckte lokale Qt-WebEngine-Seite mit ausschließlich
      Transportlogik und lokal gebündelten Ressourcen bauen; streng
      begrenzter QWebChannel-Vertrag (Status/Geräte/Pairing/Datei-Chunks/
      Angebot/Abbruch/Relay-Bestätigung; keine Shell-Befehle, beliebigen
      URLs oder Dateipfade aus JavaScript).
- [ ] Native Datei-I/O streamt Chunks in `.part`-Dateien und nutzt die
      gemeinsame Sicherheits-/SHA-256-/Atomar-Logik; keine vollständigen
      Dateien als Base64 im Speicher.
- [ ] Pairing (6-stelliger Einmalcode/QR, kurze Gültigkeit, sichtbare
      Bestätigung), gekoppelte Geräte/Gerätevertrauen, direkter WebRTC-Transfer
      und verschlüsselter Nostr-Relay-Fallback (NIP-59/NIP-44) mit
      Zustimmung; Kompatibilität zu MultiDrop-Web erhalten.
- [ ] Wenn WebEngine/WebRTC auf dem FinnOS-Zielsystem nicht stabil verfügbar
      ist: als nicht verfügbar kennzeichnen und dokumentieren, nicht durch
      eine andere P2P-Technologie ersetzen; Interop-/Bridge-Tests und
      Browser-Grenzen (Safari/iOS) dokumentieren.

### Phase E7 – AirPlay, Diagnose, Lizenz und Abnahme

- [ ] AirPlay-Senden (doubletake/RAOP) und -Empfangen (UxPlay/Shairport Sync)
      im selben FinnShare-Modus sichtbar trennen; unterstützte Optionen
      (Monitor, Audio, Auflösung/Encoder nur wenn Engine sie anbietet) aus
      Fähigkeitsdaten ableiten.
- [ ] Diagnose-/Verlaufsansicht: Backend-Versionen, Netzwerkschnittstellen,
      Multicast-/mDNS-/Bluetooth-/AWDL-/Wireweave-Status, letzte Fehler,
      redigierter Export ohne Geheimnisse/Dateinamen; Verlauf löschen.
- [ ] Lizenzgrenzen prüfen: FinnShare bleibt GPL-3.0-or-later, FinnOS MIT;
      FinnUI (MIT) nur als permissive Bibliothek in FinnShare; Wireweave-MIT-
      Hinweise, Third-Party-Notices, SBOM und Quellcodeangebot aktualisieren.
- [ ] Automatisierte Tests, Builds und VM-/UI-Tests je Phase ausführen;
      reale Hardwaretests (insbesondere Ethernet-PC: LocalSend/Quick Share
      LAN testbar, AirDrop ohne WLAN/AWDL nicht verfügbar) als `NOT TESTED`
      dokumentieren, bis der Nutzer Ergebnisse meldet.

## V1-Abnahmekriterien (Kurzfassung)

- Kein normaler App-Launcher-Eintrag; FinnShare wird über Settings, Quick
  Settings („Teilen“, optional „AirPlay“), Finn Files und Angebote bedient.
- Jeder sichtbare Schalter ist real angebunden; keine Dekorationsschalter.
- Dienst und Empfang laufen unabhängig vom Fenster; Schließen bricht nichts ab.
- Eingehende Dateien nur nach Zustimmung; Auto-Annahme höchstens für
  kryptografisch gekoppelte Geräte und standardmäßig aus.
- Relay-Fallback nie still; Warnung und Zustimmung vor jedem Relay-Transfer.
- Internet-P2P ausschließlich Wireweave; keine parallele P2P-Technologie.
- FinnOS bleibt MIT, FinnShare GPL-3.0-or-later; Notices/SBOM vollständig.
- Alle Hardware- und P2P-Realttests ehrlich mit `PASS/FAIL/PARTIAL/NOT TESTED`
  und Geräte-/Treiberdaten dokumentiert.
