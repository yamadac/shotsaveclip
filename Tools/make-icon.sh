#!/bin/bash
# Regenerates Resources/AppIcon.icns from the LogoMark view in Sources/SettingsView.swift.
# Run it after changing the logo; the .icns file is kept in the repository.
set -euo pipefail

cd "$(dirname "$0")/.."
./build.sh --check >/dev/null
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
ICONSET="$WORK/AppIcon.iconset"
mkdir -p "$ICONSET"

./build/devtool render-icon "$WORK/icon-1024.png"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$WORK/icon-1024.png" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z "$double" "$double" "$WORK/icon-1024.png" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o Resources/AppIcon.icns
echo "wrote Resources/AppIcon.icns"
