---
title: "Databases: modelling, indexes, transactions and engine choice"
topic: "engineering/databases/databases"
scope: "Relational schema design, indexing, query plans, isolation, migrations, pooling, backups and choosing among database engines"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://www.postgresql.org/docs/current/
  - https://www.postgresql.org/docs/current/transaction-iso.html
  - https://sqlite.org/docs.html
  - https://dev.mysql.com/doc/
  - https://learn.microsoft.com/en-us/sql/sql-server/
  - https://www.mongodb.com/docs/
  - https://redis.io/docs/latest/
related:
  - references/engineering/databases/data-engineering.md
  - references/languages/families/query-languages.md
  - references/engineering/performance/performance.md
  - references/application-types/backend-services/distributed-systems.md
---

# Databases

Most application data outlives the application code, the framework and often
the team. A schema decision is a multi-year commitment; an index decision is a
write-cost trade; a migration is a production change. This page covers the
mechanics that decide whether a database is fast, correct and recoverable, then
the engine-specific differences that matter when choosing one.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Choose the right kind of store](#choose-the-right-kind-of-store)
- [Relational modelling](#relational-modelling)
- [Indexes](#indexes)
- [Query planning](#query-planning)
- [Transactions and isolation](#transactions-and-isolation)
- [Migrations](#migrations)
- [Connection pooling](#connection-pooling)
- [Backups and recovery](#backups-and-recovery)
- [Replication and high availability](#replication-and-high-availability)
- [Partitioning and sharding](#partitioning-and-sharding)
- [Security](#security)
- [Engine profiles](#engine-profiles)
- [Worked schema](#worked-schema)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Designing a schema or reviewing one before it accumulates data.
- A query is slow at production scale but fast on a laptop.
- Choosing between PostgreSQL, SQLite, MySQL, a document store or an OLAP
  engine.
- Planning a migration that must run without downtime.
- Investigating deadlocks, bloat, replica lag or connection exhaustion.
- Designing backups you have not yet restored.

Query language syntax across dialects is in
`references/languages/families/query-languages.md`; pipeline storage is in
`references/engineering/databases/data-engineering.md`.

## Choose the right kind of store

| Store type | Examples | Fits | Does not fit |
| --- | --- | --- | --- |
| Relational OLTP | PostgreSQL, MySQL/MariaDB, SQL Server, Oracle | Transactions, joins, constraints, mixed read/write | Massive scan-heavy analytics on the primary |
| Embedded relational | SQLite | Local app data, tests, edge devices | Many concurrent writers over a network |
| Document | MongoDB, CouchDB | Nested, evolving documents; per-document access | Cross-document joins and strict multi-document invariants |
| Key-value / cache | Redis, Valkey, memcached | Sessions, counters, queues, hot reads | Durable system of record without a persistence plan |
| Wide-column | Cassandra, ScyllaDB | Huge write volume, known query patterns, multi-region | Ad-hoc queries, joins, strong multi-row transactions |
| Columnar OLAP | ClickHouse, DuckDB, Snowflake, BigQuery | Aggregations over large fact tables | Point updates and high-concurrency OLTP |
| Time-series | InfluxDB, TimescaleDB, Prometheus TSDB | Metrics with time-bounded queries | General relational modelling |
| Search | Elasticsearch, OpenSearch, Meilisearch | Full-text, facets, relevance ranking | Authoritative storage |
| Embedded KV/LSM | RocksDB, LevelDB, LMDB | Storage engine inside another system | Direct multi-process access |

The default should be a relational database until a measured workload proves it
wrong. Adding a second store adds a consistency problem, a backup problem and an
operational surface.

## Relational modelling

1. **Model entities and relationships, not screens.** A screen can join three
   tables; a table should not be shaped around one screen.
2. **Keys.** Use a stable primary key. Natural keys are meaningful but change;
   surrogate keys (identity, UUID) are stable. UUIDv4 is random and index-unfriendly;
   UUIDv7/ULID is time-ordered and much kinder to B-trees.
3. **Constraints are documentation the database enforces.** `NOT NULL`,
   `UNIQUE`, `CHECK`, foreign keys. Application bugs will eventually write bad
   data; constraints are the last line.
4. **Types.** `numeric`/`decimal` for money, never floating point. `timestamptz`
   for instants (store UTC), `date` for calendar dates, a separate `text` column
   for the user's time zone when it matters. `jsonb` for genuinely open
   attributes, not as an escape from schema design.
5. **Normalise until it hurts, denormalise with a reason.** Third normal form
   removes update anomalies; a materialised view or a duplicated column can be
   right for a read-heavy path, but it needs an owner and a refresh rule.
6. **Soft delete is a schema decision.** `deleted_at` keeps history but every
   query must filter it, unique constraints need partial indexes, and storage
   grows. Prefer a separate archive table when the data is cold.
7. **Tenancy.** Put `tenant_id` on every tenant-owned row, include it in
   indexes and foreign keys, and enforce it in the query layer (or with row-level
   security). A missing tenant filter is a data breach, not a bug.
8. **Audit and versioning.** If history matters, store immutable versions or an
   audit log written in the same transaction as the change.

## Indexes

An index trades write cost and space for read speed. Every index must be
justified by a query; unused indexes still slow inserts and consume cache.

| Index type | Use | Notes |
| --- | --- | --- |
| B-tree | Equality, range, sort, prefix `LIKE 'abc%'` | Default; supports multicolumn and ordering |
| Hash | Equality only | Rarely better than B-tree; no range or sort support |
| GIN | `jsonb`, arrays, full-text search | Larger, slower to update, fast containment |
| GiST | Ranges, geometry, nearest-neighbour | Extensible; operator-class dependent |
| BRIN | Huge append-only tables with physical correlation | Tiny, but only useful when data is ordered on disk |
| Partial | A hot subset (`WHERE status = 'open'`) | Smaller and cheaper; only used when the predicate matches |
| Covering / INCLUDE | Index-only scans | Adds columns to the leaf; watch size |

Rules that survive across engines:

- **Composite order matters.** An index on `(tenant_id, created_at)` serves
  `tenant_id = ? ORDER BY created_at`; an index on `(created_at, tenant_id)`
  does not serve the tenant filter well. Leftmost prefix rule.
- **Selectivity matters, but so does correlation.** An index on a boolean column
  is rarely useful; a partial index on the rare value is.
- **Functions hide indexes.** `WHERE lower(email) = ?` needs an expression index
  on `lower(email)`, not a plain index on `email`.
- **Implicit casts hide indexes.** `WHERE id = '42'` on a numeric column may
  cast the column and skip the index; match types.
- **Index-only scans need visibility information.** PostgreSQL needs the
  visibility map maintained by `VACUUM`; a bloated table will still hit the heap.
- **Write amplification is real.** Five indexes on a table mean five updates per
  insert. Measure insert throughput after adding indexes.

## Query planning

Use the engine's plan, not intuition:

```sql
EXPLAIN (ANALYZE, BUFFERS)
SELECT o.id, o.total_cents
FROM orders o
WHERE o.customer_id = $1
  AND o.created_at >= now() - interval '30 days'
ORDER BY o.created_at DESC
LIMIT 50;
```

Read the plan bottom-up:

| Node | What it means | When it is a problem |
| --- | --- | --- |
| Seq Scan | Reads the whole table | Large table with a selective filter |
| Index Scan | Walks the index, then the heap | Many random heap fetches |
| Index Only Scan | Answers from the index | Heap fetches mean the visibility map is stale |
| Bitmap Heap Scan | Collects matching pages, then reads them | Lossy bitmaps on large result sets |
| Nested Loop | For each outer row, probe the inner | Large outer × unindexed inner |
| Hash Join | Builds a hash of the smaller side | Spills to disk when memory is short |
| Merge Join | Sorted inputs merged | Sorting cost when inputs are unsorted |
| Sort / HashAggregate | Explicit sort or grouping | `work_mem` spill; check `Sort Method: external` |

Common causes of a bad plan:

- **Stale statistics.** Run `ANALYZE` (or the engine's equivalent) after a bulk
  load; autovacuum/auto-analyze may lag.
- **Parameter sniffing / generic plans.** A plan cached for a rare value can be
  wrong for a common one. Check whether the engine supports plan forcing or
  `plan_cache_mode`.
- **N+1 queries.** An ORM loads 50 orders and then one customer per order. Use a
  join, a batched loader, or `IN` with a bounded set.
- **Deep offset pagination.** `OFFSET 100000` walks and discards rows. Use keyset
  pagination on an indexed, unique sort key.
- **Wide `SELECT *`.** Reads and transfers columns the caller does not need, and
  defeats covering indexes.

## Transactions and isolation

ACID is a promise about a transaction, not about your application's side
effects. Understand what the engine actually provides.

| Isolation level | Dirty read | Non-repeatable read | Phantom | Write skew | Typical implementation |
| --- | --- | --- | --- | --- | --- |
| Read Uncommitted | Possible | Possible | Possible | Possible | Rarely implemented as such |
| Read Committed | No | Possible | Possible | Possible | Statement-level snapshot |
| Repeatable Read | No | No | Engine-dependent | Possible | Snapshot isolation |
| Serializable | No | No | No | No | SSI or range locks; may abort |

Engine notes:

- **PostgreSQL** defaults to Read Committed. Repeatable Read is snapshot
  isolation: it prevents non-repeatable reads and phantoms, but write skew is
  possible, and concurrent updates can fail with `could not serialize access due
  to concurrent update` (SQLSTATE 40001). Serializable uses SSI and also aborts
  on conflicts; applications must retry.
- **MySQL/InnoDB** defaults to Repeatable Read with consistent reads; locking
  reads use next-key locks, which prevent phantoms but can deadlock. Gap locks
  surprise people who expect row locks only.
- **SQL Server** defaults to Read Committed. Snapshot isolation and
  `READ_COMMITTED_SNAPSHOT` are opt-in and change locking behaviour.
  Serializable uses range locks.
- **Oracle** defaults to Read Committed; Serializable is snapshot isolation and
  can raise ORA-08177. Readers do not block writers.

Locking patterns:

```sql
-- Claim work without two workers taking the same row
SELECT id FROM jobs
WHERE status = 'queued'
ORDER BY id
FOR UPDATE SKIP LOCKED
LIMIT 10;

-- Fail instead of waiting
SELECT * FROM accounts WHERE id = $1 FOR UPDATE NOWAIT;

-- Optimistic concurrency
UPDATE documents
SET body = $2, version = version + 1
WHERE id = $1 AND version = $3;
```

Deadlocks happen when transactions acquire locks in different orders. Prevent
them by locking rows in a consistent order, keeping transactions short, and
retrying on the engine's deadlock error (PostgreSQL `40P01`, MySQL `1213`,
SQL Server 1205). Never retry a transaction that has already produced external
side effects unless those effects are idempotent.

## Migrations

A migration is a schema change plus a deployment, and the two are not atomic.
Use expand/contract:

1. **Expand:** add the new nullable column/table/index without breaking old code.
2. **Dual-write:** new code writes both old and new shapes.
3. **Backfill:** copy data in batches, throttled, resumable, idempotent.
4. **Switch reads:** deploy code that reads the new shape, keep writing both.
5. **Contract:** stop writing the old shape, then drop it in a later release.

Lock hazards:

- `CREATE INDEX` blocks writes on many engines; use `CREATE INDEX
  CONCURRENTLY` (PostgreSQL, and note it cannot run inside a transaction
  block) or the online-schema-change tool for MySQL.
- Adding a `NOT NULL` column with a default may rewrite the table on older
  engines; add it nullable, backfill, then add the constraint.
- `ALTER TABLE ... TYPE` often rewrites the table and holds a lock.
- Dropping a column is fast in metadata but breaks any code still selecting it.
- Foreign keys validate existing rows; add `NOT VALID` then `VALIDATE
  CONSTRAINT` in PostgreSQL to avoid a long lock.

Every migration needs a tested rollback or a forward-fix plan. A down migration
that drops a column loses data; prefer a compensating migration.

## Connection pooling

Each database connection costs memory and a backend process. Opening one per
request collapses under load.

- Size the pool from concurrency, not from the number of app instances:
  `connections ≈ cores × 2 + effective_spindles`, then measure. A pool of 10–20
  per instance is common; hundreds is usually a mistake.
- Total connections across all instances must stay below the database's
  `max_connections` with headroom for admin and replication.
- PgBouncer modes: session (one server connection per client session),
  transaction (returned after each transaction), statement (returned after each
  statement). Transaction mode breaks session state: `SET`, advisory locks,
  `LISTEN`, and some prepared-statement behaviour. Test the application, not
  just the connection.
- Serverless functions multiply connections. Use a proxy/pooler designed for it,
  or a database API that pools server-side.
- Set a short `idle_in_transaction_session_timeout` and a statement timeout so a
  leaked transaction cannot hold locks forever.

## Backups and recovery

A backup that has never been restored is a hypothesis. Define RPO (how much data
you can lose) and RTO (how long recovery may take), then test against them.

- **Logical dump:** `pg_dump`/`mysqldump`; portable, slow for large databases,
  consistent only with the right snapshot flags.
- **Physical base backup + WAL/binlog archiving:** point-in-time recovery to a
  timestamp. This is the production default for PostgreSQL and MySQL.
- **Snapshots:** fast, but crash-consistent only if the storage and database are
  coordinated; test the restore path.
- **Verification:** restore into a separate instance, run `pg_verifybackup`,
  compare row counts and a checksum of a key table, and record the time taken.
- **Retention:** keep enough history to cover the longest undetected corruption,
  not just the last 24 hours.
- **Encryption and access:** backups contain the same data as the database;
  encrypt at rest and restrict who can restore.

## Replication and high availability

- Streaming replication ships WAL/binlog to a replica. Asynchronous replication
  is the default and can lose recent transactions on failover; synchronous
  replication waits for a replica acknowledgement and costs latency.
- Monitor lag (`pg_stat_replication`, `SHOW REPLICA STATUS`, performance
  counters). A read replica that is 30 seconds behind will serve stale data.
- Failover needs a quorum or an external orchestrator to avoid split brain. Use
  a proven operator (Patroni, CloudNativePG, managed service) before writing
  your own.
- Fencing: a demoted primary must stop accepting writes. A VIP move alone does
  not stop the old process.
- Test failover under load, and test what the application does when the primary
  is briefly unavailable (connection errors, retries, read-only mode).

## Partitioning and sharding

Partition a single table when it is too large to vacuum, index or scan
efficiently. Partition by time (range) for append-only data, by tenant hash for
even distribution, or by list for a small set of categories.

- Queries must include the partition key, or the planner scans every partition.
- Too many partitions increases planning time; keep it in the tens to low
  hundreds per table.
- Unique constraints must include the partition key.
- Sharding across servers is an application-level decision; see
  `references/application-types/backend-services/distributed-systems.md`.

## Security

- **Least privilege:** the application role gets DML on its schema, not
  superuser, not `CREATE ROLE`. Migrations use a separate role.
- **Row-level security** (PostgreSQL, SQL Server) can enforce tenant isolation
  in the database, but only if the application sets the session variable
  correctly and cannot bypass it.
- **Injection:** parameterised statements for values; allow-list identifiers
  (table/column names) because placeholders cannot bind them.
- **Encryption:** TLS in transit; encryption at rest for volumes and backups.
  Application-level encryption for fields that must not be visible to DBAs,
  with key management outside the database.
- **Audit:** log DDL, privilege changes and access to sensitive tables. Do not
  log full row values by default.
- **Dangerous defaults:** `SECURITY DEFINER` functions need a fixed
  `search_path`; public schemas should not be writable by all users.

## Engine profiles

| Engine | Model | Strengths | Constraints |
| --- | --- | --- | --- |
| PostgreSQL | Relational, MVCC | Extensions, JSONB, rich indexing, strong SQL, logical replication | Vacuum/bloat; connection per backend; major upgrades need planning |
| SQLite | Embedded relational | Zero administration, single file, excellent for local/edge | One writer at a time; no network access; WAL still local |
| MySQL / MariaDB | Relational, InnoDB | Ubiquitous, replication ecosystem, good read performance | Dialect quirks; DDL locking; MariaDB/MySQL divergence |
| SQL Server | Relational, T-SQL | Integration with Windows/.NET, strong tooling, columnstore | Licensing cost; Windows-first operational assumptions |
| Oracle | Relational, PL/SQL | Mature HA, partitioning, enterprise features | Licensing complexity and cost; dialect lock-in |
| MongoDB | Document | Flexible documents, horizontal sharding, aggregation | Multi-document transactions are recent and costlier; schema discipline is on you |
| Redis / Valkey | In-memory KV | Sub-millisecond reads, data structures, streams | Memory cost; persistence is not a substitute for a database |
| DuckDB | In-process columnar | Fast analytical SQL over Parquet/CSV, no server | Single-process; not a concurrent OLTP store |
| RocksDB | Embedded LSM KV | High write throughput, tunable compaction | You build the data model, queries and backups |
| LevelDB | Embedded LSM KV | Simple, small | Limited features; not for concurrent processes |
| InfluxDB | Time-series | Retention policies, downsampling, metrics queries | High-cardinality series are expensive |
| TimescaleDB | PostgreSQL extension | Time partitioning plus full SQL | Extension upgrade and tuning |
| ClickHouse | Columnar OLAP | Extreme aggregation throughput, compression | Batch inserts, limited updates, eventual replication |
| Cassandra | Wide-column | Linear write scaling, multi-region, tunable consistency | Query-first modelling, no joins, compaction operations |
| Elasticsearch / OpenSearch | Inverted index | Full-text, facets, relevance | Near-real-time refresh, not a system of record |

## Worked schema

```sql
CREATE TABLE customers (
  id          uuid PRIMARY KEY,
  email       text NOT NULL,
  created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX customers_email_key ON customers (lower(email));

CREATE TABLE orders (
  id           uuid PRIMARY KEY,
  customer_id  uuid NOT NULL REFERENCES customers (id),
  status       text NOT NULL CHECK (status IN ('pending','paid','shipped','cancelled')),
  total_cents  bigint NOT NULL CHECK (total_cents >= 0),
  created_at   timestamptz NOT NULL DEFAULT now(),
  updated_at   timestamptz NOT NULL DEFAULT now()
);

-- Serves "this customer's recent orders", the dominant query.
CREATE INDEX orders_customer_created_idx
  ON orders (customer_id, created_at DESC);

-- Serves the operations queue without indexing every order.
CREATE INDEX orders_pending_idx
  ON orders (created_at)
  WHERE status = 'pending';

CREATE TABLE order_items (
  order_id   uuid NOT NULL REFERENCES orders (id) ON DELETE CASCADE,
  line_no    int  NOT NULL,
  sku        text NOT NULL,
  quantity   int  NOT NULL CHECK (quantity > 0),
  unit_cents bigint NOT NULL CHECK (unit_cents >= 0),
  PRIMARY KEY (order_id, line_no)
);
```

Keyset pagination that stays fast:

```sql
SELECT id, status, total_cents, created_at
FROM orders
WHERE customer_id = $1
  AND (created_at, id) < ($2, $3)   -- last row of the previous page
ORDER BY created_at DESC, id DESC
LIMIT 50;
```

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Query fast locally, slow in production | Different plan, stale stats, more data | `EXPLAIN (ANALYZE, BUFFERS)`, `ANALYZE`, check indexes |
| Deadlocks under load | Inconsistent lock order or gap locks | Short transactions, fixed order, retry on deadlock |
| Connections exhausted | Pool too large or leaked transactions | Pooler, timeouts, fix leaks, lower pool size |
| Table and indexes grow without bound | Dead tuples / bloat, no vacuum | Autovacuum tuning, `VACUUM`, check long transactions |
| Replica reads stale data | Asynchronous replication lag | Read-your-writes routing, monitor lag |
| Disk full during write | WAL/binlog/temp files, no retention | Monitor, archive, set retention, add space |
| Migration locks the table | Non-concurrent index or rewrite | Expand/contract, online DDL, maintenance window |
| Backup restore fails | Untested backup, missing WAL, version mismatch | Restore drills, verify checksums, test the version |
| Slow `OFFSET` pagination | Scanning and discarding rows | Keyset pagination on an indexed unique key |
| Injection through an identifier | Concatenated table/column name | Allow-list identifiers; parameterise values |

## Verification

```bash
# PostgreSQL: plan, locks, replication, bloat estimate
psql "$DATABASE_URL" -c "EXPLAIN (ANALYZE, BUFFERS) SELECT ...;"
psql "$DATABASE_URL" -c "SELECT pid, state, wait_event_type, query FROM pg_stat_activity;"
psql "$DATABASE_URL" -c "SELECT client_addr, state, sent_lsn, replay_lsn FROM pg_stat_replication;"
psql "$DATABASE_URL" -c "SELECT relname, n_live_tup, n_dead_tup FROM pg_stat_user_tables ORDER BY n_dead_tup DESC LIMIT 10;"

# SQLite: integrity and query plan
sqlite3 app.db "PRAGMA integrity_check;"
sqlite3 app.db "EXPLAIN QUERY PLAN SELECT * FROM orders WHERE customer_id = 42;"

# MySQL: plan and InnoDB status
mysql -e "EXPLAIN ANALYZE SELECT ...;"
mysql -e "SHOW ENGINE INNODB STATUS\G"

# Backup restore rehearsal (PostgreSQL)
pg_restore --clean --if-exists -d "$RESTORE_URL" backup.dump
psql "$RESTORE_URL" -c "SELECT count(*) FROM orders;"
```

Test the failure paths, not only the happy query: kill a session holding a
lock, restore a backup into a fresh instance, promote a replica, and run the
application against a read-only primary.

## Sources

- PostgreSQL documentation: https://www.postgresql.org/docs/current/
- PostgreSQL transaction isolation:
  https://www.postgresql.org/docs/current/transaction-iso.html
- SQLite documentation: https://sqlite.org/docs.html
- MySQL reference manual: https://dev.mysql.com/doc/
- SQL Server documentation: https://learn.microsoft.com/en-us/sql/sql-server/
- MongoDB documentation: https://www.mongodb.com/docs/
- Redis documentation: https://redis.io/docs/latest/

## Related

- `references/engineering/databases/data-engineering.md` — analytical storage and pipelines.
- `references/languages/families/query-languages.md` — SQL dialects and query languages.
- `references/engineering/performance/performance.md` — measuring query and system performance.
- `references/application-types/backend-services/distributed-systems.md` — replication, outbox and
  consistency across services.
