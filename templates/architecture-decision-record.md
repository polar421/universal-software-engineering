---
title: "Template: architecture decision record"
topic: "templates/architecture-decision-record"
scope: "A short, immutable record of a decision, its context and consequences"
status: verified
last_verified: 2026-12-04
confidence: high
sources: []
related:
  - references/engineering/method/architecture-selection.md
---

# Architecture decision record

One decision per record. Number them sequentially and never rewrite an accepted
record; supersede it with a new one. The value is in the context that future
maintainers would otherwise have to reconstruct.

## Metadata

| Field | Value |
| --- | --- |
| ADR number | ADR-000 |
| Title | |
| Status | proposed / accepted / rejected / superseded / deprecated |
| Date | |
| Deciders | |
| Supersedes | |
| Superseded by | |
| Related | |

## Context

What is the situation that forces a decision? Include the forces that actually
constrain the choice:

- Domain and product requirements.
- Scale, latency and availability targets.
- Team size, skills and ownership.
- Existing systems and migration constraints.
- Regulatory, security and data-residency requirements.
- Cost and operational capacity.
- Deadline or lifetime of the system.

State facts, not preferences. Link to measurements, tickets or documents.

## Decision

<One or two paragraphs, active voice: "We will ...". Be specific about the
boundary, technology and scope.>

## Consequences

**Positive**

- <what improves>

**Negative**

- <what becomes harder or more expensive>

**Neutral / follow-ups**

- <what must be built or monitored because of this>

## Alternatives considered

| Alternative | Why rejected |
| --- | --- |
| | |
| | |

Include "do nothing" or "keep the current design" as an alternative; it is often
the real baseline.

## Assumptions and risks

| Assumption / risk | Impact if wrong | Early signal |
| --- | --- | --- |
| | | |

## Implementation notes

- Migration or rollout order:
- Data changes:
- Compatibility window:
- Rollback or reversal:
- Owners:

## Verification

How will we know the decision was right?

| Signal | Target | When reviewed |
| --- | --- | --- |
| e.g. p95 latency | < 200 ms | 30 days after launch |
| operational cost | within budget | quarterly |

## References

- <design doc, benchmark, issue, upstream documentation>
