---
title: "Template: code review"
topic: "templates/code-review"
scope: "A structured review covering correctness, design, security, tests and operability"
status: verified
last_verified: 2026-12-04
confidence: high
sources: []
related:
  - references/engineering/method/engineering-workflow.md
  - references/engineering/security/quality-security.md
---

# Code review

Review the change against the requirement, not against personal style. Report
findings with severity and evidence; distinguish "must fix" from "consider".

## Context

| Field | Value |
| --- | --- |
| Change / PR | |
| Author | |
| Requirement | |
| Platforms affected | |
| Risk area | auth / data / concurrency / API / UI / build / other |

## Summary of the change

<What it does, in two or three sentences, in your own words. If you cannot
summarise it, the change is too large or the description is missing.>

## Correctness

- [ ] Implements the stated requirement, including edge cases.
- [ ] Error paths handled; no swallowed exceptions or ignored results.
- [ ] Boundary conditions: empty, null, zero, maximum, duplicate, concurrent.
- [ ] Off-by-one, integer overflow, time zone, encoding, locale.
- [ ] Resource cleanup (files, sockets, locks, transactions, subscriptions).
- [ ] Concurrency: shared state, ordering, cancellation, deadlock risk.
- [ ] Backward compatibility of APIs, schemas and file formats.

## Design

- [ ] Fits existing architecture and conventions, or the deviation is justified.
- [ ] No unnecessary abstraction or duplicated logic.
- [ ] Dependencies justified; no framework swap hidden in the diff.
- [ ] Naming communicates intent; public surface is minimal.
- [ ] Change is reviewable in size and scoped to one concern.

## Security

- [ ] Input validated at the trust boundary; output encoded correctly.
- [ ] Queries parameterised; no shell interpolation or path traversal.
- [ ] Authorization checked server-side for every object and action.
- [ ] Secrets not in code, logs, fixtures or client bundles.
- [ ] New dependencies reviewed; lockfile changes expected.
- [ ] Errors do not leak internals.

## Performance

- [ ] No obvious N+1, unbounded loop, full scan or per-item allocation in a hot path.
- [ ] Claims of improvement backed by a measurement (if claimed).
- [ ] Caching has keys, bounds and invalidation.
- [ ] Large payloads streamed or paginated.

## Tests

- [ ] New behaviour covered at the right level.
- [ ] Regression test fails without the fix (or the gap is explained).
- [ ] Tests assert behaviour, not implementation details.
- [ ] No skipped, weakened or deleted tests.
- [ ] Platform-specific behaviour tested on that platform where claimed.

## Operability

- [ ] Logs are useful and contain no personal data or secrets.
- [ ] Metrics/traces added where a new failure mode exists.
- [ ] Configuration validated; defaults safe.
- [ ] Migration is reversible or has a forward-fix plan.
- [ ] Rollback does not require a rebuild.

## Documentation

- [ ] Public behaviour documented.
- [ ] Changelog updated if user-visible.
- [ ] Comments explain why, not what.
- [ ] Examples still valid.

## Findings

| # | Severity | File:line | Finding | Evidence | Suggested fix |
| --- | --- | --- | --- | --- | --- |
| 1 | blocker / major / minor / nit | | | | |

Severity guide:

- **Blocker**: incorrect, unsafe or data-losing; must not merge.
- **Major**: likely defect or maintenance burden; should fix before merge.
- **Minor**: real but limited impact; can follow up.
- **Nit**: preference; author may decline.

## Verdict

- [ ] Approve
- [ ] Approve with follow-ups (list them)
- [ ] Request changes

## Verification performed

<What you ran or inspected: tests, build, manual check. State what you did not
run.>
