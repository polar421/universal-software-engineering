---
title: "Template: release provenance record"
topic: "templates/release-provenance"
scope: "A verifiable record linking source revision, build inputs, artifact digest, signature and deployment"
status: verified
last_verified: 2026-12-05
confidence: high
sources: []
related:
  - references/engineering/production/build-artifacts-provenance.md
  - references/engineering/production/supply-chain-security.md
  - references/engineering/production/deployment-strategies.md
---

# Release provenance record

One record per released artifact. The record is evidence only when every digest
and signature can be independently verified.

## Identity

| Field | Value |
| --- | --- |
| Service | |
| Version / tag | |
| Source repository and commit | |
| Build ID / workflow run | |
| Builder identity | |
| Build timestamp (UTC) | |
| Release owner | |

## Inputs

| Input | Value / digest |
| --- | --- |
| Base image | `image@sha256:...` |
| Lockfile | path + digest |
| Compiler / runtime version | |
| Build flags and environment | |
| Dependency lock verification | `npm ci` / `cargo --locked` / equivalent |
| Source archive digest | |

## Output

| Artifact | Digest | Size | Signature | SBOM |
| --- | --- | ---: | --- | --- |
| Container image | `sha256:...` | | | |
| Binary / package | `sha256:...` | | | |
| Source archive | `sha256:...` | | | |

## Provenance statement

- Predicate type (SLSA / in-toto / custom):
- Attestation digest:
- Builder claims:
- Materials and their digests:
- Non-reproducible inputs or network access:
- Reproducibility check (second clean build digest):

## Verification commands

```bash
# Record the exact commands a consumer can run.
cosign verify --key <public-key> <artifact>
cosign verify-attestation --key <public-key> --type slsaprovenance <artifact>
sha256sum <artifact>
```

Expected result:

- Signature verifies against the published public key.
- Attestation digest matches the artifact digest.
- SBOM digest is included and the component set matches the lockfile.
- A tampered artifact or attestation is rejected.

## Deployment

| Environment | Deployed digest | Time (UTC) | Deployed by | Health result |
| --- | --- | --- | --- | --- |
| staging | | | | |
| production canary | | | | |
| production full | | | | |

## Rollback

| Field | Value |
| --- | --- |
| Previous known-good digest | |
| Rollback command | |
| Data/schema compatibility | |
| Rollback rehearsal date and result | |
| Incident/change ticket | |

## Known gaps

- Hosted builder attestation not available (local builder only)?
- Registry retention or immutability policy?
- Key custody and rotation?
- Platforms not executed?
