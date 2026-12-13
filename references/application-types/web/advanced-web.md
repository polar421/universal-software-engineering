---
title: "Full-stack web engineering: rendering, contracts, identity and operations"
topic: "application-types/web/advanced-web"
scope: "How to design, secure, test and operate a complete web application across frontend, backend, data and deployment boundaries"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://developer.mozilla.org/en-US/docs/Web/HTTP
  - https://web.dev/articles/vitals
  - https://www.rfc-editor.org/rfc/rfc9110
  - https://owasp.org/www-project-application-security-verification-standard/
  - https://openid.net/specs/openid-connect-core-1_0.html
  - https://www.postgresql.org/docs/current/transaction-iso.html
related:
  - references/engineering/architecture/advanced-architecture.md
  - references/engineering/networking/advanced-networking.md
  - references/application-types/web/frontend.md
  - references/application-types/web/backend.md
---

# Full-stack web engineering

A web application is one system spread across a browser, a network, servers and
a database. The expensive failures are at the seams: a server render the client
cannot hydrate, a session cookie readable by script, a cache that serves one
user's data to another, or a retry that charges a card twice. Framework
knowledge does not prevent those; boundary design does.

This page is the production layer above `web/frontend.md` and `web/backend.md`:
rendering, state, contracts, identity, caching, failure handling and operations
as one design problem.

## When to use this page

- Designing a new full-stack application or changing its rendering model.
- Adding authentication, sessions, authorization or multi-tenancy.
- Defining the API contract between a browser, mobile client and server.
- Diagnosing hydration errors, cache inconsistencies, N+1 queries or retry storms.
- Preparing a web app for production: migrations, observability, rollback.
- Reviewing a design for XSS, CSRF, session fixation or data leakage.

Read `web/frontend.md` for browser rendering mechanics, `web/backend.md` for
framework-level request handling, `advanced/networking.md` for protocol and
resilience detail, and `advanced/databases.md` for storage internals.

## Contents

- [The end-to-end request path](#the-end-to-end-request-path)
- [Rendering and hydration](#rendering-and-hydration)
- [Frontend architecture and state](#frontend-architecture-and-state)
- [Design systems, accessibility and responsiveness](#design-systems-accessibility-and-responsiveness)
- [Frontend performance and memory](#frontend-performance-and-memory)
- [Browser security](#browser-security)
- [API style and contract](#api-style-and-contract)
- [Authentication and authorization](#authentication-and-authorization)
- [Sessions, tokens and CSRF](#sessions-tokens-and-csrf)
- [Data access and transactions](#data-access-and-transactions)
- [Background work and idempotency](#background-work-and-idempotency)
- [Caching topology and invalidation](#caching-topology-and-invalidation)
- [Rate limiting and resilience](#rate-limiting-and-resilience)
- [Deployment, migrations and rollback](#deployment-migrations-and-rollback)
- [Observability and service levels](#observability-and-service-levels)
- [Ecosystem map](#ecosystem-map)
- [Testing the whole system](#testing-the-whole-system)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## The end-to-end request path

```text
browser
  -> DNS (A/AAAA, CNAME, TTL)
  -> TCP or QUIC handshake -> TLS 1.3
  -> CDN / edge (cache, WAF, compression)
  -> load balancer / reverse proxy (TLS termination, timeouts, request id)
  -> app instance (middleware -> authn -> authz -> handler)
       -> cache (Redis/memcached)  -> miss
       -> database (pool -> transaction -> query plan)
       -> queue/outbox (async side effects)
  <- response (status, headers, body or stream)
  <- browser parses HTML, fetches assets, hydrates, paints
```

Each hop adds latency and a failure mode. Budget a mid-tier mobile page at
50–150 ms DNS/TLS, 50–200 ms edge-to-origin, 10–100 ms application and 10–100 ms
database, then measure the real distribution rather than trusting these numbers.

Rules for the whole path:

- Propagate one request id from edge through app, queue and logs, and set a
  deadline at the edge with shorter ones inward; fail before a request occupies
  a connection for minutes.
- Distinguish user latency from durability. A 202 is honest only when the work
  is durably queued, and internal error bodies never reach the browser.

## Rendering and hydration

| Strategy | HTML source | Freshness | Interactive cost | Use when |
| --- | --- | --- | --- | --- |
| Client rendering (CSR) | Empty shell | Per request | Full JS boot before content | Authenticated dashboards, offline-capable apps |
| Server rendering (SSR) | Per request | Per request | Hydration of the tree | Personalised, SEO-relevant pages |
| Static generation (SSG) | Build time | Rebuild | Hydration or islands | Docs, marketing, content with infrequent change |
| Incremental regeneration | Cached HTML, refreshed | On demand/interval | Hydration | Large content sites |
| Streaming SSR | Chunks as data resolves | Per request | Progressive hydration | Slow data, large pages |
| React Server Components | Server-rendered payload | Per request | Client components only | Data-heavy apps with small interactive islands |
| Islands | Static HTML plus hydrated pockets | Build or request | Only islands | Content sites with selective interactivity |

Three invariants:

1. **The server and client must render the same initial state.** Read time,
   randomness and locale after mount, or pass a server-computed value. A
   mismatch makes React discard and re-render, which looks like a flash and
   costs layout work.
2. **A server component is not a client component.** Server components can read
   secrets and the database; their props cross a serialisation boundary. Never
   pass a database handle, a function or a secret into a client component.
3. **Streaming commits the status early.** Once the first byte is sent, an error
   cannot become a 500. Render error boundaries inside the stream and log the
   failure; do not promise a status the transport can no longer change.

## Frontend architecture and state

Split by **ownership**, not by file type:

| State | Owner | Lifetime | Example |
| --- | --- | --- | --- |
| Ephemeral UI | Component | Until unmount | Open menu, draft text, hover |
| Shared UI | Nearest common parent | Session | Selected row, filter panel |
| URL | Router | Navigation | Search query, page, tab, sort |
| Server cache | Data layer | Until invalidated | User list, order detail |
| Global app | App shell | Tab lifetime | Theme, locale, feature flags |
| Persistent local | IndexedDB/localStorage | Across reloads | Drafts, offline queue |

Rules that survive framework changes:

- Derive instead of duplicating. If a value can be computed from props or the
  server cache, do not store a second copy.
- Normalise entities by id when updates are frequent; denormalise for reads only
  with an invalidation strategy.
- Put shareable state in the URL. Users expect back, refresh and copy-link to
  work.
- Cancel or ignore stale requests when the route or filter changes. A request id
  or `AbortController` prevents an older response from overwriting a newer one.
- Keep effects for synchronisation with external systems, and keep server state
  out of global client state; mixing them produces stale screens after mutations.

For very large trees, virtualise lists, split routes and keep the interactive
island small. Hydrating 200 KB of JavaScript to toggle one panel is a
rendering-strategy mistake, not a micro-optimisation.

Routing is a server/client contract: routes own data loading and authorization
is checked on the server, not by hiding a link. Web Components suit
framework-agnostic widgets but do not replace state or SSR. Compatibility is a
declared matrix: feature-detect, transpile to it, and test another browser.

## Design systems, accessibility and responsiveness

A design system is a contract: tokens, primitives, composition rules and
accessibility behaviour. Without it, every screen invents its own spacing, focus
style and error treatment.

- **Tokens** carry semantic meaning (`surface`, `danger`, `space-2`), not raw
  values. Map them to light, dark and high-contrast themes once.
- **Primitives** own keyboard behaviour: button, dialog, menu, combobox, tabs.
  Reimplementing a native `<select>` is usually a regression.
- **Composition** beats configuration. A `Card` with slots survives product
  changes better than a `Card` with forty boolean props.
- **Accessibility is part of the component contract**: focus management, roles,
  labels, error association and reduced motion.
- **Responsive** means content-driven breakpoints plus container queries, not
  device names. Test 320 px, 200% zoom and long translated strings, because
  localisation changes both length and direction.

Automated accessibility checks catch only a subset. Keyboard-only and one
screen-reader pass are mandatory for any flow that claims to be accessible.

## Frontend performance and memory

| Metric | What it measures | Frequent fix |
| --- | --- | --- |
| LCP | Largest contentful paint | Server-render the shell, preload the hero image/font, reduce TTFB |
| INP | Input responsiveness | Break long tasks, defer hydration, avoid large synchronous renders |
| CLS | Layout stability | Reserve image/banner space, use font metrics, avoid injected content |

Measure in the field first, then reproduce in the lab with the same device and
network. Keep a per-route budget and fail CI on material regressions; a
bundle-size budget is cheaper than a quarterly performance project.

Memory leaks in browser apps have four common causes:

1. Listeners on `window`/`document` added per mount and never removed.
2. Timers, intervals and subscriptions that outlive the component.
3. Unbounded caches or arrays of detached DOM nodes.

Take a heap snapshot, interact, take another, and compare retained objects; a
growing detached-node count after navigation is definitive.

## Browser security

- **XSS**: escape by default; never interpolate untrusted strings into HTML.
  Sanitise rich HTML only with a maintained allowlist. `innerHTML`,
  `dangerouslySetInnerHTML`, `v-html` and `document.write` are audit points.
- **CSP**: report-only first, then enforce `script-src 'self' 'nonce-…'` or
  hashes; avoid `unsafe-inline`/`*`. CSP reduces impact but does not replace escaping.
- **Trusted Types**: `require-trusted-types-for 'script'` turns DOM sink misuse
  into a violation in supporting browsers. Adopt with a policy for the few
  reviewed sinks.
- **CSRF**: cookies that authenticate state changes need `SameSite`,
  origin checks or a synchroniser token. `SameSite=Lax` is a default, not a
  complete defence for every flow.
- **CORS**: allow exact origins, not `*`, when credentials are involved. A
  permissive CORS policy plus cookies is a data-exfiltration design.
- **Third-party scripts and secrets**: each script is a supply-chain decision;
  restrict with CSP/SRI and remove unused tags. Secrets never enter bundles,
  source maps or public env vars.
- **Open redirects and framing**: validate scheme/host for `next`/`returnTo`,
  and send `frame-ancestors 'none'` (or `X-Frame-Options: DENY`) on app pages.
- **Response headers**: `X-Content-Type-Options: nosniff`,
  `Referrer-Policy: strict-origin-when-cross-origin`, HSTS on HTTPS, and a
  deliberate `Permissions-Policy`.

## API style and contract

| Style | Best for | Costs | Guardrails |
| --- | --- | --- | --- |
| REST/JSON | Resource CRUD, public APIs, caching | Over/under-fetching, chatty clients | Stable media type, pagination, ETags, error schema |
| GraphQL | Aggregating many sources, client-shaped reads | Query complexity, N+1, cache complexity | Depth/cost limits, persisted queries, DataLoader |
| gRPC | Service-to-service, streaming, strict schemas | Browser support via proxy, binary debugging | Deadlines, retries with idempotency, proto evolution |
| WebSocket | Bidirectional realtime | Stateful connections, backpressure, auth | Heartbeat, reconnect/resume, per-message validation |
| Server-sent events | One-way updates | HTTP/1.1 connection limits, proxy buffering | Reconnect with `Last-Event-ID` |

Contract rules:

- One error envelope: `{ "error": { "code", "message", "requestId" } }`; codes
  are stable, messages are for humans and may change.
- Pagination is explicit: cursor for large or changing sets, offset for small
  stable ones. Version at the boundary; additive changes first, removal is
  breaking with a deprecation window.
- Validate bodies, query parameters and headers at the edge, then pass typed
  values inward. Client validation is UX, never trust.
- Use idempotency keys for create/pay/send operations a client may retry, and
  document timeouts, rate limits and retry semantics in the contract.

A shared schema is the cheapest way to keep TypeScript, Python and OpenAPI from
drifting:

```ts
import { z } from "zod";

export const CreateOrder = z.object({
  items: z.array(z.object({
    sku: z.string().min(1).max(64),
    quantity: z.number().int().min(1).max(100),
  })).min(1).max(50),
  coupon: z.string().max(40).optional(),
});

export type CreateOrder = z.infer<typeof CreateOrder>;
```

Generate OpenAPI from the schema (or the schema from OpenAPI) and use it in
contract tests. A hand-written client that "roughly matches" is a future outage.

## Authentication and authorization

Authentication answers "who is this?"; authorization answers "may they do this?".
They fail differently and must be tested separately.

| Need | Recommended mechanism | Avoid |
| --- | --- | --- |
| First-party web session | Server-side session, `HttpOnly` cookie | Long-lived JWT in `localStorage` |
| Native/mobile app | OIDC authorization code + PKCE, short-lived access token + refresh rotation | Embedded webview password capture |
| Service-to-service | mTLS or signed service tokens with narrow audience | Shared static API key across services |
| Public API | Scoped API keys or OAuth client credentials | Keys with full-account scope |
| Admin access | Separate identity provider/group, step-up auth | Same session as normal user with a boolean flag |

Authorization must be enforced server-side on every access, using the subject
from the verified session — never a user id supplied by the client. For
multi-tenant apps, scope every query by tenant and test cross-tenant access
explicitly. A repository method that accepts `tenantId` is safer than one that
reads it from a global.

Role checks are not enough for object-level access. Verify ownership or
membership on the specific record (IDOR), including nested resources and file
downloads. Deny by default; make the permission check part of the query where
possible.

## Sessions, tokens and CSRF

A browser session cookie should be:

```http
Set-Cookie: __Host-session=<opaque-id>; Path=/; Secure; HttpOnly; SameSite=Lax
```

- Opaque, random, server-side session id; rotate on login and privilege change.
- `__Host-` forces `Secure`, `Path=/` and no `Domain`, preventing subdomain
  injection; `HttpOnly` keeps it from script, and `SameSite=Lax` blocks most
  cross-site POSTs but not all navigation flows.
- Store sessions in a shared store (Redis/DB), not process memory, if more than
  one instance serves traffic.
- Expire idle and absolute lifetimes; revoke server-side on logout and password
  change.

If you use tokens, keep them short-lived, rotate refresh tokens, bind them to a
client and store them where script cannot read them. A JWT is not a session:
revocation and role changes need a server check or a short lifetime.

CSRF defences, in order of preference: synchroniser token tied to the session,
double-submit cookie with a signed value, and strict `Origin`/`Sec-Fetch-Site`
checks. Do not rely on a custom header alone unless CORS is locked down. Login
and logout are state-changing endpoints too; protect them.

## Data access and transactions

- Use a connection pool sized to the database's capacity, not to the number of
  app threads. More connections than the database can serve increases latency.
  Put PgBouncer or an equivalent in front of PostgreSQL when instance counts grow.
- Set statement and transaction timeouts; a stuck query holds locks and a pool
  slot.
- Keep transactions short. Never perform network calls inside a transaction.
- Choose isolation deliberately. Read Committed is the usual default; use
  Repeatable Read or Serializable for invariants that span multiple reads, and
  handle serialization failures with a bounded retry.
- Avoid N+1 queries: fetch related rows with a join, `IN` batch or DataLoader.
  Verify with query logging, not by reading the ORM code.
- Parameterise every query. String-built SQL is an injection bug even when the
  input "looks numeric".
- Use `RETURNING`/`OUTPUT` to avoid read-after-write races, and keep migrations
  versioned, reviewed and tested against a production-like schema.

## Background work and idempotency

Anything slow, retryable or externally visible belongs in a durable queue:
email, payments, thumbnails, imports, webhooks, search indexing.

```text
request -> validate -> write row + outbox event (same transaction) -> 202
worker  -> claim event -> perform side effect -> mark done / retry
```

The transactional outbox avoids the classic "database committed but the message
was lost" failure. Workers must be idempotent: at-least-once delivery is the
normal guarantee. Use a natural key or an idempotency table, and make external
calls with the provider's idempotency key where available.

Retry policy: exponential backoff with jitter, a maximum attempt count, and a
dead-letter queue. Do not retry validation errors or 4xx responses. A poison
message must not block the queue forever. Record attempt count and last error on
the job.

## Caching topology and invalidation

```text
browser cache -> CDN/edge -> reverse proxy -> application cache -> database
   (private)      (public)      (micro)          (shared)          (source)
```

| Layer | Key | TTL/invalidation | Must not cache |
| --- | --- | --- | --- |
| Browser | URL + `Vary` | `Cache-Control`, ETag | Authenticated private data without `private` |
| CDN | URL + headers | `s-maxage`, purge/tag | Responses varying by cookie unless keyed |
| App cache | domain key | event-driven invalidation | Data whose staleness breaks an invariant |

Headers that express intent:

```http
Cache-Control: public, s-maxage=60, stale-while-revalidate=300
Cache-Control: private, no-store
ETag: "v42"
Vary: Accept-Encoding, Accept-Language
```

`no-store` is for authenticated or sensitive responses; `private` allows browser
but not shared caching. `stale-while-revalidate` is wrong for balances and
permissions. Set `Vary` for content negotiation and key the CDN on anything that
changes the body.

Cache stampede is a hot key expiring while every request recomputes it. Fix with
request coalescing/singleflight, a short lock or probabilistic early refresh.
Invalidate in the write path (write, then delete/update) and accept a brief stale
window unless you use versioned keys.

## Rate limiting and resilience

- Rate limit at the edge and per identity (user, API key, IP) with a token
  bucket or sliding window. Return `429` with `Retry-After`; do not silently
  drop requests.
- Protect expensive endpoints separately (search, export, login, password reset).
- Timeouts on every outbound call, shorter than the caller's deadline.
- Retries only for transient errors and idempotent operations; use jitter and a
  retry budget so a dependency outage does not become a retry storm.
- Circuit breakers fail fast when a dependency is unhealthy, then probe
  half-open. They are not a substitute for fixing the dependency.
- Bulkheads isolate pools/threads per dependency so one slow service cannot
  exhaust all capacity.
- Backpressure: bounded queues, reject when full, and propagate load signals.
  An unbounded queue converts an outage into memory exhaustion.
- Graceful shutdown: stop accepting, drain in-flight requests, finish or requeue
  jobs, close pools.

## Deployment, migrations and rollback

- Build one immutable artifact per commit; promote it through environments.
- Migrations use expand/contract: add nullable columns and dual-write, backfill,
  switch reads, then remove old fields in a later release. Never combine a
  destructive schema change with the code that stops using it.
- Blue/green or canary for risky changes; feature flags for behaviour that must
  be reversible without a deploy. Remove flags after rollout.
- Keep rollback possible: previous artifact, backward-compatible schema, and a
  tested restore path. A rollback that requires a data migration is not a
  rollback.
- Separate static assets from the app version; hashed filenames allow old and
  new HTML to coexist during a rollout.
- Run migrations as a controlled job, not automatically from every instance at
  boot, unless the migration is idempotent and coordinated.

## Observability and service levels

Instrument the request path with OpenTelemetry-class traces, structured logs and
metrics. Use RED for services (rate, errors, duration) and USE for resources
(utilisation, saturation, errors). Include request id, route, status, latency and
tenant (hashed or omitted if sensitive) in logs.

Define SLOs from user-visible behaviour: availability, p95 latency, job
freshness, error rate. An error budget makes reliability a product decision. Alert
on symptoms (users cannot log in, checkout failing) rather than every CPU spike.
Dashboards are for diagnosis; alerts are for action.

Log privacy: never log passwords, tokens, full card numbers, session ids or raw
request bodies. Redact at the logger, not at the call site, so a new field cannot
leak by omission.

## Ecosystem map

| Layer | Common choices | Choose when |
| --- | --- | --- |
| UI runtime | React, Vue, Svelte, Angular, Solid | Team skill and ecosystem fit; all can build accessible apps |
| Meta-framework | Next.js, Nuxt, SvelteKit, Angular, Astro, Remix | You need routing, SSR/SSG and build integration |
| Node backend | Fastify, Express, NestJS, Hono | TypeScript end-to-end, streaming, edge runtimes |
| Python backend | Django, FastAPI, Flask | Data/ML integration, admin, rapid APIs |
| PHP | Laravel, Symfony | Mature hosting, CRUD-heavy products |
| Ruby | Rails | Convention-driven CRUD and background jobs |
| Elixir | Phoenix | Realtime, fault tolerance, many connections |
| .NET | ASP.NET Core | Performance, enterprise integration, Windows ecosystem |
| Rust | Axum, Actix Web | Predictable latency, safety, small services |
| Java/Kotlin | Spring Boot, Ktor | Enterprise integration, JVM observability |

The framework does not decide correctness. The same boundary rules apply whether
the handler is a React Server Component, a Django view, a Phoenix controller or
an Axum extractor.

## Testing the whole system

| Layer | What it proves | Keep it |
| --- | --- | --- |
| Unit | Pure logic and validation | Fast, many |
| Contract | Client and server agree on shape/status | Schema or consumer-driven |
| Integration | Handler + database + cache + queue | Real dependencies where possible |
| End-to-end | A user flow works in a browser | Few, critical paths |
| Load | Behaviour at target concurrency | Before launch and topology changes |
| Security | Authz boundaries, injection, session handling | Automated plus manual review |

Test the negative paths: cross-tenant access, expired session, CSRF, oversized
payload, duplicate idempotency key, dependency timeout, queue retry. These are
where production incidents live.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Content flashes and re-renders | Hydration mismatch | Deterministic initial render; move time/random/locale after mount |
| One user sees another's data | Cache key omits user/tenant; shared cache of private response | `private, no-store`, tenant in key, Vary on auth |
| Login works, then every request is anonymous | Cookie `SameSite`/domain/path wrong, or CORS drops credentials | Inspect `Set-Cookie`, use exact origin, `credentials: "include"` |
| Duplicate charges on retry | No idempotency key, retry on non-idempotent POST | Idempotency table, provider key, bounded retry |
| p99 collapses under load | Connection pool exhaustion or N+1 | Pool sizing, query logging, batching, timeouts |
| Retry storm during an outage | Unbounded client retries | Jitter, budget, circuit breaker, fail fast |
| 500 after partial page rendered | Streaming response cannot change status | Error boundary inside stream, log with request id |

## Verification

```bash
curl -sS -D - -o /dev/null https://app.example.com/
curl -sS -D - -o /dev/null -H "Cookie: session=..." https://app.example.com/account
curl -sS -o /dev/null -w "%{http_code}\n" https://app.example.com/api/orders/123
curl -sS -o /dev/null -w "%{http_code}\n" \
  -H "Authorization: Bearer $OTHER_TENANT_TOKEN" https://app.example.com/api/orders/123

for i in $(seq 1 30); do curl -sS -o /dev/null -w "%{http_code} " \
  https://app.example.com/api/login; done; echo
curl -sSI https://app.example.com/ | grep -i "cache-control\|vary\|etag"
npm run typecheck && npm run test && npm run build
```

Then verify in a browser on the built artifact: no console or hydration errors,
login/logout/refresh, back button, cross-tenant and expired-session attempts,
and a throttled 3G load. A 200 from `curl` proves the server responded, not that
the application works.

## Sources

- MDN Web Docs, *HTTP*: https://developer.mozilla.org/en-US/docs/Web/HTTP
- RFC 9110, *HTTP Semantics*: https://www.rfc-editor.org/rfc/rfc9110
- web.dev, *Core Web Vitals*: https://web.dev/articles/vitals
- OWASP, *Application Security Verification Standard*: https://owasp.org/www-project-application-security-verification-standard/
- OpenID Connect Core: https://openid.net/specs/openid-connect-core-1_0.html
- PostgreSQL, *Transaction Isolation*: https://www.postgresql.org/docs/current/transaction-iso.html

## Related

- `references/engineering/architecture/advanced-architecture.md` for choosing modular monolith,
  microservices, event-driven or CQRS boundaries before splitting a system.
- `references/engineering/networking/advanced-networking.md` for HTTP/2/3, QUIC, load balancing,
  timeouts, retries and distributed failure behaviour.
- `references/application-types/web/frontend.md` for the browser pipeline and accessibility.
- `references/application-types/web/backend.md` for framework-level routing, validation and
  deployment shapes.
