# FinnShare – Lizenzinventar

Automatisch erzeugt von `tools/generate-sbom.py`. Keine Rechtsberatung;
Lizenz- und Kopplungsfragen bei öffentlicher Distribution abschließend prüfen.

## Anwendung und externe Engines (gepinnt)

| Komponente | Version/Commit | Lizenz | Rolle |
|---|---|---|---|
| FinnShare | 0.1.0 | GPL-3.0-or-later | application |
| owly | v0.5.0 | MIT | AirDrop / AWDL radio service (owlyd + owly CLI, optional omdrop hooks) |
| doubletake | v0.5.0 | LGPL-3.0-or-later (repository also carries GPL-3.0 terms; review per release) | AirPlay sender (screen + audio), separate process |
| uxplay | v1.73.7 | GPL-3.0 | AirPlay receiver (screen mirroring + audio), separate process |
| shairport-sync | 5.8.2 (latest at planning time; pin distribution package at release) | mixed open-source licenses (review package notices per distribution) | Optional AirPlay audio-only receiver |
| open-quickshare | v0.21.0 | GPL-3.0 | Quick Share optional rqs_lib bridge (experimental, not default) |
| localsend_protocol | v2.2 | Apache-2.0 (reference app); specification repository has no license file | LocalSend protocol specification and interop reference |
| wireweave | 0.3.64 | MIT | Web and hidden native Internet-P2P transport (Nostr/WebRTC/NIP-59) |
| nostr-tools | 2.25.2 | MIT | Local Nostr bundle for wireweave (pages/vendor/nostr-tools.js) |
| xstate | 5.33.3 | MIT | Local state-machine bundle for wireweave (pages/vendor/xstate.js) |
| qrcode-generator | 1.4.4 | MIT | Local QR bundle for web and native pairing (pages/vendor/qrcode-generator.js) |
| FinnUI | FinnOS SDK (MIT) | MIT | QML/C++ UI library linked into the GPL finn-share-ui executable |
| Qt 6 / Qt WebEngine | distribution packages | LGPL-3.0 / GPL-3.0 or commercial | Qt runtime and hidden WebEngine transport for finn-share-ui |

## Python-Abhängigkeiten (installierte Umgebung)

| Paket | Version | Lizenz laut Metadaten |
|---|---|---|
| aiohappyeyeballs | 2.7.1 | PSF-2.0 |
| aiohttp | 3.14.5 | Apache-2.0 AND MIT |
| aiosignal | 1.4.0 | Apache 2.0 |
| attrs | 26.1.0 | MIT |
| cffi | 2.1.1 | MIT-0 |
| cryptography | 51.0.1 | Apache-2.0 OR BSD-3-Clause |
| dbus-fast | 5.2.0 | MIT |
| frozenlist | 1.8.0 | Apache-2.0 |
| idna | 3.22 | BSD-3-Clause |
| ifaddr | 0.2.0 | MIT |
| iniconfig | 2.3.1 | MIT |
| multidict | 7.3.0 | Apache-2.0 |
| packaging | 26.4 | Apache-2.0 OR BSD-2-Clause |
| pluggy | 1.7.0 | MIT |
| propcache | 0.5.4 | Apache-2.0 |
| protobuf | 7.37.0 | BSD-3-Clause |
| pycparser | 3.12 | BSD-3-Clause |
| Pygments | 2.21.0 | BSD-2-Clause |
| pytest | 9.2.0 | MIT |
| pytest-asyncio | 1.5.0 | Apache-2.0 |
| segno | 1.6.6 | License :: OSI Approved :: BSD License |
| yarl | 1.25.1 | Apache-2.0 |
| zeroconf | 0.154.1 | LGPL-2.1-or-later |

Maschinenlesbare Fassung: `sbom/finnshare-sbom.json`.
