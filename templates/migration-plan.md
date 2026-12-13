---
title: "Template: migration plan"
topic: "templates/migration-plan"
scope: "A phase-by-phase plan for schema, API, framework or data migrations with compatibility, verification and rollback"
status: verified
last_verified: 2026-12-05
confidence: high
sources: []
related:
  - references/engineering/repository/schema-migrations.md
  - references/engineering/repository/api-evolution.md
  - references/engineering/repository/legacy-modernization.md
  - templates/implementation-plan.md
---

# Migration plan

Use this for any change that must keep old and new code, data or consumers
working during the transition. A migration is not a large diff; it is an ordered
sequence of states in which every intermediate state is valid.

## 1. Scope

| Field | Value |
| --- | --- |
| Migration | |
| Type | schema / API / framework / data / platform / combined |
| Owner | |
| Systems and consumers affected | |
| Data at risk | |
| Compatibility promise | |
| Target date / window | |

## 2. Current state and target

```text
Current:  <version, schema, contract, runtime>
Target:   <version, schema, contract, runtime>
Why now:  <forcing function: EOL, advisory, scaling, cost, maintainability>
```

Record the commands and queries that establish the current state. "It looks
current" is not a baseline.

## 3. Invariants

- [ ] Existing records remain readable and correct.
- [ ] Existing clients continue to work during the transition.
- [ ] Every intermediate deploy is valid with the previous and next version.
- [ ] No phase requires stopping all writers unless explicitly stated.
- [ ] Rollback restores the previous state without data loss.
- [ ] Ownership and access control do not widen.

## 4. Phases

| # | Phase | Code state | Data state | Deploy order | Exit criterion | Rollback |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Expand | Old + new read paths | Add nullable structure | Code, then schema | Old code unaffected | Drop new structure |
| 2 | Dual write | New writes both | Backfill pending | Code | Both representations agree | Stop dual write |
| 3 | Backfill | New writes both | Batched, resumable | Job | Verification query clean | Stop and resume later |
| 4 | Switch reads | New reads primary | Backfilled | Code | Error/latency budget holds | Flip read flag |
| 5 | Contract | Old path removed | Old structure dropped | Code, then schema | No old readers for N days | Restore from backup |

Add or remove rows to match the migration. Each phase needs its own observation
window; a single "deploy and check" is not a plan.

## 5. Data verification

| Check | Query / command | Expected | When |
| --- | --- | --- | --- |
| Row count | | equal / explained delta | before and after |
| Checksum | | equal | after backfill |
| Nulls | | zero in required column | after backfill |
| Orphans | | zero | after each phase |
| Duplicate keys | | zero | after each phase |
| Sample replay | | byte/field equal | after backfill |

State how mismatches are quarantined and repaired. Never "fix" rows silently
during verification.

## 6. Backfill and load

| Field | Value |
| --- | --- |
| Batch size / rate | |
| Resumable cursor | |
| Idempotency rule | |
| Lock / isolation behaviour | |
| Expected duration | |
| Monitoring | |
| Pause / cancel procedure | |
| Effect on production query latency | |

## 7. Compatibility matrix

| Component | Before | During | After | Evidence |
| --- | --- | --- | --- | --- |
| Old app instances | | | | |
| New app instances | | | | |
| API clients | | | | |
| Background jobs | | | | |
| Analytics / CDC consumers | | | | |
| Backups / restore tooling | | | | |

## 8. Rollback rehearsal

- [ ] Backup or snapshot taken and restore tested.
- [ ] Rollback command/config identified and exercised in staging.
- [ ] Forward-fix alternative exists if rollback cannot be done safely.
- [ ] Data written after rollback point is either preserved or explicitly lost.
- [ ] Time to roll back measured.
- [ ] Decision owner and trigger thresholds named.

## 9. Cutover

```text
T-1:  freeze non-essential writes?  <yes/no and why>
T0:   expand deploy / migration start
T+1:  health checks, error rate, latency, replication lag
T+n:  backfill completion and verification
T+n:  read switch, observe, contract only after quiet period
```

## 10. Communication

| Audience | Message | When | Owner |
| --- | --- | --- | --- |
| On-call | | | |
| Consumers | | | |
| Support | | | |
| Leadership | | | |

## 11. Definition of done

- [ ] All phases completed and observed.
- [ ] Verification queries clean and archived.
- [ ] Old path removed after the agreed quiet period.
- [ ] Documentation, runbook and changelog updated.
- [ ] Rollback no longer depends on an untested assumption.
- [ ] Remaining limitations and follow-ups recorded.
