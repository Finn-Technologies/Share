# Live Notifications: Recherche und Konzept

Stand: Handshake Follow-up, Abschnitt 6. Implementierung ist in diesem Schritt
ausdruecklich nicht Teil des Auftrags. Dieses Dokument beschreibt die
Bestandsaufnahme, die MIT-Recherche und das Zielbild fuer Apple-aehnliche Live
Notifications in FinnOS.

## 1. Bestandsaufnahme

### FinnOS

- `finn-shell` besitzt den Session-Bus-Namen `org.freedesktop.Notifications` und
  implementiert die Desktop-Notifications-Spezifikation 1.2
  (`/org/freedesktop/Notifications`).
- `NotificationListModel` haelt die sichtbaren Benachrichtigungen (Maximum 6),
  vergibt IDs, unterstuetzt `replaces_id`, Timeouts, `closed` und die
  Notification Center Historie.
- `NotificationService` liefert `actions`, `body`, `body-markup`, `persistence`
  und `icon-static`. Aktionen (`default`, `accept`, `reject`) werden ueber
  `ActionInvoked` an den Absender zurueckgemeldet.
- Rich-Progress-Hints (`value`, `x-dunst-stack-tag`, `resident`, `transient`)
  werden vom aktuellen FinnOS-Dienst noch nicht ausgewertet. Ein
  Live-Notification-Datenmodell existiert dort noch nicht.

### Handshake

- `finnshared` (`src/finnshare/daemon/notify.py`) sendet bereits native
  Benachrichtigungen ueber D-Bus: eingehende Angebote mit Aktionen,
  `job_done`, `job_failed`, empfangene Dateien, Nachrichten und Abbrueche.
- Die Qt-Oberflaeche (`apps/finn-share-ui`) hatte zusaetzlich ein eigenes
  `noticeWindow` fuer Abschluss und Fehler, wenn das Hauptfenster verborgen
  war. Dieses Fenster ist entfernt. Statusmeldungen aus der UI, die im
  Hintergrund anfallen, gehen jetzt ueber `ShareController::notifyNative`
  direkt an `org.freedesktop.Notifications` (QtDBus, optional zur Build-Zeit).
- Eingehende Dateiangebote behalten ihr eigenes interaktives `offerWindow`,
  weil dort Dateien ausgewaehlt und angenommen oder abgelehnt werden muessen.
  Auf FinnOS ist das native Angebotsfenster die primaere Oberflaeche, die
  D-Bus-Benachrichtigung bleibt der Fallback fuer andere Desktops.

### Was fehlt

- Eine dauerhaft sichtbare, in place aktualisierte Karte fuer laufende
  Uebertragungen (Fortschritt, Ziel, Abbrechen).
- Ein standardisierter Weg, wie `finnshared`, `finn-share-ui` und `finn-shell`
  denselben Live-Zustand teilen, ohne dass jedes Fenster eigene Kopien zeigt.
- Ein Fallback, der auf Desktops ohne Live-Unterstuetzung sauber auf
  gewoehnliche Benachrichtigungen mit `replaces_id` und `value`-Hint faellt.

## 2. MIT-Recherche

Gesucht wurde nach frei nutzbaren Bausteinen fuer Live Activities, Dynamic
Island, Android Live Updates und Linux-Notification-Dienste. Alle Lizenzen
wurden ueber die GitHub-API geprueft.

| Projekt | Lizenz | Eignung |
| --- | --- | --- |
| [AndroidPoet/halo-kmp](https://github.com/AndroidPoet/halo-kmp) | MIT | Kotlin-Multiplatform-API fuer ActivityKit und Android 16 Live Updates. Gutes Vorbild fuer `start/update/end`, Fortschritt, Timer und Fallback auf aelteren Android-Versionen. Kein direkter Code fuer Qt/FinnOS, aber die API-Form ist uebernehmbar. |
| [VMichael1999/live_island_kit](https://github.com/VMichael1999/live_island_kit) | MIT | Flutter/Dart-Plugin mit deklarativem Designbaum, Auto-Timern, `check()`-Warnungen und Push. Nuetzlich fuer Layout-Grenzen, Zustandsschema und Validierungsideen. Nicht als Abhaengigkeit geeignet. |
| [istornz/flutter_live_activities](https://github.com/istornz/flutter_live_activities) | MIT | Etabliertes Flutter-Plugin (iOS 16.1+ und Android RemoteViews). Referenz fuer Plattform-Fallbacks und Widget-Aufteilung, kein Linux-Baustein. |
| [stubbedev/lys](https://github.com/stubbedev/lys) | MIT | Reiner Go-Wayland-Desktop mit Notification-Service. Unterstuetzt `value`-Fortschritt, Stack-Tags, `transient`/`resident`, pausierbare Timeouts und DND. Sehr gute Referenz fuer die Server-Semantik, die FinnOS spaeter braucht. |
| [Spartakusovec/apogee](https://github.com/Spartakusovec/apogee) | MIT | Rust/GTK4-Desktop-Shell mit Notification-Daemon. Liest `value` (0 bis 100), `transient` und Stack-Tags und zeigt Fortschritt in der Blase. Gute Referenz fuer Hint-Auswertung und Ersetzen laufender Karten. |
| [0xferrous/wispd](https://github.com/0xferrous/wispd) | MIT | Rust-Wayland-Notification-Daemon mit `replaces_id`, Timeouts und Aktionen. Rich-Progress ist noch offen; als Protokoll-Referenz brauchbar, nicht als Vorbild fuer Live-Karten. |
| [snowarch/inir-cli](https://github.com/snowarch/inir-cli) | GPL-3.0 | Nutzt genau das Muster `replaces_id` plus `value`-Hint fuer eine laufende Fortschrittsbenachrichtigung mit Stop-Aktion. Wegen GPL-3.0 nicht in der MIT-Liste; nur als Verhaltensreferenz betrachtet. |

### Ableitungen fuer Handshake und FinnOS

1. Der Kleinste gemeinsame Nenner ist die freedesktop-Erweiterung mit
   `replaces_id`, `value` (0 bis 100 oder unspezifiziert), `transient`,
   `resident`, `x-dunst-stack-tag` sowie Aktionen `cancel` und `default`.
2. Apple-aehnliche Live Activities brauchen zusaetzlich einen expliziten
   Lebenszyklus (`start`, `update`, `end`) und eine Regel, wann eine Karte
   wieder verschwindet. Das ist in Android 16 (`Notification.ProgressStyle`)
   und in den MIT-Projekten bereits sauber definiert.
3. FinnOS sollte die vorhandene `org.freedesktop.Notifications`-Schnittstelle
   erweitern statt einen zweiten parallelen Benachrichtigungsdienst zu bauen.
   Die Kompatibilitaet zu anderen Linux-Desktops bleibt damit erhalten.

## 3. Konzept: Apple-aehnliche Live Notifications

### 3.1 Zielbild

Eine laufende Uebertragung erscheint als eine Karte, die nicht pro Fortschritt
neu aufpoppt, sondern an Ort und Stelle aktualisiert wird:

- **Kompakt:** Pille oben rechts mit Handshake-Symbol, Kurzstatus und
  duennem Fortschrittsring oder Fortschrittsbalken.
- **Erweitert:** Karte im Notification-Stack mit Titel, Zielgeraet,
  Dateinamen, Prozentwert, Restgroesse, Abbrechen und Oeffnen.
- **Im Notification Center:** bleibt nach Abschluss als kompakte
  Abschlusskarte sichtbar, bis der Nutzer sie schliesst.

Das Verhalten orientiert sich an iOS Live Activities und Android 16 Live
Updates, ohne deren mobile APIs zu kopieren.

### 3.2 Datenmodell

Ein `LiveNotification`-Objekt besteht aus:

- `id`: stabile UUID des Vorgangs
- `replace_key`: fachlicher Schluessel, zum Beispiel `job:<job-id>` oder
  `offer:<offer-id>`; verhindert doppelte Karten
- `app_id`: `finnshare`
- `kind`: `transfer-send`, `transfer-receive`, `airplay-session`, `offer`
- `title`, `subtitle`, `detail`: lokalisierte Texte
- `icon`: Name aus dem FinnOS-Icon-Theme, fuer Handshake `finnshare`
- `state`: `pending`, `active`, `paused`, `success`, `error`, `cancelled`
- `progress`: `null` fuer unbestimmt oder Zahl 0 bis 1
- `started_at`, `updated_at`, `ends_at` (optional)
- `actions`: Liste aus `{ id, label, style }`, zum Beispiel
  `cancel`, `open`, `retry`
- `deep_link`: Ziel beim Antippen, zum Beispiel `handshake://jobs/<id>`
- `privacy`: `public`, `private` oder `redacted` (auf dem Sperrbildschirm
  werden Dateinamen ausgeblendet)
- `priority`: `low`, `normal`, `critical`
- `source`: `finnshared`, `finn-share-ui` oder eine andere App

### 3.3 Lebenszyklus und Update-Regeln

- `start`: legt die Karte an oder ersetzt eine Karte mit gleichem
  `replace_key`.
- `update`: aktualisiert nur veraenderte Felder. Fortschritt wird hoechstens
  4 mal pro Sekunde gesendet, bei Dateien mit weniger als 1 Prozent
  Aenderung hoechstens einmal pro Sekunde. Die UI interpoliert den Balken
  lokal auf 60 fps.
- `end`: setzt `state` auf `success`, `error` oder `cancelled`. Die Karte
  bleibt 4 Sekunden als Ergebnis stehen und wandert danach in das
  Notification Center; kritische Fehler bleiben bis zur Bestaetigung.
- **Stale-Regel:** kommt 30 Sekunden lang kein Update und ist der Vorgang
  nicht beendet, zeigt die Karte `paused` mit `No update received`.
- **Dauer:** laufende Transfers duerfen beliebig lange aktiv sein; reine
  Status- und Erfolgskarten ohne Aktion verschwinden nach spaetestens
  10 Sekunden aus dem Stack.
- **Abbruch:** die Aktion `cancel` sendet ein `ActionInvoked`-Signal mit
  `live_id` und `action=cancel` an den Absender. `finnshared` bricht den
  Job ab und sendet `end(cancelled)`. Ist der Absender nicht erreichbar,
  schliesst FinnOS die Karte lokal als `cancelled`.
- **Fokus:** eine Live-Karte erzeugt keine neue Popup-Kaskade. Sie ist
  hoechstens einmal im Stack sichtbar, auch wenn mehrere UI-Prozesse
  denselben Job melden.

### 3.4 Berechtigungen und Datenschutz

- Pro App ein Schalter `Live Activities` in den FinnOS-Benachrichtigungs-
  einstellungen; Standard fuer Handshake: an.
- Nicht stoeren unterdrueckt Popups, die Karte bleibt aber im Notification
  Center sichtbar.
- Lock Screen: bei `privacy=private` werden Dateinamen und Geraetenamen
  ersetzt (`Transfer in progress`, `1 file`).
- Kein Start ohne Nutzeraktion: erst ein laufender Transfer oder eine
  ausdruecklich gestartete Sitzung darf eine Live-Karte anlegen.
- Aktionen sind auf eine kleine feste Menge begrenzt (`cancel`, `open`,
  `retry`), damit Dritte keine beliebigen UI-Aktionen ausloesen koennen.
- Ein `live_id` ist nur fuer den Besitzerprozess gueltig; die D-Bus-Schnittstelle
  prueft die Peer-Credentials (`GetConnectionUnixUser`).

### 3.5 Fallback ohne Live-Unterstuetzung

- **FinnOS mit Live-Unterstuetzung:** erweiterte Karte im Stack und
  Notification Center.
- **Andere Linux-Desktops:** `Notify` mit `replaces_id`, `value`-Hint,
  `transient=true`, Timeout `0` und Aktion `cancel`; Update-Rate auf einmal
  pro Sekunde begrenzen. Das funktioniert mit dunst, KDE, GNOME und mako.
- **Server ohne `value`-Hint:** Text im Body aktualisieren
  (`Sending to Pixel 9, 42 %`), weiterhin mit `replaces_id`.
- **Server ohne Aktionen:** Abbrechen nur ueber das Handshake-Fenster;
  die Karte nennt den Pfad dorthin.
- **Windows:** die vorhandene Tray-Benachrichtigung aus `finnshare/windows.py`
  bleibt der Fallback; ein spaeterer Windows-Toast-Adapter kann dasselbe
  Datenmodell bedienen.

### 3.6 Integration in `finnshared`

- Neue Daemon-Events: `live_start`, `live_update`, `live_end`. Jedes Event
  traegt das vollstaendige `LiveNotification`-Objekt und eine fortlaufende
  `seq`.
- Neue API-Endpunkte:
  - `GET /api/live` liefert aktive und kuerzlich beendete Karten.
  - `POST /api/live/<id>/action` nimmt `cancel`, `open` oder `retry` entgegen.
- `finnshared` bleibt die einzige Quelle fuer Job-Fortschritt. Die Qt-UI und
  die Web-UI lesen denselben Zustand und senden keine eigenen parallelen
  Benachrichtigungen.
- Ein `LiveNotifier` kapselt die D-Bus-Ausgabe. Er kennt die Server-
  Faehigkeiten, ersetzt Karten ueber `replace_key`, drosselt Updates und
  schliesst Karten beim Beenden.
- Beim Daemon-Start werden verwaiste Karten aus der Historie als `error`
  oder `cancelled` abgeschlossen, damit keine endlos drehende Karte
  zurueckbleibt.

### 3.7 Integration in FinnOS

- `NotificationItem` bekommt optionale Live-Felder: `live_id`, `replace_key`,
  `progress`, `progress_label`, `state`, `actions`, `deep_link`,
  `privacy`, `updated_at`.
- `NotificationService` liefert zusaetzlich die Capability `x-finn-live` und
  akzeptiert die Hints `x-finn-live-id`, `x-finn-live-key`, `x-finn-progress`,
  `x-finn-state`, `x-finn-privacy` sowie `value` als Standard-Fallback.
- `NotificationListModel` fuehrt Live-Karten getrennt von normalen
  Benachrichtigungen: eine Karte pro `replace_key`, Sortierung nach
  `updated_at`, keine Kaskade, keine doppelten Eintraege in der Historie.
- Die Shell rendert oben rechts eine kompakte Pille und im geoeffneten
  Stack die erweiterte Karte mit Fortschrittsbalken und Aktions-Buttons.
  Ein Klick auf die Pille oeffnet die Karte, ein Klick auf `Open` startet
  Handshake ueber den Deep-Link.
- Reduced Motion: Fortschritt springt in Schritten, keine Pulsanimation.
- Barrierefreiheit: `Accessible.name` enthaelt Titel, Ziel und Prozentwert;
  der Fortschritt wird zusaetzlich als Text genannt, nicht nur als Balken.

### 3.8 Umsetzungsphasen (spaeter)

1. **Protokoll:** Hints und Datenmodell in `finnshared` und FinnOS-Dienst
   festlegen, inklusive Tests gegen einen Mock-D-Bus-Server.
2. **Daemon:** `LiveNotifier` in `finnshared`, Events und API-Endpunkte,
   Drosselung und Stale-Regeln.
3. **FinnOS:** `NotificationListModel` und `NotificationService` erweitern,
   Stack-Karte und Kompaktpille bauen, Light/Dark/Compact pruefen.
4. **Handshake-UI:** Live-Karten nur noch ueber `finnshared` beziehen,
   Fortschrittsfenster und doppelte Hinweise entfernen.
5. **Fallback-Test:** dunst, KDE Plasma und GNOME mit `replaces_id` und
   `value` pruefen.

## 4. Quellen

- freedesktop.org Desktop Notifications Specification:
  https://specifications.freedesktop.org/notification/latest/protocol.html
- Progress-Hint-Diskussion (freedesktop xdg Liste):
  https://lists.freedesktop.org/archives/xdg/2017-November/013983.html
- AndroidPoet/halo-kmp: https://github.com/AndroidPoet/halo-kmp
- VMichael1999/live_island_kit: https://github.com/VMichael1999/live_island_kit
- istornz/flutter_live_activities: https://github.com/istornz/flutter_live_activities
- stubbedev/lys: https://github.com/stubbedev/lys
- Spartakusovec/apogee: https://github.com/Spartakusovec/apogee
- 0xferrous/wispd: https://github.com/0xferrous/wispd
- snowarch/inir-cli: https://github.com/snowarch/inir-cli
