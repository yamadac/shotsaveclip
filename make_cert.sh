#!/bin/bash
# Creates a self-signed code-signing certificate for ShotSaveClip in the login keychain.
# Run it once. build.sh then signs every build with it, so macOS keeps treating the
# app as the same app and the Screen Recording permission survives rebuilds.
# The certificate is not marked as trusted (no admin password needed): codesign can
# sign with an untrusted certificate.
set -euo pipefail

NAME="ShotSaveClip Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

# An identity is the certificate together with its private key.
if security find-identity -p codesigning "$KEYCHAIN" | grep -qF "\"${NAME}\""; then
  echo "already there: $NAME"
  exit 0
fi
if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "A certificate named \"$NAME\" exists, but its private key is missing, so it cannot sign." >&2
  echo "Delete it in Keychain Access (login keychain), then run this script again." >&2
  exit 1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
PASS="$(uuidgen)"

/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout "$WORK/key.pem" -out "$WORK/cert.pem" -subj "/CN=$NAME" \
  -addext "basicConstraints=critical,CA:false" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
  -out "$WORK/id.p12" -passout "pass:$PASS" -name "$NAME"
security import "$WORK/id.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign
echo "created: $NAME"
