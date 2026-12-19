# Handshake Folgearbeiten: Aufgabenblatt und Plan

Status: App-, VM-, Benachrichtigungs-, Rust-Integrations-, Desktop-zu-Browser- und Web-Arbeiten umgesetzt. Die Handshake-Web-Share-Seite ist flach und PairDrop-nah neu gebaut, auf GitHub Pages live und geprüft; die selbst gehostete Daemon-UI inklusive Pairing-Seite nutzt dasselbe flache Handshake-Design.
Ausgangspunkt: Handshake-Redesign auf `Finn-Technologies/Share` `main`, Commit `52bace3`, sowie lokale FinnOS-Anpassungen auf `feat/finnshare-integration`.
Regel: Dieses Aufgabenblatt zuerst abarbeiten, Punkte einzeln abhaken und nichts als erledigt markieren, bevor es in der VM gebaut, sichtbar geprüft und per Test abgesichert ist.

## 0. Zuerst: VM und Repositories aktualisieren

> Pflicht vor dem Abschluss: Noch einmal https://github.com/Finn-Technologies/FinnOS/commits/main/ pruefen. Falls es neue Commits gibt, FinnOS aktualisieren, neu bauen, alle Tests und die VM-Pruefung wiederholen, bevor der Task als fertig gilt.

- [x] Share-Repo lokal und auf der VM auf den neuesten `origin/main`-Stand bringen. Prüfen, welche Commits seit `52bace3` dazugekommen sind. Falls unser Commit bereits enthalten ist, sauber aufsetzen, sonst unsere Änderungen nachvollziehbar übertragen.
- [x] FinnOS-Repo auf den neuesten `origin/main`-Stand prüfen und die lokale Integration auf `feat/finnshare-integration` aktualisieren, ohne Share-Integration auf FinnOS `main` zu pushen.
- [x] VM-Repos und Builds aktualisieren: `finnshare` in `/home/finn/finnshare`, Build in `/home/finn/finnshare-ui-build`, FinnOS-Quelle und Build in `/home/finn/finnos-build/build`.
- [x] Große Änderungen seit dem letzten Stand auflisten und bewerten: neue QML-/FinnUI-APIs, Shadow-/Radius-Änderungen, Notification- oder Web-Änderungen, geänderte Tests. Betroffene Stellen in `ShareWindow.qml`, `share_controller.cpp`, FinnOS-Integration und Web-UI identifizieren.
- [x] Nach dem Update Baseline herstellen: bisherige Tests laufen lassen und die VM starten. Erst danach mit den UI-Punkten beginnen.

## 1. Quick Settings und Handshake-Symbol

- [x] In den Quick Settings unten das neue Handshake-Logo statt des alten beziehungsweise falsch gerenderten Symbols anzeigen. Prüfen, ob `assets/icons/shell/finnshare.svg` tatsächlich als Hand-Symbol gerendert wird und nicht als Zielscheibe oder altes Icon.
- [x] Den Launcher über das Handshake-Symbol vollständig überarbeiten: Send files, Show code, Enter code, Open Handshake mit neuem Logo, klarer Typografie, sauberen Abständen, passenden Radien und gutem Kontrast.
- [x] Quick Settings Popover, Launcher-Menü und Settings-Icon auf dasselbe Handshake-Logo und dieselbe visuelle Sprache bringen.
- [x] Prüfen, warum das Symbol in den Quick Settings wie ein anderes Icon aussieht, obwohl die Datei ersetzt wurde: Icon-Theme-Cache, SVG-ViewBox, Farbe, Größe, MultiEffect oder Ressourcen-Update kontrollieren.

## 2. Share-Fenster: Layout, Ausrichtung und Symbole

- [x] Kopfzeile neu ausrichten: Handshake-Logo, Share-/AirPlay-Umschalter, Settings-Zahnrad und die nativen Fensterknöpfe müssen auf einer gemeinsamen horizontalen Linie liegen.
- [x] Share-/AirPlay-Umschalter exakt in der Fenstermitte platzieren, unabhängig von unterschiedlich breiten linken und rechten Elementen. Mit Pixelmessung prüfen, nicht nur nach Augenmaß.
- [x] Settings-Zahnrad nicht mehr ungleichmäßig neben den Fensterknöpfen stehen lassen. Abstände, Größe und vertikale Zentrierung vereinheitlichen.
- [x] Neues Symbol für den Nearby-Bereich beziehungsweise die Radar-Kreise gestalten und einsetzen. Prüfen, ob damit der Radar-Umschalter, die Nearby-Überschrift oder das Radar-Symbol selbst gemeint ist, und das Symbol konsistent in Share, Kompaktansicht und Web-UI verwenden.
- [x] Pixelige Radar-Kreise und Geräte-Kreise beheben: Ursache prüfen (EllipseRing-Shape, Skalierung, DPR, Icon-Rendering, MultiEffect, Rasterisierung). Kreise, Ringe, Icons und Schatten in 1x, 1.25x, 1.5x und dunklem Modus scharf prüfen.
- [x] Dateileiste: Das X zum Leeren der Auswahl nicht direkt neben dem Hinzufügen-Knopf platzieren. Klare Trennung und sichere Bedienung umsetzen, zum Beispiel Abstand, Divider, Verschieben ins aufgeklappte Menü oder weniger prominente Platzierung. X darf bleiben, aber nicht versehentlich zusammen mit Hinzufügen getroffen werden.

## 3. Dateiauswahl, Sheets und QR-Dialog

- [x] In der Sende-Ansicht den QR-Knopf neben Pair prüfen. Beim Quick-Share-QR-Dialog darf der unscharfe Hintergrund keine bunten oder verzerrten Elemente durchscheinen lassen. Blur-Verfahren im Hauptfenster überarbeiten, zum Beispiel sauberer Blur ohne Farbsättigungs- oder Halo-Artefakte.
- [x] Alle Sheet-Dialoge auf Scrollbarkeit, Radien, Abstände, Fokus und Schließen-Buttons prüfen: Pairing-Code anzeigen, Code eingeben, Browser teilen, Quick Share QR, Relay.
- [ ] Pairing-Request-Ansicht und Erfolgszustand „Gerät gekoppelt“ final prüfen, auch im kompakten 440x480-Fenster und im dunklen Modus.

## 4. AirPlay-Seite

- [x] Informationszeile „Only one AirPlay session can be active at a time.“ sauber ausrichten. Das Info-Symbol `i` muss auf derselben horizontalen Linie wie der erste Textzeilenbereich stehen und nicht darüber.
- [ ] AirPlay-Seite in hell, dunkel und kompakt prüfen. Zeilen, Buttons und Icons auf gleiche Höhe und konsistente Radien kontrollieren.

## 5. Kleine Fenster, Ecken, Schatten und Skalierung

- [x] HUD, Fortschrittsfenster, Abschlussbenachrichtigung, Incoming-Offer und alle temporären Fenster auf einheitliche Eckradien prüfen. Laut Vorgabe 24 px für temporäre Fenster und Sheets, 16 px für Dateileisten und Eingaben, Kapseln mit halber Höhe.
- [x] Schattenproblem flächendeckend beheben: Schatten müssen dem tatsächlichen Radius folgen, nicht eckiger wirken, nicht abgeschnitten sein und nicht von der Fensterform weglaufen.
- [x] Schatten-Cache, `shadowPadding`, negative Margins, `outerShadow`, Skalierung und DPR prüfen. Besonders kritisch: kleine Fenster, Sheets, Picker, Offer und die Hauptfenster-Rundung auf dem Bildschirm.
- [x] Falls ein generischer FinnOS-Schattenfehler vorliegt, generische Korrektur vorbereiten, aber nicht als Share-Integration auf FinnOS `main` pushen. Freigabe für FinnOS-Änderungen beachten.
- [x] Skalierbarkeit der kleinen Fenster klären: feste Größen, Mindestgrößen, `resizable`-Flags und korrektes Verhalten bei Skalierung festlegen und testen.

## 6. Native Benachrichtigungen und Live-Notification-Konzept

- [x] Prüfen, welche native FinnOS-/Desktop-Benachrichtigungs-API vorhanden ist und wie `finnshared` aktuell Benachrichtigungen auslöst.
- [x] Abschluss-, Fehler- und Statusmeldungen auf native Benachrichtigungen umstellen, statt eigene Notice-Fenster zu verwenden. Eigene Fenster nur behalten, wo eine echte Interaktion nötig ist, zum Beispiel eingehende Dateiangebote.
- [x] Auf GitHub nach MIT-lizenzierten Projekten und Bausteinen für Live Activities beziehungsweise Live Notifications suchen und die Lizenz sowie Eignung dokumentieren.
- [x] Konzept für Apple-ähnliche Live Notifications schreiben: Datenmodell, Fortschrittsaktualisierung, Dauer, Abbruch, Berechtigungen, Fallback ohne Live-Unterstützung, Integration in `finnshared` und FinnOS. Live Notifications zunächst nur konzipieren und in diesem Schritt nicht implementieren.

## 7. Quick Settings Aktion „Enter code“ und „Show code“

- [x] Reproduzieren, dass beim Drücken von Enter code oder Show code in den Quick Settings neben dem kleinen Pairing-Fenster auch das komplette Handshake-Hauptfenster im Hintergrund erscheint.
- [x] Ursache im Aufrufpfad `ShellCorona.openFinnShare(mode)` und in `finn-share-ui` klären. Pairing muss als eigenständiges kleines Fenster oder Sheet starten, ohne das Hauptfenster unnötig zu öffnen.
- [x] Nutzungssinn prüfen: Ergeben Show code und Enter code ohne ausgewählte Dateien am Anfang Sinn? Varianten bewerten: eigenständiges Pairing-Fenster, Einstieg über Web-Interface, oder Aktion nur im passenden Kontext anbieten. Entscheidung dokumentieren und umsetzen.
- [x] Sicherstellen, dass Open Handshake weiterhin das Hauptfenster öffnet, während Show code und Enter code nur den Pairing-Dialog zeigen.

## 8. Settings-Integration

- [x] Handshake in den Settings optisch überarbeiten: neues Handshake-Logo im Seitenkopf und in der Seitenleiste; doppeltes Symbol im Geräte-Banner entfernt; Banner nutzt neues FinnCard/GlassCard mit Radius des Designsystems und neue GlassSwitch-Zeile in Rust Settings.
- [x] Settings-Seite auf neue Handshake-Typografie, Blau-Akzent, Radien und Schatten prüfen. Sidebar-Navigation und Seitenstruktur nicht unnötig umbauen.
- [x] Quick Settings Eintrag und Finn-Files-Aktion mit neuem Logo und konsistenter Benennung prüfen.

## 9. Web-Interfaces komplett überarbeiten

> Skill-Hinweis fuer die Website: Mit https://github.com/Leonxlnx/taste-skill (v2.6) umsetzen, nicht mit design-taste-frontend. Vor der Website-Arbeit den Skill laden.

- [x] Herausfinden, warum das online geöffnete und das selbst gehostete Web-Interface noch „FinnShare“ und das alte Design zeigt: alten Dienst auf der VM, alten Build installiert, Browser-Cache oder nicht deployte Seite prüfen. Ursache auf GitHub Pages war das fehlende Wireweave-Submodule im Pages-Checkout; zusätzlich war die selbst gehostete UI noch nicht auf dem flachen Handshake-Design.
- [x] Beide Web-Interfaces vollständig auf Handshake umstellen: selbst gehostete Daemon-Web-UI inklusive Pairing-Seite und die online gehostete Seite.
- [x] Nicht nur umbenennen, sondern das Handshake-Design vollständig übertragen: Handshake-Logo, Fixel-Webfonts, FinnOS-Blau, Pill-Buttons, Radien 24/16/12 px, Karten, Formulare, Zustände, Empty States, Fehlerzustände, Dark Mode und mobile Ansicht. Online-Seite flach und PairDrop-nah, Daemon-Web-UI flach mit gleichen Tokens, ohne Gradients.
- [x] Prüfen, ob die Web-Fonts über den Daemon wirklich ausgeliefert werden und ob CSP, Caching und Packaging die Dateien enthalten.
- [x] Online-Seite nach der Überarbeitung tatsächlich veröffentlichen beziehungsweise den Deploy-Weg prüfen, damit die Live-URL nicht weiter die alte Version zeigt. GitHub Pages Submodule-Fix, Live-Deploy erfolgreich, eigene Ansicht und Geräte-Radar live geprüft.

## 10. Abschlussprüfung

- [ ] Alle Fenster einzeln in hell, dunkel und kompakt prüfen: Share, Empty, AirPlay, Dateileiste mit offener Liste, Picker, Pairing anzeigen, Code eingeben, Pairing-Anfrage, gekoppelt, Browser teilen, Quick Share QR, Relay, HUD, Notice, Offer, Quick Settings, Quick Settings Launcher und Settings.
- [ ] Bei kleinen Fenstern zusätzlich Ecken, Schatten, Skalierung und Fokus prüfen.
- [ ] Web-Interfaces auf Desktop und Mobil prüfen, inklusive Selbsthosting-Port und Live-URL.
- [ ] Anti-Slop-Prüfung über alle neuen Texte und Oberflächen laufen lassen und danach alle Fenster erneut prüfen.
- [x] Tests: `finnshare`-Suite (262 passed, 8 skipped), FinnOS-Tests (`test_settings_pages.py`, `test_greeter_ui.py`, `test_qml_app_dialogs.py`, `test_compositor_surfaces.py`), Web-Tests und `git diff --check`.
- [x] Screenshots in `docs/screenshots/` nach finalem Stand neu erzeugen und README aktualisieren.
- [x] Share-Repo committen und auf `main` pushen (`9e0d30c`). FinnOS-Änderungen nur lokal beziehungsweise auf dem Integrationsbranch halten, kein Push auf FinnOS `main` ohne ausdrückliche Freigabe.

## Zusatzarbeiten (waehrend der Umsetzung)

- [x] Frische VM aus dem neuesten `origin/main` (`ae7c163`) gebaut: ISO im Build-Repo erzeugt, unattended auf neue Disk installiert, SSH/OOBE-Marker gesetzt, Desktop gebootet und getestet.
- [x] Handshake auf der frischen VM geprueft: Share-Fenster mit Dateien, Empty State, AirPlay, Browser-Share-QR, Quick-Share-QR ohne Farbeinstreuung, Code-Eingabe als eigenstaendiges Fenster, Quick-Settings-Launcher, Settings-Seite mit Hand-Logo im Seitenkopf.
- [x] Native Benachrichtigungen: eigenes Notice-Fenster entfernt, UI-Hintergrundmeldungen ueber QtDBus an `org.freedesktop.Notifications`, Daemon-App-Name auf Handshake umgestellt; Live-Notification-Konzept und MIT-Recherche in `docs/LIVE-NOTIFICATIONS-CONCEPT.md`.
- [x] Rust-Integration vorbereitet: Handshake-Seite in Rust Settings, Handshake-Launcher im Rust Control Center, Bluetooth-Timeout-Fix. Lokal committet in den Standalone-Repos `Finn-Settings` (`handshake-integration`, `bf041a7`) und `Finn-System-UI` (`handshake-integration`, `31f5523`) auf origin gepusht (Feature-Branches, main unangetastet).
- [x] FinnOS-Koordination genutzt: Board/Relay, Fortschritt gemeldet. Abhi haelt `rust/apps/settings` und `rust/shell` auf FinnOS noch bis zum eigenen Baseline-Commit; bis dahin keine weiteren Shared-Edits und kein Push. Board ist wegen anderer Oskar-Session derzeit read-only (observer mode).
- [x] Handshake-Web-Share-Seite (`pages/`) mit Taste Skill v2.6 als funktionale P2P-Seite neu gebaut: Radar, Geraetename, Pairing fuer Browser und Desktop, Text/Datei-Versand, Empfangsordner, Verlauf, Hell/Dunkel und Mobil geprueft; `manifest.webmanifest` und Service Worker angepasst.
- [x] GitHub-Pages-Workflow `.github/workflows/pages.yml` ergaenzt (Artifact aus `pages/`, Deploy auf `main`); die Repository-Einstellung Pages -> GitHub Actions kann nur ein Admin aktivieren.
- [x] Desktop ↔ Browser direkt: gemeinsamer Wireweave-Transport, Desktop-Host merkt sich gekoppelte Browser und persistiert sie (kein Revoke mehr waehrend der Kopplung), Pairing-QR kodiert `daemon.web_share_url#pair=CODE`, Offer-Fenster wird in den Vordergrund geholt, native Dateiablage prueft Namen wie die File System Access API und kollidiert beim Umbenennen nicht mehr mit der eigenen `.part`-Datei. Auf der VM mit Chromium in beide Richtungen getestet.
- [x] Selbst gehostete Daemon-Web-UI inklusive Pairing-Seite auf der VM geprüft: flaches Handshake-Design, keine Gradients, keine Inline-Styles unter CSP, Fixel-Fonts werden ausgeliefert; GitHub Pages ist live und der Submodule-Checkout im Workflow korrigiert.
