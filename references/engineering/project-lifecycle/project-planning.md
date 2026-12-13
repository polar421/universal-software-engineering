---
title: "Project planning and requirements engineering"
topic: "engineering/project-lifecycle/project-planning"
scope: "Turning a software requirement into a specification, acceptance criteria, dependency graph, milestones, risk register, estimates and a verification plan that can be executed and checked"
status: verified
last_verified: 2026-12-07
confidence: high
sources: []
related:
  - references/engineering/project-lifecycle/index.md
  - references/engineering/project-lifecycle/repository-and-issues.md
  - references/engineering/project-lifecycle/autonomous-execution.md
  - evaluations/phase-16/tasks.json
  - labs/project-requirements-and-planning/README.md
---

# Project planning and requirements engineering

Planning is not a document produced before work starts and then ignored. It is
the set of decisions that lets an engineer decide what to do next, what not to
do, and how anyone will know that a piece of work is finished. This page covers
the executable planning model in `evaluations/phase-16/workbench/planning.py`
and the judgement that the code cannot supply.

## What a specification must contain

A specification that can be executed has six parts:

1. **Goal** — the outcome in one sentence, with the actor and the change.
2. **Functional requirements** — observable behaviour, each with an identifier.
3. **Nonfunctional requirements** — measurable targets for reliability,
   performance, security, accessibility or operability.
4. **Constraints** — the environment, budget, compatibility and policy limits
   that remove design options.
5. **Acceptance criteria** — a testable statement of done for each requirement.
6. **Out of scope** — the work that will not be done, so it cannot be assumed.

The workbench accepts a JSON specification and rejects an empty one with
`INVALID_SPEC`, an unknown priority or a non-positive estimate. Normalisation
fills stable identifiers (`F1`, `N1`) and preserves the original text. The
planner never invents a missing product decision: a requirement without
acceptance criteria is reported as a quality finding, not converted into false
confidence.

```json
{
  "id": "field-inventory",
  "name": "Field inventory synchronisation",
  "functional": [
    {"id": "F1", "priority": "must", "estimate_hours": 10,
     "description": "A field worker records a stock count while disconnected.",
     "acceptance": ["A count survives restart", "A malformed count is rejected"]}
  ],
  "nonfunctional": [
    {"id": "N1", "category": "reliability", "priority": "must",
     "description": "A retried sync never duplicates stock.",
     "target": "zero duplicates over 200 replays"}
  ],
  "constraints": ["Linux x86-64 only", "No external queue service"]
}
```

## Decomposition rules

The planner builds a small, reviewable graph rather than a flat list:

- a design task that confirms architecture and acceptance criteria;
- one implementation task and one verification task per functional requirement;
- one task per nonfunctional requirement, owned by the relevant role;
- an integration task that depends on every verification task;
- a documentation task (rollback, limitations, runbook);
- a release task that depends on integration and documentation.

Each task carries its requirement, acceptance criteria, estimate, role and
verification method. The graph is validated: duplicate identifiers, dangling
dependencies, cycles, missing acceptance criteria and uncovered requirements are
errors, not warnings. `T16-004` checks coverage, `T16-005` checks that every task
follows its dependencies, and `T16-002` proves that a cycle is rejected.

## Acceptance criteria that can fail

An acceptance criterion is useful when a reasonable engineer could write a test
that distinguishes pass from fail. Prefer:

- a concrete observation (`a replayed request does not double count`);
- a boundary (`a batch of 500 counts completes under two seconds on this host`);
- a negative case (`a payload with a different idempotency key is rejected`);
- an evidence requirement (`the measured result and environment are recorded`).

Avoid `works correctly`, `is fast` and `is secure`. The quality checker flags
vague terms and a must-have requirement without criteria (`T16-003`). The check
is lexical: it catches common failures, not every ambiguous sentence. A human
review is still the final authority on whether the criteria describe the right
product.

## Dependency graphs, ordering and the critical path

Dependencies are directed edges: `T-test-F1` depends on `T-impl-F1`. A valid
order is a topological sort; the workbench breaks ties by priority and then by
identifier so the same specification always produces the same order. The
critical path is the longest chain by estimated hours; it is the lower bound on
calendar time when work can proceed in parallel. `parallelism` is the ratio of
total estimate to critical-path hours and is a planning signal, not a promise.

Estimates are forecasts with uncertainty. Record the basis (`implementation
hours`, `test at 40% of implementation`) and revisit them when a task exceeds
its estimate. The planner's arithmetic is deterministic and testable; the
numbers themselves are only as good as the people who supplied them.

## Milestones and exit criteria

A milestone is a review point, not a date. Each one lists its tasks and explicit
exit criteria:

| Milestone | Content | Exit |
| --- | --- | --- |
| M1 Discovery | architecture decision, acceptance criteria | ADR approved; every must-have testable |
| M2 Core | implementation and verification tasks | each must-have implemented and tested |
| M3 Verification | integration and full suite | every planned check has a result; failures listed |
| M4 Release | documentation and release candidate | artifact signed and hashed; upgrade and rollback exercised |

A milestone whose tasks are not complete is not reached, even if the calendar
says otherwise. Reports should name the unfinished tasks instead of shading the
status.

## Risk registers

A risk has a description, likelihood, impact, score, mitigation and owner. The
workbench multiplies likelihood by impact (low=1, medium=2, high=3), adds a
constraint risk when constraints exist, always includes an integration risk, and
sorts by descending score. That ordering is a prompt for attention, not a
probability.

Useful risks are specific: `clock skew reorders offline counts` is actionable;
`technical debt` is not. Mitigations should change the plan — a server sequence
number, a canary, a backup restore rehearsal — rather than restate the risk.

## Scope changes

A change request is applied to a copy of the specification and the plan is
regenerated. `plan_diff` reports added and removed tasks, added requirements,
whether the critical path changed and both plan hashes. The execution engine
keeps completed work and only schedules the new or unfinished tasks, so a change
does not silently discard verified evidence. Remove a requirement only with an
explicit decision record; an empty plan is a decision, not an accident.

## Verification plans

Every task names a check and the evidence it must produce. The plan also marks
whether a negative case is expected. This is the bridge to the evaluation
suite: a task is not complete because code exists, but because the named check
ran and its result is stored. The Phase 16 suite records an evidence file per
check with command, environment, exit code, assertions, artifact hashes and
limitations.

## Stakeholders and communication

List the people who can say no. For each, record what they need to see:
operations needs a rollback and a health check; security needs a threat boundary
and evidence; finance needs an estimate range; support needs known failures.
Communication is part of the plan: a weekly status that names completed tasks,
next tasks, blocked tasks and changed risks is more useful than a percentage.

## Completion criteria

A project is complete when every must-have requirement has a passing check and
recorded evidence, known failures are documented, the artifact is reproducible
and verified, installation/upgrade/rollback have been exercised, and the
limitations are explicit. `verified` means observed on this host; `documented`
means described but not executed. Reports must keep those words distinct.

## Limitations

- The sample specification and estimates are fixtures, not stakeholder input.
- Quality checks are lexical and cannot judge product value.
- Critical-path arithmetic assumes independent tasks and stable estimates.
- No calendar, cost model, team capacity or dependency on external teams is
  simulated.
- The planner does not replace a design review or an architecture decision.
