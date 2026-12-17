#!/bin/sh
# Install the MIT FinnOS integration files for the current user (no root).
# FinnShare itself (GPL-3.0-or-later) is a separate package and must provide
# /usr/bin/finnshared, /usr/bin/finnshare, /usr/bin/finnshare-desktop and the
# native UI /usr/bin/finn-share-ui.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
DATA=${XDG_DATA_HOME:-$HOME/.local/share}
CONFIG=${XDG_CONFIG_HOME:-$HOME/.config}

if ! command -v finnshared >/dev/null 2>&1; then
  echo "note: finnshared not found yet; install the FinnShare package first." >&2
fi

install -d "$DATA/applications" "$DATA/icons/hicolor/scalable/apps" \
  "$CONFIG/systemd/user" "$CONFIG/finnshare" \
  "$DATA/finnshare" "$HOME/.local/state/finnshare" "$HOME/Downloads"
install -m 644 "$ROOT/files/usr/share/applications/org.finnos.FinnShare.desktop" \
  "$DATA/applications/org.finnos.FinnShare.desktop"
install -m 644 "$ROOT/files/usr/lib/systemd/user/finnshared.service" \
  "$CONFIG/systemd/user/finnshared.service"
install -m 644 "$ROOT/files/usr/share/icons/hicolor/scalable/apps/org.finnos.FinnShare.svg" \
  "$DATA/icons/hicolor/scalable/apps/org.finnos.FinnShare.svg"
install -m 644 "$ROOT/files/usr/share/icons/hicolor/scalable/apps/org.finnos.FinnShare-symbolic.svg" \
  "$DATA/icons/hicolor/scalable/apps/org.finnos.FinnShare-symbolic.svg"
command -v update-desktop-database >/dev/null 2>&1 && \
  update-desktop-database "$DATA/applications" >/dev/null 2>&1 || true
echo "Installed FinnShare integration for user $USER."
echo "Enable the service with: systemctl --user daemon-reload && systemctl --user enable --now finnshared"
