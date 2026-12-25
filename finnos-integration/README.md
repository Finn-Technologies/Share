# Handshake FinnOS integration (MIT)

This directory contains the MIT-licensed integration files for a FinnOS test
checkout. It is staged temporarily in the Share repository for pre-production
testing, with a review target of 2026-12-24. It is not part of the official
FinnOS release yet.

The GPL-3.0-or-later Handshake application lives in the parent repository.
These files stay MIT and contain no GPL code. They cover:

- `patches/finnshare-finnos-handshake.patch`: source changes for a FinnOS test
  checkout based on commit `8a72b4cc`: Settings page and controller, Quick
  Settings actions, Finn Files action, MIT bridge, icon, translations, tests
  and the QML style environment fix
- `files/usr/share/applications/org.finnos.FinnShare.desktop`: hidden
  activation entry (`NoDisplay=true`, `Exec=/usr/bin/finn-share-ui --share %F`)
- `files/usr/share/icons/hicolor/scalable/apps/org.finnos.FinnShare.svg` and
  `org.finnos.FinnShare-symbolic.svg`
- `files/usr/lib/systemd/user/finnshared.service`: hardened user unit for the
  separately installed GPL daemon
- `scripts/install-user.sh`: per-user install, no root
- `docs/licensing.md`: GPL/MIT boundary

## Apply to a FinnOS test checkout

The GPL application must be installed separately (see the parent `README.md`
and `docs/FINNOS-TESTING.md`). For the FinnOS test build:

```bash
git clone https://github.com/Finn-Technologies/FinnOS.git finnos-test
cd finnos-test
git checkout -b finnshare-test 8a72b4cc5aa8cbd482bcbaa09b76c9c6bfe954f3
git apply /path/to/Share/finnos-integration/patches/finnshare-finnos-handshake.patch
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build -j"$(nproc)"
sudo cmake --install build
```

Then install the user integration files from this directory:

```bash
cd /path/to/Share/finnos-integration
./scripts/install-user.sh
systemctl --user daemon-reload
systemctl --user enable --now finnshared
```

`install-user.sh` expects `finnshared` in `PATH`. If the test install uses a
different prefix, adjust the test desktop entry and user unit before enabling
them. Restart the shell or log out and back in so Quick Settings loads the
updated QML.

See `../docs/FINNOS-TESTING.md` for the checks, troubleshooting and cleanup
steps. Do not claim hardware compatibility from a VM run.

## License

MIT. See `LICENSE` and `docs/licensing.md`. AirDrop and AirPlay are trademarks
of Apple Inc.; Quick Share is a trademark of Google LLC and Samsung
Electronics.
