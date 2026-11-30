#!/usr/bin/env bash
# Sparkle'ın okuduğu güncelleme listesini (appcast.xml) yazar ve DMG'yi imzalar.
# Kullanım: ./scripts/make-appcast.sh   (önce scripts/make-dmg.sh çalıştırılır)
#
# Liste yalnızca en son sürümü içerir ve GitHub sürümüne dosya olarak eklenir;
# uygulama onu her zaman .../releases/latest/download/appcast.xml adresinden okur.
#
# Gerekenler:
#   SPARKLE_BIN          Sparkle dağıtımındaki bin/ klasörü (sign_update burada)
#   SPARKLE_PRIVATE_KEY  (GitHub'da) gizli imza anahtarı. Verilmezse anahtar
#                        Anahtar Zinciri'nden okunur ("beacon" hesabı).
# Sürüm notları: release-notes/<sürüm>.html varsa güncelleme penceresinde gösterilir.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/build"
PLIST="$ROOT/Resources/Info.plist"
REPO="DenizGoksu/beacon"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$PLIST")"
BUILD_NUMBER="$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$PLIST")"
MIN_SYSTEM="$(/usr/libexec/PlistBuddy -c 'Print LSMinimumSystemVersion' "$PLIST")"
DMG="$BUILD/Beacon-$VERSION.dmg"
[[ -f "$DMG" ]] || { echo "✗ $DMG yok; önce scripts/make-dmg.sh" >&2; exit 1; }
[[ -x "${SPARKLE_BIN:-}/sign_update" ]] || { echo "✗ SPARKLE_BIN içinde sign_update yok" >&2; exit 1; }

echo "→ DMG imzalanıyor (Sparkle)…"
if [[ -n "${SPARKLE_PRIVATE_KEY:-}" ]]; then
    SIGNATURE="$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$SPARKLE_BIN/sign_update" --ed-key-file - "$DMG")"
else
    SIGNATURE="$("$SPARKLE_BIN/sign_update" --account beacon "$DMG")"
fi
# Çıktı biçimi: sparkle:edSignature="…" length="…"
[[ "$SIGNATURE" =~ ^sparkle:edSignature=\"[A-Za-z0-9+/=]+\"\ length=\"[0-9]+\"$ ]] || {
    echo "✗ Beklenmeyen imza çıktısı" >&2; exit 1; }

NOTES="<p>Beacon $VERSION</p>"
[[ -f "$ROOT/release-notes/$VERSION.html" ]] && NOTES="$(cat "$ROOT/release-notes/$VERSION.html")"

cat > "$BUILD/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Beacon</title>
    <item>
      <title>Beacon $VERSION</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$BUILD_NUMBER</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$MIN_SYSTEM</sparkle:minimumSystemVersion>
      <description><![CDATA[$NOTES]]></description>
      <enclosure url="https://github.com/$REPO/releases/download/v$VERSION/Beacon-$VERSION.dmg"
                 type="application/octet-stream" $SIGNATURE />
    </item>
  </channel>
</rss>
XML
xmllint --noout "$BUILD/appcast.xml"
echo "✓ $BUILD/appcast.xml"
