#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
APP_DEST="dist/Авиапочта.app"
BUILD_DIR="$TMP"
NAME=Konverty
swiftc -swift-version 5 -parse-as-library -O -whole-module-optimization -gnone -target "$(uname -m)-apple-macosx14.0" -module-name Konverty Sources/Konverty/*.swift -o "$TMP/$NAME"
strip -S -x "$TMP/$NAME"
swift scripts/make_icon.swift "$TMP/icon_1024.png" >/dev/null
ICONSET="$TMP/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 64 128 256 512 1024; do
  sips -z $s $s "$TMP/icon_1024.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
done
# @2x варианты
cp "$ICONSET/icon_32x32.png"   "$ICONSET/icon_16x16@2x.png"
cp "$ICONSET/icon_64x64.png"   "$ICONSET/icon_32x32@2x.png"
cp "$ICONSET/icon_256x256.png" "$ICONSET/icon_128x128@2x.png"
cp "$ICONSET/icon_512x512.png" "$ICONSET/icon_256x256@2x.png"
cp "$ICONSET/icon_1024x1024.png" "$ICONSET/icon_512x512@2x.png"
rm -f "$ICONSET/icon_64x64.png" "$ICONSET/icon_1024x1024.png"
iconutil -c icns "$ICONSET" -o "$TMP/AppIcon.icns"

echo "==> Сборка бандла"
test ! -L "$APP_DEST" && test ! -e "$APP_DEST" || exit 1
mkdir -p "$APP_DEST/Contents/MacOS" "$APP_DEST/Contents/Resources"
cp "$BUILD_DIR/$NAME" "$APP_DEST/Contents/MacOS/$NAME"
cp "Resources/Info.plist" "$APP_DEST/Contents/Info.plist"
cp "$TMP/AppIcon.icns" "$APP_DEST/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP_DEST/Contents/PkgInfo"
codesign --force --sign - "$APP_DEST"
codesign --verify --deep --strict "$APP_DEST"
