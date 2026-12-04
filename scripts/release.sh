#!/usr/bin/env bash
# Beacon sürümünü bu Mac'te derler, Developer ID ile imzalar, Apple'a notarize
# ettirir, Sparkle güncelleme listesini yazar ve GitHub sürümünü yayınlar.
#
#   ./scripts/release.sh             # her şey, en sonda onay sorar
#   ./scripts/release.sh --dry-run   # yayınlamadan önceki her adım (etiket/sürüm yok)
#
# Gerekenler (bir kez):
#   - Anahtar Zinciri'nde "Developer ID Application: … (J2Y83JDQS3)" sertifikası
#   - notarytool profili:  xcrun notarytool store-credentials beacon-notary …
#   - Sparkle EdDSA anahtarı Anahtar Zinciri'nde ("beacon" hesabı)
#   - gh ile GitHub'a giriş
# Sürüm notları: release-notes/<sürüm>.md (GitHub) ve .html (güncelleme penceresi).
set -euo pipefail
cd "$(dirname "$0")/.."

TEAM="J2Y83JDQS3"
REPO="DenizGoksu/beacon"
PROFILE="beacon-notary"
DRY_RUN=0
[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=1

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
TAG="v$VERSION"
DMG="build/Beacon-$VERSION.dmg"

step() { printf '\n\033[1m› %s\033[0m\n' "$1"; }
fail() { printf '\033[31m✗ %s\033[0m\n' "$1" >&2; exit 1; }

step "Denetimler ($TAG)"
if [[ $DRY_RUN -eq 0 ]]; then
    [[ -z "$(git status --porcelain)" ]] || fail "Commit'lenmemiş değişiklik var"
    [[ "$(git rev-parse --abbrev-ref HEAD)" == "main" ]] || fail "main dalında değilsin"
    git fetch -q origin
    [[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || fail "main, origin/main ile aynı değil (önce push/pull)"
    ! git rev-parse -q --verify "refs/tags/$TAG" >/dev/null || fail "$TAG etiketi zaten var; Info.plist'te sürümü artır"
    [[ -f "release-notes/$VERSION.md" ]] || fail "release-notes/$VERSION.md yok"
fi
IDENTITY="$(security find-identity -v -p codesigning | awk -v t="($TEAM)" '/Developer ID Application/ && index($0, t) {print $2; exit}')"
[[ -n "$IDENTITY" ]] || fail "Developer ID Application ($TEAM) sertifikası Anahtar Zinciri'nde yok"
xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1 || fail "notarytool profili '$PROFILE' yok ya da geçersiz"
export SPARKLE_BIN="${SPARKLE_BIN:-$PWD/.build/artifacts/sparkle/Sparkle/bin}"
[[ -x "$SPARKLE_BIN/sign_update" ]] || fail "Sparkle araçları yok ($SPARKLE_BIN); önce: swift package resolve"
echo "✓ sertifika, notarytool profili ve Sparkle hazır"

step "Testler"
swift test 2>&1 | grep -E "Executed .* tests" | tail -1
swift test >/dev/null 2>&1 || fail "Testler başarısız"

step "Derleme ve imza"
BEACON_SIGN_IDENTITY="$IDENTITY" ./scripts/make-dmg.sh | tail -2

step "Apple notarization (birkaç dakika sürebilir)"
SUBMIT="$(xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait --output-format json)"
STATUS="$(printf '%s' "$SUBMIT" | /usr/bin/plutil -extract status raw -o - - 2>/dev/null || true)"
ID="$(printf '%s' "$SUBMIT" | /usr/bin/plutil -extract id raw -o - - 2>/dev/null || true)"
if [[ "$STATUS" != "Accepted" ]]; then
    echo "$SUBMIT"
    [[ -n "$ID" ]] && xcrun notarytool log "$ID" --keychain-profile "$PROFILE"
    fail "Notarization: $STATUS"
fi
xcrun stapler staple -q "$DMG"
xcrun stapler validate -q "$DMG"
spctl -a -t open --context context:primary-signature "$DMG" || fail "Gatekeeper DMG'yi kabul etmedi"
# Damga DMG'yi değiştirir: özet ondan sonra hesaplanır.
(cd build && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")
echo "✓ notarize edildi ve damgalandı ($ID)"

step "Güncelleme listesi (appcast)"
./scripts/make-appcast.sh | tail -1

ASSETS=("$DMG" "$DMG.sha256" build/appcast.xml)
for video in build/media/beacon-tr.mp4 build/media/beacon-en.mp4; do
    [[ -f "$video" ]] && ASSETS+=("$video")
done

if [[ $DRY_RUN -eq 1 ]]; then
    step "Deneme bitti; yayınlanacaklar:"
    printf '  %s\n' "${ASSETS[@]}"
    exit 0
fi

step "Yayın"
printf '  %s\n' "${ASSETS[@]}"
read -r -p "$TAG etiketlenip GitHub'da yayınlansın mı? [e/H] " answer
[[ "$answer" == "e" || "$answer" == "E" ]] || fail "Vazgeçildi (hiçbir şey yayınlanmadı)"
git tag -a "$TAG" -m "Beacon $VERSION"
git push -q origin "$TAG"
NOTES="$(cat "release-notes/$VERSION.md")"
NOTES+=$'\n\n'"SHA-256 \`$(cut -d' ' -f1 "$DMG.sha256")\`"
gh release create "$TAG" "${ASSETS[@]}" --repo "$REPO" --title "Beacon $VERSION" --notes "$NOTES"
echo "✓ https://github.com/$REPO/releases/tag/$TAG"
