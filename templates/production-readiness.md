---
title: "Template: production readiness review"
topic: "templates/production-readiness"
scope: "A decision record for taking a service from working code to an operable production release"
status: verified
last_verified: 2026-12-05
confidence: high
sources: []
related:
  - references/engineering/production/deployment-strategies.md
  - references/engineering/production/telemetry-stack.md
  - references/engineering/production/alerting-incident-response.md
---

# Production readiness review

Use this before the first real traffic, a major migration or a new critical
dependency. Answer with evidence, not intentions. Delete a row only when it does
not apply, and say why.

## Service identity

| Field | Value |
| --- | --- |
| Service / owner | |
| Version / artifact digest | |
| Environments and regions | |
| Data classification | |
| Critical user journeys | |
| Review date and reviewers | |

## Release evidence

| Gate | Evidence | Result |
| --- | --- | --- |
| Build is reproducible from a locked toolchain | Two clean builds; digest comparison | |
| Tests ran on the artifact being shipped | CI record tied to the digest | |
| Artifact is signed and has provenance | Signature verification; SLSA/in-toto attestation | |
| Staging deployed the same digest | Staging digest equals release digest | |
| Health checks cover dependencies, not just liveness | Readiness probe output | |
| Rollback artifact and data path exist | Rehearsed rollback to previous digest | |
| Migration is expand/contract and reversible | Dry run, duration, lock profile | |
| Capacity and load have been measured | p95/p99, saturation, error rate | |

## Operability

| Area | Evidence |
| --- | --- |
| SLIs and SLOs | Query, window, target, owner |
| Dashboards | Request rate, errors, duration, saturation, dependency health |
| Alerts | Symptom-based, routed, tested; runbook linked |
| Logs | Structured, correlated, retention and redaction defined |
| Traces | Sampling policy; critical journey visible end to end |
| On-call | Rotation, escalation, paging test |
| Incident process | Severity matrix, commander, comms, postmortem owner |
| Backups | RPO/RTO, restore drill date, checksum/row-count result |
| Security | Threat model, authz tests, secret scan, SBOM, advisory triage |
| Change risk | Blast radius, reversibility, peak-traffic window, feature flag |

## Failure rehearsal

| Failure | Expected behavior | Observed evidence |
| --- | --- | --- |
| Dependency unavailable | Graceful degradation, bounded retry | |
| One instance dies | Traffic shifts, no lost work | |
| Bad release | Health gate blocks or rollback succeeds | |
| Database restore | Data and constraints verified | |
| Alert fires | Route reaches a human and runbook works | |

## Decision

- **Ready / ready with named exceptions / not ready:**
- **Accepted risks and owner:**
- **Follow-up dates:**
- **Evidence links:**
