---
title: "Testing: strategy, test shapes and evidence that means something"
topic: "engineering/testing/testing"
scope: "How to choose test levels, write deterministic tests, and prove a fix without fooling yourself"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://martinfowler.com/articles/practical-test-pyramid.html
  - https://docs.pytest.org/en/stable/
  - https://playwright.dev/docs/intro
  - https://hypothesis.readthedocs.io/en/latest/
  - https://stryker-mutator.io/docs/
  - https://github.com/rust-fuzz/cargo-fuzz
related:
  - references/engineering/debugging/debugging.md
  - references/engineering/performance/performance.md
  - references/engineering/method/engineering-workflow.md
---

# Testing

Testing is the practice of producing evidence that a program behaves as
intended, in the situations that matter, at a cost the project can afford. It
is not the practice of maximising a coverage number. A test suite is valuable
when it fails for real defects and stays quiet for correct changes; both halves
matter, and most bad suites fail the second one.

## Contents

- [When to use this page](#when-to-use-this-page)
- [What a test can prove](#what-a-test-can-prove)
- [Choosing the level](#choosing-the-level)
- [Writing tests that survive](#writing-tests-that-survive)
- [Test doubles and what they hide](#test-doubles-and-what-they-hide)
- [Property-based testing](#property-based-testing)
- [Mutation testing](#mutation-testing)
- [Fuzzing](#fuzzing)
- [Snapshot and approval tests](#snapshot-and-approval-tests)
- [GUI and end-to-end testing](#gui-and-end-to-end-testing)
- [Database and migration tests](#database-and-migration-tests)
- [Cross-platform testing](#cross-platform-testing)
- [Coverage, and what it does not mean](#coverage-and-what-it-does-not-mean)
- [Flaky tests](#flaky-tests)
- [Per-ecosystem commands](#per-ecosystem-commands)
- [From bug report to regression test](#from-bug-report-to-regression-test)
- [Test plan template](#test-plan-template)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Deciding which tests a change needs, and which existing tests it invalidates.
- A suite is slow, flaky or ignored, and you need to fix the suite rather than
  the product.
- Adding property-based, mutation or fuzz testing to a project that only has
  example tests.
- Reviewing whether a bug fix is actually covered by a test that would have
  caught the bug.
- Setting up GUI, database or cross-platform tests that need real environments.

Read `references/engineering/debugging/debugging.md` when the question is how to find the
defect, not how to pin it down afterwards.

## What a test can prove

A test compares observed behaviour with an expected result. Everything it can
prove depends on the quality of that expectation, the *oracle*:

| Oracle kind | Example | Strength | Weakness |
| --- | --- | --- | --- |
| Exact expected value | `add(2, 3) == 5` | Precise, cheap | Only covers enumerated inputs |
| Property/invariant | Sorted output, round-trip equality | Covers many inputs | Weak properties pass bad code |
| Differential | New implementation vs reference | Strong when reference is trusted | Shares blind spots if both derive from the same spec |
| Metamorphic | Reversing input reverses output | Works without an oracle | Hard to design |
| Golden/approval | Stored output file | Catches unintended change | Bakes in current behaviour, including bugs |
| Human judgement | Visual check, usability | Catches what assertions miss | Not repeatable, not automatable |

No suite proves absence of bugs. A passing suite supports the claim "these
enumerated behaviours still hold in this environment". State that claim, not a
stronger one.

## Choosing the level

| Level | Scope | Speed | What it catches | What it misses |
| --- | --- | --- | --- | --- |
| Unit | One function/class, dependencies replaced | ms | Logic errors, edge cases | Integration and configuration errors |
| Integration | Real database, filesystem, HTTP layer | 100 ms–s | Wiring, queries, serialisation, transactions | Cross-service behaviour |
| Contract | Producer/consumer schema | ms–s | Breaking API changes | Runtime semantics |
| System | Whole app, real dependencies, test harness | s–min | Startup, configuration, packaging | Production scale and data |
| End-to-end | Real UI or API through the deployed shape | min | User-visible flows, auth, routing | Performance at scale, rare paths |
| Exploratory | Human, unscripted | hours | Unknown unknowns | Regression protection |

The "pyramid" (many unit, fewer integration, very few e2e) is a cost heuristic,
not a law. A CRUD service benefits from integration tests that exercise real
SQL; a compiler benefits from golden tests and fuzzing more than from mocked
units; a desktop app needs a small number of real launch-and-click tests because
its integration surface is the product. Choose levels by *where the defect can
live*, not by a diagram.

A practical default for a new feature:

1. Unit tests for branching logic and edge cases.
2. One integration test through the real boundary the feature touches.
3. One end-to-end or system test for the user-visible path, if the feature has
   one.
4. A regression test that fails on the reported bug.

## Writing tests that survive

- **Name the behaviour, not the method.** `rejects_expired_token` beats
  `test_validate_2`. A failing name should tell a reader what broke.
- **One reason to fail per test.** Multiple assertions are fine when they
  describe one behaviour; multiple unrelated behaviours in one test produce a
  failure that hides the others.
- **Arrange, act, assert.** Keep setup visible. A test that needs a paragraph of
  comments to explain its fixture is testing the fixture.
- **Deterministic by construction.** Inject the clock, seed the RNG, control
  the filesystem, avoid real network calls, pin locale and time zone. A test
  that depends on "now" or on execution order is a future flake.
- **Test through the public interface.** Tests coupled to private methods break
  on refactors that preserve behaviour, which teaches the team to delete tests.
- **Prefer builders over giant fixtures.** `an_order().with_item(...).build()`
  keeps the relevant data visible and the irrelevant data valid.
- **Assert the failure mode too.** For error paths, assert the error type and
  the useful message or code, not just that *something* threw.
- **No sleeps.** Wait on a condition with a bounded timeout. `sleep(1)` is a
  guess that becomes wrong on a loaded CI machine.
- **Clean up.** Temp directories, containers, ports, and global state must be
  released even when the test fails; use the framework's teardown hooks.

## Test doubles and what they hide

| Double | Behaviour | Good for | Risk |
| --- | --- | --- | --- |
| Stub | Returns canned data | Isolating a branch | Hides real response shapes |
| Mock | Asserts calls were made | Verifying an interaction contract | Couples the test to implementation |
| Spy | Records calls, real or partial behaviour | Observing side effects | Can drift from the real object |
| Fake | Working lightweight implementation | In-memory repository, fake clock | Diverges from production semantics |
| Real dependency in a container | Actual system | Confidence in queries and protocols | Slower, needs environment |

Mocks are the most overused. A test that asserts a repository method was called
proves the code called it; it does not prove the query returns the right rows.
Keep interaction tests for genuine contracts (an email must be sent once), and
use real or fake dependencies for data behaviour.

When a fake is necessary, add a contract test that runs the same suite against
the fake and the real implementation. Otherwise the fake will slowly become a
different system.

## Property-based testing

Property tests generate many inputs and check an invariant. They find the
edge cases a human forgets: empty input, duplicates, maximum values, Unicode,
negative zero, deeply nested structures.

```python
# pytest + hypothesis: merge_intervals must produce a sorted, disjoint cover
from hypothesis import given, strategies as st

@given(st.lists(st.tuples(st.integers(0, 10_000), st.integers(0, 10_000))))
def test_merge_covers_every_input_point(intervals):
    merged = merge(sorted((min(a, b), max(a, b)) for a, b in intervals))
    for lo, hi in merged:
        assert lo <= hi
    for lo, hi in merged[:-1]:
        assert hi < merged[merged.index((lo, hi)) + 1][0]  # disjoint, sorted
    points = {n for a, b in intervals for n in range(a, b + 1)}
    covered = {n for lo, hi in merged for n in range(lo, hi + 1)}
    assert covered == points  # the independent oracle
```

Guidance that decides whether the suite is useful:

- **State the property independently of the implementation.** Counting list
  lengths double-counts overlaps and will fail correct code. Use a set, a
  reference implementation, or a metamorphic relation.
- **Use `@example` for known boundaries** so the property is not the only
  guard for a value you already know matters.
- **Let the tool shrink.** A minimal failing case is the debugging artifact;
  log it and turn it into a deterministic regression test.
- **Run with a fixed seed in CI, and a longer budget nightly.** Random failures
  are real failures; store the seed so they reproduce.
- **Do not call a `@given` test from inside another test.** It bypasses the
  generator lifecycle and fails in confusing ways.

Equivalent tools: `proptest` and `quickcheck` (Rust), `fast-check` (JS/TS),
`jqwik` (Java), `FsCheck` (.NET), `StreamData` (Elixir), `ScalaCheck`.

## Mutation testing

Mutation testing changes the code in small ways (flip a comparison, delete a
statement, return a constant) and checks whether the suite notices. Surviving
mutants identify assertions that are too weak.

```bash
# Rust
cargo install cargo-mutants
cargo mutants --in-place --timeout 120

# JavaScript/TypeScript
npx stryker run

# Python
pip install mutmut
mutmut run --paths-to-mutate src/
```

| Result | Meaning | Action |
| --- | --- | --- |
| Mutant killed | A test failed because of the change | Keep the test |
| Mutant survived | No test noticed | Add or strengthen an assertion, or accept an equivalent mutant |
| Timeout | Mutation caused a hang | Treat as killed only if the timeout is intentional |
| No coverage | Mutation was in unexecuted code | Coverage gap, not an assertion gap |

A mutation score is diagnostic, not a target. Chasing 100% produces brittle
tests that assert implementation details. Use it on core domain logic where a
silent wrong answer is expensive.

## Fuzzing

Fuzzing feeds generated or mutated inputs to a harness and watches for crashes,
hangs, sanitizer reports and invariant violations.

```rust
// fuzz/fuzz_targets/parse_header.rs
#![no_main]
use libfuzzer_sys::fuzz_target;

fuzz_target!(|data: &[u8]| {
    if let Ok(header) = my_crate::parse_header(data) {
        // Invariant: a parsed header re-serialises to something parseable.
        let bytes = header.to_bytes();
        let _ = my_crate::parse_header(&bytes).expect("round trip");
    }
});
```

```bash
cargo install cargo-fuzz
cargo fuzz init
cargo fuzz run parse_header -- -max_total_time=300
```

Rules:

- Fuzz the narrowest parser or state machine, not the whole app.
- Treat any panic, assertion failure, OOM or timeout as a defect; a fuzzer that
  only looks for segfaults misses most Rust and managed-runtime bugs.
- Keep the corpus and the crashing input. A crash without a reproducer is a
  rumour.
- Run under ASan/UBSan for native code where the toolchain supports it.
- Time-box local runs; put long campaigns in CI or a dedicated fuzzing service.

Tools: libFuzzer/AFL++ with `cargo-fuzz`, `atheris` (Python), `jazzer` (JVM),
`go test -fuzz`, `SharpFuzz` (.NET), OSS-Fuzz for open-source projects.

## Snapshot and approval tests

Snapshot tests compare output against a stored artifact. They are excellent for
parsers, serializers, compilers, formatters and generated documents, and
dangerous when the update command is run without reading the diff.

```bash
# Update snapshots deliberately, then review every change
npx vitest run -u
cargo insta review
pytest --snapshot-update
```

Policy that keeps them honest:

1. Store snapshots in version control and review them like code.
2. Make the diff readable; a 40,000-line JSON blob will be approved blindly.
3. Keep snapshots small and focused; one per behaviour, not one per suite.
4. Never update snapshots on CI. Update locally, inspect, commit.
5. When a snapshot changes, ask whether the new output is correct, not whether
   the test passes.

## GUI and end-to-end testing

GUI tests are slow and environment-sensitive, but they are the only tests that
exercise the actual window, event loop and platform integration.

**Web.** Playwright is the current default for cross-browser automation:

```ts
// tests/login.spec.ts
import { test, expect } from "@playwright/test";

test("rejects an expired session", async ({ page }) => {
  await page.goto("/login");
  await page.getByLabel("Email").fill("user@example.test");
  await page.getByLabel("Password").fill("correct horse battery staple");
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page.getByRole("heading", { name: "Dashboard" })).toBeVisible();
});
```

Use role and label selectors over CSS classes; they survive restyling and
double as accessibility checks. Run against a production build, not the dev
server, for the release gate.

**Desktop.** Options depend on the toolkit:

- Qt: `QTest` and Squish; object names (`setObjectName`) are the stable hooks.
- GTK: accessibility-tree drivers (dogtail, Accerciser for inspection) or
  AT-SPI; widget names must be set deliberately.
- Windows: UI Automation (FlaUI, WinAppDriver) works across Win32/WPF/WinUI.
- Cross-platform: Appium for mobile, Playwright for Electron, WebDriver for
  Tauri's webview where supported.

Desktop CI needs a display server. On Linux use Xvfb for X11 or a headless
Weston compositor for Wayland; on Windows, services run in session 0 and cannot
drive the interactive desktop, so use an interactive runner or a VM.

Flakiness sources specific to GUI tests: animations, focus stealing, screen
resolution, font availability, timing between input and paint, and modal
dialogs opened by the environment. Assert on state with retries and bounded
timeouts; never on pixel coordinates unless the test is about layout.

## Database and migration tests

- Run against the same engine and major version as production. SQLite is not a
  substitute for PostgreSQL when the query uses `jsonb`, `SKIP LOCKED`, window
  functions or specific isolation behaviour.
- Apply migrations from scratch in CI, then run the suite. A migration that only
  works on an existing database is a production incident waiting for a new
  environment.
- Test the upgrade path: old schema + data + migration → new schema, not only
  empty → new schema.
- Isolate tests with a transaction rollback where the framework supports it, or
  truncate between tests. Parallel workers need separate schemas/databases.
- Use Testcontainers (Java, .NET, Node, Python, Go, Rust) for real engines
  without hand-managed services.
- Assert constraints, not just application behaviour: unique keys, foreign keys,
  check constraints and cascade rules are part of the contract.

## Cross-platform testing

A build for a platform is not a test on that platform. At minimum:

| Layer | Linux | Windows | macOS |
| --- | --- | --- | --- |
| Compile | gcc/clang, musl and glibc if shipped | MSVC and/or MinGW | clang, arm64 and x86_64 |
| Unit tests | Native | Native | Native |
| Paths/encoding | UTF-8, `/`, case-sensitive | UTF-16 APIs, `\`, case-insensitive, long paths | Case-insensitive by default, NFD Unicode |
| Packaging | AppImage/Flatpak/deb/RPM | MSIX/MSI/portable | .app, notarised DMG |
| UI smoke | X11 and Wayland sessions | Interactive desktop session | Signed app, Gatekeeper |

Test the platform-specific code path itself, not only the shared core. A Windows
path-joining bug will pass every Linux test in the suite.

## Coverage, and what it does not mean

| Metric | Measures | Blind spot |
| --- | --- | --- |
| Line coverage | Lines executed | Executed but unasserted lines |
| Branch coverage | Both sides of each branch | Missing conditions and combinations |
| Condition/MC-DC | Each boolean sub-expression | Data combinations, integration |
| Function coverage | Functions called | Behaviour inside them |

Coverage tells you where tests *do not go*. It does not tell you whether the
tests that go there assert anything. A file at 100% line coverage can have every
assertion removed and still report 100%. Use coverage to find untested areas,
mutation testing to judge assertion strength, and review to judge whether the
right behaviours are tested.

Do not set a global coverage gate as the primary quality mechanism. It
encourages tests that execute code without checking it, and punishes honest
code that is hard to test for good reasons (generated code, platform shims).

## Flaky tests

A flaky test is a defect in the test or in the system it observes. Quarantine it
with an owner and a deadline; do not normalise retries.

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Passes alone, fails in suite | Shared state, order dependence | Isolate state; randomise order to expose it |
| Fails near midnight/month end | Time zone or clock assumptions | Inject a fixed clock; test boundaries explicitly |
| Fails under load | Fixed sleeps, tight timeouts | Wait on conditions; raise timeouts only with evidence |
| Intermittent network errors | Real network in unit tests | Fake or containerise the dependency |
| Different result per run | Unseeded randomness, hash order | Seed RNG; sort before comparing |
| Port already in use | Fixed ports, parallel workers | Allocate ephemeral ports |
| Screenshot mismatch | Fonts, GPU, animations | Pin environment; disable animation; compare regions |

Track flake rate, not just failures. A test that fails 1 in 50 runs will waste
more engineering time than it saves, and it teaches the team to re-run instead
of read.

## Per-ecosystem commands

| Ecosystem | Run | Single test | Coverage |
| --- | --- | --- | --- |
| Rust | `cargo test --all-features` | `cargo test name -- --nocapture` | `cargo llvm-cov` |
| Go | `go test ./...` | `go test ./pkg -run TestName -v` | `go test -coverprofile=c.out ./...` |
| Python | `pytest -q` | `pytest tests/test_x.py::test_y -q` | `pytest --cov=src` |
| Node/TS | `npx vitest run` | `npx vitest run -t "name"` | `npx vitest run --coverage` |
| .NET | `dotnet test` | `dotnet test --filter Name~Foo` | `dotnet test --collect:"XPlat Code Coverage"` |
| Java | `./gradlew test` | `./gradlew test --tests '*FooTest'` | JaCoCo report |
| Ruby | `bundle exec rspec` | `bundle exec rspec spec/x_spec.rb:42` | SimpleCov |
| PHP | `vendor/bin/phpunit` | `vendor/bin/phpunit --filter testFoo` | Xdebug/PCOV |

Always run the command the project documents (`package.json` scripts, Makefile,
`justfile`, CI workflow) before inventing one. The wrapper often sets
environment variables, features and profiles that the raw tool does not.

## From bug report to regression test

1. **Reproduce** the defect with the smallest input and environment you can.
2. **Write the test before the fix**, asserting the correct behaviour. Run it
   and confirm it fails for the reported reason, not for a setup error.
3. **Fix the cause**, not the symptom.
4. **Re-run the test** and the surrounding suite.
5. **Remove the scaffolding** used to reproduce (debug endpoints, temporary
   flags), unless it is genuinely useful.
6. **Record** the failing input in the test name or a comment so the regression
   is legible years later.

If you cannot reproduce it, say so. A fix for an unreproduced bug is a
hypothesis; label it and add observability to catch the next occurrence.

## Test plan template

```text
Feature/change:
  What behaviour is being added or changed, and what must not regress.

Risk analysis:
  Where can this fail? (input, integration, platform, data, concurrency)

Levels and cases:
  Unit: <list>
  Integration: <list, with real dependency>
  System/e2e: <list, user-visible path>
  Platform matrix: <OS/arch/runtime>

Environment:
  Engines and versions, containers, fixtures, test data source.

Evidence:
  Commands to run, expected results, artifacts (logs, screenshots, coverage).

Out of scope:
  What this plan deliberately does not cover, and why.
```

Use `templates/testing-report.md` for the completed report.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Suite passes but production breaks | Tests mock the broken boundary | Add an integration test through the real dependency |
| Test passes when assertion removed | No assertion, or assertion on a mock call | Assert observable output; check with mutation testing |
| Suite takes 40 minutes | E2E for everything, no parallelism | Rebalance levels; shard; cache dependencies |
| Tests fail only in CI | Environment, time zone, locale, missing service | Pin the environment; inject config; reproduce in the CI image |
| Refactor breaks 200 tests | Tests coupled to internals | Test through public interfaces; use behaviour names |
| New test never fails | It asserted a tautology | Break the code deliberately and watch it fail |
| Random failures blamed on "CI flakiness" | Real race or shared state | Quarantine, instrument, fix the cause |

## Verification

A test change is verified when:

```bash
# The new test fails on the old code and passes on the new code.
git stash                      # or check out the parent commit in a worktree
<test command for the new test>  # expected: failure
git stash pop
<test command for the new test>  # expected: pass

# The rest of the suite still passes.
<full suite command>
```

Record the exact commands and results. "Tests pass" without a command and an
environment is not evidence.

## Sources

- Martin Fowler, *The Practical Test Pyramid* (test shapes and trade-offs).
- pytest documentation (fixtures, parametrisation, plugins).
- Hypothesis documentation (property-based testing and shrinking).
- Playwright documentation (browser automation and selectors).
- Stryker Mutator documentation (mutation testing concepts and reporters).
- cargo-fuzz book (fuzzing Rust with libFuzzer).

## Related

- `references/engineering/debugging/debugging.md` — finding the defect a regression test will pin.
- `references/engineering/performance/performance.md` — benchmarks are tests too, with stricter
  methodology.
- `references/engineering/method/engineering-workflow.md` — where verification fits in the
  work loop.
- `templates/testing-report.md` — the completed-report format.
