---
title: "CI/CD platforms: GitHub Actions, GitLab CI, Jenkins, Buildkite and Azure Pipelines"
topic: "engineering/production/ci-cd-platforms"
scope: "Choose, structure, secure and migrate a CI/CD platform; understand runner and executor models, provider syntax, caching, matrices, secrets and the boundary between local evidence and hosted execution"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.github.com/en/actions/using-workflows/workflow-syntax-for-github-actions
  - https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/about-security-hardening-with-openid-connect
  - https://docs.github.com/en/actions/hosting-your-own-runners/managing-self-hosted-runners/about-self-hosted-runners
  - https://docs.gitlab.com/ee/ci/yaml/
  - https://docs.gitlab.com/runner/executors/
  - https://www.jenkins.io/doc/book/pipeline/syntax/
  - https://www.jenkins.io/doc/book/security/
  - https://buildkite.com/docs/pipelines/defining-steps
  - https://learn.microsoft.com/en-us/azure/devops/pipelines/yaml-schema/
  - https://learn.microsoft.com/en-us/azure/devops/pipelines/security/overview
related:
  - references/engineering/repository/ci-cd-release.md
  - references/engineering/production/build-artifacts-provenance.md
  - references/engineering/production/deployment-strategies.md
  - references/engineering/deployment/ci-cd-and-release.md
---

# CI/CD platforms

A CI/CD platform is an execution environment with an audit trail, not a YAML
validator. The same pipeline can be sound on one provider and unsafe on another
because runners are persistent instead of ephemeral, because a secret is exposed
to pull-request code, or because a cache crosses a trust boundary. Provider
syntax matters, but the execution and permission models matter more.

This page owns **platform mechanics**: how five common systems schedule work,
isolate jobs, inject credentials, cache dependencies and expose hosted evidence.
The delivery contract, stage ordering and artifact promotion are in
`references/engineering/repository/ci-cd-release.md`; read that first if the question is
what a pipeline must prove. Read this page when the question is how a platform
proves it, and where the platform can lie to you.

## Contents
- [Workflow](#workflow)
- [1. The execution model is the architecture](#1-the-execution-model-is-the-architecture)
- [2. Provider comparison](#2-provider-comparison)
- [3. GitHub Actions](#3-github-actions)
- [4. GitLab CI](#4-gitlab-ci)
- [5. Jenkins](#5-jenkins)
- [6. Buildkite](#6-buildkite)
- [7. Azure Pipelines](#7-azure-pipelines)
- [8. Keep pipeline logic portable](#8-keep-pipeline-logic-portable)
- [9. Identity, secrets and OIDC](#9-identity-secrets-and-oidc)
- [10. Caches and matrices](#10-caches-and-matrices)
- [11. Self-hosted runners](#11-self-hosted-runners)
- [12. Hosted versus local evidence](#12-hosted-versus-local-evidence)
- [13. Selecting and migrating a platform](#13-selecting-and-migrating-a-platform)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)

## Workflow
1. **Write the evidence contract.** Name the required checks, artifacts,
   environments, approvers and audit records before choosing syntax.
2. **Choose the isolation boundary.** Hosted ephemeral VM, container job,
   Kubernetes pod, or persistent agent; this decides what can leak between jobs.
3. **Define identity.** Which workload identity does each job receive, what can
   it read, and what can it deploy? Prefer short-lived federation.
4. **Put logic in versioned scripts.** Keep YAML a thin adapter calling `make`,
   `just` or repository scripts that behave the same locally.
5. **Make dependencies and caches explicit.** Pin toolchains and lockfiles; key
   caches by every input that changes the output.
6. **Run the smallest evidence locally.** Only provider behavior needs a hosted
   run; unit tests, lint and packaging should not.
7. **Execute on the provider for provider claims.** Permissions, OIDC, runner
   labels, retention, approvals and network policy are hosted evidence.
8. **Record the run.** Workflow revision, run ID, commit, runner image, artifact
   digest, approvals and failure logs belong with the release.

## 1. The execution model is the architecture
| Property | Ephemeral hosted runner | Container job | Persistent self-hosted agent |
| --- | --- | --- | --- |
| Workspace after job | destroyed | destroyed or runtime-defined | often persists |
| Installed tools | fresh image | image-defined | drift accumulates |
| Network position | provider network | job network | often inside private network |
| Untrusted PR safety | designed for it | depends on isolation | dangerous without hardening |
| Reproducibility | image/toolchain pin | image digest pin | host state is an input |
| Debug access | logs/artifacts | logs/exec | direct shell, easy to contaminate |

A persistent agent is not automatically unsafe, but it changes the threat model.
A job that writes to `$HOME`, installs a global package, leaves a Docker daemon
socket mounted, or reuses a workspace can affect the next job. Treat a
self-hosted runner as production infrastructure: patch it, restrict who can
schedule onto it, isolate untrusted repositories, and rebuild it after suspicious
behavior.

Hosted runners are not magic. A hosted VM may reach public internet and cloud
metadata endpoints; a workflow with `id-token: write` can mint credentials unless
the cloud trust policy restricts repository, branch, environment and subject.

## 2. Provider comparison
| Concern | GitHub Actions | GitLab CI | Jenkins | Buildkite | Azure Pipelines |
| --- | --- | --- | --- | --- | --- |
| Config | `.github/workflows/*.yml` | `.gitlab-ci.yml` | `Jenkinsfile` | `pipeline.yml` | `azure-pipelines.yml` |
| Unit | workflow→job→step | pipeline→stage→job | pipeline→stage→step | pipeline→step | pipeline→stage→job→step |
| Default execution | hosted VM/container | GitLab Runner executor | controller schedules agent | agent runs job | hosted or self-hosted agent |
| Self-hosted | runner labels | runner tags/executors | agents/labels | agent queues | pools/capabilities |
| Reusable unit | reusable workflow/action | `include`, `extends` | shared library | plugin/dynamic pipeline | templates |
| Secret store | repo/environment secrets | masked/protected variables | credentials/plugins | agent hooks/plugins | variable groups/Key Vault |
| OIDC | yes | `id_tokens` | plugin-dependent | agent/plugin-dependent | workload identity federation |
| Approvals | environments/rulesets | protected environments | input/approval plugins | block steps/teams | environments/checks |
| Cache | `actions/cache` | `cache:` | plugin/workspace | plugin/agent | `Cache@2` |
| Artifacts | artifact upload/download | `artifacts:` | archive/plugin | artifact plugin | pipeline artifact |
| Audit | run/audit logs | job logs/audit events | controller logs | build logs | run/audit logs |

The table is a map, not a scorecard. A platform with every feature can be
misconfigured; a simpler platform with ephemeral jobs and short-lived identity
may be safer.

## 3. GitHub Actions
A workflow is triggered by events, a schedule or manual dispatch. Jobs normally
run on GitHub-hosted runners; `runs-on` can select a label or runner group.

```yaml
on: { push: { tags: ["v*"] } }
permissions: { contents: read, id-token: write, packages: write }
concurrency: { group: "release-${{ github.ref }}", cancel-in-progress: false }
jobs:
  build:
    runs-on: ubuntu-24.04
    timeout-minutes: 30
    steps:
      - uses: actions/checkout@v4
        with: { persist-credentials: false }
      - uses: actions/setup-node@v4
        with: { node-version-file: .nvmrc, cache: npm }
      - run: npm ci --ignore-scripts && npm test
      - run: ./scripts/build-artifact.sh
      - uses: actions/upload-artifact@v4
        with: { name: candidate, path: dist/, if-no-files-found: error }
```

Key details:

- `permissions` is a ceiling for the job token; default to read-only. Grant
  `id-token: write` only to jobs that need OIDC.
- Environments add protection rules and environment-scoped secrets. An approval
  does not prove that the artifact is the tested digest.
- Reusable workflows and composite actions reduce duplication; review the called
  workflow as privileged code.
- `pull_request_target` runs with base-repository privileges and secrets. It is a
  common exfiltration path when it checks out untrusted PR code. Prefer
  `pull_request` and a separate privileged workflow consuming a verified artifact.
- Caches are not a security boundary. Fork PRs should not populate caches
  restored by protected branches.
- Hosted images change. Pin the OS label and install tool versions from
  lockfiles; do not rely on "whatever is preinstalled".
- An OIDC trust policy must constrain repository, branch/environment and
  audience. Trusting any workflow in the organization lets a low-privilege repo
  assume production.

## 4. GitLab CI
GitLab pipelines live in `.gitlab-ci.yml`; a GitLab Runner claims jobs by tags
and executes them with an executor. The executor is part of the security model:

| Executor | Isolation | Risk |
| --- | --- | --- |
| Shell | host account only | workspace and credentials persist |
| Docker | container per job | socket/privileged flags break isolation |
| Kubernetes | pod per job | cluster RBAC/service account scope |
| SSH | remote host | persistent host state |
| Custom | implementation-defined | review like code |

```yaml
stages: [verify, build, deploy]
verify:
  stage: verify
  image: node:24-bookworm-slim
  script: [npm ci --ignore-scripts, npm test]
  cache:
    key: { files: [package-lock.json] }
    paths: [.npm/]
  artifacts:
    when: always
    reports: { junit: reports/junit.xml }
build:
  stage: build
  needs: [verify]
  script: [./scripts/build-artifact.sh]
  artifacts: { paths: [dist/], expire_in: 14 days }
deploy:
  stage: deploy
  needs: [build]
  environment: { name: staging, url: https://staging.internal }
  rules: [{ if: '$CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH', when: manual }]
  script: [./scripts/deploy.sh "$CI_COMMIT_SHA"]
```

Key details:

- `rules` replaces `only/except`; mixing them creates surprising pipelines.
- `needs` builds a DAG, but artifacts must be declared on the producing job.
- Protected variables are available only on protected branches/tags. Masking
  hides logs, not exfiltration; never expose production variables to untrusted
  code.
- `id_tokens` supplies OIDC JWTs. Configure audience and cloud trust conditions;
  a token for staging should not deploy production.
- `resource_group` serializes deployments; it is concurrency control, not a
  correctness proof.
- The Docker executor may mount the host Docker socket, effectively granting
  root on the host. Do not run untrusted work on privileged runners.
- Artifacts are evidence/outputs; caches are optimizations and may be missing.

## 5. Jenkins
Jenkins is a controller/agent system with a plugin ecosystem: flexible, and easy
to make non-reproducible. Prefer Declarative Pipeline for new work.

```groovy
pipeline {
  agent { label 'linux-x64 && docker' }
  options { timeout(time: 30, unit: 'MINUTES'); disableConcurrentBuilds() }
  stages {
    stage('Verify') { steps { sh 'make verify'; junit 'reports/**/*.xml' } }
    stage('Build') {
      steps { sh './scripts/build-artifact.sh'; archiveArtifacts artifacts: 'dist/**', fingerprint: true }
    }
    stage('Deploy staging') {
      when { branch 'main' }
      steps {
        withCredentials([sshUserPrivateKey(credentialsId: 'staging-deploy',
                                           keyFileVariable: 'DEPLOY_KEY')]) {
          sh './scripts/deploy.sh staging'
        }
      }
    }
  }
  post { always { cleanWs() } }
}
```

Key details:

- The controller holds credentials, configuration and plugins; agents execute
  builds. Do not run builds on the controller in production.
- Pin Jenkins and plugins. A plugin update is a supply-chain change and needs a
  compatibility test; an unmaintained plugin is a liability.
- Use `withCredentials`; avoid exposing secrets to shell tracing or debug dumps.
- Shared libraries can access pipeline steps and credentials. Review changes as
  privileged code and never load libraries from untrusted branches.
- Groovy sandboxing reduces accidents, not a determined administrator.
- `cleanWs()` and ephemeral agents prevent workspace contamination; reused
  workspaces are hidden build inputs.
- Jenkins has no single hosted model. Ephemeral Kubernetes agents and a
  long-lived shell agent are different security systems; record which was used.

## 6. Buildkite
Buildkite provides a control plane; agents run on infrastructure you control.
That gives private-network access and hardware choice, but agent hygiene is yours.

```yaml
steps:
  - label: "verify"
    key: verify
    command: make verify
    timeout_in_minutes: 30
    artifact_paths: ["reports/**/*.xml"]
    plugins:
      - docker#v5.9.0: { image: "node:24-bookworm-slim", workdir: /work, mount-buildkite-agent: false }
  - wait
  - label: "build"
    depends_on: verify
    command: ./scripts/build-artifact.sh
    artifact_paths: "dist/**"
  - label: "deploy staging"
    if: build.branch == "main"
    command: ./scripts/deploy.sh staging
    concurrency: 1
    concurrency_group: staging-deploy
```

Key details:

- Steps are scheduled to agent queues by tags. A queue label is not a security
  boundary; restrict which pipelines may target production agents.
- Plugins execute with agent privileges and can read environment variables. Pin
  and review third-party plugins.
- `concurrency_group` serializes deployments but does not verify the artifact.

## 7. Azure Pipelines
Azure uses stages, jobs and steps, with hosted or self-hosted agents selected by
pool and demands.

```yaml
trigger: { branches: { include: [main] } }
pr: { branches: { include: [main] } }
stages:
  - stage: Verify
    jobs:
      - job: test
        pool: { vmImage: ubuntu-24.04 }
        timeoutInMinutes: 30
        steps:
          - checkout: self
            persistCredentials: false
          - task: UseNode@1
            inputs: { version: 24.x }
          - script: npm ci --ignore-scripts && npm test
          - task: PublishTestResults@2
            condition: always()
            inputs: { testResultsFormat: JUnit, testResultsFiles: reports/**/*.xml }
  - stage: DeployStaging
    dependsOn: Verify
    jobs:
      - deployment: staging
        environment: staging
        pool: { vmImage: ubuntu-24.04 }
        strategy:
          runOnce:
            deploy:
              steps: [{ script: ./scripts/deploy.sh staging }]
```

Key details:

- `environment` resources provide deployment history and checks/approvals. Use
  them for protected environments, not ad-hoc manual pauses.
- Service connections are powerful identities. Prefer workload identity
  federation over stored client secrets and scope each connection narrowly.
- `persistCredentials: false` avoids leaving the pipeline token in Git config.
- Hosted images move. Pin tool versions and record the image label in run
  evidence.

## 8. Keep pipeline logic portable
Provider YAML should be an adapter, not the only implementation of the release. A
repository script that runs locally and in CI gives reviewers something to
execute and gives the pipeline a testable contract:

```text
verify       lint + typecheck + unit tests
build        produce dist/artifact and checksum
package      container or archive
integration  run against a disposable dependency
deploy       promote a named digest
rollback     restore a named digest
```

Each provider file supplies checkout, cache and credential syntax around those
targets. Do not put environment-specific conditionals in every provider file;
select a target with a reviewed input and let the script enforce policy.
Provider-specific approvals still belong in the provider.

## 9. Identity, secrets and OIDC
Long-lived cloud keys in CI variables are a standing liability. Prefer workload
identity federation:

```text
CI job → short-lived OIDC token → cloud STS trust policy
       → scoped role/session → deploy/read artifact
```

Trust policy checks should include issuer and audience, repository/project,
branch/tag/protected environment, workflow identity where supported, and a short
expiry. A token any branch can mint is equivalent to a shared production key.

| Control | Why |
| --- | --- |
| Mask secrets in logs | prevents accidental display, not exfiltration |
| No secrets for forks | untrusted code can print or transmit them |
| Separate build/deploy identities | build compromise should not deploy |
| Least-privilege token | limits blast radius of injected code |
| Rotate/revoke on exposure | assume a leaked token is used |
| Audit secret access | detect unexpected reads/environments |
| Never dump environment | failure logs often contain tokens |

Masking is not a boundary: a malicious step can encode, split or transmit a
secret. The boundary is whether the job can read it. Use protected environments
and scoped identities for production, and require a reviewed artifact digest
before deployment.

## 10. Caches and matrices
A cache key must include every input that changes the output:

```text
package: lockfile hash + OS + runtime version + registry URL
build:   source hash + compiler version + flags + generated inputs
image:   base digest + Dockerfile + build context digest
```

Provider cache scopes differ. GitHub caches are branch-scoped but restore keys
can cross branches; GitLab caches are per runner/coordinator and key; Azure
`Cache@2` uses a key; Jenkins plugins vary. Read the provider's scope rules.

Use a matrix only when each entry tests a distinct supported platform or version:

```yaml
strategy:
  fail-fast: false
  matrix:
    include:
      - { os: ubuntu-24.04, runtime: "22" }
      - { os: ubuntu-24.04, runtime: "24" }
      - { os: windows-2022, runtime: "24" }
```

Record which entries ran and which were skipped. An allowed failure is a report,
not a gate. A matrix that only builds on Linux and never executes the Windows
binary does not prove Windows support.

## 11. Self-hosted runners
Use self-hosted runners for private network access, special hardware, large
caches or data residency. Required controls:

1. **One trust level per runner group.** Never share public forks and production
   deploys.
2. **Ephemeral by default.** Fresh container/VM per job; destroy workspace and
   credentials after.
3. **No long-lived cloud credentials on disk.** Use instance identity or OIDC
   with a narrow role.
4. **Patch the OS and runner.** An outdated agent is a beachhead.
5. **Restrict egress.** A compromised job should not reach the whole private
   network or metadata service.
6. **Protect the Docker socket.** It is host-root equivalent; never expose it to
   untrusted jobs.
7. **Monitor and rebuild.** Replace suspicious agents rather than cleaning them.

A runner that executes pull requests can modify its workspace, poison a cache,
read co-tenant files or persist a process. Hosted isolation is a feature you are
giving up; replace it deliberately.

## 12. Hosted versus local evidence
Local runners are useful for fast feedback, not hosted proof:

| Claim | Local `act`/runner | Hosted provider |
| --- | --- | --- |
| Stage order/script behavior | often | provider semantics |
| Matrix expansion | partial/modeled | real |
| OIDC/cloud trust | no | yes |
| Protected approvals | no | yes |
| Runner image/tools | approximate | provider's image |
| Cache scope/cross-branch restore | no | yes |
| Retention/audit log | local files | provider retention/audit |
| Network policy/egress | local network | provider/agent network |
| Real deployment | no | only if authorized/configured |

`act` runs GitHub workflows in containers but is not GitHub's runner and does not
reproduce tokens, caches, environments or approvals. GitLab Runner `exec` runs a
job locally but not the coordinator's protected variables. A local Jenkins or
Buildkite agent is still your infrastructure.

Use local evidence for YAML syntax (provider-aware linter), repository scripts,
tests, artifact construction and failure-path logic. Use hosted evidence for
OIDC, protected environments, runner labels, cache isolation, retention, network
placement, deployment credentials and the provider audit trail. Record both.

## 13. Selecting and migrating a platform
| Constraint | What to verify |
| --- | --- |
| Ephemeral isolation | hosted runners or disposable self-hosted jobs |
| Private network | runner placement, egress controls, split trust groups |
| Identity | OIDC subject conditions, short-lived credentials |
| Evidence | artifact digests, logs, approvals, retention, audit export |
| Reproducibility | pinned images/toolchains, cache controls, build isolation |
| Cost | concurrency, minutes, storage, self-hosted operations |
| Migration | reusable scripts, export APIs, webhook/branch-protection parity |

Migration:

1. Inventory every pipeline, trigger, secret, cache and artifact.
2. Extract shared logic into repository scripts and test locally.
3. Build the new pipeline in shadow mode; compare outputs with the old one.
4. Run both on a non-production branch; compare tests and artifact digests.
5. Move protected environments and identities; verify least privilege.
6. Switch a low-risk repository first; keep the old path through a rollback
   window.
7. Delete old credentials and webhooks, not just the YAML.
8. Record which jobs ran where, which checks were equivalent, and what remains
   unexecuted.

Do not translate YAML line by line. GitLab `rules` is not GitHub `if`, Buildkite
steps are not Jenkins stages, and Azure deployment jobs have environment
semantics a shell script does not. Translate the evidence, then implement it with
the target's primitives.

## Failure cases
| Failure | Symptom | Root cause | Correction |
| --- | --- | --- | --- |
| Fork code gets secrets | PR accesses cloud/API | `pull_request_target` or protected vars exposed | separate unprivileged PR workflow |
| OIDC wildcard | any branch assumes production role | trust subject too broad | constrain repo/branch/audience |
| Cache poisoning | protected build restores attacker cache | shared cache across trust boundary | branch/trust-scoped keys |
| Runner contamination | later job sees earlier files | reused workspace/agent | ephemeral agents; clean workspace |
| Docker socket exposure | job controls host | socket mounted into untrusted container | no socket; isolated builder |
| Matrix theatre | cross-platform claim from one OS | entries skipped or build-only | execute each claimed platform |
| Hidden failure | green pipeline, failed tests | `continue-on-error`/allow failure | make blocking or label report |
| Secret in logs | credential in output | `set -x`, debug dump, unredacted command | mask, disable tracing, rotate |
| Artifact rebuilt per env | staging tested different bytes | deploy job rebuilds | build once, promote digest |

## Validation checklist
- [ ] Workflow permissions are explicit and least-privilege.
- [ ] Production credentials are short-lived and environment-scoped.
- [ ] Fork code cannot read secrets or write trusted caches.
- [ ] Self-hosted runners are ephemeral or cleaned between trust levels.
- [ ] Matrix entries match claimed platforms and record skips.
- [ ] Cache keys include lockfile, toolchain and relevant config.
- [ ] Artifacts are uploaded with retention and digest evidence.
- [ ] Deployment consumes a verified artifact, not a rebuild.
- [ ] A local run is never described as hosted CI evidence.

## Sources
- GitHub Actions workflow syntax: triggers, jobs, matrices, permissions and
  concurrency. <https://docs.github.com/en/actions/using-workflows/workflow-syntax-for-github-actions>
- GitHub Actions OIDC: short-lived cloud credentials and trust conditions.
  <https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/about-security-hardening-with-openid-connect>
- GitLab CI/CD YAML reference: rules, needs, cache and artifacts.
  <https://docs.gitlab.com/ee/ci/yaml/>
- GitLab Runner executors: shell, Docker, Kubernetes and isolation trade-offs.
  <https://docs.gitlab.com/runner/executors/>
- Jenkins Pipeline syntax: declarative pipeline, agents, options and credentials.
  <https://www.jenkins.io/doc/book/pipeline/syntax/>
- Buildkite pipeline steps: agents, plugins, concurrency and artifacts.
  <https://buildkite.com/docs/pipelines/defining-steps>
- Azure Pipelines YAML schema: stages, jobs, deployment jobs and environments.
  <https://learn.microsoft.com/en-us/azure/devops/pipelines/yaml-schema/>
