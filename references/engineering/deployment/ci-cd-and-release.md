---
title: "CI/CD and release engineering: pipelines that produce evidence, not just artifacts"
topic: "engineering/deployment/ci-cd-and-release"
scope: "Designing build and test pipelines, multi-platform matrices, secret handling, signing, release automation and rollback"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://docs.github.com/en/actions
  - https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/about-security-hardening-with-openid-connect
  - https://docs.gitlab.com/ci/
  - https://www.jenkins.io/doc/book/pipeline/
  - https://slsa.dev/
  - https://reproducible-builds.org/docs/
  - https://semver.org/
related:
  - references/engineering/deployment/packaging-and-updates.md
  - references/platforms/cross-platform/build-and-test-matrix.md
  - references/engineering/testing/testing.md
  - references/engineering/security/quality-security.md
---

# CI/CD and release engineering

Continuous integration is not "a YAML file that runs tests". It is the system
that decides whether a change is allowed to become a release, and it is the only
place where every supported platform can be built and exercised on every change.
A pipeline that is slow, flaky, over-privileged or unable to reproduce a release
is worse than no pipeline, because it teaches the team to ignore red builds.

## When to use this page

- Adding CI to a project that has none, or replacing a fragile pipeline.
- A build passes locally but fails in CI, or the reverse.
- Designing a matrix for Linux, Windows and macOS artifacts.
- Moving signing keys or registry credentials into CI safely.
- Automating version bumps, changelogs, tags and publication.
- Deciding what must block a merge and what may run nightly.

Packaging formats themselves: `references/engineering/deployment/packaging-and-updates.md`.
Cross-compilation mechanics: `references/platforms/cross-platform/build-and-test-matrix.md`.
What to test: `references/engineering/testing/testing.md`.

## Contents

- [Pipeline model](#pipeline-model)
- [GitHub Actions](#github-actions)
- [GitLab CI](#gitlab-ci)
- [Jenkins](#jenkins)
- [Gitea and Forgejo](#gitea-and-forgejo)
- [Runners, secrets and supply chain](#runners-secrets-and-supply-chain)
- [Release automation](#release-automation)
- [Rollback and recovery](#rollback-and-recovery)
- [Failure modes](#failure-modes)
- [Verification](#verification)

## Pipeline model

Order stages by the cost of finding the defect, not by tradition.

| Stage | Runs on | Target duration | Blocks merge |
| --- | --- | --- | --- |
| Format and lint | Every push | < 2 min | Yes, if the project enforces style |
| Typecheck / compile | Every push | < 5 min | Yes |
| Unit tests | Every push | < 10 min | Yes |
| Integration tests | Every push or merge queue | < 20 min | Yes |
| Build for each target OS | Every push to main, every release tag | < 30 min | Release only |
| End-to-end / GUI tests | Merge queue or nightly | 15–60 min | Merge queue, if stable |
| Packaging and installer smoke test | Release tag | 30–60 min | Release only |
| Signing, notarisation, publication | Release tag, protected environment | 30 min | Release only |

Four properties matter more than the specific tool:

1. **Determinism.** Pin toolchains and dependencies (`rust-toolchain.toml`,
   `global.json`, `.nvmrc`, lockfiles, container image digests). An unpinned CI
   is an intermittent generator.
2. **Cache correctness.** Cache keys must include the lockfile and toolchain
   version. A stale cache that hides a broken dependency is worse than a slow
   build. Never cache build outputs you also publish without rebuilding them.
3. **Least privilege.** The default token should be read-only. Elevate only the
   job that needs write access, and prefer short-lived OIDC credentials over
   long-lived secrets.
4. **One definition of "green".** The same commands run locally and in CI. A CI
   script that wraps a different command than developers run will drift.

### Merge queue versus branch protection

Branch protection with required checks is the minimum. A merge queue (GitHub
merge queue, GitLab merge trains, Bors-style bots) tests the *combined* result
of the queue rather than each PR against an aging main branch. Use it when main
moves more than a few times a day and semantic conflicts are plausible.

## GitHub Actions

### A complete multi-platform workflow (compiled application)

```yaml
name: ci
on:
  push:
    branches: [main]
  pull_request:
  workflow_dispatch:

permissions:
  contents: read

concurrency:
  group: ci-${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true

env:
  CARGO_TERM_COLOR: always

jobs:
  check:
    name: test (${{ matrix.os }})
    strategy:
      fail-fast: false
      matrix:
        os: [ubuntu-latest, windows-latest, macos-latest]
    runs-on: ${{ matrix.os }}
    steps:
      - uses: actions/checkout@v4
        with:
          persist-credentials: false
      - uses: dtolnay/rust-toolchain@stable
        with:
          components: rustfmt, clippy
      - uses: Swatinem/rust-cache@v2
        with:
          key: ${{ matrix.os }}
      - name: Format
        if: runner.os == 'Linux'
        run: cargo fmt --all -- --check
      - name: Clippy
        run: cargo clippy --all-targets --all-features -- -D warnings
      - name: Test
        run: cargo test --all-features --locked
      - name: Build release binary
        run: cargo build --release --locked
      - uses: actions/upload-artifact@v4
        if: github.event_name != 'pull_request'
        with:
          name: app-${{ runner.os }}-${{ runner.arch }}
          path: |
            target/release/myapp
            target/release/myapp.exe
          if-no-files-found: error
          retention-days: 14
```

`persist-credentials: false` stops the checkout token from being left in the
repository config, where a later step could push with it. `--locked` makes the
build fail when `Cargo.lock` would change, which is exactly the drift CI exists
to catch. `--all-features` prevents feature-gated code from rotting.

### A web workflow

```yaml
name: web
on: [push, pull_request]
permissions:
  contents: read
jobs:
  verify:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version: 26
          cache: npm
      - run: npm ci
      - run: npm run lint
      - run: npx tsc --noEmit
      - run: npm test -- --run
      - run: npm run build
      - uses: actions/upload-artifact@v4
        with:
          name: web-dist
          path: dist/
          retention-days: 7
```

`npm ci` installs exactly the lockfile. `npm install` may rewrite it and is the
wrong command in CI. Build on a clean checkout, not on cached `node_modules`
from a previous commit.

### Caching rules that do not lie

- Key caches on the dependency manifest **and** the lockfile hash.
- Do not cache `target/` across operating systems or Rust toolchain versions.
- Do not cache anything that contains credentials or environment-specific paths.
- Treat a cache as an optimisation only: the job must still pass with an empty
  cache. Periodically test that by bumping the key version.

### OIDC instead of long-lived cloud keys

```yaml
permissions:
  id-token: write
  contents: read
steps:
  - uses: aws-actions/configure-aws-credentials@v4
    with:
      role-to-assume: arn:aws:iam::123456789012:role/ci-release
      aws-region: eu-central-1
```

The cloud role trusts the repository, branch and workflow through the OIDC
subject claim. No static access key exists to leak. Apply the same pattern with
GitHub's own artifact attestations and with package registries that support
trusted publishing.

## GitLab CI

The equivalent pipeline, with the same cache and stage discipline:

```yaml
stages: [check, build]

default:
  image: rust:1
  before_script:
    - rustc --version && cargo --version

cache:
  key:
    files: [Cargo.lock]
    prefix: $CI_JOB_NAME
  paths: [.cargo/, target/]

check:
  stage: check
  script:
    - cargo fmt --all -- --check
    - cargo clippy --all-targets --all-features -- -D warnings
    - cargo test --all-features --locked

build-linux:
  stage: build
  script:
    - cargo build --release --locked
  artifacts:
    paths: [target/release/myapp]
    expire_in: 2 weeks
```

GitLab specifics worth knowing: `rules:` replaces `only/except`; `needs:` turns
the stage graph into a DAG so independent jobs start immediately; protected
variables are only exposed on protected branches/tags; masked variables must
meet character rules to be masked in logs. Use `id_tokens:` for OIDC.

## Jenkins

Declarative pipeline, with the parts that are usually forgotten:

```groovy
pipeline {
  agent { docker { image 'rust:1' } }
  options {
    timestamps()
    disableConcurrentBuilds(abortPrevious: true)
    timeout(time: 45, unit: 'MINUTES')
  }
  stages {
    stage('Check') {
      steps {
        sh 'cargo fmt --all -- --check'
        sh 'cargo clippy --all-targets --all-features -- -D warnings'
        sh 'cargo test --all-features --locked'
      }
      post { always { junit 'target/junit.xml' } }
    }
    stage('Package') {
      when { buildingTag() }
      steps { sh './scripts/package.sh' }
    }
  }
  post {
    failure { mail to: 'team@example.com', subject: "FAILED: ${env.JOB_NAME} ${env.BUILD_NUMBER}" }
  }
}
```

Jenkins is durable and self-hosted, which is its advantage and its risk: plugins
and agents are a supply-chain surface. Keep Jenkins updated, pin plugin
versions, run builds in containers, and never expose the controller to pull
requests from forks with credentials available.

## Gitea and Forgejo

Both implement GitHub-Actions-compatible workflows with `runs-on: docker` or
host labels. Most Actions work, but marketplace actions that assume GitHub APIs
(checks, artifacts, OIDC) may not. Prefer explicit shell steps and `actions/checkout`
alternatives provided by the platform. Internal registries and runner labels are
configured per instance, so read the instance documentation rather than copying
a GitHub workflow verbatim.

## Runners, secrets and supply chain

| Risk | Control |
| --- | --- |
| Malicious PR reads secrets | Do not expose secrets to `pull_request` from forks; use `pull_request_target` only with extreme care and never check out untrusted code with secrets present |
| Long-lived cloud keys leak | OIDC federation with narrow subject conditions |
| Compromised third-party action | Pin actions by commit SHA, prefer first-party actions, review the action's `action.yml` |
| Build host persists between jobs | Ephemeral runners or containers; clean workspace |
| Artifact tampering | Attestations/provenance (SLSA), signed checksums, immutable storage |
| Log leakage | Mask secrets, avoid `set -x` around credentials, never print environment dumps |
| Registry token scope | One token per registry, push-only where possible, rotated |

Secrets belong in the CI secret store, not in the repository and not in a
`.env` committed "temporarily". Signing keys are the highest-value secret in the
pipeline: use a hardware-backed or hosted signing service where possible, and
keep the key off developer machines.

## Release automation

A release should be a tag push that produces the same artifacts every time.

```text
tag v1.4.0
  -> verify the tag is on main and CI is green
  -> build all platform artifacts from the tag
  -> run smoke tests on the packaged artifacts
  -> sign and checksum
  -> generate changelog from commits/PRs
  -> publish to registries/stores
  -> attach artifacts and provenance to the release
  -> deploy to staging, then production with approval
```

### Semantic versioning

`MAJOR.MINOR.PATCH`: breaking, additive, fix. Pre-release identifiers
(`1.4.0-rc.1`) sort before the release; build metadata (`+sha`) is ignored for
precedence. For applications, SemVer is a communication tool, not a contract;
for libraries it is a contract users depend on. In `0.y.z`, the minor version is
the compatibility boundary — say so in the README rather than pretending 0.x is
stable.

### Changelog rules

Write for users, not for git. Group by Added, Changed, Deprecated, Removed,
Fixed, Security. Link the PR or issue. State migrations and deprecations
explicitly. A changelog generated purely from commit subjects is a draft, not a
release note.

### Publishing

- PyPI/npm/crates.io: use trusted publishing or a scoped token; publish from a
  protected tag job; run `npm publish --provenance` where supported.
- Container registries: tag immutably by digest; avoid deploying `latest`.
- Mobile stores: signing identities and provisioning profiles are secrets;
  automate upload but keep the release notes and rollout percentage explicit.
- Desktop stores: MSIX/Store submission and notarisation have their own review
  latency; schedule it, do not discover it on release day.

## Rollback and recovery

Every release plan needs a rollback that is faster than the forward fix.

| Artifact | Rollback mechanism | Trap |
| --- | --- | --- |
| Container | Redeploy previous digest | `latest` tag makes "previous" unknowable |
| Web app | Blue/green or previous build artifact | Database migrations may not be reversible |
| Desktop installer | Previous version installer, or MSIX downgrade rules | Some installers refuse downgrades |
| Mobile app | Staged rollout halt; store rollback is not instant | Users who updated cannot go back |
| Library | Yank the version, publish a patch | Consumers may already have pinned it |

Database migrations are the hard part: expand-migrate-contract (add nullable
column, dual-write, backfill, switch reads, remove old) keeps the previous
application version working during rollback. A migration that drops a column in
the same release as the code change removes the rollback path.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Works locally, fails in CI | Unpinned toolchain, missing system library, case-sensitive filesystem | Pin versions, install deps explicitly, test on Linux |
| Works in CI, fails locally | CI cache masks a missing dependency; different env vars | Reproduce with a clean container and the same commands |
| Intermittent test failures | Shared state, time/order dependence, port collisions | Isolate tests, inject clocks, allocate ports dynamically |
| Builds take 40 minutes | No cache, serial stages, building all targets on every push | Cache dependencies, use `needs:`, build targets only on tags |
| Release artifact differs from tested artifact | Packaging rebuilds from source with different flags | Build once, package the exact bytes, test the package |
| Secrets appear in logs | `set -x`, debug output, error dumps | Mask, remove, rotate the leaked secret |
| Tag not reproducible | Build uses `HEAD` instead of the tag; submodules unpinned | Check out the tag, pin submodules, record commit SHA |
| Windows build passes but installer fails | Missing VC++ runtime, wrong architecture, per-user vs per-machine | Test the installer on a clean VM; declare prerequisites |

## Verification

```bash
# The pipeline definition is valid before you push it
npx --yes action-validator .github/workflows/ci.yml   # GitHub Actions schema check

# A release artifact is what you think it is
sha256sum dist/*.tar.gz
cosign verify-blob --signature dist/app.tar.gz.sig --certificate-identity-regexp ... dist/app.tar.gz

# A container is reproducible enough to inspect
docker image inspect registry.example.com/app@sha256:<digest> --format '{{.RepoDigests}}'
```

Before calling a pipeline done: trigger it on a branch, confirm the failing path
fails (break a test deliberately once), confirm the cache is optional, confirm
the release job cannot run without the protected environment, and confirm the
artifact installs on a machine that has never had the toolchain.

## Related

- `references/engineering/deployment/packaging-and-updates.md` — what to publish and how it updates.
- `references/platforms/cross-platform/build-and-test-matrix.md` — cross-compilation and per-OS runners.
- `references/engineering/security/quality-security.md` — supply-chain controls in depth.
- `references/engineering/testing/testing.md` — which tests deserve to block a merge.

## Sources

- <https://docs.github.com/en/actions>
- <https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/about-security-hardening-with-openid-connect>
- <https://docs.gitlab.com/ci/>
- <https://www.jenkins.io/doc/book/pipeline/>
- <https://slsa.dev/>
- <https://reproducible-builds.org/docs/>
- <https://semver.org/>

