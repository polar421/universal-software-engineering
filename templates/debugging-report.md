---
title: "Template: debugging report"
topic: "templates/debugging-report"
scope: "A reproducible record from symptom to root cause, fix and regression test"
status: verified
last_verified: 2026-12-04
confidence: high
sources: []
related:
  - references/engineering/debugging/debugging.md
---

# Debugging report

A debugging record is useful only if another engineer could reproduce the
failure and verify the fix from it. Keep the evidence, not just the conclusion.

## 1. Symptom

| Field | Value |
| --- | --- |
| Reported behaviour | |
| Expected behaviour | |
| First seen / frequency | |
| Affected versions | |
| Affected platforms | |
| Severity / impact | |
| Workaround | |

## 2. Environment

```text
OS / version:
Architecture:
Runtime / compiler / framework versions:
Database / service versions:
Deployment shape (local, container, VM, production):
Relevant configuration (redact secrets):
```

## 3. Reproduction

Steps or script:

```bash
<exact commands>
```

Inputs/fixtures: <path or description>. If the failure is intermittent, state
the observed rate and how many attempts reproduce it.

Reproducible: yes / no / only under load / only on one machine.

## 4. Evidence collected

| Evidence | Location | What it shows |
| --- | --- | --- |
| Logs | | |
| Stack trace / core dump | | |
| Metrics / traces | | |
| Profile | | |
| Database plan / locks | | |
| Network capture | | |

Do not paste secrets or personal data. Redact, keep the original in a secure
location, and say where.

## 5. Hypotheses

| # | Hypothesis | Test | Result | Ruled out |
| --- | --- | --- | --- | --- |
| 1 | | | | yes/no |
| 2 | | | | |

Add hypotheses before testing them; this prevents confirming the first plausible
idea and stopping.

## 6. Root cause

<The mechanism, not the symptom. Name the file/line, the incorrect assumption or
the missing check. Explain why it produced the observed behaviour and why it did
not always reproduce.>

Contributing factors:

- <e.g. missing test, unsafe default, unclear contract>

## 7. Fix

| File | Change | Why |
| --- | --- | --- |
| | | |

Alternatives considered and rejected:

- <alternative> — <why not>

## 8. Regression test

```text
Test name:
Location:
Fails without the fix: yes / no (explain)
Command:
```

If a test is impractical (hardware, timing, third-party), explain the manual
check and what would be needed to automate it.

## 9. Verification after the fix

| Check | Command | Result |
| --- | --- | --- |
| Original reproduction | | pass |
| Targeted tests | | |
| Full suite | | |
| Platform check | | |
| Performance impact | | |

## 10. Timeline (incidents only)

| Time (UTC) | Event |
| --- | --- |
| | |

## 11. Follow-ups

| Action | Owner | Priority |
| --- | --- | --- |
| Add guard/test | | |
| Fix similar code path | | |
| Update docs/runbook | | |

## 12. Lessons

<What would have caught this earlier: a type, a constraint, a test, a log, a
review question. Keep it specific.>
