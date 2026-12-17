# What needs root

FinnShare itself runs without root. Only these one-time steps need
administrator rights.

## AirDrop (Linux) – Owly

AirDrop nutzt den Funkdienst **Owly v0.5.0** (AWDL in Software, `owlyd` +
`owly` CLI, optional die omdrop-Kompatibilitätsschicht). Owly gibt das WLAN
nach jeder Sitzung selbst zurück. FinnShare nutzt `/usr/lib/omdrop/omdrop-discoverable`,
wenn vorhanden, sonst die native `owly` CLI (`owly radio up --for …`).

Debian/Ubuntu bzw. Fedora – Paket ohne Root bauen, dann installieren:

```bash
tools/build-owly.sh
# Debian/Ubuntu:
sudo apt install ./build/airdrop/owly_*_amd64.deb
# Fedora:
sudo dnf install ./build/airdrop/owly-*.rpm
```

Gepinnt auf Owly `v0.5.0`, Commit `9d4b0fe23ba0625922eb500115093a0d738da749`
(siehe `packaging/engines.toml`). Andere Distributionen: aus dem Quellcode
nach Owly-README bauen (`owlyd` + `owly`). Die alte omdrop-owl-0.1.0-Paketierung
wurde entfernt.

Read-only prüfen (ohne Root, ändert nichts):

```bash
finnshare airdrop doctor       # Chip, Treiber, Modus, Kanäle, Einschränkungen
finnshare airdrop doctor --json
finnshare airdrop check        # Backend-Probe + Session-Status
```

Wichtig:
- **Shared**: WLAN bleibt verbunden, AP muss auf Kanal 6, 44 oder 149 laufen.
- **Concurrent**: WLAN bleibt verbunden, **experimentell** (nur Intel
  `8086:51f0` ab Werk; RTL8922AE-Profil laut Issue #39: Discovery belegt,
  Transferabschluss ungelöst). Niemals Kanalwechsel in diesem Modus.
- **Exclusive / Active Monitor**: WLAN wird während der Sitzung getrennt und
  danach wiederhergestellt.
- `--switch-channel` ist optional und wechselt nur im Shared-Modus auf einen
  passenden AP desselben Netzes; die GUI erzwingt es nicht.
- „Contacts Only“ wird nicht unterstützt; „Für jeden 10 Minuten“ auf dem
  Apple-Gerät verwenden.

Hardwaretests: siehe `docs/HARDWARE-TESTS.md` und `docs/HARDWARE-TEST-REPORT.md`
(alle NOT RUN, bis der Nutzer sie ausführt).

## System packages for the desktop app

`tools/install-desktop.sh` lists missing packages with the right command, e.g.
for Debian/Ubuntu:

```bash
sudo apt install python3-gi gir1.2-gtk-4.0 gir1.2-adw-1 network-manager pkexec
sudo apt install gnome-shell-extension-appindicator          # top bar icon on GNOME
# screen mirroring (doubletake):
sudo apt install gstreamer1.0-plugins-base gstreamer1.0-plugins-good \
     gstreamer1.0-plugins-bad gstreamer1.0-plugins-ugly gstreamer1.0-libav \
     gstreamer1.0-pipewire pulseaudio-utils
```

## Firewall

Kein pauschales Abschalten. Für AirDrop nur TCP 8771 auf `awdl0` erlauben:

```bash
sudo tools/finnshare-firewall-awdl.sh install
```

Für die Datei-Protokolle im lokalen Netz (nur bei aktiver Firewall nötig):

| Port | Protokoll | Zweck |
|---|---|---|
| 5353/udp | mDNS | Geräteerkennung (Quick Share, AirDrop, AirPlay) |
| 53317/tcp+udp | LocalSend | Senden, Empfangen, Discovery |
| 53318/tcp | Quick Share | Empfangen |
| 53320/tcp | Browser-Download | nur während `finnshare share` läuft |
| 8771/tcp auf `awdl0` | AirDrop | Empfangen über AWDL |

Beispiel `ufw`: `sudo ufw allow from 192.168.0.0/16 to any port 53317:53318 proto tcp`.
