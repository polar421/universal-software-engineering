---
title: "Production engineering: operating software that real people depend on"
topic: "engineering/production/index"
scope: "How to use the Phase 6 production layer: route from a delivery, observability, security, distributed-system, database or maintenance task to the owning page, and read the evidence without confusing a configuration file with an executed service"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://sre.google/workbook/table-of-contents/
  - https://dora.dev/guides/dora-metrics-four-keys/
  - https://opentelemetry.io/docs/
  - https://slsa.dev/spec/v1.0/
  - https://owasp.org/www-project-application-security-verification-standard/
related:
  - references/engineering/repository/index.md
  - references/engineering/advanced/index.md
  - evaluations/phase-6/suite.md
  - labs/README.md
  - reports/phase-6-capability-matrix.md
---

# Production engineering layer

Phase 3 explains how to choose and build software. Phase 4 explains how a chosen
technology behaves. Phase 5 explains how to change an existing repository
without breaking its users or data. Phase 6 is about the state after the change:
the software is deployed, observed, attacked, depended on and maintained.

The layer is deliberately evidence-first. A production capability exists only
when the mechanism has been exercised against a real process or service, its
failure path has been observed, and an independent reviewer has inspected the
evidence. Documentation is necessary but not sufficient. A Compose file, a
Grafana dashboard JSON, a Kubernetes manifest or an SBOM generator installed in a
Dockerfile is an intention until the corresponding service is running and the
result is recorded.

## When to use this layer

Use it when any of these is true:

- a release pipeline must build, publish, deploy, verify and roll back an
  artifact;
- a service needs logs, metrics, traces, SLOs, alerts and an incident process;
- an application must be threat-modelled and tested for authorization, session,
  input, secret and supply-chain failures;
- services communicate through queues, events or RPC and must survive duplicate
  delivery, retries and partial failure;
- a database must be indexed, isolated, backed up, restored and observed under
  load;
- an estate needs debt prioritisation, API deprecation, dependency lifecycle and
  a multi-stage modernisation programme;
- a release claims Linux, Windows or macOS support and someone asks what was
  actually executed.

For a single local change, stay in `SKILL.md` and the Phase 5 workflow. For
language, framework or platform mechanics, use the relevant Phase 3/4 page. This
layer owns the production operating contract, not the language tutorial.

## Route by task

| Task | Owning page | Read next when |
| --- | --- | --- |
| Choose a CI provider or translate a pipeline between GitHub Actions, GitLab CI, Jenkins, Buildkite and Azure Pipelines | `references/engineering/production/ci-cd-platforms.md` | The artifact or release identity matters: read `build-artifacts-provenance.md` |
| Make builds reproducible, manage artifacts, build containers, sign or attest a release | `references/engineering/production/build-artifacts-provenance.md` | The artifact must be deployed: read `deployment-strategies.md` |
| Design staging, health checks, blue/green, canary, rollback and release verification | `references/engineering/production/deployment-strategies.md` | The service needs telemetry: read `telemetry-stack.md` |
| Run OpenTelemetry, Prometheus, Grafana, Loki and Jaeger and connect application telemetry to them | `references/engineering/production/telemetry-stack.md` | A threshold must page or an incident must be run: read `alerting-incident-response.md` |
| Define SLIs/SLOs, alerting, error budgets, incident command, RCA and postmortems | `references/engineering/production/alerting-incident-response.md` | The fix needs a safe release: read `deployment-strategies.md` |
| Threat-model an application and test authentication, authorization, sessions, input, output and secrets | `references/engineering/production/application-security.md` | The dependency or artifact is the risk: read `supply-chain-security.md` |
| Audit dependencies, generate an SBOM, sign artifacts and verify provenance | `references/engineering/production/supply-chain-security.md` | The release pipeline must enforce it: read `build-artifacts-provenance.md` |
| Choose microservices or a modular monolith, use Kafka/RabbitMQ/NATS/Redis, gRPC or sagas | `references/engineering/production/distributed-systems.md` | The consistency boundary is a database: read `database-production.md` |
| Operate PostgreSQL, SQLite or Redis: plans, isolation, pools, backup, restore and replication | `references/engineering/production/database-production.md` | A schema change must ship: read `references/engineering/repository/schema-migrations.md` |
| Prioritise debt, govern architecture, deprecate an API or run a multi-stage modernisation | `references/engineering/production/enterprise-maintenance.md` | A platform is being retired: read `cross-platform-delivery.md` |
| Claim Linux, Windows or macOS support and record what actually ran | `references/engineering/production/cross-platform-delivery.md` | The artifact is packaged or signed: read `build-artifacts-provenance.md` |

The Phase 5 route remains authoritative for repository analysis, refactoring,
API evolution, schema migrations, concurrency diagnosis, performance programmes,
testing architecture and change workflow. Phase 6 pages link to those rather
than restating them. When a production task is really a repository change, start
with `references/engineering/repository/index.md` and return here for deployment.

## The three evidence levels

Phase 6 evaluation separates three levels that are often collapsed into one
green badge:

| Level | What it means | What it does not mean |
| --- | --- | --- |
| Documented | A named page explains the mechanism, its failure modes and a validation path | That the mechanism was executed here |
| Executed real service | A recorded run used an actual external process or service (database server, broker, telemetry backend, registry, proxy) and observed behaviour | Hosted production, every platform or every failure mode |
| Independently audited | A separate review inspected source, evidence and reports and recorded findings | That no defect remains |

A lab can have documented and execution evidence without being audited. An
audit can cover a lab without proving its production readiness. The matrix
reports each dimension separately; never infer one from another.

### The nine tracked dimensions

- **Documented:** the page and lab README explain the mechanism.
- **Static validated:** manifests, schemas, syntax or policies were checked.
- **Compiled:** a compiler or packager produced the claimed artifact.
- **Unit tested:** isolated logic ran deterministically.
- **Integration tested:** multiple components crossed a real boundary.
- **Runtime tested:** the built product started and served a request or job.
- **Real service tested:** an actual external service process was exercised, not
  an in-memory substitute.
- **Cross-platform tested:** the artifact ran natively on each named target OS.
- **Independently audited:** an audit report names the lab and reviews evidence.

The canonical machine-readable record is generated from lab results and task
definitions. The suite and its scoring rules are in
`evaluations/phase-6/suite.md`; lab contracts and exact commands are in
`labs/README.md`. The capability matrix and audit reports live under `reports/`.

## Local simulation, hosted service and real server

These are different claims and must be labelled:

| Claim | Evidence required | Not sufficient |
| --- | --- | --- |
| Local CI simulation | A local runner executed the stages; logs and artifact digest recorded | A YAML file that looks correct |
| Hosted CI | A run on the named hosted provider, with run ID and logs | Local `act` or a syntax check |
| Local container staging | Containers built, started, health-checked and rolled back on this host | `docker compose config` |
| Hosted deployment | The named environment received the artifact and served traffic | A local container with the same image |
| Real PostgreSQL server | A PostgreSQL process accepted a connection and executed plans, transactions and backup/restore | PGlite, SQLite or an in-memory mock |
| Real broker | A broker process delivered, acknowledged, retried and recovered messages | An in-process queue or fixture |
| Native Windows/macOS | The artifact executed on that OS with the environment recorded | Cross-compilation, Wine, Rosetta or a Linux container |
| Observability integration | Application telemetry reached a collector/store and was queried back | A dashboard JSON or an SDK import |

If the evidence row says "local", do not upgrade the claim in a status report.
If it says "partial", keep the named unexecuted surface visible.

## Reading a production lab

A complete Phase 6 lab has:

1. source and pinned dependencies;
2. reproducible setup and a declared host requirement;
3. tests with deterministic expectations;
4. a runnable demo or service path;
5. failure cases, including the one the lab triggers;
6. cleanup that removes containers, volumes and generated state;
7. `lab.json` with explicit evidence tags and limitations;
8. a README with Purpose, Requirements, Architecture, Technology choices,
   Directory structure, Dependencies, Build, Run, Test, Debugging, Performance,
   Security review, Packaging and release, Platform compatibility, Known
   limitations and Evidence.

Read the **Evidence** and **Known limitations** sections before the demo output.
A passing command proves only the command's assertions. A lab that starts
Prometheus does not prove that alerts reached a pager. A lab that restores a
logical dump does not prove point-in-time recovery. A lab that cross-compiles a
Windows binary does not prove Windows behaviour.

## Production readiness questions

Before calling a system production-ready, answer:

- What is the artifact digest, and is it the same one tested and deployed?
- What are the health, readiness and rollback signals?
- Which SLOs and error budgets apply, and who is paged?
- Where do logs, metrics and traces go, and how are they queried during an
  incident?
- Which authorization boundary protects each object, not just each route?
- What happens on duplicate delivery, timeout, retry or partial failure?
- What is the backup, restore and RTO evidence?
- Which dependencies are unsupported or unmaintained, and what is the exit plan?
- Which platforms were natively tested, and which are only cross-compiled?
- Which limitations are accepted, by whom, and until when?

If an answer is "the configuration exists", the capability is documented, not
demonstrated. That is a valid state; label it correctly.

## Related layers

- `references/engineering/repository/index.md` — repository-scale change, migration,
  testing and observability principles.
- `references/engineering/advanced/index.md` — runtime mechanisms and specialist depth.
- `references/engineering/deployment/ci-cd-and-release.md` — provider syntax and release
  foundations.
- `references/engineering/security/quality-security.md` — application and supply-chain security
  fundamentals.
- `references/application-types/backend-services/distributed-systems.md` — transport, consistency and
  messaging mechanics.
- `references/engineering/databases/databases.md` — schema, indexing and engine selection.
- `references/platforms/cross-platform/build-and-test-matrix.md` — compiler and CI matrix
  mechanics.
