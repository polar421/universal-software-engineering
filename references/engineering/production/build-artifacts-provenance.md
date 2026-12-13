---
title: "Build artifacts and provenance: reproducible builds, SBOMs, attestations and signing"
topic: "engineering/production/build-artifacts-provenance"
scope: "Produce identifiable, reproducible and verifiable build artifacts; bind source, builder, SBOM and provenance to a digest; sign and verify before promotion"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://slsa.dev/spec/v1.0/
  - https://github.com/in-toto/attestation/blob/main/spec/README.md
  - https://cyclonedx.org/specification/overview/
  - https://spdx.dev/use/specifications/
  - https://docs.sigstore.dev/cosign/signing/overview/
  - https://github.com/opencontainers/image-spec
  - https://reproducible-builds.org/docs/source-date-epoch/
  - https://docs.docker.com/build/building/multi-stage/
  - https://docs.github.com/en/actions/security-for-github-actions/using-artifact-attestations/using-artifact-attestations-to-establish-provenance-for-builds
related:
  - references/engineering/repository/ci-cd-release.md
  - references/engineering/production/ci-cd-platforms.md
  - references/engineering/production/deployment-strategies.md
  - references/engineering/repository/dependency-engineering.md
---

# Build artifacts and provenance

A filename is not an artifact identity. Two builds called `app-1.4.0.tar.gz` can
contain different bytes, and a signed artifact can still contain a vulnerable
dependency. Production delivery needs four separate claims:

1. **Identity**: which exact bytes are we shipping?
2. **Inventory**: what is inside them?
3. **Provenance**: which source, builder and inputs produced them?
4. **Authorization**: did a trusted policy approve these bytes for this
   environment?

Digests, SBOMs, provenance attestations and signatures answer different
questions. None substitutes for another. This page owns artifact construction and
trust. Pipeline provider mechanics are in
`references/engineering/production/ci-cd-platforms.md`; promotion and traffic switching are
in `references/engineering/production/deployment-strategies.md`; the delivery contract is in
`references/engineering/repository/ci-cd-release.md`.

## When to use this page

- A release needs an immutable artifact identity and a rollback target.
- The same source is rebuilt per environment, or staging and production differ.
- A container image is tagged `latest` with no digest or base-image pin.
- A customer or auditor asks what is inside a build or who built it.
- Signing exists but nothing verifies signatures before deployment.
- An SBOM is generated after the fact from a developer machine rather than from
  the build that produced the artifact.

## Contents

- [Workflow](#workflow)
- [1. The artifact record](#1-the-artifact-record)
- [2. Build automation and locked inputs](#2-build-automation-and-locked-inputs)
- [3. Reproducible and hermetic builds](#3-reproducible-and-hermetic-builds)
- [4. Container builds](#4-container-builds)
- [5. Registries and immutable identity](#5-registries-and-immutable-identity)
- [6. SBOMs](#6-sboms)
- [7. Provenance and attestations](#7-provenance-and-attestations)
- [8. Signing and verification](#8-signing-and-verification)
- [9. Promotion, retention and rollback](#9-promotion-retention-and-rollback)
- [10. Policy and trust boundaries](#10-policy-and-trust-boundaries)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)

## Workflow

1. **Lock every input.** Source revision, dependency lockfile, toolchain, base
   image, build flags, generated sources and environment.
2. **Build once in a clean environment.** No developer home directory, no
   uncommitted files, no implicit network fetch.
3. **Compute the digest.** Hash the exact artifact bytes; for containers use the
   OCI manifest digest.
4. **Generate the inventory and provenance in the same build.** An SBOM or
   attestation produced elsewhere describes a different artifact.
5. **Sign or attest the digest.** Bind the signature to the digest, not a mutable
   tag.
6. **Verify before promotion.** Enforce identity, issuer, builder and policy in
   the deployment path.
7. **Retain the artifact and evidence.** Keep the previous known-good digest and
   the records needed for incident response.

## 1. The artifact record

Minimum release record:

| Field | Example | Why |
| --- | --- | --- |
| Digest | `sha256:4f2c…` | exact bytes; immutable identity |
| Source revision | commit `9d0e77` | reproduce and review source |
| Build inputs | lockfile hash, toolchain, base digest | explain differences |
| Builder | workflow/run ID, runner image | attribution and trust |
| SBOM | CycloneDX/SPDX digest | component inventory |
| Provenance | in-toto/SLSA predicate | how it was built |
| Signature | cosign/GPG signature | integrity and authorization |
| Environment | staging/production | promotion history |
| Approver | identity/policy decision | accountability |

A tag is a pointer. `ghcr.io/acme/app:prod` can move; the digest cannot. Keep a
pointer history or deployment record so an incident reviewer can answer which
bytes served traffic at a given time. For archives, publish a SHA-256 alongside
the file and sign the checksum file or a manifest containing it.

## 2. Build automation and locked inputs

Build automation should be one command, non-interactive and usable by a
developer, CI job and release engineer:

```bash
set -euo pipefail
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-1700000000}"
./scripts/verify-lockfiles.sh
./scripts/fetch-dependencies.sh --locked
./scripts/build.sh --release
./scripts/test-artifact.sh dist/app
sha256sum dist/app > dist/app.sha256
```

Rules:

- Install from the lockfile, not a floating range. Record the resolved graph.
- Pin the compiler/runtime version. A `latest` toolchain image makes the build
  input move.
- Do not fetch dependencies during the release build after the lock is verified;
  vendor, pre-fetch or use a controlled mirror.
- Fail on generated-file drift (`git diff --exit-code` after generation).
- Keep build scripts in the repository and test them; CI YAML is an adapter.
- Use a clean workspace and a defined locale/timezone. Locale can change sort
  order, date formatting and compiler diagnostics.
- Record the command, exit status, environment and output digest.

A build that requires an engineer to click through a wizard is not reproducible
in any useful sense. A build that reads an untracked `.env` is not the build you
tested.

## 3. Reproducible and hermetic builds

Reproducibility means the same inputs produce the same bytes (or a normalized
equivalent). Hermeticity means the build cannot read undeclared inputs from the
host or network. They are related but not identical: a hermetic build can still
embed timestamps; a reproducible build can depend on a network mirror if the
mirror content is pinned.

Common nondeterminism:

| Source | Symptom | Control |
| --- | --- | --- |
| Timestamps | archives/images differ every run | `SOURCE_DATE_EPOCH`, normalized mtimes |
| File order | archives differ across filesystems | sorted entries, stable glob |
| Absolute paths | binary contains builder home | `-trimpath`, relative roots |
| Build ID/randomness | binary nonce changes | deterministic IDs or strip |
| Locale/timezone | sort/format differences | `LC_ALL=C`, `TZ=UTC` |
| Network fetch | dependency changes silently | lockfile, vendoring, offline mirror |
| Parallelism | archive order/race | deterministic output ordering |
| Host environment | compiler reads `PATH`/env | clean env allowlist |
| Base image | tag moves | pin digest |

`SOURCE_DATE_EPOCH` is a convention, not a universal switch. Tools must support
it; archives and image builders need timestamps normalized explicitly. Test
reproducibility by building twice in separate clean directories or containers and
comparing digests. If bytes differ, inspect the diff before normalizing it away.

A reproducible build is not automatically trustworthy: a reproducible malicious
build is still malicious. Reproducibility lets an independent party verify that
the published artifact corresponds to the reviewed source and build recipe.

## 4. Container builds

Use multi-stage builds to separate build tooling from the runtime:

```dockerfile
# syntax=docker/dockerfile:1
FROM golang:1.24-bookworm AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -trimpath -buildvcs=false -o /out/app ./cmd/app

FROM gcr.io/distroless/static-debian12:nonroot
COPY --from=build /out/app /app
USER nonroot:nonroot
ENTRYPOINT ["/app"]
```

Container rules:

- Pin the base image by digest in release builds. A tag such as `node:24` is a
  moving input.
- Keep build tools out of the runtime image; smaller images have a smaller
  vulnerability surface.
- Run as non-root unless the service genuinely needs a capability; drop
  capabilities and use a read-only root filesystem where possible.
- Use `.dockerignore` to exclude `.git`, secrets, test fixtures and local build
  output from the context.
- Never pass secrets through `ARG`/`ENV` in a layer; they persist in history.
- Prefer `COPY --from` over copying a host build output, so the build is defined
  by the Dockerfile.
- Generate SBOM/provenance for the **final image**, including OS packages and
  base layers, not only application dependencies.
- A multi-arch image is a manifest list; record the per-platform digests as well
  as the index digest.

Docker BuildKit can emit provenance and SBOM attestations (`--provenance`,
`--sbom`), but the attestation's trust depends on the builder and signing policy.
A local Docker build does not become a trusted hosted builder because an
attestation file exists.

## 5. Registries and immutable identity

An OCI registry stores manifests and blobs addressed by digest. Tags are mutable
human pointers. A deployment should resolve and record the digest, and the
admission/deploy policy should verify that digest.

| Control | Purpose |
| --- | --- |
| Immutable tags | prevent accidental overwrite of release tags |
| Digest pin in deployment | deploy exact bytes |
| Retention of prior digests | rollback target |
| Registry replication | availability and latency |
| Access policy | who can push/pull which repository |
| Audit logs | who pushed/tagged/deleted |
| Vulnerability scan | image and OS package findings |
| Signature verification | only trusted artifacts deploy |

Use separate repositories or namespaces for staging and production if policy
differs, but promote the same digest. A registry that allows a compromised CI
token to overwrite an existing release tag has no immutable release history.
Back up registry metadata or use a registry with retention/immutability controls;
deleting a digest can destroy the rollback path.

For generic artifacts, publish a manifest with name, version, digest, source
revision and signature. Do not rely on a directory listing or a mutable download
URL as the release record.

## 6. SBOMs

An SBOM is a machine-readable inventory of components and relationships. CycloneDX
and SPDX are common formats. It should be generated from the resolved build, not
from a developer's global environment.

Minimum content:

- component name, version, supplier and identifiers (purl/CPE where applicable);
- dependency relationships, including transitive paths;
- licences and copyright where known;
- hashes or other identifiers binding components to bytes;
- tool and generation time;
- the artifact digest the SBOM describes.

An SBOM is not a vulnerability report. It enables advisory matching and
reachability analysis, but a component list without versions, relationships or
artifact binding cannot answer "is this image affected?" reliably. Generate one
SBOM per artifact and store it with the release; regenerate after a rebuild, not
after a dependency change on a developer machine.

For containers, include OS packages and base-image components, not just the
application package manifest. For vendored or statically linked code, ensure the
scanner can see the embedded versions. Sign or attest the SBOM so consumers can
verify it was not swapped independently of the artifact.

## 7. Provenance and attestations

Provenance describes **how** an artifact was built: builder identity, source
repository/revision, build command, parameters, dependencies and the subject
digest. in-toto defines a signed statement with a subject and predicate; SLSA
defines provenance predicates and levels of build hardening.

A simplified in-toto statement:

```json
{
  "_type": "https://in-toto.io/Statement/v1",
  "subject": [{"name": "app", "digest": {"sha256": "4f2c..."}}],
  "predicateType": "https://slsa.dev/provenance/v1",
  "predicate": {
    "buildDefinition": {
      "buildType": "https://builder.internal/build/v1",
      "externalParameters": {"source": "git+https://git.internal/repo@9d0e77"}
    },
    "runDetails": {"builder": {"id": "ci/runner-17"}}
  }
}
```

Key distinctions:

- **Attestation**: a signed statement about a subject. It can be generated by a
  local script, a CI job or a trusted build service.
- **Trusted builder**: infrastructure with isolation, controlled identity and
  audit that a policy is willing to trust. A provenance file from a compromised
  laptop is not evidence of a trusted build.
- **SLSA level**: a claim about build hardening, not a badge you can paste on.
  Do not claim a level without verifying the builder meets its requirements.
- **SBOM vs provenance**: inventory vs process. Keep both and bind both to the
  same digest.

Verification policy must check the subject digest, predicate type, builder
identity, source repository/revision and signature issuer. A valid signature over
provenance that says "built from an attacker fork" is still valid; policy must
reject it.

## 8. Signing and verification

Signing provides integrity and attribution. It does not prove the artifact is
free of vulnerabilities or that the signer was authorized for production.

Two common models:

| Model | Mechanism | Trade-off |
| --- | --- | --- |
| Key-based | GPG/cosign private key in KMS/HSM | simple policy; key custody and rotation |
| Keyless | OIDC identity → short-lived certificate (Fulcio) → transparency log (Rekor) | no long-lived key; identity/policy complexity |

Example cosign flow for an OCI digest:

```bash
cosign sign --yes ghcr.io/acme/app@sha256:4f2c...
cosign attest --yes --predicate provenance.json \
  --type slsaprovenance ghcr.io/acme/app@sha256:4f2c...
cosign verify ghcr.io/acme/app@sha256:4f2c... \
  --certificate-identity-regexp '^https://github.com/acme/app/.github/workflows/release.yml@refs/tags/v' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

GPG for a generic artifact:

```bash
gpg --armor --detach-sign dist/app-1.4.0.tar.gz
gpg --verify dist/app-1.4.0.tar.gz.asc dist/app-1.4.0.tar.gz
```

Rules:

- Sign the digest or the artifact bytes, not a mutable tag.
- Store public verification keys/certificates and revocation information.
- Pin the identity/issuer expected by policy; do not accept any valid signature.
- Verify at admission/deploy time, not only in a report.
- Rotate keys and revoke on compromise; keep a timestamp/transparency record.
- Do not put private keys in the repository, CI logs or container layers.
- A signature from a developer laptop is not equivalent to a protected release
  workflow unless policy says so.

## 9. Promotion, retention and rollback

Build once and promote the digest through environments. The test evidence must
refer to the same digest that is deployed. If a rebuild is unavoidable, repeat
the full evidence and record both digests; do not call them equivalent because
the source revision matches.

Retention must cover:

- the current and previous known-good artifacts;
- SBOMs, provenance and signatures;
- test results and approval records;
- base images and dependency artifacts needed to rebuild or verify;
- enough history for incident response and contractual/audit requirements.

A rollback target that was garbage-collected is not a rollback plan. Verify that
the previous digest still exists and is deployable before the release window. If
the schema has moved forward, the old artifact may not be compatible; see
`references/engineering/production/deployment-strategies.md`.

## 10. Policy and trust boundaries

A verification policy should fail closed:

```text
allow if:
  artifact digest is in the approved release record
  signature verifies with an allowed identity/issuer
  provenance subject matches the digest
  builder is an allowed workflow/service
  source repository and revision match the change record
  SBOM exists and policy checks pass
```

Do not let a build job both create and approve its own production artifact
without a separation of duties when the risk warrants it. A CI token that can
push any tag and sign any digest is a production identity. Scope it to the
repository, workflow, branch/tag and environment, and require human or policy
approval for production promotion.

Mirrors and proxies introduce trust boundaries. Verify the digest after fetching
from a mirror; a mirror that can rewrite content without detection is a supply
chain. Use TLS, signed metadata or a content-addressed store.

## Failure cases

| Failure | Symptom | Root cause | Correction |
| --- | --- | --- | --- |
| Rebuild per environment | tested bytes never deployed | environment-specific build | build once; promote digest |
| Mutable tag | rollback deploys unknown code | `latest`/`prod` moved | deploy by digest; immutable tags |
| Missing lockfile | dependency changed between builds | floating versions | lock and verify resolved graph |
| Timestamp in archive | identical source, different hash | embedded build time | `SOURCE_DATE_EPOCH`/normalize |
| Absolute paths | binary contains builder home | no trim/relocation | `-trimpath`, clean root |
| Base image drift | runtime behavior changes | tag not digest | pin base digest; rebuild intentionally |
| Secret in layer | credential extractable from image | `ARG`/`ENV` or copied `.env` | build secret mount; rotate |
| SBOM from laptop | inventory mismatches artifact | generated outside build | generate in build; bind digest |
| Unsigned artifact | no integrity/attribution | signing omitted | sign digest; verify at deploy |
| Signature without policy | any signer accepted | verification checks only validity | pin identity/issuer/builder |
| Provenance from untrusted builder | attestation exists but meaningless | local/compromised builder | trusted builder or lower claim |
| Deleted old digest | rollback impossible | aggressive retention | retain known-good artifacts |
| Verification after deploy | bad artifact already live | policy at report time only | verify at admission/deploy |

## Validation checklist

- [ ] Release artifact has a SHA-256/OCI digest recorded.
- [ ] The same digest is tested, signed and deployed.
- [ ] Toolchain, lockfile and base image are pinned.
- [ ] A clean rebuild produces the same artifact bytes or differences are
      explained.
- [ ] Container runs non-root and excludes build tools/secrets.
- [ ] SBOM is generated in the build and bound to the artifact digest.
- [ ] Provenance names builder, source revision and build parameters.
- [ ] Signature verifies against a pinned identity/issuer policy.
- [ ] Deployment verifies signature/provenance before promotion.
- [ ] Previous known-good digest and evidence are retained.
- [ ] Registry tags are immutable or deployment ignores tags.
- [ ] No claim of SLSA level/trusted builder without evidence.

## Sources

- SLSA v1.0 specification: provenance, build levels and threat model.
  <https://slsa.dev/spec/v1.0/>
- in-toto attestation specification: statement, subject and predicate.
  <https://github.com/in-toto/attestation/blob/main/spec/README.md>
- CycloneDX specification: SBOM components, services and dependencies.
  <https://cyclonedx.org/specification/overview/>
- SPDX specifications: SBOM and licence information.
  <https://spdx.dev/use/specifications/>
- Sigstore cosign signing overview: keyless and key-based signing.
  <https://docs.sigstore.dev/cosign/signing/overview/>
- OCI image specification: manifests, digests and blobs.
  <https://github.com/opencontainers/image-spec>
- Reproducible Builds, `SOURCE_DATE_EPOCH`.
  <https://reproducible-builds.org/docs/source-date-epoch/>
- Docker multi-stage builds.
  <https://docs.docker.com/build/building/multi-stage/>
- GitHub artifact attestations: provenance for builds.
  <https://docs.github.com/en/actions/security-for-github-actions/using-artifact-attestations/using-artifact-attestations-to-establish-provenance-for-builds>
