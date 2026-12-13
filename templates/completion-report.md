---
title: "Template: completion report"
topic: "templates/completion-report"
scope: "The report that closes substantial engineering work with evidence and limits"
status: verified
last_verified: 2026-12-04
confidence: high
sources: []
related:
  - references/engineering/method/engineering-workflow.md
  - templates/code-review.md
---

# Completion report

Copy this into the final message or the task record. Replace every bracketed
prompt with a fact. Delete sections that genuinely do not apply; do not leave a
section that says "N/A" when the work did touch it. The report is part of the
work: it tells the next person what is safe to rely on.

Do not write "tested" without naming the command. Do not write "works" unless
you observed the behaviour. A check that could not run is listed under
limitations, not omitted.

---

## Goal and scope

- **Requested:** [what the user asked for, in one or two sentences]
- **Delivered:** [what was actually changed]
- **Out of scope:** [what was deliberately not touched]
- **Target platforms:** [OS, architecture, runtime, browser, device]

## Initial state inspected

| Area | Finding | Evidence |
| --- | --- | --- |
| Language / runtime versions | | lockfile, `--version` output |
| Build system and commands | | build file, CI config |
| Entry points touched | | file paths |
| Existing tests | | framework, command, prior status |
| Working tree | clean / pre-existing changes | `git status` |

## Changes

| File | Change | Why |
| --- | --- | --- |
| | | |

Behavioural summary: [what the software does now that it did not do before, or
what it no longer does].

## Design decisions

- **Chosen approach:** [one paragraph]
- **Alternatives rejected:** [option → reason]
- **Compatibility:** [API, schema, config, file format, user data]
- **New dependencies:** [name, version constraint, reason, licence; or "none"]

## Checks run

Record the exact command, the result, and where it ran.

| Check | Command | Result | Environment |
| --- | --- | --- | --- |
| Build | | pass / fail / not run | |
| Typecheck | | | |
| Lint / format | | | |
| Unit tests | | | |
| Integration / e2e | | | |
| Packaging | | | |
| Manual runtime check | | | |

Use these words precisely:

- **pass** — the command ran and exited successfully here.
- **fail** — it ran and failed; the failure is described below.
- **skipped** — deliberately not run, with the reason.
- **unavailable** — the environment could not run it (no Windows host, no GPU,
  no database, no credentials).
- **not run** — nobody attempted it.

## Runtime evidence

What was observed, not inferred:

- [ ] Application starts and reaches the changed screen/endpoint.
- [ ] The specific failing case from the request now behaves correctly.
- [ ] Adjacent behaviour still works (name what was checked).
- [ ] Logs contain no new errors or warnings attributable to the change.
- [ ] For UI work: [what was rendered and inspected, at which size/theme].

Screenshots, transcript excerpts or log lines: [include only if they are
evidence, not decoration].

## Known limitations

- [Checks that could not run, and why.]
- [Platforms not exercised.]
- [Behaviour intentionally left unchanged.]
- [Residual risk, with the trigger that would make it matter.]

## Follow-ups

| Item | Priority | Reason |
| --- | --- | --- |
| | | |

## Rollback or recovery

- **Reversible by:** [revert commit / config flag / package downgrade]
- **Data impact:** [migrations, backfills, deleted rows; how to restore]
- **Monitoring after release:** [metric, log, alert, expected signal]

## Diff review

- [ ] Only intended files changed.
- [ ] No debug prints, commented-out code or temporary files.
- [ ] No secrets, tokens or personal data added.
- [ ] Formatting matches the project; no mass reformat.
- [ ] Public API, schema and config changes are documented.
- [ ] Tests cover the changed behaviour and would fail without the fix.
