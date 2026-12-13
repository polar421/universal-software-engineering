---
title: "Template: testing report"
topic: "templates/testing-report"
scope: "Evidence of what was tested, where, with which result, and what remains untested"
status: verified
last_verified: 2026-12-04
confidence: high
sources: []
related:
  - references/engineering/testing/testing.md
---

# Testing report

The purpose of this report is to make the boundary between tested and untested
visible. A short, honest report is worth more than a long one that implies
coverage it does not have.

## Scope

| Field | Value |
| --- | --- |
| Build / commit | |
| Feature or change | |
| Test author | |
| Date | |

In scope:

- <behaviour>
- <platform>

Out of scope:

- <behaviour that was not tested>
- <platform that was not available>

## Environments

| Environment | OS / version | Runtime / browser | Hardware | Notes |
| --- | --- | --- | --- | --- |
| Local | | | | |
| CI | | | | |
| Staging | | | | |
| Device / VM | | | | |

## Test levels

| Level | Tool | Command | Tests | Passed | Failed | Skipped |
| --- | --- | --- | --- | --- | --- | --- |
| Static analysis | | | | | | |
| Unit | | | | | | |
| Integration | | | | | | |
| Contract | | | | | | |
| End-to-end | | | | | | |
| Performance | | | | | | |
| Accessibility | | | | | | |
| Security | | | | | | |

## Functional results

| # | Case | Steps / input | Expected | Actual | Result |
| --- | --- | --- | --- | --- | --- |
| 1 | Happy path | | | | pass/fail |
| 2 | Empty input | | | | |
| 3 | Invalid input | | | | |
| 4 | Boundary (max/min) | | | | |
| 5 | Duplicate / retry | | | | |
| 6 | Permission denied | | | | |
| 7 | Offline / dependency down | | | | |

## Platform matrix

| Platform | Build | Install | Launch | Feature path | Notes |
| --- | --- | --- | --- | --- | --- |
| Linux <distro/version> | | | | | |
| Windows <version> | | | | | |
| macOS <version> | | | | | |
| Mobile / device | | | | | |

## Failures

| Failure | Reproduction | Severity | Status | Owner |
| --- | --- | --- | --- | --- |
| | | blocker/major/minor | open/fixed/deferred | |

A deferred failure must state why it is acceptable and when it will be fixed.

## Coverage

| Metric | Value | Interpretation |
| --- | --- | --- |
| Line coverage | | Necessary, not sufficient |
| Branch coverage | | |
| Changed-line coverage | | |
| Mutation score (if run) | | |

Coverage does not prove correctness. State which behaviours are covered by
assertions and which merely execute code.

## Non-functional checks

| Check | Result | Evidence |
| --- | --- | --- |
| Startup time | | |
| Memory after 10 minutes | | |
| Latency p95 under load | | |
| Accessibility (keyboard/screen reader) | | |
| Security (authz, input, secrets) | | |
| Logs contain no sensitive data | | |

## Not tested / limitations

| Area | Why not tested | Risk | How to close |
| --- | --- | --- | --- |
| | no device / no account / time | | |

## Verdict

- [ ] Ready to merge
- [ ] Ready for staging only
- [ ] Not ready (blockers listed above)

Signed off by: <name/role> on <date>.
