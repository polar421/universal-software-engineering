---
title: "Testing engineering: choose evidence, not test counts"
topic: "engineering/autonomy/testing-engineering"
scope: "How to select unit, integration, end-to-end, property, mutation, fuzz, contract and performance tests, and how to state what each test does and does not prove"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://martinfowler.com/articles/practical-test-pyramid.html
  - https://hypothesis.readthedocs.io/en/latest/
  - https://stryker-mutator.io/docs/
  - https://playwright.dev/docs/intro
  - https://github.com/rust-fuzz/cargo-fuzz
related:
  - references/engineering/autonomy/index.md
  - references/engineering/autonomy/debugging-and-rca.md
  - references/engineering/testing/testing.md
  - references/engineering/performance/performance.md
---

# Testing engineering

A test suite is an argument. Each test is a claim about behaviour, backed by an
oracle, an environment and an observation. More tests do not automatically make
a stronger argument; they often make a slower, noisier one. The engineering
question is which claim needs support and what is the cheapest reliable way to
support it.

Phase 11 ran 58 tests across six labs (7 archaeology, 10 feature, 4 root-cause,
6 refactoring baseline, 6 refactoring refactored, 10 review, 15 app tests, plus
verifier checks). The count is not the point. The point is that each lab's tests
target the risk that lab creates: a migration, a race, a refactor, a seeded
defect, an HTTP contract, a packaged artefact.

On Linux the harness records the command, exit status, timeout state and captured
output for every step; a suite that cannot fail with a non-zero exit is not a
gate. The Phase 11 runner also keeps cleanup separate from scored steps so a
passing test cannot hide a leaked process or temporary file.

## Start from the risk

| Risk | Test level | Why |
| --- | --- | --- |
| Validation and edge cases | unit | fast, precise, easy to enumerate |
| SQL and transaction behaviour | integration with the real engine | mocks cannot prove queries |
| HTTP status and JSON shape | integration through the server | serialisation and routing are real |
| Migration from old data | integration with a legacy fixture | empty-schema tests miss the upgrade |
| Race or concurrency | deterministic reproduction plus stress | timing is the input |
| Refactor parity | differential and golden tests | old implementation is the oracle |
| Packaging | runtime execution of the artefact | source tests do not prove the bundle |
| UI interaction | end-to-end in a browser | HTTP response is not a user flow |
| Performance | benchmark with a stated workload | functional tests say nothing about cost |

Select by where the defect can live. A mock that returns the right dict proves
the caller handles that dict; it does not prove the query returns it.

## What a test actually proves

Every test has an oracle. Name it:

| Oracle | Example | Proves | Does not prove |
| --- | --- | --- | --- |
| Exact value | `calculate(order) == 54.79` | this input produces this output | other inputs |
| Property | every task claimed exactly once | invariant over generated cases | performance |
| Differential | new pricing == legacy pricing | parity on the sampled inputs | the legacy rules are correct |
| Golden | output matches stored file | no unintended change | the stored output is desirable |
| Contract | response matches schema | shape compatibility | semantic correctness |
| Runtime | packaged CLI exits 0 | artefact starts and runs | all commands work |

A test with no assertion, or an assertion on a mock call, may execute code and
prove nothing about behaviour. Mutation testing is one way to detect that.

## False positives and false negatives

- **False positive**: the test passes when the behaviour is wrong. Causes:
  tautological assertion, mocked boundary, stale golden file, swallowing errors.
- **False negative**: the test fails when the behaviour is correct. Causes:
  timing, environment, shared state, over-specific output, wrong fixture.

Both erode trust. A flaky test is not "almost passing"; it is a defect in the
test or the system it observes. Quarantine with an owner and a deadline.

## Adequate assertions

An assertion should fail for the reason the test is named. For an error path,
assert the error type and the useful message or code, not just that something
threw. For a list, assert order when order is part of the contract; otherwise sort
before comparing. For a float, assert a tolerance or a rounded domain value, not
binary equality by accident.

The review lab's target tests each fail on the defective implementation and pass
on the fixed one. That is stronger than a test that only runs against the fixed
code, because the failure demonstrates the test can detect the defect.

## Test isolation and determinism

- One behaviour per test, with its own fixture.
- Temporary directories and in-memory or per-test databases.
- Ephemeral ports; never a fixed port shared across workers.
- Injected clock and seeded RNG.
- No sleeps; wait on a condition with a bounded timeout.
- Clean up in teardown even when the test fails.
- Do not depend on test order or global mutable state.
- For concurrency, use a barrier or controlled scheduler hook; repetition alone
  is probabilistic.

The feature lab starts its HTTP server on port 0, reads the assigned port, and
shuts it down in `tearDownClass`. The review lab patches `builtins.open` to track
whether the exported file is closed; the target fails, the fixed module passes.

## Unit, integration, end-to-end

Use all three deliberately:

- **Unit** for branching logic, validation, migration arithmetic, pure rules.
- **Integration** for the real boundary: SQLite, HTTP handler, filesystem, CLI
  process.
- **End-to-end** for the user-visible path, when a UI or multi-service flow is
  part of the requirement.

The ledger app has 9 service tests and 6 HTTP tests, plus a headless-browser check
that loads the page, submits the form, refreshes the table, checks the total and
observes the invalid-amount error. It is not a cross-browser, accessibility or
visual-regression test, and it does not replace the HTTP tests.

## Property-based testing

Property tests generate inputs and check invariants. Good properties are
independent of the implementation:

- round-trip: decode(encode(x)) == x;
- idempotence: f(f(x)) == f(x);
- ordering: output is sorted;
- conservation: no task lost or duplicated;
- differential: new(x) == old(x) for all generated x.

The refactoring lab uses 1,000 seeded random orders and compares two
implementations. That is differential property testing with a deterministic seed.
It proves parity on those cases; it does not prove the pricing rules are correct.

## Mutation testing

Mutation testing changes operators or statements and checks whether the suite
notices. A surviving mutant points at a weak assertion. Use it on core domain
logic, not as a global percentage target. A 100% mutation score can still miss a
missing requirement.

## Fuzz testing

Fuzzing finds crashes, hangs and invariant violations on generated or mutated
input. Fuzz the narrow parser or state machine, keep the crashing input, and run
under sanitizers where available. Phase 11 did not run a fuzzer; do not claim it
did.

## Contract and API testing

- Validate request and response schemas, status codes and headers.
- Test unknown fields, missing fields, wrong types and oversized values.
- Test auth boundaries and error shapes.
- Keep consumer-driven contracts in sync with producers.
- Do not confuse a 200 with a correct body.

## Database testing

- Use the same engine and major version as production.
- Apply migrations from scratch and from an old schema with data.
- Test constraints, not only application validation.
- Test transaction rollback and concurrent update behaviour.
- Isolate tests with transactions or per-test databases.
- Measure migration time on realistic row counts before production.

The notes migration test is the model: create v1, insert a row, migrate, assert
the row and the new columns.

## UI testing

- Prefer role and label selectors over CSS classes.
- Assert visible state, not pixel coordinates, unless layout is the requirement.
- Wait for conditions, not fixed delays.
- Run against a production build for release gates.
- Capture console and network errors.
- Test the smallest viewport you support.

The ledger UI is served and asserted over HTTP (`<form>`, API endpoints, JSON
responses). That proves the server delivers a usable page; it does not prove the
JavaScript works in a browser. The limitation is recorded.

## Performance testing

A performance claim needs a workload, an environment and a distribution:

- requests per second, concurrency, payload size, data size;
- p50/p95/p99, not only mean;
- warm-up and duration;
- resource ceiling (CPU, memory, disk, connections);
- comparison baseline and variance.

A single timing is an anecdote. Do not claim a speedup without a measurement.

## Failure injection

Inject at the boundary that matters: process kill, network delay, disk full,
database unavailable, malformed response, clock skew. Assert both the failure
behaviour and recovery. Clean up injected state even when the test fails.

## CI integration

- Run the same command locally and in CI.
- Pin tool and dependency versions.
- Cache dependencies, not test results.
- Fail on flaky tests; do not normalise retries without an owner.
- Publish the test report and artifacts.
- Keep the release gate focused on the tests that protect the release.

## Test data management

- Build fixtures with named builders so the relevant data is visible.
- Keep secrets out of fixtures; use fake values.
- Use production-like distributions for migration and performance tests, with
  privacy preserved.
- Version golden files and review their diffs.
- Reset state between tests; do not rely on a shared seed database.

## What Phase 11 tests do not prove

- No browser interaction or accessibility testing.
- No multi-process concurrency or distributed locking.
- No production-sized database migration.
- No fuzzing, mutation testing or formal coverage measurement.
- No performance benchmark beyond a smoke run.
- No Windows or macOS execution.

These are explicit gaps, not failures hidden in a green check mark.

## Failure modes

| Symptom | Cause | Correction |
| --- | --- | --- |
| All tests pass on first run | Tests never exercised the change | Run them against the old code; mutate the code |
| Suite is slow and ignored | Wrong level for the risk | Move logic tests down; keep few e2e |
| Test asserts log text | Coupled to formatting | Assert observable behaviour |
| Test passes with assertion removed | No effective oracle | Strengthen assertion; check with mutation |
| Flaky under load | Sleeps, shared state, fixed ports | Condition waits, isolation, ephemeral ports |
| Coverage high, bugs ship | Executed but unasserted | Review assertions and mutation score |

## Validation

A testing change is verified when the new test fails for the right reason on the
old code and passes on the new code, and the surrounding suite still passes. Record
the exact commands and environment. "Tests pass" without those is not evidence.

## Sources and related pages

- Practical Test Pyramid: <https://martinfowler.com/articles/practical-test-pyramid.html>
- Hypothesis: <https://hypothesis.readthedocs.io/en/latest/>
- Stryker Mutator: <https://stryker-mutator.io/docs/>
- Playwright: <https://playwright.dev/docs/intro>
- cargo-fuzz: <https://github.com/rust-fuzz/cargo-fuzz>
- Testing reference: [../quality/testing.md](../testing/testing.md)
- Debugging: [debugging-and-rca.md](debugging-and-rca.md)
- Performance: [../quality/performance.md](../performance/performance.md)
