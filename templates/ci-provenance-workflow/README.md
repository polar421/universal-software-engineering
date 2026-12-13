---
title: "Template: deterministic release with hosted provenance"
topic: "templates/ci-provenance-workflow/README"
scope: "A minimal GitHub Actions workflow that pins actions by SHA, builds a reproducible tar, verifies it, uploads the artifact and prints the digests needed to prove local-hosted parity"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://docs.github.com/en/actions/reference/workflow-syntax-for-github-actions
  - https://docs.github.com/en/actions/security-guides/security-hardening-for-github-actions
  - https://www.gnu.org/software/tar/manual/html_node/Reproducibility.html
related:
  - references/engineering/deployment/hosted-ci-provenance.md
  - references/engineering/deployment/ci-provenance.md
  - labs/hosted-ci-provenance/README.md
---

# Deterministic release with hosted provenance

A workflow and two scripts that make one claim checkable: the bytes a hosted
runner uploaded are the bytes you can rebuild locally, and both can be compared
by digest.

## Files

- `.github/workflows/release.yml`: manual dispatch, `contents: read`, two
  actions pinned by commit SHA, test, package, verify, upload.
- `scripts/package.sh`: GNU tar with fixed order, mtime, owner and group.
- `scripts/verify_release.sh`: extract into a temporary directory, check the
  declared sha256 and the version, then print `verify=ok`.
- `src/app.sh`, `src/version.txt`, `tests/test.sh`: a payload to package.

## Use it

1. Copy the four directories into a repository.
2. Replace `src/` and `tests/test.sh` with your payload and tests.
3. Pin your own action SHAs; the ones here are examples, not a promise.
4. Dispatch the workflow by hand and save the job log.
5. Download the artifact and compute its sha256.
6. Rebuild twice locally and compare all three digests.

```bash
bash tests/test.sh
bash scripts/package.sh
sha="$(cut -d' ' -f1 dist/release.sha256)"
bash scripts/verify_release.sh "dist/release-$(cat src/version.txt).tar" "$sha"
```

## What this proves

- A hosted runner executed the workflow, on a named runner image, with the
  permissions the file requests.
- The archive is deterministic across two clean local builds.
- The uploaded artifact's zip digest and its tar member digest are recorded and
  match the local build.

## What it does not prove

- That the runner was not compromised, or that the artifact is reproducible on
  a different machine, libc or tar version.
- That the artifact is signed. There is no cosign signature, in-toto/SLSA
  attestation, SBOM or transparency-log entry here; add those separately.
- That a failing build blocks a release in your environment. The local verify
  script fails closed, but branch protection, environments and approvals are
  repository settings.
- Anything about Windows or macOS runners, caches, matrices or self-hosted
  runners.

For the measured version of this template, including a real run and a
downloaded artifact, see `labs/hosted-ci-provenance`.
