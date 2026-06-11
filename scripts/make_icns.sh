#!/bin/bash
# Renders the app icon and builds scripts/AppIcon.icns.
set -euo pipefail
cd "$(dirname "$0")"

MASTER="icon_1024.png"
echo "==> Rendering master icon…"
swift render_icon.swift "$MASTER"

ICONSET="AppIcon.iconset"
rm -rf "$ICONSET"; mkdir "$ICONSET"

# size:filename pairs required by iconutil
declare -a sizes=(
  "16:icon_16x16.png"      "32:icon_16x16@2x.png"
  "32:icon_32x32.png"      "64:icon_32x32@2x.png"
  "128:icon_128x128.png"   "256:icon_128x128@2x.png"
  "256:icon_256x256.png"   "512:icon_256x256@2x.png"
  "512:icon_512x512.png"   "1024:icon_512x512@2x.png"
)
echo "==> Generating sizes…"
for pair in "${sizes[@]}"; do
  sz="${pair%%:*}"; name="${pair##*:}"
  sips -z "$sz" "$sz" "$MASTER" --out "$ICONSET/$name" >/dev/null
done

echo "==> Building AppIcon.icns…"
iconutil -c icns "$ICONSET" -o AppIcon.icns
rm -rf "$ICONSET" "$MASTER"
echo "==> Done: scripts/AppIcon.icns"
