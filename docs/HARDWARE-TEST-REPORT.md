# FinnShare – Hardware-Test-Report

Alle Einträge stehen auf **NOT RUN – awaiting user hardware validation**,
bis der Nutzer die Tests aus `docs/HARDWARE-TESTS.md` durchführt und
Ergebnisse zurückmeldet. Der Entwicklungsagent hat keinen physischen Zugriff
auf Apple-, Android- oder Windows-Geräte.

| Test | Status | Gerät/Hardware | Ergebnis |
|---|---|---|---|
| WLAN-Chipsatz identifizieren | NOT RUN – awaiting user | noch unbekannt (`lspci -nnk`, `lsusb`, `iw`) | Nutzer führt Diagnose aus |
| `finnshare airdrop doctor` (read-only) | NOT RUN – awaiting user | Ziel-Hardware | Nutzer führt Befehl aus |
| AirDrop iPad → FinnOS | NOT RUN – awaiting user | iPad Air (M3) | Nutzer führt Test A aus |
| AirDrop FinnOS → iPad | NOT RUN – awaiting user | iPad Air (M3) | Nutzer führt Test B aus |
| AirDrop + normales WLAN (Shared/Concurrent) | NOT RUN – awaiting user | WLAN-Chipsatz noch zu identifizieren | Nutzer führt Test C aus |
| AirDrop große Datei (50–200 MB) | NOT RUN – awaiting user | iPad Air (M3) | Nutzer führt Test D aus |
| AirDrop RTL8922AE Concurrent (Discovery) | NOT RUN – awaiting user | Lenovo Yoga 7 16AGP11 / `rtw89_8922ae` (Referenzprofil) | nur falls Hardware vorhanden |
| AirDrop RTL8922AE Concurrent (Transfer beide Richtungen) | NOT RUN – awaiting user / **unresolved im Issue** | RTL8922AE | bleibt experimentell, bis PASS |
| LocalSend ↔ FinnShare (Android/iOS/Windows/Linux) | NOT RUN – awaiting user | diverse | Nutzer führt Tests aus |
| Quick Share ↔ FinnShare (Pixel/Xiaomi/Samsung/Windows 11) | NOT RUN – awaiting user | diverse | Nutzer führt Tests aus |
| FinnShare ↔ FinnShare (LAN, 1 GB, Ordner, Unicode) | NOT RUN – awaiting user | zwei Linux-Rechner | Nutzer führt Tests aus |
| AirPlay senden (Apple TV / AirPlay-Empfänger) | NOT RUN – awaiting user | Apple TV / Drittanbieter | Nutzer führt Tests aus |
| AirPlay empfangen (iPhone/iPad/Mac → FinnOS, UxPlay) | NOT RUN – awaiting user | iPad Air (M3), UxPlay 1.73.7 | Nutzer führt Tests aus |
| AirPlay Audio-only empfangen (Shairport Sync) | NOT RUN – awaiting user | iPad/Mac, Shairport Sync | Nutzer führt Tests aus |
| Browser ↔ Browser (Chrome/Edge/Firefox/Safari) | NOT RUN – awaiting user | Desktop + Mobil | Nutzer führt Tests aus |
| Browser ↔ FinnShare Bridge (Pairing, Upload-Send) | Implementiert; Hardware-/Browser-Smoke-Test NOT RUN – awaiting user | lokaler Browser | Unit-/API-Tests PASS; manueller Browser-Test ausstehend |

## V1-Systemintegration und native UI (VM-Tests, keine Gerätehardware)

Diese Tests liefen in der libvirt-VM `finnos` (Ultramarine, Wayland/FinnOS-
Session, Ethernet `enp2s0`, kein WLAN/AWDL, kein Bluetooth). Sie belegen die
Systemintegration, ersetzen aber keine echten Geräte- oder Funk-Tests.

| Test | Status | Ergebnis / Umgebung |
|---|---|---|
| Settings → FinnShare über Daemon-API (Save, Alias, `enabled`, `background_receive`, `start_at_login`, History löschen, Paired CRUD) | PASS | Werte persistiert, betroffene Backends neu gestartet, `systemctl --user` enabled/disabled |
| Diagnosebericht (redigiert) + Export in `~/Downloads/finnshare-diagnostics.txt` | PASS | Textbericht ohne Pfade/Dateinamen/Geheimnisse über UI-Button exportiert |
| AirDrop-Hardwarestatus in Settings | PASS (VM) | read-only Check meldet auf Ethernet-Hardware `unsupported`; Schalter bleibt aus |
| Quick Settings: „Share“ (Symbol-Icon) und „AirPlay“ | PASS | Beide Aktionen starten bzw. aktivieren `finn-share-ui` im richtigen Modus |
| Single-Instance-Aktivierung (Quick Settings/Files/CLI) | PASS | Zweiter Aufruf beendet sich mit Code 0, ein UI-Prozess wechselt Modus und übernimmt Dateipfade |
| Natives Teilen-Fenster (FinnUI-Glasfenster, Dateien, Geräte, Fortschritt) | PASS | Fenster 720×640, Symbol im Header, Dateiübergabe mit Unicode/mehreren Dateien |
| Incoming Offer → natives Offer-Fenster (Daemon-Aktivierung) | PASS | `finnshared` startet `finn-share-ui --offer <id>` als Kindprozess (PPID geprüft); Annehmen schreibt Datei in Empfangsordner; Ablehnen beendet Offer-only-Prozess sauber; kein Main-Fenster im Offer-only-Modus |
| Quick Share QR-Fallback im nativen UI | PASS | QR vollständig sichtbar, Job startet; Abbrechen beendet Job (`job_cancelled`) |
| Browser-Download-QR/PIN und Browser-Pairing | PASS (API/UI-Panel) | bestehende Bridge-API; manueller Browser-Smoke bleibt unten `NOT RUN` |
| Internet-P2P-Transport (versteckte WebEngine, lokale Bundles) | PASS (Bridge) | Wireweave lädt, verbindet 3–5 Nostr-Relays, keine CDN-Imports; `wire-transport.json` geschrieben |
| Wireweave Zwei-Geräte-Pairing/WebRTC/Relay-Transfer | NOT TESTED | nur ein VM-Gerät; physischer Zweit-PC/-Browser nötig |
| AirPlay-Modus UI (Sende-/Empfangsstatus, UxPlay/Shairport/doubletake/RAOP) | PASS (UI) | getrennte Richtungen, nicht installierte Engines klar angezeigt; echte Wiedergabe `NOT RUN` |
| AirPlay echte Spiegelung/Audio (Apple TV, iPhone/iPad) | NOT RUN | awaiting user hardware |
| Finn Files „Share with FinnShare“ | PASS (VM) | Rechtsklick-Kontextmenü zeigt die Aktion; Klick öffnet `finn-share-ui --share /home/finn/Downloads/offer-test.txt`. Zuvor behobener Startfehler: Session-`QT_STYLE_OVERRIDE=finn` ließ `QtQuick.Controls` ein QML-Modul `finn` suchen; `FinnQmlApp::configureEnvironment` entfernt die Variable für QML-Apps (Regressionstest in `tests/test_qml_app_dialogs.py`). |
| Lizenz-/SBOM-Update (FinnUI, Qt, Wireweave/npm-Bundles, Symbol) | PASS | `docs/LICENSE-INVENTORY.md`, `sbom/finnshare-sbom.json`, `THIRD_PARTY_NOTICES.md` |

## Automatisierte Tests (nicht Hardware)

Loopback-, Unit-, Mock- und CI-Tests ersetzen **keine** Hardwarevalidierung.
Automatisierter Stand (17.12.2026): `262 passed, 8 skipped`; `compileall` ok;
FinnOS `tests/test_settings_pages.py` 17 Tests ok und
`tests/test_qml_app_dialogs.py` 2 Tests ok; CMake-Builds von
`finn-share-ui`, `finn-settings` und `finn-shell` in der VM ok; CLI-/Daemon-
Smoke ok. Details: `../PLAN.md`, `AUDIT.md`.
