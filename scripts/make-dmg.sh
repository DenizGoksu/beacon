#!/usr/bin/env bash
# build/Beacon-<sürüm>.dmg ve SHA-256 özetini üretir.
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build.sh
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
DMG="build/Beacon-$VERSION.dmg"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

ditto build/Beacon.app "$STAGE/Beacon.app"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Beacon $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
if [ -n "${BEACON_SIGN_IDENTITY:-}" ]; then
    codesign --force --timestamp --sign "$BEACON_SIGN_IDENTITY" "$DMG"
fi
(cd build && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")
echo "✓ $DMG"
cat "$DMG.sha256"
