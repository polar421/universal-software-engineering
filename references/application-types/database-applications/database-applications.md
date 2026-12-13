---
title: "Database applications: schema browsers, query editors and safe transactions"
topic: "application-types/database-applications/database-applications"
scope: "How to design a database client application around metadata, streaming results, explicit transactions, credential safety and honest testing"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.postgresql.org/docs/current/
  - https://www.postgresql.org/docs/current/transaction-iso.html
  - https://www.sqlite.org/docs.html
  - https://www.sqlite.org/lang_transaction.html
  - https://www.sqlite.org/wal.html
  - https://learn.microsoft.com/en-us/sql/odbc/reference/odbc-overview
related:
  - references/engineering/databases/databases.md
  - references/engineering/production/database-production.md
  - references/application-types/desktop/advanced-desktop.md
---

# Database applications

A database application is a client with a dangerous amount of authority. It holds credentials, sends arbitrary statements, renders untrusted values and can commit destructive changes. The hard part is not drawing a grid; it is keeping metadata, result streaming, transaction state and credential handling correct under failure.

This page covers desktop and local-first database tools: schema browsers, query editors, data grids, migration consoles and administrative clients. Database engine internals, schema modelling, indexing and production operation belong to the linked database and production pages.

## When to use this page

- You are building a SQL client, an internal data browser, an admin console or a migration review tool.
- You need to decide how a query editor, result grid and transaction state fit together.
- You are connecting a desktop application to PostgreSQL, SQLite, MySQL, SQL Server or a driver that exposes similar concepts.
- You are reviewing a tool that stores database passwords or can run arbitrary SQL on a production system.
- Do not use this page for database design or engine tuning. Read `references/engineering/databases/databases.md` and `references/engineering/production/database-production.md` for those.

## The model

A database client has five boundaries:

| Boundary | Responsibility | Common failure |
| --- | --- | --- |
| Profile store | Names, hosts, ports, TLS mode, identity | Secret in plaintext; wrong database selected |
| Connection/session | Authentication, session settings, transaction state | Implicit commit; leaked connection |
| Metadata layer | Schemas, tables, columns, indexes, routines | Stale cache; permission errors shown as empty |
| Statement layer | Parse, classify, execute, cancel, fetch | Multiple statements committed by accident |
| Result layer | Stream, transform, render, export | Entire result set loaded into memory |

The client should model a **session** explicitly. A session owns one connection, one transaction state, one selected database and a set of session settings. A toolbar label such as "autocommit" is not a transaction model. The state machine needs at least: idle, active, failed and aborted, and the UI must show which one applies to the current tab.

Metadata is a cache, not the source of truth. Read it with the database's own catalog or information schema, scope it to the current database and user, and invalidate it after DDL, reconnect or a manual refresh. A permission denial is not the same as an empty schema.

## Working knowledge

### Project structure

Keep the driver, the query engine and the UI separate. A useful shape is:

```text
src/
  app/            windows, commands, routing, state
  metadata/       catalog queries and cache
  query/          parsing, classification, execution, cancellation
  results/        streaming, paging, formatting, export
  connections/    profiles, drivers, TLS, tunnels, health checks
  history/        local history, redaction, retention
  tests/          unit, driver integration, UI contract
```

The driver adapter is the only place that knows a vendor's parameter syntax, catalog tables, error codes and cancellation mechanism. Everything above it works with a normalized model: database, schema, relation, column type, nullable flag, primary key and capability flags.

### Connections and credentials

- Store passwords in the operating system's credential store or a dedicated secret manager, not in a JSON settings file.
- Support TLS modes explicitly. A "use SSL" checkbox is ambiguous because it can mean encrypt, verify the certificate, or verify the host name.
- Prefer a read-only role and a read replica for exploration. Do not make "read-only mode" a client-side filter that the server does not enforce.
- Set connection and statement timeouts. A client that can wait forever is a client that cannot be closed cleanly.
- Treat SSH tunnels, proxy commands and driver paths as executable configuration. They are a code-execution surface if an attacker can edit the profile.
- Keep history local by default. SQL text often contains personal data, internal identifiers and credentials pasted by mistake.

A connection profile is configuration, but its secret is not. Exporting a profile should produce a file that another machine can use only after the user re-enters the secret. Do not hide this behind "convenience".

### Metadata introspection

Use parameterized catalog queries and filter by the current database and user. For PostgreSQL, the system catalogs and `information_schema` expose different levels of detail; prefer the catalog views when you need indexes, constraints or ownership. SQLite exposes schema through `sqlite_schema` and pragma functions; do not assume a fixed `information_schema`.

A practical metadata refresh is:

1. Read databases/schemas visible to the session.
2. Read relations and their columns, types and nullability.
3. Read primary keys, unique constraints, foreign keys and indexes.
4. Read views, routines and triggers only if the UI exposes them.
5. Mark objects whose definition could not be read, rather than hiding them.
6. Cache with a generation number; discard the cache on reconnect or DDL.

Type mapping is display logic, not a reason to rewrite values. Preserve the driver's original representation for export. A UUID, decimal, timestamp with time zone, `bytea` and JSON value should not all become strings before the user can copy them.

### Query editor

A query editor needs a statement model. Users select text, execute the current statement or run a script. Those are different operations.

- Split scripts with a dialect-aware lexer that understands quoted strings, dollar-quoted bodies, comments and statement terminators. A regular expression will fail on PostgreSQL functions and SQL Server batches.
- Show the exact statement that will run, including the selected database and role.
- Classify statements as read, write, DDL or transaction control before running them. Use that classification for confirmation and for read-only mode.
- Make cancellation a first-class command. The adapter must call the driver's cancel API or close the connection; a UI-only "stop" button does not stop the server.
- Render errors with the vendor code, position, detail and hint, but redact connection strings and credentials.
- Keep the last successful result per tab, not one global result grid.

Multiple statements in one request can leave the session in an unexpected transaction state. If the driver supports it, execute one statement at a time and stop on the first error. If the product intentionally supports scripts, show the transaction boundary and make rollback explicit.

### Streaming and large results

Never fetch an unbounded result set into the UI process. Use a server-side cursor, a streaming row callback or keyset pagination, depending on the driver. Render a bounded window and fetch more as the user scrolls. Keep a hard cap on rows and bytes per result, with a visible truncation notice.

Backpressure matters. If the UI cannot consume rows as fast as the server sends them, the client must pause fetching rather than queueing everything in memory. Export should stream to a file and report progress; it should not materialize the table first.

### Transactions

Expose transaction state as data, not as a modal dialog. A useful state machine is:

```text
idle --BEGIN--> active --COMMIT--> idle
                    |  \--ROLLBACK--> idle
                    \--error--> aborted --ROLLBACK--> idle
```

- Do not auto-commit a statement just because the user pressed Enter.
- Do not run DDL inside an open transaction unless the engine supports transactional DDL and the user understands the consequence.
- On disconnect, assume the server rolls back; do not tell the user a commit succeeded without a successful response.
- For long-running transactions, show duration and warn about locks, vacuum pressure and replication lag.
- If the tool offers "commit and close", make the order explicit: commit, verify, then release the connection.

### Migrations and destructive actions

A client can review and run migrations, but it should not silently apply them on startup. Show the planned statements, the target database, the current schema version and a backup or restore point. Run migrations under a lock or a single-runner mechanism supplied by the migration tool. If the tool cannot guarantee that, stop and use a dedicated migration runner.

Destructive actions need a typed confirmation or a preview of affected rows. "Are you sure?" is not a safety mechanism. A `DELETE` without a `WHERE` clause, a `DROP` and a table rewrite deserve different warnings.

### Packaging and updates

Desktop clients bundle drivers, TLS libraries and sometimes a local database. Pin the driver version in the lockfile, test the packaged artifact rather than the development environment, and verify that the TLS trust store is the one users expect. If the app ships a local SQLite database, handle file locking, WAL sidecar files, backups and schema upgrades as part of the application lifecycle.

## Testing and debugging

Test against real database versions in disposable containers or temporary files, not only mocks. A driver mock will not reproduce transaction semantics, cancellation or type conversion.

Cover these cases:

- connect, fail authentication, and reconnect after the server closes the socket;
- metadata for an empty schema, a schema with no privileges, and a schema with quoted or non-ASCII identifiers;
- one statement, a multi-statement script, a syntax error and a cancelled statement;
- commit, rollback, error inside a transaction, and disconnect mid-transaction;
- a result larger than the memory cap, a wide row and a value that cannot be rendered;
- export with embedded newlines, delimiters and binary data;
- upgrade from the previous app version with an existing profile store.

For debugging, log the connection identifier, database, role, statement classification and duration. Never log the password, full connection string or unredacted parameter values. Capture the server-side error code; a generic "query failed" hides the difference between a permission error and a deadlock.

## Security

The client is a confused-deputy risk. It has credentials and can run SQL, so the user interface must not become a way to run unintended statements.

- Parameterize values. Identifiers cannot be bound as ordinary parameters; quote them with the driver's identifier quoting function and validate them against the introspected catalog.
- Do not interpolate table names, sort columns or schema names from untrusted input. Use an allowlist of known objects.
- Enforce read-only mode with a server-side role or transaction mode, not a client-side string check.
- Protect against malicious result content: HTML/CSV formula injection, terminal escape sequences and huge cell values.
- Verify TLS certificates and host names by default. Offer an explicit, visibly unsafe option for development only.
- Store secrets in the OS keychain. Clear them from memory where the platform allows it, and never include them in crash reports.
- Treat imported connection files, query history and exported data as sensitive.
- Audit destructive statements and privilege changes locally; if the product supports teams, send audit events to a controlled backend.

## Performance

Perceived performance is mostly metadata and result handling, not raw query speed. Measure startup to first usable window, time to list a large schema, time to first row, scroll smoothness and export throughput.

- Fetch metadata lazily: databases, then schemas, then relations, then columns.
- Avoid one catalog query per table. Batch by schema and cache with a generation.
- Use prepared statements for repeated execution, but do not assume preparation is free or that every driver supports it uniformly.
- Keep the UI thread free of driver work. Use a worker or async runtime and send bounded batches to the renderer.
- Virtualize grids; do not create one widget per cell for a million-row result.
- For SQLite, understand WAL mode and checkpoint behaviour before promising concurrent read/write performance.
- Measure with a representative schema and result shape. A local empty database is not a benchmark.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| "Query succeeded" but data is missing | Autocommit or transaction state differs from what the UI shows | Show session state; commit explicitly; verify with a fresh read |
| App hangs after Stop | The driver cancel was not called or the connection is still busy | Implement adapter-level cancel; close and discard the connection if needed |
| Schema appears empty | Permission denied, wrong database, or stale cache | Show permission errors; refresh metadata; scope catalog queries to the session |
| Memory grows with result size | Full materialization or unbounded fetch | Stream, page, cap rows/bytes and apply backpressure |
| Credentials appear in logs | Connection string or parameters logged | Redact at the logging boundary; rotate the exposed secret |
| Migration fails halfway | No transaction, no lock, or mixed DDL support | Use a migration runner with checksums and a single runner; restore from backup |
| Copy/export corrupts data | Type coercion, delimiter or encoding loss | Preserve driver values; use a binary-safe export format; test round trips |
| TLS "works" in development only | Certificate or host-name verification disabled | Verify by default; document the development exception |

## Verification

This page is documentation-only. No client, driver, query or migration was built or executed for this batch. To verify an implementation:

1. Resolve the driver and database versions with the project lockfile and the server's version query; do not trust this page for a version-specific API.
2. Run the integration cases above against disposable databases.
3. Inspect the packaged application's TLS trust store and credential storage.
4. Confirm that cancellation reaches the server and that the session is recoverable or deliberately discarded.
5. Measure metadata load, first-row latency, scroll memory and export throughput on a representative schema.
6. Record what was observed and on which platform; a successful local SQLite test is not evidence for a remote PostgreSQL deployment.

## Sources

- PostgreSQL documentation: <https://www.postgresql.org/docs/current/>
- PostgreSQL transaction isolation: <https://www.postgresql.org/docs/current/transaction-iso.html>
- SQLite documentation: <https://www.sqlite.org/docs.html>
- SQLite transactions: <https://www.sqlite.org/lang_transaction.html>
- SQLite write-ahead logging: <https://www.sqlite.org/wal.html>
- Microsoft ODBC overview: <https://learn.microsoft.com/en-us/sql/odbc/reference/odbc-overview>

These sources describe mechanisms and vendor behaviour. They do not certify a particular client design, driver version or deployment.

## Related

- [Databases](../../engineering/databases/databases.md): schema design, indexes, isolation and engine choice.
- [Database production](../../engineering/production/database-production.md): operating a database under real workloads, backups and recovery.
- [Advanced desktop](../../application-types/desktop/advanced-desktop.md): window, state, settings and packaging architecture for desktop clients.