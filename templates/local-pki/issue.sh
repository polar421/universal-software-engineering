#!/usr/bin/env bash
# Issue a disposable root -> intermediate -> server chain and a CRL.
# All state is written under build/. No root, network or system trust store.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$DIR/build"
CONF="$DIR/openssl.cnf"

mkdir -p "$WORK"/{ca/newcerts,private,certs,crl}
cd "$WORK"

if [ ! -f ca/index.txt ]; then
  : > ca/index.txt
  printf '1000\n' > ca/serial
  printf '1000\n' > ca/crlnumber
fi

umask 077
if [ ! -f private/root.key ]; then
  openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out private/root.key
fi
if [ ! -f root.pem ]; then
  openssl req -new -x509 -key private/root.key -config "$CONF" \
    -extensions v3_root -days 3650 -subj "/CN=Local Test Root CA" -out root.pem
fi

if [ ! -f private/intermediate.key ]; then
  openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out private/intermediate.key
fi
if [ ! -f intermediate.pem ]; then
  openssl req -new -key private/intermediate.key -config "$CONF" \
    -subj "/CN=Local Test Intermediate CA" -out intermediate.csr
  openssl ca -batch -config "$CONF" -cert root.pem -keyfile private/root.key \
    -extensions v3_intermediate -days 1825 -notext \
    -in intermediate.csr -out intermediate.pem
fi

if [ ! -f private/server.key ]; then
  openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out private/server.key
fi
if [ ! -f server.pem ]; then
  openssl req -new -key private/server.key -config "$CONF" \
    -subj "/CN=localhost" -out server.csr
  openssl ca -batch -config "$CONF" -extensions server_cert -days 365 -notext \
    -in server.csr -out server.pem
fi

openssl ca -gencrl -config "$CONF" -out ca.crl.pem

chmod 600 private/*.key
openssl verify -CAfile root.pem -untrusted intermediate.pem server.pem

echo "root_fingerprint=$(openssl x509 -in root.pem -noout -fingerprint -sha256 | cut -d= -f2)"
echo "intermediate_fingerprint=$(openssl x509 -in intermediate.pem -noout -fingerprint -sha256 | cut -d= -f2)"
echo "server_fingerprint=$(openssl x509 -in server.pem -noout -fingerprint -sha256 | cut -d= -f2)"
echo "server_san=$(openssl x509 -in server.pem -noout -ext subjectAltName | tail -1 | xargs)"
echo "crl_issuer=$(openssl crl -in ca.crl.pem -noout -issuer | cut -d= -f2-)"
echo "verify=ok"
echo "pki=ok chain=root,intermediate,server key_mode=0600"
