#!/bin/bash
# Builds ClaudeTokenCounter, assembles a .app bundle, ad-hoc signs it, and
# packages it into a compressed .dmg with an /Applications drop target.
set -euo pipefail

cd "$(dirname "$0")/.."
APP="ClaudeTokenCounter"
PRETTY="Claude Token Counter"
RELEASE=".build/release"

echo "==> Building release (arm64)…"
swift build -c release

APPDIR="dist/$PRETTY.app"
echo "==> Assembling $APPDIR…"
rm -rf dist
mkdir -p "$APPDIR/Contents/MacOS" "$APPDIR/Contents/Resources"
cp "$RELEASE/$APP" "$APPDIR/Contents/MacOS/$APP"
cp scripts/Info.plist "$APPDIR/Contents/Info.plist"
if [ -f scripts/AppIcon.icns ]; then
    cp scripts/AppIcon.icns "$APPDIR/Contents/Resources/AppIcon.icns"
fi

echo "==> Ad-hoc code signing…"
codesign --force --deep --options runtime --sign - "$APPDIR"
codesign --verify --verbose "$APPDIR" || true

echo "==> Creating DMG…"
STAGE="dist/dmg-stage"
mkdir -p "$STAGE"
cp -R "$APPDIR" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create \
    -volname "$PRETTY" \
    -srcfolder "$STAGE" \
    -ov -format UDZO \
    "dist/$APP.dmg" >/dev/null
rm -rf "$STAGE"

echo "==> Done."
echo "    App:  $APPDIR"
echo "    DMG:  dist/$APP.dmg"
