---
title: "GraphQL services: schema, resolvers and authorization"
topic: "application-types/graphql/graphql-services"
scope: "How to design and operate a GraphQL service with a stable schema, bounded query cost, resolver-level authorization and testable contracts"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://graphql.org/learn/
  - https://spec.graphql.org/
  - https://graphql.org/learn/authorization/
  - https://graphql.org/learn/performance/
  - https://www.apollographql.com/docs/graphos/schema-design/federated-schemas/federation
  - https://cheatsheetseries.owasp.org/cheatsheets/GraphQL_Cheat_Sheet.html
related:
  - references/application-types/backend-services/apis-and-networking.md
  - references/engineering/networking/advanced-networking.md
  - references/engineering/security/quality-security.md
---

# GraphQL services

GraphQL is a typed contract that lets clients ask for a shape instead of a fixed endpoint. The schema is a public API, the resolver graph is an execution plan, and the client controls the shape of the work. That flexibility is useful, but it removes the simple endpoint-level authorization and caching assumptions of a REST service.

This page covers schema design, resolver architecture, authorization, query cost control, batching, federation, caching and testing. Transport, HTTP semantics and general API security are covered by the linked pages.

## When to use this page

- You are building a GraphQL API, a gateway over existing services or a federated graph.
- A mobile client, web client and partner need different views of the same domain data.
- You need to diagnose N+1 resolver behaviour, expensive queries or field-level authorization failures.
- You are deciding whether GraphQL is appropriate at all.
- Do not use this page for simple CRUD with one client and one response shape; a well-designed REST endpoint is usually easier to cache, secure and operate.

## The model

A GraphQL request passes through:

1. **Parse** the document into an abstract syntax tree.
2. **Validate** it against the schema and the operation rules.
3. **Select** and coerce variables.
4. **Execute** the operation, resolving fields in a breadth-first traversal.
5. **Complete** values, applying null propagation and error handling.
6. **Serialize** the response.

The execution engine does not know how to fetch data. Resolvers do. A resolver returns a value, a promise or an error for one field. The engine calls parent resolvers first, then child resolvers for each object. This is why a naive `users { posts { comments { author } } }` query can issue hundreds of database queries even though the client made one HTTP request.

Three properties matter more than the transport:

- **The schema is the contract.** Changing a field's type, nullability or meaning breaks clients even if the URL is unchanged.
- **Cost is client-controlled.** Depth, field count, aliases, fragments and list arguments can multiply work. A query that is valid is not necessarily affordable.
- **Authorization is per field and per object.** Hiding a field in the UI is not authorization. A resolver must decide whether this caller may see this value on this object.

## Working knowledge

### Schema design

Design around domain concepts and client use cases, not around database tables. A table-per-type schema exposes storage details and makes later refactoring expensive.

```graphql
type Query {
  project(id: ID!): Project
  projects(first: Int!, after: String): ProjectConnection!
}

type Project {
  id: ID!
  name: String!
  owner: User!
  members(first: Int!, after: String): MemberConnection!
  createdAt: DateTime!
}

type ProjectConnection {
  edges: [ProjectEdge!]!
  pageInfo: PageInfo!
}

type ProjectEdge {
  cursor: String!
  node: Project!
}
```

Use these conventions deliberately:

- **Global IDs** encode type and identity so a client can pass an ID back to a `node(id:)` field without guessing the type.
- **Connections** make pagination explicit and let you add total counts or edges without changing the list field's shape.
- **Input types** group arguments and allow future optional fields.
- **Payload types** for mutations return the changed object plus user-facing errors, rather than relying only on transport status.
- **Nullability** is a contract. Marking a field non-null means one failure can null-propagate to its parent. Use non-null for invariants you can guarantee, not for optimism.
- **Deprecation** is a transition, not a deletion. Mark the old field, keep it working for the announced window, and monitor its use if the platform allows.

Do not expose internal table names, raw SQL errors or unrestricted filter objects. A filter language is part of the schema and needs the same review as an endpoint.

### Resolvers and batching

Keep resolvers thin. Put domain logic in services or use cases that can be tested without GraphQL. A resolver should authenticate, authorize, call the domain layer and map the result.

The N+1 problem appears when a list resolver returns objects and each child resolver performs a separate lookup. A per-request batching layer collects keys during one tick and issues one query:

```text
users resolver -> [User 1, User 2, User 3]
posts resolver for each user -> batch keys [1,2,3] -> one query
comments resolver for each post -> batch keys [...] -> one query
```

A DataLoader-style cache must be **per request**, not global. A global cache can leak data between users and returns stale values after a mutation. Batch size, query shape and error mapping need limits; a batch that is too large becomes its own denial-of-service vector.

### Authorization

Authenticate once per request, then authorize at the resolver or domain-service boundary. The context should carry an identity and the request's policy decisions, never a boolean such as `isAdmin` that every resolver trusts without checking the object.

- Check object-level access before returning a node, even when the client obtained the ID from another field.
- Check field-level access for sensitive attributes such as email, billing or internal notes.
- Apply the same policy to mutations and subscriptions. A read restriction that is not enforced on a mutation is a write vulnerability.
- Do not rely on introspection being disabled as a security control. It reduces discoverability, not unauthorized access.
- Return a consistent "not found or not authorized" response where revealing existence is a risk.
- Log authorization denials with the caller, operation name and object ID, but not the sensitive value.

The GraphQL specification allows partial success: some fields can return data while others return errors. Design errors so a client can distinguish a permission denial, a validation failure, a transient dependency failure and a bug. Do not put stack traces or database messages in the response.

### Query cost control

A valid query can still be too expensive. Apply several controls, not one:

| Control | What it limits | Caveat |
| --- | --- | --- |
| Maximum depth | Nested traversal | Deep but narrow queries can still be cheap; shallow broad queries can be expensive |
| Maximum complexity score | Field and list multipliers | The score is only as good as the cost model |
| Maximum aliases/fragments | Query expansion | Attackers can generate many variants |
| Pagination maximum | List size per field | Does not stop many small lists |
| Timeout and cancellation | Wall-clock work | Does not undo side effects |
| Persisted queries | Arbitrary document execution | Requires client release discipline |
| Rate limiting | Requests per identity/IP | A single expensive query can exhaust capacity |

A practical cost model assigns weights to fields, multiplies list fields by their requested page size or a default, and rejects the operation before execution if the total exceeds a budget. Log the computed cost with the operation name. Reject queries that request introspection or deprecated fields only if that matches a real product policy; do not present it as a security boundary.

Set a timeout at the request and data-source layers. If a resolver ignores cancellation, the timeout returns an error while the work continues in the background, which can still exhaust the pool.

### Federation and schema ownership

Federation is an organizational boundary, not a performance feature. Use it when separate teams own separate subgraphs and a gateway can compose them without a shared database.

- Give each entity a stable key and a clear owning subgraph.
- Document which subgraph may extend an entity and which fields it owns.
- Version the composed schema and test composition in CI.
- Watch for entity resolvers that fan out to many services.
- Do not federate a small application just to avoid designing module boundaries. A modular monolith with a single schema is often simpler.

### Caching

GraphQL's single POST endpoint is not automatically cacheable by HTTP proxies. Options include:

- GET requests with persisted operation IDs for CDN caching, subject to URL length and privacy constraints;
- a normalized client cache keyed by type and ID;
- server-side caching of expensive resolver results with explicit invalidation;
- HTTP cache headers only where the response is genuinely public and stable.

Never cache an authorized response across users unless the cache key includes the authorization context. A shared cache with a missing tenant key is a data leak, not a performance win.

## Testing and debugging

Test the schema and the operations separately:

- **Schema tests** catch accidental breaking changes: removed fields, changed types, changed nullability and removed enum values.
- **Operation tests** execute representative queries and mutations against a real service or a contract-compatible fake.
- **Authorization matrix** tests every role against every sensitive field and object relationship, including indirect access through a node ID.
- **Cost tests** assert that expensive queries are rejected before execution.
- **Error tests** check partial data, null propagation and error codes.
- **Subscription tests** cover connection lifecycle, authorization and backpressure if subscriptions are offered.

For debugging, capture the operation name, a hash of the document, variable names (not sensitive values), resolver timings and downstream query counts. GraphQL's field-level tracing is more useful than one total request duration. Reproduce expensive queries with the same variables and data distribution; an empty development database will not show the N+1.

## Security

GraphQL introduces a broad, discoverable surface and a client-controlled execution plan.

- Enforce authentication before execution and authorization in every resolver that touches protected data.
- Limit query depth, complexity, aliases and batch size.
- Disable or restrict introspection only as a product decision; do not treat it as access control.
- Validate and cap all list arguments, filter objects and sort keys.
- Use persisted queries or an allowlist for high-risk public endpoints.
- Set request, resolver and data-source timeouts; cancel downstream work.
- Rate-limit by identity and by operation cost, not only by IP.
- Avoid exposing internal error messages, SQL, stack traces or service names.
- Protect against batching attacks: many aliases can turn one request into thousands of authentication attempts or lookups.
- Review subscriptions for authorization on every event, not only at subscription creation.

## Performance

Measure resolver time, downstream query count and payload size. A fast HTTP response can hide a slow field that the client did not request in the test.

- Batch per request and cache only within that request unless the data is genuinely shared and safe to cache.
- Select only the columns needed for the requested fields; do not `SELECT *` and filter in the resolver.
- Paginate every list; cap page size at the schema boundary.
- Avoid resolving fields that the client did not request; the execution engine already does this, but a parent resolver may eagerly load them.
- Compress large responses and set a maximum response size.
- Measure p50/p95/p99 by operation name and by field. A single slow field can dominate a dashboard that only tracks the endpoint.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| One query issues hundreds of SQL statements | N+1 resolvers | Add per-request batching; inspect query counts |
| A valid query exhausts memory | Unbounded list, deep recursion or huge aliases | Cap depth, complexity, page size and response bytes |
| User sees another tenant's field | Missing object-level authorization or shared cache key | Enforce policy in the resolver; scope cache keys to caller/tenant |
| Mutation succeeds but the client sees an error | Partial completion or serialization failure | Use a payload type; make retries idempotent; log the operation |
| Errors leak SQL or stack traces | Raw exception returned through GraphQL | Map to stable error codes; log details server-side |
| Schema change breaks a client silently | No contract test or deprecation window | Add schema diff checks and maintain deprecated fields |
| Gateway is slow but subgraphs are fast | Entity resolution fan-out or composition overhead | Measure per subgraph and per entity; cache or reshape |

## Verification

This page is documentation-only. No GraphQL server, schema, resolver or query was executed for this batch. To verify an implementation:

1. Resolve the GraphQL server, gateway and client versions from the project; do not assume a feature from this page exists in the installed version.
2. Run schema diff and operation contract tests in CI.
3. Execute the authorization matrix against a real service with multiple tenants and roles.
4. Send representative expensive queries and confirm the cost limiter rejects them before downstream work starts.
5. Measure resolver timings and query counts for the largest realistic operation.
6. Verify that errors returned to clients contain no internal details.

## Sources

- GraphQL learn: <https://graphql.org/learn/>
- GraphQL specification: <https://spec.graphql.org/>
- GraphQL authorization: <https://graphql.org/learn/authorization/>
- GraphQL performance: <https://graphql.org/learn/performance/>
- Apollo Federation: <https://www.apollographql.com/docs/graphos/schema-design/federated-schemas/federation>
- OWASP GraphQL Cheat Sheet: <https://cheatsheetseries.owasp.org/cheatsheets/GraphQL_Cheat_Sheet.html>

## Related

- [APIs and networking](../backend-services/apis-and-networking.md): HTTP, GraphQL's transport context, gRPC and realtime APIs.
- [Advanced networking](../../engineering/networking/advanced-networking.md): timeouts, proxies, TLS and failure behaviour on the network path.
- [Quality and security](../../engineering/security/quality-security.md): threat modelling, input handling and secure review.