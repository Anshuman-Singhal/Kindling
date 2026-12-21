#!/usr/bin/env bash
# Makes your own Kindling signing certificate, once, on your Mac.
#
#   curl -fsSL https://raw.githubusercontent.com/Anshuman-Singhal/kindling/main/scripts/make-signing-key.sh | bash
#
# It creates a private key and a self-signed "Kindling Code Signing" certificate
# in ~/Kindling Signing, packs them into kindling.p12 with a random password,
# and copies the .p12 (as text) to your clipboard for the GitHub secret.
# Nothing is sent anywhere. Keep that folder private: it is your signing key.
set -euo pipefail

DIR="${KINDLING_SIGNING_DIR:-${HOME}/Kindling Signing}"
mkdir -p "${DIR}"
cd "${DIR}"

if [ ! -f kindling.p12 ]; then
  cat > cert.cnf <<'CNF'
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = Kindling Code Signing
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout kindling.key -out kindling.crt -config cert.cnf 2>/dev/null
  PASS="$(/usr/bin/openssl rand -hex 16)"
  /usr/bin/openssl pkcs12 -export -inkey kindling.key -in kindling.crt \
    -name "Kindling Code Signing" -out kindling.p12 -passout "pass:${PASS}"
  printf '%s\n' "${PASS}" > password.txt
  chmod 600 kindling.key kindling.p12 password.txt
  echo "Made your signing certificate in: ${DIR}"
else
  echo "You already have a signing certificate in: ${DIR}"
fi

if [ -z "${KINDLING_NO_CLIPBOARD:-}" ]; then
  base64 -i kindling.p12 | tr -d '\n' | pbcopy
  echo
  echo "Step 1 done: the certificate is on your clipboard."
  echo "Paste it as the secret KINDLING_SIGNING_P12 on GitHub."
  echo "Then copy the password with:  pbcopy < \"${DIR}/password.txt\""
  echo "and paste it as the secret KINDLING_SIGNING_PASSWORD."
fi
