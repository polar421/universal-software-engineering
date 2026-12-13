---
title: "SQLx: compile-time queries, pools and transactions"
topic: "libraries/rust/sqlx"
scope: "How to use SQLx for checked SQL, connection pooling, transactions, migrations, async boundaries, offline builds and production failure handling"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://docs.rs/sqlx/latest/sqlx/
  - https://docs.rs/sqlx/latest/sqlx/macro.query.html
  - https://docs.rs/sqlx/latest/sqlx/struct.Pool.html
  - https://docs.rs/sqlx/latest/sqlx/migrate/index.html
  - https://github.com/launchbadge/sqlx
related:
  - references/engineering/databases/databases.md
  - references/languages/rust/rust-async-and-ffi.md
  - references/application-types/web/backend.md
---

# SQLx

SQLx is an async Rust SQL toolkit, not an ORM. It maps query results to Rust
types, checks some queries against a real schema at build time, and provides
pools, transactions and migrations. The central decision is how much SQL is
static enough to check at build time and how much must stay dynamic for filters
or reporting.

## When to use this page

- Choosing between SQLx, Diesel, SeaORM and hand-written database code.
- Diagnosing a `query!` build that cannot find `DATABASE_URL` or `.sqlx`.
- Sizing a pool, bounding a transaction or investigating pool exhaustion.
- Adding migrations, offline builds or integration tests.
- Keeping SQL out of async tasks that outlive the request.

Read `references/engineering/databases/databases.md` for schema and index design,
and `references/languages/rust/rust-async-and-ffi.md` for the Tokio runtime that
drives SQLx. This page owns the SQLx API and its integration boundaries.

## The model

SQLx has two query paths:

| Path | Checked at build time | Best for |
| --- | --- | --- |
| `query!`, `query_as!`, `query_scalar!` | SQL syntax, result columns and their nullability | Fixed application queries |
| `query()`, `query_as()` with runtime SQL | No schema check | Dynamic filters and reporting |

The macros require either a live database named by `DATABASE_URL` at compile
time, or a checked-in `.sqlx` directory produced by `cargo sqlx prepare`. The
metadata is a schema snapshot. A migration that changes a column changes the
expected Rust type, so stale `.sqlx` metadata can make a clean build pass against
the wrong schema.

The macros check output-column nullability, but the SQLx documentation states
that **bind-parameter nullability is not checked at compile time**. A
`None::<String>` bound to a `NOT NULL` column can compile and fail at runtime.
Encode the invariant in the Rust type or test it against a real database.

`Pool` is a cloneable handle to a shared set of connections. Cloning it does not
open a new pool. A connection is borrowed for the duration of a query or
transaction and returned when the future completes or the guard drops.

```text
request -> pool.acquire() -> connection -> query/transaction -> release
                    |
                    +-- wait queue when all connections are busy
```

A transaction is a borrowed connection with transaction state. Dropping it
without `commit()` rolls back. Holding it across an HTTP call, a file read or a
user interaction keeps one connection out of the pool and can hold locks.

## Working with SQLx

Add only the runtime, database and TLS features the project uses. Resolve the
current version with `cargo add sqlx` and commit `Cargo.lock`; do not ship a
wildcard dependency copied from a guide.

```toml
[dependencies]
sqlx = { version = "*", features = ["runtime-tokio", "postgres", "macros", "migrate", "tls-rustls"] }
tokio = { version = "*", features = ["macros", "rt-multi-thread"] }
```

The wildcard above is a documentation placeholder, not a recommendation.

### A checked query

```rust
use sqlx::PgPool;

#[derive(Debug)]
struct Invoice {
    id: uuid::Uuid,
    total_cents: i64,
}

async fn find_invoice(pool: &PgPool, id: uuid::Uuid) -> sqlx::Result<Option<Invoice>> {
    sqlx::query_as!(
        Invoice,
        r#"SELECT id, total_cents FROM invoices WHERE id = $1"#,
        id
    )
    .fetch_optional(pool)
    .await
}
```

`fetch_optional` returns `Ok(None)` for no row; `fetch_one` returns an error. Do
not turn a missing row into a 500 by using `fetch_one` for a lookup. For dynamic
filters, keep the SQL shape fixed and bind values. Never interpolate a value into
SQL. If a column, sort direction or table name must be dynamic, map an enum to a
fixed whitelist; bind parameters cannot represent identifiers.

### Pool configuration

```rust
use sqlx::postgres::PgPoolOptions;
use std::time::Duration;

let pool = PgPoolOptions::new()
    .max_connections(10)
    .acquire_timeout(Duration::from_secs(5))
    .idle_timeout(Duration::from_secs(300))
    .max_lifetime(Duration::from_secs(1800))
    .connect(&database_url)
    .await?;
```

These numbers are starting points, not universal values. Size the pool from
database connection limits, replica count, query latency and acceptable queue
time. Ten connections in each of twenty replicas can exceed the database limit
even though every process looks healthy. Use a pooler such as PgBouncer when the
database cannot accept one connection per worker.

`acquire_timeout` bounds queueing. When it fires, return a bounded 503 or
retryable error instead of waiting indefinitely. Log pool size, waiting count and
acquire latency; a slow query and an undersized pool look similar from outside.

### Transactions

```rust
let mut tx = pool.begin().await?;

sqlx::query!("UPDATE accounts SET balance = balance - $1 WHERE id = $2", amount, from)
    .execute(&mut *tx)
    .await?;
sqlx::query!("UPDATE accounts SET balance = balance + $1 WHERE id = $2", amount, to)
    .execute(&mut *tx)
    .await?;

tx.commit().await?;
```

`&mut *tx` reborrows the transaction without moving it. If a statement fails and
the function returns early, the transaction drops and rolls back. Do not use a
transaction as a lock around a network call. For a unit of work that needs
retries, make the whole transaction idempotent or add a uniqueness constraint.

Set a higher isolation level only when the default is insufficient and the
concurrency behaviour has been reasoned about. A higher level can turn a rare
anomaly into a common serialization failure; the application needs a retry policy.

### Migrations and offline builds

Keep migration files immutable after they run in a shared environment. Changing
one makes environments disagree about what the same version means. Run
migrations as a separate deployment step with one writer, not concurrently from
every replica. Large changes need expand, backfill and contract phases.

```rust
sqlx::migrate!("./migrations").run(&pool).await?;
```

A CI builder without a database must not skip query checking:

```bash
cargo sqlx prepare          # with the intended schema available
cargo sqlx prepare --check  # in CI, against the committed .sqlx directory
```

`prepare --check` fails when stored metadata no longer matches the queries or
schema. Review the diff after a migration. The `.sqlx` directory is build
metadata, not a secret, but it reveals table and column names.

### Testing

Use a real database of the same engine and major version for integration tests.
A mock that accepts every query does not test SQL, constraints, locks or type
mapping. Create a dedicated schema per test run, apply migrations, and drop it
afterwards; SQLx's test support can provision databases in some setups, so check
the installed docs for its isolation behaviour.

Cover no row, one row and many rows; `NULL` in nullable columns; unique and
foreign-key conflicts; rollback after a mid-transaction failure; concurrent
updates; cancellation while waiting for a connection; and migration from the
previous schema.

## Async, security and performance

SQLx futures are `Send` when the surrounding types are `Send`. A common compile
error comes from holding a `std::sync::MutexGuard` across an `.await`. Drop the
guard before awaiting, or use an async mutex when the lock genuinely must span
the await. Do not move a transaction into a spawned task and keep using it from
the request task.

Bind every value. Use a runtime database role with only the privileges the
service needs, separate from the migration role. Do not log connection URLs,
passwords or full row payloads. Require TLS and verify the certificate when the
database is not on a trusted local network. Treat `.sqlx` metadata and migration
files as schema disclosure. Apply row-level authorization in SQL or in a
repository layer that a new endpoint cannot bypass.

Measure query latency and pool wait time separately. Select only needed columns,
stream large results with `fetch`, reuse prepared statements, keep transactions
short, batch bounded inserts, and verify plans with
`EXPLAIN (ANALYZE, BUFFERS)`. An index problem will not be fixed by a larger
pool; a pool problem will not be fixed by an index.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `query!` fails: `DATABASE_URL` not set | Live checking without a database | Set the URL or commit `.sqlx` and use offline mode |
| Clean CI build uses stale types | `.sqlx` not regenerated after a migration | Run `cargo sqlx prepare` and review the diff |
| Compiles, fails on `NULL` insert | Bind nullability is not checked | Use a non-optional Rust type or test the invariant |
| Requests wait, then time out | Pool exhausted by slow queries or leaked transactions | Measure acquire time; fix long transactions; resize |
| Database refuses connections after scaling | Per-replica pools exceed the server limit | Use a pooler or reduce pool size |
| Transaction seems to do nothing | Dropped without `commit()` | Commit explicitly and return an error on early exit |
| Migration changes behaviour on retry | An applied file was edited | Never edit applied migrations; add a new one |

## Verification

This page is documentation-only. No example was compiled or executed in this
batch, and no performance number is claimed.

For a real project, run `cargo check`, `cargo sqlx prepare --check` and
`cargo test`, then exercise a real database: apply migrations to an empty schema,
test a unique conflict, cancel a request while it waits for a connection, and
inspect the slowest query plan. Confirm the runtime role cannot run DDL. Record
the engine and version; a SQLite test does not prove PostgreSQL behaviour.

## Sources

- SQLx crate documentation: <https://docs.rs/sqlx/latest/sqlx/>
- `query!` macro, nullability and offline mode: <https://docs.rs/sqlx/latest/sqlx/macro.query.html>
- `Pool` API: <https://docs.rs/sqlx/latest/sqlx/struct.Pool.html>
- Migration support: <https://docs.rs/sqlx/latest/sqlx/migrate/index.html>
- SQLx repository and drivers: <https://github.com/launchbadge/sqlx>

## Related

- `references/engineering/databases/databases.md` for schema, indexes and
  isolation choices SQLx does not make for you.
- `references/languages/rust/rust-async-and-ffi.md` for Tokio task structure,
  cancellation and shutdown.
- `references/application-types/web/backend.md` for request handling and auth.
