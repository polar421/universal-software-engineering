---
title: "Template: incident review"
topic: "templates/incident-review"
scope: "A blameless incident timeline, impact assessment, contributing factors and verifiable follow-up actions"
status: verified
last_verified: 2026-12-05
confidence: high
sources: []
related:
  - references/engineering/repository/observability-reliability.md
  - references/engineering/repository/ci-cd-release.md
  - templates/debugging-report.md
---

# Incident review

Use after an incident that affected users, data, security or operations. The
goal is to change the system, not to grade a person. Separate what happened from
what allowed it to happen and from what made it worse.

## 1. Summary

| Field | Value |
| --- | --- |
| Incident | |
| Severity | SEV-1 / SEV-2 / SEV-3 |
| Start / detection / mitigation / end | |
| Duration | |
| Owner | |
| Services / regions affected | |
| Users / requests / data affected | |

One paragraph in plain language: what users experienced, for how long, and what
stopped it.

## 2. Impact

| Dimension | Measure | Evidence |
| --- | --- | --- |
| Availability | failed requests / minutes | |
| Latency | p50 / p95 / p99 | |
| Correctness | wrong or missing records | |
| Data loss | rows / objects / retention | |
| Security / privacy | scope, notification required | |
| Financial | direct / contractual | |
| Support load | tickets / queue time | |

Do not report only averages. State what is unknown and how it will be bounded.

## 3. Timeline

Use UTC and distinguish observation from inference.

| Time | Event | Source |
| --- | --- | --- |
| | deploy / config change / traffic shift | |
| | first symptom | |
| | alert fired | |
| | first responder action | |
| | mitigation | |
| | full recovery | |

Include the last known good state and the first bad state. If the timeline is
inferred from logs, say so.

## 4. Detection and response

- What signal detected the incident, and how long after impact?
- Which alert was missing, late, noisy or routed to the wrong owner?
- What made diagnosis slower: missing traces, logs, dashboards, runbooks, access?
- Was the mitigation reversible? What was the blast radius of the mitigation?
- Did anyone declare incident command? Was communication clear?

## 5. Contributing factors

List factors, not a single "human error". Use a chain:

```text
trigger      -> the change or event that started the failure
latent       -> the condition that made it possible (config, coupling, gap)
amplifier    -> what made it larger or longer (retry storm, cache, alert flood)
detection    -> why it was not caught earlier
response     -> what slowed mitigation
```

| Factor | Type | Evidence | Would removing it prevent or shrink the incident? |
| --- | --- | --- | --- |
| | trigger / latent / amplifier / detection / response | | |

## 6. What went well

- Detection, tooling, rollback, communication or teamwork that limited impact.
- Preserve these; an incident review that only lists failures loses operational
  knowledge.

## 7. Actions

| Action | Type | Owner | Due | Verification | Status |
| --- | --- | --- | --- | --- | --- |
| | prevent / detect / mitigate / document | | | test, alert, drill | |

Every action needs a verification, not just a ticket. Prefer a small number of
completed system changes over a long list of aspirations.

## 8. Lessons for the engineering system

- Test gap:
- Deployment/rollback gap:
- Observability gap:
- Dependency or capacity assumption:
- Documentation/runbook gap:
- Ownership or escalation gap:

## 9. Communication and follow-up

- [ ] Customer/status-page wording reviewed.
- [ ] Regulatory or contractual notification assessed.
- [ ] Review shared with affected teams.
- [ ] Actions tracked to completion with evidence.
- [ ] Repeat-incident check scheduled.
- [ ] Postmortem marked final and linked from the incident record.

## 10. Evidence

Attach dashboards, query links, trace IDs, log excerpts (redacted), deploy IDs,
diff, rollback command and action verification. Treat customer data and secrets
as sensitive; do not paste them into the review.
