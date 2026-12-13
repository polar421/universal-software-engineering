---
title: "Linux deployment, rollout and rollback"
topic: "engineering/project-lifecycle/deployment-and-operations"
scope: "Configuration and environment separation, service lifecycle, health and readiness, blue/green, canary, rolling updates, database migrations, backup and restore, configuration rollback and failure recovery on local Linux"
status: verified
last_verified: 2026-12-07
confidence: high
sources: []
related:
  - references/engineering/project-lifecycle/index.md
  - references/engineering/project-lifecycle/release-engineering.md
  - references/engineering/project-lifecycle/observability-and-operations.md
  - labs/linux-deployment-and-rollback/README.md
  - evaluations/phase-16/tasks.json
---

# Linux deployment, rollout and rollback

Deployment is the act of moving a verified artifact into serving position while
keeping the service available and reversible. The workbench implements the
mechanics with real local processes on `127.0.0.1` and a real local router. It
does not claim a production deployment.

## Configuration and environments

Configuration is data, not code. Keep it versioned, validate it at startup, and
never bake environment-specific values into an artifact. The workbench keeps
separate development, staging and production configuration files with distinct
versions and failure modes (`T16-052`).

Rules that prevent most deployment incidents:

- fail fast on missing or invalid configuration;
- separate secrets from ordinary configuration;
- name the environment in the config and in the response;
- default to the least-privilege, safest behaviour;
- make configuration changes reviewable and reversible.

The local fixture reads its version and failure mode from arguments and the
environment. A real service should log the effective configuration with secrets
redacted.

## Service lifecycle

A service has start, ready, healthy, stop and drain. The fixture exposes:

| Endpoint | Meaning |
| --- | --- |
| `/health` | process is alive and able to answer |
| `/ready` | ready to receive traffic (dependencies, migrations, warmup) |
| `/version` | version and pid, used to verify routing |
| `/metrics` | request counter and version |

Health and readiness are different. A process can be alive but not ready during
startup or after losing a dependency. Routing should use readiness; restart
policy should use liveness with care. The fixture's `FAIL_MODE=not-ready`
returns 503 from `/ready` while `/health` still answers.

`T16-048` starts three replicas with distinct ports and pids, checks health and
readiness for each, and records the versions. `T16-051` kills a process, observes
an unreachable health check, restarts it and verifies recovery.

## Health checks that mean something

A health check that always returns 200 is a liveness lie. Make it check the
smallest set of dependencies needed to serve, with a bounded timeout. Distinguish:

- liveness: should the supervisor restart it?
- readiness: should the load balancer send traffic?
- startup: has initialization finished?

Never make a liveness probe depend on a downstream service; a database outage
would restart every application and make the outage worse.

## Blue/green deployment

Blue and green are two complete environments. The router sends traffic to one
at a time. The workbench starts blue (1.0.0) on one port and green (2.0.0) on
another, starts a real local router, confirms all 40 requests go to primary,
switches primary to green, and confirms all 40 go to green (`T16-046`).

Advantages: instant switch and instant switch back; the new environment can be
warmed and tested before cutover. Costs: double capacity and a shared state
problem. If both versions write to one database, the schema must support both.

Rollback is a router change, not a rebuild. That is why the previous
environment must remain running until the new one is accepted.

## Canary deployment

A canary sends a small share of traffic to the new version, observes errors and
latency, then increases or aborts. The workbench configures a 10% share, sends
200 requests through the router and observes 20 canary responses, then promotes
to 100% (`T16-047`). The routing decision is a deterministic hash of a request
counter, so the run is reproducible.

A real canary needs:

- a stable user or request key so a user does not flip versions;
- an SLI and an automatic abort condition;
- enough traffic for statistical signal;
- separate dashboards for canary and baseline;
- a plan for schema changes that both versions can tolerate.

Ten percent of one host's synthetic traffic is a mechanism demonstration, not
statistical evidence.

## Rolling updates

A rolling update replaces replicas one at a time, checking readiness before
continuing. The workbench starts three replicas with versions 1.0.0, 1.0.1 and
1.0.2 on distinct ports, waiting for each to become healthy (`T16-048`). It
does not stop an old replica while a new one is unhealthy, because the
sequencing is explicit in the loop.

A real rolling update needs a surge/unavailable budget, a readiness gate, a
termination grace period and connection draining. Without draining, a
`SIGTERM` cuts in-flight requests.

## Database migrations

A migration is code that changes persistent state. Treat it as a release:

1. back up the database and verify the backup;
2. apply the migration in a transaction if the engine supports it;
3. verify the new schema and data;
4. keep a tested restore path;
5. separate destructive steps into a later release.

The workbench copies a SQLite database, applies an additive migration that
backfills email addresses, verifies the rows, then runs a deliberately broken
migration, catches the error, restores the backup and confirms the original rows
(`T16-049`). `T16-049` also compares the backup hash.

Expand-and-contract is the safe pattern for zero-downtime schema change: add the
new column, dual-write, backfill, switch reads, then remove the old column in a
later release. A single migration that drops and recreates a table is a
rollback trap.

## Backup and restore

A backup is only useful if restore is rehearsed. The workbench's backup uses
the SQLite online backup API and records `PRAGMA integrity_check`; restore
refuses a non-empty target and rejects archive path traversal. The application
has a separate backup tool with the same properties (`T16-084`).

Test restore into a clean directory, not over the live database. Verify row
counts and a sample of content, not just that the file exists. Keep backups
outside the host that holds the primary data.

## Configuration rollback

Deploy configuration as a versioned artifact. The workbench writes config v1
(healthy) and v2 (unhealthy), starts the service with each, observes 200 then
503, then restores v1 and observes 200 (`T16-050`). A config rollback without a
restart is possible only if the service watches its configuration and validates
it; otherwise the restart is part of the rollback.

## Failure handling and recovery

Deployment failures should be detected, contained and reversible:

- abort the rollout on a failed readiness check;
- keep the previous environment serving;
- record the failed version and the reason;
- do not delete evidence;
- restore service before debugging at leisure.

`T16-051` demonstrates detection and restart. A supervisor (systemd, a process
manager, Kubernetes) should own restarts in a real deployment; the workbench
uses an explicit start/stop so the mechanism is visible.

## What is simulated and what is real

Real in Phase 16: local processes, ports, HTTP requests, router decisions,
SQLite migrations, backup copies, configuration files and pid lifecycles.

Not real: production load balancers, TLS termination, multi-host scheduling,
cloud networking, container orchestration, secrets management, real user
traffic and geographic failover. `D16-006` and `D16-007` record those as
unavailable rather than passing them silently.

## Deployment checklist

- [ ] artifact hash and signature verified;
- [ ] configuration validated for the target environment;
- [ ] migration backed up and restore tested;
- [ ] readiness and liveness separated;
- [ ] new version healthy before traffic;
- [ ] canary or blue/green abort condition defined;
- [ ] rollback path exercised;
- [ ] logs and metrics distinguish versions;
- [ ] old version retained until acceptance;
- [ ] limitations and manual steps documented.

## Limitations

- Single host, loopback HTTP, no TLS or production load balancer.
- No multi-host scheduler, container orchestration or autoscaling.
- SQLite only; no managed database failover.
- Canary distribution is deterministic and synthetic.
- No secrets manager, service mesh or traffic encryption.
