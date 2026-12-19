# Manual hardware tests (run by the user)

The development agent has no access to a physical Apple device. Every test
here stays `NOT RUN` until the user reports results. Do not treat build, mock
or loopback tests as compatibility evidence.

## 0. Identify Wi-Fi hardware before the first Apple test

Run these commands on the FinnOS machine and report the output:

```bash
lspci -nnk | grep -A4 -Ei 'network|wireless|wifi'
lsusb
nmcli -f GENERAL.DEVICE,GENERAL.TYPE,GENERAL.STATE,GENERAL.CONNECTION device show
uname -r
```

If the card is not obvious:

```bash
iw dev
iw list
```

Then run the read-only diagnostics:

```bash
finnshare airdrop doctor
finnshare doctor
```

The mode policy uses the actual chipset and driver to choose `shared`,
`concurrent`, `exclusive` or `active-monitor`. Do not start radio modes that
can interrupt Wi-Fi without explicit consent.

## 1. AirDrop test with iPad Air M3

Prerequisites:

- Handshake and Owly v0.5.0 are installed. The firewall allows only TCP 8771
  on `awdl0`: `sudo tools/finnshare-firewall-awdl.sh install`.
- The iPad and FinnOS are in range.
- On the iPad: Settings -> General -> AirDrop -> "Everyone for 10 Minutes".
  Switch back to the private setting after the test.
- Use only a small, non-personal test image (no private photos).

### Test A: FinnOS receives from iPad

1. Turn on AirDrop on FinnOS: `finnshare airdrop run --minutes 10 --open` or
   use the desktop app.
2. On the iPad, open a test image, tap Share and choose AirDrop.
3. Pick the FinnOS device and accept the transfer explicitly on FinnOS.
4. Check that the complete file is in `~/Downloads/finnshare` and opens.

### Test B: FinnOS sends to iPad

1. Keep the iPad on "Everyone for 10 Minutes".
2. On FinnOS, pick the test image and send it to the iPad:
   `finnshare send <image> --to <iPad-name>` or use the desktop app.
3. Accept the transfer on the iPad.
4. Check that the image arrives completely in Photos or Files and is readable.

### Test C: Wi-Fi coexistence

1. Confirm that FinnOS is connected to normal Wi-Fi before the test.
2. Turn on AirDrop and watch whether the normal Wi-Fi connection stays up.
   Shared and concurrent modes should keep it. Exclusive and active-monitor
   modes disconnect it, which is expected for those modes and must be noted in
   the report.
3. Open a normal website and run an AirDrop transfer at the same time.
4. Turn off AirDrop and check that Wi-Fi and internet access are unchanged.

### Test D: Stability

1. Send several small files in both directions.
2. Then send a larger file (50 to 200 MB) if the small transfers are stable.
3. Check progress, completion, file integrity and whether AirDrop can start
   again.

### Report per test

Send success or failure, direction, file size, approximate duration, whether
Wi-Fi stayed connected, any error message, and the output of
`finnshare airdrop doctor --json`.

## 2. Other hardware tests (also NOT RUN)

- LocalSend: official LocalSend app on Android, iOS, Windows or Linux with
  Handshake in both directions. Test a small file, 1 GB, a folder with many
  files, Unicode and umlaut names, a name collision, cancel, and low disk
  space.
- Quick Share: Pixel, Xiaomi or Samsung with Handshake on the same Wi-Fi,
  BLE discovery, the Samsung QR flow and Windows 11 Quick Share. Then compare
  the optional `rqs_lib` candidate if needed.
- AirDrop with Apple devices: iPhone, iPad and Mac with Handshake, large file,
  suspend and resume, Wi-Fi recovery after the session.
- AirPlay send: desktop to Apple TV (video and audio, audio only, hardware and
  software encoder).
- AirPlay receive: iPhone, iPad or Mac mirroring and audio to FinnOS (UxPlay),
  audio only (Shairport Sync), and the conflict case where only one receiver
  profile may run.
- Browser and PWA: Chrome, Edge, Firefox and Safari on desktop and mobile,
  large files, and Safari/iOS limits.

## 3. V1 system integration after the first install

The VM checks in `HARDWARE-TEST-REPORT.md` cover the automated and visual
parts. Repeat these on real hardware, using `docs/FINNOS-TESTING.md` for the
pre-production FinnOS setup:

- Settings -> Handshake: save every toggle, check that only affected
  protocols restart, export diagnostics, clear history, remove a paired
  device. The AirDrop toggle must stay disabled on hardware without AWDL.
- Quick Settings: Share opens the glass window with file selection. AirPlay
  appears only when an engine is installed. Both use the Handshake symbol
  instead of a generic globe icon.
- Finn Files: select several files or folders (including Unicode and long
  paths), right-click and choose "Share with Handshake". The files must appear
  preselected in the same UI process.
- Incoming offer with the window closed: the daemon starts the offer window
  without the main window. Accepting writes into the download folder;
  declining or timeout closes the offer-only process.
- Internet P2P with two devices in different networks: 6-digit code or QR,
  visible confirmation on both sides, direct WebRTC transfer, then relay
  fallback with warning and explicit consent, and device revocation.
- Desktop to browser: open Handshake Web in a browser, pair it with the native
  Handshake app using the 6-digit code or the desktop QR, and send a file in
  each direction, including a browser on another network through the relay.
- AirPlay: screen and audio to a real receiver, receive through UxPlay or
  Shairport Sync, and the conflict case with one receiver profile.

## 4. Reporting results

Only change entries in `docs/HARDWARE-TEST-REPORT.md` to PASS or FAIL after
the user reports results. For a failure, include logs (`~/Downloads/finnshare`,
`~/.local/state/finnshare`, `finnshare airdrop doctor --json`) and the steps
to reproduce it.
