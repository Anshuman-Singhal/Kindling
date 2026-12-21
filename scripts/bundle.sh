#!/usr/bin/env bash
# Builds Kindling.app (with its icon) and packs it as dist/Kindling.zip and dist/Kindling.dmg.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)/Kindling"

APP="dist/Kindling.app"
rm -rf "dist"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Kindling"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# App icon from Design/AppIcon.png.
ICONSET="dist/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s Design/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) Design/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"

# Ad-hoc signature, with a designated requirement that names the app by its
# identifier only. macOS remembers Accessibility and microphone permissions by
# this requirement, so every new version counts as the same app and keeps them,
# instead of asking again after each update (a plain ad-hoc signature ties the
# permission to one exact build).
codesign --force --sign - --timestamp=none \
  -r='designated => identifier "app.kindling.dictation"' "$APP"
codesign --verify --verbose "$APP"
codesign -d -r- "$APP" 2>&1 | grep -q 'designated => identifier "app.kindling.dictation"' \
  || { echo "designated requirement missing" >&2; exit 1; }

ditto -c -k --keepParent "$APP" dist/Kindling.zip

# Installer disk image: Kindling and an Applications shortcut side by side.
STAGE="dist/dmg"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
swift scripts/dmg-background.swift Design/AppIcon.png dist/dmg-background.png
if command -v create-dmg >/dev/null && create-dmg \
    --volname "Kindling" --volicon "$APP/Contents/Resources/AppIcon.icns" \
    --background dist/dmg-background.png \
    --window-pos 200 120 --window-size 660 420 --icon-size 112 \
    --icon "Kindling.app" 170 210 --hide-extension "Kindling.app" \
    --app-drop-link 490 210 --no-internet-enable \
    dist/Kindling.dmg "$STAGE"; then
  echo "made a styled disk image"
else
  echo "create-dmg unavailable; making a plain disk image"
  rm -f dist/Kindling.dmg
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "Kindling" -srcfolder "$STAGE" -ov -format UDZO dist/Kindling.dmg
fi
rm -rf "$STAGE"
du -sh "$APP" dist/Kindling.zip dist/Kindling.dmg
