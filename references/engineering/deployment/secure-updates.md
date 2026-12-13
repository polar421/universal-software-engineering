---
title: "Secure software updates: signed metadata, rollback resistance, key rotation and verification order"
topic: "engineering/deployment/secure-updates"
scope: "How to design and verify a signed update path: manifest binding, digest pinning, rollback and freeze attacks, TUF-style role separation, key rotation and revocation, verification order, staged rollout and failure handling, with the boundaries of the local lab evidence"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://theupdateframework.io/
  - https://theupdateframework.github.io/specification/latest/
  - https://slsa.dev/spec/v1.0/provenance
  - https://docs.sigstore.dev/cosign/overview/
  - https://www.rfc-editor.org/rfc/rfc5280
  - https://systemd.io/
related:
  - references/platforms/linux/production-release-operations.md
  - references/platforms/linux/production-ci-cd-linux.md
  - references/engineering/security/pki-tls-lifecycle.md
  - references/engineering/deployment/ci-provenance.md
  - references/engineering/method/evidence-model.md
  - references/platforms/linux/infrastructure-index.md
---

# Secure software updates

An update system is a remote code execution channel that you intentionally leave
open. The question is not "is the download HTTPS?" but "what exactly is
authorized to replace what, under which key, with which freshness and rollback
guarantees, and what happens when the answer is no?"

This page describes the properties a signed update path needs, maps them to the
local evidence in this corpus (the PKI lab's signed manifest and the CI lab's
provenance), and states which production properties are not proven. It is a
design checklist, not a claim that the corpus contains a production updater.

## Workflow

### 1. Write the threat model first

| Threat | Example | Control |
| --- | --- | --- |
| Tampered artifact | CDN or mirror serves modified bytes | signature over the artifact digest |
| Tampered metadata | manifest points at attacker bytes | signature over canonical metadata |
| Rollback | attacker serves an old, validly signed release with a known vulnerability | version/anti-rollback state, monotonic metadata |
| Freeze | attacker withholds new metadata so clients never see a security update | metadata expiry, freshness checks, multiple mirrors |
| Mix-and-match | attacker combines metadata from different releases | bind every field into one signed statement |
| Key compromise | signing key stolen | threshold/offline keys, rotation, revocation |
| Confused deputy | installer verifies one file and installs another | verify the exact bytes on disk before install |
| Downgrade to vulnerable version | package manager allows older version | minimum version policy + rollback state |
| Malicious mirror | HTTP mirror modifies responses | signatures are independent of transport |
| Build compromise | attacker controls the builder, signs malware | provenance, reproducible builds, builder identity policy |

TLS protects transport, not the artifact after it lands on disk or passes through
a mirror. Signatures protect integrity and authenticity; freshness metadata
protects against rollback and freeze. They are different controls.

### 2. Bind identity, version, digest and policy in one statement

A minimal signed manifest:

```json
{
  "schema": 1,
  "product": "lifecycle",
  "version": "2.0.0",
  "channel": "stable",
  "artifact": {"name": "lifecycle-2.0.0.tar.gz", "sha256": "...", "size": 126},
  "minimum_version": "1.4.0",
  "issued_at": "2026-12-05T00:00:00Z",
  "expires_at": "2027-01-05T00:00:00Z"
}
```

Canonicalize it before signing (sorted keys, fixed separators, UTF-8, no
whitespace). The installer must re-canonicalize the parsed document and verify
the signature over those bytes, not over a pretty-printed copy that could be
re-serialized differently.

Every field that affects the install decision must be inside the signature:
artifact name, digest, size, version, channel, minimum version, expiry and any
policy flags. A field outside the signature is attacker-controlled.

### 3. Verify in the right order

```text
1. parse the manifest with a strict schema
2. canonicalize and verify the manifest signature
3. verify the artifact signature (or the signed digest binding)
4. hash the artifact bytes on disk and compare digest and size
5. check version, channel, minimum version and expiry
6. check revocation / key status
7. stage the update, then install atomically
8. record the result and keep the previous version for rollback
```

Checking the digest before the signature is a classic mistake: an attacker who
can rewrite the manifest can make a tampered artifact match. Checking the
version before the signature lets an attacker trigger a downgrade path with a
forged manifest. Verifying a signature over a file that is then re-read from a
different path (TOCTOU) installs bytes that were never verified; open the file
once or verify the staged copy.

### 4. Treat rollback and freeze as first-class failures

A valid signature over version 1.0.0 is not authorization to install 1.0.0 when
the device is already on 2.0.0 and 1.0.0 has a known vulnerability.

- **Rollback:** keep a monotonic counter or a minimum-version policy in
  protected local state. Reject a signed release below it.
- **Freeze:** metadata must expire. A client that accepts an expired manifest
  forever can be pinned to a vulnerable release by a mirror that withholds
  updates.
- **Replay across products/channels:** include product and channel in the signed
  statement; do not let a stable manifest authorize a beta install or vice
  versa.

The PKI lab's manifest has an expiry field but does not implement a rollback
counter or a TUF metadata chain. The CI lab's provenance binds a digest but does
not provide freshness. Neither is a complete update system.

### 5. Separate roles and keys

TUF separates root, targets, snapshot and timestamp roles. The root role
delegates; the targets role signs artifacts; snapshot protects the target
metadata set; timestamp protects freshness. Compromise of a timestamp key does
not let an attacker sign arbitrary code.

A single release key (as in the PKI lab) is simpler but has a larger blast
radius: one key compromise signs anything. Production options:

- offline/root key with a threshold (e.g., 2-of-3),
- online targets key with a short lifetime,
- separate keys per channel/product,
- HSM or cloud KMS with audit logs,
- key rotation with overlap and a published key history.

The lab's key is generated locally, unencrypted, `0600`, and disposable. That
proves the signing and verification mechanics, not custody.

### 6. Sign provenance as well as the artifact

A signature says "this key signed these bytes". Provenance says "this builder
built these bytes from this source with this invocation". The CI lab creates an
in-toto Statement with a SLSA-shaped predicate and signs it with cosign. A
consumer policy can require:

- the artifact digest matches the provenance subject;
- the builder identity is an allowed value;
- the source repository and revision are allowed;
- the build type and parameters are allowed;
- the signature chain is trusted.

The lab's builder is `act-local`, self-asserted. That is not a trusted builder
identity. A real policy needs a builder that the verifier independently trusts
(a hosted service with OIDC, or a hardware-backed attestation).

### 7. Design the install to fail safely

- Download and verify into a staging directory, never directly over the live
  installation.
- Keep the previous version and its metadata for rollback.
- Apply atomically (rename, symlink switch, A/B partition) so a crash cannot
  leave a half-installed system.
- Run a post-install health check; roll back automatically if it fails.
- Record the installed digest and version in local state, signed or protected
  against tampering.
- Do not delete the old version until the new one has passed health checks.

The Phase 8 deployment lab tests a canary and a rollback at the service level;
the PKI lab tests a signed install gate. Neither tests an OS-level A/B update or
a package manager's rollback policy.

### 8. Stage the rollout and watch it

A signed update is still a risky change. A production rollout uses:

- a canary or staged percentage,
- health and error-rate gates,
- a pause/abort control,
- a rollback path that does not depend on the update server,
- observability for version, digest and failure reason.

The Phase 8 deployment lab exercises a canary and a health gate in Compose. It
is single-host and not a fleet rollout. Do not present it as one.

### 9. Rotate and revoke keys

- Publish a key history; do not silently replace a key.
- Overlap old and new keys so clients can verify both during the transition.
- Revoke a compromised key and publish the revocation through a trusted channel.
- Keep the root key offline; use it only to sign delegations.
- Test the "key unavailable" path: clients must fail closed, not skip
  verification.

The PKI lab tests certificate rotation with overlap and a CRL for leaf
certificates. It does not test release-key rotation or revocation. The CI lab
uses one disposable key. Both gaps are explicit.

### 10. Keep verification independent of transport

An HTTPS download from a trusted domain is not a substitute for a signature. A
mirror can be compromised; a CDN can serve stale bytes; a corporate proxy can
rewrite content. Verify the signature and digest on the bytes you are about to
install, regardless of where they came from.

Conversely, a signature does not hide the artifact from a network observer. Use
TLS for confidentiality and signatures for integrity/authenticity.

## Failure modes

| Symptom | Likely cause | Next step |
| --- | --- | --- |
| Signature verifies, install runs a different file | TOCTOU or path swap | verify the staged file, then install that exact file |
| Old version installs over new | no rollback counter | add monotonic state and a minimum version |
| Security update never arrives | frozen metadata, expired cache | freshness/expiry checks, multiple mirrors |
| Manifest fields ignored | policy reads only the digest | include and check every security-relevant field |
| Key rotation breaks clients | no overlap/key history | publish both keys during transition |
| Revoked key still accepted | revocation not distributed/enforced | CRL/OCSP or a signed key-status list |
| Update bricks device on power loss | non-atomic install | stage + atomic switch + rollback slot |
| Health check passes, app broken | shallow probe | functional probe and error-rate gate |
| Signature skipped in "offline mode" | fail-open design | fail closed; require an explicit override with audit |

## Validation

A credible signed-update test demonstrates:

1. a valid signed manifest installs the exact expected bytes;
2. a tampered artifact is rejected before install;
3. a tampered manifest is rejected;
4. a correctly signed manifest with the wrong digest is rejected;
5. an expired manifest is rejected;
6. a version below the minimum is rejected;
7. a rollback to an older signed release is rejected by local state;
8. a missing/invalid signature fails closed, not open;
9. the installed bytes hash to the signed digest;
10. the previous version remains available for rollback.

The PKI lab covers 1–4 (artifact, manifest, digest) and the signature/digest
ordering. The CI lab covers digest binding and provenance tamper rejection. The
corpus does not currently execute 5–8 or 10 as an end-to-end updater; those are
documented requirements, not claimed evidence.

### What the local labs prove

```text
signing=ok artifact=verified manifest=verified tamper=rejected install=verified
provenance=verified tamper=artifact_rejected,provenance_rejected
deploy=verified signature=ok policy=ok mismatched_digest=rejected
```

That is: canonical metadata, detached signatures, digest binding, a local install
gate and tamper rejection. It is meaningful evidence for the verification
mechanics.

### What they do not prove

- **TUF.** No role separation, delegation, snapshot/timestamp metadata or
  threshold keys.
- **Rollback/freeze resistance.** No persistent anti-rollback state or metadata
  expiry enforcement across a client lifecycle.
- **Key custody.** No HSM, KMS, offline root or audited signing service.
- **OS integration.** No dpkg/rpm/Flatpak/AppImage update policy, no A/B
  partition, no bootloader rollback.
- **Fleet rollout.** No staged deployment across machines, no telemetry-driven
  abort.
- **Compromised builder.** Provenance is self-asserted; a compromised host can
  re-sign.
- **Long-term operation.** No soak, key expiry, clock skew or mirror failure over
  time.

## Security notes

- Keep signing keys out of the repository and out of CI logs. Use a secret
  manager or HSM; a test key at `0600` is not production custody.
- Verify the exact bytes you install; do not verify a path and then reopen it.
- Fail closed on missing, expired, revoked or unparsable metadata.
- Log the decision (accepted/rejected, version, digest, reason) without logging
  secrets.
- Treat the update server as untrusted. Signatures and freshness are the trust
  boundary, not the hostname.
- Test the rejection paths, not only the happy path. A signature check that has
  never failed in a test is not known to work.

## Sources and related pages

- The Update Framework: <https://theupdateframework.io/> and the specification
  <https://theupdateframework.github.io/specification/latest/>.
- SLSA provenance: <https://slsa.dev/spec/v1.0/provenance>.
- cosign: <https://docs.sigstore.dev/cosign/overview/>.
- RFC 5280 certificate and CRL profile: <https://www.rfc-editor.org/rfc/rfc5280>.
- Local PKI and signing: [pki-tls-lifecycle.md](../security/pki-tls-lifecycle.md).
- CI provenance: [ci-provenance.md](ci-provenance.md).
- Release operations: `references/platforms/linux/production-release-operations.md`.
- Evidence model: [evidence-model.md](../method/evidence-model.md).
- Infrastructure map: [index.md](../../platforms/linux/infrastructure-index.md).
