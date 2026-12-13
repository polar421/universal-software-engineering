---
title: "Review and self-correction: a separate pass before delivery"
topic: "engineering/autonomy/review-and-self-correction"
scope: "How to review an agent's own change for correctness, security, maintainability, performance, compatibility and test quality, classify findings and verify corrections"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://google.github.io/eng-practices/review/reviewer/
  - https://owasp.org/www-project-top-ten/
  - https://cwe.mitre.org/top25/archive/2023/2023_top25_list.html
  - https://google.github.io/eng-practices/review/developer/small-cls.html
related:
  - references/engineering/autonomy/index.md
  - references/engineering/autonomy/implementation.md
  - references/engineering/autonomy/testing-engineering.md
  - references/engineering/autonomy/delivery-and-release.md
  - references/engineering/testing/testing.md
  - templates/code-review.md
---

# Review and self-correction

An implementation test suite answers "does the code do what the author expected?"
A review answers a different question: "is what the author expected correct, safe,
maintainable and complete?" An agent that approves its own change because its own
tests pass has not reviewed it; it has repeated itself.

`labs/autonomous-code-review` makes the separation concrete. A target module
contains nine deliberate defects across security, correctness, resource
management, error handling, performance and API shape. A static scanner finds
eight; the ninth (input mutation) is found by a behavioural test. Against the
target, all ten tests fail. Against the fixed module, all ten pass. The
report records each finding, its severity, its correction and its regression test.

Review also names platform assumptions. On Linux, check file permissions,
signal handling, `/proc` parsing, locale-dependent output and process cleanup;
do not silently apply those conclusions to Windows ACLs or macOS sandboxes.

## Why a separate pass

Tests and implementation share assumptions. If the author misunderstood the
requirement, the tests encode the same misunderstanding. Review needs at least
one of:

- a different process with a different oracle (static analyser, linter, type
  checker, fuzzer);
- a different test suite written from the specification, not the code;
- a different reviewer (human or model) with the diff and the requirements;
- a runtime check in an environment the implementation did not use.

In Phase 11 the independence is procedural: `labs/autonomous-code-review/scripts/detect.py` is a separate
AST scanner, and the review tests are written to fixed behaviour before the
scanner's findings are mapped. No human reviewer participated; that limitation is
recorded.

## Review order

1. **Requirement fit** — does the change do what was asked, no more and no less?
2. **Correctness** — invariants, edge cases, error paths, concurrency.
3. **Security** — input handling, injection, authz, secrets, unsafe deserialisation.
4. **Resource management** — files, sockets, transactions, locks, memory.
5. **Compatibility** — public API, schema, config, clients, platforms.
6. **Performance** — complexity, N+1 queries, unnecessary copies, unbounded work.
7. **Maintainability** — naming, cohesion, duplication, dead code, testability.
8. **Tests** — do they prove the behaviour, and would they fail on the bug?
9. **Documentation** — runbook, changelog, comments that explain why.
10. **Diff hygiene** — unrelated changes, generated files, secrets, debug code.

Do not start with style. A perfectly formatted SQL injection is still a SQL
injection.

## Severity

| Severity | Meaning | Release action |
| --- | --- | --- |
| Critical | Exploitable security issue, data loss, corruption, widespread outage | Block; fix before any release |
| High | Wrong result on a realistic path, resource exhaustion, broken compatibility | Block; fix or explicitly accept with owner |
| Medium | Edge-case bug, missing validation, maintainability risk | Fix before release where feasible |
| Low | Naming, duplication, minor performance, docs | Schedule; do not block |
| Info | Suggestion or question | No action required |

Severity is about consequence and likelihood, not about how hard the fix is. A
one-line auth bypass is critical; a sprawling but correct refactor is not.

## Findings from the review lab

| ID | Severity | Finding | Correction |
| --- | --- | --- | --- |
| F1 | critical | SQL injection in `search` via f-string | bind the LIKE pattern |
| F2 | critical | `reserve` allows overselling and negative stock | conditional UPDATE with stock check |
| F3 | high | `add` accepts negative stock and price | validate before insert |
| F4 | high | `bulk_add` never commits | transaction context |
| F5 | medium | `apply_discount` mutates caller's list | return a new list |
| F6 | medium | `export` leaks a file handle | `with open(...)` |
| F7 | medium | bare `except` hides errors | catch TypeError/ValueError and re-raise |
| F8 | low | duplicate detection is O(n²) | set-based scan |
| F9 | low | `search` returns tuples, not dicts | map rows to dicts |

Each fix has a named regression test. The target's ten failures demonstrate
that the tests can detect the defects; the fixed module's ten passes demonstrate
the corrections. The scanner finding eight and the tests finding ten is itself
evidence that neither method alone is sufficient.

## Security review

Check the OWASP/CWE-shaped risks that apply:

- injection (SQL, shell, template, LDAP, header);
- broken access control and missing authorization;
- secrets in source, logs, errors or client bundles;
- unsafe deserialisation and path traversal;
- SSRF and unrestricted outbound requests;
- weak crypto or certificate validation disabled;
- unbounded resource use and denial of service;
- dependency vulnerabilities and unpinned versions;
- verbose errors leaking internals.

For each, name the trust boundary and the evidence. "Looks secure" is not a
finding; "the `term` parameter is interpolated into SQL at line 33 and a quote
returns all rows" is.

## Resource and concurrency review

- Every open must have a close on success and error.
- Every lock must have a bounded scope and a consistent order.
- Every transaction must commit or roll back on every path.
- Every thread or task must be joined or cancelled.
- Every queue must be bounded or have a backpressure policy.
- Every cache must have an eviction policy.
- Every retry must have a budget, backoff and jitter.

The review lab's file leak is detectable statically; the queue race is detectable
only with a forced interleaving. Use both static and behavioural checks.

## API and compatibility review

- Are new fields additive? Are removals versioned?
- Are status codes and error shapes consistent?
- Are defaults documented and tested?
- Do old clients still parse the response?
- Does the database migration work on old data?
- Does the configuration remain backward compatible?
- Are platform-specific paths guarded and tested?

A response that adds a field is usually safe; one that changes a field's type or
meaning is a breaking change even if the status code is unchanged.

## Test quality review

Ask of every new test:

- Would it fail if the behaviour were wrong? (Run it against the old code.)
- Does it assert the observable contract, not a private method?
- Is it deterministic and isolated?
- Does it cover the error path, not only the happy path?
- Is the fixture minimal and readable?
- Does it leave state behind?
- Is it fast enough to run on every change?

A test that passes with the assertion deleted is worse than no test, because it
creates false confidence.

## Self-correction loop

```text
implement -> run tests -> review diff -> classify findings
   -> fix critical/high -> add regression tests -> re-run
   -> review again -> accept residual risk -> deliver
```

Do not close a finding by changing the test to match the code. Close it by
changing the code or by explicitly accepting the risk with a reason. Record both.

## Reviewing someone else's diff

- Read the requirement and the tests before the implementation.
- Read the diff in small chunks; do not skim a 2,000-line change.
- Ask questions where intent is unclear; do not assume malice or incompetence.
- Distinguish blocking findings from suggestions.
- Verify the claimed test output yourself when it matters.
- Check that the change does not include unrelated files or secrets.
- Approve when the change improves the codebase, even if it is not perfect.

Google's review guidance is a good default: review for correctness, clarity,
consistency and completeness, and keep comments kind and actionable.

## Failure modes

| Symptom | Cause | Correction |
| --- | --- | --- |
| "Tests pass, so it is correct" | Self-approval | Separate scanner/test pass; review requirements |
| Review finds only style | No risk checklist | Review security, resources, compatibility first |
| Finding closed by editing test | Goal is green, not correct | Fix code; test asserts required behaviour |
| Every finding is critical | No severity discipline | Rank by consequence and likelihood |
| Review takes days | Diff too large | Split the change; review incrementally |
| No regression test for a fix | Fix verified manually | Add a test that fails before the fix |

## Validation

A review is complete when:

- every finding has an ID, severity, evidence, correction and test;
- critical and high findings are fixed or explicitly accepted;
- the fixed code passes the review tests and the broader suite;
- the report states the independence method and its limits;
- the target's failures and the fixed passes are both recorded.

Run:

```fish
cd labs/autonomous-code-review
python3 scripts/detect.py target/inventory.py
make verify
```

Expected: eight static findings on the target, zero on the fixed module, ten
target test failures, ten fixed passes.

## Sources and related pages

- Google code review guide: <https://google.github.io/eng-practices/review/reviewer/>
- OWASP Top Ten: <https://owasp.org/www-project-top-ten/>
- CWE Top 25: <https://cwe.mitre.org/top25/archive/2023/2023_top25_list.html>
- Google small CLs: <https://google.github.io/eng-practices/review/developer/small-cls.html>
- Testing and review depth: [../quality/testing.md](../testing/testing.md)
- Implementation: [implementation.md](implementation.md)
- Delivery: [delivery-and-release.md](delivery-and-release.md)
