#!/usr/bin/env bash
# Builds Kindling.app from the Swift package and zips it into dist/.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)/Kindling"

APP="dist/Kindling.app"
rm -rf "dist"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Kindling"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Ad-hoc signature so macOS can remember the mic and Accessibility permissions.
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --verbose "$APP"

ditto -c -k --keepParent "$APP" dist/Kindling.zip
du -sh "$APP" dist/Kindling.zip
