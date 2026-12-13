---
title: "Template: local PKI"
topic: "templates/local-pki/README"
scope: "A disposable root, intermediate and server certificate chain with a CRL, runnable with OpenSSL only"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.openssl.org/master/man1/openssl-ca/
  - https://www.rfc-editor.org/rfc/rfc5280
related:
  - references/linux-infrastructure/pki-tls-lifecycle.md
---

# Local PKI template

A disposable root → intermediate → server hierarchy for testing TLS, mTLS,
revocation and rotation. It uses OpenSSL only and writes everything under
`build/`. It is a test fixture, not a production CA.

## Use

```bash
./issue.sh
```

Observed shape:

```text
build/root.pem                 self-signed root CA
build/intermediate.pem         intermediate CA signed by the root
build/private/root.key         0600
build/private/intermediate.key 0600
build/private/server.key       0600
build/server.pem               CN=localhost, SAN localhost/127.0.0.1
build/ca.crl.pem               CRL signed by the intermediate
build/verify=ok                chain verification result
```

Run a TLS listener:

```bash
openssl s_server -accept 127.0.0.1:8443 \
  -cert build/server.pem -key build/private/server.key \
  -cert_chain build/intermediate.pem -www
```

Verify the chain:

```bash
openssl verify -CAfile build/root.pem -untrusted build/intermediate.pem build/server.pem
```

Test a client that trusts only the root:

```bash
openssl s_client -connect 127.0.0.1:8443 \
  -CAfile build/root.pem -verify_return_error -servername localhost
```

## Revoke a certificate

```bash
cd build
openssl ca -config ../openssl.cnf -revoke server.pem
openssl ca -config ../openssl.cnf -gencrl -out ca.crl.pem
openssl verify -CAfile root.pem -untrusted intermediate.pem \
  -crl_check -CRLfile ca.crl.pem server.pem
```

The last command must fail with `certificate revoked`. A verifier that does not
load the CRL will still accept the certificate; that is expected CRL behavior,
not a bug in the CA.

## Rotate with overlap

Issue a second server certificate with a new key while the old one is still
valid, switch the listener, and keep the old certificate until its expiry. A
production rotation also needs connection draining, multiple replicas and a
rollback path; a single `s_server` restart is not zero downtime.

## Rules

- Never commit `build/` or any private key, even a test key.
- Do not add this CA to a system trust store. Use an explicit `-CAfile`.
- `0600` on keys is necessary, not sufficient: production keys need an owner,
  a passphrase or HSM, rotation and revocation.
- This template has no OCSP, certificate transparency, ACME or CA/Browser Forum
  policy. It is for local verification mechanics only.
- The CA database (`ca/index.txt`, `serial`, `crlnumber`) is state. Deleting it
  breaks revocation and serial continuity.

See `references/linux-infrastructure/pki-tls-lifecycle.md` for the failure cases,
rotation design and production gaps.
