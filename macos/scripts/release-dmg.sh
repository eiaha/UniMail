#!/usr/bin/env bash
set -euo pipefail

# UniMail Direct-Distribution Release Builder (Signed & Notarized .dmg + SHA-256)
#
# Usage:
#   1) Local test DMG (ad-hoc signed):
#        ./scripts/release-dmg.sh --disable-sandbox
#
#   2) Full Apple Developer ID Signing + Notarization (for public website launch):
#        DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)" \
#        NOTARY_PROFILE="unimail-notary" \
#        ./scripts/release-dmg.sh
#
#   Tip: Store your Apple notarization credentials once with:
#        xcrun notarytool store-credentials "unimail-notary" \
#          --apple-id "you@example.com" --team-id "TEAMID" --password "app-specific-password"

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/UniMail.app"
ENTITLEMENTS="$ROOT_DIR/scripts/entitlements.plist"

BUILD_FLAG=""
if [[ "${1:-}" == "--disable-sandbox" ]]; then
    BUILD_FLAG="--disable-sandbox"
fi

echo "==> Step 1/4: Building release UniMail.app & unimail-mcp..."
"$ROOT_DIR/scripts/build-app.sh" ${BUILD_FLAG:+"$BUILD_FLAG"}

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_BUNDLE/Contents/Info.plist")"
DMG_NAME="UniMail-${VERSION}.dmg"
DMG_PATH="$DIST_DIR/$DMG_NAME"
STAGE_DIR="$DIST_DIR/dmg-stage"

DEVELOPER_ID="${DEVELOPER_ID:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"

echo "==> Step 2/4: Code signing bundle..."
if [[ -n "$DEVELOPER_ID" ]]; then
    echo "    Signing with Developer ID + Hardened Runtime: $DEVELOPER_ID"
    codesign --force --options runtime --timestamp --entitlements "$ENTITLEMENTS" \
        --sign "$DEVELOPER_ID" "$APP_BUNDLE/Contents/MacOS/unimail-mcp"
    codesign --force --options runtime --timestamp --entitlements "$ENTITLEMENTS" \
        --sign "$DEVELOPER_ID" "$APP_BUNDLE"
    codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
else
    echo "    [Note] DEVELOPER_ID not set — keeping ad-hoc signature (fine for local testing; set DEVELOPER_ID before public launch)."
fi

echo "==> Step 3/4: Packaging distributable DMG at $DMG_PATH..."
rm -rf "$STAGE_DIR" "$DMG_PATH"
mkdir -p "$STAGE_DIR"
cp -R "$APP_BUNDLE" "$STAGE_DIR/"
ln -s /Applications "$STAGE_DIR/Applications"

hdiutil create \
    -volname "UniMail ${VERSION}" \
    -srcfolder "$STAGE_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH" >/dev/null

rm -rf "$STAGE_DIR"

if [[ -n "$DEVELOPER_ID" ]]; then
    codesign --force --timestamp --sign "$DEVELOPER_ID" "$DMG_PATH"
fi

if [[ -n "$DEVELOPER_ID" && -n "$NOTARY_PROFILE" ]]; then
    echo "==> Step 4/4: Submitting DMG to Apple Notarization service..."
    xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG_PATH"
    xcrun stapler validate "$DMG_PATH"
    echo "    ✓ Apple Notarization & Stapling succeeded!"
else
    echo "==> Step 4/4: Skipping Apple Notarization (set DEVELOPER_ID & NOTARY_PROFILE to enable)."
fi

SHA256_FILE="${DMG_PATH}.sha256"
shasum -a 256 "$DMG_PATH" > "$SHA256_FILE"

echo ""
echo "========================================================"
echo "  UniMail v${VERSION} Direct Release Artifact Ready!"
echo "  DMG:    $DMG_PATH"
echo "  SHA256: $(cat "$SHA256_FILE")"
echo "========================================================"
