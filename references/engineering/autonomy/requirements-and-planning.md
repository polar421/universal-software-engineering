---
title: "Requirements and engineering planning: from vague request to testable acceptance"
topic: "engineering/autonomy/requirements-and-planning"
scope: "How to separate required behaviour from optional improvement, expose ambiguity, write acceptance criteria, analyse impact and produce a plan whose completion can be checked"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://requirementsengineering.org/
  - https://adr.github.io/
  - https://google.github.io/eng-practices/review/developer/small-cls.html
  - https://www.atlassian.com/incident-management/postmortem/templates
related:
  - references/engineering/autonomy/index.md
  - references/engineering/autonomy/repository-intelligence.md
  - references/engineering/autonomy/implementation.md
  - references/engineering/method/engineering-workflow.md
  - templates/autonomy-task-specification.md
  - templates/implementation-plan.md
  - templates/acceptance-criteria.md
  - templates/architecture-decision-record.md
  - templates/risk-assessment.md
  - templates/change-impact-analysis.md
---

# Requirements and engineering planning

A vague request is not an implementation plan. "Add tags to notes" could mean a
free-text field, a normalised many-to-many relation, a search filter, a bulk
import format, or a UI dropdown. An autonomous agent that starts coding before
resolving those meanings produces plausible code that solves the wrong problem.

`labs/autonomous-feature-implementation` is the worked example. The request was
narrowed to: tags on notes, filtering by tag, pagination, optimistic concurrency
with ETags, and an audit history, while preserving the v1 create/read/delete
behaviour and migrating existing rows without loss. Each of those became a test.

The plan states the target platform as a requirement, not an afterthought. Phase
11 executes on Linux x86-64; Windows and macOS compatibility are documented from
source or cross-build evidence and never reported as native runs.

## Separate the request into four buckets

| Bucket | Question | Action |
| --- | --- | --- |
| Required | What must be true for the user to accept the work? | Acceptance criteria and tests |
| Explicitly optional | What did the user mention as a nice-to-have? | List, do not build unless cheap and safe |
| Implied by the system | What existing contracts must not break? | Compatibility checks |
| Out of scope | What is adjacent but not asked for? | Say so in the plan |

Do not silently promote optional work into required work. Scope creep is not
initiative; it is unrequested risk.

## Find the actual requirement

Read the request literally, then inspect the repository before interpreting it.
The code often answers questions the request leaves open:

- Is there an existing tag concept, or only a text column?
- Does the API have a versioning or ETag convention?
- Is pagination already used elsewhere, with a specific parameter shape?
- Are migrations forward-only?
- Which clients consume the endpoint?

If the answer changes observable behaviour and you cannot determine it safely,
ask one focused question. Otherwise choose the smallest reversible interpretation
and state it as an assumption in the plan.

## Ambiguities and decisions

Record each ambiguity with the decision and its consequence:

```text
Ambiguity: should tags be case-sensitive?
Decision: lowercase and de-duplicate on write.
Consequence: "Work" and "work" are the same tag; existing data has no tags.
Reversible: yes, with a migration; no external contract depends on case.
```

A decision log is more useful than a long requirements document because it shows
where the implementation could have gone another way.

## Acceptance criteria

An acceptance criterion is observable and falsifiable. It names the actor, the
action, the expected result and the failure mode where relevant.

Bad:

- "Tags work."
- "API is improved."
- "Tests pass."

Good:

```text
AC-1  POST /notes with tags ["home", "Errand"] returns 201, and a subsequent
      GET returns tags ["home", "errand"] in that order.
AC-2  GET /notes?tag=home returns only notes containing that tag, and `total`
      reflects the filtered count, not the whole table.
AC-3  PUT /notes/{id} without If-Match returns 428; with a stale ETag returns
      409 and does not change the row.
AC-4  Opening a v1 SQLite database preserves every existing row and gives it
      tags=[], version=1, updated_at=created_at.
AC-5  The v1 tests still pass unchanged against the v2 code, except where the
      response envelope intentionally changed (documented).
```

Every criterion should map to at least one test. If it cannot be tested, either
it is not observable or the test environment is missing; say which.

## Traceability

Maintain a table from requirement to code to test to evidence:

| Requirement | Code | Test | Evidence |
| --- | --- | --- | --- |
| AC-1 tags normalised | `final/notes/store.py` | `test_post_and_get_with_etag` | `Ran 10 tests ... OK` |
| AC-2 tag filter | `final/notes/api.py` | `test_pagination_and_tag_filter` | recorded step output |
| AC-3 optimistic concurrency | `final/notes/api.py` | `test_optimistic_update_and_conflict` | 409 assertion |
| AC-4 migration | `final/notes/migrations.py` | `test_v1_database_migrates_without_losing_rows` | `migrated_from == 1` |
| AC-5 compatibility | patch applies to `base/` | baseline copy test run | `feature.patch` |

Traceability is not paperwork. When a test fails, the table tells you which
requirement is at risk and which code owns it.

## Impact analysis

Before editing, list the blast radius:

- Files and modules that must change.
- Public API and response-shape changes.
- Database schema and migration impact.
- Configuration and environment changes.
- Callers, tests and documentation that depend on the old behaviour.
- Build, packaging and deployment changes.
- Security and performance consequences.

Classify each as direct, indirect or none, with evidence. "No other callers"
requires a search, not an assumption. In the notes lab, the v1 GET returned
`{"items": [...]}`; v2 kept that envelope and added `total`, `limit`, `offset`,
so the change was additive for existing clients. That decision belongs in the
plan, not in a commit message discovered later.

## Complexity estimate

Estimate by uncertainty, not only by file count:

| Level | Signals | Planning response |
| --- | --- | --- |
| Small | one module, existing tests, reversible | direct change plus focused test |
| Medium | several modules, schema or API change, new tests | written plan, migration, integration test |
| Large | cross-cutting contract, concurrency, data migration | staged plan, rollback, independent review |
| Unknown | unfamiliar stack or missing toolchain | time-boxed spike, then re-estimate |

The notes feature is medium: three modified modules, one new migration module and
a test module, with a schema migration and an API contract addition. The plan
predicted the patch would touch six files; the generated patch touched six.

## Break work into verifiable tasks

A task is verifiable when it has a command and an expected observation:

```text
T1  Add schema migration and migration test.
    Verify: python3 -m unittest ...test_v1_database_migrates... -v
T2  Add tags and filtering to store and API.
    Verify: tag filter integration test returns only matching notes.
T3  Add ETag precondition handling.
    Verify: missing If-Match -> 428; stale -> 409; current -> 200 v2.
T4  Add audit history.
    Verify: create then update produces actions ["create", "update"].
T5  Apply the complete patch to a clean v1 copy.
    Verify: patch exits 0; full suite passes from the patched tree.
```

Order tasks so each leaves the repository in a testable state. Do not batch
unrelated refactors into a feature change; they make review and rollback harder.

## Define testing before implementation

Write the test plan before writing code:

- Unit: validation, migration, version arithmetic.
- Integration: HTTP status codes, JSON shape, ETag, filtering.
- Regression: v1 rows survive migration; old endpoints still answer.
- Runtime: the packaged application or patched tree actually runs.
- Out of scope: browser UI, multi-process concurrency, auth.

This ordering catches a common failure: the implementation defines what is easy
to test, and the requirement quietly shrinks to match.

## Architecture decision record

Use an ADR when a choice is consequential and not obvious:

```text
Title: optimistic concurrency with ETag versions
Status: accepted
Context: two clients can update the same note; last-write-wins loses data.
Decision: every note carries an integer version; PUT requires If-Match.
Consequences: clients must read before write; stale writes get 409; no locking.
Alternatives: row locks (not portable to stateless HTTP), timestamps (clock skew).
```

Keep it short. An ADR that restates the code is not a decision record.

## Risk assessment

| Risk | Likelihood | Impact | Mitigation | Residual |
| --- | --- | --- | --- | --- |
| Migration loses rows | low | high | copy table, test old data, transaction | not tested on a production-sized DB |
| Clients omit If-Match | medium | medium | 428 with clear error | clients must change |
| Tag filter misses JSON edge cases | medium | medium | normalise and test | SQLite LIKE only |
| Patch fails on drifted baseline | medium | high | apply to clean copy | baseline is vendored |

Name residual risk after mitigation. A risk table that ends with "none" is
usually hiding something.

## Change impact analysis template

```text
Change: <one sentence>
Affected: <files/modules>
Public contract: <unchanged / additive / breaking>
Data: <schema, migration, backfill, rollback>
Dependencies: <new, removed, version changes>
Operations: <config, metrics, alerts, runbook>
Tests: <new, updated, removed, not run>
Rollback: <command or procedure>
```

## Failure modes

| Symptom | Cause | Correction |
| --- | --- | --- |
| Plan is a file list | No acceptance criteria | Write observable criteria first |
| Every request becomes a rewrite | No scope boundary | Name required vs optional and out-of-scope |
| Tests mirror implementation | Tests written after code | Write criteria and test plan first |
| "No impact" claim | No caller search | Search references and record the command |
| Migration tested only on empty DB | No legacy fixture | Create v1 schema with rows, then migrate |
| Plan grows during work | Unreviewed scope creep | Record new work as follow-up, not silent inclusion |

## Validation

A plan is ready when:

- every required behaviour has an acceptance criterion;
- every criterion has a planned test and a command;
- the impact analysis names files and public contracts;
- migration and rollback are described, not implied;
- out-of-scope work and assumptions are written down;
- the smallest first task can be completed and verified independently.

Use `templates/autonomy-task-specification.md`, `templates/acceptance-criteria.md`,
`templates/implementation-plan.md`, `templates/architecture-decision-record.md`,
`templates/risk-assessment.md` and `templates/change-impact-analysis.md`.

## Sources and related pages

- Requirements engineering community: <https://requirementsengineering.org/>
- Architecture decision records: <https://adr.github.io/>
- Google, small CLs: <https://google.github.io/eng-practices/review/developer/small-cls.html>
- Incident postmortem template: <https://www.atlassian.com/incident-management/postmortem/templates>
- Repository evidence: [repository-intelligence.md](repository-intelligence.md)
- Implementation: [implementation.md](implementation.md)
- Workflow: [../method/engineering-workflow.md](../method/engineering-workflow.md)
