---
title: "Hosted CI provenance: real GitHub Actions runs, pinned actions, deterministic archives and artifact digests"
topic: "engineering/deployment/hosted-ci-provenance"
scope: "How to obtain and verify evidence from a real hosted runner instead of a local emulator: manual dispatch, least privilege, SHA-pinned actions, deterministic tar, artifact download and re-hash, and the limits of a single run"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://docs.github.com/en/actions/using-workflows/events-that-trigger-workflows#workflow_dispatch
  - https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions
  - https://docs.github.com/en/actions/writing-workflows/workflow-syntax-for-github-actions#permissions
  - https://docs.github.com/en/rest/actions/artifacts
  - https://slsa.dev/spec/v1.0/provenance
  - https://www.gnu.org/software/tar/manual/html_node/Reproducibility.html
  - https://github.com/actions/checkout
  - https://github.com/actions/upload-artifact
related:
  - references/engineering/operations/scale-index.md
  - references/engineering/method/evidence-at-scale.md
  - references/engineering/deployment/ci-provenance.md
  - references/platforms/linux/production-ci-cd-linux.md
  - references/platforms/linux/production-release-operations.md
---

# Hosted CI provenance

A workflow file that parses is not a pipeline. A local `act` run is a real
execution of the workflow's steps, but it is not a hosted runner: the image,
preinstalled tools, permissions, network and artifact service all differ. Phase
9 proved the local path. Phase 10 needed the other one.

`labs/hosted-ci-provenance` records one real GitHub Actions run on a
GitHub-hosted `ubuntu-24.04` runner, plus the local reproduction that produces
the same archive digest. The run is small on purpose: test a shell payload,
build a deterministic tar, verify the archive from a fresh extraction, print the
digest, upload the artifact. The claim is narrow and the evidence is exact.

## Workflow

### 1. Decide what the hosted run must prove

Write the claim before the YAML:

```text
Claim: a GitHub-hosted runner, at commit <sha>, executed the test, build and
verify steps and uploaded an artifact whose bytes hash to <digest>.
Not claimed: reproducible builds across runner images, signed provenance,
deployment, or a multi-OS matrix.
```

A hosted run proves that GitHub's infrastructure executed those steps at that
commit. It does not prove the build is reproducible on a different image, that
the artifact is trustworthy, or that a deployment happened.

### 2. Trigger manually and grant the minimum permission

```yaml
name: provenance
on:
  workflow_dispatch:

permissions:
  contents: read

jobs:
  build:
    runs-on: ubuntu-24.04
    timeout-minutes: 10
```

- `workflow_dispatch` makes the run intentional and repeatable without a push.
- `contents: read` is enough for checkout; no write token is needed for an
  artifact upload.
- `timeout-minutes` bounds a hung job.
- A concrete runner label (`ubuntu-24.04`) is more reproducible than
  `ubuntu-latest`, which moves.

### 3. Pin third-party actions to commit SHAs

Tags move. A SHA does not.

```yaml
steps:
  - name: checkout
    uses: actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683 # v4.2.2
  - name: test
    run: bash tests/test.sh
  - name: package
    run: bash scripts/package.sh
  - name: verify packaged archive
    run: |
      sha="$(cut -d' ' -f1 dist/release.sha256)"
      bash scripts/verify_release.sh "dist/release-$(cat src/version.txt).tar" "$sha"
  - name: publish release artifact
    uses: actions/upload-artifact@ea165f8d65b6e75b540449e92b4886f43607fa02 # v4.6.2
    with:
      name: release-tarball
      path: |
        dist/release-1.0.0.tar
        dist/release.sha256
      if-no-files-found: error
      retention-days: 7
```

The comment records the human-readable version; the SHA is what runs. A pin
without a comment is hard to audit; a tag without a SHA is mutable.

`if-no-files-found: error` turns a silent empty artifact into a failed job.
`retention-days` bounds storage, and it also bounds how long the evidence
exists. Record the artifact digest now; the artifact will expire.

### 4. Make the archive deterministic

A tar contains mtimes, owner IDs, group IDs and directory order. Two builds of
the same tree differ unless all of them are fixed:

```bash
tar --format=gnu \
    --sort=name \
    --mtime=@1700000000 \
    --owner=0 --group=0 --numeric-owner \
    -cf "dist/release-${version}.tar" \
    -C staging "release-${version}"
```

- `--sort=name` fixes entry order.
- `--mtime=@1700000000` fixes timestamps.
- `--owner=0 --group=0 --numeric-owner` fixes ownership.
- `--format=gnu` avoids format-dependent headers.

Gzip would add another variable unless `-n` is used; the lab ships an
uncompressed tar and hashes the bytes directly.

### 5. Print the digest and verify from a fresh extraction

```bash
sha256sum "dist/release-${version}.tar" | tee dist/release.sha256
mkdir -p /tmp/verify && tar -xf "dist/release-${version}.tar" -C /tmp/verify
diff -r "src" "/tmp/verify/release-${version}/src"
```

Verifying the archive you just built is weaker than verifying a fresh
extraction. The lab's `verify_release.sh` extracts, checks the version file,
recomputes the digest and compares.

Stable output from the run:

```text
test=ok version=1.0.0
artifact=built name=release-1.0.0.tar bytes=10240
build_sha256=acc67ade9e9174df216a39387ea51d9ad7516236ce6d60c3423228766122c8a6
verify=ok archive=release-1.0.0.tar version=1.0.0 sha256=acc67ade...
```

### 6. Download the artifact and re-hash it

An upload receipt is not a byte check. Download the artifact and hash the zip:

```bash
curl -L -H "Authorization: Bearer $TOKEN" \
  -o /tmp/release-tarball.zip \
  https://api.github.com/repos/<owner>/<repo>/actions/artifacts/<id>/zip
sha256sum /tmp/release-tarball.zip
unzip -l /tmp/release-tarball.zip
unzip -p /tmp/release-tarball.zip release-1.0.0.tar | sha256sum
```

The recorded run:

| Field | Value |
| --- | --- |
| Repository | `polar421/us-eng-phase10-provenance` (private) |
| Commit | `7bffaa7cc8fbd37728dc867bc2c815a561cf2881` |
| Workflow | `.github/workflows/release.yml`, sha256 `663aa0b4…` |
| Run | `47663367326`, attempt 1, event `workflow_dispatch` |
| Job | `146125734478`, runner `GitHub Actions 1000000115` |
| Runner image | `ubuntu-24.04` version `20261129.29.1` |
| Result | `success`, 13 s wall clock |
| Artifact | `release-tarball`, id `15992633531`, 2,010 bytes |
| Artifact zip digest | `19d28d48d1bb3553fd9f26cdabea3c06db23659c7c1e4f5b078560bf09e69954` |
| Build digest | `acc67ade9e9174df216a39387ea51d9ad7516236ce6d60c3423228766122c8a6` |
| Local builds | two runs, same digest, 10,240 bytes |

The artifact zip digest is not the tar digest. The zip wraps the tar and the
digest file; both hashes belong in the record. Downloading and hashing the zip
is what turns "the upload succeeded" into "the bytes are these".

### 7. Bind the digest to the commit and workflow

A digest without a commit is an orphan. Record:

- repository and commit SHA;
- workflow path and the SHA-256 of the workflow file;
- run id, attempt, job id and runner image;
- artifact name, id, size, expiry and zip digest;
- build digest and local reproduction count;
- the log excerpt and its SHA-256.

The provenance record belongs in `artifacts/hosted-run.json`, and a local
verifier should check the log digest against the archived excerpt. At
page-writing time the lab harness was still being assembled; the run and
artifact facts below were read back from the GitHub API, not inferred. The
excerpt is curated, not the raw job log, and the record says so.

### 8. Know what is still missing for supply-chain provenance

A digest and a run URL are not SLSA provenance. A full chain adds:

- a builder identity attested by the platform (OIDC token, workload identity);
- a signed provenance statement binding inputs, builder and output;
- a transparency log or attestation store;
- a policy that verifies the attestation before deployment.

Phase 9 built a local in-toto/SLSA-shaped statement signed with cosign and a
test key, with `--insecure-ignore-tlog=true`. Phase 10's hosted run has no
signing and no attestation. Do not describe the recorded digest as "signed" or
"attested".

## Failure modes

| Symptom | Mechanism | Detection | Mitigation |
| --- | --- | --- | --- |
| Workflow passes locally, fails hosted | Different image, tools, permissions | Compare step logs and versions | Pin runner label, install pinned tools, test the same commands |
| Artifact bytes differ between runs | mtime, uid/gid, entry order, gzip timestamp | Rebuild twice and compare digests | Deterministic tar flags, `gzip -n`, fixed staging path |
| Tag pin silently changes | Action tag moved or deleted | Diff resolved SHA | Pin by 40-hex commit SHA, comment the version |
| Token can write more than needed | Default permissions | Workflow permissions block, token scopes | `permissions: contents: read`, job-scoped tokens |
| Artifact expired before audit | Retention window | Artifact API returns 410/404 | Record digest, copy artifact to durable storage |
| Upload "succeeds" with no files | Glob matched nothing | `if-no-files-found: error` | Fail the job; assert expected paths |
| Fork PR steals secrets | `pull_request_target` with secrets | Workflow trigger review | Avoid secrets on untrusted triggers; environment protection |
| Runner image drift breaks build | `ubuntu-latest` changes | Run image version in log | Pin `ubuntu-24.04`, record image version |
| Digest checked but not the archive contents | Hash of a file that was never extracted | `verify_release.sh` | Fresh extraction, version check, content diff |
| One green run treated as reproducible | Single observation | No second run or second image | State "one run"; add a matrix before claiming reproducibility |

## Validation

What a local verifier must check before the hosted claim is accepted (the
harness was still being assembled at page-writing time):

- the archived log parses and its SHA-256 matches `hosted-run.json`;
- the workflow is SHA-pinned, dispatch-only and least-privilege;
- the repository tests pass on the local checkout;
- two independent local builds produce the same tar digest;
- the tar digest equals the hosted `build_sha256`;
- the archive extracts and its version file matches `src/version.txt`;
- the artifact metadata (id, size, zip digest, expiry) is internally
  consistent;
- cleanup removes temporary build directories.

The verifier does not re-execute the hosted job; it validates the archived
record and reproduces the digest locally. Recorded hosted facts are in the
table above. The run's five user steps all reported `success`: checkout, test,
package, verify packaged archive and publish release artifact, plus GitHub's
setup, post and completion steps.

The honest boundary:

- **One run, one image, one OS.** No matrix, no repeat run, no image pin beyond
  the label.
- **No signing or attestation.** The digest is recorded, not signed.
- **No deployment.** The artifact is uploaded, not released or deployed.
- **Curated log.** The archived log is an excerpt; the raw log was downloaded
  during the run but is not stored in full.
- **Artifact expiry.** Seven days; after that only the recorded digest remains.
- **No cache, matrix, service container or secret.** Those hosted behaviours are
  untested.
- **Private repository.** No public verification URL; access requires the
  account.

`labs/hosted-ci-provenance` is therefore a real hosted-runner observation with a
local reproducibility check, not a reproducible-build or supply-chain guarantee.

## Sources and related pages

- `workflow_dispatch`:
  <https://docs.github.com/en/actions/using-workflows/events-that-trigger-workflows#workflow_dispatch>.
- Security hardening for GitHub Actions:
  <https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions>.
- Workflow permissions:
  <https://docs.github.com/en/actions/writing-workflows/workflow-syntax-for-github-actions#permissions>.
- Artifacts REST API:
  <https://docs.github.com/en/rest/actions/artifacts>.
- SLSA provenance: <https://slsa.dev/spec/v1.0/provenance>.
- GNU tar reproducibility:
  <https://www.gnu.org/software/tar/manual/html_node/Reproducibility.html>.
- `actions/checkout`: <https://github.com/actions/checkout>.
- `actions/upload-artifact`: <https://github.com/actions/upload-artifact>.
- Phase 9 local CI provenance:
  [../linux-infrastructure/ci-provenance.md](ci-provenance.md).
- CI/CD on Linux: `references/platforms/linux/production-ci-cd-linux.md`.
- Release operations: `references/platforms/linux/production-release-operations.md`.
- Evidence dimensions: [evidence-at-scale.md](../method/evidence-at-scale.md).
- Scale map: [index.md](../operations/scale-index.md).
