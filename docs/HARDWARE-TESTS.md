# Manuelle Hardwaretests (vom Nutzer auszuführen)

Der Entwicklungsagent hat keinen Zugriff auf ein physisches Apple-Gerät.
Alle hier beschriebenen Tests bleiben **NOT RUN**, bis der Nutzer Ergebnisse
zurückmeldet. Keine Kompatibilität aus Build-, Mock- oder Loopback-Tests
ableiten.

## 0. Vor dem ersten Apple-Test: WLAN-Hardware identifizieren

Bitte diese Befehle auf dem FinnOS-Rechner ausführen und die Ausgabe
zurückmelden:

```bash
lspci -nnk | grep -A4 -Ei 'network|wireless|wifi'
lsusb
nmcli -f GENERAL.DEVICE,GENERAL.TYPE,GENERAL.STATE,GENERAL.CONNECTION device show
uname -r
```

Falls die Karte nicht eindeutig erkennbar ist:

```bash
iw dev
iw list
```

Danach (read-only):

```bash
finnshare airdrop doctor
finnshare doctor
```

Erst anhand des tatsächlichen Chipsatzes/Treibers entscheidet die
Modusdiagnose, ob `shared`, `concurrent`, `exclusive` oder `active-monitor`
gilt. **Keine Funkmodi ohne ausdrückliche Zustimmung starten**, wenn die
WLAN-Verbindung unterbrochen werden könnte.

## 1. AirDrop-Test mit iPad Air M3

Voraussetzungen:
- FinnShare + Owly v0.5.0 sind installiert; Firewall erlaubt nur TCP 8771 auf
  `awdl0` (`sudo tools/finnshare-firewall-awdl.sh install`).
- iPad und FinnOS sind in Reichweite.
- Auf dem iPad: **Einstellungen → Allgemein → AirDrop → „Für jeden 10
  Minuten“**. Nach dem Test wieder auf die private Einstellung zurückstellen.
- Nur ein kleines, unkritisches Testbild verwenden (keine privaten Fotos).

### Test A – FinnOS empfängt vom iPad
1. Auf FinnOS AirDrop einschalten (`finnshare airdrop run --minutes 10 --open`
   oder Desktop-App).
2. Auf dem iPad ein Testbild öffnen → Teilen → AirDrop.
3. FinnOS-Gerät auswählen; Transfer auf FinnOS ausdrücklich annehmen.
4. Prüfen: Datei vollständig in `~/Downloads/finnshare`, Datei öffnebar.

### Test B – FinnOS sendet zum iPad
1. iPad bleibt auf „Für jeden 10 Minuten“.
2. Auf FinnOS Testbild auswählen und an das iPad senden
   (`finnshare send <bild> --to <iPad-Name>` oder Desktop-App).
3. Empfang auf dem iPad annehmen.
4. Prüfen: Bild vollständig in Fotos/Dateien, lesbar.

### Test C – WLAN-Koexistenz
1. Vor dem Aktivieren prüfen: FinnOS ist normal mit WLAN verbunden.
2. AirDrop aktivieren; beobachten, ob die normale WLAN-Verbindung bleibt
   (bei Shared/Concurrent erwartet; bei Exclusive/Active Monitor wird sie
   getrennt – das ist dann modusbedingt und muss im Bericht stehen).
3. Normale Internetseite öffnen und parallelen AirDrop-Test machen.
4. AirDrop ausschalten, prüfen ob WLAN/Netzwerkzugriff unverändert sind.

### Test D – Stabilität
1. Mehrere kleine Dateien in beide Richtungen.
2. Danach größere Datei (50–200 MB), falls stabil.
3. Fortschritt/Abschluss, Dateiintegrität und erneute Aktivierbarkeit prüfen.

### Rückmeldung je Test
Erfolg/Fehler, Richtung, Dateigröße, ungefähre Dauer, ob WLAN verbunden
blieb, angezeigte Fehlermeldung, relevante Ausgabe von
`finnshare airdrop doctor --json`.

## 2. Weitere Hardwaretests (ebenfalls NOT RUN)

- **LocalSend:** offizielle LocalSend-App auf Android/iOS/Windows/Linux ↔
  FinnShare, beide Richtungen; kleine Datei, 1 GB, Ordner mit vielen Dateien,
  Unicode-/Umlautnamen, Kollision, Abbruch, wenig Speicherplatz.
- **Quick Share:** Pixel/Xiaomi/Samsung ↔ FinnShare im gemeinsamen WLAN,
  BLE-Erkennung, QR-Flow bei Samsung, Windows 11 Quick Share; danach ggf.
  Vergleich mit `rqs_lib`-Kandidat.
- **AirDrop Apple-Geräte:** iPhone/iPad/Mac ↔ FinnShare, große Datei,
  Suspend/Resume, WLAN-Recovery nach Session.
- **AirPlay senden:** Desktop zu Apple TV (Bild+Ton, Audio-only, HW-/SW-Encoder).
- **AirPlay empfangen:** iPhone/iPad/Mac Spiegelung/Audio zu FinnOS (UxPlay),
  Audio-only (Shairport Sync), Konfliktfall (nur ein Profil gleichzeitig).
- **Browser/PWA:** Chrome/Edge/Firefox/Safari Desktop+Mobil, große Dateien,
  Safari/iOS-Limitierungen dokumentieren.

## 3. V1-Systemintegration (nach dem Ersteinbau)

Diese Punkte sind in der VM bereits automatisiert/visuell geprüft (siehe
`HARDWARE-TEST-REPORT.md`) und auf echter Hardware zu wiederholen:

- Settings → FinnShare: alle Schalter speichern, Dienst-Neustart nur für
  betroffene Protokolle, Diagnose-Export, Verlauf löschen, gekoppeltes Gerät
  entfernen; AirDrop-Schalter muss auf Hardware ohne AWDL deaktiviert bleiben.
- Quick Settings: „Share“ öffnet das Glasfenster mit Dateiauswahl; „AirPlay“
  nur sichtbar, wenn eine Engine installiert ist; Symbol-Icon statt Globus.
- Finn Files: mehrere Dateien/Ordner (inkl. Unicode/langer Pfade) markieren →
  Rechtsklick → „Share with FinnShare“; Dateien erscheinen vorgemerkt im
  selben UI-Prozess.
- Eingehendes Angebot bei geschlossenem Fenster: Daemon startet Offer-Fenster
  ohne Hauptfenster; Annehmen landen im Empfangsordner; Ablehnen/Timeout
  beendet den Offer-only-Prozess.
- Internet-P2P mit zwei Geräten in verschiedenen Netzen: 6-stelliger Code/QR,
  sichtbare Bestätigung auf beiden Seiten, direkter WebRTC-Transfer, danach
  Relay-Fallback mit Warnung und ausdrücklicher Zustimmung; Gerät widerrufen.
- AirPlay: Bildschirm/Audio an echten Empfänger, Empfang per UxPlay/Shairport
  Sync; Konfliktfall nur ein Receiver-Profil.

## 4. Ergebnisstatus

Der Agent setzt Einträge in `docs/HARDWARE-TEST-REPORT.md` erst nach
Rückmeldung des Nutzers auf PASS/FAIL. Bei FAIL bitte Logs
(`~/Downloads/finnshare`, `~/.local/state/finnshare`, `finnshare airdrop
doctor --json`) und Reproduktionsschritte anfordern.
