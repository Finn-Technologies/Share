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

The FinnOS integration files are MIT licensed and live in the
`finnos-integration/` directory of this repository. That directory has its own
`LICENSE` (MIT) and contains the Settings page and controller, the Quick
Settings shell changes, the Finn Files action, the local bridge library, the
hidden desktop entry, icons, the systemd user unit, the installer and a patch
for a FinnOS test checkout. The directory is a temporary pre-production
staging area (review target 2026-12-24) so testers can clone one repository.
It is not part of the GPL application and must not receive GPL code.

FinnOS stays MIT because it talks to FinnShare over separate processes and a
user-private Unix socket. No GPL code or library is linked into FinnOS.

## Native UI and FinnUI

`finn-share-ui` links the MIT-licensed FinnUI SDK and Qt 6 libraries at build
time. The MIT files inside `finnos-integration/` keep their MIT license; the
GPL license at the repository root covers the application and does not
relicense those integration files. The combined `finn-share-ui` executable is distributed under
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
