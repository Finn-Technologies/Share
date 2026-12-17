#!/bin/bash
# Build a pinned Owly v0.5.0 package for FinnShare's AirDrop backend without
# touching Wi-Fi or installing anything. Fedora/RHEL builds an .rpm,
# Debian/Ubuntu a .deb. Needs Rust >= 1.88 and rpm-build or dpkg-dev.
# Usage: tools/build-owly.sh [WORKDIR]
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${1:-$HOME/finnshare-research/owly-package}
OWLY_TAG=v0.5.0
OWLY_REV=9d4b0fe23ba0625922eb500115093a0d738da749
SRC=$WORK/owly
mkdir -p "$WORK/out" "$ROOT/build/airdrop"

if [ ! -d "$SRC/.git" ]; then
  git clone -q https://github.com/t4t5/owly.git "$SRC"
fi
if ! git -C "$SRC" diff --quiet || ! git -C "$SRC" diff --cached --quiet; then
  echo "Local edits in $SRC; use another WORKDIR" >&2
  exit 1
fi
git -C "$SRC" -c advice.detachedHead=false fetch -q --tags origin
git -C "$SRC" -c advice.detachedHead=false checkout -q "$OWLY_REV"
ACTUAL=$(git -C "$SRC" rev-parse HEAD)
if [ "$ACTUAL" != "$OWLY_REV" ]; then
  echo "Owly checkout mismatch: $ACTUAL != $OWLY_REV" >&2
  exit 1
fi
echo "Owly $OWLY_TAG pinned at $OWLY_REV"

FORMAT=rpm
if command -v dpkg-deb >/dev/null 2>&1 && command -v dpkg >/dev/null 2>&1; then
  if [ -r /etc/debian_version ]; then FORMAT=deb; fi
fi
if [ "$FORMAT" = rpm ] && ! command -v rpmbuild >/dev/null 2>&1; then
  echo "rpm-build missing (sudo dnf install rpm-build), or build on Debian/Ubuntu" >&2
  exit 1
fi
if [ "$FORMAT" = deb ] && ! command -v dpkg-deb >/dev/null 2>&1; then
  echo "dpkg-dev missing" >&2
  exit 1
fi

(cd "$SRC" && OUT="$WORK/out" packaging/package.sh "$FORMAT")
cp "$WORK/out"/owly*."$FORMAT" "$ROOT/build/airdrop/" 2>/dev/null || \
  cp "$WORK/out"/*."$FORMAT" "$ROOT/build/airdrop/"
cd "$ROOT/build/airdrop"
sha256sum ./*."$FORMAT" > SHA256SUMS
printf 'owly %s\ncommit %s\nbuilt without root; not installed\n' \
  "$OWLY_TAG" "$OWLY_REV" > build-info.txt
echo "Package ready in $ROOT/build/airdrop (not installed)."
echo "Install with: sudo dnf install ./build/airdrop/owly-*.rpm  (or sudo apt install ./build/airdrop/owly_*_amd64.deb)"
