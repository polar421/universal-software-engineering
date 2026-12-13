---
title: "HTTPX: clients, pools, timeouts and test transports"
topic: "libraries/python/httpx"
scope: "How to use HTTPX clients safely: connection pools, timeouts, redirects, streaming, TLS, retries, ASGI testing and outbound request security"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.python-httpx.org/
  - https://www.python-httpx.org/advanced/clients/
  - https://www.python-httpx.org/advanced/timeouts/
  - https://www.python-httpx.org/advanced/resource-limits/
  - https://www.python-httpx.org/advanced/transports/
  - https://www.python-httpx.org/async/
  - https://www.python-httpx.org/exceptions/
  - https://www.python-httpx.org/compatibility/
related:
  - references/languages/python/python.md
  - references/engineering/networking/advanced-networking.md
  - references/application-types/web/backend.md
  - references/libraries/python/pydantic.md
---

# HTTPX

HTTPX is a Python HTTP client with synchronous and asynchronous APIs, connection
pooling, HTTP/2 support, streaming and pluggable transports. The important
decisions are not `client.get(url)`: they are client lifetime, timeout budget,
connection limits, redirect policy, TLS verification, retry scope and how the
response body is consumed. Those choices decide whether a service degrades
cleanly under a slow dependency or turns one failure into a retry storm.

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

- Calling an external HTTP API from a Python service, worker or CLI.
- Replacing top-level `httpx.get` calls that create a new connection each time.
- Diagnosing connect, read, write or pool timeouts under load.
- Adding streaming downloads, uploads or server-sent events.
- Testing an ASGI application without opening a network port.
- Reviewing outbound calls for SSRF, credential leakage or unbounded response
  bodies.
- Choosing between HTTPX, `requests`, `aiohttp` and a generated API client.

Read `references/engineering/networking/advanced-networking.md` for retry and
timeout theory, and `references/languages/python/python.md` for runtime and
packaging choices. This page owns the HTTPX client boundary.

## The model

An HTTPX request passes through a client, a transport, a connection pool and TLS
configuration:

```text
Client / AsyncClient
  ├── defaults: base_url, headers, auth, cookies, timeout, limits
  ├── redirect policy and history
  ├── transport: HTTPTransport or custom transport
  │     ├── connection pool
  │     ├── TLS context and certificate verification
  │     └── HTTP/1.1 or HTTP/2 connection
  └── response: status, headers, stream or buffered body
```

A `Client` owns a connection pool. Reusing one client reuses TCP/TLS connections
and avoids repeated handshakes. The top-level `httpx.get()` API is convenient for
scripts, but the documentation notes that it creates a new connection for each
request. A long-lived service should own a client for the lifetime of the
process or worker and close it on shutdown.

`AsyncClient` is the async equivalent. Do not call the synchronous `Client` from
an async request path; it blocks the event loop. Do not share a client across
event loops or mutate its authentication and cookie state concurrently. A
client can be shared, but the application must define its lifetime and avoid
concurrent configuration changes.

### Timeouts are a budget

HTTPX enforces timeouts by default. The default is five seconds of network
inactivity, not a single five-second deadline for the whole operation. Configure
the phases explicitly when the dependency has different connect and read
behaviour:

```python
import httpx

timeout = httpx.Timeout(
    10.0,
    connect=2.0,
    read=10.0,
    write=10.0,
    pool=2.0,
)
```

| Phase | What it bounds | Typical failure |
| --- | --- | --- |
| Connect | DNS, TCP and TLS establishment | `ConnectTimeout` |
| Read | Waiting for the next response bytes | `ReadTimeout` |
| Write | Sending request bytes | `WriteTimeout` |
| Pool | Waiting for a free connection | `PoolTimeout` |

A total request deadline is still the caller's responsibility. If an operation
must finish in 15 seconds, set a deadline in the application and make the HTTPX
phases fit inside it. Do not set `timeout=None` to make a flaky call "work"; it
converts a slow dependency into an exhausted worker.

### Limits and connection reuse

`httpx.Limits` controls the pool:

```python
limits = httpx.Limits(
    max_connections=50,
    max_keepalive_connections=10,
    keepalive_expiry=30.0,
)
client = httpx.Client(timeout=timeout, limits=limits)
```

The defaults are part of the documented API: `max_connections=100`,
`max_keepalive_connections=20` and `keepalive_expiry=5.0` seconds. Treat those as
a starting point, not a universal size. Each worker process has its own pool.
Ten workers with 100 connections each can open a thousand connections to one
dependency. Size from the dependency's limit, expected concurrency and latency.

`max_keepalive_connections` bounds idle reuse. A low value causes more TLS
handshakes; a high value holds sockets open. Measure connection churn and pool
wait time instead of guessing.

### Redirects, retries and status errors

HTTPX does **not** follow redirects by default. Pass `follow_redirects=True` on
the client or the request when redirects are expected. `max_redirects` bounds
the chain; `response.history` shows what happened. Following redirects blindly
is an SSRF risk when the URL is user-controlled, because the final destination
can be an internal address.

`HTTPTransport(retries=N)` retries only `ConnectError` and `ConnectTimeout`. It
does not retry `ReadTimeout`, `WriteTimeout`, arbitrary `5xx` responses or
non-idempotent requests. A retry policy that handles those cases belongs in the
application or a general retry library, and it must be limited to idempotent
operations.

`response.raise_for_status()` raises `HTTPStatusError` for `4xx` and `5xx`.
Without it, a failed response is just data and can enter a success path. Read the
error body with a size limit, and do not assume it is JSON.

## Working knowledge

### One client per process

```python
from contextlib import asynccontextmanager
import httpx


@asynccontextmanager
async def make_client():
    timeout = httpx.Timeout(10.0, connect=2.0)
    limits = httpx.Limits(max_connections=50, max_keepalive_connections=10)
    async with httpx.AsyncClient(
        base_url="https://api.example.com",
        timeout=timeout,
        limits=limits,
        headers={"User-Agent": "acme-worker/1.0"},
        follow_redirects=False,
    ) as client:
        yield client
```

This example was not executed in this batch. The client is opened once and
closed by the context manager. Do not construct a new client inside a loop or a
request handler.

### A bounded request

```python
async def fetch_order(client: httpx.AsyncClient, order_id: str):
    response = await client.get(
        f"/orders/{order_id}",
        headers={"Accept": "application/json"},
    )
    response.raise_for_status()
    if len(response.content) > 1_000_000:
        raise ValueError("order response is too large")
    return response.json()
```

The response is buffered here, so the size check happens after the body is in
memory. For large or untrusted bodies, stream and stop at a byte limit instead:

```python
async with client.stream("GET", "/export") as response:
    response.raise_for_status()
    total = 0
    async for chunk in response.aiter_bytes():
        total += len(chunk)
        if total > 10_000_000:
            raise ValueError("export exceeds limit")
        await sink.write(chunk)
```

The stream context manager must stay open while the body is read. Do not return
a response object from inside the block and consume it later.

### Auth and headers

Use a client-level auth object or explicit headers, not ad hoc concatenation:

```python
import httpx

client = httpx.Client(
    auth=httpx.BasicAuth("service-user", password),
    headers={"Accept": "application/json"},
)
```

`BasicAuth` is only safe over TLS. For bearer tokens, set an `Authorization`
header from a secret store and avoid logging request headers at debug level.
Rotate credentials by replacing the client or its auth object at a controlled
point; do not mutate shared headers from concurrent tasks.

### ASGI and mock transports in tests

`ASGITransport` calls an ASGI app directly, without a socket:

```python
transport = httpx.ASGITransport(app=app)
async with httpx.AsyncClient(
    transport=transport,
    base_url="http://testserver",
) as client:
    response = await client.get("/health")
    assert response.status_code == 200
```

HTTPX does not run ASGI lifespan events. If startup and shutdown matter, use an
explicit lifespan manager in the test or exercise a real server.

`MockTransport` maps requests to deterministic responses. It is useful for unit
tests and for failing a third-party call without network access. For a complete
HTTP mock layer with request assertions, use a maintained library such as
`respx` or `pytest-httpx`; do not build a fragile ad hoc mock for every test.

### Streaming uploads and downloads

- Use `content=` with bytes or an iterator for a raw body.
- Use `files=` for multipart uploads and check the field names and content type.
- Stream downloads with `client.stream()` and consume `iter_bytes`,
  `iter_text` or `iter_lines` inside the context.
- Apply timeouts to the stream; a read timeout applies between chunks, not to
  the total transfer.
- Bound total bytes, duration and disk usage before writing to permanent
  storage.

### TLS and proxies

HTTPX verifies TLS by default. `verify=False` disables verification and is not a
production fix. Use a custom `ssl.SSLContext` for a private CA, and keep
certificate files out of the repository. `trust_env=True` is the default, so
environment proxy variables can affect requests; set an explicit transport or
`trust_env=False` when proxy behaviour must be deterministic.

## Platform notes

HTTPX runs on CPython and PyPy wherever the `httpcore`/`h11` stack and optional
HTTP/2 dependency are available. Linux, Windows and macOS differ mainly in proxy
environment handling, certificate stores and event-loop policy. Use `asyncio`
consistently, and do not mix a client created on one event loop with another.

For HTTP/2, install the optional `h2` dependency and pass `http2=True`. A server
may still negotiate HTTP/1.1; verify the protocol with response extensions or
transport logs rather than assuming HTTP/2 is active.

## Testing and debugging

Test with no real external network:

- `MockTransport` for fixed responses and error statuses.
- `ASGITransport` for the application's own endpoints.
- A local test server when you need real sockets, redirects or streaming.
- A library such as `respx` when request matching and call counts matter.

Cover connect timeout, read timeout, pool timeout, 401/403, 404, 429 with
`Retry-After`, 500, malformed JSON, oversized body, redirect chain, and a
connection reset in the middle of a stream. Assert that retries happen only for
the operations and errors you intended.

Debugging checklist:

- Log method, URL without query secrets, status, elapsed time and a request id.
  Do not log authorization headers, cookies or full bodies.
- Distinguish `PoolTimeout` from `ConnectTimeout` and `ReadTimeout`.
- Inspect `response.request` and `response.history` for the actual method, URL
  and redirect chain.
- Check whether a proxy from the environment is intercepting traffic.
- Use `HTTPX_LOG_LEVEL=trace` only in a controlled environment; trace logs can
  include sensitive headers and bodies.
- Reproduce with the same client limits and timeout configuration as production.

## Security

- Treat every user-supplied URL as an SSRF candidate. Allowlist scheme, host and
  port; resolve names and block loopback, link-local, private and metadata
  addresses unless the feature explicitly needs them.
- If redirects are enabled, validate each hop or disable redirects for untrusted
  URLs. A safe initial host can redirect to an internal address.
- Keep TLS verification on. A custom CA should be loaded deliberately, not by
  disabling verification.
- Do not put tokens in URLs or query strings; they leak through logs, proxies and
  browser history.
- Bound response size and streaming duration. A decompression bomb or endless
  stream can exhaust memory or disk.
- Reject unexpected content types before parsing. Do not assume an error body is
  JSON or safe to display.
- Disable or tightly scope environment proxy trust when the deployment must not
  inherit user proxy settings.
- Use a dedicated egress identity and least-privilege credentials for outbound
  calls. Rotate secrets without redeploying the whole application where possible.
- Treat redirect history and error bodies as untrusted data; escape them before
  showing them in an admin UI.

## Performance

- Reuse one client per process or worker. Top-level requests pay connection setup
  repeatedly.
- Tune `max_connections` and `max_keepalive_connections` from measured
  concurrency and the dependency's capacity. Watch `PoolTimeout`.
- Use HTTP/2 only when the dependency supports it and multiplexing helps; it adds
  complexity and does not fix a slow server.
- Stream large bodies instead of buffering them. Do not call `.content` or
  `.json()` on a response you intended to stream.
- Keep connections warm for latency-sensitive services, but respect idle
  timeouts and server-side keepalive limits.
- Set per-phase timeouts below the caller's deadline. A 30-second read timeout
  inside a 10-second request budget is dead code.
- Measure connection churn, TLS handshake time, pool wait, time to first byte and
  total body time separately.

## Failure modes

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| New TLS handshake for every request | Top-level API or a new client per call | Reuse one long-lived client |
| `PoolTimeout` under load | Pool too small or responses not closed | Close responses, stream with context managers, size the pool |
| `ConnectTimeout` but not `ReadTimeout` | DNS/TCP/TLS establishment slow | Check network, proxy, DNS and connect budget |
| `ReadTimeout` on a large body | Timeout is per read inactivity, or server is slow | Increase read budget deliberately or stream with progress |
| `HTTPStatusError` crashes a background job | `raise_for_status` used without a retry/error policy | Classify status, retry only safe cases, record the body |
| Redirect goes somewhere unexpected | `follow_redirects=True` on a user URL | Disable redirects or validate every hop |
| Event loop stalls | Synchronous `Client` used inside async code | Use `AsyncClient` or run blocking work in a thread |
| HTTP/2 not used | Optional dependency missing or server downgrade | Install the HTTP/2 extra and verify negotiation |
| Proxy unexpectedly used | `trust_env=True` inherited environment | Set explicit transport or `trust_env=False` |
| Memory grows during downloads | Response buffered instead of streamed | Use `stream()` and bound chunks |

## Verification

This page is documentation-only. No HTTPX client was installed or executed in
this batch. On the target project, resolve the installed HTTPX version from the
lockfile and run the test suite. Then verify with a controlled server:

```bash
python -m pytest
python -c "import httpx; print(httpx.__version__)"
```

Exercise a connect failure, a read timeout, a 500 response, a redirect, a
streamed body over the byte limit, and an ASGI request without a socket. Confirm
that a reused client performs one TLS handshake for several requests, and that
the pool does not grow without bound. A passing unit test with `MockTransport`
does not prove real DNS, TLS, proxy or HTTP/2 behaviour.

## Sources

- HTTPX documentation: <https://www.python-httpx.org/>
- HTTPX, *Clients*: <https://www.python-httpx.org/advanced/clients/>
- HTTPX, *Timeouts*: <https://www.python-httpx.org/advanced/timeouts/>
- HTTPX, *Resource Limits*: <https://www.python-httpx.org/advanced/resource-limits/>
- HTTPX, *Transports*: <https://www.python-httpx.org/advanced/transports/>
- HTTPX, *Async Support*: <https://www.python-httpx.org/async/>
- HTTPX, *Exceptions*: <https://www.python-httpx.org/exceptions/>
- HTTPX, *Requests Compatibility*: <https://www.python-httpx.org/compatibility/>

## Related

- `references/languages/python/python.md` for packaging, typing, async runtime
  behaviour and environment choices.
- `references/engineering/networking/advanced-networking.md` for timeout,
  retry, idempotency and backpressure theory.
- `references/application-types/web/backend.md` for request handling and
  service boundaries.
- `references/libraries/python/pydantic.md` for validating the data received
  from an HTTP response before it enters the domain.
