# Credits and upstream projects

Handshake builds on the work of several open-source projects. The license
texts and notices are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and
the generated inventory is in [docs/LICENSE-INVENTORY.md](docs/LICENSE-INVENTORY.md).

## Main basis

- [MultiDrop](https://github.com/digitaldanis/multidrop) by digitaldanis
  (GPL-3.0-or-later, commit `60119f5d32ae2c68ca755c04776e0d62b6a43489`).
  MultiDrop provides the daemon, transfer pipeline, LocalSend and Quick Share
  backends, CLI, web UI, GTK fallback app and the original test suite.
  Handshake is a fork of that codebase.

## FinnOS and the native UI

- FinnOS and FinnUI contributors
  (<https://github.com/Finn-Technologies/FinnOS>). FinnUI provides the Qt 6
  and QML window, controls and visual tokens used by `finn-share-ui`, the
  Settings page, Quick Settings and Finn Files. The FinnOS integration files
  are MIT licensed and staged in `finnos-integration/` for pre-production
  testing.

## AirDrop and radio

- [Owly](https://github.com/t4t5/owly) by t4t5 and contributors (MIT). Owly
  provides the AirDrop/AWDL radio service (`owlyd` and `owly`) pinned at
  v0.5.0.
- [omdrop-plugin](https://github.com/brentkearney/omdrop-plugin) by Brent
  Kearney (MIT). The AirDrop backend in Handshake is based on it.
- [OWL](https://github.com/seemoo-lab/owl) by SEEMOO Lab and the broader
  OpenDrop research community for public AWDL and AirDrop research. Handshake
  does not embed OWL.

## Quick Share and LocalSend

- [NearDrop](https://github.com/grishka/NearDrop) by grishka (Unlicense) and
  Google's Quick Share protocol definitions (Apache-2.0). The `.proto` files
  and generated Python bindings in `src/finnshare/backends/quickshare/` come
  from those definitions.
- [open-quickshare](https://github.com/ignotusbucius/open-quickshare) by
  ignotusbucius and contributors (GPL-3.0). Its `rqs_lib` backend is used
  through an optional separate bridge process (`tools/rqs-bridge`).
- [LocalSend](https://github.com/localsend/localsend) and the
  [LocalSend protocol](https://github.com/localsend/protocol) (protocol v2.2,
  reference app Apache-2.0). Handshake keeps a compatible LocalSend backend
  and uses the official app as an interoperability reference.

## AirPlay

- [doubletake](https://github.com/omarroth/doubletake) by omarroth
  (LGPL-3.0-or-later) for AirPlay screen and audio sending as a separate
  process.
- [UxPlay](https://github.com/FDH2/UxPlay) (GPL-3.0) for AirPlay mirroring and
  audio receiving.
- [Shairport Sync](https://github.com/mikebrady/shairport-sync) by Mike Brady
  and contributors for audio-only AirPlay receiving.
- [PipeWire](https://pipewire.org/) for RAOP audio discovery and routing.

## Internet P2P and browser transport

- [wireweave](https://github.com/AnEntrypoint/wireweave) by AnEntrypoint (MIT,
  version 0.3.64). It provides Nostr presence, WebRTC signalling and
  NIP-59/NIP-44 encrypted relay messages.
- [nostr-tools](https://github.com/nbd-wtf/nostr-tools) (MIT, version 2.25.2).
- [xstate](https://github.com/statelyai/xstate) (MIT, version 5.33.3).
- [qrcode-generator](https://github.com/kazuhikoarase/qrcode-generator) by
  Kazuhiko Arase (MIT, version 1.4.4).

## Other references

- [OpenDrop](https://github.com/seemoo-lab/opendrop) (GPL-3.0) and
  [rquickshare](https://github.com/Martichou/rquickshare) (GPL-3.0) were used
  as protocol and behavior references. No code was copied from them.
- [Qt 6](https://www.qt.io/) and Qt WebEngine from The Qt Company and
  contributors provide the native UI runtime.
- [GStreamer](https://gstreamer.freedesktop.org/) is used in the Windows
  screen mirroring package.

## Product names

AirDrop and AirPlay are trademarks of Apple Inc. Quick Share is a trademark of
Google LLC and Samsung Electronics. Handshake is not affiliated with or
endorsed by those companies.
