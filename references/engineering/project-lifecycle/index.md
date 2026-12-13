---
title: "Project lifecycle: planning, delivery, operations and maintenance"
topic: "engineering/project-lifecycle/index"
scope: "Index of the Phase 16 references for requirements, repository and issue management, autonomous execution, CI/CD, release, deployment, observability, maintenance, cross-platform delivery, AI project management and the integrated application"
status: verified
last_verified: 2026-12-07
confidence: high
sources: []
related:
  - references/engineering/project-lifecycle/project-planning.md
  - references/engineering/project-lifecycle/repository-and-issues.md
  - references/engineering/project-lifecycle/autonomous-execution.md
  - references/engineering/project-lifecycle/cicd-engineering.md
  - references/engineering/project-lifecycle/release-engineering.md
  - references/engineering/project-lifecycle/deployment-and-operations.md
  - references/engineering/project-lifecycle/observability-and-operations.md
  - references/engineering/project-lifecycle/maintenance-and-dependencies.md
  - references/engineering/project-lifecycle/cross-platform-delivery.md
  - references/engineering/project-lifecycle/ai-project-execution.md
  - references/engineering/project-lifecycle/application-and-security.md
---

# Project lifecycle

Phases 4–15 teach the skill to build, test, secure and review software. Phase 16
adds the layer above a single change: deciding what to build, tracking the work,
executing it across process restarts, releasing it, deploying it, watching it
and maintaining it.

The pages in this group are backed by executable work in
`evaluations/phase-16/`, eight labs under `labs/`, and the integrated
application in `applications/project-operations-center/`. Documentation and
execution are kept separate: a page describes a mechanism, and the evaluation
ledger records which mechanism ran on this host.

## The pages

| Page | Question it answers |
| --- | --- |
| [Project planning](project-planning.md) | How does a requirement become a spec, tasks, milestones and a risk register? |
| [Repository and issues](repository-and-issues.md) | How is work tracked and changed in a real repository? |
| [Autonomous execution](autonomous-execution.md) | How does a project survive a process death without lying about completion? |
| [Local CI/CD](cicd-engineering.md) | What runs in a pipeline, and what does a local runner prove? |
| [Release engineering](release-engineering.md) | How is an artifact versioned, signed, installed, upgraded and rolled back? |
| [Deployment and operations](deployment-and-operations.md) | How are blue/green, canary, rolling updates, migrations and recovery exercised? |
| [Observability](observability-and-operations.md) | How do logs, metrics, traces, SLOs, alerts and incidents work together? |
| [Maintenance](maintenance-and-dependencies.md) | How are dependencies inventoried, assessed and upgraded with evidence? |
| [Cross-platform delivery](cross-platform-delivery.md) | Which targets were executed, cross-compiled, analysed or only documented? |
| [AI project execution](ai-project-execution.md) | What may an AI project manager do, and what can it never declare? |
| [The application](application-and-security.md) | How does the integrated operations center work and how is it secured? |

## The executable workbench

`evaluations/phase-16/workbench/` contains small, inspectable modules:

| Module | Responsibility |
| --- | --- |
| `common.py` | canonical JSON, hashing, atomic writes, ports, HTTP helpers |
| `planning.py` | specification, decomposition, dependencies, risks, milestones, change requests |
| `execution.py` | SQLite project state, task execution, checkpoints, recovery |
| `worker.py` | child process that executes a plan and can be killed |
| `repo.py` | real local Git fixtures and issue-board analysis |
| `cicd.py` | stages, jobs, cache, retries, approval, artifacts, reproducibility |
| `release.py` | semver, changelog, deterministic archive, signing, manifest, install, upgrade, rollback |
| `deploy.py` | services, health, router, blue/green, canary, rolling, migrations, backup, config rollback |
| `observability.py` | structured logs, metrics, spans, SLOs, alerts, incidents, dashboard |
| `maintenance.py` | inventory, advisories, licences, abandonment evidence, upgrade plans and tests |
| `ai_pm.py` | tool permissions, deterministic planner, verified project runner |
| `platforms.py` | Linux native, MinGW cross-compile, static analysis, documentation-only matrix |

The suite driver is `evaluations/phase-16/verify/run_suite.py`. It writes
`results.json`, `tasks.json`, `capabilities.json` and one evidence document per
executed check under `runs/evidence/`. Every evidence document names the exact
command, environment, exit code, assertions, artifacts and limitations. A
missing or failed check fails the suite; nothing is inferred from documentation.

## Reading order

1. Planning and issues: what the project is and how work is represented.
2. Autonomous execution: how work is actually run and recovered.
3. CI/CD and release: how a change becomes a verified artifact.
4. Deployment and observability: how it reaches a service and how failure is
   detected.
5. Maintenance: how it stays correct over time.
6. Cross-platform, AI and application: how the system is scoped and exposed.

## Completion semantics

The words used across Phase 16 are deliberate:

- **executed** — a command ran on this host and its exit status is recorded;
- **verified** — the named check passed and its evidence exists;
- **documented** — described, not executed; never counted as verified;
- **cross-compiled** — built for a target, not run there;
- **static analysis** — inspected without execution;
- **unavailable** — the environment cannot support the claim.

A capability matrix that blurs these categories is a bug. The Phase 16
`capabilities.json` and the capability matrix report use the same words and the
same counts.

## What this group does not cover

- Hosted CI, cloud deployment, production traffic and real users.
- Native Windows, macOS or Android execution.
- A live vulnerability feed or public registry.
- Independently trusted signing identities.
- Multi-host orchestration, distributed locking or a production database.
- Model-generated plans as evidence of engineering work.

Those boundaries are recorded in the capability matrix and in the final report,
with the documented task identifiers that describe them.

## Using the group

Start from the user's request:

- "plan this project" → planning page, then the planning lab;
- "manage this repository" → issues page, then the repository lab;
- "run this for days" → autonomous execution page, then the execution lab;
- "set up CI" → CI/CD page, then the CI lab;
- "release and deploy" → release and deployment pages, then those labs;
- "it is failing in production" → observability page;
- "upgrade dependencies" → maintenance page;
- "which platforms?" → cross-platform page;
- "can an agent run it?" → AI page and the verification gate.

The labs are the executable form of each page. Run a lab before repeating its
commands in a user's repository: the host may lack a tool, and the lab's
limitations section says what that means.
