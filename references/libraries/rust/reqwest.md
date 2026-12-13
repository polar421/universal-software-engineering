---
title: "reqwest: clients, pools, timeouts and streaming"
topic: "libraries/rust/reqwest"
scope: "How to use reqwest for bounded HTTP calls: client reuse, connection pools, timeouts, redirects, TLS, streaming, errors and test servers"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://docs.rs/reqwest/latest/reqwest/
  - https://docs.rs/reqwest/latest/reqwest/struct.ClientBuilder.html
  - https://docs.rs/reqwest/latest/reqwest/struct.Response.html
  - https://docs.rs/reqwest/latest/reqwest/blocking/index.html
  - https://docs.rs/reqwest/latest/reqwest/redirect/struct.Policy.html
  - https://docs.rs/reqwest/latest/reqwest/struct.RequestBuilder.html
related:
  - references/languages/rust/rust-async-and-ffi.md
  - references/libraries/rust/tokio.md
  - references/engineering/networking/advanced-networking.md
  - references/application-types/web/backend.md
---

# reqwest

`reqwest` is an async HTTP client for Rust with an optional blocking API. It
provides a reusable client, a connection pool, TLS backends, redirect policy,
cookies, proxies, JSON and streaming bodies. The library is not the hard part;
the hard part is choosing a deadline, a pool limit, a redirect policy and a
retry boundary that keep one slow dependency from consuming the whole service.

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

- Calling an HTTP API from an async Rust service or worker.
- Replacing a new `Client` per request with a reused, pooled client.
- Diagnosing a request that hangs because no total timeout was set.
- Streaming a large download or upload without buffering it in memory.
- Choosing redirect, TLS, proxy or cookie behaviour deliberately.
- Reviewing outbound calls for SSRF, credential leakage or retry storms.
- Deciding between `reqwest`, `hyper`, a generated client or a blocking tool.

Read `references/languages/rust/rust-async-and-ffi.md` for async runtime and FFI
boundaries, and `references/libraries/rust/tokio.md` for the runtime that drives
the futures. This page owns the HTTP client boundary.

## The model

A `reqwest::Client` is a reusable handle containing configuration and a
connection pool:

```text
Client
  ├── TLS configuration
  ├── redirect policy
  ├── cookie store (optional)
  ├── proxy configuration
  └── connection pool
        ├── idle HTTP/1.1 or HTTP/2 connections
        └── per-host limits
             |
          RequestBuilder
             ├── method, URL, headers, body
             ├── per-request timeout (where supported)
             └── send()
                    |
                  Response
                    ├── status and headers
                    ├── buffered body: text/json/bytes
                    └── streamed body: bytes_stream()
```

The client is cheap to clone; clones share the same pool and configuration. The
default redirect policy follows up to ten hops. The client-level timeout is a
total deadline that covers connecting through the end of the response body. The
docs state that the default is **no timeout**, so a service that never sets one
can wait indefinitely. A connect timeout is a separate phase and requires a
Tokio runtime with a timer enabled.

The blocking client is a separate API gated by the `blocking` feature. It must
not run inside an async runtime; the docs state that blocking inside a runtime
can panic. Use the async client in async code, or place blocking calls in
`tokio::task::spawn_blocking` when the surrounding caller is async.

### Body consumption

`Response` is consumed by `text`, `json` and `bytes`. You cannot call two of them
on the same response. Choose one path:

- `text()` decodes a complete body as a string.
- `json::<T>()` requires the `json` feature and `T: DeserializeOwned`.
- `bytes()` returns the complete body.
- `bytes_stream()` requires the `stream` feature and yields chunks.

For a large or untrusted body, stream with a byte and duration budget. Buffering
first and checking the length afterwards is too late for memory safety.

### Status handling

`reqwest` does not treat `4xx` or `5xx` as an error at `send()`. The response is
returned normally. Call `error_for_status()` to convert a client or server error
status into a `reqwest::Error`, or inspect `status()` and handle it explicitly.
The method returns the response on success and consumes it on error. It is not a
retry policy and it does not make a non-idempotent request safe to repeat.

## Working knowledge

### One client, explicit deadline

```rust
use std::time::Duration;
use reqwest::{redirect, Client};

fn make_client() -> reqwest::Result<Client> {
    Client::builder()
        .user_agent(concat!(
            env!("CARGO_PKG_NAME"),
            "/",
            env!("CARGO_PKG_VERSION")
        ))
        .timeout(Duration::from_secs(15))
        .connect_timeout(Duration::from_secs(3))
        .pool_idle_timeout(Duration::from_secs(60))
        .pool_max_idle_per_host(20)
        .redirect(redirect::Policy::limited(5))
        .https_only(true)
        .build()
}
```

This example was not executed in this batch. The values are illustrative. The
total timeout bounds the complete operation; the connect timeout bounds DNS,
TCP and TLS establishment. A 15-second total with a 3-second connect budget
leaves time for the server to respond, but the caller may still have a shorter
deadline. Keep the outer deadline shorter than the sum of retries and redirects.

`https_only(true)` rejects plain HTTP. It does not validate that a host is
public, that a URL is user-approved, or that a redirect stays in an allowlist.
Those are application controls.

### A bounded GET

```rust
use anyhow::{bail, Context, Result};
use reqwest::Client;
use serde::Deserialize;

#[derive(Debug, Deserialize)]
struct Order {
    id: String,
    status: String,
}

async fn fetch_order(client: &Client, base: &str, id: &str) -> Result<Order> {
    let response = client
        .get(format!("{base}/orders/{id}"))
        .header(reqwest::header::ACCEPT, "application/json")
        .send()
        .await?
        .error_for_status()?;

    let bytes = response.bytes().await?;
    if bytes.len() > 1_000_000 {
        bail!("response too large");
    }

    serde_json::from_slice(&bytes).context("invalid order JSON")
}
```

The size check is after buffering in this small example. For untrusted or large
resources, use `bytes_stream()` and stop before the accumulated size exceeds the
limit. Do not interpolate an unvalidated path segment; encode or validate it
before building the URL. If the API uses query parameters, use `.query(&[...])`
so `reqwest` encodes them.

### Streaming

```rust
use anyhow::{bail, Result};
use futures_util::StreamExt;
use reqwest::Client;

async fn copy_export(client: &Client, url: &str, max_bytes: usize) -> Result<Vec<u8>> {
    let response = client.get(url).send().await?.error_for_status()?;
    let mut stream = response.bytes_stream();
    let mut body = Vec::new();

    while let Some(chunk) = stream.next().await {
        let chunk = chunk?;
        if body.len() + chunk.len() > max_bytes {
            bail!("download exceeds limit");
        }
        body.extend_from_slice(&chunk);
    }

    Ok(body)
}
```

The example still accumulates the body, so it only proves incremental size
checking. For a real large download, write each chunk to a temporary file,
`fsync` and rename atomically, and enforce a total duration. A read timeout can
reset between chunks; it does not bound the total transfer.

### POST, JSON and idempotency

```rust
#[derive(serde::Serialize)]
struct CreateOrder<'a> {
    customer_id: &'a str,
    total_cents: i64,
}

let response = client
    .post(format!("{base}/orders"))
    .json(&CreateOrder { customer_id, total_cents })
    .send()
    .await?
    .error_for_status()?;
```

`.json()` requires the `json` feature and a `Serialize` body. A timeout or
connection reset does not prove that the server did not create the order.
Retrying a POST without an idempotency key can duplicate it. Use a server-side
idempotency key, or retry only operations that are safe to repeat. Redirects can
also turn a POST into a GET depending on the status code; review the policy for
non-idempotent requests.

### Auth and headers

Set stable headers on the client and per-request headers only where they differ:

```rust
use reqwest::header::{HeaderMap, HeaderValue, AUTHORIZATION};

let mut headers = HeaderMap::new();
headers.insert(AUTHORIZATION, HeaderValue::from_str(&format!("Bearer {token}"))?);

let client = Client::builder()
    .default_headers(headers)
    .build()?;
```

`HeaderValue::from_str` rejects invalid bytes. Do not log the header map: it
contains credentials. Rotate a token by constructing a new client or replacing
the auth layer at a controlled point, not by mutating shared headers from
concurrent tasks.

### Redirects and proxies

`redirect::Policy::none()` disables redirects; `limited(n)` caps the chain; a
custom policy can inspect the next URL. The default follows up to ten. For a
user-supplied URL, a redirect to `localhost`, a private address or a cloud
metadata endpoint is an SSRF path. Validate every hop or disable redirects.

Proxy configuration is client-level. Automatic system proxy behaviour and
environment variables depend on the enabled features and platform. In a
security-sensitive deployment, set an explicit proxy or disable automatic proxy
use, then test the actual egress path. Do not assume that an environment proxy
is not in use.

### TLS choices

`reqwest` can use different TLS backends depending on Cargo features. Choose one
deliberately, keep certificate verification enabled, and include a private CA
only through a configured certificate store. `https_only(true)` prevents a
downgrade to cleartext but does not pin certificates. Certificate pinning needs
a custom verifier and a rotation plan; it is not a checkbox.

## Platform notes

On Linux, TLS uses the selected backend and the system trust store is not
automatic for every configuration; verify the resolved feature set and CA bundle.
On Windows and macOS, platform certificate stores and proxy settings can differ.
On WebAssembly, `reqwest` switches to a browser-backed implementation: TLS,
cookies and blocking are browser-controlled, and some builder methods such as
the timeout are unavailable. Do not assume a native timeout exists in a WASM
build.

The blocking client is gated by the `blocking` feature and is unavailable on
some WASM targets. It panics if executed inside an async runtime. If a blocking
library must call an async service, isolate it with `spawn_blocking` rather than
starting a nested runtime.

## Testing and debugging

Test with a local server or a mock server, not the public internet. A local
`hyper`/`axum` test server gives real sockets, redirects, headers and streaming.
A mock crate such as `wiremock` can match requests, but it does not prove TLS,
proxy or DNS behaviour. Keep a small number of integration tests against the
real dependency contract.

Cover:

- A `200` with a valid body and an invalid body.
- `400`, `401`, `403`, `404`, `429` and `500` statuses.
- Connect failure, read timeout, total timeout and a connection reset mid-body.
- A redirect loop, a cross-host redirect and a disabled redirect policy.
- A response that exceeds the byte limit.
- A POST that is retried with and without an idempotency key.
- A TLS failure with a test certificate; do not disable verification in the
  production client to make the test pass.

Debugging checklist:

- Log method, URL without secrets, status, elapsed time and a request id.
- Check whether the error is a timeout, connect error or status error:
  `error.is_timeout()`, `error.is_connect()` and `error.status()` where available.
- Confirm the client actually has a total timeout. `Client::new()` has no default
  total timeout.
- Inspect the redirect policy and final URL for unexpected hops.
- Use `RUST_LOG` with `reqwest` and `hyper` tracing in a controlled environment;
  trace logs can include headers and bodies.
- Reproduce with the same TLS feature set and proxy configuration as production.

## Security

- Treat user-supplied URLs as SSRF candidates. Allowlist scheme, host and port;
  block loopback, link-local, private, multicast and metadata addresses unless
  explicitly needed.
- Validate every redirect hop, or set `Policy::none()` for untrusted URLs. A
  public hostname can resolve or redirect to an internal service.
- Keep certificate verification on. Do not ship
  `danger_accept_invalid_certs(true)` outside a controlled test.
- Use `https_only(true)` for service-to-service calls that must never downgrade.
- Do not put tokens or personal data in URLs. Headers and bodies can still leak
  through logs; redact them centrally.
- Bound response size, streaming duration and decompression. A compressed body
  can expand far beyond its wire size.
- Reject unexpected content types before parsing. `json()` on an HTML error page
  produces a deserialization error, not a useful contract.
- Use a dedicated egress identity and least-privilege credentials. Rotate secrets
  without rebuilding the whole binary where possible.
- Review proxy environment variables and system proxy settings. An unexpected
  proxy sees the request and may see credentials.

## Performance

- Reuse one `Client` per process or worker. Clones share the pool; constructing a
  new client per request discards warm connections.
- Set a finite total timeout. A request without a deadline can hold a task and a
  connection indefinitely.
- Tune `pool_max_idle_per_host` and `pool_idle_timeout` from measured
  concurrency and the dependency's keepalive behaviour. The default idle timeout
  is 90 seconds and the default per-host idle limit is unlimited; those defaults
  are not a sizing plan.
- Use streaming for large bodies and bound chunk buffers. Do not collect a
  multi-gigabyte response into a `Vec<u8>`.
- Enable compression only when the dependency and content type justify it, and
  account for decompression CPU and memory.
- HTTP/2 can multiplex requests over one connection, but it does not remove
  server concurrency limits or tail latency. Measure before making it a default.
- Avoid holding a connection across a long CPU operation. Finish or drop the
  response before doing unrelated work.
- Record connect, TLS, time-to-first-byte and body time separately.

## Failure modes

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| Request hangs indefinitely | No client total timeout | Set `ClientBuilder::timeout` and an outer deadline |
| Connect succeeds but body never finishes | No read timeout | Set `read_timeout` or a total timeout |
| Every request opens a new connection | New `Client` per call | Reuse one client and clone it |
| Pool grows without bound | Unlimited idle connections or many hosts | Set `pool_max_idle_per_host` and idle timeout |
| `send()` returns `Ok` for a 500 | HTTP status is not a transport error | Inspect status or call `error_for_status()` |
| A retry duplicates a POST | Retry without idempotency | Add an idempotency key or do not retry |
| Redirect goes to an internal host | Automatic redirects on a user URL | Disable redirects or validate every hop |
| TLS fails only in production | Different backend, CA store or proxy | Reproduce with the production feature set and trust store |
| Blocking client panics | Called inside a Tokio runtime | Use async client or `spawn_blocking` |
| WASM build lacks timeout | Browser-backed client disables the builder method | Enforce a deadline with `AbortController` or the browser API |
| Body parse fails after a 200 | Wrong content type or contract | Check status, content type and schema before parsing |

## Verification

This page is documentation-only. No reqwest client was compiled or executed in
this batch, and no latency or throughput number is claimed. On the target
project, resolve the reqwest version and enabled features from `Cargo.lock` and
run:

```bash
cargo check
cargo test
cargo clippy -- -D warnings
```

Then run the client against a controlled server and verify a successful body, a
4xx and 5xx, a connection refusal, a timeout, a redirect, a streamed body over
the limit, and a TLS failure. Confirm the client is reused across requests and
that the pool does not grow without bound. A compile check does not prove DNS,
TLS, proxy or redirect behaviour.

## Sources

- reqwest crate documentation: <https://docs.rs/reqwest/latest/reqwest/>
- `ClientBuilder`: <https://docs.rs/reqwest/latest/reqwest/struct.ClientBuilder.html>
- `Response`: <https://docs.rs/reqwest/latest/reqwest/struct.Response.html>
- Blocking client: <https://docs.rs/reqwest/latest/reqwest/blocking/index.html>
- Redirect policy: <https://docs.rs/reqwest/latest/reqwest/redirect/struct.Policy.html>
- `RequestBuilder`: <https://docs.rs/reqwest/latest/reqwest/struct.RequestBuilder.html>

## Related

- `references/languages/rust/rust-async-and-ffi.md` for async task structure,
  cancellation, FFI and runtime boundaries.
- `references/libraries/rust/tokio.md` for timers, task lifecycle and blocking
  work isolation.
- `references/engineering/networking/advanced-networking.md` for timeout,
  retry, idempotency and backpressure theory.
- `references/application-types/web/backend.md` for service request handling
  and outbound dependency boundaries.
