---
title: "FastAPI: typed ASGI services and dependency boundaries"
topic: "frameworks/fastapi/fastapi"
scope: "How FastAPI request handling, dependency injection, Pydantic contracts, async boundaries, security, testing and deployment fit together"
status: researched
last_verified: 2026-12-13
confidence: medium
sources:
  - https://fastapi.tiangolo.com/tutorial/
  - https://fastapi.tiangolo.com/tutorial/dependencies/
  - https://fastapi.tiangolo.com/async/
  - https://fastapi.tiangolo.com/tutorial/testing/
related:
  - references/application-types/web/backend.md
  - references/application-types/backend-services/apis-and-networking.md
  - references/engineering/databases/databases.md
---

# FastAPI

FastAPI is an ASGI web framework built on Starlette and Pydantic. Its useful
abstraction is not the decorator syntax; it is the request boundary: Python type
annotations describe inputs and outputs, dependency functions provide shared
resources, and the framework generates validation, serialisation, and OpenAPI
documentation from those declarations. The risk is that the annotations look
like documentation while actually controlling runtime coercion and filtering.
This page covers that boundary in production. General backend concerns remain in
`references/application-types/web/backend.md`.

## When to use this page

- Building or reviewing a typed Python HTTP API.
- Deciding whether an endpoint should be `async def` or a synchronous function.
- Designing dependencies for database sessions, authentication, configuration,
  and request-scoped resources.
- Diagnosing validation errors, blocked event loops, connection-pool exhaustion,
  or response fields that should not be exposed.
- Preparing a FastAPI service for testing, containers, or a reverse proxy.

Read `references/application-types/backend-services/apis-and-networking.md` for
protocol and API design, and `references/engineering/databases/databases.md` for
schema, transactions, and query planning.

## The model

FastAPI receives an ASGI scope and receive/send callables from the server. It
routes the request, resolves dependencies, validates inputs into Python objects,
calls the endpoint, validates or filters the response, and sends an ASGI
response. Starlette supplies routing, middleware, requests, responses, and
background tasks; Pydantic supplies data validation and serialisation.

```text
ASGI server (uvicorn, hypercorn, ...)
        |
        v
middleware -> router -> dependency graph
                         | auth, config, session
                         v
                 endpoint function
                         |
             +-----------+-----------+
             |                       |
        async path              sync path
      event loop task        worker thread
             |                       |
             +-----------+-----------+
                         v
             response model validation
                         |
                         v
                    ASGI response
```

An `async def` endpoint runs on the event loop. A `def` endpoint is executed in a
worker thread so that blocking I/O does not stop the loop. That does not make
blocking code free: the thread pool is finite, and a slow synchronous endpoint
can exhaust it just as a blocking coroutine can stall the loop. Choose based on
the libraries you call, not on a preference for the `async` keyword.

Dependencies are resolved per request and cached by default within that request,
so two dependants asking for the same dependency receive the same object.
A dependency with `yield` has setup code before the yield and cleanup after the
response. Use it for a session or a resource that must be released; do not use it
for work that must finish before the response body is sent.

## Working knowledge

A service layout that keeps transport, domain, and persistence separate:

```text
app/
  main.py                 app factory, lifespan, middleware
  api/
    deps.py               shared dependencies
    routes/
      products.py
      health.py
  core/
    config.py             settings loaded from environment
    security.py           token verification, password hashing
  domain/
    products.py           business rules, framework-independent
  models/
    product.py            SQLAlchemy models
  schemas/
    product.py            Pydantic request/response models
  db/
    session.py            engine and session factory
tests/
  conftest.py
  test_products.py
```

A request and response model should be explicit about what crosses the boundary:

```python
from pydantic import BaseModel, ConfigDict, Field


class ProductCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: str = Field(min_length=1, max_length=200)
    price_cents: int = Field(ge=0, le=10_000_000)


class ProductRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    name: str
    price_cents: int
```

`extra="forbid"` rejects unexpected fields instead of silently ignoring them.
`from_attributes=True` lets the response model read an ORM object, but it does
not authorise access to that object. `ProductRead` is a deliberate projection;
do not return the ORM model directly and assume every column is safe to expose.

A dependency that owns a database session:

```python
from collections.abc import AsyncIterator
from fastapi import Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.session import SessionLocal


async def get_session() -> AsyncIterator[AsyncSession]:
    async with SessionLocal() as session:
        yield session


async def list_products(session: AsyncSession = Depends(get_session)):
    result = await session.execute(select(Product).order_by(Product.name))
    return result.scalars().all()
```

The snippet is illustrative and was not executed in this batch. The session is
created per request, closed by the context manager, and must not be stored in a
module global or shared across concurrent requests.

### Async boundaries

- Call an async database driver from an async endpoint. A synchronous driver in
  an `async def` blocks the event loop.
- Use a synchronous endpoint when the libraries are synchronous and the work is
  I/O-bound, so Starlette can run it in the thread pool.
- Move CPU-heavy work to a process pool, a worker queue, or a separate service.
  An async endpoint does not make CPU work concurrent.
- Set timeouts on outbound HTTP, database, and cache calls.
- Do not create a new connection pool per request.
- Use the application lifespan for resources that are genuinely process-wide:
  the engine, a shared HTTP client, telemetry, and caches that are safe to share.

## Testing and debugging

Test the HTTP boundary, not the decorator. Build an app with test settings, use
an ASGI test client, and override dependencies that provide external services.
Keep a real database in integration tests where query semantics matter; SQLite
is not a substitute for PostgreSQL-specific behaviour.

```python
import pytest
from httpx import ASGITransport, AsyncClient

from app.main import create_app


@pytest.mark.asyncio
async def test_rejects_negative_price():
    app = create_app()
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        response = await client.post(
            "/products", json={"name": "Widget", "price_cents": -1}
        )
    assert response.status_code == 422
```

The test is illustrative and was not run in this batch. Also test the success
path, an unauthorised caller, a missing object, a duplicate write, and a database
failure. Assert the response body does not contain internal exception text.

Debugging checklist:

- Read the validation error location and type before changing the model; a 422
  is often a client contract mismatch, not a server bug.
- Check whether an endpoint is sync or async and what its libraries actually do.
- Inspect pool wait time, active connections, and query count per request.
- Use request ids in logs and propagate trace context to outbound calls.
- Reproduce through the same proxy and worker configuration used in production.

## Security

- Treat every request body, query parameter, header, cookie, and path segment as
  untrusted. Pydantic validation is necessary but not sufficient for
  authorisation or business rules.
- Authenticate and authorise each object access. A dependency that checks a token
  does not prove the caller may read this invoice.
- Use a vetted OAuth2/OIDC or session implementation. Verify signature, issuer,
  audience, expiry, and not-before; never trust an algorithm chosen by the token
  header.
- Configure CORS explicitly. Wildcard origins with credentials are invalid and
  dangerous; list the real frontend origins.
- Restrict trusted proxy headers to known proxies; otherwise a client can spoof
  its scheme, host, or IP.
- Limit request body size and upload size at the proxy and in the app. Set
  timeouts for slow clients.
- Disable or protect interactive API documentation in environments where it
  exposes internal routes.
- Use parameterised queries through the ORM or driver. Never interpolate SQL.
- Keep secrets in environment or a secret store, not in source or logs. Settings
  objects should not print secret values.

## Performance

- Size the ASGI worker count and database pool together. More workers with the
  same database capacity can increase contention.
- Measure event-loop lag and thread-pool saturation, not only request latency.
- Stream large responses and paginate list endpoints. Serialising a million rows
  into memory is a denial-of-service risk.
- Select only needed columns and avoid lazy-loading relationships in a loop.
- Cache only data with a clear invalidation rule; per-process caches diverge
  across replicas.
- Compress responses at the proxy or with middleware after measuring the
  trade-off; already-compressed media should not be compressed again.
- Benchmark the production server with realistic payloads and database state,
  not the development reloader.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Event loop stalls under load | Blocking database or HTTP call inside `async def` | Use async libraries or a synchronous endpoint |
| Thread pool exhausted | Too many blocking endpoints or long calls | Reduce blocking work, add workers deliberately, set timeouts |
| 422 on a valid client payload | Model expects a different type, alias, or nested shape | Inspect the error location; version the contract |
| Response exposes a password hash | Returning an ORM object without a response model | Define a read model and exclude sensitive fields |
| Database pool exhausted | Sessions leaked, pool too small, or long transactions | Close sessions, shorten transactions, size pool from database capacity |
| Auth works locally, fails behind a proxy | Untrusted forwarded headers or wrong root path | Configure trusted proxies and the proxy's path prefix |
| Tests pass but production queries fail | SQLite vs PostgreSQL semantics | Run integration tests on the production engine |
| Dependency cleanup hides an error | Exception raised after the response started | Keep response streaming and cleanup responsibilities separate |

## Verification

This batch is documentation-only. No FastAPI service was installed, started, or
tested. On the target project, resolve the installed FastAPI, Starlette,
Pydantic, and ASGI server versions from the lockfile, then run the project's
checks:

```bash
python -m pytest
python -m pip check
```

Start the real ASGI server behind the same proxy shape used in production.
Verify a valid request, an invalid request, an unauthorised object access, a
database failure, and an oversized body. Inspect OpenAPI output for routes and
schemas that should not be public. Check logs for secrets and stack traces. A
passing test suite does not prove that the event loop stays responsive under
load or that authorisation covers every object.

## Sources

- FastAPI tutorial: https://fastapi.tiangolo.com/tutorial/
- FastAPI documentation, *Dependencies*: https://fastapi.tiangolo.com/tutorial/dependencies/
- FastAPI documentation, *Concurrency and async / await*: https://fastapi.tiangolo.com/async/
- FastAPI documentation, *Testing*: https://fastapi.tiangolo.com/tutorial/testing/

## Related

- `references/application-types/web/backend.md` owns the general backend
  lifecycle, authentication, transactions, and deployment shapes.
- `references/application-types/backend-services/apis-and-networking.md` covers
  HTTP, gRPC, GraphQL, realtime APIs, and edge behaviour.
- `references/engineering/databases/databases.md` covers schema design, indexes,
  isolation, and query plans.
