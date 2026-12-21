#!/usr/bin/env bash
# Installs (or updates) Kindling into /Applications and opens it.
#
#   curl -fsSL https://raw.githubusercontent.com/Anshuman-Singhal/kindling/main/install.sh | bash
#
# It downloads the latest release with curl, which (unlike a browser) doesn't
# mark the file as "downloaded from the internet", so macOS doesn't stop it on
# first open. Read this script before running it; it only touches
# /Applications/Kindling.app and a temporary folder.
set -euo pipefail

URL="${KINDLING_ZIP_URL:-https://github.com/Anshuman-Singhal/kindling/releases/latest/download/Kindling.zip}"
DEST="${KINDLING_DEST:-/Applications}"

if [ "$(uname -s)" != "Darwin" ] || [ "$(uname -m)" != "arm64" ]; then
  echo "Kindling needs a Mac with Apple silicon (M1 or newer)." >&2
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

echo "Downloading Kindling (about 12 MB)..."
curl -fL --progress-bar --retry 3 --connect-timeout 15 --speed-limit 1000 --speed-time 30 "${URL}" -o "${TMP}/Kindling.zip"
ditto -x -k "${TMP}/Kindling.zip" "${TMP}/unpacked"
if [ ! -d "${TMP}/unpacked/Kindling.app" ]; then
  echo "The download didn't contain Kindling.app." >&2
  exit 1
fi

# Quit a running copy before replacing it.
if pgrep -x Kindling >/dev/null 2>&1; then
  echo "Closing the running Kindling..."
  osascript -e 'quit app "Kindling"' >/dev/null 2>&1 || pkill -x Kindling || true
  sleep 1
fi

echo "Installing to ${DEST}..."
mkdir -p "${DEST}"
rm -rf "${DEST}/Kindling.app"
ditto "${TMP}/unpacked/Kindling.app" "${DEST}/Kindling.app"
xattr -dr com.apple.quarantine "${DEST}/Kindling.app" 2>/dev/null || true
# Let Launch Services and Spotlight know about it, so Cmd-Space finds Kindling.
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
[ -x "${LSREGISTER}" ] && "${LSREGISTER}" -f "${DEST}/Kindling.app" >/dev/null 2>&1 || true
mdimport "${DEST}/Kindling.app" >/dev/null 2>&1 || true

echo "Done. Look for the little flame in your menu bar."
if [ -z "${KINDLING_NO_OPEN:-}" ]; then
  open "${DEST}/Kindling.app"
fi
