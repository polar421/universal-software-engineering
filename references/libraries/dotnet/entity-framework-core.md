---
title: "Entity Framework Core: context lifetime, tracking and migrations"
topic: "libraries/dotnet/entity-framework-core"
scope: "How EF Core maps .NET objects to relational data: DbContext lifetime, tracking, LINQ translation, transactions, concurrency, migrations and testing"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://learn.microsoft.com/ef/core/
  - https://learn.microsoft.com/ef/core/dbcontext-configuration/
  - https://learn.microsoft.com/ef/core/querying/tracking
  - https://learn.microsoft.com/ef/core/saving/transactions
  - https://learn.microsoft.com/ef/core/saving/execute-insert-update-delete
  - https://learn.microsoft.com/ef/core/saving/concurrency
  - https://learn.microsoft.com/ef/core/managing-schemas/migrations/applying
  - https://learn.microsoft.com/ef/core/performance/advanced-performance-topics
related:
  - references/languages/csharp/csharp-dotnet.md
  - references/libraries/dotnet/dotnet.md
  - references/engineering/databases/databases.md
  - references/application-types/web/backend.md
---

# Entity Framework Core

EF Core is an ORM, a LINQ provider, a change tracker and a migration tool for
relational databases. It is useful when the object model and relational schema
are close enough that mapping does not hide the data access shape. It is a poor
fit when queries are mostly bulk operations, reports or hand-tuned SQL. The
expensive decisions are context lifetime, tracking, transaction scope,
concurrency tokens and how migrations reach production.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Platform notes](#platform-notes)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Designing a data layer for an ASP.NET Core service, worker or desktop app.
- Choosing between EF Core, Dapper, raw SQL and a micro-ORM.
- Diagnosing stale entities, N+1 queries, tracking leaks or a context shared
  across requests.
- Adding migrations, concurrency checks, pooling or a factory for background
  work.
- Reviewing a data layer for over-posting, tenant leaks or SQL injection.
- Deciding how to test against the production database engine.

Read `references/languages/csharp/csharp-dotnet.md` for language and project
conventions, and `references/engineering/databases/databases.md` for schema,
indexes, isolation and query plans. This page owns EF Core mechanics.

## The model

A `DbContext` is a unit of work. It owns a connection, a model, a change tracker
and a query translator. A `DbSet<T>` is an `IQueryable<T>` that translates LINQ
operators into provider SQL. When a query returns an entity, the context tracks
it unless tracking is disabled. `SaveChanges` walks the tracker, generates
inserts, updates and deletes, and commits them in a transaction when the
provider supports transactions.

```text
DbContext
  ├── model: entities, keys, relationships, converters
  ├── connection / provider
  ├── change tracker
  │     ├── Unchanged / Added / Modified / Deleted
  │     └── original and current values
  └── IQueryable<T> -> provider SQL -> materialised entities
                         |
                    SaveChanges
                         |
                  transaction + SQL
```

The context is designed for a short unit of work and is not thread-safe. In an
ASP.NET Core request, register it as scoped and let the request scope dispose it.
A background service must create its own scope or use `IDbContextFactory<T>`.
Do not store a context in a singleton, a static field or a long-lived service.

### Tracking versus no tracking

Tracking queries are the default for entity types. They enable change detection
and identity resolution: the same key materialises as the same instance in one
context. A no-tracking query is cheaper for read-only data and does not perform
identity resolution. `AsNoTrackingWithIdentityResolution` is the middle option:
it resolves duplicate entities within the result but does not attach them to the
context.

| Query | Tracks changes | Identity resolution | Use for |
| --- | --- | --- | --- |
| Default entity query | Yes | Yes, within context | Read-modify-write |
| `AsNoTracking()` | No | No | Read-only lists, exports |
| `AsNoTrackingWithIdentityResolution()` | No | Yes, per result | Read-only graphs with repeated entities |
| Projection to a DTO | No entity tracking if no entity is materialised | N/A | API responses and reports |

Tracking is not free: it allocates entries, keeps references alive and makes
large result sets expensive. A read endpoint that loads ten thousand tracked
entities and serialises them is both slow and likely to leak fields. Project to a
DTO and select only the columns the response uses.

### LINQ translation

EF Core translates the queryable expression to SQL. Provider capabilities differ.
A method that cannot translate can throw, or in a top-level projection may run
on the client after materialisation. Silent client evaluation in the middle of a
query can turn a filtered database query into a full-table read. Inspect the
generated SQL for any query whose performance matters.

`Include` and `ThenInclude` load related entities. A collection include can
multiply rows; `AsSplitQuery` issues separate SQL statements for some shapes,
while `AsSingleQuery` keeps one statement. Split queries can avoid a cartesian
explosion but lose a single consistent snapshot unless the transaction isolation
provides one. Choose from measured query shape, not a blanket rule.

### Writes, transactions and concurrency

`SaveChanges` wraps its changes in a transaction when the provider supports it.
If one statement fails, the whole call rolls back. Multiple `SaveChanges` calls
are separate transactions unless you open an explicit transaction.

`ExecuteUpdate` and `ExecuteDelete` bypass the change tracker and execute
immediately. They are efficient for bulk changes but do not update tracked
entities, do not participate in an implicit transaction with other operations,
and do not apply EF's optimistic concurrency automatically. If both tracker and
bulk updates touch the same rows, the tracker can overwrite the bulk change.

Optimistic concurrency uses a token. On update or delete, EF includes the
original token in the `WHERE` clause. If no row matches, it throws
`DbUpdateConcurrencyException`. The application must decide whether to reload,
merge, retry or report a conflict. A retry loop that blindly overwrites is not
conflict resolution.

## Working knowledge

Keep the context at the application boundary and the queries behind a repository
or service with a clear unit of work:

```text
src/
  Api/
    Program.cs
    Endpoints/Orders.cs
  Application/
    Orders/OrderService.cs
    Orders/OrderRepository.cs
  Domain/
    Orders/Order.cs
  Infrastructure/
    OrdersDbContext.cs
    Configurations/OrderConfiguration.cs
    Migrations/
tests/
  Api.IntegrationTests/
  Application.Tests/
```

### Registration and lifetime

```csharp
var builder = WebApplication.CreateBuilder(args);

builder.Services.AddDbContext<OrdersDbContext>(options =>
    options.UseNpgsql(builder.Configuration.GetConnectionString("Orders")));

var app = builder.Build();
```

`AddDbContext` registers the context as scoped by default. Use
`AddDbContextPool` when profiling shows context construction is material and the
context has the required constructor shape. Pooling reuses context instances but
does not pool database connections at the EF layer; the provider manages those.
A pooled context is reset between uses, so do not keep request state in fields.

For a background worker or a Blazor Server component that outlives a request,
use `IDbContextFactory<T>`:

```csharp
builder.Services.AddDbContextFactory<OrdersDbContext>(options =>
    options.UseNpgsql(builder.Configuration.GetConnectionString("Orders")));

await using var context = await factory.CreateDbContextAsync();
```

Create one context per operation, use it, and dispose it. A factory does not make
one context safe to share across concurrent tasks.

### A read query

```csharp
public sealed record OrderSummary(string Id, string Status, long TotalCents);

var orders = await context.Orders
    .AsNoTracking()
    .Where(order => order.CustomerId == customerId)
    .OrderByDescending(order => order.CreatedAt)
    .Select(order => new OrderSummary(
        order.Id,
        order.Status,
        order.TotalCents))
    .Take(50)
    .ToListAsync(cancellationToken);
```

This example was not executed in this batch. The projection means no entity is
tracked and only three columns are selected. It does not replace an index on
`(CustomerId, CreatedAt)`. Verify the generated SQL and plan for a large table.

### A tracked update with a concurrency token

```csharp
var order = await context.Orders
    .SingleOrDefaultAsync(o => o.Id == id, cancellationToken)
    ?? throw new NotFoundException();

if (order.Status != "pending")
    throw new ConflictException("order is not pending");

order.Status = "paid";
order.Version = Guid.NewGuid();

try
{
    await context.SaveChangesAsync(cancellationToken);
}
catch (DbUpdateConcurrencyException)
{
    throw new ConflictException("order changed; reload and retry");
}
```

The concurrency token is configured as a model property; this example assumes
`Version` is one. A random application-managed token must be updated in the same
write. For a database-generated rowversion, let the provider generate it. The
catch must not retry silently unless the business operation is idempotent and the
new values have been reviewed.

### Bulk updates

```csharp
var updated = await context.Orders
    .Where(order => order.Status == "expired")
    .ExecuteUpdateAsync(setters => setters
        .SetProperty(order => order.Status, "cancelled")
        .SetProperty(order => order.UpdatedAt, DateTimeOffset.UtcNow),
        cancellationToken);
```

`ExecuteUpdate` runs one SQL `UPDATE` and returns the affected row count. It does
not update tracked entities. If the same context already loaded those orders,
their in-memory values are now stale. Clear the tracker or use a fresh context
before continuing. Wrap multiple bulk operations in an explicit transaction if
they must be atomic.

### Migrations

Migrations are code in the repository and schema changes in the database. Keep
applied migrations immutable; add a new migration for a correction.

```bash
dotnet ef migrations add AddOrderStatusIndex
dotnet ef database update
dotnet ef migrations script --idempotent -o artifacts/migrate.sql
dotnet ef migrations bundle -o artifacts/migrate
```

Use a controlled deployment step for production. Running `Database.Migrate()`
from every application instance can race; recent EF Core versions add a
database-wide migration lock, but the deployment still needs one owner, a
timeout and a rollback or forward-fix plan. A migration bundle or idempotent SQL
script is easier to audit than startup migration code.

For a live system, use expand and contract: add nullable columns, deploy code
that writes both shapes, backfill in bounded batches, switch reads, then remove
the old column in a later release. A migration that rewrites a large table can
hold locks and exhaust the transaction log; test it on production-like data.

### Testing

Use the production provider for integration tests when the behaviour depends on
SQL, constraints, transactions, JSON, arrays, concurrency or migrations. A
containerised database is the usual choice. SQLite in-memory is fast but its SQL
dialect, type affinity, locking and constraint behaviour differ from PostgreSQL
or SQL Server. The EF Core in-memory provider is not a relational database and
does not enforce relational constraints; it cannot prove migrations or SQL.

Test:

- Tracking and no-tracking query behaviour.
- A unique constraint violation and the public error mapping.
- A concurrency conflict and the chosen resolution.
- Transaction rollback after a mid-operation failure.
- `ExecuteUpdate` not updating a previously tracked entity.
- Migration from the previous schema, including backfill and rollback.
- Tenant isolation with two tenants and an attempted cross-tenant read.

Use a fresh database or schema per test run. Do not share one database across
parallel tests without a clear isolation strategy.

## Platform notes

EF Core runs on Linux, Windows and macOS through the .NET runtime. The provider
is the portability boundary: SQL Server, PostgreSQL, SQLite and MySQL have
different SQL, type mapping, migration SQL and concurrency support. A migration
generated for one provider is not portable to another.

On Linux containers, use the runtime image that matches the target framework and
install the native database client only if the provider needs it. On Windows,
SQL Server LocalDB is convenient for development but not a production target.
In Blazor Server, use `IDbContextFactory` rather than a scoped context captured
by a long-lived circuit. In a worker service, create a scope per job.

## Testing and debugging

Logging is a diagnostic tool, not a production default. `LogTo` can show SQL,
but `EnableSensitiveDataLogging` includes parameter values and must not be on in
production. Use `ToQueryString()` to inspect a query without executing it, then
run `EXPLAIN` or the provider's equivalent against the real schema.

Common checks:

- Count queries per request. A list endpoint with one query per row is an N+1
  query even when the dataset is small.
- Inspect the generated SQL for client evaluation, missing predicates and
  unbounded result sets.
- Check whether a query is tracked; a read endpoint that tracks thousands of
  rows is a memory and CPU cost.
- Look for a context captured by a singleton or a background task.
- Check `DbUpdateConcurrencyException` handling; a missing catch becomes a 500.
- Confirm migration state with `GetPendingMigrationsAsync` and a pending-model
  check in CI where the provider supports it.
- Verify the pool size and database connection limit together.

## Security

- Use LINQ parameters or `FromSqlInterpolated`/`FromSql` with parameters. Never
  concatenate user input into SQL. `FromSqlRaw` with user input is an injection
  bug even if the input looks numeric.
- Do not expose entities directly. Over-posting can set fields the caller must
  not control, such as role, tenant, price or status. Use a request DTO and
  assign allowed fields.
- Enforce tenant and ownership predicates in the query. A post-load check can
  leak existence and is easy to forget on a new endpoint.
- Use a least-privilege runtime database role. Do not run the web application as
  the migration owner or a superuser.
- Keep connection strings and credentials out of source, logs and exception
  messages. Use a secret store and a managed identity where the platform supports
  it.
- Leave `EnableSensitiveDataLogging` off outside development. SQL parameters can
  contain personal data.
- Treat migration scripts as code. Review raw SQL, permissions and destructive
  operations; an `ExecuteDelete` with a missing predicate is a data-loss bug.
- Map database errors to stable public responses. A unique-email violation can
  reveal account existence; decide the product behaviour deliberately.

## Performance

- Project to DTOs and select only needed columns. Materialising a full entity
  graph to render three fields wastes memory and can trigger tracking.
- Use `AsNoTracking` for read paths. Use `AsNoTrackingWithIdentityResolution`
  only when repeated entities in one result need one instance.
- Avoid N+1 queries with `Include`, projection or an explicit batch query. Verify
  query count, not just result count.
- Use `AsSplitQuery` for a collection include that creates a cartesian explosion;
  test consistency and round-trip cost.
- Use `ExecuteUpdate` and `ExecuteDelete` for bounded bulk work. They bypass the
  tracker, so do not mix them with tracked changes to the same rows.
- Use compiled queries for a hot, stable query shape where measurement shows
  translation cost matters; do not compile every query by reflex.
- Size the connection pool against the database, not the thread count. Pooling
  contexts does not increase database capacity.
- Add indexes for the predicates and ordering the query uses. EF Core generates
  SQL; it does not choose a good schema.

## Failure modes

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| `ObjectDisposedException` after a request | Context captured by a singleton or background task | Create a scope or use `IDbContextFactory` |
| Two requests interfere | One context shared across concurrent requests | Keep the context scoped and never share it across tasks |
| Stale data after a bulk update | `ExecuteUpdate` bypassed the tracker | Use a fresh context or clear the tracker |
| `DbUpdateConcurrencyException` on save | Concurrency token changed | Reload, merge or report a conflict; do not blindly retry |
| `InvalidOperationException` about client evaluation | Query shape cannot translate | Rewrite the query or project explicitly; inspect SQL |
| N+1 queries under load | Lazy loading or per-row relationship access | Eager-load or project the data in one query |
| Migration fails on a large table | Lock, log growth or non-transactional DDL | Use expand/contract, batches and a tested deployment plan |
| Tests pass on the in-memory provider, fail in production | Different SQL, constraints or transactions | Test against the production provider |
| Sensitive values in logs | `EnableSensitiveDataLogging` left on | Disable it and redact parameters at the logger |
| Cross-tenant data returned | Filter applied after loading or missing from a query | Enforce tenant scope in the query and test isolation |

## Verification

This page is documentation-only. No EF Core project was built, no database was
migrated and no query was executed in this batch. On the target project, resolve
the EF Core and provider versions from the project files and run:

```bash
dotnet restore --locked-mode
dotnet build -warnaserror
dotnet test
dotnet ef migrations list
dotnet ef migrations has-pending-model-changes
```

`has-pending-model-changes` is available in the installed tooling version; if it
is not, use the equivalent pending-model check or compare the model snapshot.
Apply migrations to a disposable copy, test a concurrency conflict and a
rollback, then run one read endpoint against a production-like dataset and
confirm the query count and plan. A successful build does not prove SQL
translation, migration safety or database permissions.

## Sources

- EF Core documentation: <https://learn.microsoft.com/ef/core/>
- DbContext lifetime and configuration: <https://learn.microsoft.com/ef/core/dbcontext-configuration/>
- Tracking versus no-tracking queries: <https://learn.microsoft.com/ef/core/querying/tracking>
- Transactions: <https://learn.microsoft.com/ef/core/saving/transactions>
- `ExecuteUpdate` and `ExecuteDelete`: <https://learn.microsoft.com/ef/core/saving/execute-insert-update-delete>
- Concurrency conflicts: <https://learn.microsoft.com/ef/core/saving/concurrency>
- Applying migrations: <https://learn.microsoft.com/ef/core/managing-schemas/migrations/applying>
- Advanced performance topics: <https://learn.microsoft.com/ef/core/performance/advanced-performance-topics>

## Related

- `references/languages/csharp/csharp-dotnet.md` for C# language mechanics,
  async, project structure and EF Core conventions.
- `references/libraries/dotnet/dotnet.md` for runtime, SDK, publishing and
  framework selection.
- `references/engineering/databases/databases.md` for schema design, indexes,
  isolation and query plans.
- `references/application-types/web/backend.md` for request handling,
  authentication, authorisation and deployment.
