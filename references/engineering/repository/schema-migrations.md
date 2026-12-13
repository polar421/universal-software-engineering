---
title: "Schema migrations: expand, backfill, switch, contract"
topic: "engineering/repository/schema-migrations"
scope: "How to change a live database schema and the code that uses it without downtime, data loss or an untested rollback"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.postgresql.org/docs/current/sql-altertable.html
  - https://www.postgresql.org/docs/current/sql-createindex.html
  - https://www.postgresql.org/docs/current/explicit-locking.html
  - https://www.postgresql.org/docs/current/routine-vacuuming.html
  - https://martinfowler.com/bliki/ParallelChange.html
  - https://github.com/github/gh-ost
  - https://docs.percona.com/percona-toolkit/pt-online-schema-change.html
related:
  - references/engineering/databases/advanced-databases.md
  - references/application-types/backend-services/distributed-systems.md
  - references/engineering/repository/service-architecture.md
  - references/engineering/repository/change-workflow.md
---

# Schema migrations

A schema migration is not a file that changes a table. It is a coordinated change
to three things that are deployed separately: the stored data, the code that
reads and writes it, and the version of the application that is allowed to run.
The database usually commits before the new code is on every host, and the old
code keeps running after the migration file has finished. A migration is safe
only when every intermediate combination of old and new code, old and new schema,
and partially backfilled data behaves correctly.

This page is the repository-level procedure. Engine mechanics and lock modes are
in `references/engineering/databases/advanced-databases.md`; distributed consistency and the outbox are
in `references/application-types/backend-services/distributed-systems.md`. Read those when the question is
how a particular engine implements a lock, or how to publish a change event.

## Contents

- [When to use this page](#when-to-use-this-page)
- [When not to use this page](#when-not-to-use-this-page)
- [The invariant](#the-invariant)
- [Workflow](#workflow)
- [Decision tables](#decision-tables)
- [Worked example: rename `customers.name` to `display_name`](#worked-example-rename-customersname-to-display_name)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Renaming, splitting, merging or retyping a column that has production readers.
- Adding a `NOT NULL` constraint, foreign key or unique index to a populated table.
- Backfilling a new column from existing rows, another service or an event stream.
- Moving a table or aggregate to another service, schema or database.
- Planning a deploy where migration and application rollout cannot be atomic.
- Designing the rollback story before the destructive step is approved.
- Reviewing a migration that claims to be "zero downtime" without evidence.

## When not to use this page

- A disposable local database with no data to preserve. Run the migration and
  move on; the ceremony is not the point.
- A schema change that is already compatible in both directions and has no data
  movement: adding a nullable column that old code ignores is one deploy step.
- A pure index or statistics change with no contract change: use the engine's
  online operation and verify lock behaviour, but you do not need four phases.
- A cross-service data move that is really an architecture change. Use
  `references/engineering/repository/service-architecture.md` for ownership and cutover,
  and return here for the data phases.

## The invariant

At every moment, for every row:

1. The old code can read and write the old shape.
2. The new code can read and write the new shape, including rows the old code
   wrote after the backfill cursor passed.
3. No reader sees a value that is half-migrated and interprets it as complete.
4. A rollback of the application does not require a rollback of the database.

If (1) or (2) is false, the migration is a coordinated outage, not an online
migration. That may be acceptable, but it must be scheduled and stated, not
discovered during the deploy.

## Workflow

### 1. Classify the change

Write down the change in terms of compatibility, not SQL:

| Change | Expand step | Contract step | Data risk |
| --- | --- | --- | --- |
| Add nullable column | `ADD COLUMN ... NULL` | none, or add default later | none |
| Add `NOT NULL` column | add nullable, backfill, validate | `SET NOT NULL` | rows written during backfill |
| Rename column | add new, dual-write, backfill, switch reads | drop old after drain | old writer after backfill |
| Change type | add new column, convert, dual-write, switch | drop old | precision, truncation, time zone |
| Split table | create new tables, dual-write, backfill | stop old writes, drop old | cross-row invariants |
| Add unique index | create index concurrently, dedupe first | enforce uniqueness | duplicate keys, failed build |
| Add foreign key | add `NOT VALID`, validate later | validate constraint | orphan rows |
| Move to another service | new owner + API/events, dual-run | remove old reads/writes | split-brain ownership |

A change that is compatible in both directions can be one step. A destructive
change is always at least two: stop using the old shape, wait longer than the
longest possible old process, then remove it.

### 2. Establish the compatibility window

Answer these before writing SQL:

- How long can an old application instance live after the deploy starts? Include
  rolling updates, autoscaling, queued jobs, batch workers, serverless cold
  starts, desktop clients and cached mobile sessions.
- What is the longest transaction or replication delay that can still be running?
- Which readers exist outside this repository: analytics, exports, reporting,
  a second service, a customer's SQL client?
- What is the maximum acceptable lock wait for the busiest table?

The compatibility window is the maximum of those lifetimes, not the deploy
duration. If you cannot bound it, do not drop the old shape; keep it until you
can observe that no old reader exists.

### 3. Write the expand migration

The expand step must be additive and safe to run while old code is serving.

- Add columns as nullable, or with a constant default the engine can store as
  metadata. A volatile default may rewrite the table or take a strong lock.
- Create indexes with the engine's online form (`CREATE INDEX CONCURRENTLY` in
  PostgreSQL; `ALGORITHM=INPLACE, LOCK=NONE` in MySQL where supported). A
  concurrent build can fail and leave an invalid index; check for it and retry
  deliberately.
- Add foreign keys as `NOT VALID` first, then validate in a separate step. The
  validation scans the table but takes a weaker lock than adding and checking in
  one statement.
- Do not combine a long backfill with a lock-taking DDL statement in one
  transaction. The transaction holds every lock until the end.
- Make the migration runner record a checksum and a version. An edited migration
  that has already run is a different migration; refuse it rather than guessing.

```sql
-- Expand: no table rewrite, no long exclusive lock.
ALTER TABLE customers
  ADD COLUMN display_name text;

-- Separate statement, outside a transaction on PostgreSQL.
CREATE INDEX CONCURRENTLY customers_display_name_idx
  ON customers (display_name);

-- Foreign key without scanning under an exclusive lock.
ALTER TABLE orders
  ADD CONSTRAINT orders_customer_fk
  FOREIGN KEY (customer_id) REFERENCES customers (id) NOT VALID;

ALTER TABLE orders VALIDATE CONSTRAINT orders_customer_fk;
```

The exact lock is engine- and version-specific. Verify it on the engine and
version you run, on a restored copy with production-like size and traffic. A
statement that is instant on an empty table can queue behind a long transaction
and block every later request.

### 4. Dual-write inside one transaction

Deploy code that writes both shapes before any backfill depends on the new one.

```text
BEGIN
  INSERT INTO customers (name, display_name, ...)
  VALUES (:name, :display_name, ...);
  -- or: UPDATE both columns in the same row version
COMMIT
```

Rules:

- Both writes belong to the same local transaction. If they are two databases,
  use an outbox and a consumer; a bare dual write can commit one side and fail
  the other.
- The new value may be derived, but derivation must be deterministic and
  versioned. If the rule changes later, rows backfilled under the old rule are
  not wrong; they are a different generation and need a second pass.
- Do not let the old code write only the old column after the backfill starts.
  That row can be overwritten by a stale backfill or become invisible to the new
  reader. Either keep dual-write until the old writer is gone, or filter the
  backfill by a monotonic version/updated timestamp.
- Record which generation wrote a row when derivation can change. A
  `schema_generation` or `updated_at` guard is cheaper than reconciling later.

### 5. Backfill in resumable batches

A backfill is a data pipeline with a cursor, not one `UPDATE`.

```sql
-- One batch. The cursor is the last id processed, not an offset.
WITH batch AS (
  SELECT id
  FROM customers
  WHERE display_name IS NULL
  ORDER BY id
  LIMIT 1000
  FOR UPDATE SKIP LOCKED
)
UPDATE customers c
SET display_name = COALESCE(NULLIF(trim(c.name), ''), 'unknown'),
    schema_generation = 2
FROM batch b
WHERE c.id = b.id
  AND c.display_name IS NULL;
```

Persist the high-water mark only after the batch commits. On restart, resume
from the mark and re-scan for nulls; the `IS NULL` predicate makes the operation
idempotent. If new rows can arrive with nulls, run a second pass or have the
writer populate the column; a one-shot backfill cannot see writes that happen
after it finishes.

Operational rules:

- Bound batch size by rows and by time. A batch that takes longer than the
  replica lag budget is too large.
- Throttle with a measured sleep or a token bucket. Do not rely on `LIMIT` alone
  when each row triggers a large index update.
- Watch replication lag, lock waits, deadlocks, transaction ID age and disk
  growth. Stop on the first sustained breach.
- Never use `OFFSET` on a large, changing table: it scans and skips, and rows can
  move between batches.
- Keep the backfill code in the repository and rerunnable. A one-off script in a
  terminal is not evidence that the production data was migrated.

### 6. Switch reads behind an observation gate

Do not switch reads merely because the backfill reported zero nulls. Require:

- null count is zero for the reader's predicate, or the reader has an explicit
  fallback;
- a sample (or a full shadow comparison) shows old and new values agree within
  the documented tolerance;
- the new read path has been exercised in production with the old path still
  authoritative, so latency and error rates are known;
- the switch is a flag or a deploy that can be reverted without a schema change.

```text
read customer:
  if display_name is not null:
      return display_name
  else:
      return name            # compatibility fallback
```

Keep the fallback for at least the compatibility window. A fallback that is
deleted in the same deploy as the switch has no rollback value.

### 7. Contract only after the drain

The contract step removes the old shape. It is safe only when:

1. No old application version can still write the old column.
2. No external reader depends on it.
3. A backup or a reversible rename exists for the agreed retention period.
4. The removal is a separate deploy from the read switch, with time to observe.

Prefer a reversible rename (`name` to `name_deprecated_20261205`) over an
immediate `DROP COLUMN` when the engine supports it cheaply. The rename keeps the
data available for a restore or a compatibility view while making accidental use
visible in code review and query logs. Drop it in a later release.

For a `NOT NULL` contract, validate the constraint before setting it. On
PostgreSQL, `ALTER TABLE ... VALIDATE CONSTRAINT` scans under a weaker lock;
`SET NOT NULL` can then avoid a second full scan in recent versions. Confirm the
behaviour for your version rather than assuming.

### 8. Verify, then record

Run checks that can fail for the reasons the migration can fail:

| Check | What it proves | What it does not prove |
| --- | --- | --- |
| Row counts before/after | no rows vanished | values are correct |
| Null count for new column | backfill covered known rows | future writes populate it |
| Per-bucket checksum of old vs derived new | broad value parity | business meaning |
| Sampled full-row diff | exact equality on the sample | tail cases |
| Constraint validation | no orphans/duplicates now | concurrent inserts later |
| Shadow read comparison | runtime path agrees | rare branches not exercised |
| Restore rehearsal | backup is usable | recovery time objective |
| Query plan check | index is used | production data distribution |

Record the schema version, migration checksums, application version, backfill
generation, row counts and verification queries in the change record. "The
migration ran" is not a verification result.

## Decision tables

### Strategy by table size and engine

| Situation | Preferred approach | Avoid |
| --- | --- | --- |
| Small table, short lock acceptable | direct DDL in a maintenance window | pretending it is online |
| Large PostgreSQL table, additive column | `ADD COLUMN` nullable; `CREATE INDEX CONCURRENTLY` | one transaction with backfill |
| Large MySQL table, in-place change supported | `ALGORITHM=INPLACE, LOCK=NONE` after checking | assuming every `ALTER` is online |
| Change not supported online | external online-schema tool (gh-ost, pt-osc) or shadow table | running a blocking `ALTER` on the primary |
| Rename with many readers | expand/contract, never in-place rename | renaming and deploying together |
| Type change with lossy conversion | new column + converter + shadow compare | `USING` cast without a diff |
| Cross-service move | new owner API/events, dual-run, reconcile | both services writing the same tables |

External online-schema tools are not magic: they create a shadow table, copy
rows, and replay triggers or binlog events. They add load, need disk space, and
can fail on tables without a suitable key. Test the tool's cutover and abort path
on a copy.

### Rollback choices

| Phase reached | Rollback action | Data consequence |
| --- | --- | --- |
| Expand only | stop deploying; leave nullable column | none, unused column |
| Dual-write + backfill | revert code; keep both columns | new column may be stale |
| Read switch | flip flag back to old read | none if old column still maintained |
| Contract (rename) | rename back, deploy old reader | possible gap for writes after switch |
| Contract (drop) | restore backup or forward-fix | data loss between backup and restore |
| Cross-service move | route back to old owner; reconcile | writes during cutover need merge |

A rollback plan that depends on restoring a production backup is a data-loss
plan with a recovery time. Prefer keeping the old shape until the new path has
survived a full business cycle.

### Deploy ordering

| Deploy | Schema | Application | Must be true before next step |
| --- | --- | --- | --- |
| 1 | expand (nullable/additive) | old code still works | migration applied on every replica |
| 2 | none | dual-write + backfill job | new writes populate both shapes |
| 3 | none | read switch with fallback | parity and latency observed |
| 4 | contract (rename/drop) | stop writing old shape | old versions drained, backup taken |
| 5 | none | remove fallback and dead code | contract observed for retention window |

Never invert steps 1 and 2. Code that writes a column before the migration has
run fails on every instance that receives the new version first. In a rolling
deploy, that is guaranteed to happen.

## Worked example: rename `customers.name` to `display_name`

The application has a `customers` table, a read API, a write API and a nightly
export. The old column is `name`; the new one is `display_name`. The business
wants a rename without a maintenance window and with a tested rollback.

### Phase 0: baseline and rehearsal

```text
- Restore a production-sized snapshot into staging.
- Record row count, null count, table and index sizes, and the 99th percentile
  query latency for the customer read path.
- Capture the query plans for the read, write and export queries.
- Run the full migration on the copy under production-like write load.
- Measure lock wait, replication lag (if any), backfill duration and disk growth.
```

Exit criterion: the rehearsal completes with no lock wait above the agreed
budget, no replication lag above the budget, and verification queries pass.

### Phase 1: expand

```sql
ALTER TABLE customers ADD COLUMN display_name text;
CREATE INDEX CONCURRENTLY customers_display_name_idx ON customers (display_name);
```

Deploy the migration alone. Old code ignores the column. The write path is
unchanged. Check that the index is valid:

```sql
SELECT indexrelid::regclass, indisvalid
FROM pg_index
WHERE indrelid = 'customers'::regclass;
```

If the concurrent build failed, drop the invalid index and retry in a new
migration; do not edit the applied file.

### Phase 2: dual-write and backfill

Application version N+1 writes both columns in one transaction:

```text
on create:
  display_name = normalize(name)
  INSERT (name, display_name) VALUES (name, display_name)

on update:
  display_name = normalize(name)
  UPDATE SET name = :name, display_name = :display_name
  WHERE id = :id
```

The backfill runs as a separate job, in batches, with a durable cursor. It only
fills rows where `display_name IS NULL` and does not overwrite a non-null value:

```sql
UPDATE customers
SET display_name = COALESCE(NULLIF(trim(name), ''), 'unknown')
WHERE id BETWEEN :low AND :high
  AND display_name IS NULL;
```

Verification after the backfill:

```sql
SELECT count(*) AS missing
FROM customers
WHERE display_name IS NULL;

SELECT count(*) AS mismatched
FROM customers
WHERE display_name IS DISTINCT FROM
      COALESCE(NULLIF(trim(name), ''), 'unknown');
```

The second query is only valid while the old column is still authoritative and
the normalization rule has not changed. Record the rule version with the result.

### Phase 3: switch reads

Deploy version N+2. The read path prefers `display_name` and falls back to `name`.
The export uses the same selector. Shadow-compare a sample: for 10,000 random
customers, compare the API response from the old and new selectors. Investigate
every mismatch; do not waive a class of mismatches without a written reason.

Rollback for this phase is a flag flip to the old selector. The old column is
still dual-written, so no data is lost.

### Phase 4: stop writing old, then contract

After every old application instance and batch worker is drained, deploy version
N+3 that writes only `display_name`. Keep reading with fallback. Wait one
retention window. Then, in a separate migration, rename the old column:

```sql
ALTER TABLE customers RENAME COLUMN name TO name_deprecated_20261205;
```

Do not drop it yet. The rename makes old queries fail visibly while the data
remains restorable. After the agreed retention and a backup, drop the column in
a later release. If the rename itself is too risky for external readers, keep the
column and remove it only when the reader inventory is empty.

### Rollback by phase

| Phase | Action | Verification |
| --- | --- | --- |
| 1 expand | leave column; revert code | old queries unaffected |
| 2 dual-write | revert code; stop backfill | old reads still correct; new column ignored |
| 3 read switch | flip flag to old selector | API responses match pre-switch baseline |
| 4 rename | rename back; deploy old selector | no writes were accepted on the new-only path |
| 4 drop | restore backup or forward-fix | row count and checksum match the backup point |

The dangerous transition is phase 4. Once the old column is dropped, application
rollback cannot restore data. That is why the drop is a separate, late, backed-up
step, not part of the same deploy as the read switch.

## Failure cases

| Failure | Mechanism | Detection | Prevention |
| --- | --- | --- | --- |
| Long lock blocks the site | DDL waits behind a long transaction, then queues every later query | lock wait spike, request timeouts | short `lock_timeout`, online DDL, run in a controlled window |
| Backfill overwrites a newer write | backfill reads an old snapshot, writes after the user updated the row | value mismatch, audit log | `IS NULL` guard, version/updated_at predicate, dual-write first |
| Deploy before migration | new code expects a column that is not on every replica | `undefined column` errors during rolling deploy | expand first; code tolerates absence |
| Drop too early | old instances or external readers still select the column | errors, broken exports | compatibility window, query logs, rename before drop |
| Index build fails silently | concurrent build leaves an invalid index | `indisvalid = false`, slow queries | check validity, retry as a new migration |
| Backfill saturates I/O | unbounded batch or no throttle | replica lag, disk queue, latency | batch size + rate limit + stop conditions |
| Transaction ID age grows | long-lived transaction or idle-in-transaction during migration | `datfrozenxid` age, autovacuum warnings | short transactions, monitor age, avoid idle-in-transaction |
| Duplicate keys block unique index | existing duplicates discovered at build time | build failure | dedupe/repair first, then build |
| Checksum gives false confidence | checksum covers only a sample or ignores normalization | mismatches found later | document coverage, use per-bucket + sampled full rows |
| Rollback never rehearsed | backup is corrupt or restore takes hours | restore drill fails | restore into staging, measure RTO/RPO |

Two more failures deserve their own names:

**The irreversible default.** Adding a `NOT NULL` column with a default that the
engine must evaluate per row can rewrite a large table and hold a lock for the
whole rewrite. Add it nullable, backfill, validate, then set the default and
constraint in separate steps. Check the engine version: some engines optimize
constant defaults, some do not.

**The invisible second writer.** A reporting job, a trigger, a stored procedure
or another service writes the old column after the application has switched.
The backfill's null check does not see it, and the new reader ignores it. Find
every writer with query logs, triggers and repository search before declaring the
old shape dead.

## Validation checklist

Before the change:

- [ ] The change is classified and has an expand and, if destructive, a contract.
- [ ] The compatibility window is written down, including jobs, clients and
      external readers.
- [ ] The migration was rehearsed on a restored production-sized copy.
- [ ] The lock mode, expected duration and lock timeout were measured.
- [ ] The backfill has a cursor, batch size, throttle and stop conditions.
- [ ] Dual-write is in one transaction, or uses an outbox across databases.
- [ ] Verification queries are written and have expected results.
- [ ] Rollback per phase is documented, including its data consequence.
- [ ] The destructive step is separate, delayed and backed up.

After each phase:

- [ ] Migration checksum/version is recorded on every environment.
- [ ] Old and new code both work against the current schema.
- [ ] Error rate, latency, lock waits, replication lag and disk growth are normal.
- [ ] Backfill progress is durable and resumable.
- [ ] Null/mismatch counts are within the documented threshold.
- [ ] No unexpected writer is still touching the old shape.
- [ ] The next phase's entry condition is observed, not assumed.

After contract:

- [ ] Old application versions are drained.
- [ ] External readers are migrated or explicitly retired.
- [ ] The backup/restore point is recorded.
- [ ] The old shape is renamed or dropped in a separate release.
- [ ] Fallback code is removed only after the retention window.
- [ ] The change record links the migration, code versions and verification.

## Sources

- PostgreSQL, `ALTER TABLE` (lock levels and table rewrites):
  https://www.postgresql.org/docs/current/sql-altertable.html
- PostgreSQL, `CREATE INDEX` (concurrent builds):
  https://www.postgresql.org/docs/current/sql-createindex.html
- PostgreSQL, explicit locking:
  https://www.postgresql.org/docs/current/explicit-locking.html
- PostgreSQL, routine vacuuming and transaction ID age:
  https://www.postgresql.org/docs/current/routine-vacuuming.html
- Martin Fowler, ParallelChange (expand/contract):
  https://martinfowler.com/bliki/ParallelChange.html
- GitHub, gh-ost (triggerless online schema migration):
  https://github.com/github/gh-ost
- Percona, pt-online-schema-change:
  https://docs.percona.com/percona-toolkit/pt-online-schema-change.html

## Related

- `references/engineering/databases/advanced-databases.md` for engine anatomy, isolation, locking,
  replication and query plans.
- `references/application-types/backend-services/distributed-systems.md` for outbox, idempotency and
  cross-service consistency.
- `references/engineering/repository/service-architecture.md` for moving data ownership
  between services.
- `references/engineering/repository/change-workflow.md` for the deploy and rollback
  procedure around these phases.
