# Contributing to Handshake

Bug reports, device reports and pull requests are welcome.

## Reporting a bug or a device result

Open an issue at <https://github.com/Finn-Technologies/Share/issues> and include:

- your OS and how you installed Handshake (checkout, package or binary)
- the other device: model, OS version and app (Quick Share, LocalSend, AirDrop, browser or AirPlay)
- what you did, what you expected and what happened
- relevant logs: `finnshare -v ...` on Linux, or `%LOCALAPPDATA%\finnshare\finnshare.log` on Windows

Device reports are useful because the main development does not have every phone or Wi-Fi card. Say whether a result comes from a physical device, a VM or a unit test.

## Development setup

```bash
python3 -m venv .venv
.venv/bin/pip install -e '.[test]'
.venv/bin/pytest -q
```

The Python suite runs on Linux and Windows in CI. Tests that need real hardware or Linux-only parts (AirDrop radio, BlueZ, GTK, a display) are skipped on other systems.

The native window needs the FinnOS FinnSDK and Qt 6 WebEngine/WebChannel:

```bash
cmake -S apps/finn-share-ui -B build/finn-share-ui
cmake --build build/finn-share-ui -j2
```

Before opening a pull request, run the checks that match your change:

```bash
.venv/bin/python -m compileall -q src/finnshare
.venv/bin/pytest -q
git diff --check
```

The full build guide is in [docs/BUILD.md](docs/BUILD.md).

## Documentation and language

Write user-facing text and documentation in English. Keep it direct: say what the code does, what was tested and what is still open. Do not claim hardware support from a VM, mock or loopback test. Update the matching file in `docs/` when behavior, licenses, test results or the integration layout changes.

Architecture notes live in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), protocol notes in [docs/RESEARCH.md](docs/RESEARCH.md) and the FinnOS setup in [docs/FINNOS-TESTING.md](docs/FINNOS-TESTING.md).

## Pull requests

- Keep one pull request to one topic.
- Add or update tests for behavior changes.
- Match the surrounding code: plain names, short comments that explain why.
- Describe what you tested and on which devices. Say when a result is only from simulation or a VM.
- Avoid generated filler and comments that restate the code.
- MIT FinnOS integration files belong in `finnos-integration/` and keep the MIT license notice there. Do not copy GPL application code into that directory and do not link GPL code into FinnOS.

By contributing you agree that your work is licensed under [GPL-3.0-or-later](LICENSE), like the rest of Handshake.
