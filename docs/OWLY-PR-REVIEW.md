# Owly pull request review (2026-12-17)

Reviewed the open pull requests in `https://github.com/t4t5/owly` on
2026-12-17. There were 23 open pull requests. The review checks for device
support and useful fixes for the pinned Owly v0.5.0
(`9d4b0fe23ba0625922eb500115093a0d738da749`). All pull requests were still
open and none are part of v0.5.0. The pin stays unchanged until a change is
merged upstream and tested on target hardware.

## Check soon after upstream merge

| PR | Topic | Assessment for Handshake |
|---|---|---|
| [#174](https://github.com/t4t5/owly/pull/174) | Encode multi-byte `rx_mcs` masks in `put_ht_capabilities` | Small bug fix (+32/-1) with round-trip tests for 1 to 4 streams. It stops truncation to one byte and matches the parser. Good candidate for a later pin after merge. |
| [#172](https://github.com/t4t5/owly/pull/172) | Close the connection after an error answer | Prevents 60-second idle hangs on errors in `head`, `route`, `body`, `discover`, `ask`, `start_upload` and `upload`. Relevant for faster failure handling and fewer stuck jobs. |
| [#167](https://github.com/t4t5/owly/pull/167) | Preserve NetworkManager unmanaged state in exclusive mode | Important for a dedicated second adapter. It stops teardown from overwriting `managed=0`, which otherwise lets NetworkManager randomize the MAC and change the IPv6/mDNS identity. |
| [#168](https://github.com/t4t5/owly/pull/168) | `owly send --json` for desktop frontends | Machine-readable events (`accepted`, `progress`, `delivered`, `declined`, `failed`) instead of parsing stderr progress. Useful after merge, but the adapter must keep working with v0.5.0. |
| [#142](https://github.com/t4t5/owly/pull/142) | Choose the least disruptive tested Wi-Fi card automatically | Useful on systems with several cards, such as onboard iwlwifi plus a USB adapter. It avoids dropping the host connection. Larger change (+426/-45); compare with the mode and hardware diagnostics after merge. |
| [#144](https://github.com/t4t5/owly/pull/144) | Optional desktop notifications for `owly receive --notify` | Not needed for Handshake because the daemon already owns notifications and native offer windows. Reference only. |

## Device support candidates

| PR | Topic | Assessment for Handshake |
|---|---|---|
| [#171](https://github.com/t4t5/owly/pull/171) | 5 GHz concurrent mode on Intel AX211 (`8086:7740`) and iwlwifi 5 GHz injection fix | Largest device gain for modern Intel systems (+453/-5, 13 files), but hardware specific (AX211/Arrow Lake, kernel and firmware dependent) and experimental. Consider only after merge and real AirDrop tests in both directions. |
| [#149](https://github.com/t4t5/owly/pull/149) | 5 GHz unicast from MT7922 (`14c3:0616`) with stock `mt7921e` | Relevant for MediaTek systems, but large (+822/-23) and adds new `drivers.toml` options. Same caution as concurrent profiles: only test on the matching device after merge. |
| [#138](https://github.com/t4t5/owly/pull/138) | Unix socket `Air` backend (`radio_link`), 2x2 VHT 80 MHz TLV and buffering | Architecturally interesting (+639/-17) because it extends the radio link. Relevant only after upstream merge and a separate integration review, not as a local fork patch. |
| [#136](https://github.com/t4t5/owly/pull/136), [#165](https://github.com/t4t5/owly/pull/165) | `test-card` reports for RTL8852BE and TP-Link Archer TX20U Nano | Hardware reports and `drivers.toml` documentation only. Useful as adapter references after merge. |
| [#156](https://github.com/t4t5/owly/pull/156), [#131](https://github.com/t4t5/owly/pull/131), [#102](https://github.com/t4t5/owly/pull/102) | rtw88 cell, rate and pacing fixes; iwlwifi no-ACK fix | Fixes for specific chipsets (RTL8812BU, RTL8822BU, AX210 and newer). They improve stability and throughput, but need the matching hardware to verify. |
| [#121](https://github.com/t4t5/owly/pull/121) | Raw HCI advertisements without BlueZ (ChromeOS/Floss) | Only relevant on systems without BlueZ. FinnOS normally runs BlueZ, so watch it after merge. |

## Not relevant or upstream only

- [#176](https://github.com/t4t5/owly/pull/176) (README link for TuxDrop)
- [#173](https://github.com/t4t5/owly/pull/173) (NixOS module option `driversSettings`)
- [#170](https://github.com/t4t5/owly/pull/170) (SELinux documentation)
- [#169](https://github.com/t4t5/owly/pull/169) (MT7612U 40 MHz monitor)
- [#140](https://github.com/t4t5/owly/pull/140),
  [#141](https://github.com/t4t5/owly/pull/141),
  [#143](https://github.com/t4t5/owly/pull/143),
  [#130](https://github.com/t4t5/owly/pull/130) (upstream tests and experiments)

## Conclusion

Keep the pin on Owly v0.5.0. After an upstream merge, #174, #172 and #167 are
the smallest robustness gains. #168 and #142 are the most useful adapter and
multi-adapter improvements. #171 and #149 are the main device and 5 GHz
candidates, but they need real hardware tests. No pull request is forked
locally or adopted without review.
