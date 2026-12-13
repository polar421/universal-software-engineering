---
title: "APIs and networking: protocols, contracts and edge behaviour"
topic: "application-types/backend-services/apis-and-networking"
scope: "How HTTP, gRPC, GraphQL and realtime APIs work, and how to design, secure and operate the network edge"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://www.rfc-editor.org/rfc/rfc9110
  - https://www.rfc-editor.org/rfc/rfc9113
  - https://grpc.io/docs/
  - https://graphql.org/learn/
  - https://developer.mozilla.org/en-US/docs/Web/API/WebSockets_API
related:
  - references/application-types/web/backend.md
  - references/application-types/backend-services/distributed-systems.md
  - references/engineering/security/quality-security.md
---

# APIs and networking

An API is a contract, and the network is a failure domain. Most incidents that
look like "the API is slow" are DNS, TLS, connection pooling, retries, head-of-
line blocking or a proxy timeout. Most API breakages that look like "the client
is wrong" are an undocumented semantic change.

## When to use this page

- Designing or changing an HTTP, gRPC, GraphQL or WebSocket API.
- Debugging timeouts, TLS errors, 502/504s or connection exhaustion.
- Choosing between REST, gRPC, GraphQL and realtime transports.
- Adding auth, rate limiting, caching or pagination.
- Reviewing a public contract for compatibility.

For server architecture see `web/backend.md`; for multi-service failure patterns
see `backend/distributed-systems.md`.

## Contents

1. HTTP semantics
2. REST API design
3. Errors, pagination and idempotency
4. gRPC and protobuf
5. GraphQL
6. Realtime: WebSockets, SSE, webhooks
7. Transport: TCP, UDP, QUIC, DNS, TLS
8. Proxies, load balancers and timeouts
9. Auth and rate limiting
10. Caching
11. Failure modes
12. Verification

## HTTP semantics

RFC 9110 defines methods as safe or idempotent; caches and clients rely on it.

| Method | Safe | Idempotent | Body | Typical use |
| --- | --- | --- | --- | --- |
| GET | yes | yes | no | Read a resource |
| HEAD | yes | yes | no | Metadata |
| POST | no | no | yes | Create, non-idempotent action |
| PUT | no | yes | yes | Replace at a known URI |
| PATCH | no | no | yes | Partial update |
| DELETE | no | yes | optional | Remove |

Status codes that carry meaning: 200/201/204, 301/304/307/308, 400/401/403/404/
405/409/410/412/415/422/429, 500/501/502/503/504.

Rules:

- 401 means unauthenticated; 403 means authenticated but not allowed.
- 404 for absent resources; do not use it to hide authorization failures unless
  preventing enumeration is deliberate.
- 409 for state conflicts; 422 for semantically invalid but well-formed input.
- Never return 200 with an error body for a failed request.
- `Cache-Control`, `ETag`, `Last-Modified`, `Vary` are part of the contract.
- Content negotiation via `Accept`; return 406 when unsatisfiable.
- Use `Location` on 201; `Retry-After` on 429/503.

HTTP/2 and HTTP/3 change transport, not semantics. HTTP/2 multiplexes streams
over one connection (avoiding HTTP/1.1 head-of-line blocking at the request
level); HTTP/3 uses QUIC over UDP and reduces handshake latency.

## REST API design

- Resources are nouns, plural, stable: `/invoices/{id}/lines`.
- Actions that are not CRUD can be sub-resources or explicit verbs:
  `POST /invoices/{id}/send`.
- Version in the path (`/v1/...`) or media type; choose one and document it.
- Filtering, sorting and pagination are query parameters with documented
  defaults and limits.
- Return representations, not database rows; shape for the consumer.
- Use ISO 8601 UTC timestamps, explicit units, and stable enums.
- Do not expose sequential ids when enumeration is a risk; use UUIDs/ULIDs or
  enforce authorization (preferably both).

Example contract:

```http
GET /v1/invoices?status=open&limit=50&cursor=eyJpZCI6MTIzfQ
Authorization: Bearer <token>

HTTP/1.1 200 OK
Content-Type: application/json
Cache-Control: private, no-store

{
  "items": [{ "id": "inv_01H...", "status": "open", "total": { "amount": "1200.00", "currency": "EUR" } }],
  "next_cursor": "eyJpZCI6MTczfQ"
}
```

## Errors, pagination and idempotency

**Error shape**: one schema everywhere.

```json
{
  "error": {
    "code": "invoice_not_found",
    "message": "No invoice with that id.",
    "request_id": "req_01H...",
    "details": [{ "field": "id", "issue": "unknown" }]
  }
}
```

Clients branch on `code`, not on prose. Never leak stack traces or SQL.

**Pagination**: offset pagination is easy but unstable under inserts and slow at
depth. Cursor/keyset pagination is stable and efficient; document the cursor as
opaque. Always cap `limit`.

**Idempotency**: retries are normal. For non-idempotent writes, accept an
`Idempotency-Key`, store the key with the response, and return the stored
response for repeats within a window. Alternatively use a natural unique
constraint and upsert.

### A worked contract

A contract that names the idempotency requirement and the error media type
prevents the two most common integration bugs: duplicate writes on retry and
clients that cannot parse failures.

```yaml
openapi: 3.1.0
info:
  title: Invoices API
  version: "1.0"
paths:
  /v1/invoices:
    post:
      summary: Create an invoice
      parameters:
        - name: Idempotency-Key
          in: header
          required: true
          schema: { type: string, minLength: 16 }
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required: [customer_id, amount_cents]
              properties:
                customer_id: { type: string }
                amount_cents: { type: integer, minimum: 1 }
      responses:
        "201":
          description: Created
          content:
            application/json:
              schema:
                type: object
                properties:
                  id: { type: string }
                  status: { type: string }
        "409":
          description: Conflict
          content:
            application/problem+json:
              schema:
                type: object
                properties:
                  title: { type: string }
                  status: { type: integer }
                  detail: { type: string }
```

Generate client SDKs from this file, validate requests against it in CI, and
treat a breaking change to a published field as a version bump.

## gRPC and protobuf

gRPC provides typed contracts, streaming and efficient binary encoding over
HTTP/2. Use it for service-to-service calls, high-throughput internal APIs and
streaming; it is a poor fit for browser clients without a proxy (gRPC-Web) and
for human-debuggable public APIs.

```proto
syntax = "proto3";
package billing.v1;

service Invoices {
  rpc GetInvoice(GetInvoiceRequest) returns (Invoice);
  rpc ListInvoices(ListInvoicesRequest) returns (stream Invoice);
}

message GetInvoiceRequest { string id = 1; }

message Invoice {
  string id = 1;
  int64 total_cents = 2;
  string currency = 3;
  reserved 4, 5;
  reserved "old_status";
}
```

Rules:

- Never reuse field numbers; reserve removed ones.
- Add fields, do not repurpose them. Enum zero value is the unspecified default.
- Set deadlines on every call; propagate cancellation.
- Use `buf` for linting and breaking-change detection.
- Binary compatibility is not semantic compatibility: document units, nullability
  and defaults.

## GraphQL

GraphQL exposes a typed graph and lets clients select fields. It solves
over-fetching for varied clients; it introduces query complexity, caching
difficulty and N+1 risks.

- Bound query depth and complexity; disable introspection in production if it
  helps, but do not treat that as security.
- Use persisted queries or an allowlist for public APIs.
- Batch and cache resolvers (DataLoader pattern) to avoid N+1.
- Authorize per field/resolver, not only at the entry point.
- Return errors in the `errors` array with stable codes; do not leak internals.
- Mutations should be explicit and idempotent where retries are possible.
- Versioning is usually additive; deprecate fields rather than removing them
  abruptly.

## Realtime: WebSockets, SSE, webhooks

**WebSockets**: full duplex over a single connection after an HTTP upgrade.
Good for chat, collaboration and live dashboards. Costs: connection state,
scaling (sticky sessions or a shared pub/sub), heartbeats, reconnect/resume
logic, and auth that must work at handshake and expire thereafter.

**Server-Sent Events**: one-way server→client over ordinary HTTP, automatic
reconnect, simpler than WebSockets. Good for notifications and feeds; not for
client→server streams.

**Webhooks**: server-to-server callbacks. Treat them as untrusted HTTP:

- Verify a signature over the raw body with a shared secret and a timestamp
  window.
- Make handlers idempotent; deliveries can repeat and arrive out of order.
- Respond quickly; do the work asynchronously.
- Retry with backoff on your side when delivering, and expose delivery logs.

## Transport: TCP, UDP, QUIC, DNS, TLS

- **TCP** provides ordered, reliable bytes; head-of-line blocking applies within
  a connection.
- **UDP** is datagram, unreliable, no ordering; used by QUIC, DNS, games and
  media.
- **QUIC** runs over UDP, integrates TLS 1.3, supports multiplexed streams and
  connection migration; HTTP/3 is HTTP over QUIC.
- **DNS** resolves names; caching and TTLs affect failover. Test with `dig`/
  `nslookup`; a stale DNS cache looks like an outage.
- **TLS** provides confidentiality and integrity. Verify certificates and
  hostnames; know that revocation checking is imperfect and often soft-fail.
  Use TLS 1.2+ (prefer 1.3), strong cipher suites and HSTS for browsers.

Diagnostics:

```bash
dig +short example.com
curl -v --http2 https://example.com/health
openssl s_client -connect example.com:443 -servername example.com </dev/null
ss -tanp | head
traceroute example.com
```

## Proxies, load balancers and timeouts

- A reverse proxy terminates TLS, buffers, compresses, rate-limits and routes.
  Its limits (header size, body size, idle timeout) become your API's limits.
- `X-Forwarded-For`/`Forwarded` are only trustworthy from a known proxy; append
  rather than replace, and parse the rightmost trusted hop.
- Load balancers need health checks that reflect readiness, not just liveness.
- Timeout budget: client timeout > proxy timeout > server handler timeout >
  downstream call timeout. If the order is inverted, you get 502s with no logs.
- Retries at the proxy can multiply load; retry only idempotent requests and
  use budgets.
- Keep-alive reduces handshakes but ties up connections; size pools to the
  downstream capacity.

## Auth and rate limiting

- Bearer tokens in the `Authorization` header; never in query strings (they end
  up in logs and referrers).
- OAuth 2.0/OIDC for delegated auth; API keys for server-to-server with scopes.
- Validate tokens at the edge and, for sensitive operations, at the service.
- Rate limit by identity and by IP; return 429 with `Retry-After`.
- Use token buckets per tenant and global limits to protect the system.
- Do not make rate limits the only defence against abuse; add quotas, anomaly
  detection and cost controls.

OIDC/JWT validation, in order: verify the signature against the issuer's JWKS,
then check `iss`, `aud`, `exp`, `nbf` and the algorithm you expect. Never let
the token header choose the algorithm (`alg: none` and HMAC/RSA confusion are
old attacks). Cache JWKS with a bounded TTL and handle key rotation. A JWT is
signed, not encrypted: anything inside it is readable by the client.

Session cookies need `HttpOnly`, `Secure` and a deliberate `SameSite` value.
For cookie-based writes, require an anti-CSRF token or verify `Origin`; CORS is
a browser read policy, not authorization. Rate-limit by the identity that owns
the cost (API key, user, tenant) and keep the counter in shared storage, or each
replica enforces its own limit.

## Caching

| Layer | What it caches | Invalidation |
| --- | --- | --- |
| Browser | Responses per `Cache-Control` | Expiry, revalidation, URL change |
| CDN | Public responses | Purge by key/tag, TTL |
| Reverse proxy | Responses | TTL, purge |
| Application | Objects/query results | Explicit keys and versions |
| Database | Buffer pool/plan cache | Engine-managed |

Rules:

- `Cache-Control: private, no-store` for authenticated or personalised data.
- Vary on `Accept-Encoding`, `Authorization` (usually via private), and any
  header that changes the representation.
- Cache keys must include tenant/user scope.
- Add a version or generation to keys so a deploy can invalidate safely.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Intermittent 502 | Upstream timeout/crash, proxy mismatch | Align timeouts; check upstream logs and health |
| TLS handshake failure | Wrong SNI, expired cert, missing chain | `openssl s_client`, install intermediate |
| Requests hang then fail together | Connection pool exhaustion | Bound concurrency, fix leaks, increase capacity |
| Retries make outage worse | Retry storm | Exponential backoff + jitter, budgets, idempotency |
| Duplicate writes | Non-idempotent retry | Idempotency key or upsert |
| Webhook forged | No signature verification | HMAC over raw body + timestamp |
| GraphQL slow | N+1 resolvers | Batch/cache; depth limits |
| CDN serves stale data after deploy | Long TTL, no purge | Versioned keys or purge on release |

## Verification

```bash
curl -sS -D - https://api.example.com/v1/health -o /dev/null
curl -sS -X POST https://api.example.com/v1/invoices \
  -H 'Content-Type: application/json' -H "Authorization: Bearer $TOKEN" \
  -d '{"customer_id":"cus_1"}' -w '\n%{http_code} %{time_total}s\n'
```

- Exercise success, validation failure, auth failure, forbidden, not found,
  conflict, rate limit and server error.
- Check response headers, not only bodies.
- Test with a slow downstream and confirm timeouts produce the documented error.
- Replay a request with the same idempotency key; confirm one effect.
- Verify a webhook signature and a replayed delivery.
- Measure p95/p99 through the proxy, not only against the app directly.

## Sources

- RFC 9110, HTTP Semantics, https://www.rfc-editor.org/rfc/rfc9110
- RFC 9113, HTTP/2, https://www.rfc-editor.org/rfc/rfc9113
- gRPC documentation, https://grpc.io/docs/
- GraphQL learn, https://graphql.org/learn/
- MDN WebSockets, https://developer.mozilla.org/en-US/docs/Web/API/WebSockets_API

## Related

- `references/application-types/web/backend.md` for application structure and auth.
- `references/application-types/backend-services/distributed-systems.md` for retries and consistency.
- `references/engineering/security/quality-security.md` for input and supply-chain safety.
- `references/engineering/databases/databases.md` for query-level performance.
