---
title: "Repository engineering: working on software that already exists"
topic: "engineering/repository/index"
scope: "How to use the Phase 5 repository-engineering layer, which page owns which concern, and how documented guidance differs from executed and audited evidence"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://google.github.io/eng-practices/review/
  - https://12factor.net/
  - https://sre.google/workbook/table-of-contents/
  - https://dora.dev/guides/dora-metrics-four-keys/
related:
  - references/engineering/method/repository-analysis.md
  - references/engineering/method/engineering-workflow.md
  - references/engineering/advanced/index.md
  - evaluations/phase-5/suite.md
  - labs/README.md
---

# Repository engineering layer

Phase 3 explains how to choose and build software. Phase 4 explains how a
chosen technology behaves under production load. Phase 5 addresses the work most
engineers actually do: change a repository they did not write, without breaking
its users, data or operability.

This layer is deliberately procedural. Its pages describe baselines, seams,
migration phases, evidence, rollback and review. They link to the Phase 3 and 4
pages for mechanism rather than repeating catalogues.

## When to use this layer

Use it when any of these is true:

- the repository is unfamiliar, large, old or sparsely documented;
- the change crosses module, service, schema or ownership boundaries;
- a migration must keep old and new code running at the same time;
- a defect needs reproduction, tracing, profiling or concurrency evidence;
- a release needs a pipeline, rollback or an audit trail;
- a plan must distinguish what is documented from what was executed.

For a self-contained one-file change, use the short loop in `SKILL.md`. For
greenfield technology selection, use the relevant Phase 3 index. For runtime
internals and specialist mechanisms, use `references/engineering/advanced/index.md`.

## Route by task

| Task | Owning page | Read next when |
| --- | --- | --- |
| Understand an unfamiliar repository before editing it | `references/engineering/repository/repository-analysis.md` | The change crosses a service or schema boundary: read `service-architecture.md` |
| Establish a baseline, plan, implement incrementally, review the diff and commit | `references/engineering/repository/change-workflow.md` | The change is a migration: read `schema-migrations.md` or `api-evolution.md` |
| Refactor or modernise a legacy system without changing behaviour | `references/engineering/repository/legacy-modernization.md` | The work is funded as a portfolio: read `technical-debt.md` |
| Inventory, score and prioritise technical debt | `references/engineering/repository/technical-debt.md` | The debt is a dependency or framework problem: read `dependency-engineering.md` |
| Analyse a dependency graph, upgrade dependencies or audit supply chain risk | `references/engineering/repository/dependency-engineering.md` | The change is a database or API contract: read the migration pages |
| Design, version, deprecate or retire an API | `references/engineering/repository/api-evolution.md` | Consumers need contract tests: read `testing-architecture.md` |
| Change a live database schema safely | `references/engineering/repository/schema-migrations.md` | The schema crosses service ownership: read `service-architecture.md` |
| Choose a monolith or service boundary, or extract a service | `references/engineering/repository/service-architecture.md` | Events and retries need reliability controls: read `observability-reliability.md` |
| Diagnose a race, deadlock, leak or retention growth | `references/engineering/repository/concurrency-memory.md` | The symptom is latency rather than memory: read `performance-engineering.md` |
| Run a performance programme and install regression gates | `references/engineering/repository/performance-engineering.md` | Production needs SLOs and telemetry: read `observability-reliability.md` |
| Instrument logs, metrics and traces; run incidents and postmortems | `references/engineering/repository/observability-reliability.md` | The fix needs a safe release: read `ci-cd-release.md` |
| Design a test portfolio, regression harness or mutation gate | `references/engineering/repository/testing-architecture.md` | The suite runs in a pipeline: read `ci-cd-release.md` |
| Build, promote and roll back a release | `references/engineering/repository/ci-cd-release.md` | The change includes a schema migration: read `schema-migrations.md` |
| Threat-model an API, authorize objects, handle secrets and audit the SDK supply chain | `references/engineering/security/advanced-security.md`, `references/engineering/repository/dependency-engineering.md`, `references/engineering/repository/api-evolution.md` | A concrete service boundary needs patterns: read `service-architecture.md` |

## The seven evidence classes

A green check is not one kind of claim. Every Phase 5 lab and evaluation task is
tracked on seven independent dimensions:

| Dimension | What it establishes | What it does not establish |
| --- | --- | --- |
| Documented | A named page explains the mechanism and its failure modes | That anyone executed it |
| Static validated | Schemas, manifests, links, policies or source invariants were checked without running the product | Runtime behaviour |
| Compiled | A compiler or packager produced an artifact from the claimed source | That the artifact starts or behaves correctly |
| Unit tested | Isolated tests exercised the changed logic deterministically | Integration, deployment or platform behaviour |
| Integration tested | Multiple components ran together through a real boundary | Production load, failure injection or operations |
| Runtime tested | A demo or smoke path executed the built product and observed output | Performance, security or every platform |
| Independently audited | A separate review inspected evidence and source and recorded findings | That every possible defect was found |

The Phase 5 matrix reports these columns separately. A documentation-only task
scores as documentation coverage; it is never relabelled as execution evidence.
A lab that is `partial` passes its declared steps but names an unexecuted surface
in its README, `lab.json` and evaluation result.

Security engineering is deliberately cross-layer: `advanced/security.md` owns
threat modelling, authorization, secrets and browser/server controls; the Phase
5 dependency page owns SBOM, provenance and advisory triage; the API page owns
contract and abuse-case testing. There is no standalone Phase 5 security lab, so
the security capability is capped at Level 3 and evaluated as a documented
task, not as executed sensitivity testing. The evidence route is explicit here
rather than implied.

The canonical machine-readable record is
`evaluations/phase-5/results.json`, generated from `labs/results.json` and the
task definitions. The audit record lives in `reports/phase-5-audit-1.md`,
`phase-5-audit-2.md` and `phase-5-audit-3.md`.

## How to read a workflow page

Every page follows the same shape:

1. **When to use / when not** — the force that justifies the procedure.
2. **Workflow** — ordered steps with an exit criterion.
3. **Decision table** — the choice that changes the plan.
4. **Worked example** — commands, code or a diff, not a diagram alone.
5. **Failure cases** — symptom, cause and prevention.
6. **Validation** — what to run or observe before claiming success.
7. **Sources** — specifications and primary guidance.

If the page and the checked-out repository disagree, the repository wins.
Record the discrepancy; do not force the page's model onto code that does not
match it.

## Applying the layer to a real repository

```text
1. Reconnaissance       repository-analysis.md
2. Baseline             change-workflow.md (before any edit)
3. Locate the seam      repository-analysis.md + legacy-modernization.md
4. Plan                 change-workflow.md + implementation-plan template
5. Change incrementally change-workflow.md
6. Test targeted        testing-architecture.md
7. Test regression      testing-architecture.md
8. Review the diff      change-workflow.md + code-review template
9. Migrate safely       schema-migrations.md / api-evolution.md / dependency-engineering.md
10. Operate and release observability-reliability.md + ci-cd-release.md
11. Record the decision architecture-decision-record template
12. Audit the evidence  evaluations/phase-5/suite.md
```

Skipping reconnaissance or the baseline is not a shortcut. It moves the cost to
the review, where a change cannot be distinguished from a pre-existing failure.

## Boundaries with other layers

- `references/method/` owns the short engineering loop, evidence grades and
  selection method.
- `references/advanced/` owns runtime mechanism and specialist depth.
- `references/engineering/` owns repository-scale procedure and operating
  evidence.
- `labs/` contains executable projects; a page is not evidence that its workflow
  ran.
- `evaluations/phase-5/` is the scored, machine-readable record of which claims
  were documented, executed or audited.

## Failure modes of this layer itself

| Failure | Symptom | Correction |
| --- | --- | --- |
| Procedure theatre | A checklist is filled in without a baseline or observation | Require command output or a named artifact for each step |
| Documentation equals capability | A page is cited as proof that a migration or release ran | Check the evidence column; documentation scores no runtime credit |
| Copying a pattern | A service split or rewrite is justified by a diagram | Name the force that makes the simpler structure fail |
| Stale commands | Examples use flags removed in the installed version | Verify against the checked-out toolchain and record the version |
| Unnamed limitations | A lab is called verified while a platform was never run | Write the unexecuted surface in the README and result |

## Verification of this layer

```bash
node scripts/build-index.mjs
node scripts/validate.mjs
node scripts/check-inventory.mjs
node scripts/run-labs.mjs
node scripts/build-phase5.mjs
node scripts/check-phase5.mjs
python3 scripts/validate_frontmatter.py
```

A pass from `validate.mjs` proves routing and link integrity. A pass from
`check-phase5.mjs` proves the evaluation matrix agrees with recorded lab results;
it does not replace the lab run or the independent audits.
