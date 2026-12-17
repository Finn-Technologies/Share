# MultiDrop Issue #39 mapping (AirDrop improvements)

Issue: <https://github.com/digitaldanis/multidrop/issues/39> (open as of
2026-12-16). Reporter hardware: Lenovo Yoga 7 16AGP11, Realtek RTL8922AE
(`10ec:8922`, driver `rtw89_8922ae`), Ubuntu 26.04, kernel 7.0.

Owly pin: v0.5.0, commit `9d4b0fe23ba0625922eb500115093a0d738da749` (release
2026-12-02). The implementation checked the current stable release instead of
taking 0.5.0 blindly from the issue.

| # | Issue #39 requirement | Implementation in the fork | Remaining work or hardware test |
|---|---|---|---|
| 1 | Update Owly | `airdrop_radio.py` uses the Owly helper (`/usr/lib/omdrop/omdrop-discoverable`) or falls back to the native `owly` CLI v0.5.0; version >= 0.5.0 is checked; `tools/build-owly.sh` pins tag and commit | Installation on target hardware and real tests NOT RUN |
| 1b | Build failure `libev.a` without `libm` | old `build-omdrop-owl.sh` (omdrop-owl 0.1.0) removed; Owly 0.5.0 builds through its own `packaging/package.sh` (Cargo, no libev) | user must run the build on Fedora or Ubuntu; script is ready |
| 2 | Automatic radio mode selection | mode comes from Owly (`owly doctor` or probe); `airdrop_policy.py` classifies shared, concurrent, exclusive and active-monitor, explains the effect and marks concurrent as experimental; it reads `allow_untested` and overrides from `/etc/owly/drivers.toml` | real mode selection on hardware NOT RUN |
| 3 | Wi-Fi coexistence | shared and concurrent keep `keeps_wifi: true`; channel switch only in shared mode when the access point is outside channels 6, 44 and 149; concurrent and exclusive never switch channels | real Wi-Fi recovery NOT RUN |
| 4 | GUI and CLI parity, no forced `--switch-channel` | desktop app starts `finnshare airdrop run --minutes N` without `--switch-channel`; the CLI decides through the policy whether `--switch-channel` starts a WifiPin | GUI test with a display NOT RUN |
| 5 | NetworkManager localization (PR #38) | `LC_ALL=C` only in the `nmcli` child process (`_run`); `restore_script` sets `LC_ALL=C` for timer `nmcli`; `parse_scan` also accepts `oui`, `si`, `sim` and similar values; regression tests | real French locale NOT RUN (unit test PASS) |
| 6 | Session lifecycle and error cleanup | `run_session` cleans up radio and Wi-Fi in `finally`; the session log is cleared on a new start (`append=False`) so old errors do not reappear; radio start checks for an already active session | UI test NOT RUN |
| 7 | Diagnostics (version, chipset, driver, mode, limits) | `finnshare airdrop doctor [--json]` and `finnshare doctor`; desktop menu entry "AirDrop diagnostics"; clear messages for missing hardware, permissions, firewall, channel and version | verify display on target system |
| 8 | Transfer completion in concurrent mode | discovery and transfer are evaluated separately; concurrent is marked experimental everywhere; the UI dialog and doctor name the unresolved transfer completion; the project does not claim full support | OPEN; RTL8922AE transfer test in both directions NOT RUN |
| 9 | Document the RTL8922AE profile | profile documented below; not generalizing to other cards | NOT RUN |
| 10 | `FinnShare Doctor` without changes | `finnshare doctor`, `finnshare airdrop doctor`, `finnshare airplay receivers`; all read-only and do not change Wi-Fi configuration | smoke test PASS without Owly hardware |

## RTL8922AE test profile (from the issue, unverified)

- Machine: Lenovo Yoga 7 16AGP11
- Wi-Fi: Realtek RTL8922AE (Wi-Fi 7), `10ec:8922`, driver `rtw89_8922ae`
- Kernel in the report: 7.0.0-48-generic, Ubuntu 26.04, GNOME/Wayland
- Interface combination from the issue:
  `{managed} <= 1, {P2P-client, P2P-GO} <= 1, total <= 2, #channels <= 2`
- Concurrent target state: `wlo1` managed (channel 12), `owlygo0` P2P-GO
  (channel 6), `owlymon0` monitor/AWDL, virtual `awdl0`.
- Required: `/etc/owly/drivers.toml` entry for `rtw89_8922ae` with concurrent
  mode. Discovery works according to the issue; file transfer remains
  incomplete.

## Other GitHub items

- PR #38: fix adopted as an independent implementation, not copied blindly.
- PR #6 (native Android app): out of desktop scope; separate project with
  unverified interoperability.
- Issue #27 (iOS Safari local IP and self-signed TLS): no custom DNS or
  certificate service; the documentation points to the LocalSend fallback.
- Issue #30: fix is already in the upstream baseline; regression tests run.
- Issue #34 (Windows code signing): not part of the FinnOS desktop MVP.
