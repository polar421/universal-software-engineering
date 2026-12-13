---
title: "Testing architecture: risk-based evidence for a changing repository"
topic: "engineering/repository/testing-architecture"
scope: "Design a test portfolio around repository risk, make regression evidence reproducible, govern flaky tests, and report separate evidence classes instead of a single green badge"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://martinfowler.com/articles/practical-test-pyramid.html
  - https://hypothesis.readthedocs.io/en/latest/
  - https://stryker-mutator.io/docs/
  - https://testing.googleblog.com/2015/04/just-say-no-to-more-end-to-end-tests.html
  - https://docs.pytest.org/en/stable/how-to/fixtures.html
  - https://abseil.io/resources/swe-book/html/ch11.html
related:
  - references/engineering/testing/testing.md
  - references/engineering/debugging/advanced-debugging.md
  - references/engineering/method/evidence-and-reporting.md
  - labs/mutation-regression/README.md
  - labs/legacy-modernization/README.md
---

# Testing architecture

A test suite is an evidence-production system. Its job is to fail when a real
defect is present, pass when behaviour is correct, and do so fast enough that
people run it before merging. Coverage, test counts and a green badge are
outputs of that system, not proof that it works. A repository with 4,000 tests
can still ship a broken tax calculation if every test mocks the calculation.

This page owns the **architecture and governance of the suite**: how to allocate
tests by risk, how to keep them deterministic, how to structure regression
evidence, how to treat flaky tests, and how to report what was actually proven.
The mechanics of a particular technique — fixtures, property strategies,
mutation operators, browser drivers — are in `references/engineering/testing/testing.md`.
Read that when you need syntax; read this page when you need to decide what the
repository should test and what a passing run is allowed to claim.

## When to use this page

- A repository has tests but regressions still escape, or the suite is slow and
  distrusted.
- A refactor, migration or dependency upgrade needs a behaviour-preserving
  safety net before code moves.
- A bug fix needs a regression test that would have failed before the fix.
- A team is debating the shape of the pyramid, contract tests or end-to-end
  coverage.
- CI must select a useful subset without pretending it ran everything.
- A completion report needs to distinguish "unit tested" from "compiled" and
  "runtime tested".

## When not to use this page

- The code has no defined behaviour to test. Specify the contract first.
- The only question is how to write a fixture or mock in one framework; use the
  ecosystem page and `references/engineering/testing/testing.md`.
- The code is a one-line throwaway script with no consumers. A smoke check may
  be proportionate.
- The failure is a performance, security or usability defect that needs a
  different measurement. Tests can encode those budgets, but they do not replace
  profiling, threat modelling or user research.

## Contents

- [Workflow](#workflow)
- [1. Start from risk, not a pyramid diagram](#1-start-from-risk-not-a-pyramid-diagram)
- [2. The portfolio](#2-the-portfolio)
- [3. Contracts and seams](#3-contracts-and-seams)
- [4. Determinism and fixtures](#4-determinism-and-fixtures)
- [5. Property, mutation and approval testing](#5-property-mutation-and-approval-testing)
- [6. The regression harness](#6-the-regression-harness)
- [7. Flaky tests are defects](#7-flaky-tests-are-defects)
- [8. Coverage and what it cannot tell you](#8-coverage-and-what-it-cannot-tell-you)
- [9. Test selection in CI](#9-test-selection-in-ci)
- [10. Test data, privacy and production copies](#10-test-data-privacy-and-production-copies)
- [11. Evidence classes](#11-evidence-classes)
- [12. Worked example: a real lab](#12-worked-example-a-real-lab)
- [13. Reporting a test result](#13-reporting-a-test-result)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)

## Workflow

1. **Map risk to observable failure.** For each critical behaviour, name the
   defect and the lowest test level that can see it.
2. **Choose the portfolio.** Unit, component, contract, integration, end-to-end,
   property and reliability tests in proportion to risk and cost.
3. **Make the environment deterministic.** Control time, randomness, network,
   locale, IDs, data and execution order.
4. **Write the regression test first.** It must fail for the reported reason on
   the unfixed revision, then pass after the fix.
5. **Measure the suite, not just the count.** Mutation/property coverage where
   valuable; review survivors and untested risk areas.
6. **Run the right subset in CI.** Fast gate, integration, full matrix and
   scheduled reliability; record what was skipped.
7. **Govern flakes.** Owner, deadline, quarantine policy; never let retries hide
   a real failure.
8. **Report separate evidence classes.** Documented, static, compiled, unit,
   integration, runtime and independently audited are different claims.

## 1. Start from risk, not a pyramid diagram

The test pyramid is a useful default, not a law. The right distribution depends
on where defects are likely and where a test can observe the failure:

| Risk | Example | Test that can catch it | Test that cannot |
| --- | --- | --- | --- |
| Pure logic | tax rounding, permissions | table/property unit test | browser click test |
| Boundary integration | SQL dialect, HTTP client | contract/integration test | mock-only unit test |
| Wiring | route not registered, DI missing | application boot test | isolated handler test |
| Schema/data | migration loses a column | migration test on real engine | schema snapshot alone |
| User journey | checkout flow broken | one end-to-end happy path | 200 unit tests |
| Compatibility | old client breaks on v2 | consumer contract test | server-only test |
| Concurrency | lost update, deadlock | stress/barrier test | single-thread test |
| Performance | p95 regression | benchmark gate | functional test |
| Security | authorization bypass | negative integration test | happy-path test |
| Operability | health check lies | fault-injection/readiness test | unit test of status code |

Ask two questions for every proposed test: *what defect would make it fail?* and
*how else would that defect be caught?* If the answer to the first is "none",
the test is decoration. If the answer to the second is "the same test at a lower
level", the higher-level test may still be worth one copy for wiring, but not ten.

Place the test at the lowest level that can observe the real failure mode. A
database query cannot be validated by a mock that returns the rows the test
wants; the mock removes the exact behaviour under test. Conversely, a pure
rounding rule does not need a container, a browser and a network.

## 2. The portfolio

A healthy repository usually has several distinct test products:

| Layer | Scope | Speed | Main value | Typical share |
| --- | --- | --- | --- | --- |
| Static analysis | types, lint, schema, policy | seconds | prevents classes of defect | not a test count |
| Unit | one function/module, real logic | ms | fast diagnosis, edge cases | largest by count |
| Component | module + real adapter | 100 ms–seconds | wiring and I/O boundaries | medium |
| Contract | producer/consumer agreement | seconds | compatibility across versions | per interface |
| Integration | service + database/queue | seconds | transactions, queries, serialization | small but critical |
| End-to-end | user-visible journey | seconds–minutes | wiring across the whole system | one per critical path |
| Property/fuzz | generated inputs | seconds–minutes | unknown edge cases | per parser/invariant |
| Mutation | tests vs injected faults | minutes | suite fault detection | periodic |
| Performance | workload vs budget | minutes | latency/throughput regression | nightly or dedicated |
| Reliability | faults, load, soak | minutes–hours | recovery and capacity | scheduled |

The shares are starting points, not quotas. A compiler or a data pipeline may
justify many integration tests. A UI with a stable API may need very few
end-to-end tests if component tests render the real markup. A library with no
I/O should be almost entirely unit and property tests.

Every layer needs an owner and a failure policy. A nightly suite that nobody
reads is not a safety net; it is a log archive.

## 3. Contracts and seams

Most expensive regressions happen at seams: between a service and its client,
between code and a schema, between a library and its consumers. Test the seam
with the real contract, not with a mock of your own assumptions.

**Consumer-driven contracts.** The consumer publishes the requests it makes and
the responses it needs. The producer verifies those expectations in its own
pipeline. This catches the additive change that is technically backward
compatible but breaks a strict parser, and the field removal that a
producer-only test never notices.

**Schema contracts.** Validate migrations against a real database engine and a
snapshot of the previous schema. A migration test should apply the migration to
seeded old data, assert the new invariants, and (where supported) roll back.
SQLite is not PostgreSQL; a passing SQLite test does not prove a production
`ALTER TABLE` will avoid a lock.

**API contracts.** Keep an explicit contract file (OpenAPI, protobuf, JSON
Schema) and test that routes, status codes and required fields match it. Drift
between documentation and implementation is a defect even when both "work".

**Framework boundaries.** When replacing a router, template engine or ORM, build
a parity harness: run the same inputs through the old and new implementations
and compare the externally visible outputs. This is stronger than rewriting the
tests against the new implementation, which can quietly accept new behaviour.

## 4. Determinism and fixtures

A flaky test destroys trust in every other test. Remove the sources of
non-determinism:

| Source | Control |
| --- | --- |
| Current time | inject a clock; freeze in tests; store UTC |
| Randomness | seed the generator; log the seed on failure |
| Network | local server/fake with a fixed contract; no public internet |
| Filesystem order | sort directory listings; use explicit paths |
| Locale/timezone | set explicitly in the test process |
| Concurrency | barriers and bounded waits, not sleeps |
| Database state | transaction rollback or a fresh schema per test |
| IDs | injectable generator or normalize before comparison |
| Floating point | compare with tolerance or exact decimal type |
| External service | contract fake, not a shared staging dependency |

Fixtures should be small, named and owned. A 10,000-row fixture that every test
mutates creates order dependence and slow feedback. Prefer a builder that makes
the relevant field explicit and fills the rest with valid defaults. A test named
`rejects_expired_token` should show the expiry in the test body, not hide it in a
global fixture.

Do not share mutable state between tests. If a test needs a database, give it a
transaction or a unique schema; if it needs a temp directory, create one per
test and remove it in teardown. A test that passes only when run after another
test is not a test; it is a sequence.

## 5. Property, mutation and approval testing

**Property-based testing** states invariants and generates inputs: encode/decode
round trips, sorting preserves elements, totals equal the sum of parts, a parser
never panics. It finds edge cases a table misses. Keep the failing seed and add
the minimized case as a deterministic regression test. Bound the generator so a
failure is reproducible and the suite finishes.

**Mutation testing** asks whether the suite can detect small faults. The harness
changes an operator, constant or boundary, runs the tests, and classifies the
mutant as killed or survived. A high mutation score is stronger evidence than
line coverage because it measures assertions and fault detection, not execution.
It is also slower and can produce equivalent mutants that no test can kill;
triage survivors instead of chasing 100%.

**Approval/golden tests** compare a complete output against a reviewed snapshot.
They are excellent for serializers, generated reports and refactor parity, and
dangerous when the snapshot is updated blindly. Every snapshot change needs a
reviewer who can explain why the output changed. Store snapshots as text when
possible so diffs are readable.

Use all three where they fit; do not replace deterministic example tests with
property tests that are hard to diagnose, or mutation tests with a coverage
threshold that can be gamed.

## 6. The regression harness

A bug fix is not complete until the defect has a test that fails without the fix.

Workflow:

1. **Reproduce the report** with the smallest input that shows the wrong
   behaviour. Record the environment and the observed/expected result.
2. **Reduce** the input until every remaining element is necessary. This often
   reveals the actual boundary condition.
3. **Write the test first** and run it against the unfixed code. It must fail for
   the expected reason, not because of a missing fixture.
4. **Fix the cause**, not the symptom. Re-run the test; it must pass.
5. **Re-run the surrounding suite** to catch a regression caused by the fix.
6. **Keep the test** at the lowest level that reproduces the bug. Name it after
   the behaviour, not the ticket number.
7. **Record the evidence**: failing output before, passing output after, command
   and revision.

If the test passes before the fix, it does not cover the defect. Either the
reproduction is wrong, the test is asserting the wrong thing, or the code path
is not the one the user hit. Do not "fix" the test by weakening the assertion.

For a defect that spans modules, add one test at the seam where the wrong value
enters and one at the user-visible boundary. The first localises future failures;
the second proves the contract. Do not add five copies at every layer.

## 7. Flaky tests are defects

A test that fails intermittently without a code change is a defect in the test,
the code's determinism, or the environment. Quarantining it hides the signal;
deleting it loses coverage. Treat it as an incident with a short deadline.

| Response | When | Requirement |
| --- | --- | --- |
| Fix immediately | blocks the main branch | identify the non-determinism |
| Quarantine with owner | intermittently blocks; cause not yet known | issue, owner, expiry, not in required gate |
| Delete | tests a removed feature or cannot be made deterministic | record why, replace if behaviour matters |
| Increase timeout | only if the operation is legitimately slow | measure, do not mask a hang |
| Retry automatically | only as a temporary diagnostic | count retries; never let a retry hide a real failure |

Track flake rate per test, not just pass rate. A test that fails 1 in 200 runs
will fail a large matrix eventually. Common causes are sleeps, port collisions,
shared databases, time zones, unordered collections and tests that depend on
execution order. Fix the cause; a retry button is not a fix.

## 8. Coverage and what it cannot tell you

Coverage measures which lines or branches were executed by the suite. It does
not measure whether the assertions were meaningful, whether the inputs were
representative, or whether the outputs were checked.

Useful uses:

- find large untested areas in a new or risky module;
- enforce a ratchet so coverage cannot fall sharply;
- compare coverage of a change against its surrounding code;
- identify dead code that no test or production path reaches.

Unsafe uses:

- a universal percentage target that rewards assertion-free tests;
- excluding difficult code to hit the number;
- treating 100% line coverage as proof of correctness;
- comparing coverage across languages with different instrumentation.

Prefer **risk coverage**: every critical path has at least one test at a level
that can fail for the real defect, and every fixed bug has a regression test.
Report both the coverage number and the untested risk areas.

## 9. Test selection in CI

CI should run enough to block a bad merge without making every change wait for
the full matrix.

| Stage | Trigger | Contents | Budget |
| --- | --- | --- | --- |
| Fast gate | every push | lint, types, unit, changed-component tests | < 5 min |
| Integration | every PR | database/queue/contract tests | < 15 min |
| Full matrix | merge queue/nightly | platforms, browsers, versions | hours |
| Reliability | nightly/weekly | load, soak, fault injection, mutation | scheduled |
| Release gate | release candidate | signed artifact, end-to-end smoke, migration rehearsal | before deploy |

Changed-path selection can reduce feedback time, but it must be conservative:
a change to a shared schema, build file, dependency lock or test helper should
run the full relevant suite. Never let "no test files changed" skip tests for a
production code change. Record which tests were skipped and why; a green
changed-path run is not a full-suite pass.

Parallelize by isolation, not by sharing a database. Sharding must produce the
same result as a serial run; a test that only passes in one shard is flaky.

## 10. Test data, privacy and production copies

Test data is part of the architecture. A suite that depends on a production
dump is either a privacy incident waiting to happen or a suite that cannot run
in CI.

| Data source | Use when | Controls |
| --- | --- | --- |
| Hand-built fixtures | the shape is simple and stable | review for realism and edge cases |
| Generated data | scale, distributions, property tests | seeded, reproducible, labelled synthetic |
| Anonymized production copy | only when real distributions are essential | irreversible de-identification, access control, retention |
| Production replica | read-only verification of a migration or query | no writes, no broad access, time-boxed |
| Live production | never for automated tests | not a test environment |

Anonymization is harder than removing names. Combinations of postcode, birth
date, order history and device can re-identify a person. Hashing an email does
not make the rest of the record safe, and a pseudonymous ID can still be joined
to other data. If a production copy is unavoidable, minimize fields, aggregate
where possible, restrict who can read it, set an expiry, and record the legal
basis. Do not commit it to the repository or bake it into a container image.

Tests must not depend on the current date, a live third-party account or a
shared staging database. Those dependencies turn a privacy decision into a
flakiness source. Generate the smallest dataset that exercises the risk and
state which production properties it does not reproduce.

Failure messages and snapshots can leak data too. A failed assertion that
prints a full request body, token or personal record has moved the exposure
from the database to the CI log. Redact captured values at the assertion
boundary and test the redaction, as the observability lab does for logs.

## 11. Evidence classes

A single "tested" checkbox conflates very different claims. Track these
separately, and say which apply:

| Class | Meaning | Evidence |
| --- | --- | --- |
| Documented | the procedure/contract is written down | page, README, ADR |
| Static validated | syntax, types, schema, policy checked without running the product | linter/validator output |
| Compiled | source built into the target artifact | build log, artifact hash |
| Unit tested | functions/modules exercised in isolation with assertions | test summary |
| Integration tested | real components (DB, queue, HTTP) exercised together | test summary + environment |
| Runtime tested | the built product performed the behaviour | demo/CLI/browser transcript |
| Independently audited | someone other than the author checked the claim | audit report with scope |

These are not a ladder. A statically validated shell script may never compile; a
compiled binary may have no runtime test; a runtime demo may not be a unit test.
The point is to prevent "it builds" from being reported as "it works", and
"tests pass" from being reported as "the deployed system works".

For every claim, record: command, revision, environment, result, and what was
not exercised. A lab that only ran on Linux must not be reported as
cross-platform tested. A test that used a fake must not be reported as an
integration test.

## 12. Worked example: a real lab

`labs/mutation-regression` makes suite quality measurable. It mutates a small
pricing module with Python's `ast` module, runs a strong and a deliberately weak
suite against 25 mutants, and applies a mutation-score gate. Observed evidence:

```text
tests=ok assertions=908 tests=24
demo=ok mutants=25 killed=22 survived=3 score=0.88 strong=ok weak_survived=23 weak_score=0.08 gate=ok
```

The strong suite killed 22 of 25 mutants (score 0.88); the weak suite killed only
2, leaving 23 survivors (score 0.08). The gate passes the strong suite and would
fail the weak one. An approval test covers a refactored receipt formatter, so an
output change is visible without asserting private helpers.

What this proves: the strong suite detects most injected operator, constant,
comparison and boolean faults in this module, and the gate is wired to a real
score. What it does **not** prove: that the tests cover production edge cases,
that the three surviving mutants are equivalent, that another module is
well-tested, or that mutation scoring replaces integration, contract and runtime
evidence. The lab is a single-module demonstration with in-process patching and
a finite mutant set; its README records those limits.

`labs/legacy-modernization` supplies the complementary pattern: a 300-invoice
characterization oracle and field-by-field parity between a legacy billing
module and its replacement. That is the safety net for a behaviour-preserving
refactor. Neither lab alone would justify a rewrite; together they show the
two questions a reviewer should ask: *does the suite detect faults?* and *does
the new implementation preserve the old contract?*

## 13. Reporting a test result

Use a report that a reviewer can audit:

```text
Command:      python3 -m unittest discover -s tests
Revision:     9d0e77
Environment:  Linux x86-64, Python 3.14.0, SQLite 3.x
Result:       24 tests, 908 assertions, 0 failures, 0 skipped
Coverage:     84% lines; untested: retry exhaustion path
Not run:      Windows, macOS, PostgreSQL, browser, load test
Regression:   test_rejects_zero_quantity failed before fix, passes after
Artifacts:    .ci/logs/unit.log, .ci/results.json
```

"24 tests passed" without the command and environment is not reproducible.
"All tests pass" when 3 are skipped is not all. "Integration tested" when the
database was a mock is not integration. The evidence classes in section 10 are
the vocabulary; use them consistently in completion reports and release notes.

## Failure cases

| Failure | Symptom | Root cause | Correction |
| --- | --- | --- | --- |
| Testing implementation details | refactor breaks 40 tests, behaviour unchanged | assertions on private calls | assert observable outputs and contracts |
| Mocking the defect | integration bug passes unit tests | fake replaces the failing component | add a real-component integration test |
| Assertion-free coverage | 90% coverage, bug ships | tests execute but do not check | mutation testing and output assertions |
| Regression test passes before fix | no proof the test covers the bug | wrong path or weakened assertion | reproduce failure first |
| Sleep-based synchronization | flaky CI | timing assumptions | barriers, polling with deadline |
| Skipped tests counted as pass | false green | skip hides missing fixture | fail on unexpected skip in required gates |
| Snapshot auto-update | behaviour drift accepted | reviewer approves blindly | diff review and ownership |
| End-to-end only | slow, flaky, poor diagnosis | testing every rule through UI | push logic tests down, keep critical journeys |
| Changed-path blind spot | shared schema change skips tests | selection ignores dependencies | conservative impact map, full nightly |
| "Tested" without class | report overclaims | ambiguous vocabulary | separate documented/compiled/unit/integration/runtime |

## Validation checklist

- [ ] Each critical risk has a test at a level that can observe its failure.
- [ ] Contracts are tested from the consumer side and validated against the
      producer.
- [ ] Time, randomness, network, locale and IDs are controlled.
- [ ] Fixtures are small, explicit and isolated.
- [ ] A fixed bug has a test that failed before the fix and passes after.
- [ ] Flaky tests have an owner, a deadline and a quarantine policy.
- [ ] Coverage is reported with untested risk areas, not as proof.
- [ ] CI records which tests ran, which were skipped and why.
- [ ] Evidence classes are recorded separately in the completion report.
- [ ] The suite was run in the environment where the claim is made.
- [ ] Mutation/property/approval tests are used where they add fault detection.
- [ ] The report states what was not run and what a green suite does not prove.

## Sources

- Martin Fowler, the practical test pyramid.
  <https://martinfowler.com/articles/practical-test-pyramid.html>
- Hypothesis documentation: property-based testing and reproducible failures.
  <https://hypothesis.readthedocs.io/en/latest/>
- Stryker Mutator: mutation testing concepts and reports.
  <https://stryker-mutator.io/docs/>
- Google Testing Blog, "Just Say No to More End-to-End Tests".
  <https://testing.googleblog.com/2015/04/just-say-no-to-more-end-to-end-tests.html>
- pytest fixtures: explicit, isolated setup and teardown.
  <https://docs.pytest.org/en/stable/how-to/fixtures.html>
- Google Software Engineering at Google, chapter 11: testing overview.
  <https://abseil.io/resources/swe-book/html/ch11.html>
