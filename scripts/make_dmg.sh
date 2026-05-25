#!/bin/bash
# Build YaAIMeter.app (if needed) and package it into a distributable DMG with an
# /Applications drop target. Run scripts/package_app.sh first, or this will do it.
set -euo pipefail

cd "$(dirname "$0")/.."

APP="YaAIMeter.app"
DMG="YaAIMeter.dmg"
VOL="ya-ai-meter"

if [[ ! -d "$APP" ]]; then
    echo "==> $APP not found; building it"
    bash scripts/package_app.sh
fi

echo "==> Staging DMG contents"
STAGING="$(mktemp -d)"
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"

echo "==> Creating $DMG"
rm -f "$DMG"
hdiutil create \
    -volname "$VOL" \
    -srcfolder "$STAGING" \
    -ov -format UDZO \
    "$DMG"

rm -rf "$STAGING"
echo "==> Done: $(pwd)/$DMG"
