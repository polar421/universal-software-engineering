---
title: "Autonomous implementation: multi-file changes that preserve behaviour"
topic: "engineering/autonomy/implementation"
scope: "How to implement features across modules, change APIs and schemas safely, add tests alongside code, and record which language ecosystems were executed versus documented"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://google.github.io/eng-practices/review/developer/small-cls.html
  - https://www.postgresql.org/docs/current/ddl-alter.html
  - https://12factor.net/config
  - https://semver.org/
related:
  - references/engineering/autonomy/index.md
  - references/engineering/autonomy/requirements-and-planning.md
  - references/engineering/autonomy/testing-engineering.md
  - references/engineering/autonomy/review-and-self-correction.md
  - references/engineering/repository/schema-migrations.md
  - references/engineering/method/engineering-workflow.md
---

# Autonomous implementation

Implementation is where an agent's model of the repository meets reality. The
goal is not the largest diff or the most elegant abstraction. It is the smallest
coherent change that satisfies the acceptance criteria, preserves existing
behaviour, and can be reviewed and rolled back.

`labs/autonomous-feature-implementation` implements the v2 notes feature as a
patch from a clean v1 baseline: six files changed, three modified and three
added, including a migration module and tests. The verifier applies the patch to
a fresh copy of `base/`, then runs ten tests against the patched tree. It does
not test the `final/` directory directly, which prevents a passing test run from
hiding a broken patch.

The language table below is an honesty table, not a claim of equal execution.
Phase 11 executed Python on Linux; the Rust, Go, C/C++, JVM, .NET, TypeScript,
shell, SQL and web rows name what was inspected or built in earlier phases and
what still lacks a local execution record.

## Change shape

A good change has:

- one reason to exist, stated in the task;
- a narrow diff with mechanical moves separated from behaviour changes;
- tests at the level of the risk;
- no unrelated formatting or dependency churn;
- a migration or compatibility path if data or contracts change;
- a rollback story that does not require rewriting history.

A feature that also reformats the repository is two changes pretending to be
one. Reviewers cannot see the behaviour through the noise, and a revert takes
the cleanup with it.

## Working from the plan

1. Re-read the acceptance criteria and impact analysis.
2. Run the existing tests before changing anything; record the baseline.
3. Change the smallest module that can carry the behaviour.
4. Add the test that would fail without the change.
5. Run the focused test, then the surrounding suite.
6. Update callers, schema, configuration and documentation.
7. Review the diff as if someone else wrote it.
8. Run the complete verification, including the packaged or patched form.

If step 2 fails, stop. A pre-existing red suite is not permission to ignore
failures; it is information about the baseline.

## Multi-file feature: the notes example

The v1 application has four modules: model, SQLite store, HTTP API and entry
point. The v2 feature adds:

| File | Change | Reason |
| --- | --- | --- |
| `notes/model.py` | tags, version, timestamps | carry new state without leaking SQL rows |
| `notes/migrations.py` | new module | explicit v1→v2 migration, idempotent |
| `notes/store.py` | tags, pagination, audit, compare-and-set update | domain and persistence rules |
| `notes/api.py` | query parameters, ETag, 409/428, history endpoint | HTTP contract |
| `notes/__main__.py` | unchanged behaviour | entry point stays stable |
| `tests/test_feature.py` | 10 unit/integration tests | prove criteria, not implementation |

The patch is generated from `base/` to `final/` with `difflib`, not hand-edited.
That makes the review artifact the same bytes that the verifier applies.

## Additive API changes

Prefer additive changes when clients exist:

- keep the old field or endpoint;
- add new fields rather than renaming;
- accept old and new request shapes during a transition;
- version only when semantics change, not when fields are added;
- document the deprecation and removal date.

The v2 list endpoint keeps `items` and adds `total`, `limit` and `offset`. Old
clients that read `items` continue to work; new clients can paginate. A breaking
change would have required a versioned route or a coordinated client release,
which the lab did not have.

## Database and schema changes

Schema changes are the highest-risk part of most features. Use expand/contract:

```text
1. Expand: add nullable columns, new tables, dual-write if needed.
2. Migrate: backfill in batches, verify counts and constraints.
3. Switch: read from the new shape behind a flag or deploy.
4. Contract: remove the old column only after no reader uses it.
```

Rules:

- never edit an applied migration; add a new one;
- make migrations idempotent where the tool allows;
- wrap multi-statement changes in a transaction;
- test old data → new schema, not only empty → new schema;
- keep a backup or a reversible step for destructive changes;
- measure lock time on large tables; a fast local migration can block production.

The notes migration adds columns with defaults, copies `created_at` into
`updated_at`, creates an audit table and sets `PRAGMA user_version = 2`. It runs
inside `BEGIN IMMEDIATE` and rolls back on error. The test creates a v1 table with
a row, migrates it, and asserts the row survives with tags `[]` and version 1.

## Preserve existing behaviour

Compatibility is a testable property. For each public behaviour, decide:

- unchanged and tested;
- intentionally changed, with a documented reason;
- newly added, with a test;
- removed, with a migration or deprecation path.

Run the old tests against the new code where possible. In the notes lab, the
final tests include the v1 behaviours (create, get, delete) plus the new ones.
The patch is applied to the baseline, so a missing file or a bad path fails before
the tests run.

## Dependencies

Add a dependency only when it removes more risk than it introduces:

- Is it maintained, licensed and pinned?
- Does it duplicate an existing capability?
- What is its transitive footprint and known vulnerability status?
- Can the standard library do the job at this scale?
- Does it work on every supported platform and runtime?

The notes and ledger labs use only the Python standard library. That is a
deliberate choice for reproducibility, not a claim that dependencies are bad.

## Configuration and documentation

Code changes that add a setting must update:

- the example configuration and its validation;
- the README or runbook;
- tests for default, invalid and explicit values;
- deployment manifests or environment documentation;
- the changelog, if the project keeps one.

A setting that exists only in code is undiscoverable; a setting documented but
not read is a lie.

## Language coverage: what was executed

Phase 11 executed Python only. Other ecosystems are represented by documentation
and by earlier phases, not by a new execution in this phase.

| Ecosystem | Phase 11 execution | Evidence elsewhere | Honest status |
| --- | --- | --- | --- |
| Python | yes: six labs, 40+ tests, packaged zipapp | many earlier labs | executed |
| Rust | no | Phase 4–10 compiled labs | documented here, not re-run |
| C/C++ | no | Phase 4–10 native labs | documented here, not re-run |
| Go | analysis only; no toolchain | goawk source analysed | static only |
| Java/Kotlin | no | earlier JVM labs | documented here, not re-run |
| C#/.NET | no | earlier .NET labs | documented here, not re-run |
| JavaScript/TypeScript | Node used for tooling only | earlier web labs | not an app execution this phase |
| Shell | yes: Makefiles and scripts | Phase 9–10 | executed as harness |
| SQL | yes: SQLite schemas, migrations, queries | Phase 10 PostgreSQL | executed locally |
| HTML/CSS/JS | served and HTTP-tested | earlier web labs | UI not browser-tested |

A language table is not mastery. It tells a reader where the evidence is.

## Refactoring without behaviour change

A refactor is successful when external behaviour is unchanged and the internal
structure improves against a stated goal. Use:

- characterisation tests before the change;
- a differential harness against the old implementation;
- architecture checks (module boundaries, function size, cycles);
- a public API signature check;
- a rollback plan if the refactor is large.

`labs/autonomous-refactoring` keeps the legacy monolith as the oracle, runs the
same six golden tests against both implementations, compares 1,000 seeded random
orders, and checks that the refactored package has five modules, no cycles and no
function longer than 22 lines. It does not claim the legacy behaviour was correct,
only that it was preserved.

## Avoid unnecessary rewrites

A rewrite is justified when:

- the existing design cannot meet a hard requirement;
- the cost of incremental change exceeds a bounded rewrite;
- behaviour can be characterised and the rewrite can be verified against it;
- the team accepts the migration and rollback cost.

It is not justified by taste, boredom, a new framework, or a belief that the code
is "legacy". Most autonomous agents should change less, not more.

## Failure modes

| Symptom | Cause | Correction |
| --- | --- | --- |
| Patch passes tests in `final/` but not when applied | Tests ran against the source tree, not the patched tree | Apply to a clean copy and test there |
| Old clients break | Response shape changed without versioning | Keep additive fields; version semantic changes |
| Migration works only on empty DB | No legacy fixture | Create v1 data, then migrate |
| Refactor changes rounding | No differential test | Compare old and new over seeded cases |
| Dependency added for one function | Habit or convenience | Use the standard library or justify the footprint |
| Diff includes formatting churn | Editor or formatter run across the repo | Separate mechanical changes into their own commit |

## Validation

Implementation is complete when:

- every acceptance criterion has a passing test or an explicit gap;
- the baseline suite passes before and after;
- the change applies cleanly to the intended base;
- schema changes have a migration test with legacy data;
- public contracts are unchanged or documented;
- no debug scaffolding, secrets or generated junk is included;
- the review pass has run and its findings are resolved or accepted.

Run the feature lab:

```fish
cd labs/autonomous-feature-implementation
make verify
```

Expected: six files changed, ten tests passing, migration from v1 to v2, and
the recorded HTTP status evidence. The limit line must say `single_process=yes`.

## Sources and related pages

- Google, small CLs: <https://google.github.io/eng-practices/review/developer/small-cls.html>
- PostgreSQL ALTER TABLE: <https://www.postgresql.org/docs/current/ddl-alter.html>
- Twelve-factor config: <https://12factor.net/config>
- Semantic versioning: <https://semver.org/>
- Planning: [requirements-and-planning.md](requirements-and-planning.md)
- Testing: [testing-engineering.md](testing-engineering.md)
- Review: [review-and-self-correction.md](review-and-self-correction.md)
- Migrations: [../engineering/schema-migrations.md](../repository/schema-migrations.md)
