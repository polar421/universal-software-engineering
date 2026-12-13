---
title: "Linux-first CI/CD: local pipelines, runners, artifacts and rollback"
topic: "platforms/linux/production-ci-cd-linux"
scope: "Design and execute a Linux-first CI/CD pipeline with local runners, GitHub Actions, GitLab CI and Jenkins, reproducible builds, caching, artifacts, signing, security checks, deployment validation and rollback automation"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.github.com/en/actions
  - https://docs.gitlab.com/ee/ci/
  - https://www.jenkins.io/doc/book/pipeline/
  - https://www.jenkins.io/doc/book/using/using-agents/
  - https://slsa.dev/
  - https://reproducible-builds.org/docs/
  - https://docs.docker.com/build/cache/
related:
  - references/engineering/deployment/ci-cd-and-release.md
  - references/engineering/production/ci-cd-platforms.md
  - references/engineering/production/build-artifacts-provenance.md
  - references/platforms/linux/production-deployment-infrastructure.md
  - labs/linux-ci-pipeline/README.md
---

# Linux-first CI/CD

CI/CD is the automation that turns a commit into a tested, identifiable artifact
and a reversible deployment. It is not the YAML file. A workflow that has never
run is configuration. A local pipeline that executes the same stages is real
evidence, even when no hosted runner is available.

The Linux-first principle is simple: make the pipeline runnable on a Linux
workstation or a self-hosted Linux runner without requiring a paid service. The
same stages should map to GitHub Actions, GitLab CI and Jenkins, but the local
driver is the executable reference.

## Workflow

1. Define stages: checkout, toolchain setup, build, unit/integration tests,
   artifact/package, security checks, deploy validation, release, rollback.
2. Make the build reproducible: pinned toolchain, locked dependencies, fixed
   source revision, deterministic timestamps and sorted archive entries where
   possible.
3. Run the pipeline locally first. A hosted workflow that mirrors a local script
   is easier to debug than a workflow-only implementation.
4. Cache dependencies and build outputs by a key that includes the lockfile and
   toolchain version. Never cache secrets or mutable global state.
5. Produce artifacts with a version, checksum, SBOM and provenance. Upload only
   files you intend to publish.
6. Gate on tests, static checks and security findings. Fail closed; do not turn
   a failing check into a warning to make the pipeline green.
7. Deploy to a staging or local target, run a health/functional probe, then
   promote or roll back. A deploy job that only prints a URL is not a deployment.
8. Record the artifact digest and the deployed digest; they must match.
9. Clean up runners, containers and temporary credentials. Do not leave a
   privileged runner or a writable workspace behind.

## Local pipeline

A local driver can be a shell script with explicit stages:

```bash
set -euo pipefail
VERSION=1.1.0
make clean
make test
make VERSION="$VERSION"
tar --sort=name --mtime='UTC 2020-01-01' \
    --owner=0 --group=0 --numeric-owner \
    -czf "dist/app-$VERSION.tar.gz" -C stage .
sha256sum "dist/app-$VERSION.tar.gz" > "dist/app-$VERSION.sha256"
make install DESTDIR="$PWD/deploy/candidate" PREFIX=/usr
./deploy/candidate/usr/bin/app --selftest
```

The pipeline should also test a failure path: inject a failing selftest, confirm
the gate exits nonzero, and confirm the previous installed candidate is still
intact. A rollback path that has never been exercised is not automation.

## GitHub Actions

A minimal Linux job:

```yaml
name: ci
on: [push, pull_request]
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-go@v5
        with:
          go-version-file: go.mod
      - run: make test
      - run: make package
      - uses: actions/upload-artifact@v4
        with:
          name: app-linux-amd64
          path: dist/
```

Pin action major versions and, for high-assurance supply chains, pin commit
SHAs. Use `permissions:` to reduce the token scope. Do not run untrusted pull
requests on a self-hosted runner with repository secrets. `ubuntu-latest` is a
hosted runner; a local `act` run is not equivalent to GitHub's infrastructure
and often cannot reproduce its image or network.

A matrix can cover distributions with containers:

```yaml
strategy:
  matrix:
    image: [debian:13-slim, fedora:43, archlinux:latest]
```

A container job proves the userspace, not the distribution kernel or systemd.
Keep native Linux and containerised results in separate jobs.

## GitLab CI

```yaml
stages: [build, test, package]
build:
  image: gcc:14
  script:
    - make
    - make test
  artifacts:
    paths: [dist/]
    expire_in: 1 week
```

GitLab runners can be shell, Docker, Kubernetes or SSH executors. The executor
changes what the job proves. A Docker executor shares the host kernel; a shell
runner uses the host's full environment and is harder to isolate. Use protected
variables for secrets, mask them in logs and do not expose them to fork
pipelines. Cache `~/.cache` or the project's dependency directory with a key
that includes the lockfile.

## Jenkins

A declarative pipeline:

```groovy
pipeline {
  agent { label 'linux' }
  options { timestamps(); disableConcurrentBuilds() }
  stages {
    stage('Build') { steps { sh 'make' } }
    stage('Test') { steps { sh 'make test' } }
    stage('Package') { steps { sh 'make package' } }
  }
  post {
    always { archiveArtifacts artifacts: 'dist/**', fingerprint: true }
  }
}
```

Jenkins agents need a controlled workspace, toolchain and credentials binding.
Do not run a Jenkins controller as root with the Docker socket mounted. Use
`withCredentials` for secrets and clean the workspace (`cleanWs()`) to avoid
cross-build contamination. A Jenkinsfile that passes a syntax check has not
executed; a real controller and agent are required for that evidence.

## Caching and reproducibility

Cache keys should include:

- lockfile hash;
- toolchain/runtime version;
- OS image or container digest;
- build flags;
- source revision only for incremental caches, not for correctness.

A cache hit must not change the output. Test a clean build and a cached build,
then compare the artifact digest. If timestamps, file ordering, absolute paths
or network access make the build non-reproducible, record that rather than
claiming bit-for-bit reproducibility. `SOURCE_DATE_EPOCH` helps tools that honor
it; it does not make every compiler or archive deterministic.

## Artifacts and provenance

Every artifact should have:

- name, version and target platform;
- SHA-256 checksum;
- SBOM or dependency inventory;
- build log with toolchain versions;
- source commit/revision;
- signature where the ecosystem supports it;
- retention and access policy.

Generate an SBOM with the ecosystem's tool (for example `syft`, `cyclonedx` or a
language-native command) if available. Do not upload build directories,
`.git`, secrets, source maps or test caches. Verify the uploaded artifact by
downloading it and checking its digest; a successful upload API call is not
proof of a usable artifact.

## Security checks

Minimum gates:

- dependency vulnerability scan with a documented severity policy;
- secret scan (including generated files and CI logs);
- static analysis/lint appropriate to the language;
- container image scan if shipping an image;
- signature/provenance verification for release artifacts;
- least-privilege CI token and no long-lived cloud keys;
- untrusted-code isolation for pull requests.

A scanner that is not pinned or whose database is stale produces noise. Record
the tool version and policy. Do not silently ignore a high-severity finding; if
it is a false positive, document the rationale and expiry.

## Deployment validation and rollback

A deployment job should:

1. resolve the artifact by digest, not by a mutable tag;
2. deploy to a staging/local target;
3. wait for health and run a functional probe;
4. promote only if the probe passes;
5. keep the previous release available;
6. roll back on failure and verify the old version serves.

The rollback step must be part of the pipeline, not a manual note. Test it with a
deliberately broken candidate. A pipeline that can deploy but not roll back is
only half automated.

## Failure modes

| Symptom | Check | Likely cause |
| --- | --- | --- |
| Works locally, fails in CI | toolchain/image/digest, env | unpinned dependency or path |
| Cache hit produces wrong artifact | cache key, clean build | stale object or generated file |
| Artifact differs between runs | timestamps, ordering, paths | non-reproducible build |
| Secrets appear in logs | masking, command echo | secret passed on CLI or printed |
| Fork PR has secrets | workflow trigger/permissions | unsafe pull-request target |
| Deploy succeeds but app 500s | post-deploy probe, logs | health check too shallow |
| Rollback redeploys bad image | tag vs digest, previous artifact | mutable tag or missing artifact |
| Hosted runner unavailable | local pipeline | provider dependency |

## Validation

A local CI lab should show both success and failure:

```text
artifact=ok sha256_verified=yes
smoke=ok health=200 version=1.1.0
rollback=ok restored=app 1.0.0
pipeline=ok version=1.1.0 rollback=1.0.0
selftest=failed failures=1 version=1.1.0
gate=rejected previous=app 1.0.0 preserved=yes
config=ok files=3 hosted_runner_executed=no
```

The last line prevents configuration files from being counted as hosted
execution. The local pipeline is real; GitHub/GitLab/Jenkins are validated
configuration unless a runner actually ran them.

## Sources and related pages

- GitHub Actions, GitLab CI and Jenkins pipeline documentation.
- SLSA for artifact provenance concepts.
- Reproducible Builds for deterministic build practices.
- Docker build cache documentation.
- Related: `references/engineering/deployment/ci-cd-and-release.md`,
  `references/engineering/production/ci-cd-platforms.md`,
  `references/engineering/production/build-artifacts-provenance.md`,
  `references/platforms/linux/production-deployment-infrastructure.md`.
- Executed evidence: `labs/linux-ci-pipeline/README.md`.
