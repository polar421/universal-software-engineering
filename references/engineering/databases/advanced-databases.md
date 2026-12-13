---
title: "Advanced database engineering: engines, isolation and distributed data"
topic: "engineering/databases/advanced-databases"
scope: "How storage engines, query planners, isolation, replication and distribution behave under production load, and how to operate them safely"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.postgresql.org/docs/current/
  - https://www.postgresql.org/docs/current/transaction-iso.html
  - https://www.postgresql.org/docs/current/runtime-config-connection.html
  - https://sqlite.org/wal.html
  - https://dev.mysql.com/doc/refman/8.4/en/innodb-storage-engine.html
  - https://learn.microsoft.com/sql/relational-databases/
  - https://www.mongodb.com/docs/manual/replication/
  - https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/mergetree
related:
  - references/engineering/databases/databases.md
  - references/engineering/networking/advanced-networking.md
  - references/engineering/performance/performance.md
  - references/engineering/databases/data-engineering.md
---

# Advanced database engineering

Database problems rarely look like database problems. A slow checkout is a
missing index; a duplicated charge is a retry without idempotency; a corrupted
report is a read from a lagging replica; an outage is a connection pool sized
for the wrong process count. This page explains the mechanisms behind those
symptoms and the procedures that prevent them.

**Coverage level 4 (specialist mastery) for database architecture.** It assumes
the schema, index and query basics in `references/engineering/databases/databases.md` and covers
engine internals, isolation anomalies, distribution and operations. Commands are
written for the named engines; the SQLite examples were executed on this host
(SQLite 3.54.1). No PostgreSQL, MySQL, SQL Server or MongoDB server was
available here, so those procedures are documented, not executed.

## When to use this page

- A query is fast in development and slow in production.
- Choosing an isolation level, or diagnosing a lost update, write skew or
  phantom.
- Planning replication, partitioning, sharding or a zero-downtime migration.
- Sizing a connection pool or investigating connection exhaustion.
- Designing backup, restore, failover or point-in-time recovery.
- Adding full-text, vector, time-series or analytical workloads beside an OLTP
  database.

For schema design and engine selection, start with
`references/engineering/databases/databases.md`. For pipelines and warehouses, read
`references/engineering/databases/data-engineering.md`. For service-level failure handling, read
`references/engineering/networking/advanced-networking.md`.

## Contents

1. Engine anatomy
2. Query planning and plan reading
3. Indexing at scale
4. Transactions and isolation anomalies
5. Locking and deadlocks
6. Replication and failover
7. Partitioning and sharding
8. Connection pooling
9. Migrations without downtime
10. Backup, restore and point-in-time recovery
11. Security and tenancy
12. Query optimisation method
13. Materialised views and caching
14. Change data capture
15. Full-text search
16. Vector search
17. Time-series data
18. Embedded databases
19. Distributed databases
20. Engine notes
21. Application-specific patterns
22. Failure modes
23. Verification
24. Sources
25. Related

## 1. Engine anatomy

A relational engine is a set of cooperating components, not a black box:

```text
client connections
      │
   parser → planner/optimiser → executor
                                  │
                         buffer pool (pages)
                          │            │
                     WAL / redo     heap / B-tree files
                          │
                    checkpoints, background writers, vacuum/undo
```

| Component | Responsibility | Production consequence |
| --- | --- | --- |
| Heap / table storage | Holds rows in pages or a clustered structure | Row width and fill factor decide I/O per scan |
| Buffer pool | Caches pages in memory | A working set larger than RAM turns reads into random I/O |
| WAL / redo log | Durability and crash recovery | Commit latency is a log flush, not a data-file write |
| MVCC metadata | Keeps old row versions visible to snapshots | Long transactions retain dead versions and bloat |
| Background workers | Checkpoint, write-back, vacuum/undo purge, stats | Starved workers cause latency spikes, not immediate errors |
| Planner statistics | Estimate row counts and selectivity | Bad estimates produce bad joins and memory spills |

PostgreSQL uses per-row versions in the heap and `VACUUM` to reclaim them.
InnoDB keeps undo logs and a clustered primary key. SQL Server uses a
clustered index or heap plus version store for read-committed snapshot. SQLite
uses pages, a rollback journal or WAL, and a single writer. The names differ;
the tension between durability, concurrency and space is the same.

## 2. Query planning and plan reading

The planner chooses an access path and join order from statistics and cost
constants. It is usually right; when it is wrong, the reason is visible in the
plan.

```sql
EXPLAIN (ANALYZE, BUFFERS, SETTINGS)
SELECT o.id, o.total_cents
FROM orders o
JOIN customers c ON c.id = o.customer_id
WHERE c.tenant_id = $1
  AND o.created_at >= now() - interval '30 days'
ORDER BY o.created_at DESC
LIMIT 50;
```

Read the plan for these signals:

| Signal | Meaning | Action |
| --- | --- | --- |
| Estimated rows differ from actual by orders of magnitude | Stale or insufficient statistics | `ANALYZE`, extended statistics, or a better predicate |
| `Seq Scan` on a large table with a selective filter | Missing or unusable index | Check predicate shape and casts |
| Nested loop with a large outer and many inner loops | Bad join order or missing inner index | Add index or force a hash/merge path |
| `Sort Method: external merge` | Sort spilled to disk | Increase `work_mem` for the session or reduce rows earlier |
| `Buffers: shared read` high, `hit` low | Working set does not fit cache | Reduce rows/columns, add a covering index, or add memory |
| `Rows Removed by Filter` high | Index returns many rows then filters | Composite or partial index |
| `Heap Fetches` high on an index-only scan | Visibility map is stale | `VACUUM` the table |

SQLite exposes a simpler plan:

```sql
EXPLAIN QUERY PLAN
SELECT id FROM item
WHERE tenant_id = 1 AND status = 'open'
ORDER BY created_at DESC
LIMIT 10;
```

On this host, with an index on `(tenant_id, created_at DESC)`, the observed plan
was `SEARCH item USING INDEX item_tenant_created (tenant_id=?)`. The index served
the tenant filter and the ordering, but `status` was applied as a residual
filter. A composite index on `(tenant_id, status, created_at DESC)` would serve
all three; a partial index `WHERE status = 'open'` would be smaller if that is
the dominant query. The plan told us which one to choose.

MySQL uses `EXPLAIN ANALYZE`, SQL Server the actual execution plan with
`SET STATISTICS IO, TIME ON`, MongoDB `explain("executionStats")`. In every
engine, compare estimated and actual rows first; most "planner bugs" are
statistics bugs.

## 3. Indexing at scale

| Index | Serves | Cost | Watch |
| --- | --- | --- | --- |
| B-tree | Equality, range, sort, prefix | Write amplification, space | Leftmost prefix; composite order |
| Covering / `INCLUDE` | Index-only reads | Larger leaf | Visibility map / clustering |
| Partial | A hot subset | Only used when predicate is implied | Predicate must match the query |
| Expression | `lower(email)`, casts | Hidden unless expression matches exactly | Query must use the same expression |
| GIN | `jsonb`, arrays, full-text | Slow updates, large | Pending list; `fastupdate` |
| GiST | Ranges, geometry, nearest neighbour | Operator-class dependent | Lossy pages |
| BRIN | Huge append-only, physically ordered | Tiny | Useless without correlation |
| Hash | Equality only | Rarely beats B-tree | No range or sort |

Bloat is an index problem as much as a table problem. In PostgreSQL:

```sql
SELECT relname, n_live_tup, n_dead_tup,
       last_autovacuum, last_autoanalyze
FROM pg_stat_user_tables
ORDER BY n_dead_tup DESC
LIMIT 20;

SELECT schemaname, relname, indexrelname, idx_scan, pg_size_pretty(pg_relation_size(indexrelid))
FROM pg_stat_user_indexes
WHERE idx_scan = 0
ORDER BY pg_relation_size(indexrelid) DESC;
```

Unused indexes are not free: they consume cache and slow every write. Confirm an
index is unused over a representative window before dropping it, and use
`DROP INDEX CONCURRENTLY` where the engine supports it.

## 4. Transactions and isolation anomalies

Isolation is a promise about which concurrent histories are allowed. The SQL
standard names levels; implementations differ, and the differences matter more
than the names.

| Level | Dirty read | Non-repeatable read | Phantom | Lost update | Write skew |
| --- | --- | --- | --- | --- | --- |
| Read uncommitted | Possible | Possible | Possible | Possible | Possible |
| Read committed | No | Possible | Possible | Possible | Possible |
| Repeatable read (standard) | No | No | Possible | Possible | Possible |
| Snapshot isolation | No | No | No | Possible in some implementations | Possible |
| Serializable | No | No | No | No | No |

Implementation notes:

- PostgreSQL treats `READ UNCOMMITTED` as `READ COMMITTED`. Its `REPEATABLE READ`
  is snapshot isolation and prevents phantoms and lost updates by aborting one
  writer, but write skew remains possible. `SERIALIZABLE` uses serializable
  snapshot isolation and can abort with `40001`.
- InnoDB's default `REPEATABLE READ` uses consistent snapshots for reads and
  next-key locks for locking reads, which prevents phantoms for those reads;
  write skew is still possible.
- SQL Server's `READ COMMITTED` can use locking or row-versioning (RCSI); RCSI
  removes reader/writer blocking but permits non-repeatable reads.
- SQLite serialises writers. WAL gives readers a consistent snapshot while one
  writer proceeds; `BEGIN IMMEDIATE` avoids upgrade deadlocks.

Write skew example: two doctors each check that at least two doctors are on
call, then both go off call. Under snapshot isolation each saw two, and both
writes commit, leaving zero. A `SELECT ... FOR UPDATE` on a shared row, a
materialised constraint, or `SERIALIZABLE` prevents it.

Rules:

- Use the weakest level that preserves the invariant, and state the invariant.
- Retry serialization failures at the transaction boundary, not inside an
  arbitrary block.
- Keep transactions short. A transaction held open across a network call
  retains locks and old versions.
- Do not use a read replica for a read that must observe the current write.

## 5. Locking and deadlocks

| Lock mode | Blocks | Typical use |
| --- | --- | --- |
| Row exclusive / `FOR UPDATE` | Other writers of the row | Read-modify-write |
| Row share / `FOR SHARE` | Writers, not readers | Referential checks |
| Table lock | Depending on mode | DDL, bulk load |
| Advisory lock | Cooperative only | Application-level mutual exclusion |
| Gap / next-key (InnoDB) | Inserts into a range | Phantom prevention |

Deadlocks happen when two transactions acquire resources in opposite order.
Most engines detect them and abort one victim. Prevention beats retry:

- Acquire locks in a deterministic order (for example, sort ids before update).
- Keep the lock set small and the transaction short.
- Use one statement to update a set where possible; set-based updates acquire in
  a consistent plan order.
- Avoid user interaction inside a transaction.
- Retry the victim with jittered backoff, and make the transaction idempotent.

PostgreSQL diagnostic:

```sql
SELECT pid, wait_event_type, wait_event, state, query
FROM pg_stat_activity
WHERE wait_event_type = 'Lock';

SELECT * FROM pg_locks WHERE NOT granted;
```

## 6. Replication and failover

| Mode | Mechanism | Lag | Use |
| --- | --- | --- | --- |
| Physical streaming | WAL/redo blocks | Low | Full replica, failover |
| Logical | Decoded row changes | Higher | Selective replication, upgrades, CDC |
| Statement-based | SQL statements | Variable | Legacy MySQL; avoid for nondeterministic SQL |
| Multi-primary | Conflict resolution | Varies | Rare; requires a conflict model |

Replication is asynchronous by default. A commit acknowledged by the primary can
be lost on failover if it has not reached a synchronous standby. Decide the
durability contract explicitly:

- `synchronous_commit = on` with a synchronous standby gives zero-loss failover
  at the cost of commit latency and availability when the standby is down.
- Asynchronous replication gives lower latency and accepts a small data-loss
  window (RPO > 0).
- Read replicas serve stale data. For read-your-writes, route the user's reads to
  the primary until the replica reaches the write LSN, or use a session stickiness
  window.

Failover checklist: promote the most advanced replica, fence the old primary,
repoint the application through the service discovery layer, verify sequence and
identity state, and run a write/read smoke test. Split-brain is worse than
downtime; fencing is not optional.

## 7. Partitioning and sharding

Partitioning splits one logical table inside one database. Sharding splits data
across independent databases. Try partitioning first; it preserves transactions,
joins and operational simplicity.

| Signal | Prefer | Why |
| --- | --- | --- |
| Table too large for vacuum/backup window | Time or hash partitions | Maintenance becomes per-partition |
| Old data is cold | Range partitions + retention drop | Cheap deletion, smaller hot set |
| One tenant dominates | Tenant-aware partitioning | Isolate maintenance and cache |
| Write throughput exceeds one primary | Sharding or a distributed database | One primary has a ceiling |
| Cross-shard joins are rare and keyed by shard key | Sharding | Local joins stay cheap |
| Cross-shard transactions are common | Do not shard; partition or scale up | Distributed transactions are expensive |
| Regulatory data residency | Shard by region | Legal boundary is the shard boundary |

Shard key selection:

- High cardinality, stable, present in every important query.
- Avoid monotonically increasing keys that create a hot shard.
- Avoid keys that change; resharding is a migration project.
- Plan for rebalancing: consistent hashing or a directory service, not
  `hash(key) % N`.

## 8. Connection pooling

Each database connection costs memory and a backend process/thread. Applications
scale horizontally; databases do not scale connections linearly.

A common starting point for OLTP is:

```text
pool_size ≈ (CPU cores × 2) + effective_spindle_count
```

Treat it as a hypothesis, then measure. Size per application instance so that
`instances × pool_size` stays below the database's safe connection limit, with
headroom for migrations, monitoring and admin sessions.

| Pooler mode | Session state | Use | Caveat |
| --- | --- | --- | --- |
| Session pooling | Preserved | Legacy apps needing session state | Fewer multiplexing benefits |
| Transaction pooling | Not preserved | Most stateless web apps | Breaks prepared statements, temp tables, `SET`, advisory locks |
| Statement pooling | Not preserved | Very short autocommit queries | Most restrictive |

- Set pool acquisition timeouts and fail fast; an unbounded wait turns a slow
  database into a hung application.
- Do not hold a connection while doing network I/O or waiting on a user.
- Serverless functions need an external pooler; one connection per invocation
  exhausts the database under burst load.
- Monitor active, idle, waiting and max connections. Connection exhaustion
  usually appears as latency, not a clean error.

## 9. Migrations without downtime

Use expand/contract. A schema change is a sequence of independently deployable
steps, not one `ALTER TABLE`.

```text
1. Expand: add nullable column / new table / new index concurrently
2. Dual-write: application writes old and new shapes
3. Backfill: batched, resumable, throttled
4. Switch reads: verify parity, then read new shape
5. Contract: stop writing old shape, drop it in a later release
```

Rules:

- Every migration is forward-only in production; rollback is a new migration or
  a feature flag, not an edited history.
- Add columns as nullable or with a safe default; a volatile default can rewrite
  the table or hold a lock.
- Build indexes concurrently where supported. A plain `CREATE INDEX` blocks
  writes on a large table.
- Backfill in bounded batches with a sleep or a rate limit; one huge `UPDATE`
  creates lock queues, bloat and replication lag.
- Deploy code that tolerates both shapes before and after the schema change.
- Test on a restored production-sized copy, not an empty database.
- Record the schema version and the application version that owns it.

## 10. Backup, restore and point-in-time recovery

| Method | Restores to | Pros | Cons |
| --- | --- | --- | --- |
| Logical dump | A new cluster/version | Portable, selective | Slow restore, no PITR |
| Physical base backup + WAL | Exact time | Fast, PITR | Version/platform coupling |
| Snapshot | Volume point | Fast | Crash consistency requires care |
| Replica clone | Recent state | Fast | Inherits primary corruption |

Define RPO (acceptable data loss) and RTO (acceptable downtime) before choosing
tools. A backup that has never been restored is a hypothesis.

PostgreSQL:

```bash
pg_basebackup -D /backup/base -Ft -z -X stream -c fast
pg_dump -Fc -f app.dump appdb
pg_restore -d appdb_restore app.dump
```

SQLite:

```bash
sqlite3 app.db ".backup '/backup/app.db'"
sqlite3 app.db "VACUUM INTO '/backup/app-compact.db'"
sqlite3 app.db "PRAGMA integrity_check;"
```

Restore drills should verify row counts, constraints, sequence values,
extensions, roles and application smoke tests. Encrypt backups at rest and
restrict who can restore them; a backup is a copy of the data with the same
sensitivity.

## 11. Security and tenancy

- Least privilege: the application role owns no schema and cannot create roles;
  migrations run under a separate role.
- Row-level security for multi-tenant tables, with a policy that reads a
  session variable set by the connection layer. Test that a missing variable
  fails closed, not open.
- Parameterised queries everywhere. Dynamic identifiers (table/column names)
  cannot be parameters; allowlist them.
- Encrypt in transit and at rest; manage keys outside the database where
  possible.
- Audit privileged actions and failed logins; do not log row contents or
  secrets.
- Restrict `COPY`, file access and extension installation; these are common
  escalation paths.
- Separate tenant data physically when the contract requires it; logical
  isolation is not a substitute for a legal boundary.

## 12. Query optimisation method

1. **State the workload.** Query text, parameters, frequency, latency target.
2. **Measure.** `EXPLAIN (ANALYZE, BUFFERS)`, actual rows, buffers, timing.
3. **Compare estimates.** A misestimate points to statistics or predicate shape.
4. **Check the index.** Composite order, partial predicate, expression match.
5. **Reduce rows early.** Filter before joining; select only needed columns.
6. **Fix N+1.** Batch or join; do not hide it behind a cache.
7. **Consider schema.** A normalized model may need a derived read table.
8. **Re-measure.** Same data volume, same cache state, same concurrency.
9. **Watch the write side.** Every index and denormalisation has a cost.

Do not add an index to every slow query. An index that helps one report can
double write latency for the whole application. Measure the write path after the
change.

## 13. Materialised views and caching

- A materialised view is a stored query result with a refresh policy. It is stale
  by definition between refreshes; state that in the UI.
- Refresh concurrently where supported; a full refresh can lock readers.
- Incremental maintenance needs a change log or CDC; do not pretend a full
  refresh is incremental.
- Cache invalidation is the hard part. Key by the data version, not just the
  request, and set a TTL as a backstop.
- Never use a cache as the system of record. A cache miss must be recoverable.

## 14. Change data capture

CDC turns committed changes into an event stream. Two common designs:

| Design | Mechanism | Guarantee | Risk |
| --- | --- | --- | --- |
| Outbox | Application writes event row in the same transaction | At-least-once with a relay | Relay lag, duplicate delivery |
| Log-based CDC | Reads the WAL/binlog | Ordered per log | Schema coupling, slot lag, delete handling |

The outbox avoids the dual-write problem: the business row and the event commit
together. A relay publishes and marks sent; consumers deduplicate by event id.
Log-based CDC requires no application write but needs monitoring for slot lag,
retention and schema evolution. In both cases, consumers must be idempotent and
tolerate replays.

## 15. Full-text search

| Approach | Strength | Limit |
| --- | --- | --- |
| PostgreSQL `tsvector` + GIN | Transactional, one store, ranking | Language configuration, scale |
| SQLite FTS5 | Embedded, simple | Feature and scale limits |
| Elasticsearch / OpenSearch | Relevance, facets, scale | Separate system, eventual consistency |
| Meilisearch / Typesense | Fast typo-tolerant search | Narrower query model |

Rules:

- Normalise text and choose the language configuration deliberately; stemming
  differs by language.
- Rank and paginate; do not return 10,000 matches.
- Keep the search index derived, never authoritative. Rebuild it from the
  database.
- Monitor index freshness; a search that silently lags by an hour is a product
  bug.

## 16. Vector search

| Index | Build | Query knob | Tradeoff |
| --- | --- | --- | --- |
| Flat / exact | None | None | Perfect recall, linear scan |
| HNSW | Graph layers | `ef_search`, `m` | Fast, memory-heavy, build cost |
| IVF / IVFFlat | Cluster centroids | `nprobe`, `lists` | Smaller, recall depends on training |
| Product quantisation | Compressed codes | Re-rank depth | Memory saving, recall loss |

Measure recall against exact search on a representative sample, then choose the
latency point. Filtering by metadata can destroy graph connectivity; either
filter before the search with a partition-aware index or accept post-filter
recall loss. Embedding dimension and distance metric must match the model that
produced them; changing either invalidates the index.

## 17. Time-series data

- Partition by time, usually one partition per day/week/month; drop old
  partitions instead of deleting rows.
- Compress historical partitions; recent data stays uncompressed for writes.
- Pre-aggregate for dashboards; raw retention is shorter than rollup retention.
- Avoid high-cardinality labels in metrics systems; they explode index size.
- Use the right engine: TimescaleDB for PostgreSQL semantics, ClickHouse for
  scan-heavy aggregates, InfluxDB/Prometheus for metrics.

## 18. Embedded databases

SQLite is the default embedded relational engine: a single file, no server, full
SQL, transactions and WAL. It is the right choice for desktop and mobile app
data, tests and edge devices.

```sql
PRAGMA journal_mode = WAL;
PRAGMA foreign_keys = ON;      -- per connection
PRAGMA busy_timeout = 5000;
PRAGMA synchronous = NORMAL;   -- WAL: durable against app crash, not power loss
```

- One writer at a time. Keep write transactions short; use `BEGIN IMMEDIATE` for
  read-modify-write to avoid upgrade deadlocks.
- Do not put the database on a network filesystem; locking is unreliable.
- Migrate with `PRAGMA user_version` and ordered, idempotent steps.
- Back up with `.backup` or `VACUUM INTO`, not by copying a live WAL database.
- Enable foreign keys per connection; the default is off for compatibility.
- Use an encryption extension (SQLCipher-compatible) when data at rest is
  sensitive, and understand the key-management consequences.

## 19. Distributed databases

| System | Model | Consistency | Choose when |
| --- | --- | --- | --- |
| Cassandra / ScyllaDB | Wide-column, leaderless | Tunable quorum | Huge writes, known queries, multi-region |
| CockroachDB | Distributed SQL, Raft | Serializable | Global OLTP, strong consistency |
| Spanner-class | Distributed SQL, Paxos | External consistency | Regulated global systems with budget |
| MongoDB sharded | Document, sharded | Tunable read/write concern | Document model at scale |
| Vitess / Citus | Sharded PostgreSQL | Depends on topology | PostgreSQL semantics at scale |

Consensus costs latency: a write must reach a quorum across regions. Do not put
a global consensus database behind a latency-sensitive local interaction without
measuring the round trip. Design for locality: keep the data near the user and
make cross-region operations explicit.

## 20. Engine notes

| Engine | Storage/MVCC | Strengths | Watch |
| --- | --- | --- | --- |
| PostgreSQL | Heap + WAL, row versions, vacuum | Extensions, JSONB, RLS, logical replication | Per-connection process, vacuum/bloat, connection limits |
| SQLite | Single file, WAL or rollback journal | Embedded, zero-ops, full SQL | One writer, no network clients, weak ALTER |
| MySQL | InnoDB clustered PK, undo, buffer pool | Ubiquity, replication, online DDL | Clustered PK choice, `utf8mb4`, replication lag |
| MariaDB | InnoDB/Aria/ColumnStore | MySQL compatibility, Galera | Feature divergence, Galera conflict semantics |
| SQL Server | Clustered index/heap, version store | Tooling, Query Store, Always On | Licensing, tempdb contention, RCSI behaviour |
| MongoDB | BSON documents, WiredTiger | Flexible documents, horizontal scale | Multi-document invariants, schema discipline |
| Redis / Valkey | In-memory, RDB/AOF | Latency, counters, queues, sessions | Durability, memory eviction, single-threaded commands |
| DuckDB | Columnar, in-process | Analytical queries on files | Single writer, not a server |
| ClickHouse | MergeTree, columnar | Aggregations at scale | Mutations, joins, point updates |
| Cassandra | LSM, partitions | Write throughput, availability | Query-first modelling, tombstones, compaction |
| Elasticsearch | Lucene segments | Search relevance and facets | Not a primary store, refresh semantics |
| OpenSearch | Lucene segments (fork) | Same, open governance | Same operational cost |

## 21. Application-specific patterns

| Application | Pattern | Notes |
| --- | --- | --- |
| Desktop | SQLite WAL + local backups | One process owns writes; migrations on startup; encrypt if sensitive |
| Mobile | SQLite/Room/Core Data + sync | Local is source of truth; outbox and cursor sync; handle process death |
| Web/API | PostgreSQL primary + pooler + read replicas | Expand/contract migrations; tenant filter or RLS; idempotent writes |
| High-volume service | Partitioned tables, bounded pools, async jobs | Avoid long transactions; monitor lag and bloat |
| Analytics | OLTP + CDC into columnar store | Never run heavy scans on the primary |
| Multi-tenant SaaS | `tenant_id` everywhere + RLS | Test cross-tenant access explicitly |
| Regulated | Encryption, audit, residency | Physical separation may be required |

## 22. Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Query slow only in production | Stale stats, different plan, cache miss | Compare `EXPLAIN` on production-like data |
| Deadlocks under load | Opposite lock order or unindexed foreign key | Consistent order, indexes on FK columns, retry |
| Table and index bloat | Long transactions, vacuum lag | Find the oldest snapshot; tune autovacuum |
| Connection exhaustion | Pool per instance too large, leaked connections | Bound pools, timeouts, external pooler |
| Replica reads stale | Async lag | Read-your-writes routing or LSN wait |
| Thundering herd after cache expiry | Simultaneous recompute | Single-flight, jittered TTL, stale-while-revalidate |
| Migration locks the table | Non-concurrent index or rewrite | Expand/contract, concurrent index, batched backfill |
| Disk full during WAL growth | Unarchived WAL, replica slot lag | Monitor disk and slots; archive/retention policy |
| Corrupt SQLite after copy | Copied live WAL files | Use `.backup`/`VACUUM INTO`; run integrity check |
| Split-brain after failover | Old primary still writable | Fence the old primary before promotion |

## 23. Verification

SQLite (executed on this host, 3.54.1):

```bash
sqlite3 app.db "PRAGMA journal_mode=WAL; PRAGMA integrity_check;"
sqlite3 app.db "EXPLAIN QUERY PLAN SELECT ...;"
sqlite3 app.db ".stats" "SELECT count(*) FROM item;"
```

PostgreSQL (requires a server):

```sql
SELECT version();
EXPLAIN (ANALYZE, BUFFERS) SELECT ...;
SELECT * FROM pg_stat_activity WHERE state <> 'idle';
SELECT * FROM pg_stat_replication;
SELECT relname, n_dead_tup, last_autovacuum FROM pg_stat_user_tables;
SELECT indexrelname, idx_scan FROM pg_stat_user_indexes WHERE idx_scan = 0;
```

MySQL:

```sql
EXPLAIN ANALYZE SELECT ...;
SHOW ENGINE INNODB STATUS;
SELECT * FROM performance_schema.events_waits_current;
```

MongoDB:

```javascript
db.orders.find({ tenantId: "t1" }).explain("executionStats")
db.serverStatus().connections
```

What a pass proves: the query plan uses the intended access path, the invariant
holds under concurrent transactions, and a restore drill produces a working
database. What it does not prove: production-scale behaviour without a
production-sized dataset, or cross-region latency without a real deployment.

## 24. Sources

- PostgreSQL documentation: https://www.postgresql.org/docs/current/
- PostgreSQL isolation: https://www.postgresql.org/docs/current/transaction-iso.html
- PostgreSQL connection settings: https://www.postgresql.org/docs/current/runtime-config-connection.html
- SQLite WAL: https://sqlite.org/wal.html
- InnoDB: https://dev.mysql.com/doc/refman/8.4/en/innodb-storage-engine.html
- SQL Server relational engine: https://learn.microsoft.com/sql/relational-databases/
- MongoDB replication: https://www.mongodb.com/docs/manual/replication/
- ClickHouse MergeTree: https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/mergetree

Version-specific behaviour (isolation defaults, replication syntax, index
options) changes between major releases; check the installed server's
documentation with `SELECT version()` before relying on a detail.

## 25. Related

- `references/engineering/databases/databases.md` for schema design, engine choice and query basics.
- `references/engineering/databases/data-engineering.md` for pipelines, warehouses and CDC consumers.
- `references/engineering/networking/advanced-networking.md` for retries, timeouts and failure handling.
- `references/engineering/performance/performance.md` for measurement methodology and profiling.
