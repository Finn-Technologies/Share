# Licensing boundary: FinnOS (MIT) and Handshake (GPL-3.0-or-later)

- **FinnOS stays MIT.** This directory contains MIT-licensed integration
  metadata and a FinnOS patch (desktop entry, icons, systemd user unit, install
  script, Settings page, Quick Settings actions, Finn Files action, Handshake
  symbol asset, `src/common/finnshare_integration.*` bridge and docs). The
  files invoke the separate GPL programs (`finn-share-ui`, `finnshared`,
  `finnshare`) and `systemctl --user` over process boundaries. They contain no
  GPL source code and link no GPL libraries. The directory has its own MIT
  `LICENSE`; the repository root GPL license covers the Handshake application,
  not this directory.
- **Handshake is a GPL-3.0-or-later application** in the repository root. It
  runs as its own process (`finnshared`, `finnshare`, legacy
  `finnshare-desktop`, native `finn-share-ui` linked with the MIT FinnUI SDK).
  FinnOS starts and integrates it via the desktop entry, Unix-socket API and
  systemd interfaces; this is separate-program distribution, not linking, so
  the MIT operating system is not relicensed.
- **Distribution duties for Handshake:** ship the GPL license text, provide
  the corresponding source of the exact packaged version (including
  modifications), keep copyright notices, and include third-party notices and
  SBOM (`THIRD_PARTY_NOTICES.md`, `docs/LICENSE-INVENTORY.md`,
  `sbom/finnshare-sbom.json` in the Handshake repo).
- **External engines** (Owly MIT, doubletake LGPL/GPL, UxPlay GPL-3.0,
  Shairport Sync mixed, open-quickshare GPL-3.0) are separate programs too;
  their own licenses and notices apply when they are packaged.
- **Trademarks/brand:** "AirDrop" and "AirPlay" are Apple trademarks, "Quick
  Share" is Google/Samsung branding. Do not imply endorsement by Apple/Google.

This is not legal advice; review the final distribution with legal counsel.
