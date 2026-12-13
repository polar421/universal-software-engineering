---
title: "CI execution and release provenance: act, hosted-runner boundaries, deterministic artifacts and signed provenance"
topic: "engineering/deployment/ci-provenance"
scope: "How to execute a real GitHub Actions workflow locally with act, prove artifact and cache behaviour, gate releases on failing tests, and bind an artifact to signed in-toto/SLSA-shaped provenance without claiming a hosted runner"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://github.com/nektos/act
  - https://docs.github.com/en/actions
  - https://docs.gitlab.com/ee/ci/yaml/
  - https://www.jenkins.io/doc/book/pipeline/
  - https://slsa.dev/spec/v1.0/provenance
  - https://docs.sigstore.dev/cosign/signing/signing_with_blobs/
related:
  - references/platforms/linux/production-ci-cd-linux.md
  - references/platforms/linux/production-release-operations.md
  - references/platforms/linux/production-deployment-infrastructure.md
  - references/engineering/deployment/container-runtime-parity.md
  - references/engineering/deployment/secure-updates.md
  - references/platforms/linux/infrastructure-index.md
---

# CI execution and release provenance

A workflow file that parses is not a pipeline. A release job that could run is
not a release. A signature over a tag is not a signature over the bytes a user
will install. This page describes the Phase 9 lab that executes a real GitHub
Actions workflow with `act`, proves the artifact digest across repeated runs
and a cache hit, stops the release on a failing test, and signs an
in-toto/SLSA-shaped provenance statement with cosign.

The boundary is stated up front: `act` is a local GitHub-Actions-compatible
runner executing in Docker. No GitHub-hosted runner, GitLab instance or Jenkins
controller was contacted. `hostedRunnerTested` remains zero.

## Workflow

### 1. Decide which CI surface you actually have

| Surface | Evidence class | What it proves |
| --- | --- | --- |
| YAML lint / schema validation | static | syntax and structure only |
| `act` local execution | real runner (local) | jobs ran in a container with the workflow's steps |
| Self-hosted runner registered to GitHub/GitLab | hosted-adjacent | the service scheduled and reported the job |
| Hosted runner (GitHub/GitLab cloud) | hosted | the provider's runner image, cache and logs |
| Jenkins controller + agent | hosted/self-hosted | Jenkins scheduling and plugin behavior |

Do not label `act` as hosted. Do not label a YAML linter as a pipeline run. The
lab keeps three files: the executed GitHub Actions workflow, a statically
validated GitLab CI file and a statically validated Jenkinsfile.

### 2. Pin the runner and the tools

`act` and `cosign` are downloaded to `.tools/` and verified against SHA-256 in
`tools.json`:

```text
tools=ok act=0.2.99 cosign=v2.4.3 checksums=verified key=ready key_mode=0o600
```

The job image is `debian:13-slim`, not GitHub's `ubuntu-latest`. That is a
deliberate, recorded difference: the local runner does not have GitHub's
preinstalled toolset. The workflow uses shell steps only, so it does not depend
on marketplace actions, `actions/checkout`, network access or repository
credentials.

### 3. Make the artifact deterministic before testing reproducibility

The lab builds a gzipped tar with:

- sorted entries,
- zeroed mtime and ownership,
- `gzip -n` (no timestamp or original name),
- a fixed source tree and version.

A repeated build and a clean rebuild both produced the same digest:

```text
artifact=ok sha256=ae5a871293d3641a67658f1328cebc32375b939f0987eef22ee10b5edbe34f34 signed=yes verification=verified cache=miss
reproducible=ok runs=2 sha256_match=yes digest=ae5a871293d3641a67658f1328cebc32375b939f0987eef22ee10b5edbe34f34 cache=miss
```

Reproducibility here is a property of this shell artifact and toolchain, not a
general claim about compilers or package managers. A compiler build can embed
paths, timestamps, hostnames and unordered symbol tables; those must be fixed
separately.

### 4. Test cache correctness, not just a cache hit

The cache key hashes `app/`, `VERSION` and `ci/build.sh`. The first run misses
and writes; the second hits and reuses the archive:

```text
cache=ok first=miss second=hit sha256_match=yes digest=ae5a8712...
```

This is a local content-addressed directory, not `actions/cache`. A real cache
test must show both a miss and a hit, and must prove the hit returns the same
digest. A cache that returns a stale artifact is worse than no cache.

### 5. Gate the release on a failing test

Set `FAIL_TESTS=1` and run the same workflow:

```text
failure=reported exit=1 test=FAIL release_skipped=yes signed_artifacts=absent
```

The test job exits non-zero; the release job never runs; no signature or
provenance file exists. The assertion is on both the exit status and the absence
of release artifacts. A pipeline that reports failure but still publishes is a
release bug.

### 6. Sign the artifact digest, then the provenance

The release job writes a canonical manifest with the artifact name, digest,
size, version and source digest, then signs it. The host verifies the
runner-produced signature:

```text
signed=yes verification=verified
```

The host then creates an in-toto Statement v1 with a SLSA v1-shaped predicate:

```json
{
  "_type": "https://in-toto.io/Statement/v1",
  "subject": [{"name": "release-1.4.0.tar.gz", "digest": {"sha256": "..."}}],
  "predicateType": "https://slsa.dev/provenance/v1",
  "predicate": {
    "buildDefinition": {
      "buildType": "https://example.test/act-local",
      "externalParameters": {"version": "1.4.0"},
      "internalParameters": {"builder": "act-local"},
      "resolvedDependencies": [{"digest": {"sha256": "..."}}]
    },
    "runDetails": {"builder": {"id": "act-local"}, "metadata": {"invocationId": "..."}}
  }
}
```

Canonical JSON is signed with cosign, and verification binds the subject digest
to the artifact. Tampering with either the artifact or the provenance fails:

```text
provenance=verified tamper=artifact_rejected,provenance_rejected
deploy=verified signature=ok policy=ok mismatched_digest=rejected
```

The builder identity is `act-local`. A consumer that trusts it is trusting this
host, not an independent builder. There is no Fulcio identity, Rekor entry or
OIDC token; verification uses `--insecure-ignore-tlog`.

### 7. Enforce a deployment gate

The deploy step verifies the manifest signature, version, size and digest before
copying the artifact. A manifest that is correctly signed but points at a
different digest is rejected. The gate is a local policy check, not Kubernetes
admission control or a package manager's signature policy.

Order matters:

1. parse and canonicalize the manifest;
2. verify the manifest signature over the canonical bytes;
3. verify the artifact signature or the manifest's digest binding;
4. check the digest and size against the artifact;
5. check policy (version, channel, allowed builder);
6. install.

If the digest is checked before the signature, an attacker who can rewrite the
manifest can make a tampered artifact pass the digest check.

### 8. Keep the non-executed CI files static

GitLab CI and the Jenkinsfile are parsed and structurally checked:

```text
gitlab=static-only stages=build,test,release jobs=3 executed=no
jenkins=static-only stages=Build,Test,Release executed=no
```

No GitLab runner or Jenkins controller was contacted. A page that says
"GitLab CI supported" because the YAML parses is overclaiming; the correct
statement is "the pipeline definition is structurally valid; execution was not
tested."

### 9. Keep hosted-runner gaps explicit

The final line is:

```text
hosted_runner_executed=no runner=act-local
```

The lab does not have a hosted run URL, hosted logs, hosted cache, hosted
artifact service or a GitHub Release. If those are required, the next step is to
register a self-hosted runner or use an accessible hosted service, record the
run URL and logs, and rerun the same assertions there. Until then, the local
runner is the strongest available evidence, and it is labelled as local.

## Failure modes

| Symptom | Likely cause | Diagnosis |
| --- | --- | --- |
| `act` cannot find the workflow | wrong working directory or event | `act -l`, run from the repository root |
| Job cannot write the bind mount | container UID mismatch | pass `--container-options --user=<uid>:<gid>` |
| `act` treats `.secrets` as a directory | a directory with that name exists | rename the signing directory |
| Artifact digest changes every run | mtime, gzip timestamp, unsorted tar | fix `tar --mtime`, `--sort=name`, `gzip -n` |
| Cache hit returns a different digest | cache key omits an input | include every build input in the key |
| Release still runs after a failed test | missing `needs`/dependency, `if: always()` | inspect the job graph and conditions |
| cosign verify fails | wrong key, wrong digest, tlog policy | verify with the public key and the exact digest |
| Provenance verifies but digest does not match | manifest signed before final artifact | bind the digest after the artifact is final |
| GitLab/Jenkins "passes" but never ran | static lint only | label it static; register a runner to execute |

## Validation

The lab's nine steps assert:

1. pinned act/cosign downloads with checksum verification and a test key;
2. 15 unit tests for canonical JSON, digest binding, policy and static CI;
3. static validation of the GitHub workflow, GitLab CI and Jenkinsfile;
4. act execution of build, test and release jobs with exit 0 and no hosted
   runner;
5. cache miss then hit with the same digest;
6. clean rebuild with the same digest;
7. signed provenance, artifact/provenance tamper rejection and the deploy gate;
8. a failing test exits 1, skips the release and leaves no signed artifact;
9. cleanup of act containers, dist, cache and key.

### What this does not prove

- **Hosted CI.** No GitHub-hosted runner, run URL, hosted cache or release.
- **GitLab or Jenkins execution.** Static validation only.
- **Runner-image parity.** `debian:13-slim` is not `ubuntu-latest`; preinstalled
  tools and permissions differ.
- **Marketplace actions.** `actions/checkout`, `actions/cache` and
  `actions/upload-artifact` were not executed.
- **General build reproducibility.** Only the shell artifact is proven
  deterministic.
- **Trusted provenance.** The builder is self-asserted; there is no Fulcio,
  Rekor, OIDC or independent verification service.
- **Deployment.** The gate is a local policy check, not an orchestrator or
  admission controller.
- **Performance or cost.** No duration, throughput or cost benchmark.

## Security notes

- The signing key is generated locally with an empty passphrase, stored at
  `0600`, never printed and removed by cleanup. It is a test key.
- `cosign verify-blob --insecure-ignore-tlog=true` skips transparency-log
  verification. That is recorded; a production chain needs Rekor/Fulcio or an
  equivalent trust root.
- The provenance is self-asserted by the local runner. A compromised host can
  re-sign altered bytes; provenance is not a defense against a compromised
  builder.
- The workflow uses no third-party actions, so act does not execute marketplace
  code or need repository credentials.
- The deployment gate rejects a mismatched digest, but it does not protect
  against a compromised manifest signing key.
- No secret is placed in the workspace; the test key is the only sensitive
  material and is removed.

## Sources and related pages

- act: <https://github.com/nektos/act>.
- GitHub Actions: <https://docs.github.com/en/actions>.
- GitLab CI YAML: <https://docs.gitlab.com/ee/ci/yaml/>.
- Jenkins Pipeline: <https://www.jenkins.io/doc/book/pipeline/>.
- SLSA provenance: <https://slsa.dev/spec/v1.0/provenance>.
- cosign blob signing: <https://docs.sigstore.dev/cosign/signing/signing_with_blobs/>.
- Phase 8 CI/CD: `references/platforms/linux/production-ci-cd-linux.md`.
- Release operations: `references/platforms/linux/production-release-operations.md`.
- Secure updates: [secure-updates.md](secure-updates.md).
- Container parity, including digest-pinned rollback:
  [container-runtime-parity.md](container-runtime-parity.md).
- Infrastructure map: [index.md](../../platforms/linux/infrastructure-index.md).
