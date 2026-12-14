#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR/mobilecore"

mkdir -p ../app/libs

echo "==> Running pure-Go mobilecore tests..."
go test ./...

echo "==> Binding Go mobilecore AAR (arm64 + arm)..."
gomobile bind -target=android/arm64,android/arm -androidapi 26 -o ../app/libs/unimailcore.aar .

ls -lh ../app/libs/unimailcore.aar
