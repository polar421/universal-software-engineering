---
title: "Backend engineering: services, APIs and trust boundaries"
topic: "application-types/web/backend"
scope: "How to structure, secure, operate and deploy the server side of a web application across major ecosystems"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://developer.mozilla.org/en-US/docs/Web/HTTP
  - https://owasp.org/www-project-application-security-verification-standard/
  - https://www.rfc-editor.org/rfc/rfc9110
  - https://12factor.net/
related:
  - references/application-types/web/frontend.md
  - references/application-types/backend-services/apis-and-networking.md
  - references/engineering/databases/databases.md
  - references/engineering/security/quality-security.md
---

# Backend engineering

A backend is a program that accepts untrusted input, enforces rules, changes
durable state and returns a result under partial failure. Frameworks differ in
ergonomics; the hard parts are the same: validation at the boundary,
authorization on every access, transactions that match the invariants, and
observability when something goes wrong.

## When to use this page

- Building or modifying an HTTP API or server-rendered application.
- Choosing a backend runtime, framework or deployment shape.
- Adding authentication, authorization, background jobs or file uploads.
- Reviewing a service for security, failure handling or operability.
- Diagnosing latency, connection exhaustion or inconsistent data.

Protocol-level detail (TLS, HTTP semantics, gRPC, WebSockets) is in
`backend/apis-and-networking.md`; schema and query work is in
`data/databases.md`; cross-service failure patterns are in
`backend/distributed-systems.md`.

## Contents

1. The request lifecycle
2. Framework map
3. Routing, validation and errors
4. Configuration and secrets
5. Authentication
6. Authorization
7. Data access and transactions
8. Background work
9. Uploads, limits and caching
10. Observability
11. Deployment shapes
12. Failure modes
13. Verification

## 1. The request lifecycle

```text
client -> TLS -> reverse proxy -> app server -> middleware -> handler
                                             -> validation
                                             -> authn/authz
                                             -> domain logic
                                             -> database/cache/queue
             <- response <- serialization <- error mapping
```

Every stage is a trust boundary or a failure point:

- The proxy terminates TLS, applies size/time limits, and may rewrite headers.
  Trust `X-Forwarded-*` only from proxies you control.
- Middleware order matters: request id and logging first, body parsing with a
  size limit, authentication, authorization, then the handler.
- The handler should not know about HTTP status codes deep inside domain code;
  map typed errors at the edge.
- The response must be serialised with an explicit content type and no internal
  details in error bodies.

## 2. Framework map

| Ecosystem | Common choices | Strength | Watch for |
| --- | --- | --- | --- |
| Node/TypeScript | Fastify, Express, NestJS | Ecosystem, streaming, one language with frontend | Event-loop blocking, dependency sprawl |
| Deno/Bun | Native HTTP, Hono | Modern APIs, fast startup | Smaller ecosystem, runtime differences |
| Python | FastAPI, Django, Flask | Data/ML integration, batteries-included Django | Sync workers under load, packaging |
| PHP | Laravel, Symfony | Ubiquitous hosting, mature tooling | Shared hosting limits, opcache/FPM tuning |
| Ruby | Rails, Sinatra | Convention, rapid CRUD | Memory per worker, boot time |
| Elixir | Phoenix | Fault tolerance, realtime | Smaller hiring pool, BEAM operations |
| Rust | Axum, Actix Web, Rocket | Predictable latency, safety | Compile times, async learning curve |
| Java/Kotlin | Spring Boot, Ktor | Enterprise integration, JVM tooling | Memory footprint, configuration complexity |
| Go | net/http, Chi, Echo | Simple deployment, concurrency | Verbosity, ORM weakness |
| .NET | ASP.NET Core | Performance, tooling, Windows integration | Platform assumptions, DI lifetimes |

Choose the ecosystem the team can operate, not the one with the best benchmark
on a synthetic workload.

## 3. Routing, validation and errors

Validate at the edge, once, and pass typed data inward.

**Fastify (Node):**

```ts
import Fastify from "fastify";
import { z } from "zod";

const app = Fastify({ logger: true, bodyLimit: 1_000_000 });

const CreateUser = z.object({
  email: z.string().email(),
  name: z.string().min(1).max(200),
});

app.post("/users", async (request, reply) => {
  const parsed = CreateUser.safeParse(request.body);
  if (!parsed.success) {
    return reply.code(422).send({ error: "invalid_input", issues: parsed.error.issues });
  }
  const user = await users.create(parsed.data);
  return reply.code(201).send(user);
});

await app.listen({ host: "127.0.0.1", port: 3000 });
```

**FastAPI (Python):**

```python
from fastapi import FastAPI, HTTPException, status
from pydantic import BaseModel, EmailStr, Field

app = FastAPI()

class CreateUser(BaseModel):
    email: EmailStr
    name: str = Field(min_length=1, max_length=200)

@app.post("/users", status_code=status.HTTP_201_CREATED)
async def create_user(payload: CreateUser) -> dict:
    if await users.email_exists(payload.email):
        raise HTTPException(status_code=409, detail="email_taken")
    return await users.create(payload)
```

Rules that hold in every framework:

- Reject unknown fields or explicitly ignore them; do not mass-assign request
  bodies into models.
- Enforce length, range and format limits server-side; client validation is UX.
- Use one error shape with a stable machine code, a human message and an
  optional correlation id. Never return stack traces, SQL or internal paths.
- Map domain errors to status codes deliberately: 400 malformed, 401
  unauthenticated, 403 unauthorized, 404 absent, 409 conflict, 422 semantic
  validation, 429 rate limited, 5xx not the client's fault.
- Set timeouts on every outbound call and propagate cancellation.

## 4. Configuration and secrets

Twelve-factor configuration: everything that differs between environments comes
from the environment, not from code.

```bash
# .env.example — committed, no real values
DATABASE_URL=postgres://user:pass@localhost:5432/app
SESSION_SECRET=change-me
PORT=3000
```

- Never commit `.env`, keystores, service-account JSON or tokens. Add them to
  `.gitignore` before the first commit.
- Validate configuration at startup and fail fast with a clear message.
- Secrets live in the platform's secret store or a vault, injected at runtime.
  Rotate them; do not bake them into images.
- Separate public build-time configuration from server secrets. A variable
  prefixed `NEXT_PUBLIC_`/`VITE_` is visible to every visitor.
- Configuration changes should not require a code change.

## 5. Authentication

| Mechanism | Good for | Costs |
| --- | --- | --- |
| Server session + cookie | First-party web apps | Needs shared session store when scaled |
| JWT access token | Service-to-service, short-lived API access | Revocation is hard; must validate signature, issuer, audience, expiry |
| OAuth 2.0 / OIDC | Delegated login, third-party identity | Redirect flows, state/nonce, PKCE |
| API keys | Server-to-server integrations | Long-lived, coarse; scope and rotate |
| Passkeys/WebAuthn | Phishing-resistant login | Platform support, recovery flows |

Rules:

- Hash passwords with Argon2id, scrypt or bcrypt (in that order of preference),
  never with a general-purpose hash.
- Cookies: `HttpOnly`, `Secure`, `SameSite=Lax` or `Strict`; `__Host-` prefix
  where possible. Session ids are random and rotated on privilege change.
- JWT: verify signature with the current key set, then `iss`, `aud`, `exp`,
  `nbf`. Do not trust the header's `alg`; do not accept `none`.
- OAuth authorization code flow uses PKCE and exact redirect URI matching. Do
  not put tokens in URLs or logs.
- Logout and account deletion invalidate server-side sessions or bump a token
  version.
- Rate-limit login and password reset; return the same response for unknown
  user and wrong password.

## 6. Authorization

Authentication answers who; authorization answers what. Enforce it on the
server for every object access — the UI hiding a button is not a control.

- Prefer central policy functions (`can(user, "invoice:read", invoice)`) over
  scattered `if role === "admin"`.
- Check tenancy/ownership in the query itself:
  `SELECT ... WHERE id = $1 AND tenant_id = $2`, not after loading the row.
- Deny by default. New routes start closed and require an explicit policy.
- Do not trust client-supplied roles, tenant ids or prices.
- Test the negative cases: another tenant's id, a lower-privilege role, an
  expired session.

## 7. Data access and transactions

- Use parameterised queries or an ORM's parameter binding. String-built SQL is
  a vulnerability, not a style choice.
- Set connection-pool limits from the database's capacity, not from hope. A
  pool larger than the database can serve increases latency.
- Keep transactions short; never call an external API inside one.
- Choose isolation deliberately. Read committed is the common default;
  serializable needs retry logic; repeatable read can still abort on
  serialization conflicts in PostgreSQL.
- Migrations are code: versioned, reviewed, forward-only in production, with a
  rollback or compensating plan. Test them against a copy of real data.
- Beware N+1 queries; instrument query counts per request in development.
- Idempotency keys make retried writes safe.

## 8. Background work

Anything slow, retryable or non-essential to the response belongs in a job:

- Email, PDF generation, image processing, webhooks, imports, scheduled cleanup.
- Enqueue inside the same transaction as the state change (outbox pattern) or
  accept the risk of a lost job explicitly.
- Jobs must be idempotent; at-least-once delivery is the normal contract.
- Set retry limits, backoff with jitter, and a dead-letter path with an alert.
- Record job id, attempt, last error and timing. A queue with no visibility is
  an outage waiting to happen.

## 9. Uploads, limits and caching

Uploads:

- Enforce a maximum size at the proxy and in the app.
- Store outside the web root, with generated names; never trust the filename.
- Validate type by content, not only by extension or `Content-Type`.
- Strip metadata when privacy matters; scan if the file is served to others.
- Serve via a controlled handler or signed URL, with `Content-Disposition` for
  untrusted types.

Limits and caching:

- Body size, header size, request timeout, response timeout, connection limits.
- Cache GETs with explicit `Cache-Control`; never cache authenticated responses
  in shared caches. Use `Vary` correctly.
- ETags/`If-None-Match` for cheap revalidation; `stale-while-revalidate` where
  freshness tolerates it.
- Invalidate by key, not by hope.

## 10. Observability

A service you cannot inspect is not operable.

- **Logs**: structured JSON, request id, user/tenant id (not secrets), latency,
  status, error code. Sample high-volume success logs.
- **Metrics**: request rate, error rate, latency percentiles, pool saturation,
  queue depth, job failures, cache hit rate.
- **Traces**: propagate a trace context across services; span the database and
  outbound calls.
- **Health**: separate liveness (process alive) from readiness (can serve).
  Readiness checks dependencies with short timeouts, not deep queries.
- Alert on symptoms users feel (error budget burn, latency), not on every
  internal counter.

## 11. Deployment shapes

| Shape | Good for | Constraints |
| --- | --- | --- |
| Container + orchestrator | Predictable services, scaling | Image hygiene, probes, config/secrets |
| PaaS | Small teams, fast delivery | Runtime limits, cost at scale |
| Serverless functions | Bursty, event-driven work | Cold starts, execution limits, no local state |
| VM + process manager | Legacy or stateful services | Patching, manual scaling |
| Static + managed backend | Content and CRUD apps | Vendor lock-in, query limits |

Build once, deploy the same artifact everywhere. Run migrations as a separate
controlled step, not on every instance at boot. Keep a rollback path that does
not require rebuilding.

## 12. Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Latency grows with users, CPU idle | Connection pool exhaustion or lock waits | Measure pool wait time; cap concurrency; shorten transactions |
| 502/504 from proxy | App timeout, crash loop, slow dependency | Check readiness, upstream timeouts, memory limits |
| Duplicate records on retry | Non-idempotent write | Idempotency key or upsert with a natural key |
| Users occasionally see others' data | Cache key or query missing tenant scope | Scope every query and cache key; add a regression test |
| Auth works, authorization doesn't | UI-only checks | Central policy layer and negative tests |
| Memory grows until restart | Unbounded cache, leaked listeners, large payloads | Bound caches, profile heap, stream responses |
| Queue backs up silently | Consumer down or poison message | Depth alerts, retry limits, dead-letter queue |
| Works in staging, fails in prod | Config drift, missing secret, different data volume | Validate config at boot, test migrations at scale |

## 13. Verification

```bash
# Node
npm ci && npm run typecheck && npm test && npm run build
node --enable-source-maps dist/server.js

# Python
python -m pytest
python -m pip check

# Go
go test ./... && go vet ./...
```

Then exercise the deployed shape:

- Send malformed, oversized and unauthenticated requests; confirm deliberate
  status codes and no internal details.
- Call every endpoint as another tenant/user and confirm denial.
- Kill a dependency and confirm timeouts, error mapping and recovery.
- Inspect logs for secrets and personal data.
- Run the migration on a copy, then roll it back or roll forward.
- Load the primary path at the expected concurrency and watch pool, CPU and
  latency percentiles.

## Sources

- RFC 9110, HTTP Semantics, https://www.rfc-editor.org/rfc/rfc9110
- OWASP ASVS, https://owasp.org/www-project-application-security-verification-standard/
- The Twelve-Factor App, https://12factor.net/
- MDN HTTP, https://developer.mozilla.org/en-US/docs/Web/HTTP

## Related

- `references/application-types/backend-services/apis-and-networking.md` for protocol and API design.
- `references/engineering/databases/databases.md` for schema, indexes and transactions.
- `references/engineering/security/quality-security.md` for threat modelling and review.
- `references/application-types/web/frameworks.md` for frontend rendering choices.
