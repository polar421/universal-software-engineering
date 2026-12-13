---
title: "Template: autonomous engineering task specification"
topic: "templates/autonomy-task-specification"
scope: "Turn a vague request into required behaviour, acceptance criteria, scope boundaries and verification commands before implementation"
status: verified
last_verified: 2026-12-06
confidence: high
sources: []
related:
  - references/engineering/autonomy/requirements-and-planning.md
  - templates/acceptance-criteria.md
  - templates/implementation-plan.md
---

# Autonomous engineering task specification

Copy this template into the task record. Do not delete a section because the
answer is unknown; write "unknown" and the question that would settle it.

## 1. Request

<Quote the user's request verbatim. Do not paraphrase it into a solution.>

## 2. Repository and revision

| Field | Value |
| --- | --- |
| Path / URL | |
| Commit or snapshot | |
| Branch / working tree | clean / modified (list) |
| Licence | |
| Relevant prior work | |

## 3. Actual requirement

<What the user needs to be true when the work is done. One paragraph.>

## 4. Required behaviour

| ID | Behaviour | Observable result |
| --- | --- | --- |
| R1 | | |
| R2 | | |

## 5. Optional improvements

| Idea | Why it is optional | Decision |
| --- | --- | --- |
| | | defer / include only if free |

Do not include optional work without saying so.

## 6. Out of scope

- <Adjacent behaviour that will not change.>
- <Platform or integration not available in this environment.>

## 7. Ambiguities and decisions

| Question | Decision | Consequence | Reversible? |
| --- | --- | --- | --- |
| | | | yes/no |

## 8. Assumptions

| Assumption | If false |
| --- | --- |
| | |

## 9. Acceptance criteria

See `templates/acceptance-criteria.md`. Every criterion must be observable and
map to a test or a recorded manual check.

## 10. Affected surface

| Area | Files / modules | Direct / indirect |
| --- | --- | --- |
| Code | | |
| API | | |
| Data / schema | | |
| Configuration | | |
| Tests | | |
| Documentation | | |
| Packaging | | |

## 11. Compatibility and migration

- Public contracts: unchanged / additive / breaking
- Data migration:
- Rollback:
- Old clients / old data tested by:

## 12. Testing requirements

| Level | What it must prove | Command |
| --- | --- | --- |
| Unit | | |
| Integration | | |
| Runtime / packaged | | |
| Regression | | |
| Not run | | |

## 13. Complexity and risks

| Risk | Likelihood | Impact | Mitigation | Residual |
| --- | --- | --- | --- | --- |
| | | | | |

## 14. Definition of done

- [ ] Every acceptance criterion has evidence.
- [ ] Baseline tests pass before and after.
- [ ] The change applies to the intended base.
- [ ] Migration/upgrade tested with old data.
- [ ] Separate review pass completed.
- [ ] Packaging/runtime verified if the task delivers an artefact.
- [ ] Limitations and unverified surfaces recorded.

## 15. Evidence location

| Artefact | Path |
| --- | --- |
| Task record | |
| Patch / diff | |
| Test output | |
| Review report | |
| Release report | |
