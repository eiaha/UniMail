#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="UniMail"
MCP_NAME="unimail-mcp"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"

EXTRA_FLAGS=()
if [[ "${1:-}" == "--disable-sandbox" ]]; then
    EXTRA_FLAGS+=(--disable-sandbox)
fi

echo "==> Building ${APP_NAME} & ${MCP_NAME} (release)..."
cd "$ROOT_DIR"
swift build "${EXTRA_FLAGS[@]}" -c release

BIN_DIR="$(swift build "${EXTRA_FLAGS[@]}" -c release --show-bin-path)"
APP_BIN="${BIN_DIR}/${APP_NAME}"
MCP_BIN="${BIN_DIR}/${MCP_NAME}"

if [[ ! -f "$APP_BIN" ]]; then
    echo "Error: App binary not found at $APP_BIN" >&2
    exit 1
fi
if [[ ! -f "$MCP_BIN" ]]; then
    echo "Error: MCP binary not found at $MCP_BIN" >&2
    exit 1
fi

echo "==> Generating crisp balanced 7-color vector AppIcon.icns..."
ICONSET_DIR="$DIST_DIR/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
swift "$ROOT_DIR/scripts/generate-icon.swift" \
    "$ROOT_DIR/Assets/UniMailIconSource.png" \
    "$ICONSET_DIR" \
    "$DIST_DIR/logo-preview.png"

echo "==> Assembling macOS App Bundle at ${APP_BUNDLE}..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

iconutil -c icns "$ICONSET_DIR" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp "$DIST_DIR/logo-preview.png" "$APP_BUNDLE/Contents/Resources/AppIconPreview.png"
rm -rf "$ICONSET_DIR"

cp "$APP_BIN" "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"
cp "$MCP_BIN" "$APP_BUNDLE/Contents/MacOS/${MCP_NAME}"
chmod +x "$APP_BUNDLE/Contents/MacOS/${APP_NAME}" "$APP_BUNDLE/Contents/MacOS/${MCP_NAME}"

cat > "$APP_BUNDLE/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>zh-Hans</string>
        <string>ja</string>
    </array>
    <key>CFBundleDisplayName</key>
    <string>UniMail</string>
    <key>CFBundleExecutable</key>
    <string>UniMail</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.unimail.macos</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>UniMail</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>3.8.3</string>
    <key>CFBundleVersion</key>
    <string>36</string>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Email Message</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>com.apple.mail.email</string>
            </array>
            <key>CFBundleTypeExtensions</key>
            <array>
                <string>eml</string>
            </array>
        </dict>
    </array>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>Email Address URL</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>mailto</string>
            </array>
        </dict>
    </array>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

# Ad-hoc codesign & touch bundle so Finder/Dock refreshes the icon cleanly
codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true
touch "$APP_BUNDLE"

echo "==> Done! Launch app with:"
echo "    open \"$APP_BUNDLE\""
echo "==> MCP server bundled at:"
echo "    $APP_BUNDLE/Contents/MacOS/${MCP_NAME}"
