#!/usr/bin/env bash
# Signs Kindling.app.
#
# With your own signing certificate (KINDLING_SIGNING_P12 = the .p12 file in
# base64, KINDLING_SIGNING_PASSWORD = its password, both GitHub secrets), every
# build is signed by the same key. macOS then knows each new version is the same
# app from the same author, so it keeps keyboard and microphone permissions
# across updates, and no other app can claim them.
#
# Without one, it falls back to an ad-hoc signature that names the app by its
# identifier, which also keeps permissions across updates, but less strictly.
set -euo pipefail
APP="$1"
ID="app.kindling.dictation"

if [ -n "${KINDLING_SIGNING_P12:-}" ]; then
  WORK="$(mktemp -d)"
  KC="${WORK}/kindling.keychain-db"
  KCPASS="$(openssl rand -hex 12)"
  trap 'security delete-keychain "${KC}" >/dev/null 2>&1 || true; rm -rf "${WORK}"' EXIT

  # Pasted secrets can pick up a stray line break or space; neither belongs in them.
  printf '%s' "${KINDLING_SIGNING_P12}" | tr -d ' \r\n\t' | base64 --decode > "${WORK}/cert.p12"
  P12_PASS="$(printf '%s' "${KINDLING_SIGNING_PASSWORD:-}" | tr -d ' \r\n\t')"
  security create-keychain -p "${KCPASS}" "${KC}"
  security set-keychain-settings "${KC}"
  security unlock-keychain -p "${KCPASS}" "${KC}"
  security import "${WORK}/cert.p12" -k "${KC}" -P "${P12_PASS}" -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "${KCPASS}" "${KC}" >/dev/null
  security list-keychains -d user -s "${KC}" $(security list-keychains -d user | tr -d '"')

  # The certificate's SHA-1 names the signing identity, and pins it in the requirement.
  CERT_SHA1="$(security find-certificate -c "Kindling Code Signing" -Z "${KC}" | awk '/SHA-1/ {print $3; exit}')"
  if [ -z "${CERT_SHA1}" ]; then echo "Signing certificate not found in the .p12" >&2; exit 1; fi

  codesign --force --sign "${CERT_SHA1}" --keychain "${KC}" --timestamp=none \
    -r="designated => identifier \"${ID}\" and certificate leaf = H\"${CERT_SHA1}\"" "${APP}"
  echo "Signed with the Kindling certificate (${CERT_SHA1})"
else
  codesign --force --sign - --timestamp=none -r="designated => identifier \"${ID}\"" "${APP}"
  echo "Signed ad-hoc (no signing certificate set)"
fi

codesign --verify --verbose "${APP}"
codesign -d -r- "${APP}" 2>&1 | grep -q "designated => identifier \"${ID}\"" \
  || { echo "designated requirement missing" >&2; exit 1; }
