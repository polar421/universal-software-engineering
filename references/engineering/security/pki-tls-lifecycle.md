---
title: "Local PKI and TLS lifecycle: CA hierarchy, mTLS, revocation, rotation and release signing"
topic: "engineering/security/pki-tls-lifecycle"
scope: "How to build a disposable root/intermediate PKI, issue SAN-correct leaves, prove seven trust failures, enforce a CRL, rotate with overlap and sign a release, and which production PKI properties remain untested"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.openssl.org/master/man1/openssl-ca/
  - https://docs.python.org/3/library/ssl.html
  - https://www.rfc-editor.org/rfc/rfc5280
  - https://www.rfc-editor.org/rfc/rfc6960
  - https://www.rfc-editor.org/rfc/rfc8555
  - https://cabforum.org/working-groups/server/baseline-requirements/
related:
  - references/engineering/security/advanced-security.md
  - references/platforms/linux/production-release-operations.md
  - references/platforms/linux/production-deployment-infrastructure.md
  - references/platforms/linux/linux-first-linux-filesystem-security.md
  - references/engineering/deployment/secure-updates.md
  - references/platforms/linux/infrastructure-index.md
---

# Local PKI and TLS lifecycle

A certificate is not "working" because a file exists or because a client
connected once. It is working when the chain verifies against the intended
trust anchor, the name matches, the validity window is correct, the key usage
allows the operation, revocation is enforced, and rotation does not create a
window where old and new peers cannot talk.

This page is based on `labs/pki-tls-lifecycle`, which builds a disposable
root → intermediate → leaf hierarchy with OpenSSL, performs real TLS and mutual
TLS handshakes with Python's `ssl` module, and proves seven failure cases plus a
CRL and an overlapping rotation. Every key is generated under `build/` with
mode `0600` and removed by cleanup; the evidence reports fingerprints, serials
and subjects, never private-key bytes.

## Workflow

### 1. Separate the trust anchor from the issuer

A two-level hierarchy is the smallest structure that exercises chain building:

```text
root CA (self-signed, pathlen:1)
   └── intermediate CA (pathlen:0)
          ├── server-1        SAN localhost,127.0.0.1, EKU serverAuth
          ├── server-renewed  overlapping validity
          ├── server-expired  notAfter in the past
          ├── server-future   notBefore in the future
          ├── server-wrong-name  SAN other.test
          ├── server-revoked  listed in the intermediate CRL
          ├── server-wrong-ca signed by an unrelated root
          ├── server-selfsigned
          └── client-1        EKU clientAuth, CN=client-1
```

The server sends its leaf plus the intermediate; the client trusts only the
root. A successful handshake therefore proves chain building, not a single
self-signed certificate. The unrelated root exists only for the wrong-CA
negative and is counted separately (`ca_certs=3`, `ca_chain=2`).

### 2. Set the extensions deliberately

A certificate that verifies for the wrong purpose is a security bug. The lab
asserts, by reading the generated certificates back:

```text
extensions=ok root=pathlen:1 intermediate=pathlen:0 server_eku=serverAuth client_eku=clientAuth san=localhost,127.0.0.1
```

- `basicConstraints`: root `CA:TRUE, pathlen:1`; intermediate `CA:TRUE,
  pathlen:0`; leaves `CA:FALSE`.
- `keyUsage`: CA `keyCertSign,cRLSign`; server `digitalSignature,keyEncipherment`;
  client `digitalSignature`.
- `extendedKeyUsage`: server `serverAuth`; client `clientAuth`.
- `subjectAltName`: DNS `localhost` and IP `127.0.0.1` for the server.
- `authorityKeyIdentifier`/`subjectKeyIdentifier`: present so chain building and
  CRL matching are unambiguous.

A missing SAN is not fixed by a matching CN in modern verifiers. The IP test
connects with `server_hostname="127.0.0.1"` so the IP SAN is checked, not skipped.

### 3. Use the CA database for issuance and revocation

`openssl ca` keeps `index.txt`, `serial`, `crlnumber` and `newcerts/`, which
gives issuance and revocation one serial sequence. `openssl x509 -req` is fine
for a one-off certificate but has no revocation database and no explicit
`-startdate`/`-enddate` history.

```bash
openssl ca -batch -config ca.cnf \
  -in server-1.csr -out server-1.pem \
  -startdate 20260101000000Z -enddate 20270101000000Z \
  -extensions server_cert
openssl ca -config ca.cnf -revoke server-revoked.pem
openssl ca -config ca.cnf -gencrl -out ca.crl.pem
```

`-startdate`/`-enddate` take `YYMMDDHHMMSSZ`; a four-digit year is not the
documented form. The lab formats UTC times with two-digit years and verifies the
result with `openssl x509 -dates`. That is how the expired and not-yet-valid
cases get real windows rather than a mocked clock.

`unique_subject = no` is required when several leaves share an organisation and
differ only by common name.

### 4. Verify with the standard library, not a bespoke checker

The client uses `ssl.create_default_context(cafile=root)`; hostname checking,
chain building and validity checks are Python's. A successful handshake prints:

```text
tls=ok version=TLSv1.3 cipher=TLS_AES_256_GCM_SHA384 peer=server-1 chain=verified
san=ip ok=yes address=127.0.0.1 peer=server-1
mtls=ok client=client-1 server_verified=yes chain=verified
handshakes=3 verified=3 failed=0
```

Mutual TLS requires `verify_mode=CERT_REQUIRED` and a client certificate whose
EKU includes `clientAuth`. The server observes CN `client-1`; a connection
without a client certificate is rejected.

### 5. Prove the negative cases for the right reason

A negative test that fails for the wrong reason is worthless. The lab classifies
the verification error:

| Case | Observed reason |
| --- | --- |
| Self-signed leaf | `untrusted` |
| Leaf signed by an unrelated root | `untrusted` |
| Expired leaf | `expired` |
| Not-yet-valid leaf | `not_yet_valid` |
| SAN `other.test`, connected as `localhost` | `hostname_mismatch` |
| mTLS without a client certificate | `client_cert_missing` |
| Leaf listed in the CRL, CRL loaded | `revoked` |

```text
negatives=7 rejected=7
```

The control case is important:

```text
control=revoked-without-crl accepted=yes note=crl-not-loaded
crl=revocation-enforced tool=openssl-verify
```

The same revoked certificate is accepted when the verifier does not load a CRL.
That is not a bug in the test; it is how CRL-based revocation works. A deployment
that expects revocation to be enforced must distribute the CRL (or use OCSP) and
configure the verifier to check it.

### 6. Rotate with overlap, then switch atomically

A renewal is not a rotation. The lab issues `server-renewed` with a validity
window that overlaps `server-1`, starts a listener that resolves a `current`
symlink, performs 10 handshakes, atomically replaces the symlink to the new
version directory, sends SIGHUP, and performs 10 more:

```text
rotation=ok old_serial=1000 new_serial=1001 overlap_seconds=2595600 overlap=yes
reloads=1 connections_before=10 connections_after=10 retry_attempts=1 failures=0
old_still_valid=yes new_accepted=yes downtime=0 atomic_replace=ok
atomic_reads=100 atomic_failures=0 key_mode=0600
```

`overlap=yes` means both certificates are valid at the switch instant. `downtime=0`
counts failed handshakes in this one in-process listener, not a load balancer.
The symlink replacement is atomic, so a reader cannot pair a new certificate with
an old key; 100 concurrent reads saw no partial state.

In a real deployment, rotation also needs connection draining, multiple
replicas, health checks, a rollback path and monitoring of handshake failures.
None of that is in this lab.

### 7. Sign a release, then verify before installing

The release model is intentionally small:

```text
artifact=lifecycle-2.0.0.tar.gz sha256=fbe9506e... size=126 reproducible=yes
manifest=valid fields=7 canonical=stable
signature=manifest verified=yes
signature=artifact verified=yes
install=verified destination=build/installed/lifecycle-2.0.0.tar.gz
tamper=artifact rejected reason=artifact_signature
tamper=manifest rejected reason=manifest_signature
tamper=digest rejected reason=digest_mismatch
```

The manifest is canonical JSON (sorted keys, fixed separators) before signing.
The installer re-canonicalizes the parsed manifest, verifies both signatures,
then checks the digest and size. A modified artifact fails at the signature step;
a modified manifest fails at the manifest signature; a correctly signed manifest
with the wrong digest fails at the digest step. None reaches the install
directory.

### 8. Handle keys as filesystem objects

```bash
umask 077
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out ca.key
chmod 600 ca.key
```

The lab checks all 13 private keys are `0600` and fails otherwise. The audit
step scans the README, evidence JSON and artifacts for PEM private-key headers
and fails on a match:

```text
secrets=ok private_key_material=absent files_checked=6 key_mode=0600 keys=13
```

`0600` is necessary, not sufficient. A production key needs an owner, a backup
policy, a passphrase or HSM, rotation and revocation. The test keys are
unencrypted because they are disposable.

## Failure modes

| Symptom | Likely cause | Diagnosis |
| --- | --- | --- |
| `unable to get local issuer certificate` | server did not send the intermediate | inspect the served chain, not only the leaf |
| `certificate has expired` | clock or `-enddate` wrong | `openssl x509 -dates`, compare UTC |
| `not yet valid` | `-startdate` in the future | same |
| `hostname mismatch` | SAN missing or wrong | `openssl x509 -ext subjectAltName` |
| mTLS rejected | client EKU missing `clientAuth` | inspect client cert EKU |
| Revoked cert accepted | CRL not loaded or `VERIFY_CRL_CHECK_LEAF` unset | enable CRL check, load the issuer's CRL |
| `openssl ca` duplicate subject | `unique_subject` left on | set `unique_subject = no` |
| CRL generation fails | missing `crlnumber` | initialize the CA database |
| Rotation drops connections | non-atomic replace, no overlap | replace a symlink atomically; keep old cert valid |
| Keys world-readable | umask not set | `chmod 600`, check with `find -perm` |

## Validation

The lab's eight steps assert:

1. root/intermediate/alternate CA, eight server leaves, one client, CRL and
   release key, with extension and `0600` checks;
2. 32 unit tests for SAN matching, validity windows, manifest rules and rotation
   selection;
3. shell/Python syntax;
4. verified TLS, IP SAN and mTLS handshakes;
5. seven negative cases with classified reasons and the no-CRL control;
6. overlapping renewal and atomic rotation;
7. signed artifact and manifest, install gate and three tamper rejections;
8. secret-hygiene audit and the aggregate evidence line.

### What this does not prove

- **Production CA.** No HSM, public trust store, ACME, CA/Browser Forum policy,
  certificate transparency or organizational key custody.
- **OCSP.** Revocation is CRL-only; no OCSP responder or stapling.
- **Load-balanced rotation.** One in-process listener, 20 handshakes, no
  draining or multiple replicas.
- **TLS 1.2.** Only TLS 1.3 was negotiated; 1.2 is the configured floor but not
  tested with a 1.2-only peer.
- **Client revocation.** Only server-leaf revocation was exercised.
- **Release updater.** The signed manifest is a local gate, not TUF, an OS
  package manager policy or an A/B updater with rollback protection.
- **Cross-platform trust stores.** No macOS Keychain, Windows CNG or browser
  trust store.
- **Fuzzing or malformed DER.** No parser hardening corpus.

## Security notes

- Never commit private keys, even test keys. The lab generates them under
  `build/`, which is gitignored and removed by cleanup.
- Do not put key material in logs, CI variables, shell history or evidence
  reports. Report fingerprints and serials.
- A test CA must never be added to a system trust store. The lab uses an
  explicit `cafile` and does not modify the host trust store.
- Verify the signature before the digest; otherwise a rewritten manifest can
  make a tampered artifact look consistent.
- CRL distribution is part of the trust decision. A verifier that does not load
  a CRL will accept a revoked certificate; the lab's control case shows this.
- A single release key is a single point of compromise. Production signing
  should use a hardware-backed key, a threshold or an audited signing service.

## Sources and related pages

- OpenSSL `ca`, `x509`, `dgst` and `pkey`: <https://docs.openssl.org/master/man1/openssl-ca/>.
- Python `ssl`: <https://docs.python.org/3/library/ssl.html>.
- RFC 5280 (certificates and CRLs): <https://www.rfc-editor.org/rfc/rfc5280>.
- RFC 6960 (OCSP): <https://www.rfc-editor.org/rfc/rfc6960>.
- RFC 8555 (ACME): <https://www.rfc-editor.org/rfc/rfc8555>.
- CA/Browser Forum baseline requirements: <https://cabforum.org/working-groups/server/baseline-requirements/>.
- Secure updates: [secure-updates.md](../deployment/secure-updates.md).
- Release operations: `references/platforms/linux/production-release-operations.md`.
- Security fundamentals: `references/engineering/security/advanced-security.md`.
- Infrastructure map: [index.md](../../platforms/linux/infrastructure-index.md).
