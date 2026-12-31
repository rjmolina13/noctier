#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Noctier Contributors

# Generates a reusable self-signed code-signing certificate ("Noctier Signing")
# exported as a base64 PKCS#12 payload suitable for GitHub Actions secrets:
#   SIGNING_CERT_P12       (base64 output)
#   SIGNING_CERT_PASSWORD  (passphrase you choose)
#
# Reusing this certificate across CI releases keeps Noctier's designated code
# requirement stable so macOS TCC permissions (Accessibility, Screen Recording)
# survive updates without needing a paid Apple Developer account.
set -euo pipefail
umask 077

IDENTITY="${1:-Noctier Signing}"
PASSWORD="${2:-}"
if [[ -z "$PASSWORD" ]]; then
    echo "Usage: $0 [\"Noctier Signing\"] <p12-passphrase>" >&2
    exit 1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

openssl req -x509 -newkey rsa:2048 -keyout "$WORK/key.pem" -out "$WORK/cert.pem" -days 3650 -nodes \
    -subj "/CN=$IDENTITY/O=Noctier" \
    -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=critical,codeSigning" \
    -addext "basicConstraints=critical,CA:false" 2>/dev/null

openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -out "$WORK/noctier-signing.p12" -passout pass:"$PASSWORD" -name "$IDENTITY" \
    -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1

SHA1="$(openssl x509 -in "$WORK/cert.pem" -noout -fingerprint -sha1 | cut -d= -f2 | tr -d ':' | tr '[:upper:]' '[:lower:]')"
echo "✓ Generated self-signed identity '$IDENTITY'"
echo "  Leaf SHA-1: $SHA1"
echo ""
echo "Store these two repository secrets in https://github.com/rjmolina13/noctier/settings/secrets/actions:"
echo "  SIGNING_CERT_PASSWORD = (the passphrase you provided)"
echo "  SIGNING_CERT_P12      = (base64 below)"
echo ""
base64 < "$WORK/noctier-signing.p12" | tr -d '\n'
echo ""
