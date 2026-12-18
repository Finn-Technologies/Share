# Third-party notices

Handshake is licensed under GPL-3.0-or-later (see [LICENSE](LICENSE)). It is
a fork of [MultiDrop](https://github.com/digitaldanis/multidrop) by
digitaldanis (GPL-3.0-or-later, pinned at upstream commit
`60119f5d32ae2c68ca755c04776e0d62b6a43489`); the original copyright and license
notices are retained. It contains or builds on the following third-party work.

## Included in this repository

### FinnOS integration directory (MIT)

`finnos-integration/` contains MIT-licensed integration metadata and a patch
for a FinnOS test checkout. Its license is in `finnos-integration/LICENSE` and
is separate from the GPL-3.0-or-later license of the Handshake application.
The directory is staged here temporarily for pre-production testing and
contains no GPL code.

### omdrop-plugin (MIT): AirDrop backend

The AirDrop receiver/sender in `src/finnshare/backends/airdrop/` is based on
[omdrop-plugin](https://github.com/brentkearney/omdrop-plugin).

```
MIT License

Copyright (c) 2026 Brent Kearney

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### NearDrop (Unlicense) and Google (Apache-2.0): Quick Share protocol definitions

The `.proto` files in `src/finnshare/backends/quickshare/proto/` were collected by
[NearDrop](https://github.com/grishka/NearDrop) (Unlicense, see
`proto/UNLICENSE-NearDrop`). They originate from Google and carry
"Copyright 2020/2023 Google LLC" and the Apache License 2.0 notice in each file
(<https://www.apache.org/licenses/LICENSE-2.0>). The generated `pb/*_pb2.py`
files are derived from them.

### wireweave (MIT): web and native P2P transport

The web edition and the hidden native transport in `finn-share-ui` use
[wireweave](https://github.com/AnEntrypoint/wireweave) **0.3.64**, source
copied into `pages/vendor/wireweave/` from the MultiDrop submodule pinned at
commit `a71f179cc5352964bc014deea166969938705e61`. It provides Nostr presence,
WebRTC signalling and NIP-59/NIP-44 encrypted relay messages. Its MIT license
is kept next to the source in `pages/vendor/wireweave/LICENSE`:

```
MIT License

Copyright (c) 2026 AnEntrypoint
```

The browser and native pages load locally bundled copies of the following
packages; there are no runtime CDN/`esm.sh` imports:

- **nostr-tools 2.25.2** (MIT): `pages/vendor/nostr-tools.js`
- **xstate 5.33.3** (MIT): `pages/vendor/xstate.js`
- **qrcode-generator 1.4.4** (MIT): `pages/vendor/qrcode-generator.js`

### FinnUI (MIT): linked into `finn-share-ui`

The visible native Handshake dialog is built with the FinnOS FinnUI QML/SDK
library, which is MIT-licensed by the FinnOS contributors. FinnUI is linked as
a permissive library into the GPL-3.0-or-later `finn-share-ui` executable; the
combined executable is offered under GPL-3.0-or-later, while FinnUI keeps its
own MIT license and copyright notice (`src/ui` in the FinnOS repository). The
MIT integration files remain a separate process-boundary integration tree and
contain no GPL code.

### Qt 6 and Qt WebEngine (system libraries)

`finn-share-ui` links the Qt 6 libraries provided by the distribution (Qt
Core/Gui/Widgets/Qml/Quick/QuickControls2/Network/Svg: LGPL-3.0; Qt WebChannel
and Qt WebEngine: LGPL-3.0 / GPL-3.0 or commercial). They are not bundled in
this repository; distributions provide their license texts.

## Used as reference only (no code copied)

[OpenDrop](https://github.com/seemoo-lab/opendrop) (GPL-3.0),
[rquickshare](https://github.com/Martichou/rquickshare) (GPL-3.0),
[LocalSend protocol](https://github.com/localsend/protocol),
[UxPlay](https://github.com/FDH2/UxPlay) (GPL-3.0).

## Separate programs (not included, run as their own processes)

- [Owly](https://github.com/t4t5/owly) v0.5.0 (MIT) is the AirDrop/AWDL radio
  service, installed by the user. The optional omdrop help contract and the
  earlier OWL-based helper are separate programs and are not bundled.
- [doubletake](https://github.com/omarroth/doubletake) (LGPL-3.0-or-later):
  AirPlay mirroring, downloaded by `tools/fetch-doubletake.sh`.
- PipeWire (MIT): AirPlay audio via `libpipewire-module-raop-discover`.

## Bundled in FinnShare.exe (Windows build)

Python (PSF-2.0), aiohttp and its dependencies (Apache-2.0 / MIT),
cryptography (Apache-2.0 or BSD-3-Clause), protobuf (BSD-3-Clause),
python-zeroconf (LGPL-2.1-or-later), segno (BSD-3-Clause), pystray (LGPL-3.0),
Pillow (MIT-CMU), PyInstaller bootloader (GPL-2.0 with bootloader exception).
Their license texts are available from the respective projects; the complete
source of Handshake is in this repository.

## Bundled in FinnShare-Setup.exe for screen mirroring (`{app}\mirror`)

- [doubletake](https://github.com/omarroth/doubletake) (LGPL-3.0-or-later),
  built from release v0.5.0 with Handshake's
  `packaging/windows/doubletake/windows-support.patch`; its license files are
  installed next to it. It runs as its own process.
- [GStreamer](https://gstreamer.freedesktop.org/) 1.28 runtime, a subset of the
  official MSVC build: GStreamer and its plugins (LGPL-2.1-or-later), GLib
  (LGPL-2.1-or-later), x264 (GPL-2.0-or-later), OpenH264 (BSD-2-Clause) and the
  libraries they link. Sources: <https://gstreamer.freedesktop.org/src/> and
  the [cerbero](https://gitlab.freedesktop.org/gstreamer/cerbero) build recipes.

## Bundled in the .deb package

Pure-Python copies in `/usr/lib/finnshare/vendor`: protobuf (BSD-3-Clause),
aiohttp, multidict, yarl, frozenlist, propcache, aiosignal, aiohappyeyeballs
(Apache-2.0); their license files are kept in the `*.dist-info` directories.
All other libraries come from the distribution.

## Handshake mark, gestures and fonts

`assets/finnshare-symbolic.svg`, `pages/icons/`, `data/icons/` and the FinnUI
resource `apps/finn-share-ui/icons/finnshare.svg` carry the Handshake hand mark
from the Handshake UI design package. No third-party logo or trademark is
embedded.

The gesture illustrations in `apps/finn-share-ui/qml/gestures/` come from the
Handshake UI design package and use the Allo typeface (SIL Open Font License
1.1, license in `apps/finn-share-ui/qml/gestures/Allo-OFL.txt`).

The native window and web interfaces bundle Fixel Text and Fixel Display
(SIL Open Font License 1.1). Licenses are in `apps/finn-share-ui/fonts/OFL.txt`
and in the `fonts/` folders of `pages/` and `src/finnshare/daemon/web/`.

## Trademarks

AirDrop and AirPlay are trademarks of Apple Inc., Quick Share of Google LLC /
Samsung Electronics. Handshake is not affiliated with or endorsed by them.


## Handshake additions (pinned versions in `packaging/engines.toml`)

- [Owly](https://github.com/t4t5/owly) v0.5.0, commit
  `9d4b0fe23ba0625922eb500115093a0d738da749`: MIT License. Used as a
  separately installed radio service/CLI (`owlyd`, `owly`, optional omdrop
  hooks); Handshake drives it via documented CLI/helper contracts and does not
  embed its source.

```
MIT License

Copyright (c) 2026 Owly contributors (see upstream LICENSE)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

- [doubletake](https://github.com/omarroth/doubletake) v0.5.0 (`e18f85d`):
  separate AirPlay sender process (download via `tools/fetch-doubletake.sh`);
  LGPL-3.0-or-later / repository also carries GPL-3.0 terms: review per
  release. v0.7.0 is a review candidate, not adopted without device tests.
- [UxPlay](https://github.com/FDH2/UxPlay) v1.73.7: GPL-3.0; separate AirPlay
  receiver process, not bundled.
- [Shairport Sync](https://github.com/mikebrady/shairport-sync) 5.8.2:
  optional separate audio-only receiver; mixed open-source licenses, check
  distribution package notices.
- [open-quickshare](https://github.com/ignotusbucius/open-quickshare) v0.21.0
  (`112495ebb0dc`): GPL-3.0; evaluation candidate (`rqs_lib`), not integrated
  or enabled yet.
- [LocalSend protocol](https://github.com/localsend/protocol) v2.2
  (`62bd3406ec80`): reference specification; LocalSend app is Apache-2.0.

Generated license inventory: `docs/LICENSE-INVENTORY.md`; SBOM:
`sbom/finnshare-sbom.json` (`tools/generate-sbom.py`).
