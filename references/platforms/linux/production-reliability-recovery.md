---
title: "Linux reliability and recovery: PostgreSQL, Redis, NATS, RabbitMQ and Kafka"
topic: "platforms/linux/production-reliability-recovery"
scope: "Run and recover stateful Linux services: PostgreSQL backup and PITR, replication and failover, Redis persistence, NATS and RabbitMQ delivery semantics, Kafka consumer recovery, migration rollback and queue monitoring"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.postgresql.org/docs/current/continuous-archiving.html
  - https://www.postgresql.org/docs/current/backup.html
  - https://www.postgresql.org/docs/current/warm-standby.html
  - https://redis.io/docs/latest/operate/oss_and_stack/management/persistence/
  - https://docs.nats.io/
  - https://www.rabbitmq.com/docs/
  - https://kafka.apache.org/documentation/
  - https://www.postgresql.org/docs/current/sql-begin.html
related:
  - references/engineering/production/database-production.md
  - references/engineering/production/distributed-systems.md
  - references/engineering/repository/schema-migrations.md
  - references/platforms/linux/production-deployment-infrastructure.md
  - labs/linux-service-recovery/README.md
---

# Linux reliability and recovery

A backup is a file. A recovery is a procedure that produces a working service
with known data loss. A message broker is a delivery mechanism with a guarantee
that must be named. Reliability work is the discipline of proving those
procedures while the failure is still controlled.

This page covers the executable core:

- PostgreSQL physical base backup, WAL archiving and point-in-time recovery;
- destructive restore into a second instance;
- streaming replication and failover boundaries;
- Redis AOF/RDB persistence and restart;
- NATS JetStream durable consumers and redelivery;
- RabbitMQ and Kafka guarantees and consumer recovery;
- migration rollback and queue monitoring.

## Contents

- [Workflow](#workflow)
- [PostgreSQL backup and PITR](#postgresql-backup-and-pitr)
- [Replication and failover](#replication-and-failover)
- [Redis persistence](#redis-persistence)
- [NATS JetStream](#nats-jetstream)
- [RabbitMQ](#rabbitmq)
- [Kafka](#kafka)
- [Delivery guarantees](#delivery-guarantees)
- [Consumer recovery](#consumer-recovery)
- [Migrations and rollback](#migrations-and-rollback)
- [Monitoring](#monitoring)
- [Failure modes](#failure-modes)
- [Validation](#validation)
- [Sources and related pages](#sources-and-related-pages)

## Workflow

1. Define the recovery objective: recovery point objective (how much data may be
   lost) and recovery time objective (how long recovery may take).
2. Choose a backup type and verify it by restoring. A backup that has never
   been restored is untested.
3. Put the backup and WAL/transaction logs on separate failure domains from the
   primary where possible.
4. Test restore into a separate instance, not over the only copy.
5. Record the exact target (LSN, named restore point or timestamp), the result,
   and any data after the target that is intentionally absent.
6. Test application-level consistency: query the recovered database, not just
   `pg_isready`.
7. For queues, define delivery semantics and test consumer crash/restart,
   duplicate delivery, acknowledgement and pending counts.
8. For migrations, test the failure path: a migration that fails midway must
   leave the schema unchanged or recoverable.
9. Clean up the disposable services and record the images, versions and volumes.

## PostgreSQL backup and PITR

A physical base backup plus archived WAL can be replayed to a target. With
PostgreSQL 17, the recovery configuration goes in `postgresql.auto.conf` and a
`recovery.signal` file marks the restore:

```conf
restore_command = 'cp /archive/%f %p'
recovery_target_name = 'before_phase2'
recovery_target_action = 'promote'
```

The sequence:

```bash
pg_basebackup -h /var/run/postgresql -U app -D /restore -X stream -c fast -P
psql -c "INSERT INTO items(label) VALUES ('phase1');"
psql -c "SELECT pg_create_restore_point('before_phase2');"
psql -c "INSERT INTO items(label) VALUES ('phase2');"
psql -c "SELECT pg_switch_wal();"
```

Restore into a second instance, start it, and verify:

```sql
SELECT count(*) FROM items WHERE label = 'phase1';  -- 1
SELECT count(*) FROM items WHERE label = 'phase2';  -- 0
SELECT pg_is_in_recovery();                         -- f after promotion
```

The named restore point is a precise, reproducible target. A wall-clock target
is also valid but depends on clock and WAL timestamp semantics. Do not claim
PITR from a `pg_dump` or a file copy of a running data directory. A logical dump
is a different recovery tool with different limitations.

A base backup must include the WAL needed to reach consistency. `-X stream`
does that in the lab. If WAL archiving is asynchronous, there is a window of
loss; measure and document it. Store backups with checksums and test that a
corrupted backup fails rather than silently restoring partial data.

## Replication and failover

Streaming replication keeps a standby current. It is not a backup: a dropped
table is replicated immediately. A standby can serve reads, but promotion is a
state transition with split-brain risk. Test:

- `pg_stat_replication` shows the standby and lag;
- the standby applies WAL and can answer queries;
- promotion makes it primary;
- the old primary is fenced or reconfigured, not left writable;
- clients reconnect to the new primary;
- the application tolerates a bounded outage.

A single-host Docker lab can demonstrate WAL replay and promotion, but not
network partitions, quorum, fencing or multi-node failover. Do not call a local
restore a high-availability test.

## Redis persistence

Redis offers RDB snapshots and AOF logging. They answer different questions:

- RDB is compact and fast to load, but can lose the interval since the last
  snapshot;
- AOF records writes and can be fsynced every write, every second or not at all;
- `appendfsync always` reduces loss but costs performance;
- `SAVE` is synchronous and blocks; `BGSAVE` forks.

Test both in separate services:

```bash
redis-cli SET persistence:key before
redis-cli SAVE
docker compose restart redis-aof
redis-cli GET persistence:key       # before
redis-cli INFO persistence | grep aof_enabled
```

A restart of the same container is not a failover. Test a fresh container with
the same volume, and test what happens when the volume is lost. Redis Cluster
and Sentinel are separate availability mechanisms; a single-node persistence
test does not prove them.

## NATS JetStream

JetStream persists streams and consumer state. A durable consumer should resume
after a broker restart. Test:

```text
publish seq=1 -> consume -> ack
publish seq=2 -> consume -> do not ack
restart broker
consumer reconnects -> seq=2 delivered again -> ack
pending=0, redelivered=true
```

`redelivered=true` is expected for at-least-once delivery. Do not claim
exactly-once unless the consumer and broker provide and test it. Monitor
`nats stream report`, `nats consumer report` and the JetStream API for pending,
ack floor and redelivery counts.

A single broker with a persistent volume survives a process restart, not a node
loss. A clustered NATS deployment needs replication and quorum; that is a
separate test.

## RabbitMQ

RabbitMQ delivery guarantees depend on queue durability, message persistence,
publisher confirms and consumer acknowledgements. A persistent message in a
durable queue on a durable node can survive a broker restart; a transient
message cannot. Test:

- declare a durable queue and publish persistent messages;
- consume with manual ack, then reject/requeue one;
- restart the broker and verify the message remains;
- kill a consumer before ack and verify redelivery;
- inspect `rabbitmqctl list_queues name messages_ready messages_unacknowledged`.

Publisher confirms close the publisher-to-broker gap; consumer acks close the
broker-to-consumer gap. Without both, “delivered” is ambiguous. A single-node
RabbitMQ test does not prove quorum queues or cluster failover. The Phase 8
environment did not have RabbitMQ available, so that lab records it as
documented-only rather than simulating it.

## Kafka

Kafka's guarantee is tied to replication factor, `acks`, consumer offsets and
consumer-group rebalancing. A producer with `acks=all` and a replicated topic
can survive a broker loss; `acks=1` can lose data when the leader fails. A
consumer commits offsets after processing to get at-least-once; committing
before processing risks loss.

Test:

- produce with keys and inspect partition/offset;
- consume, process, commit, then restart the consumer group;
- kill a consumer before commit and observe redelivery;
- inspect consumer lag with `kafka-consumer-groups --describe`;
- verify topic replication and leader distribution.

Exactly-once semantics require transactions and an idempotent producer, and
still depend on the sink. Do not infer it from a single consume/commit run. The
Phase 8 environment did not have Kafka tooling, so the lab documents the test
plan and does not claim execution.

## Delivery guarantees

| Guarantee | Producer | Broker | Consumer | Failure mode |
| --- | --- | --- | --- | --- |
| at-most-once | fire and forget | may drop | commit before process | message loss |
| at-least-once | retry/confirm | persist/redeliver | process then ack | duplicates |
| effectively-once | idempotent key | dedupe/transaction | idempotent sink | complexity, latency |

Name the guarantee for each hop. A queue can be at-least-once and the consumer
can still lose data by acknowledging before writing to its database. An outbox
or idempotency key is often more useful than claiming exactly-once.

## Consumer recovery

A consumer must be able to restart without losing its place or corrupting
state. Test:

- graceful shutdown: stop accepting, finish in-flight work, commit, exit;
- crash: no commit, redelivery, idempotent processing;
- rebalance: partitions move, no duplicate side effects;
- poison message: bounded retries, dead-letter queue, alert;
- backlog: monitor lag and scale consumers without exceeding partition count.

A durable consumer name is not enough; the consumer's offset commit policy and
the sink's idempotency determine the outcome.

## Migrations and rollback

A migration that fails halfway can leave a schema in a state no code version
expects. Use a transaction where the database supports transactional DDL
(PostgreSQL does), and test the rollback:

```sql
BEGIN;
ALTER TABLE items ADD COLUMN risk_score int NOT NULL DEFAULT 0;
SELECT 1/0; -- deliberate failure
COMMIT;
```

The transaction aborts and the column must be absent. Then apply the migration
and verify the value. In production, use expand/contract:

1. add nullable column/table;
2. deploy code that writes both old and new;
3. backfill;
4. switch reads;
5. remove old only after the rollback window.

A downward migration is not automatically safe. Data loss may be irreversible.
Test the application with the old code against the new schema before declaring a
rollback supported.

## Monitoring

Monitor the recovery path, not just uptime:

- PostgreSQL: archive failures, replication lag, last successful base backup,
  WAL retention, connection saturation, long transactions;
- Redis: AOF/RDB last status, memory, evictions, fork latency, replication
  offset;
- NATS: stream/consumer pending, redelivery, storage, slow consumers;
- RabbitMQ: ready/unacked messages, queue growth, disk alarms, memory alarms;
- Kafka: under-replicated partitions, consumer lag, offline partitions, disk.

An alert that fires only when the service is down misses the backup that has
been failing for a week. Test the alert path with a deliberately failed backup.

## Failure modes

| Failure | Detection | Recovery |
| --- | --- | --- |
| PostgreSQL archive command fails | `pg_stat_archiver.failed_count` | fix archive path/permissions, retain WAL |
| PITR overshoots target | restored row counts/timestamps | choose earlier target, replay again |
| Redis AOF truncated | `redis-check-aof` | repair or fall back to RDB, quantify loss |
| NATS consumer stuck | pending/ack floor | restart consumer, inspect handler, redeliver |
| RabbitMQ queue grows | ready/unacked metrics | add consumers, fix poison message, DLQ |
| Kafka rebalance loop | group state, logs | tune session timeout, handler time |
| Migration fails midway | schema inspection | transaction rollback, restore if needed |
| Backup corrupt | checksum/restore test | new backup, investigate storage |

## Validation

The lab evidence should name every service and every guarantee:

```text
basebackup=ok
pitr=ok phase1=1 phase2=0 promoted=yes
migration=ok rolled_back=yes column_absent=yes risk_score=10
redis=ok aof_enabled=1 aof_value=before rdb_status=ok rdb_value=before
nats=ok durable=recovery-worker acked=3 pending=0 redelivered=true
recovery=ok postgres=pitr redis=aof+rdb nats=durable-consumer migration=rollback
rabbitmq=not-run reason=image-unavailable
kafka=not-run reason=tooling-unavailable
```

The last two lines are required if they are true. An actual-service test with a
named gap is stronger than a simulated “all green” result.

## Sources and related pages

- PostgreSQL documentation for continuous archiving, base backups, PITR and
  warm standby.
- Redis documentation for RDB, AOF, fsync policy and replication.
- NATS JetStream documentation for streams, durable consumers and acks.
- RabbitMQ documentation for durability, publisher confirms and acknowledgements.
- Kafka documentation for replication, acks, consumer groups and transactions.
- Related: `references/engineering/production/database-production.md`,
  `references/engineering/production/distributed-systems.md`,
  `references/engineering/repository/schema-migrations.md`,
  `references/platforms/linux/production-deployment-infrastructure.md`.
- Executed evidence: `labs/linux-service-recovery/README.md`.
