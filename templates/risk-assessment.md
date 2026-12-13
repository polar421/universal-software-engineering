---
title: "Template: risk assessment"
topic: "templates/risk-assessment"
scope: "Identify, rank and mitigate delivery risks with explicit residual risk and triggers"
status: verified
last_verified: 2026-12-06
confidence: high
sources: []
related:
  - references/engineering/autonomy/requirements-and-planning.md
  - templates/change-impact-analysis.md
---

# Risk assessment

A risk is a possible future event with a consequence. A fear is not a risk until
it names what could happen and how you would notice.

## Scope

| Field | Value |
| --- | --- |
| Change | |
| Environment | |
| Data involved | |
| Users / clients affected | |
| Reversible? | yes / no / with data loss |

## Register

| ID | Risk | Likelihood | Impact | Score | Mitigation | Residual | Owner |
| --- | --- | --- | --- | --- | --- | --- | --- |
| R1 | | low/med/high | low/med/high | | | | |
| R2 | | | | | | | |

Score is consequence × likelihood, not a substitute for judgement. A low
likelihood of data loss can still block a release.

## Categories to check

- **Correctness:** wrong result on a realistic input, edge case, overflow.
- **Data:** migration failure, partial write, loss, corruption, rollback.
- **Security:** injection, authz, secrets, untrusted input, dependency.
- **Concurrency:** race, deadlock, lost update, duplicate side effect.
- **Compatibility:** API shape, schema, config, old client, platform.
- **Operations:** build, deploy, monitoring, capacity, on-call.
- **Delivery:** packaging, install, upgrade, uninstall, signing.
- **Evidence:** claim larger than the test, stale output, mixed run.

## Stop conditions

| Trigger | Action |
| --- | --- |
| Baseline tests fail before the change | stop and report |
| Migration loses a row in the test fixture | block release |
| Critical security finding | block release |
| Host resource threshold crossed | abort the run and record it |
| Evidence cannot be reproduced | downgrade the claim |

## Accepted risks

| Risk | Why accepted | Who accepted | Review date |
| --- | --- | --- | --- |
| | | | |

Accepted does not mean forgotten. Put it in the final report's limitations.

## Verification

- [ ] Every high/critical risk has a mitigation or an accepted owner.
- [ ] Residual risks are stated after mitigation, not before.
- [ ] Stop conditions are observable.
- [ ] The release report repeats the accepted risks.
