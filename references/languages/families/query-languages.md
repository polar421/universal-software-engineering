---
title: "Query language comparison: SQL dialects, GraphQL, SPARQL, Cypher and MongoDB"
topic: "languages/families/query-languages"
scope: "Cross-engine SQL comparison and graph, document and semantic query languages; the SQL language page owns SQL mechanics"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.postgresql.org/docs/current/
  - https://dev.mysql.com/doc/refman/8.4/en/
  - https://learn.microsoft.com/en-us/sql/t-sql/language-reference
  - https://docs.oracle.com/en/database/oracle/oracle-database/
  - https://sqlite.org/lang.html
  - https://graphql.org/learn/
  - https://www.w3.org/TR/sparql11-query/
  - https://neo4j.com/docs/cypher-manual/current/
  - https://www.mongodb.com/docs/manual/tutorial/query-documents/
related:
  - references/engineering/databases/databases.md
  - references/application-types/backend-services/apis-and-networking.md
  - references/languages/sql/sql.md
---

# Query Languages

A query language is a contract between the application and an optimiser. The
same logical question can be fast or catastrophic depending on how it is
expressed, which indexes exist, and which dialect is parsing it. This page
covers the SQL that transfers between engines, the places where dialects
diverge, and the query languages used for graphs, documents and linked data.

SQL has a dedicated canonical page at `references/languages/sql/sql.md`. This
page remains the cross-engine comparison and the home of GraphQL, SPARQL,
Cypher and MongoDB. Read the SQL page for three-valued logic, schema
constraints, transaction isolation, migrations and plan-reading mechanics.

## Contents

- When to use this page
- SQL across engines
- Dialect divergence
- Stored programs
- GraphQL
- SPARQL
- Cypher
- MongoDB query language
- Time-series, observability and cloud query languages
- Verification
- Sources
- Related

## When to use this page

- Writing SQL that must run on more than one engine.
- Debugging a query that is slow, returns wrong rows, or locks.
- Choosing between a relational query, a document query and a graph traversal.
- Reviewing code for SQL injection or unsafe query construction.
- Designing a GraphQL schema or MongoDB aggregation pipeline.

Storage engines, indexing internals and transactions are covered in
`references/engineering/databases/databases.md`; API design in
`references/application-types/backend-services/apis-and-networking.md`.

## SQL across engines

SQL mechanics are owned by the canonical SQL page at
`references/languages/sql/sql.md`: three-valued logic, schema constraints, joins
and windows, transaction isolation, migrations, plan reading, testing and
parameterised queries. This page keeps the cross-engine comparison and the
query languages that are not SQL. Verify a dialect detail against its own
documentation before relying on it.

## Dialect divergence

The differences below are the ones that break "portable" SQL most often. Verify
against the target engine's documentation before relying on a detail; SQL
standards lag vendor implementations.

| Concern | PostgreSQL | MySQL / MariaDB | SQL Server (T-SQL) | Oracle (PL/SQL) | SQLite |
| --- | --- | --- | --- | --- | --- |
| Auto id | `GENERATED ALWAYS AS IDENTITY` | `AUTO_INCREMENT` | `IDENTITY(1,1)` | `GENERATED ... AS IDENTITY` | `INTEGER PRIMARY KEY` (rowid) |
| Row limit | `LIMIT n` / `FETCH FIRST` | `LIMIT n` | `TOP n` / `OFFSET ... FETCH` | `FETCH FIRST n ROWS ONLY` | `LIMIT n` |
| String concat | `||` or `concat()` | `CONCAT()` (`||` is OR by default) | `+` or `CONCAT()` | `||` | `||` |
| Boolean | native `boolean` | `TINYINT(1)` convention | `BIT` | `NUMBER(1)` convention | `0/1` |
| Current time | `now()` / `CURRENT_TIMESTAMP` | `NOW()` | `SYSDATETIME()` | `SYSDATE` / `SYSTIMESTAMP` | `datetime('now')` |
| Upsert | `ON CONFLICT` | `ON DUPLICATE KEY UPDATE` | `MERGE` | `MERGE` | `ON CONFLICT` |
| JSON type | `jsonb` | `JSON` | `NVARCHAR` + JSON functions | `JSON` (21c+) | JSON1 functions |
| Identifier case | folds to lower | platform-dependent | case-insensitive collation | folds to upper | case-insensitive |
| `RETURNING` | yes | limited (MariaDB) | `OUTPUT` | `RETURNING INTO` | yes (3.35+) |

Portability strategy: keep the schema DDL per engine, keep the application's
query layer behind a repository interface, and use a migration tool that
understands each dialect. An ORM hides simple differences and leaks on complex
ones; that is acceptable if the leak is tested.

## Stored programs

| Engine | Language | Unit | Notes |
| --- | --- | --- | --- |
| PostgreSQL | PL/pgSQL (also SQL, Python, others) | `CREATE FUNCTION` / `PROCEDURE` | Functions run in a transaction; `SECURITY DEFINER` needs a locked `search_path` |
| MySQL/MariaDB | SQL/PSM | `CREATE PROCEDURE` / `FUNCTION` | Delimiter handling; definer privileges travel with the routine |
| SQL Server | T-SQL | `CREATE PROCEDURE` / `FUNCTION` | Batch separators (`GO`) are client-side, not T-SQL |
| Oracle | PL/SQL | Package / procedure / function | Packages give versioned APIs and session state |
| SQLite | none | — | Use application code; triggers and views only |

Put business rules in the application unless the rule must hold for every
writer, including batch jobs and other services. When it must, a constraint,
trigger or stored procedure is the correct place — and it needs tests like any
other code.

## GraphQL

GraphQL is a query language for an API, not a database language. The schema is
the contract; resolvers fetch data.

```graphql
type Query {
  customer(id: ID!): Customer
  orders(first: Int = 20, after: String): OrderConnection!
}

type Customer {
  id: ID!
  name: String!
  orders(first: Int = 20, after: String): OrderConnection!
}
```

```graphql
query CustomerWithOrders($id: ID!) {
  customer(id: $id) {
    name
    orders(first: 5) {
      edges { node { id total } }
    }
  }
}
```

Production concerns:

- **N+1 queries.** Nested resolvers fetch per parent. Batch with DataLoader or
  join in the parent resolver.
- **Cost limits.** Depth and complexity limits, plus timeouts; otherwise one
  query can exhaust the backend.
- **Authorisation per field.** A schema-level check is not enough when fields
  expose different data.
- **Introspection and playgrounds** are development features; disable them or
  protect them in production.
- **Caching.** Persisted queries and response caching require stable shapes;
  GraphQL's flexibility is the enemy of simple HTTP caching.

## SPARQL

SPARQL queries RDF triples. Graph patterns match subject-predicate-object;
`OPTIONAL` is a left join, `FILTER` applies expressions, and `SERVICE` federates
across endpoints.

```sparql
PREFIX ex: <https://example.org/>
PREFIX rdfs: <http://www.w3.org/2000/01/rdf-schema#>

SELECT ?name ?country
WHERE {
  ?person a ex:Person ;
          rdfs:label ?name ;
          ex:country ?country .
  FILTER (LANG(?name) = "en")
}
ORDER BY ?name
LIMIT 100
```

SPARQL endpoints are often public and expensive; always bound the result and
avoid unbounded property paths. Blank-node identity and literal typing are the
usual sources of "why did this not match".

## Cypher

Cypher (Neo4j and compatible engines) expresses graph patterns with ASCII art.
Nodes and relationships are matched with labels and properties.

```cypher
MATCH (c:Customer {id: $customerId})-[:PLACED]->(o:Order)
WHERE o.createdAt >= date('2026-01-01')
RETURN c.name AS customer, count(o) AS orders, sum(o.total) AS revenue
ORDER BY revenue DESC
LIMIT 10
```

```cypher
// Variable-length path with a bound; unbounded traversal is a denial-of-service risk
MATCH p = (a:Person {id: $id})-[:KNOWS*1..3]->(b:Person)
RETURN b.id, length(p) AS hops
LIMIT 100
```

`MERGE` is a match-or-create operation and is not atomic under concurrency
without a uniqueness constraint; create the constraint first. Always bound
variable-length paths and use `PROFILE` to see actual row counts.

## MongoDB query language

MongoDB queries are documents. Filters use operators (`$eq`, `$gt`, `$in`,
`$elemMatch`); updates use `$set`, `$inc`, `$push`. The aggregation pipeline is
the equivalent of SQL's `GROUP BY`, joins and window functions.

```javascript
db.orders.find(
  { customerId: ObjectId("..."), createdAt: { $gte: ISODate("2026-01-01") } },
  { _id: 0, total: 1, createdAt: 1 }
).sort({ createdAt: -1 }).limit(20);
```

```javascript
db.orders.aggregate([
  { $match: { createdAt: { $gte: ISODate("2026-01-01") } } },
  { $group: { _id: "$customerId", revenue: { $sum: "$total" }, orders: { $sum: 1 } } },
  { $sort: { revenue: -1 } },
  { $limit: 10 },
  { $lookup: {
      from: "customers", localField: "_id",
      foreignField: "_id", as: "customer"
  } },
  { $unwind: "$customer" },
  { $project: { _id: 0, name: "$customer.name", revenue: 1, orders: 1 } }
]);
```

Use `explain("executionStats")` and check `totalDocsExamined` against
`nReturned`; a large ratio means a missing or unused index. `$lookup` is a join
and has the same cost characteristics. Document shape is a schema decision:
embed data read together, reference data that changes independently, and avoid
unbounded arrays inside documents.

## Time-series, observability and cloud query languages

Operational data rarely fits a single relational schema. Metrics, logs, traces,
events and entity graphs each have a query language shaped by their storage
model. Learn the evaluation model before copying a query between systems.

### InfluxQL and Flux

InfluxQL is SQL-like and works against InfluxDB's measurement/tag/field model.
Flux is a functional pipeline language (now in maintenance mode in InfluxDB 3;
check the current product direction before starting new work).

```flux
from(bucket: "metrics")
  |> range(start: -1h)
  |> filter(fn: (r) => r._measurement == "http_requests")
  |> aggregateWindow(every: 1m, fn: mean, createEmpty: false)
```

Tags are indexed dimensions; fields are values. High-cardinality tags are the
usual cause of memory blowups.

### PromQL

PromQL queries time series by metric name and labels. Instant vectors have one
sample per series; range vectors have a window. `rate()` needs a counter and at
least two samples; `histogram_quantile()` works on bucket series.

```promql
sum by (route) (
  rate(http_requests_total{status=~"5.."}[5m])
)
/
sum by (route) (
  rate(http_requests_total[5m])
)
```

Labels are the schema. Avoid unbounded label values (user IDs, raw URLs); they
create cardinality explosions that no query optimisation can fix.

### LogQL

Loki's LogQL selects streams by labels, then filters lines and can produce
metrics from logs.

```logql
{namespace="prod", app="api"} |= "error"
  | json
  | line_format "{{.method}} {{.path}} {{.status}}"
```

Filter as early as possible; parsing every line is expensive. Label strategy is
again the dominant design decision.

### Kusto Query Language (KQL)

KQL is a pipelined query language used by Azure Data Explorer, Microsoft
Sentinel and related services. It reads left-to-right through tabular operators.

```kusto
Requests
| where Timestamp > ago(1h)
| summarize Failures = countif(StatusCode >= 500) by bin(Timestamp, 5m), Route
| order by Timestamp asc
```

KQL is not T-SQL and not PromQL; `summarize`, `extend`, `project` and `join`
have specific semantics. Time filtering first is both correctness and cost.

### PartiQL

PartiQL is a SQL-compatible query language for semi-structured data, used by
AWS services such as DynamoDB and S3. It supports nested data and `MISSING`
semantics that differ from SQL `NULL`.

```sql
SELECT customer.id, order.total
FROM orders
WHERE order.status = 'shipped'
```

Check the target service's supported subset; "PartiQL" does not mean every
feature works on every implementation.

### SurrealQL

SurrealQL is the query language of SurrealDB, combining record links, graph
traversal and SQL-like statements.

```sql
SELECT name, ->purchased->product.name AS products
FROM user:alice;
```

Graph edges are records; traversal syntax is part of the language. It is not
Cypher or GQL, despite surface similarities.

### Gremlin

Gremlin is a traversal language for property graphs, with imperative steps over
vertices and edges.

```groovy
g.V().hasLabel('person').has('name', 'alice')
 .out('purchased').values('name').limit(10)
```

Gremlin is supported by TinkerPop-compatible databases; traversal order and
index usage vary by backend. Cypher is declarative and Neo4j-specific; GQL is
the emerging ISO graph query standard. Do not assume portability between them.

### Choosing by data model

| Data | Query language | Watch |
| --- | --- | --- |
| Metrics | PromQL | Label cardinality, counter resets |
| Logs | LogQL | Parse cost, label design |
| Events/tables in a lake | SQL (DuckDB/Trino/Spark) | File layout and partition pruning |
| Distributed traces | vendor query language | Sampling and span cardinality |
| Documents | MongoDB query / PartiQL | Index shape, missing vs null |
| Property graph | Cypher/Gremlin/GQL | Traversal cost, backend differences |
| RDF | SPARQL | Blank nodes, inference, endpoint limits |

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | Client libraries and servers run natively; `psql`/`mysql`/`sqlite3` CLIs. |
| Windows | Same engines; ODBC/ADO.NET drivers; named instances and service accounts. |
| Cross-compilation | SQL is portable only in the subset you test; drivers and extensions are platform-specific. |
| Packaging | Migrations as versioned files, extensions, seed data; always have a rollback plan. |
| Security | Parameterise every value, least-privilege roles, row-level security, audit slow queries. |
| Debugging | `EXPLAIN (ANALYZE, BUFFERS)`, query logs, `pg_stat_statements`, deadlock graphs. |

## Verification

| Question | Check |
| --- | --- |
| Does the query return the intended grain? | Compare `COUNT(*)` with `COUNT(DISTINCT key)`; look for fan-out after joins |
| Is it using an index? | `EXPLAIN ANALYZE`, `EXPLAIN`, `PROFILE`, `executionStats` |
| Is it correct with NULLs? | Test rows with `NULL` in join keys and `NOT IN` subqueries |
| Is it injection-safe? | Search for string concatenation into query text; test a quote in every input |
| Does it work on the other dialect? | Run the integration test against each supported engine, not only the developer's |
| Is the GraphQL query bounded? | Depth/cost limit test with a deeply nested query |
| Is the graph traversal bounded? | Variable-length path has an upper bound and a `LIMIT` |

## Sources

- PostgreSQL documentation: <https://www.postgresql.org/docs/current/>
- MySQL reference manual: <https://dev.mysql.com/doc/refman/8.4/en/>
- T-SQL language reference: <https://learn.microsoft.com/en-us/sql/t-sql/language-reference>
- Oracle Database documentation: <https://docs.oracle.com/en/database/oracle/oracle-database/>
- SQLite language documentation: <https://sqlite.org/lang.html>
- GraphQL learn: <https://graphql.org/learn/>
- SPARQL 1.1 Query Language: <https://www.w3.org/TR/sparql11-query/>
- Neo4j Cypher manual: <https://neo4j.com/docs/cypher-manual/current/>
- MongoDB query documents: <https://www.mongodb.com/docs/manual/tutorial/query-documents/>

## Related

- `references/engineering/databases/databases.md` — engines, indexes, transactions and migrations.
- `references/application-types/backend-services/apis-and-networking.md` — API shapes and query exposure.
- `references/languages/families/data-scientific.md` — analysis tools that consume these results.
