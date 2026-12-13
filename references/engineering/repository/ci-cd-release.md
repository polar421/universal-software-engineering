---
title: "CI/CD and release engineering: build once, prove it, promote it"
topic: "engineering/repository/ci-cd-release"
scope: "Design a pipeline that produces immutable evidence, promote the same artifact through environments, deploy with a safe strategy, and rehearse rollback instead of improvising it"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.github.com/en/actions/using-workflows/workflow-syntax-for-github-actions
  - https://docs.gitlab.com/ee/ci/yaml/
  - https://slsa.dev/spec/v1.0/
  - https://cyclonedx.org/specification/overview/
  - https://martinfowler.com/bliki/BlueGreenDeployment.html
  - https://martinfowler.com/bliki/CanaryRelease.html
  - https://12factor.net/build-release-run
  - https://sre.google/sre-book/release-engineering/
related:
  - references/engineering/deployment/ci-cd-and-release.md
  - references/engineering/deployment/advanced-build-release.md
  - references/engineering/security/quality-security.md
  - labs/ci-release/README.md
---

# CI/CD and release engineering

Continuous integration is not a YAML file that runs tests. It is the practice of
keeping the main branch in a state that can be built, tested and released, and
producing evidence for each of those claims. Continuous delivery extends that to
a release candidate that can be deployed on demand. Continuous deployment
removes the final human step only after the evidence and rollback path are
trustworthy.

This page owns the **delivery pipeline and the release decision**: how stages
are ordered, what makes an artifact identifiable, how the same artifact is
promoted, which deployment strategy fits which risk, and how rollback is
rehearsed. Provider syntax and build-system reproducibility details are in
`references/engineering/deployment/ci-cd-and-release.md` and
`references/engineering/deployment/advanced-build-release.md`; this page focuses on the engineering
contract between them.

## When to use this page

- A repository has CI but releases are still built on a developer machine.
- Different environments receive different builds, or "works in staging" does
  not survive production.
- A deployment needs a canary, blue/green or rolling strategy and a rollback
  decision.
- A release process has no artifact identity, no changelog and no approval
  evidence.
- A pipeline is slow, flaky or failing for reasons nobody can diagnose.
- A schema migration must ship with code without breaking old instances.

## When not to use this page

- The build itself is not reproducible. Fix that first; a deployment pipeline
  cannot make two different binaries equivalent.
- The application has no runtime health signal or rollback path, and the change
  is high risk. Build those before automating promotion.
- The question is only which hosted CI vendor to use. Start from the required
  evidence and constraints; the vendor is replaceable.
- A one-off local script is the whole product. A documented build and checksum
  may be proportionate; a multi-stage pipeline is not.

## Contents

- [Workflow](#workflow)
- [1. The delivery contract](#1-the-delivery-contract)
- [2. Pipeline stages and ordering](#2-pipeline-stages-and-ordering)
- [3. Build once, promote everywhere](#3-build-once-promote-everywhere)
- [4. Artifact identity and provenance](#4-artifact-identity-and-provenance)
- [5. Caching without lying](#5-caching-without-lying)
- [6. Environments and configuration](#6-environments-and-configuration)
- [7. Deployment strategies](#7-deployment-strategies)
- [8. Database migrations and compatibility](#8-database-migrations-and-compatibility)
- [9. Release versions and changelogs](#9-release-versions-and-changelogs)
- [10. Rollback and roll-forward](#10-rollback-and-roll-forward)
- [11. Security and approval gates](#11-security-and-approval-gates)
- [12. Diagnosing a failing pipeline](#12-diagnosing-a-failing-pipeline)
- [13. Worked example: a real lab](#13-worked-example-a-real-lab)
- [14. Hosted versus local evidence](#14-hosted-versus-local-evidence)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)

## Workflow

1. **Lock the build inputs.** Revision, lockfile, toolchain, base image and
   generated sources; make the build reproducible.
2. **Order the stages.** Fast policy/lint/unit feedback, then build, integration,
   security, packaging and deployment evidence.
3. **Build once and identify the artifact.** Compute a digest, attach source and
   build provenance, generate an SBOM.
4. **Test the artifact being promoted.** The digest tested is the digest that
   moves to staging and production.
5. **Make schema and configuration compatible.** Expand/contract migrations;
   deploy-time configuration and secrets, never baked into the artifact.
6. **Promote and deploy safely.** Rolling, blue/green or canary with a health
   signal, success window and abort condition.
7. **Verify with the same SLI and rehearse rollback.** Roll back to a named
   digest or roll forward with a tested fix.
8. **Record the release.** Version, changelog, digest, approver, deployment time,
   environment and the evidence behind each claim.

## 1. The delivery contract

Write down what a release must prove before it can reach users:

| Claim | Evidence | Gate |
| --- | --- | --- |
| Source is the reviewed revision | commit SHA, signed/tagged record | branch protection |
| The artifact builds from that revision | build log with inputs and toolchain | required check |
| Tests passed at the claimed levels | results by suite, not one badge | required checks |
| The artifact is the one tested | digest equality between test and release | artifact promotion |
| Dependencies and licences are known | lockfile, SBOM, policy result | security gate |
| The change is compatible with data | migration plan and rehearsal | migration gate |
| The deployment can be reversed | rollback procedure and prior artifact | release checklist |
| Someone owns the release | approver, on-call, change record | approval policy |

The contract is deliberately about evidence, not ceremony. A solo project may
satisfy it with a local script and a signed tag; a regulated service may need
segregated approvals and retained attestations. The required claims stay the
same even when the tooling changes.

## 2. Pipeline stages and ordering

A useful default order moves from cheap, fast feedback to expensive, realistic
evidence:

```text
checkout
  → policy/secret scan (fail fast)
  → install with lockfile
  → lint/typecheck
  → unit tests
  → build artifact
  → integration/contract tests against the artifact
  → security/dependency/SBOM checks
  → package/sign/attest
  → deploy to ephemeral/staging
  → smoke/e2e
  → promote candidate
  → deploy canary/blue-green
  → verify SLO
  → full rollout or rollback
```

Rules that prevent most pipeline pathology:

1. **Fail fast, but not before the cheapest useful signal.** A secret scan can
   run in parallel with dependency installation; a 40-minute integration suite
   should not run before a 20-second typecheck.
2. **Build once.** The artifact tested is the artifact promoted. Rebuilding per
   environment invalidates every prior check.
3. **Make stages idempotent.** Re-running a failed stage must not duplicate a
   release, migration or external side effect.
4. **Bound every stage.** A hung test or deploy must time out and fail, not block
   the queue indefinitely.
5. **Preserve logs and machine-readable results.** A screenshot of a console is
   not evidence; keep the command, exit status and summary.
6. **Do not hide failures with `continue-on-error`.** A non-blocking check is a
   report, not a gate; label it that way.
7. **Separate build and deploy credentials.** The build should not be able to
   mutate production; the deploy should consume a signed artifact, not rebuild.

Parallelize independent jobs (lint, unit, dependency audit) but keep ordering
where later evidence depends on earlier output. A matrix should test the
platforms actually claimed; a 3×3 matrix that only runs one combination is
theatre.

## 3. Build once, promote everywhere

The same bytes should travel from CI to staging to production. Environment
differences belong in configuration and secrets, not in a rebuild.

```text
commit 9d0e77
  → build on linux-x64
  → artifact sha256:4f2c...
  → test artifact in ephemeral environment
  → sign/attest sha256:4f2c...
  → deploy sha256:4f2c... to staging
  → canary sha256:4f2c... in production
  → full rollout sha256:4f2c...
```

If a platform-specific artifact is required, build each target once and promote
the matching digest. Do not rebuild "the same" source for production with a
different flag, base image or dependency resolution. If the rebuild is
unavoidable, record why and re-run the full evidence, not just a smoke test.

Promotion is a state transition on an immutable artifact, not a copy with a new
tag. Mutable tags such as `latest`, `staging` or `prod` are pointers; the digest
is the identity. Keep the pointer history so an incident reviewer can answer
"which bytes were live at 14:32?".

## 4. Artifact identity and provenance

An artifact needs:

- a content digest (SHA-256 or stronger) computed over the exact bytes;
- a source revision and build inputs (lockfile, toolchain, base image);
- a build timestamp and builder identity;
- a signature or attestation when the supply chain requires it;
- an SBOM describing components and relationships;
- a retention policy long enough for incident and audit needs.

SLSA provenance describes *how* an artifact was built; an SBOM describes *what*
is inside it. They answer different questions and should not be conflated. A
signed artifact with no SBOM can still contain a vulnerable dependency; an SBOM
with no provenance can describe a build that never happened.

Minimum SBOM checks:

| Check | Why |
| --- | --- |
| Component name and version | map advisories to actual packages |
| Supplier/source | distinguish forks and registries |
| Dependency relationships | find transitive paths |
| Licences | policy and redistribution obligations |
| Digest | bind the SBOM to the artifact |
| Generation time/tool | reproduce and trust the inventory |

Do not upload source maps, private keys, test fixtures containing secrets or
debug symbols to a public artifact store. Keep private symbols in a controlled
symbol server if crash analysis needs them.

## 5. Caching without lying

Caching is an optimization that can silently change what was tested.

| Cache | Safe key | Risk |
| --- | --- | --- |
| Package manager | lockfile hash + OS + toolchain | stale lock or post-install script |
| Build objects | source + flags + compiler version | undeclared header/env input |
| Test results | code + test + environment hash | false hit after config change |
| Container layers | base digest + instructions | mutable base tag |
| CI workspace | explicit, versioned key | cross-branch contamination |

A cache hit is only valid if every input that affects the output is in the key.
When in doubt, disable the cache for the release build and measure the cost.
Record hit/miss and the key; a "fast" pipeline that skipped installing a new
dependency is not fast, it is wrong.

Cache poisoning is a security concern: untrusted pull requests must not write a
cache that a protected branch later restores. Scope caches by trust boundary and
never cache credentials or generated secrets.

## 6. Environments and configuration

Environments should differ in **configuration**, not in build:

| Concern | Build-time | Deploy-time |
| --- | --- | --- |
| Compile flags | yes | no |
| Dependency versions | yes (lockfile) | no |
| Feature defaults | yes | overridable by flag |
| Database URL | no | yes, from secret/config |
| Credentials | never | injected at runtime |
| Log level | default | environment policy |
| Resource limits | maybe | orchestration config |

Validate configuration at startup. A missing required variable should fail
readiness with a clear error, not fall back to a development default. Keep an
example file with names and shapes, never real secrets.

Environment parity is a spectrum. Staging rarely matches production scale, data
or network. State the differences that matter for the change (database engine
version, instance size, feature flags, dependency fakes) and test the risky ones
explicitly. "It worked in staging" is evidence only for the staging
configuration.

## 7. Deployment strategies

| Strategy | How it works | Best for | Cost/risk |
| --- | --- | --- | --- |
| Recreate | stop old, start new | small internal tools, maintenance window | downtime |
| Rolling | replace instances in batches | stateless services with compatible schema | mixed versions during rollout |
| Blue/green | stand up a full new environment, switch traffic | fast rollback, moderate scale | double capacity, stateful coupling |
| Canary | send a small traffic slice to the new version | user-facing risk, measurable SLO | routing and analysis complexity |
| Feature flag | deploy dark, enable per cohort | decoupling deploy from release | flag debt and combinatorial testing |
| Shadow | mirror traffic to new version, do not serve | validating a rewrite or migration | duplicate side effects must be prevented |

Choose by the failure blast radius and the rollback speed, not by fashion. A
blue/green switch is only safe if both versions can read the same data and the
database migration is backward compatible. A canary needs a reliable SLI and
enough traffic for the slice to be meaningful; 10 requests per minute cannot
support a 1% canary.

Every strategy needs:

- a health/readiness signal that reflects serving ability;
- a defined success window and metric;
- an automatic or rehearsed abort condition;
- a way to drain connections and stop new traffic;
- a rollback that does not require rebuilding;
- a record of which version served which cohort.

## 8. Database migrations and compatibility

Code and schema rarely deploy atomically. Use expand/contract so old and new
instances can coexist:

```text
1. Expand: add nullable column/table/index; deploy code that writes both.
2. Backfill: batch, resumable, monitored; verify counts and invariants.
3. Switch: read new, keep writing both; observe.
4. Contract: stop writing old, drop old column/table in a later release.
```

Never deploy a destructive migration before the code that depends on the old
shape is gone. A migration that takes an exclusive lock on a large table can
stall the service even when it is logically correct; measure lock time on a
production-sized copy.

Release ordering:

| Change | Deploy order | Rollback implication |
| --- | --- | --- |
| Add nullable column | migration first, then code | old code ignores it; safe |
| Add non-null column | expand, backfill, then enforce | rollback must tolerate nulls |
| Rename column | expand + dual write, switch reads, contract later | never rename in place during rollout |
| Drop column | code stops using it, wait, then drop | rollback needs the old column |
| Change type | new column + dual write + backfill | keep both until verified |
| Index build | concurrent/online where supported | monitor lock and disk |

The schema-migration workflow is covered in
`references/engineering/repository/schema-migrations.md`. The delivery rule is simpler:
the migration must be compatible with every version that can serve traffic
during the rollout, and the rollback must not require data that was already
destroyed.

## 9. Release versions and changelogs

Version numbers are a communication contract. Semantic versioning is useful for
libraries and public APIs; applications may use calendar or build versions, but
the meaning must be documented.

| Change | Semver | Changelog |
| --- | --- | --- |
| Breaking public API | major | migration notes, removal/deprecation |
| Backward-compatible feature | minor | user-visible behaviour |
| Bug/security fix | patch | impact, affected versions |
| Internal refactor | none | usually no entry unless operationally relevant |

Generate the changelog from reviewed records (conventional commits, PR labels or
a maintained file), not from an unreviewed scrape of commit subjects. Include
security fixes without exposing exploit details before users can upgrade. Link
the artifact digest and the migration notes.

A tag is not a release until the artifact, notes, provenance and deployment
record agree. Keep an immutable release record: version, digest, source
revision, build inputs, approver, deployment time and environment.

## 10. Rollback and roll-forward

Rollback restores the previous known-good artifact and, where necessary, the
previous data shape. Roll-forward fixes forward when rollback is unsafe (for
example, after an irreversible data transformation).

Prefer rollback when:

- the previous artifact is still compatible with the current schema;
- the change is stateless or its side effects are reversible;
- the failure is understood well enough that reverting is safe.

Prefer roll-forward when:

- a migration already destroyed the old representation;
- the old version cannot read new data;
- the defect is small and a tested fix is faster than a full revert;
- rolling back would re-expose a security issue.

A rollback plan must state:

1. who can trigger it and how;
2. which artifact/digest is the target;
3. what happens to in-flight requests, jobs and messages;
4. whether the schema is compatible;
5. how to verify recovery with the same SLI;
6. how to reconcile data written by the bad version.

Rehearse rollback in staging at least once per release train. An untested
rollback is a hypothesis, and often a false one. Blue/green makes the artifact
switch easy but does not solve schema or message compatibility.

## 11. Security and approval gates

Security checks belong in the pipeline, not in a quarterly review:

| Gate | Blocking? | Notes |
| --- | --- | --- |
| Secret scanning | yes | fail on verified secret, not every high-entropy string |
| Dependency vulnerability | policy-based | severity + reachability + fix availability |
| Licence policy | yes for distribution | deny list and obligations |
| SAST | risk-based | triage; do not block on every informational finding |
| Container/image scan | yes for critical | include base image and OS packages |
| Artifact signing | yes for production | verify before deploy |
| SBOM generation | yes | attach to release record |
| Migration review | yes for destructive/locking changes | rehearsal evidence |

Approvals should be proportional to blast radius. A production deploy of a
money-moving service needs a named approver and a rollback owner; a docs-only
change does not. Do not use a manual approval as a substitute for automated
evidence: an approver cannot personally re-run the test suite, and a rubber
stamp trains itself.

Protect the release credentials from pull-request code. Use short-lived tokens,
OIDC federation and least privilege. A pipeline that can deploy from any branch
is a production credential with a YAML interface.

## 12. Diagnosing a failing pipeline

Diagnose in this order:

1. **Identify the first failing stage**, not the last red X. Later failures are
   often consequences.
2. **Compare with the last known-good run**: same runner, same lockfile, same
   base image, same secrets present?
3. **Reproduce the stage command locally** with the recorded environment. If it
   passes locally, diff the environment before changing code.
4. **Check inputs**: cache key, artifact digest, dependency resolution, generated
   files, submodules, line endings.
5. **Check resources**: disk, memory, file descriptors, timeout, network egress.
6. **Check permissions**: token scope, branch protection, secret availability,
   registry auth.
7. **Fix the cause and re-run the smallest failing job**, then the full pipeline.
8. **Record the incident** if the failure blocked releases or exposed a secret.

Do not "fix" a flaky pipeline by adding retries everywhere. A retry may be
appropriate for a known transient network call, but it can also hide a race,
a leaked resource or a non-idempotent deploy. Count retries and alert on them.

## 13. Worked example: a real lab

`labs/ci-release` implements the decision layer of a delivery system locally: a
stage runner with matrix and cache, a deterministic release artifact, semver and
changelog, and a blue/green deployment with a canary health gate and rollback.
Observed evidence:

```text
tests=ok assertions=51
pipeline=ok stages=5 jobs=2 cache_hits=2 artifacts=1
release=1.1.0 deterministic=True
deploy=green version=1.1.0 previous=1.0.0 failed_canary=rolled-back
rollback=ok active=blue version=1.0.0
demo=ok pipeline=ok release=1.1.0 deploy=green rollback=ok
```

The lab asserts:

- stages run in order and a failure stops later stages;
- a two-entry matrix expands to two jobs;
- the second run hits the cache without changing the result;
- packaging the same tree twice produces the same digest;
- the semantic version and changelog match the requested bump;
- a failed canary leaves the active version serving;
- rollback restores the previous version and records history.

The scope is explicitly local: no hosted CI provider, container registry,
cluster, load balancer or real canary was used. `lab.json` marks the lab
`partial: true`. The lab proves pipeline logic and rollback state transitions;
it does not prove provider behavior, network deployment, secret handling or
production traffic.

This is the right level for a repository lab: the risky decisions are modeled
and tested, while the unexecuted surfaces are named. A report that called this
"production CI/CD tested" would be false; a report that says "local pipeline and
deployment model, provider unexecuted" is useful.

## 14. Hosted versus local evidence

| Claim | Local runner | Hosted CI |
| --- | --- | --- |
| Stage ordering/fail-fast | yes | yes, provider-specific |
| Matrix expansion | modeled | real provider matrix |
| Cache semantics | modeled | provider cache + network |
| Artifact reproducibility | yes | yes, if same build env |
| Secret injection | modeled | real OIDC/vault integration |
| Branch protection | no | yes |
| Ephemeral runners | no | provider-dependent |
| Real deployment | simulated | real infrastructure |
| Approval/audit trail | local log | provider audit log |

Use local evidence for logic that can be deterministic and fast. Use hosted
evidence for provider behavior, permissions, secrets, network and real
deployment. Never let a local model's green result stand in for a hosted run
when the claim is about the hosted pipeline.

## Failure cases

| Failure | Symptom | Root cause | Correction |
| --- | --- | --- | --- |
| Rebuilding per environment | staging tested different bytes | build repeated with env flags | build once, promote digest |
| Mutable tags | "rollback" deploys unknown code | `latest`/`prod` pointer moved | immutable digest + pointer history |
| No SBOM | cannot answer what shipped | artifact identity stops at filename | generate and attach SBOM |
| Cache false hit | tests pass without new dependency | cache key missing input | include lockfile/toolchain/config |
| Migration before compatible code | old instances crash during rollout | destructive change too early | expand/contract, deploy order |
| Canary without SLI | "looks fine" then full outage | no measurable success criterion | define SLI, window, abort |
| Rollback requires rebuild | recovery takes too long | artifact not retained | retain previous digests |
| Rollback incompatible with schema | revert causes data errors | destructive migration | forward-fix plan, compatibility |
| Pipeline retries hide race | intermittent failures vanish | non-idempotent stage retried | fix cause; count retries |
| Approval without evidence | release approved, checks skipped | manual gate substitutes for tests | automated required checks |
| Secrets in logs | credential exposure | unredacted command output | mask secrets, scan logs |
| Provider-only YAML | cannot run or review locally | logic trapped in vendor syntax | keep scripts testable, thin YAML |

## Validation checklist

- [ ] The pipeline builds from a locked toolchain and checked-in revision.
- [ ] The artifact tested is the artifact promoted, by digest.
- [ ] Build, test, package and deploy stages have bounded timeouts.
- [ ] Matrix entries correspond to platforms actually claimed.
- [ ] Cache keys include lockfile, toolchain and relevant config.
- [ ] Configuration is deploy-time; secrets never enter the artifact.
- [ ] The artifact has a digest, provenance record and SBOM.
- [ ] Database migrations are compatible with every live version.
- [ ] The deployment strategy has a health signal and abort condition.
- [ ] Rollback was rehearsed and names the target digest.
- [ ] Security gates have an explicit blocking policy.
- [ ] Pipeline failures are diagnosed from the first failing stage.
- [ ] The report distinguishes local model from hosted execution.

## Sources

- GitHub Actions workflow syntax: jobs, matrices, caching and permissions.
  <https://docs.github.com/en/actions/using-workflows/workflow-syntax-for-github-actions>
- GitLab CI/CD YAML reference: stages, artifacts and rules.
  <https://docs.gitlab.com/ee/ci/yaml/>
- SLSA v1.0: provenance and supply-chain levels.
  <https://slsa.dev/spec/v1.0/>
- CycloneDX specification: SBOM components and dependency graph.
  <https://cyclonedx.org/specification/overview/>
- Martin Fowler, blue-green deployment.
  <https://martinfowler.com/bliki/BlueGreenDeployment.html>
- Martin Fowler, canary release.
  <https://martinfowler.com/bliki/CanaryRelease.html>
- The Twelve-Factor App, build/release/run.
  <https://12factor.net/build-release-run>
- Google SRE Book, release engineering.
  <https://sre.google/sre-book/release-engineering/>
