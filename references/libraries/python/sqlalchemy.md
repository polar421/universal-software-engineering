---
title: "SQLAlchemy: Core, ORM and transaction boundaries"
topic: "libraries/python/sqlalchemy"
scope: "How SQLAlchemy Core and ORM manage connections, sessions, identity, transactions, loading strategies and async database access"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://docs.sqlalchemy.org/en/20/
  - https://docs.sqlalchemy.org/en/20/orm/session_basics.html
  - https://docs.sqlalchemy.org/en/20/orm/session_transaction.html
  - https://docs.sqlalchemy.org/en/20/orm/extensions/asyncio.html
related:
  - references/engineering/databases/databases.md
  - references/application-types/web/backend.md
  - references/languages/python/python.md
---

# SQLAlchemy

SQLAlchemy has two layers that are often conflated. Core builds SQL expressions
and manages connections and transactions; the ORM maps Python objects onto those
constructs and adds an identity map and unit of work. Most production problems
come from the session lifecycle, not from the query syntax: a session shared
across requests, a transaction that stays open during network calls, a lazy load
after the session closed, or an N+1 query hidden behind a convenient
relationship. This page covers those boundaries. Schema and engine selection
remain in `references/engineering/databases/databases.md`.

## When to use this page

- Designing a SQLAlchemy data layer for a service or CLI.
- Choosing between Core, ORM, and raw SQL for a query.
- Diagnosing stale objects, `DetachedInstanceError`, N+1 queries, or pool
  exhaustion.
- Adding async database access without blocking the event loop.
- Reviewing transaction boundaries around multi-step writes.
- Testing migrations and queries against the production database engine.

Read `references/engineering/databases/databases.md` for schema design, indexes,
isolation levels, and query plans. This page does not repeat database theory.

## The model

An `Engine` owns a connection pool and dialect. A `Connection` borrows one
database connection. A `Session` is a unit-of-work boundary: it tracks loaded
objects in an identity map, queues changes, flushes SQL, and participates in a
transaction. Core and ORM share the same engine and transaction machinery.

```text
Engine (dialect + pool)
   |
   +--> Connection ---> DBAPI connection ---> database
   |         |
   |         +--> Core SQL expression / result rows
   |
   +--> Session (identity map + unit of work)
             |
             +--> ORM objects
             +--> flush: INSERT/UPDATE/DELETE
             +--> commit or rollback
```

The identity map guarantees that, within one session, a row with the same
primary key resolves to the same Python object. That is useful for consistency
inside a unit of work, but it also means the session can return a stale object
after another transaction changes the row. Expiration and refresh policies
determine when attributes are reloaded.

A `Session` is not thread-safe and must not be shared by concurrent tasks. An
`AsyncSession` is also not a free-for-all: do not run concurrent operations on
one session from multiple tasks. Create one session per request, job, or
well-defined unit of work, and close it in a `finally` block or context manager.

### Flush, commit, and expire

| Operation | What it does | When to use |
| --- | --- | --- |
| `flush()` | Sends pending SQL; transaction remains open | Need generated ids or constraint errors before commit |
| `commit()` | Commits the transaction and normally expires loaded objects | End of a successful unit of work |
| `rollback()` | Discards the transaction's changes | Any failure path |
| `expire_on_commit=False` | Keeps attribute values usable after commit | Careful use in async or response serialisation; can serve stale data |

Committing inside a loop or after every attribute change defeats the unit of
work. Commit once per business transaction, after all invariants have been
checked. If a commit fails, roll back and translate the database error into a
domain error; do not retry a non-idempotent write blindly.

## Working knowledge

Keep the engine process-wide, the session request-scoped, and the queries in a
repository or service layer:

```text
app/
  db/
    engine.py            create_engine / create_async_engine
    session.py           session factory and dependency
  models/
    order.py             mapped classes
    base.py              declarative base
  repositories/
    orders.py            queries and persistence operations
  services/
    checkout.py          transaction boundary and domain rules
  migrations/            Alembic environment and versions
tests/
  conftest.py            test engine and transaction fixtures
```

A synchronous unit of work:

```python
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.order import Order
from app.repositories.orders import get_order


def mark_paid(session: Session, order_id: str) -> Order:
    with session.begin():
        order = session.execute(
            select(Order).where(Order.id == order_id).with_for_update()
        ).scalar_one()
        if order.status != "pending":
            raise ValueError("order is not pending")
        order.status = "paid"
    return order
```

This is illustrative and was not executed in this batch. `with_for_update()`
takes a row lock for the transaction; whether that is appropriate depends on the
engine and isolation level. The transaction ends when the `begin()` block exits,
committing on success and rolling back on an exception.

An async session dependency:

```python
from collections.abc import AsyncIterator
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.session import SessionLocal


async def get_session() -> AsyncIterator[AsyncSession]:
    async with SessionLocal() as session:
        yield session
```

The context manager closes the session. Do not return the session from a
function that has already exited the context, and do not hold it while awaiting
an unrelated external service.

### Query shape and loading

Use Core `select()` with ORM entities for readable, composable queries. Fetch
only what the operation needs. For relationships, choose a loading strategy
deliberately:

```python
from sqlalchemy import select
from sqlalchemy.orm import selectinload

stmt = (
    select(Order)
    .where(Order.customer_id == customer_id)
    .options(selectinload(Order.lines))
    .order_by(Order.created_at.desc())
    .limit(50)
)
orders = (await session.execute(stmt)).scalars().all()
```

`selectinload` issues a second query for the relationship and avoids the N+1
pattern for a collection. `joinedload` can be better for a many-to-one
relationship or a small result, but it multiplies rows for collections and can
interact badly with pagination. Do not guess: inspect the SQL and the query
count.

### Async boundaries

- Use an async driver and `create_async_engine` for an async application.
- Never call a synchronous `Session` from an async endpoint; it blocks the event
  loop.
- Do not lazy-load a relationship after the async session has closed. Eager-load
  what the response needs.
- Keep transactions off the event loop for long-running work; use a worker or a
  separate process for bulk operations.
- Size the pool with the database's connection limit and the number of worker
  processes in mind. A large pool per process can exhaust the server.

## Testing and debugging

Test against the database engine used in production when behaviour depends on
dialect, isolation, JSON, arrays, or constraint errors. For fast unit tests, a
transaction-per-test fixture can roll back after each test, but it must not hide
commit behaviour that production relies on. Keep a small number of integration
tests that commit and verify persistence.

Useful debugging:

- Set `echo=True` temporarily to see SQL, but remember it can log parameter
  values and secrets. Do not enable it in production.
- Count queries per request. A list endpoint that issues one query per row is an
  N+1 bug even if it is fast on a small dataset.
- Inspect `EXPLAIN` plans for slow queries in the database, not only SQLAlchemy's
  generated SQL.
- Check pool checkout wait time and active connections under load.
- Reproduce `DetachedInstanceError` by inspecting where the session closes
  relative to serialisation.

## Security

- Use bound parameters. `text()` with string interpolation is SQL injection even
  if the value "looks like an integer".
- Give the application a least-privilege database role. Do not run migrations or
  web requests as a superuser.
- Enforce tenant and ownership predicates in the query, not after loading the
  row. A post-load check can leak existence through timing or error differences.
- Keep database URLs and passwords in a secret store. Do not print them in
  startup logs or exception messages.
- Redact SQL parameters in production logging; they can contain personal data.
- Treat database errors carefully. A unique-constraint violation can reveal that
  an email exists; map it to a deliberate public response.
- Review bulk updates and deletes for a missing `WHERE` clause. SQLAlchemy will
  happily execute them.

## Performance

- Measure query count, round trips, and plan time before adding an ORM feature.
- Select only the columns the response uses. Loading a large object graph to
  render three fields wastes memory and time.
- Use `selectinload` or `joinedload` to remove N+1 queries, then verify the SQL
  and row count.
- Paginate with a stable ordering and a key or offset strategy that matches the
  access pattern.
- Keep transactions short; do not call HTTP services or wait on user input inside
  one.
- Reuse the engine and pool. Creating an engine per request creates a new pool
  and leaks connections.
- Profile the database, not only Python. The slowest part is often a missing
  index or a bad plan.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `DetachedInstanceError` | Object accessed after its session closed | Load needed attributes before closing; use a response DTO |
| `MissingGreenlet` in async code | Lazy load attempted outside the async context | Eager-load the relationship or use an explicit awaitable query |
| Pool timeout under load | Sessions not closed, pool too small, or long transactions | Close sessions, shorten transactions, size pool to database capacity |
| One query per row | Lazy relationship access in a loop | Use `selectinload`/`joinedload` and verify query count |
| Changes disappear | Missing commit, or an exception rolled back the transaction | Commit once at the unit-of-work boundary; inspect the error path |
| Stale values after commit | `expire_on_commit=False` or a long-lived session | Refresh deliberately or use a shorter session scope |
| Duplicate inserts on retry | Non-idempotent write | Unique constraint plus idempotency key or upsert |
| Tests pass on SQLite, fail on PostgreSQL | Dialect-specific types, locking, or isolation | Run integration tests on the production engine |

## Verification

This batch is documentation-only. No SQLAlchemy engine was created, no database
was queried, and no migration was run. On the target project, resolve the
installed SQLAlchemy and driver versions from the lockfile, then run the
project's checks:

```bash
python -m pytest
python -m pip check
```

Run the integration tests against the production database engine. Inspect the
SQL for one list endpoint and confirm the query count does not grow with rows.
Exercise a failed transaction and confirm rollback. Run the migration against a
copy, then verify the schema and a rollback or forward-fix plan. A green unit
test suite on SQLite does not prove PostgreSQL locking, JSON, or constraint
behaviour.

## Sources

- SQLAlchemy documentation: https://docs.sqlalchemy.org/en/20/
- SQLAlchemy documentation, *Session Basics*: https://docs.sqlalchemy.org/en/20/orm/session_basics.html
- SQLAlchemy documentation, *Session Transactions*: https://docs.sqlalchemy.org/en/20/orm/session_transaction.html
- SQLAlchemy documentation, *Asyncio*: https://docs.sqlalchemy.org/en/20/orm/extensions/asyncio.html

## Related

- `references/engineering/databases/databases.md` covers schema design, indexes,
  transactions, isolation, and engine choice.
- `references/application-types/web/backend.md` covers request handling,
  authentication, authorisation, and deployment.
- `references/languages/python/python.md` covers Python packaging, typing,
  concurrency, and runtime behaviour.
