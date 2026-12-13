---
title: "SQL: schema contracts, three-valued logic and transaction boundaries"
topic: "languages/sql/sql"
scope: "SQL as an application data language: types and NULL, constraints, joins and windows, isolation, migrations, dialect boundaries, testing and plan reading"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.postgresql.org/docs/current/sql.html
  - https://www.postgresql.org/docs/current/transaction-iso.html
  - https://sqlite.org/lang.html
  - https://sqlite.org/datatype3.html
  - https://dev.mysql.com/doc/refman/8.4/en/sql-statements.html
  - https://learn.microsoft.com/en-us/sql/t-sql/language-reference
  - https://docs.oracle.com/en/database/oracle/oracle-database/23/sqlrf/
  - https://docs.oracle.com/en/database/oracle/oracle-database/23/cncpt/data-concurrency-and-consistency.html
related:
  - references/languages/families/query-languages.md
  - references/engineering/databases/databases.md
  - references/engineering/databases/advanced-databases.md
---

# SQL

SQL is the data language most applications use for durable state. Its syntax is
small, but its semantics are not: NULL is unknown rather than empty, a join can
multiply rows, a transaction can hold locks longer than intended, and the same
statement can behave differently on another engine. This page covers the
language contract an application depends on. Cross-engine comparison and the
non-SQL query languages are in
`references/languages/families/query-languages.md`; storage engines, indexing
internals and production database operation are in
`references/engineering/databases/databases.md`.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- Designing tables, keys, constraints and indexes for a new application.
- A query returns duplicate rows, misses rows, or produces an unexpected count.
- Choosing isolation, locking or retry behaviour for a transaction.
- Writing a migration that must run while the old application version is live.
- Reviewing dynamic SQL, reporting queries or a query plan.
- Porting SQL between PostgreSQL, SQLite, MySQL, SQL Server or Oracle.

## The model

### Declarative statements, logical order

A SQL statement describes a result, not a procedure. The optimiser may reorder
joins, push predicates and choose a different access path. Write for the
optimiser, then measure the actual plan. The logical order helps explain
semantics:

| Logical stage | What it decides |
| --- | --- |
| `FROM` and joins | Row sources and row multiplication |
| `WHERE` | Row filtering before grouping |
| `GROUP BY` | Aggregation grain |
| `HAVING` | Filtering after aggregation |
| Window functions | Values computed over a partition without collapsing rows |
| `SELECT` | Output expressions and aliases |
| `DISTINCT` | Duplicate elimination |
| `ORDER BY` | Result order |
| `LIMIT` / `OFFSET` | Row subset, but only stable with a deterministic order |

The order is logical, not a promise about execution. A predicate in `WHERE` may
be evaluated after a join, and a window function cannot be used in `WHERE`
because `WHERE` runs before windows. Use a subquery or CTE when the filter must
apply after a window.

### NULL and three-valued logic

`NULL` means unknown or absent. Comparisons with it produce `UNKNOWN`, and
`WHERE` keeps only rows whose predicate is `TRUE`. Consequences:

- `NULL = NULL` is not true; use `IS NULL` or `IS DISTINCT FROM` where supported.
- `NOT IN (1, NULL)` returns no rows because the comparison can be unknown.
  Prefer `NOT EXISTS` for a nullable subquery.
- `COUNT(*)` counts rows; `COUNT(column)` counts non-NULL values.
- `SUM` over no rows is NULL, not zero. Use `COALESCE` when zero is the required
  value.
- A `UNIQUE` constraint usually permits multiple NULLs; confirm the engine's
  rule before relying on it.

Use `NOT NULL` when absence is not a valid state. A nullable column needs a
meaning: unknown, not applicable, deleted, or not yet supplied are different
states and may need separate columns or a status field.

### Constraints are part of the contract

The database can enforce facts that application code can forget under
concurrency. Use a primary key, foreign keys with an explicit delete action,
`UNIQUE` constraints, `CHECK` constraints and `NOT NULL` where they express
invariants. Application validation improves error messages; it does not replace
a unique index when two requests race.

Do not add a constraint to a large live table without checking how the engine
builds it. Some engines validate existing rows while holding a strong lock;
others can add a constraint without a full scan. That difference is operational,
not cosmetic.

### Transactions and isolation

A transaction groups statements into an atomic unit. Isolation controls which
concurrent changes a transaction can see. The names are not a complete
specification, and engines implement them differently.

| Level | Typical visible anomaly | Default in many engines |
| --- | --- | --- |
| Read uncommitted | Dirty reads may be possible | Rarely useful |
| Read committed | Statement-level consistent view; non-repeatable reads possible | PostgreSQL and Oracle default; SQL Server default uses locks unless RCSI is enabled |
| Repeatable read | One snapshot for the transaction; phantom behaviour varies | MySQL/InnoDB default |
| Serializable | Transactions behave as if serial; may abort and require retry | Strongest, highest contention |

Read committed is not one algorithm: PostgreSQL and Oracle give each statement a
consistent view, while SQL Server uses shared locks unless
`READ_COMMITTED_SNAPSHOT` is enabled. Check the engine's implementation before
relying on a concurrency property.

Use the weakest level that preserves the invariant, and write the retry path for
serialization failures and deadlocks. Keep a transaction short. Do not hold it
open while calling an HTTP service, sending email, hashing a password or waiting
for a user. A transaction that spans a network call holds locks and connections
for an unpredictable time.

### Dialect boundaries

SQL is standardised, but application SQL is not portable without testing.
Record the differences that matter:

| Concern | Common divergence |
| --- | --- |
| Identity columns | `GENERATED ... AS IDENTITY`, `AUTO_INCREMENT`, `SERIAL`, sequences |
| Upsert | `ON CONFLICT`, `ON DUPLICATE KEY`, `MERGE` |
| Returning changed rows | `RETURNING`, `OUTPUT`, engine-specific |
| Pagination | `LIMIT/OFFSET`, `FETCH FIRST`, `TOP` |
| String concatenation | `||`, `CONCAT`, `+` |
| Boolean and date types | Native boolean, `TINYINT`, text dates, time-zone semantics |
| Identifier quoting | Double quotes, backticks, square brackets |
| JSON and arrays | Native types, functions and indexing differ |
| Null ordering | `NULLS FIRST/LAST` support and defaults |
| Isolation names | Same name may provide different guarantees |

Use a query builder or ORM only when it preserves the SQL you need. Inspect the
generated statement and plan for critical queries. An abstraction that hides a
N+1 query or a full table scan is not portable; it is opaque.

## Working knowledge

### Schema with enforceable invariants

```sql
CREATE TABLE customer (
    id          BIGINT PRIMARY KEY,
    email       TEXT NOT NULL UNIQUE,
    display_name TEXT NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL
);

CREATE TABLE sales_order (
    id          BIGINT PRIMARY KEY,
    customer_id BIGINT NOT NULL REFERENCES customer (id),
    total       NUMERIC(12, 2) NOT NULL CHECK (total >= 0),
    status      TEXT NOT NULL CHECK (status IN ('new', 'paid', 'shipped', 'cancelled')),
    created_at  TIMESTAMPTZ NOT NULL
);

CREATE INDEX sales_order_customer_created
    ON sales_order (customer_id, created_at DESC);
```

This is illustrative and was not executed; it uses PostgreSQL spellings.
`TIMESTAMPTZ` is PostgreSQL-specific. MySQL uses `TIMESTAMP` or `DATETIME`,
SQL Server uses `datetime2` or `datetimeoffset` (its `timestamp` is
`rowversion`), and Oracle uses `TIMESTAMP WITH TIME ZONE`. `BIGINT`, `TEXT`,
`NUMERIC`, identity generation and constraint syntax also need a dialect check.

### Aggregate at the intended grain

A join multiplies rows. Count orders only after grouping by the customer grain,
and count a non-NULL order key:

```sql
SELECT c.id,
       c.display_name,
       COUNT(o.id) AS order_count,
       COALESCE(SUM(o.total), 0) AS revenue
FROM customer AS c
LEFT JOIN sales_order AS o
       ON o.customer_id = c.id
      AND o.status <> 'cancelled'
GROUP BY c.id, c.display_name
ORDER BY revenue DESC, c.id;
```

If a customer has two matching orders, the join produces two rows before
grouping. That is correct for this aggregate. It is wrong if the query also
joins an independent one-to-many table, because the two fan-outs multiply each
other. Aggregate each child in a subquery first, or use `EXISTS` for a
semi-join.

### Windows and keyset pagination

A window function keeps the row grain while adding a ranking:

```sql
SELECT id,
       customer_id,
       total,
       ROW_NUMBER() OVER (
           PARTITION BY customer_id
           ORDER BY created_at DESC, id DESC
       ) AS recent_rank
FROM sales_order;
```

Keyset pagination is stable when the order is unique and the cursor includes
all ordering columns:

```sql
SELECT id, customer_id, total, created_at
FROM sales_order
WHERE (created_at, id) < (:last_created_at, :last_id)
ORDER BY created_at DESC, id DESC
LIMIT 50;
```

Row-value comparison is not available in every dialect. Use the expanded
`created_at < ... OR (created_at = ... AND id < ...)` form when needed, and put
the matching composite index on the table.

### Migrations that survive a live application

Use an expand/contract sequence when old and new code run at the same time:

1. **Expand.** Add the new nullable column, table or index without removing the
   old shape. Deploy code that writes both or can read both.
2. **Backfill.** Copy data in bounded batches. Make the job idempotent and
   resumable. Do not run one unbounded update over a production table.
3. **Switch.** Change reads to the new shape and verify parity. Keep the old
   path until the rollout is complete.
4. **Contract.** Add the `NOT NULL` or uniqueness constraint after the backfill
   is complete, then remove the old column or code in a later release.

Every migration needs a tested rollback or a forward-recovery plan. A destructive
`DROP` is not reversible just because a down migration exists.

## Testing and debugging

- Run each test in a transaction that rolls back, or use a disposable database
  with a known seed. Do not share mutable fixtures between tests.
- Test the query, not only the ORM method. Assert row count, ordering, NULL
  behaviour and aggregate grain.
- Test the migration from the previous schema with realistic data, including
  duplicates and NULLs. Run it twice where idempotency is claimed.
- Test isolation with two concurrent sessions when the invariant depends on it.
  A single-session test cannot prove that a lock or unique constraint works.
- Compare `EXPLAIN` output before and after a change. Use the engine's actual
  plan format; a generic plan is not evidence.
- Keep a slow-query sample with its parameters. A plan for a different parameter
  value can choose a different join strategy.

## Security

- Use parameterised statements for values. Placeholders protect data, not
  identifiers, sort directions or table names.
- Build dynamic identifiers from a fixed allowlist. Never concatenate a
  user-supplied column name into SQL.
- Give the application the least privilege it needs. Separate migration and
  reporting roles from the request-serving role.
- Use row-level security or tenant predicates where one database serves many
  tenants. Test the policy with a second tenant, not only with the owner.
- Keep secrets out of SQL text, logs and error messages. Error detail can expose
  schema and data.
- Treat `COPY`, bulk load and backup files as sensitive input. Validate paths,
  permissions and ownership.

## Performance

Measure before changing an index. The useful questions are the predicate, the
row estimate, the access path and the number of rows returned to the
application:

- A predicate on a function (`WHERE lower(email) = ...`) may not use a plain
  index. Use a matching expression index or change the predicate.
- A leading wildcard (`LIKE '%term'`) usually prevents a normal B-tree range
  scan. Use a text-search index or a different access pattern.
- A composite index serves a leftmost prefix. Column order follows the
  equality filters first, then the range and order.
- `OFFSET` on a large table reads and discards rows. Prefer keyset pagination.
- An N+1 access pattern turns one query into hundreds. Batch or join at the
  repository boundary.
- A connection pool is not a throughput guarantee. Size it against the database
  limit and the request concurrency, and measure queue time.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Duplicate rows after a join | Two one-to-many joins multiply | Aggregate each child first, or use `EXISTS` |
| Query returns no rows with `NOT IN` | The subquery contains NULL | Use `NOT EXISTS` or exclude NULL explicitly |
| Count is larger than expected | Join fan-out or missing `DISTINCT` at the wrong grain | Check the grouping key and row multiplicity |
| Query becomes slow after a data change | Plan changed with row estimates or parameter values | Inspect the actual plan and update statistics |
| Migration blocks writes | Constraint or index built with a strong lock | Use the engine's concurrent/online path and test it |
| Deadlock or serialization failure | Conflicting lock order or too-strong isolation | Shorten the transaction, order locks, retry the whole unit |
| Same SQL gives different results on another engine | NULL, collation, date, cast or pagination difference | Test on the target engine and record the dialect |

## Verification

This page is documentation-only and none of its statements were executed in
this batch. To verify a change in a real project:

```bash
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f migration.sql
psql "$DATABASE_URL" -c "EXPLAIN (ANALYZE, BUFFERS) SELECT ..."
sqlite3 app.db ".read migration.sql"
sqlite3 app.db "EXPLAIN QUERY PLAN SELECT ..."
```

Run the tests on the engine and version the application actually uses. Check
the migration on a copy with production-like data, confirm the old and new
application versions can both run during the rollout, and record the plan before
and after the change. A successful parse is not a successful migration.

## Sources

- PostgreSQL documentation: SQL commands, data types, transaction isolation and
  `EXPLAIN`.
- SQLite documentation: SQL language and dynamic type system.
- MySQL 8.4 Reference Manual: SQL statements and InnoDB isolation.
- Microsoft SQL Server T-SQL language reference.
- Oracle Database SQL Language Reference and Database Concepts: SQL syntax,
  statement-level read consistency and default isolation.

## Related

- `references/languages/families/query-languages.md` — cross-engine comparison
  and non-SQL query languages.
- `references/engineering/databases/databases.md` — schema design, indexing,
  transactions and engine selection.
- `references/engineering/databases/advanced-databases.md` — storage engines,
  query planners, replication and distribution.
