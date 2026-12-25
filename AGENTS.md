# Agent notes for this repository

This file is for coding agents that work on Handshake. It lists the paths, commands and rules that matter before you edit code.

## What Handshake is

Handshake is a GPL-3.0-or-later desktop app and daemon for local file sharing and AirPlay. It supports LocalSend, Quick Share, AirDrop (through Owly) and AirPlay send/receive. The repository also holds an MIT-licensed FinnOS integration tree under `finnos-integration/`. Keep the two license boundaries apart: never move GPL code into `finnos-integration/` and never link GPL code into FinnOS.

## First commands

```bash
git status --short
python3 -m venv .venv
.venv/bin/pip install -e '.[test]'
.venv/bin/python -m pytest -q
```

For a quick runtime check:

```bash
.venv/bin/finnshare info
.venv/bin/finnshare doctor
.venv/bin/finnshared
```

Read `docs/BUILD.md` for native UI and FinnOS test builds.

## Repository map

| Path | Role |
|---|---|
| `src/finnshare/` | Python package: daemon, CLI, backends, config and API |
| `src/finnshare/daemon/` | Unix-socket API, web UI serving, notifications and daemon state |
| `src/finnshare/backends/` | LocalSend, Quick Share, AirDrop and AirPlay adapters |
| `apps/finn-share-ui/` | Native Qt 6 / QML window (`finn-share-ui`) |
| `pages/` | Static Handshake Web PWA and Wireweave transport |
| `tools/` | Build scripts, bridge sources, SBOM generator and helpers |
| `tests/` | Pytest suite; native UI contract tests read source files |
| `finnos-integration/` | MIT-only integration files, patch, unit, desktop entry and installer |
| `docs/` | Build, testing, licensing and protocol notes |

## Test rules

Run the narrowest test file first, then the whole Python suite before you call a change done:

```bash
.venv/bin/python -m pytest -q tests/test_cli.py
.venv/bin/python -m pytest -q
.venv/bin/python -m compileall -q src/finnshare
```

The full suite takes about two minutes on this machine. One timing-based desktop test can fail when the machine is busy; rerun that test alone before treating it as a regression, and say so in your report. Hardware checks stay `NOT RUN` until someone runs them on real devices. Never turn a VM, loopback or mocked result into a hardware claim.

## Native UI

The native window needs the FinnOS FinnSDK, Qt 6, QML and Qt WebEngine/WebChannel:

```bash
cmake -S apps/finn-share-ui -B build/finn-share-ui
cmake --build build/finn-share-ui -j2
```

`finn-share-ui` reads the daemon API from `$XDG_RUNTIME_DIR/finnshare/finnshared.sock`. Its single-instance socket is `$XDG_RUNTIME_DIR/finnshare/ui.sock`. The UI also opens the FinnOS Settings app: the current native Settings takes the page id `handshake` as its first argument, and the older Qt Settings reads `--page finnshare`. Pass both so either version opens the right page.

## Conventions

- Keep prose and comments short and specific. Say what the code does and what was actually tested.
- Do not use the em dash character in new text. Use a comma, colon, period or parentheses.
- Do not add marketing claims, fake measurements or invented hardware support.
- Update the matching document when behavior, license data, test results or integration steps change.
- Keep generated files such as `sbom/finnshare-sbom.json` and `docs/LICENSE-INVENTORY.md` in sync with `tools/generate-sbom.py`.
- Do not copy GPL application code into `finnos-integration/`.

## Before you finish

- Run the relevant tests and name the level you reached (written, parses, runs or tested).
- Check `git diff --check`.
- Report what changed, what was tested and what remains open.
- Do not push to FinnOS `main` from this repository. The FinnOS integration stays in `finnos-integration/` and in the patch file unless the owner asks for a FinnOS change.
