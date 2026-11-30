#!/usr/bin/env bash
# Beacon.app'i derler ve paketler: build/Beacon.app
#
#   ./scripts/build.sh                 # geçici (ad-hoc) imza
#   BEACON_SIGN_IDENTITY="Developer ID Application: …" ./scripts/build.sh
#
# Hem Apple Silicon hem Intel için tek (universal) ikili üretilir.
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="${BEACON_SIGN_IDENTITY:--}"
APP="build/Beacon.app"
CONTENTS="$APP/Contents"
HELPER="$CONTENTS/XPCServices/dev.denizgoksu.Beacon.BrightnessHelper.xpc"

echo "› Derleniyor (release, universal)…"
swift build -c release --arch arm64 --arch x86_64 --product Beacon
swift build -c release --arch arm64 --arch x86_64 --product BeaconBrightnessHelper
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"

echo "› Paketleniyor…"
rm -rf "$APP"
mkdir -p build && touch build/.metadata_never_index   # Spotlight ikinci Beacon göstermesin
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources" "$CONTENTS/Frameworks" "$HELPER/Contents/MacOS"
cp "$BIN/Beacon" "$CONTENTS/MacOS/Beacon"
cp Resources/Info.plist "$CONTENTS/Info.plist"
cp Resources/AppIcon.icns "$CONTENTS/Resources/"
cp -R Resources/tr.lproj Resources/en.lproj "$CONTENTS/Resources/"
cp scripts/beacon-activity "$CONTENTS/Resources/"
ditto .build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework "$CONTENTS/Frameworks/Sparkle.framework"
cp "$BIN/BeaconBrightnessHelper" "$HELPER/Contents/MacOS/"
cp Resources/BrightnessHelper-Info.plist "$HELPER/Contents/Info.plist"

# İçten dışa imzalama. Developer ID ile imzalanınca hardened runtime ve zaman damgası
# eklenir (notarization için gerekli). Geçici imzada hardened runtime açılamaz: kitaplık
# doğrulaması ekipsiz imzalı Sparkle'ı yüklemeyi reddeder.
SIGN=(codesign --force --sign "$IDENTITY")
[ "$IDENTITY" != "-" ] && SIGN+=(--options runtime --timestamp)

echo "› İmzalanıyor ($IDENTITY)…"
SPARKLE="$CONTENTS/Frameworks/Sparkle.framework/Versions/B"
"${SIGN[@]}" --preserve-metadata=entitlements "$SPARKLE/XPCServices/Downloader.xpc"
"${SIGN[@]}" "$SPARKLE/XPCServices/Installer.xpc"
"${SIGN[@]}" "$SPARKLE/Autoupdate"
"${SIGN[@]}" "$SPARKLE/Updater.app"
"${SIGN[@]}" "$CONTENTS/Frameworks/Sparkle.framework"
"${SIGN[@]}" "$HELPER"
"${SIGN[@]}" --entitlements Resources/Beacon.entitlements "$APP"

codesign --verify --deep --strict "$APP"
echo "✓ $APP ($(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$CONTENTS/Info.plist"))"
