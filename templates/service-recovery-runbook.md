---
title: "Template: database and queue recovery runbook"
topic: "templates/service-recovery-runbook"
scope: "A drill-ready runbook for PostgreSQL PITR, Redis persistence, NATS/RabbitMQ/Kafka consumer recovery and migration rollback"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.postgresql.org/docs/current/continuous-archiving.html
  - https://redis.io/docs/latest/operate/oss_and_stack/management/persistence/
  - https://docs.nats.io/
  - https://www.rabbitmq.com/docs/
  - https://kafka.apache.org/documentation/
related:
  - references/platforms/linux/production-reliability-recovery.md
  - references/engineering/production/database-production.md
  - labs/linux-service-recovery/README.md
---

# Database and queue recovery runbook

A runbook is written for the person who is paged at 03:00, not for the person
who designed the system. Use exact commands, names and thresholds. Test the
runbook in a drill and record the result.

## Incident header

| Field | Value |
| --- | --- |
| Service | `<name>` |
| Environment | `<staging/production>` |
| Incident commander | `<name>` |
| Start time (UTC) | `<timestamp>` |
| Severity | `<1-4>` |
| Data loss suspected | `<yes/no/unknown>` |
| Current status | `<investigating/mitigating/recovering/resolved>` |

## 1. Confirm and bound impact

```bash
systemctl status <service> --no-pager
journalctl -u <service> -n 200 --no-pager
pg_isready -h <host> -U <user> -d <db>
redis-cli -h <host> INFO persistence
nats stream report
rabbitmqctl list_queues name messages_ready messages_unacknowledged
kafka-consumer-groups --bootstrap-server <broker> --describe --group <group>
```

- [ ] Is the primary down, degraded or serving wrong data?
- [ ] Are writes still accepted? If yes, stop them before restoring.
- [ ] What is the last known good time/LSN/offset?
- [ ] Is the backup/WAL/queue storage reachable?
- [ ] Is the failure isolated or correlated across services?

Do not delete logs, volumes or snapshots during this phase.

## 2. Stop the bleeding

Choose one and record it:

| Action | Command | Reversible |
| --- | --- | --- |
| Drain traffic | `<edge drain / remove upstream>` | yes |
| Switch to standby | `<promote command>` | with fencing |
| Roll back app | `<deploy previous digest>` | yes |
| Pause consumers | `<pause/resume command>` | yes |
| Disable feature | `<flag command>` | yes |

Never promote a standby without fencing the old primary. Never restore over the
only copy of a database.

## 3. PostgreSQL restore/PITR

```bash
# Confirm backup and WAL availability
ls -lh <backup>/base.tar.gz <archive>/
sha256sum -c <backup>/SHA256SUMS

# Restore base into a clean directory
mkdir -p <restore-dir>
tar -xzf <backup>/base.tar.gz -C <restore-dir>
touch <restore-dir>/recovery.signal
cat >> <restore-dir>/postgresql.auto.conf <<'EOF'
restore_command = 'cp <archive>/%f %p'
recovery_target_name = '<target>'
recovery_target_action = 'promote'
EOF

# Start the restored instance and verify
pg_ctl -D <restore-dir> start
psql -d <db> -c "SELECT pg_is_in_recovery();"
psql -d <db> -c "SELECT count(*) FROM <table> WHERE <condition>;"
```

- [ ] Target was named before the bad change.
- [ ] Replay reached the target and promoted.
- [ ] Expected rows exist; post-target rows are absent.
- [ ] Application connects and a read/write smoke test passes.
- [ ] Replication/recovery slots are rebuilt or removed.
- [ ] Data loss window is recorded.

If the target overshoots, restore again from the base; do not edit data in a
half-recovered instance.

## 4. Redis persistence

```bash
redis-cli INFO persistence | grep -E 'aof_enabled|aof_last_bgrewrite_status|rdb_last_bgsave_status'
redis-check-aof --fix <appendonly.aof>   # only after copying the original
redis-server --appendonly yes --dir <data>
redis-cli GET <key>
```

- [ ] AOF and/or RDB source is identified.
- [ ] Copy of the original files is preserved.
- [ ] Restored values match the last known good state.
- [ ] Missing keys/time window are recorded.
- [ ] Replication/Sentinel state is rebuilt if applicable.

## 5. NATS / RabbitMQ / Kafka consumer recovery

NATS:

```bash
nats consumer info <stream> <consumer>
nats consumer next <stream> <consumer> --count 1
```

RabbitMQ:

```bash
rabbitmqctl list_queues name messages_ready messages_unacknowledged
rabbitmqctl list_consumers
```

Kafka:

```bash
kafka-consumer-groups --bootstrap-server <broker> --describe --group <group>
kafka-topics --bootstrap-server <broker> --describe --topic <topic>
```

- [ ] Delivery guarantee is named (at-most-once, at-least-once, effectively-once).
- [ ] Unacknowledged messages are identified.
- [ ] Replay/redelivery is safe for the consumer's sink (idempotency key/outbox).
- [ ] Poison message is quarantined, not retried forever.
- [ ] Consumer lag returns to baseline.
- [ ] No duplicate side effect was observed after replay.

## 6. Migration rollback

```sql
BEGIN;
-- reverse DDL or restore from the pre-migration backup
-- verify the old code's queries
COMMIT;
```

- [ ] The migration was transactional, or a backup exists.
- [ ] Old code can read/write the restored schema.
- [ ] Data written by the new code is preserved or explicitly discarded.
- [ ] A forward fix is prepared if rollback is unsafe.

## 7. Verification and closure

```text
service=healthy
database=restored target=<...> data_loss=<...>
queue=lag=<...> pending=<...>
migration=rolled_back
rollback=tested
```

- [ ] Health and a real user flow pass.
- [ ] Monitoring is green for one full window.
- [ ] Backups/archiving are running again.
- [ ] Incident timeline and root cause are recorded.
- [ ] A drill or test now covers the failure.

## Sign-off

| Role | Name | Time |
| --- | --- | --- |
| Incident commander | `<name>` | `<UTC>` |
| Data owner | `<name>` | `<UTC>` |
| Scribe | `<name>` | `<UTC>` |
