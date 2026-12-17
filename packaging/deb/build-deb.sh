#!/bin/bash
# Build finnshare_<version>_all.deb (Ubuntu 24.04+, Debian 13+).
# Uses the distribution's Python libraries; only protobuf (pure Python, the
# distributions ship versions too old for the generated code) is bundled.
#
#   packaging/deb/build-deb.sh [OUTDIR]      (default: dist/)

set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
OUT=${1:-$ROOT/dist}
VERSION=$(sed -n 's/^version = "\(.*\)"/\1/p' "$ROOT/pyproject.toml")
ID=org.finnos.FinnShare
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
P=$WORK/finnshare_${VERSION}_all
LIB=$P/usr/lib/finnshare

mkdir -p "$LIB/vendor" "$P/usr/bin" "$P/DEBIAN" "$P/usr/share/applications" \
         "$P/etc/xdg/autostart" "$P/usr/share/icons/hicolor/scalable/apps" \
         "$P/usr/share/icons/hicolor/symbolic/apps" "$P/usr/share/kio/servicemenus" \
         "$P/usr/share/nemo/actions" "$P/usr/lib/systemd/user" "$P/usr/share/doc/finnshare"

# Python package (no tests, no caches) and the bundled pure-Python protobuf.
(cd "$ROOT/src" && find finnshare -name '__pycache__' -prune -o -type f -print \
   | grep -v '\.egg-info' | cpio -pdm --quiet "$LIB")
# Bundled, pure Python (no compiled parts, so one package fits every
# architecture and Python >= 3.11): protobuf, because distributions ship versions
# too old for the generated code; aiohttp and its helpers, because the AirDrop
# side needs aiohttp >= 3.10 (Ubuntu 24.04 has 3.9).
export AIOHTTP_NO_EXTENSIONS=1 MULTIDICT_NO_EXTENSIONS=1 YARL_NO_EXTENSIONS=1 \
       FROZENLIST_NO_EXTENSIONS=1 PROPCACHE_NO_EXTENSIONS=1
python3 -m pip install --quiet --no-deps --no-compile --target "$LIB/vendor" \
        --no-binary aiohttp,multidict,yarl,frozenlist,propcache \
        "aiohttp==${AIOHTTP:-3.14.5}" "multidict==7.1.0" \
        "yarl==1.25.1" "frozenlist==1.8.0" "propcache==0.5.4" "aiosignal==1.4.0" \
        "aiohappyeyeballs==2.7.1"
python3 -m pip download --quiet --no-deps --only-binary=:all: --platform any \
        --dest "$WORK/wheels" "protobuf==${PROTOBUF:-7.36.2}"        # py3-none-any
python3 -m zipfile -e "$WORK"/wheels/protobuf-*-py3-none-any.whl "$LIB/vendor"
if find "$LIB/vendor" -name '*.so' | grep -q .; then
  echo "compiled module in vendor/, the package must stay pure Python" >&2; exit 1
fi
find "$LIB/vendor" \( -name RECORD -o -name INSTALLER -o -name REQUESTED -o -name '__pycache__' \) \
     -prune -exec rm -rf {} +
find "$LIB/vendor" -name 'direct_url.json' -delete

launcher() {  # name module
  cat > "$P/usr/bin/$1" <<PY
#!/usr/bin/python3
import sys
sys.path[:0] = ["/usr/lib/finnshare", "/usr/lib/finnshare/vendor"]
from $2 import main
sys.exit(main())
PY
  chmod 755 "$P/usr/bin/$1"
}
launcher finnshare finnshare.cli
launcher finnshared finnshare.daemon
cat > "$P/usr/bin/finnshare-desktop" <<'SH2'
#!/bin/sh
# GTK app: system Python with gi; it starts /usr/bin/finnshared itself.
exec /usr/bin/python3 /usr/lib/finnshare/finnshare/desktop.py "$@"
SH2
chmod 755 "$P/usr/bin/finnshare-desktop"
install -m 755 "$ROOT/tools/fetch-doubletake.sh" "$P/usr/bin/finnshare-fetch-doubletake"

entry() {  # extra Exec arguments
  cat <<DESKTOP
[Desktop Entry]
Type=Application
Name=FinnShare
GenericName=Nearby sharing
Comment=AirDrop, Quick Share, LocalSend and AirPlay on Linux
Exec=finnshare-desktop $1
Icon=$ID
Terminal=false
Categories=Network;FileTransfer;
Keywords=AirDrop;AirPlay;Quick Share;Nearby;LocalSend;share;send;
StartupNotify=true
StartupWMClass=$ID
DESKTOP
}
{ entry "%F"; echo "MimeType=application/octet-stream;inode/directory;"; } \
  > "$P/usr/share/applications/$ID.desktop"
{ entry "--background"; echo "NoDisplay=true"; echo "X-GNOME-Autostart-enabled=true"; } \
  > "$P/etc/xdg/autostart/$ID.desktop"
install -m 644 "$ROOT/data/icons/finnshare.svg" "$P/usr/share/icons/hicolor/scalable/apps/$ID.svg"
install -m 644 "$ROOT/data/icons/finnshare-symbolic.svg" \
        "$P/usr/share/icons/hicolor/symbolic/apps/$ID-symbolic.svg"
cat > "$P/usr/share/kio/servicemenus/finnshare.desktop" <<EOF
[Desktop Entry]
Type=Service
MimeType=application/octet-stream;inode/directory;
X-KDE-ServiceTypes=KonqPopupMenu/Plugin
Actions=send

[Desktop Action send]
Name=Send with FinnShare
Icon=$ID
Exec=finnshare-desktop %F
EOF
chmod 755 "$P/usr/share/kio/servicemenus/finnshare.desktop"
cat > "$P/usr/share/nemo/actions/finnshare.nemo_action" <<EOF
[Nemo Action]
Name=Send with FinnShare
Comment=Send to a nearby device
Exec=finnshare-desktop %F
Icon-Name=$ID
Selection=notnone
Extensions=any;
EOF
sed 's|^ExecStart=.*|ExecStart=/usr/bin/finnshared|; /^#.*cp \|^#   systemctl\|^# ExecStart assumes/d' \
    "$ROOT/data/systemd/finnshared.service" > "$P/usr/lib/systemd/user/finnshared.service"
cat > "$P/usr/share/doc/finnshare/copyright" <<EOF
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: FinnShare
Source: https://github.com/digitaldanis/multidrop (FinnShare GPL-3.0-or-later fork)

Files: *
License: GPL-3.0-or-later
 See /usr/share/common-licenses/GPL-3.

Files: usr/lib/finnshare/vendor/*
License: BSD-3-Clause and Apache-2.0
 Protocol Buffers (BSD-3-Clause, Google LLC); aiohttp, multidict, yarl,
 frozenlist, propcache, aiosignal, aiohappyeyeballs (Apache-2.0, aio-libs).
 License files are kept in the *.dist-info directories.

Comment: Third-party notices and SBOM are in the FinnShare source tree
 (THIRD_PARTY_NOTICES.md, docs/LICENSE-INVENTORY.md, sbom/finnshare-sbom.json).
EOF

SIZE=$(du -sk "$P" | cut -f1)
cat > "$P/DEBIAN/control" <<EOF
Package: finnshare
Version: $VERSION
Architecture: all
Maintainer: FinnShare Maintainers <finnshare@localhost>
Installed-Size: $SIZE
Section: net
Priority: optional
Homepage: https://github.com/digitaldanis/multidrop
Depends: python3 (>= 3.11), python3-cryptography, python3-zeroconf (>= 0.130),
 python3-dbus-fast, python3-segno, python3-attr, python3-idna,
 python3-typing-extensions, python3-gi, gir1.2-gtk-4.0, gir1.2-adw-1
Recommends: network-manager, pkexec | policykit-1, curl,
 gnome-shell-extension-appindicator | plasma-workspace, pipewire-bin, wireplumber,
 gstreamer1.0-plugins-base, gstreamer1.0-plugins-good, gstreamer1.0-plugins-bad,
 gstreamer1.0-pipewire, gstreamer1.0-tools
Description: AirDrop, Quick Share, LocalSend and AirPlay for Linux
 Share files, your screen and audio with phones, Macs and TVs nearby:
 Quick Share (Android, Samsung), LocalSend, browser download via QR code,
 AirDrop (Owly v0.5.0 on supported Wi-Fi cards), AirPlay screen mirroring
 (doubletake, fetched with finnshare-fetch-doubletake), AirPlay receiving
 (UxPlay/Shairport Sync when installed) and AirPlay audio (PipeWire).
 GTK desktop app with a top bar menu, CLI, browser pairing and background service.
EOF

mkdir -p "$OUT"
find "$P" -type d -exec chmod 755 {} +
dpkg-deb --root-owner-group --build "$P" "$OUT/finnshare_${VERSION}_all.deb" >/dev/null
echo "$OUT/finnshare_${VERSION}_all.deb"
