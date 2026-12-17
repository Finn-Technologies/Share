# Licensing

FinnShare is licensed under GPL-3.0-or-later. The full license text is in
[LICENSE](../LICENSE). The original MultiDrop copyright and license notices
are retained.

## Repository boundary

This repository contains the GPL-3.0-or-later application:

- the Python daemon, CLI, backends and tests
- the browser/PWA UI
- the native `finn-share-ui` executable and its QML sources
- the bundled Wireweave JavaScript modules

The FinnOS integration files are MIT licensed and live in a separate FinnOS
integration tree or branch. They are not part of this repository. They
contain the Settings page and controller, the Quick Settings shell changes,
the Finn Files action, the local bridge library, the hidden desktop entry,
icons, the systemd user unit, the installer and their license notes.

FinnOS stays MIT because it talks to FinnShare over separate processes and a
user-private Unix socket. No GPL code or library is linked into FinnOS.

## Native UI and FinnUI

`finn-share-ui` links the MIT-licensed FinnUI SDK and Qt 6 libraries at build
time. The combined `finn-share-ui` executable is distributed under
GPL-3.0-or-later. Qt and FinnUI keep their own licenses; see
[THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md).

## Third-party components and external engines

Pinned external engines, bundled JavaScript modules, protocol references and
the tools that run as separate processes are listed in
[THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md) and
[`../packaging/engines.toml`](../packaging/engines.toml). Generated lists are
in [LICENSE-INVENTORY.md](LICENSE-INVENTORY.md) and
[`../sbom/finnshare-sbom.json`](../sbom/finnshare-sbom.json). Regenerate them
with:

```bash
python3 tools/generate-sbom.py
```

This documentation is not legal advice. Before a public distribution, check
the GPL/LGPL linking, source-offer and notice obligations for the packages you
ship.

## Trademarks

AirDrop and AirPlay are trademarks of Apple Inc. Quick Share is a trademark
of Google LLC and Samsung Electronics. FinnShare is not affiliated with or
endorsed by them.
