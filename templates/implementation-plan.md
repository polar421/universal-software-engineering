---
title: "Template: implementation plan"
topic: "templates/implementation-plan"
scope: "A task plan with per-step verification, risks and rollback"
status: verified
last_verified: 2026-12-04
confidence: high
sources: []
related:
  - references/engineering/method/engineering-workflow.md
---

# Implementation plan

Use this for multi-step work. Each task must have its own check; a plan whose
only verification is "run all tests at the end" hides failures until they are
expensive.

## Goal

<One paragraph: the observable outcome.>

## Non-goals

- <Explicitly out of scope.>
- <Related issue that will not be fixed here.>

## Assumptions

| Assumption | If false |
| --- | --- |
| <e.g. existing JSON format must stay readable> | <plan change> |

## Constraints

- Platforms: <Linux distros/versions, Windows versions, macOS, mobile>
- Toolchain: <pinned versions>
- Compatibility: <APIs, schemas, file formats>
- Performance: <budget>
- Security/privacy: <requirements>
- Delivery: <deadline, release window>

## Design

```text
<short description or diagram of the approach>
```

Decisions and rejected alternatives:

| Decision | Why | Alternative rejected | Why not |
| --- | --- | --- | --- |
| | | | |

## Tasks

| # | Task | Files / area | Verification | Done |
| --- | --- | --- | --- | --- |
| 1 | <small, independently verifiable> | | <command or observation> | [ ] |
| 2 | | | | [ ] |
| 3 | | | | [ ] |

Ordering rules: risky spikes first; refactoring separate from behaviour change;
each step leaves the tree buildable where practical.

## Test plan

| Level | What is covered | Command |
| --- | --- | --- |
| Unit | | |
| Integration | | |
| End-to-end | | |
| Platform | | |
| Manual | | |

Include the regression test for the original defect, if there is one.

## Risk register

| Risk | Likelihood | Impact | Mitigation | Trigger to stop |
| --- | --- | --- | --- | --- |
| | low/med/high | low/med/high | | |

## Rollout

- Order of deployment:
- Feature flag / staged rollout:
- Data migration and backfill:
- Monitoring during rollout:
- Rollback procedure and who can trigger it:

## Documentation

- [ ] README/usage updated
- [ ] Changelog entry
- [ ] ADR if the decision is costly to reverse
- [ ] API/schema docs
- [ ] Runbook/ops notes

## Definition of done

- [ ] Acceptance behaviour observed, not only compiled.
- [ ] Targeted tests and the existing suite pass.
- [ ] Checks run on each claimed platform.
- [ ] No unrelated changes in the diff.
- [ ] Limitations and unverified areas reported.
