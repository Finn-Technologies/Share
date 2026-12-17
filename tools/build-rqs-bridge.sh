#!/bin/bash
# Build the optional open-quickshare (rqs_lib) bridge for FinnShare.
# Pinned to open-quickshare v0.21.0 (commit 112495ebb0dc...); no root needed.
# Installs to ~/.local/lib/finnshare/rqs-bridge/finnshare-rqs-bridge.
# The baseline Quick Share backend stays the default; enable with
#   [quickshare]
#   engine = "rqs"   # or "auto"
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
R="${FINNSHARE_RESEARCH:-$HOME/finnshare-research}"
RQS_TAG=v0.21.0
RQS_REV=112495ebb0dc6ff516e21467b2300755dff84780
SRC="$R/open-quickshare"
BRIDGE="$R/finnshare-rqs-bridge"
DEST="${FINNSHARE_RQS_DEST:-$HOME/.local/lib/finnshare/rqs-bridge}"

if [ ! -d "$SRC/.git" ]; then
  git clone -q https://github.com/ignotusbucius/open-quickshare.git "$SRC"
fi
if ! git -C "$SRC" diff --quiet || ! git -C "$SRC" diff --cached --quiet; then
  echo "Local edits in $SRC; use another FINNSHARE_RESEARCH dir" >&2
  exit 1
fi
git -C "$SRC" -c advice.detachedHead=false fetch -q --depth 1 origin "$RQS_TAG" 2>/dev/null || true
git -C "$SRC" -c advice.detachedHead=false checkout -q "$RQS_TAG"
ACTUAL=$(git -C "$SRC" rev-parse HEAD)
if [ "$ACTUAL" != "$RQS_REV" ]; then
  echo "open-quickshare checkout mismatch: $ACTUAL != $RQS_REV" >&2
  exit 1
fi
echo "open-quickshare $RQS_TAG pinned at $RQS_REV"

if ! command -v protoc >/dev/null 2>&1; then
  echo "protoc is required (Fedora: sudo dnf install protobuf-compiler; Debian/Ubuntu: sudo apt install protobuf-compiler)" >&2
  exit 1
fi

mkdir -p "$BRIDGE/src"
cp "$ROOT/tools/rqs-bridge/src/main.rs" "$BRIDGE/src/main.rs"
sed "s#RQS_CORE_LIB#$SRC/core_lib#" "$ROOT/tools/rqs-bridge/Cargo.toml.in" > "$BRIDGE/Cargo.toml"
(cd "$BRIDGE" && CARGO_TARGET_DIR="$R/rqs-bridge-target" cargo build --release)
mkdir -p "$DEST"
install -m 755 "$R/rqs-bridge-target/release/finnshare-rqs-bridge" "$DEST/finnshare-rqs-bridge"
printf '%s\n' "$RQS_TAG" > "$DEST/VERSION"
echo "installed $DEST/finnshare-rqs-bridge"
echo "enable it with [quickshare] engine = \"rqs\" (or \"auto\"); baseline stays the fallback."
