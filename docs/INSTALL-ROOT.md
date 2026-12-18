# What needs root

Handshake itself runs without root. These one-time steps need administrator
rights.

## AirDrop on Linux with Owly

AirDrop uses the **Owly v0.5.0** radio service (software AWDL, `owlyd` and the
`owly` CLI, optionally with the omdrop compatibility layer). Owly restores the
Wi-Fi connection after each session. Handshake uses
`/usr/lib/omdrop/omdrop-discoverable` when it exists, otherwise it uses the
native `owly` CLI (`owly radio up --for ...`).

Build the package without root on Debian/Ubuntu or Fedora, then install it:

```bash
tools/build-owly.sh
# Debian/Ubuntu:
sudo apt install ./build/airdrop/owly_*_amd64.deb
# Fedora:
sudo dnf install ./build/airdrop/owly-*.rpm
```

The pin is Owly v0.5.0, commit `9d4b0fe23ba0625922eb500115093a0d738da749`
(see `packaging/engines.toml`). On other distributions, build from source as
described in the Owly README (`owlyd` and `owly`). The old omdrop-owl 0.1.0
packaging has been removed.

Read-only checks that need no root and change nothing:

```bash
finnshare airdrop doctor       # chipset, driver, mode, channels, limits
finnshare airdrop doctor --json
finnshare airdrop check        # backend probe and session status
```

Important:

- Shared: Wi-Fi stays connected; the access point must use channel 6, 44 or
  149.
- Concurrent: Wi-Fi stays connected; experimental. By default only Intel
  `8086:51f0` is supported. The RTL8922AE profile in Issue #39 has proven
  discovery but transfer completion is unresolved. Never switch channels in
  this mode.
- Exclusive and active monitor: Wi-Fi disconnects during the session and
  returns afterwards.
- `--switch-channel` is optional and only switches in shared mode to a
  matching access point of the same network. The GUI never forces it.
- "Contacts Only" is not supported. Use "Everyone for 10 Minutes" on the
  Apple device.

Hardware tests: see `docs/HARDWARE-TESTS.md` and
`docs/HARDWARE-TEST-REPORT.md`. All are NOT RUN until the user runs them.

## System packages for the desktop app

`tools/install-desktop.sh` lists missing packages with the right command.
Example for Debian/Ubuntu:

```bash
sudo apt install python3-gi gir1.2-gtk-4.0 gir1.2-adw-1 network-manager pkexec
sudo apt install gnome-shell-extension-appindicator          # top bar icon on GNOME
# screen mirroring (doubletake):
sudo apt install gstreamer1.0-plugins-base gstreamer1.0-plugins-good \
     gstreamer1.0-plugins-bad gstreamer1.0-plugins-ugly gstreamer1.0-libav \
     gstreamer1.0-pipewire pulseaudio-utils
```

## Firewall

Do not disable the firewall as a whole. For AirDrop, allow only TCP 8771 on
`awdl0`:

```bash
sudo tools/finnshare-firewall-awdl.sh install
```

For file protocols on the local network, open these ports only when a
firewall is active:

| Port | Protocol | Purpose |
|---|---|---|
| 5353/udp | mDNS | device discovery (Quick Share, AirDrop, AirPlay) |
| 53317/tcp and udp | LocalSend | send, receive, discovery |
| 53318/tcp | Quick Share | receive |
| 53320/tcp | browser download | only while `finnshare share` runs |
| 8771/tcp on `awdl0` | AirDrop | receive over AWDL |

Example for `ufw`:
`sudo ufw allow from 192.168.0.0/16 to any port 53317:53318 proto tcp`.
