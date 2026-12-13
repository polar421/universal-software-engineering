---
title: "Template: acceptance criteria"
topic: "templates/acceptance-criteria"
scope: "Write observable, falsifiable criteria and trace each one to code, tests and recorded evidence"
status: verified
last_verified: 2026-12-06
confidence: high
sources: []
related:
  - references/engineering/autonomy/requirements-and-planning.md
  - templates/autonomy-task-specification.md
---

# Acceptance criteria

An acceptance criterion is a statement that can be observed and can fail. If it
cannot fail, it is not a criterion.

## Bad and good

| Bad | Why | Good |
| --- | --- | --- |
| "Tags work" | no observable result | `POST /notes` with tags returns 201 and `GET` returns them normalised |
| "Fast" | no threshold or workload | p95 < 200 ms for 100 requests at 10 concurrency |
| "Secure" | no boundary or test | a quote in `term` returns zero rows, not all rows |
| "Tests pass" | no behaviour | the regression test fails on the old commit and passes on the new one |

## Criteria

| ID | Given | When | Then | Failure mode | Test |
| --- | --- | --- | --- | --- | --- |
| AC-1 | | | | | |
| AC-2 | | | | | |
| AC-3 | | | | | |

## Non-functional criteria

| ID | Property | Target | Measurement | Environment |
| --- | --- | --- | --- | --- |
| NF-1 | latency | | | |
| NF-2 | memory | | | |
| NF-3 | compatibility | | | |

Do not invent a target the user did not ask for. If none was given, state the
default you chose and why.

## Traceability

| Criterion | Code | Test | Evidence | Status |
| --- | --- | --- | --- | --- |
| AC-1 | | | | pass / fail / gap |
| AC-2 | | | | |

## Exclusions

- <Behaviour deliberately not covered, and why.>
- <Environment not available, and what would be needed.>

## Sign-off

| Question | Answer |
| --- | --- |
| All criteria observed? | yes / no |
| Any criterion changed during work? | yes (record why) / no |
| Gaps accepted by whom? | |
| Evidence location | |
