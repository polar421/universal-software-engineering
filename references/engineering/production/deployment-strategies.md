---
title: "Deployment strategies: staging, health gates, blue/green, canary and rollback"
topic: "engineering/production/deployment-strategies"
scope: "Run a reversible deployment: production-like staging, health and readiness, rolling, blue/green and canary traffic, feature flags, observability gates, rollback versus roll-forward, and honest evidence boundaries"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://kubernetes.io/docs/concepts/workloads/controllers/deployment/
  - https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/
  - https://argo-rollouts.readthedocs.io/en/stable/
  - https://docs.flagger.app/
  - https://docs.aws.amazon.com/whitepapers/latest/blue-green-deployments/blue-green-deployments.html
  - https://martinfowler.com/bliki/BlueGreenDeployment.html
  - https://martinfowler.com/bliki/CanaryRelease.html
  - https://martinfowler.com/articles/feature-toggles.html
  - https://sre.google/sre-book/release-engineering/
related:
  - references/engineering/repository/ci-cd-release.md
  - references/engineering/production/build-artifacts-provenance.md
  - references/engineering/production/ci-cd-platforms.md
  - references/engineering/production/telemetry-stack.md
---

# Deployment strategies

Deployment is a controlled change in which version serves traffic. A successful
pipeline is not a successful deployment: the artifact may start but fail under
real requests, the new version may be incompatible with live data, or the health
signal may say "ready" while users receive errors. The deployment system must
make the change observable and reversible.

This page owns **traffic, health and rollback execution**. Artifact identity and
signatures are in `references/engineering/production/build-artifacts-provenance.md`; pipeline
provider mechanics are in `references/engineering/production/ci-cd-platforms.md`; the
delivery contract and migration ordering are in
`references/engineering/repository/ci-cd-release.md`. Telemetry design is in
`references/engineering/production/telemetry-stack.md`.

## When to use this page

- Choosing rolling, blue/green, canary or feature-flag rollout for a change.
- Designing health/readiness checks and a success window.
- A deployment must be reversible without rebuilding.
- Staging differs from production in a way that affects the change.
- A canary needs a measurable abort condition rather than a dashboard glance.
- A database migration constrains rollback or requires a staged rollout.

## Contents

- [Workflow](#workflow)
- [1. Staging is an evidence environment](#1-staging-is-an-evidence-environment)
- [2. Health, readiness and startup](#2-health-readiness-and-startup)
- [3. Choose the strategy](#3-choose-the-strategy)
- [4. Rolling deployments](#4-rolling-deployments)
- [5. Blue/green](#5-bluegreen)
- [6. Canary](#6-canary)
- [7. Feature flags and dark launches](#7-feature-flags-and-dark-launches)
- [8. State, sessions and compatibility](#8-state-sessions-and-compatibility)
- [9. Traffic shifting and verification](#9-traffic-shifting-and-verification)
- [10. Rollback and roll-forward](#10-rollback-and-roll-forward)
- [11. A reversible rollout sequence](#11-a-reversible-rollout-sequence)
- [12. Local staging versus hosted deployment](#12-local-staging-versus-hosted-deployment)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)

## Workflow

1. **Define the user-visible success signal.** Error rate, latency, saturation
   and a business invariant, over an explicit window.
2. **Prove the artifact and configuration.** Digest, signature, migrations and
   secrets are ready before traffic moves.
3. **Deploy without traffic.** Start the new version, run readiness and smoke
   checks, and keep it dark.
4. **Shift a small cohort.** Canary by request/header/cohort, or switch a
   blue/green edge; compare against the baseline.
5. **Hold a success window.** Long enough for caches, queues and retries to
   surface failures; not so long that the old version is forgotten.
6. **Promote or abort.** Promote to 100% only on evidence; abort by shifting
   traffic back, not by rebuilding.
7. **Verify and record.** Confirm the SLI, retain the previous digest, record who
   approved and what was observed.

## 1. Staging is an evidence environment

Staging is useful only when its differences from production are known. Record a
parity table for each release:

| Dimension | Staging | Production | Does it matter for this change? |
| --- | --- | --- | --- |
| App version | candidate digest | candidate digest | must be identical |
| Database engine | PostgreSQL 17 | PostgreSQL 17 | yes for plans/locks |
| Data volume | 10k rows | 500M rows | yes for migrations/indexes |
| Network | single host | multi-zone/TLS/proxy | yes for timeouts/retries |
| Scale | 1 replica | 20 replicas | yes for races/rolling |
| External deps | fakes/sandboxes | real providers | yes for contracts |
| Secrets | test identities | scoped prod identities | permissions differ |
| Traffic | synthetic | real mix | canary statistics differ |

An ephemeral preview environment per pull request is excellent for review but is
not production-scale evidence. A staging environment that shares production data
without sanitization is a privacy and blast-radius problem; use masked or
synthetic data, or a read-only replica with strict controls.

Staging should run the **same artifact digest** as production. Configuration
differences are expected; rebuilding for staging invalidates the comparison.

## 2. Health, readiness and startup

Separate three questions:

| Probe | Question | Correct failure behavior |
| --- | --- | --- |
| Startup | Has initialization finished? | keep waiting; do not kill during a slow start |
| Liveness | Is the process wedged and unable to recover? | restart |
| Readiness | Can this instance serve its assigned traffic now? | remove from endpoints; do not restart by default |

A liveness probe that checks a dependency can restart every replica when the
database is slow, turning a degradation into an outage. A readiness probe that
always returns 200 sends traffic to an instance that cannot serve. A startup
probe that is too short kills a legitimate migration or cache warm-up.

Health endpoints should be:

- cheap and bounded (no unbounded downstream fan-out);
- authenticated or restricted if they expose version/config details;
- explicit about dependency state: ready, degraded, or not ready;
- consistent with the load balancer's notion of health;
- tested for failure (dependency down, pool exhausted, migration pending).

```text
GET /healthz  → 200 if the process event loop is responsive
GET /readyz   → 200 only if required dependencies and migrations are ready
GET /version  → digest, build time, configuration fingerprint (restricted)
```

For workers and queue consumers, readiness may mean "connected and able to
claim work", while liveness means "process responsive". Do not copy an HTTP
service's probe semantics onto a batch job.

## 3. Choose the strategy

| Strategy | Traffic behavior | Best for | Main risk |
| --- | --- | --- | --- |
| Recreate | stop old, start new | internal tools, maintenance window | downtime |
| Rolling | replace instances in batches | stateless services, compatible schema | mixed versions |
| Blue/green | full new environment, switch edge | fast rollback, moderate scale | double capacity/state coupling |
| Canary | small slice to new version | user-facing risk, measurable SLI | routing/statistics complexity |
| Feature flag | deploy dark, enable cohort | decoupling deploy/release | flag debt, untested combinations |
| Shadow | mirror traffic, do not serve | rewrite/migration validation | duplicate side effects |

Decision inputs:

1. **Blast radius**: who is affected if the new version is wrong?
2. **Rollback speed**: can traffic move back without rebuilding or data loss?
3. **State compatibility**: can old and new read/write the same data?
4. **Traffic volume**: is a canary statistically meaningful?
5. **Capacity**: can both versions run simultaneously?
6. **Observability**: can you compare cohorts on the same SLI?
7. **Cost/complexity**: is the strategy proportionate to the change?

A low-risk internal tool may need only a rolling update and a smoke test. A
money-moving API with a schema change needs blue/green or canary plus a rehearsed
rollback and a compatibility plan.

## 4. Rolling deployments

A rolling deployment replaces instances in batches. Kubernetes exposes
`maxSurge` and `maxUnavailable`; other orchestrators have equivalents.

```yaml
spec:
  replicas: 6
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1
      maxUnavailable: 0
  minReadySeconds: 10
  progressDeadlineSeconds: 300
```

Requirements:

- Readiness must reflect serving ability; otherwise traffic reaches a starting
  instance.
- Termination needs a grace period and connection draining. A `preStop` sleep or
  endpoint removal delay can let the load balancer stop sending requests before
  the process exits.
- Use a PodDisruptionBudget or equivalent so voluntary disruptions do not take
  the service below capacity.
- Old and new versions must tolerate each other's data and messages for the
  duration of the rollout. A rolling deploy is a mixed-version system.
- Rollback is another rolling update to the previous digest; it is not instant.

A rolling update cannot provide an instantaneous switch or a clean canary
comparison unless traffic routing is separate from instance replacement.

## 5. Blue/green

Blue/green runs two complete environments. The edge points at blue; green is
deployed and verified dark; then the edge switches to green. Rollback switches
back to blue.

```text
          ┌────────────┐
requests →│ edge/router│──→ blue  (v1, current)
          │            │──→ green (v2, candidate, dark)
          └────────────┘
switch: edge active = green
abort:  edge active = blue
```

Requirements:

- The edge must switch atomically or with a bounded drain; DNS alone is often too
  slow and cache-dependent. Prefer a load balancer, proxy or service-mesh route
  with a controlled change.
- Both environments need capacity; blue/green is expensive at high scale.
- Database and queue compatibility must allow both versions to run. A destructive
  migration breaks the rollback promise.
- Sticky sessions, local caches, websockets and in-flight jobs need a drain plan.
- Green must be tested with real traffic shape (or a shadow) before the switch;
  a health endpoint alone is not enough.
- The old environment must remain available until the success window closes.

Blue/green gives fast rollback of **traffic**, not of data. If green wrote
incompatible data, switching back may corrupt or hide it. Use expand/contract
migrations and dual-write/read-compatible schemas.

## 6. Canary

A canary sends a small fraction of traffic to the new version, compares it with
the baseline, and promotes or aborts. It requires enough traffic and a reliable
SLI.

```text
baseline (stable) 95% ──┐
                        ├── compare error rate, latency, saturation, invariants
canary (new)       5% ──┘
promote: 5 → 25 → 50 → 100 after each window passes
abort:   shift 100% back to stable; retain canary for diagnosis
```

Canary design:

- **Cohort selection**: random request, user hash, header, geography or tenant.
  Avoid a cohort that is systematically different (e.g. only internal users).
- **Minimum sample**: compute the traffic needed to detect the effect size you
  care about; 1% of 20 requests/minute is not a canary.
- **Guardrails**: error rate, p95/p99 latency, saturation, dependency errors,
  business conversion/invariant. Compare to the stable cohort over the same
  window.
- **Automated analysis**: Argo Rollouts, Flagger or a custom job can query
  Prometheus and abort; a human watching a dashboard is slower and error-prone.
- **Warm-up**: JIT, caches, connection pools and autoscaling can make the first
  minutes unrepresentative. Define a warm-up period or pre-warm.
- **Stickiness**: a user should not flip between versions unpredictably during a
  session unless the feature is compatible.

A canary proves the chosen slice under the observed conditions. It does not prove
rare paths, data-dependent bugs or peak load unless those are represented.

## 7. Feature flags and dark launches

Feature flags decouple deploy from release: the code is deployed but the behavior
is disabled. This lets a canary test the artifact while a separate cohort sees
the feature.

Rules:

- Flags need an owner, default, expiry and removal plan. A flag that lives
  forever is a branch in production.
- Evaluate flags server-side for authorization-sensitive behavior; never trust a
  client-provided flag for access control.
- Test both states and important combinations. A flag matrix can explode; cap it
  and remove stale flags.
- A kill switch must be independent of the failing path and usable by on-call.
- Flag changes are production changes: audit them, canary them and record who
  changed what.
- A dark launch can still write data, send events or consume resources. Make side
  effects explicit or use shadow mode with duplicate-suppression.

A flag is not a substitute for a rollback plan. If the artifact itself is bad,
disabling a feature may not help.

## 8. State, sessions and compatibility

Deployment strategy and data compatibility are one decision:

| Change | Deployment implication |
| --- | --- |
| Add nullable column | old and new code compatible; rolling is safe |
| Add non-null column | expand/backfill before enforcing; rollback tolerates nulls |
| Rename column | dual-write/dual-read; never in-place during rollout |
| Drop column | remove code first, wait, then drop; rollback needs data |
| Change type | new column + backfill + switch; keep old for rollback |
| New queue event | consumers must ignore unknown fields; schema version |
| Session format | old and new must read sessions or users are logged out |

Sessions are state. If sessions are stored in memory on each instance, rolling or
blue/green loses them unless the load balancer provides stickiness or sessions
are externalized. Sticky sessions reduce the canary's randomness and complicate
drain; prefer stateless tokens or a shared session store with a compatible
format.

In-flight requests, websockets, background jobs and retries can outlive the
switch. Define drain and cutoff behavior; a process that exits immediately may
leave work half-done. Idempotency and outbox patterns make retries safe; they are
covered in the distributed-systems material.

## 9. Traffic shifting and verification

A deployment gate needs a **baseline**, a **candidate**, a **metric**, a
**window** and an **action**. Without all five, "looks good" is the gate.

```text
preflight:  digest verified, migrations compatible, config/secrets present
dark:       new version starts; readiness + smoke pass; no user traffic
canary:     5% for 10 min; compare error rate, p95, saturation, invariant
promote:    25% → 50% → 100%, same checks at each step
abort:      shift 100% to stable; page owner; preserve candidate logs/traces
```

Compare cohorts on the same query and time window. A dashboard that shows only
the aggregate can hide a canary regression diluted by the stable majority.
Include:

- request error rate by status class and route;
- latency percentiles, not only averages;
- saturation (CPU, memory, pool, queue age);
- dependency errors/timeouts;
- business invariants (orders created, payments settled, messages consumed);
- logs/traces tagged with version and cohort.

Beware telemetry delay: metrics may lag, traces are sampled, logs may be batched.
The success window must exceed the pipeline delay, or the gate may promote before
bad data arrives.

## 10. Rollback and roll-forward

Rollback is a planned operation, not an apology. It needs a target digest, an
owner, a data-compatibility statement and a verification step.

Prefer rollback when:

- the previous artifact is retained and compatible with current data;
- the change is stateless or its side effects are reversible;
- the failure is understood enough that reverting is safer than continuing.

Prefer roll-forward when:

- a migration destroyed the old representation;
- the old version cannot read new data;
- rolling back would re-expose a security issue;
- a small tested fix is faster and safer than a full revert.

Rollback checklist:

1. Stop promotion; freeze other changes to the service.
2. Shift traffic to the previous digest or disable the feature flag.
3. Drain/terminate the bad version; stop its jobs and consumers.
4. Verify the same SLI and a business invariant.
5. Reconcile data written by the bad version (repair, replay, compensate).
6. Preserve logs, traces, artifacts and configuration for the review.
7. Record the rollback time, target digest and residual risk.

A rollback that only changes the application while leaving a destructive schema
change in place is incomplete. A rollback that restores traffic but not data
consistency is not recovery.

## 11. A reversible rollout sequence

```text
0. Preflight
   - candidate digest signed/verified; previous digest retained
   - migration reviewed as expand/contract; rollback compatibility stated
   - dashboards/alerts for error rate, latency, saturation, invariant
1. Stage dark
   - deploy candidate with zero user traffic
   - readiness, smoke, migration and dependency checks pass
2. Canary
   - route 5% (or an isolated cohort); record routing rule
   - wait warm-up + success window; compare against stable
3. Expand
   - 25% → 50% → 100% only if each window passes
   - keep previous version warm until the final window closes
4. Verify
   - SLI and invariant within threshold; no new error signature
   - record version, digest, routing state and approver
5. Close or abort
   - success: drain old version, retain artifact/provenance, schedule cleanup
   - failure: shift 100% back, stop candidate writers, reconcile data, review
```

The sequence is deliberately conservative. A low-risk change can collapse steps,
but it should still have an abort condition and a retained previous artifact.

## 12. Local staging versus hosted deployment

A local Docker/Compose staging environment can exercise real containers, a
reverse proxy, health checks, blue/green switching and rollback logic. It cannot
prove:

- a cloud load balancer's draining and health semantics;
- DNS/TLS/certificate behavior;
- multi-zone capacity, autoscaling or real network loss;
- hosted CI approvals, OIDC or registry retention;
- production traffic volume or customer data compatibility;
- Kubernetes/rollout controller behavior unless that controller actually ran.

Label local evidence as **local staging**, not "production deployment tested". A
local lab may legitimately verify the state machine: unhealthy candidate is not
promoted, traffic returns to stable, previous version still serves. The hosted
provider and production constraints remain unexecuted until observed.

For a real deployment, record the environment, cluster/region, artifact digest,
routing change, health signals, success window and rollback target. A deployment
receipt is not proof that users received correct behavior; the SLI is.

## Failure cases

| Failure | Symptom | Root cause | Correction |
| --- | --- | --- | --- |
| Readiness always green | traffic reaches broken instance | probe checks process only | dependency-aware readiness |
| Liveness checks dependency | all replicas restart in outage | wrong probe semantics | liveness local; readiness external |
| No connection drain | 502s during rollout | process exits before LB update | preStop/grace/endpoint delay |
| Mixed-version schema | old/new crash | destructive migration | expand/contract, compatibility |
| Canary cohort biased | canary looks good, prod fails | only internal/one region | representative cohort/sample |
| Too little traffic | cannot detect regression | tiny sample | longer window or larger slice |
| Aggregate dashboard | canary regression hidden | no cohort split | compare by version/cohort |
| DNS-only switch | slow/inconsistent cutover | caching/TTL | controlled LB/mesh route |
| No rollback artifact | recovery rebuilds untested code | retention gap | retain previous digest |
| Rollback after destructive migration | old code reads missing data | rollback incompatible | forward-fix or compatible schema |
| Sticky sessions | users flip/log out | instance-local state | shared sessions or compatibility |
| Flag debt | conflicting behavior | stale flags | owner/expiry/removal |

## Validation checklist

- [ ] Candidate is an immutable, verified artifact digest.
- [ ] Staging runs the same digest and its differences are documented.
- [ ] Readiness reflects serving ability; liveness does not depend on peers.
- [ ] Startup/termination grace and connection draining are configured.
- [ ] Strategy matches blast radius, state compatibility and traffic volume.
- [ ] Canary has a representative cohort, sample size and success window.
- [ ] Gates compare candidate and baseline on the same SLI.
- [ ] Previous known-good digest is retained and deployable.
- [ ] Rollback was rehearsed; data reconciliation is specified.
- [ ] Feature flags have owner, default, expiry and kill switch.
- [ ] Local staging is not reported as hosted production deployment.
- [ ] Deployment record names digest, environment, routing state and approver.

## Sources

- Kubernetes Deployments: rolling updates, surge/unavailable and progress.
  <https://kubernetes.io/docs/concepts/workloads/controllers/deployment/>
- Kubernetes liveness, readiness and startup probes.
  <https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/>
- Argo Rollouts: canary/blue-green analysis and promotion.
  <https://argo-rollouts.readthedocs.io/en/stable/>
- Flagger: progressive delivery and automated canary analysis.
  <https://docs.flagger.app/>
- AWS blue/green deployment whitepaper.
  <https://docs.aws.amazon.com/whitepapers/latest/blue-green-deployments/blue-green-deployments.html>
- Martin Fowler, blue-green deployment.
  <https://martinfowler.com/bliki/BlueGreenDeployment.html>
- Martin Fowler, canary release.
  <https://martinfowler.com/bliki/CanaryRelease.html>
- Martin Fowler, feature toggles.
  <https://martinfowler.com/articles/feature-toggles.html>
- Google SRE Book, release engineering.
  <https://sre.google/sre-book/release-engineering/>
