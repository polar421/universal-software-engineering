---
title: "Production databases: query plans, isolation, backup and recovery"
topic: "engineering/production/database-production"
scope: "Operate PostgreSQL, SQLite and Redis under real workloads: index and plan analysis, transaction isolation, pooling, migrations, backup/restore, replication, integrity, observability and capacity"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.postgresql.org/docs/current/indexes.html
  - https://www.postgresql.org/docs/current/using-explain.html
  - https://www.postgresql.org/docs/current/transaction-iso.html
  - https://www.postgresql.org/docs/current/continuous-archiving.html
  - https://www.postgresql.org/docs/current/backup.html
  - https://www.postgresql.org/docs/current/warm-standby.html
  - https://www.postgresql.org/docs/current/runtime-config-connection.html
  - https://sqlite.org/wal.html
  - https://redis.io/docs/latest/operate/oss_and_stack/management/persistence/
  - https://redis.io/docs/latest/develop/reference/eviction/
related:
  - references/engineering/databases/advanced-databases.md
  - references/engineering/databases/databases.md
  - references/engineering/repository/schema-migrations.md
  - references/engineering/repository/observability-reliability.md
  - references/engineering/production/distributed-systems.md
---

# Production databases

A database is not a place to put rows. It is a concurrency control system, a
durability system and a query planner with a finite amount of memory and I/O. A
schema that is correct in a unit test can still lose an update under concurrent
traffic, a query that is fast on an empty table can choose a sequential scan on
a million rows, and a backup that has never been restored is a hope rather than
a recovery plan.

This page is the **production operating contract** for PostgreSQL, SQLite and
Redis. Engine internals are in `references/engineering/databases/advanced-databases.md`; schema-change
phasing is in `references/engineering/repository/schema-migrations.md`. Use this page when
you must prove a plan, choose an isolation level, size a pool, restore data or
decide whether a database can carry the workload.

## Contents

- [When to use this page](#when-to-use-this-page)
- [When not to use this page](#when-not-to-use-this-page)
- [Workflow](#workflow)
- [1. Choose the engine by role](#1-choose-the-engine-by-role)
- [2. Indexes and query plans](#2-indexes-and-query-plans)
- [3. Transactions and isolation levels](#3-transactions-and-isolation-levels)
- [4. Connection pooling](#4-connection-pooling)
- [5. Migrations under production load](#5-migrations-under-production-load)
- [6. Backup and restore](#6-backup-and-restore)
- [7. Point-in-time recovery and replication](#7-point-in-time-recovery-and-replication)
- [8. Integrity and constraints](#8-integrity-and-constraints)
- [9. Database observability](#9-database-observability)
- [10. Performance and load testing](#10-performance-and-load-testing)
- [11. Capacity and failure planning](#11-capacity-and-failure-planning)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A query is fast locally and slow in staging or production.
- Choosing an index, reading `EXPLAIN`, or deciding why the planner ignores it.
- Selecting an isolation level for a transfer, inventory reservation or report.
- Sizing a pool and diagnosing connection exhaustion or idle transactions.
- Planning a backup, restore drill, PITR or replica promotion.
- Adding constraints to a table with existing bad data.
- Testing a migration against realistic volume and concurrent writers.
- Sizing storage, memory, IOPS or connection limits before a launch.

## When not to use this page

- A new project with a single user and no data worth preserving. Start with a
  simple schema and add operational controls when they buy something.
- A cache-only question with no durability requirement. Use Redis as a cache and
  state that loss is acceptable.
- A schema design from scratch. Read `references/engineering/databases/databases.md` first.
- A distributed transaction spanning services. Read
  `references/engineering/production/distributed-systems.md` before adding two-phase commit.

## Workflow

1. **State the workload.** Read/write ratio, transaction size, expected QPS,
   p99 latency, data volume, growth, retention and tolerable data loss.
2. **Model the invariants in the schema.** Primary keys, foreign keys, unique
   constraints, check constraints and tenant ownership. An invariant enforced
   only in application code will eventually be violated.
3. **Design indexes from query shapes.** Write the real queries, then index the
   predicates, join keys and ordering. Avoid speculative indexes.
4. **Prove the plan at production-like volume.** Use `EXPLAIN (ANALYZE, BUFFERS)`
   on representative data, not a ten-row fixture.
5. **Choose isolation per transaction.** Name the anomaly you must prevent and
   the cost you accept. Do not raise isolation globally because one report
   needs a snapshot.
6. **Bound concurrency.** Size the pool from database capacity and process
   count, set statement and lock timeouts, and monitor wait time.
7. **Migrate compatibly.** Expand, backfill, switch, contract; rehearse on a
   copy and measure lock time.
8. **Back up and restore.** Define RPO/RTO, take backups, restore them, and
   verify row counts and checksums. A backup job's exit code is not restoration.
9. **Observe and rehearse failure.** Track latency, errors, connections, locks,
   replication lag, disk, cache hit ratio, deadlocks and autovacuum.
10. **Load test past the expected peak.** Find the knee, the error mode and the
    recovery time, not only a throughput number.

## 1. Choose the engine by role

| Role | PostgreSQL | SQLite | Redis |
| --- | --- | --- | --- |
| System of record, concurrent writers | strong default | single writer; embedded or low concurrency | not a primary relational store |
| Transactions and constraints | full ACID, MVCC, rich constraints | ACID, single writer, WAL concurrency | command atomicity; no relational constraints |
| Query language and joins | rich SQL, planner, extensions | full SQL subset, no server | key/value, streams, sorted sets; no joins |
| Horizontal read scaling | streaming replicas, read pools | copy the file; no server replication | replicas, Cluster sharding |
| Durability | WAL, fsync, PITR | WAL/rollback journal, `synchronous` | AOF/RDB; fsync policy matters |
| Operational burden | server, backups, upgrades, tuning | near zero, file permissions | server, memory, eviction, persistence |
| Best fit | transactional service, analytics near data | desktop, edge, test, single-process app | cache, locks, rate limits, queues, ephemeral state |

PostgreSQL is the safe default for a multi-user transactional service. SQLite is
an excellent production engine when the deployment is a single process or a
small number of writers and the database is a local file; it is not a drop-in
replacement for a network database with many application instances. Redis is a
data-structure server and cache; using it as the only store for money, orders or
audit records requires an explicit durability and loss analysis.

**Evidence rule:** an in-memory or WASM PostgreSQL-compatible engine (for example
PGlite) can test SQL semantics, but it is not a PostgreSQL server. A real server
test must connect over a server protocol to a real PostgreSQL process, exercise
its planner, WAL, locks and backup tools, and record the server version.

## 2. Indexes and query plans

An index is a physical access path maintained on every write. It speeds reads
that match its leading columns and costs storage, write amplification and vacuum
work. Index for queries you have measured, not for columns that sound important.

Common shapes:

- **B-tree:** equality, range, sort, prefix `LIKE 'abc%'`; the default.
- **Composite:** leading-column order matters; `(tenant_id, created_at)` serves
  tenant filters and recent-first ordering; `(created_at)` alone does not serve
  a tenant-scoped query efficiently.
- **Partial:** `WHERE status = 'pending'` for a small active subset.
- **Covering:** `INCLUDE` columns to enable an index-only scan when visibility
  map and workload permit it.
- **GIN/GiST:** JSONB, arrays, full-text, geometric and exclusion constraints.
- **Hash:** equality only; rarely the best choice over B-tree.
- **Unique:** an integrity constraint first, a performance structure second.

Read a plan from the inside out and compare estimated rows with actual rows:

```sql
EXPLAIN (ANALYZE, BUFFERS, VERBOSE, FORMAT TEXT)
SELECT id, total_cents
FROM orders
WHERE tenant_id = $1
  AND status = 'pending'
ORDER BY created_at DESC
LIMIT 50;
```

Look for:

| Signal | Meaning | Action |
| --- | --- | --- |
| `Seq Scan` on a large table with a selective predicate | no usable index or poor selectivity | add/repair index; check statistics |
| estimated rows far from actual | stale or unrepresentative statistics | `ANALYZE`, extended statistics, rewrite predicate |
| `Sort` with `external merge Disk` | work_mem exceeded | index the order or increase memory carefully |
| `Nested Loop` with many rows | missing index on inner side or bad estimate | index join key; verify cardinality |
| `Rows Removed by Filter` large | index does not cover predicate | composite/partial index |
| high `Buffers: shared read` | cold cache or too much data scanned | reduce scan, improve locality, add memory |
| `Heap Fetches` in index-only scan | visibility map not set | `VACUUM`, consider workload |

Do not add an index because a plan contains `Seq Scan`. A sequential scan is
correct for a small table or a large fraction of rows. The question is whether
the plan is appropriate for the data distribution and latency budget.

After adding an index, verify the write cost and the production query plan. An
index that improves one report but doubles insert latency may be a bad trade.

## 3. Transactions and isolation levels

PostgreSQL's default is Read Committed. Each statement sees a snapshot taken at
statement start. It prevents dirty reads but allows non-repeatable reads,
phantoms and lost updates when read-modify-write is done in application code.

| Level | Prevents | Still possible | Typical use |
| --- | --- | --- | --- |
| Read Committed | dirty reads | non-repeatable read, phantom, lost update | short independent statements |
| Repeatable Read | non-repeatable read, phantom (PostgreSQL snapshot) | serialization failure on concurrent update | multi-statement snapshot, reports |
| Serializable | all listed anomalies, via SSI | serialization failures requiring retry | invariants spanning rows/tables |
| Read Uncommitted | nothing beyond dirty reads in PostgreSQL (treated as Read Committed) | same as Read Committed | not a useful PostgreSQL choice |

The dangerous pattern is:

```text
tx A: SELECT balance FROM accounts WHERE id=1;   -- 100
tx B: SELECT balance FROM accounts WHERE id=1;   -- 100
tx A: UPDATE accounts SET balance=90 WHERE id=1; -- withdraw 10
tx B: UPDATE accounts SET balance=80 WHERE id=1; -- withdraw 20
```

At Read Committed both may commit, and the final balance is wrong. Solutions:

- atomic SQL: `UPDATE accounts SET balance = balance - $1 WHERE id=$2 AND balance >= $1`;
- `SELECT ... FOR UPDATE` to lock the row before the read-modify-write;
- a higher isolation level plus retry on serialization failure;
- a unique/check constraint that makes the invalid state impossible.

Repeatable Read can still produce a serialization failure when two transactions
update the same row; the application must retry the whole transaction, not just
the failed statement. Serializable is not a free upgrade: it increases aborts
and requires a retry loop with bounded attempts and idempotent effects.

Long-running transactions are expensive even when they do not block: they hold
an old snapshot, prevent vacuum from reclaiming dead tuples and increase bloat.
Set `statement_timeout`, `lock_timeout` and `idle_in_transaction_session_timeout`
for application roles.

## 4. Connection pooling

A PostgreSQL connection is a backend process with memory and file descriptors.
Opening one per request is expensive; opening thousands is worse. The pool must
match database capacity, not application thread count.

- **Pool size:** start from `max_connections`, reserve administrative headroom,
  and account for every process, worker, migration job and replica client.
- **Queueing:** a bounded pool with a wait timeout fails predictably; an
  unbounded queue hides saturation until latency explodes.
- **Transaction pooling:** PgBouncer transaction mode improves multiplexing but
  breaks session state, prepared statements in some modes, advisory locks held
  across transactions and `SET` assumptions.
- **Per-process pools:** serverless or many small processes multiply pools. Use
  an external pooler or a deliberate connection budget.
- **Leaks:** a connection checked out and not returned is an outage waiting for
  traffic. Instrument checkout age and pool wait time.

Test pool saturation explicitly: hold all connections, send one more query, and
verify the caller receives a bounded timeout rather than hanging forever.

## 5. Migrations under production load

The four-phase procedure is in
`references/engineering/repository/schema-migrations.md`. Production adds constraints that
a local migration does not have:

- Measure lock acquisition on a production-sized copy. `ALTER TABLE` may take a
  brief `ACCESS EXCLUSIVE` lock even when the data rewrite is online.
- Create indexes concurrently outside a transaction, and handle an invalid
  index left by a failed build.
- Backfill in bounded batches with a recorded cursor; do not hold one transaction
  over millions of rows.
- Keep old and new code compatible for the full rolling-deploy window.
- Rehearse the reverse path. A down migration that drops a column loses data and
  is not a rollback.
- Run migrations as a separate, observable job with an owner, timeout and
  advisory lock so two deployers cannot race.

A migration that passes on an empty test database is not evidence. Record row
count, duration, lock wait, replication lag and application error rate during the
rehearsal.

## 6. Backup and restore

Define two numbers before choosing a backup method:

- **RPO (recovery point objective):** how much data may be lost. Five minutes of
  transactions or zero?
- **RTO (recovery time objective):** how long may restoration take? Minutes,
  hours, a day?

| Method | What it gives | Limits |
| --- | --- | --- |
| Logical dump (`pg_dump`/`pg_restore`) | portable schema and data, selective restore | slow at large scale; no continuous recovery; locks/consistency considerations |
| Physical base backup (`pg_basebackup`) | byte-consistent cluster copy | same major version/platform; larger; needs WAL for consistency/PITR |
| WAL archiving + base backup | point-in-time recovery to a transaction time | archive configuration, retention, restore tooling and rehearsal |
| Replica | fast failover/read scaling | not a backup; corruption or `DROP TABLE` propagates |
| Snapshot volume | fast infrastructure restore | crash consistency; application quiesce or filesystem support required |
| Redis RDB | compact point-in-time snapshot | data since snapshot can be lost |
| Redis AOF | replayable command log | fsync policy determines loss window; rewrite overhead |

A backup procedure is complete only when it includes:

1. a schedule and retention policy;
2. encryption at rest and in transit;
3. storage outside the primary failure domain;
4. a restore command that a second engineer can run;
5. verification of schema, row counts, key checksums and application queries;
6. a measured restore time against the RTO;
7. a record of the backup ID and restore result.

Restore into an isolated environment first. Restoring over production is a
separate, authorized operation with a rollback plan.

## 7. Point-in-time recovery and replication

PITR requires a base backup plus a continuous WAL archive. To recover, restore
the base backup, configure `restore_command`, set a recovery target and let the
server replay WAL to the target. The target can be a timestamp, LSN, transaction
ID or named restore point. After promotion, the recovered cluster is a new
primary; applications must be repointed deliberately.

Replication is not backup. Streaming replication ships WAL to a standby; a
logical replica can be selective and version-tolerant. Both replicate mistakes.
Monitor:

- `pg_stat_replication` lag in bytes and seconds;
- `pg_wal` retention and archive failures;
- replica replay conflicts and query cancellations;
- failover decision authority and split-brain prevention;
- application read routing and staleness tolerance.

A failover drill must include client reconnection, DNS/endpoint change, sequence
or identity handling, and the old primary's fate. A replica that is promoted but
receives no traffic is not a recovery.

For SQLite, backup with the online backup API or `VACUUM INTO`, not by copying a
file while a writer is active. WAL mode improves concurrency but still has one
writer. For Redis, know whether RDB, AOF or both are enabled, the fsync policy,
and whether eviction can delete data you thought was durable.

## 8. Integrity and constraints

The database is the last line of defence for invariants:

- primary keys identify rows; natural keys need a stable uniqueness argument;
- foreign keys prevent orphaned children, but add lock and delete-order costs;
- `NOT NULL` and `CHECK` encode domain rules close to the data;
- unique constraints resolve races that application checks cannot;
- exclusion constraints handle overlapping ranges and schedules;
- tenant columns belong in keys and constraints, not only in `WHERE` clauses.

Adding a constraint to existing data requires validation. Use `NOT VALID` and
`VALIDATE CONSTRAINT` for foreign keys and checks where supported; clean
duplicates before building a unique index. Schedule validation outside peak
load and monitor locks.

Test integrity by trying to violate it: insert an orphan, duplicate a unique
key, write a negative total, update a child to a missing parent. A constraint
that is declared but disabled by a trigger or a superuser path is not enforced
for that path.

## 9. Database observability

Collect signals from the server, not only from the application:

- query latency percentiles and slow-query samples with plans;
- transactions per second, commits, rollbacks and deadlocks;
- connection count, pool wait time, idle-in-transaction sessions;
- lock waits and blocking chains;
- buffer cache hit ratio and disk read/write latency;
- WAL generation, archive lag, checkpoint frequency;
- replication lag and replica health;
- table/index bloat, autovacuum progress and oldest transaction age;
- disk usage, growth rate and free space;
- backup success **and restore verification age**.

Alert on user-visible symptoms and on leading indicators that predict them:
replica lag approaching the read-staleness budget, connection pool saturation,
oldest transaction age, archive failure. Do not page on a single deadlock; page
when the rate or blocking duration threatens the SLO.

## 10. Performance and load testing

A benchmark is only useful when it resembles the workload:

- use production-like schema, row counts, cardinality and data distribution;
- mix reads, writes, joins and transactions in the observed ratio;
- include think time and connection behaviour, not a tight loop of one query;
- measure p50/p95/p99 and errors, not only average throughput;
- run long enough to expose cache warmup, autovacuum, checkpoints and bloat;
- test the connection pool at its limit and one past it;
- test failover and recovery, not only steady state;
- record the dataset, configuration, hardware, engine version and commit.

Optimise in this order: remove unnecessary work, fix the query/plan, add the
right index, reduce round trips, cache only when staleness is acceptable, then
scale hardware. A cache in front of a bad query hides the problem until the
cache is cold.

## 11. Capacity and failure planning

Capacity is a range with a failure mode, not one number.

- Keep headroom for failover, batch jobs, vacuum, migrations and traffic spikes.
- Project growth from data volume and index size, not only row count.
- Decide what happens when disk reaches 80/90/95%: alert, archive, shed writes,
  scale, or stop.
- Bound WAL and replication retention; an unreachable replica can fill the
  primary's disk.
- Test restore and failover at the size you will have next year, not only today.
- Document the degraded mode: read-only, queue writes, disable a feature, or
  serve cached data.

## Failure cases

| Symptom | Likely cause | First check | Corrective action |
| --- | --- | --- | --- |
| Query slows after data growth | plan changed to sequential scan | `EXPLAIN (ANALYZE, BUFFERS)`, stats | index/statistics/query rewrite; verify write cost |
| Duplicate business rows | check-then-insert race | constraints, transaction boundaries | unique constraint plus idempotent upsert |
| Lost update | read-modify-write at Read Committed | SQL and isolation level | atomic update, row lock, or retryable serializable |
| Pool exhaustion | too many processes or leaked connections | pool wait, `pg_stat_activity` | bound pool, fix leaks, external pooler |
| Replica read is stale | replication lag | lag bytes/seconds | route to primary or enforce staleness budget |
| Backup restore fails | missing WAL, version mismatch, permissions | restore log, archive | fix procedure and rehearse again |
| Disk full | WAL retention, bloat, logs, large index | disk usage by directory | archive/cleanup, vacuum, scale, stop writes safely |
| Autovacuum cannot keep up | long transactions, high churn | oldest xmin, dead tuples | tune, remove long transactions, partition |
| Migration lock timeout | ACCESS EXCLUSIVE or long backfill | `pg_locks`, migration log | online technique, batch, reschedule |
| Redis data disappeared | eviction or persistence misconfiguration | `maxmemory-policy`, AOF/RDB | use durable store or explicitly accept loss |

## Validation checklist

- [ ] Every critical invariant has a database constraint or a documented owner.
- [ ] The top queries have plans captured at production-like volume.
- [ ] Indexes are justified by query shapes and write-cost measurements.
- [ ] Isolation level is chosen per transaction and serialization retries exist.
- [ ] Statement, lock and idle-transaction timeouts are set for app roles.
- [ ] Pool size is derived from database capacity and bounded with a wait timeout.
- [ ] Migration rehearsal records duration, locks, lag and application errors.
- [ ] Backup restore has been performed and verified by a second person or job.
- [ ] RPO/RTO are stated; PITR and failover are drilled if claimed.
- [ ] Replication lag and archive failures alert before the staleness budget.
- [ ] Integrity tests attempt to violate each constraint.
- [ ] Slow-query, connection, lock and disk dashboards exist.
- [ ] Load test includes peak, saturation and recovery, not only average QPS.
- [ ] An in-memory/PGlite test is not presented as a PostgreSQL server test.

## Sources

- PostgreSQL indexes and index types: <https://www.postgresql.org/docs/current/indexes.html>
- PostgreSQL `EXPLAIN` and plan analysis: <https://www.postgresql.org/docs/current/using-explain.html>
- PostgreSQL transaction isolation: <https://www.postgresql.org/docs/current/transaction-iso.html>
- PostgreSQL continuous archiving and PITR: <https://www.postgresql.org/docs/current/continuous-archiving.html>
- PostgreSQL backup and restore: <https://www.postgresql.org/docs/current/backup.html>
- PostgreSQL warm standby and replication: <https://www.postgresql.org/docs/current/warm-standby.html>
- PostgreSQL connection settings: <https://www.postgresql.org/docs/current/runtime-config-connection.html>
- SQLite WAL mode: <https://sqlite.org/wal.html>
- Redis persistence: <https://redis.io/docs/latest/operate/oss_and_stack/management/persistence/>
- Redis eviction policies: <https://redis.io/docs/latest/develop/reference/eviction/>

## Related

- `references/engineering/databases/advanced-databases.md` for engine internals and distributed data.
- `references/engineering/databases/databases.md` for schema and engine selection.
- `references/engineering/repository/schema-migrations.md` for expand/contract procedure.
- `references/engineering/repository/observability-reliability.md` for SLIs and alerting.
- `references/engineering/production/distributed-systems.md` for idempotency and outbox.
