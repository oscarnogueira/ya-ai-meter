#!/usr/bin/env bash
set -euo pipefail

# Builds AppIcon.icns from the committed 1024px master PNG.
# Uses sips + iconutil, both always present on macOS — no extra deps in CI.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
MASTER="$REPO_ROOT/Resources/AppIcon-1024.png"
ICNS_OUT="$REPO_ROOT/Resources/AppIcon.icns"
ICONSET="$(mktemp -d)/AppIcon.iconset"

if [[ ! -f "$MASTER" ]]; then
  echo "Missing master icon: $MASTER" >&2
  exit 1
fi

mkdir -p "$ICONSET"

# size:filename pairs required by iconutil
sizes=(
  "16:icon_16x16.png"
  "32:icon_16x16@2x.png"
  "32:icon_32x32.png"
  "64:icon_32x32@2x.png"
  "128:icon_128x128.png"
  "256:icon_128x128@2x.png"
  "256:icon_256x256.png"
  "512:icon_256x256@2x.png"
  "512:icon_512x512.png"
  "1024:icon_512x512@2x.png"
)

for pair in "${sizes[@]}"; do
  px="${pair%%:*}"
  name="${pair##*:}"
  sips -z "$px" "$px" "$MASTER" --out "$ICONSET/$name" >/dev/null
done

iconutil -c icns "$ICONSET" -o "$ICNS_OUT"
rm -rf "$(dirname "$ICONSET")"
echo "Wrote $ICNS_OUT"
