# Manual hardware tests

Run these tests on real devices. Every row in `docs/HARDWARE-TEST-REPORT.md` stays `NOT RUN` until someone reports a result. Build, mock and loopback tests do not show that a protocol works with a physical phone, tablet or receiver.

## 0. Identify the Wi-Fi hardware

Run these commands on the FinnOS machine and keep the output for the report:

```bash
lspci -nnk | grep -A4 -Ei 'network|wireless|wifi'
lsusb
nmcli -f GENERAL.DEVICE,GENERAL.TYPE,GENERAL.STATE,GENERAL.CONNECTION device show
uname -r
```

If the card is still unclear:

```bash
iw dev
iw list
```

Then run the read-only diagnostics:

```bash
finnshare airdrop doctor
finnshare doctor
```

The mode policy uses the chipset and driver to choose `shared`, `concurrent`, `exclusive` or `active-monitor`. Do not start a mode that can interrupt Wi-Fi without the user's consent.

## 1. AirDrop test with an iPad Air M3

Prerequisites:

- Handshake and Owly v0.5.0 are installed. The firewall allows TCP 8771 on `awdl0`: `sudo tools/finnshare-firewall-awdl.sh install`.
- The iPad and the FinnOS machine are in range.
- On the iPad, open Settings, General, AirDrop and choose Everyone for 10 Minutes. Switch back to the private setting after the test.
- Use a small, non-personal test image.

### Test A: FinnOS receives from the iPad

1. Turn on AirDrop on FinnOS: `finnshare airdrop run --minutes 10 --open`, or use the desktop app.
2. On the iPad, open the test image, tap Share and choose AirDrop.
3. Pick the FinnOS device and accept the transfer on FinnOS.
4. Check that the full file is in `~/Downloads/finnshare` and opens.

### Test B: FinnOS sends to the iPad

1. Keep the iPad on Everyone for 10 Minutes.
2. On FinnOS, pick the test image and send it to the iPad: `finnshare send <image> --to <iPad-name>` or use the desktop app.
3. Accept the transfer on the iPad.
4. Check that the image arrives complete in Photos or Files and opens.

### Test C: Wi-Fi coexistence

1. Confirm that FinnOS is connected to normal Wi-Fi.
2. Turn on AirDrop and watch the Wi-Fi connection. Shared and concurrent modes keep it. Exclusive and active-monitor modes disconnect it, which is expected for those modes. Note the result in the report.
3. Open a normal website and run an AirDrop transfer at the same time.
4. Turn off AirDrop and check that Wi-Fi and internet access are unchanged.

### Test D: Stability

1. Send several small files in both directions.
2. Send a larger file (50 to 200 MB) if the small transfers are stable.
3. Check progress, completion, file integrity and whether AirDrop starts again after a finished session.

### Report per test

Send success or failure, direction, file size, approximate duration, whether Wi-Fi stayed connected, any error message and the output of `finnshare airdrop doctor --json`.

## 2. Other hardware tests

- LocalSend: official LocalSend app on Android, iOS, Windows or Linux with Handshake in both directions. Test a small file, 1 GB, a folder with many files, Unicode names, a name collision, cancel and low disk space.
- Quick Share: Pixel, Xiaomi or Samsung with Handshake on the same Wi-Fi, BLE discovery, the Samsung QR flow and Windows 11 Quick Share. Compare the optional `rqs_lib` engine when needed.
- AirDrop with Apple devices: iPhone, iPad and Mac with Handshake, a large file, suspend and resume, and Wi-Fi recovery after the session.
- AirPlay send: desktop to Apple TV with video and audio, audio only, and both hardware and software encoders.
- AirPlay receive: iPhone, iPad or Mac mirroring and audio to FinnOS through UxPlay, audio only through Shairport Sync, and the conflict case where only one receiver profile may run.
- Browser and PWA: Chrome, Edge, Firefox and Safari on desktop and mobile, large files and Safari/iOS limits.

## 3. System integration after the first install

The VM checks in `docs/HARDWARE-TEST-REPORT.md` cover the automated and visual parts. Repeat these on real hardware. Use `docs/FINNOS-TESTING.md` for the pre-production FinnOS setup.

- Settings, Handshake: save every toggle, confirm that only affected protocols restart, export diagnostics, clear history, remove a paired device. The AirDrop toggle stays disabled on hardware without AWDL.
- Quick Settings: Share opens the glass window with file selection. AirPlay appears only when an engine is installed. Both use the Handshake symbol.
- Finn Files: select several files or folders (including Unicode names and long paths), open the context menu and choose Share with Handshake. The files must appear preselected in the same UI process.
- Incoming offer with the main window closed: the daemon starts the offer window without the main window. Accepting writes into the download folder; declining or timeout closes the offer-only process.
- Internet P2P with two devices in different networks: 6-digit code or QR, visible confirmation on both sides, direct WebRTC transfer, then relay fallback with warning and explicit consent, and device revocation.
- Desktop to browser: open Handshake Web, pair it with the native app with the 6-digit code or the desktop QR, and send a file in each direction, including a browser on another network through the relay.
- AirPlay: screen and audio to a real receiver, receive through UxPlay or Shairport Sync, and the conflict case with one receiver profile.

## 4. Reporting results

Change entries in `docs/HARDWARE-TEST-REPORT.md` to PASS or FAIL only after a user reports the result. For a failure, include logs (`~/Downloads/finnshare`, `~/.local/state/finnshare`, `finnshare airdrop doctor --json`) and the reproduction steps.
