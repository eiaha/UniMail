#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist/windows-amd64"
VERSION="3.5.0"

echo "==> [1/4] Building React + TypeScript frontend..."
cd "$ROOT_DIR/frontend"
pnpm run build

echo "==> [2/4] Running Go core unit tests..."
cd "$ROOT_DIR"
go test -v ./internal/...

echo "==> [3/4] Cross-compiling Windows amd64 binaries (UniMail.exe + unimail-mcp.exe)..."
rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR"

# Prefer Wails CLI (embeds Windows icon.ico + manifest + WebView2Loader); fallback to pure go build
if command -v wails >/dev/null 2>&1 || [ -x "$HOME/go/bin/wails" ]; then
  WAILS_BIN="$(command -v wails 2>/dev/null || echo "$HOME/go/bin/wails")"
  "$WAILS_BIN" build -platform windows/amd64 -s
  cp "$ROOT_DIR/build/bin/UniMail.exe" "$DIST_DIR/UniMail.exe"
else
  CGO_ENABLED=0 GOOS=windows GOARCH=amd64 go build \
    -tags "desktop,production" \
    -ldflags "-s -w -H=windowsgui" \
    -o "$DIST_DIR/UniMail.exe" \
    .
fi

CGO_ENABLED=0 GOOS=windows GOARCH=amd64 go build \
  -ldflags "-s -w" \
  -o "$DIST_DIR/unimail-mcp.exe" \
  ./cmd/unimail-mcp

echo "==> [4/5] Packaging portable ZIP archive..."
cd "$ROOT_DIR/dist"
ZIP_NAME="UniMail-${VERSION}-windows-x64.zip"
rm -f "$ZIP_NAME"
zip -r -q "$ZIP_NAME" "windows-amd64"

echo "==> [5/5] Building Windows NSIS graphical Setup.exe installer..."
if command -v makensis >/dev/null 2>&1; then
  (cd "$ROOT_DIR/build/windows/installer" && makensis -V2 unimail.nsi)
fi

echo ""
echo "Build complete!"
ls -lh "$DIST_DIR/UniMail.exe" "$DIST_DIR/unimail-mcp.exe" "$ROOT_DIR/dist/$ZIP_NAME" "$ROOT_DIR/dist/UniMail-${VERSION}-Setup.exe" 2>/dev/null || true
shasum -a 256 "$ROOT_DIR/dist/$ZIP_NAME" "$ROOT_DIR/dist/UniMail-${VERSION}-Setup.exe" 2>/dev/null || true
