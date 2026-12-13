---
title: "Axum: extractors, Tower layers and Tokio services"
topic: "frameworks/axum/axum"
scope: "How Axum composes routes, extractors, state, errors and Tower middleware on Tokio, and how to test and operate the resulting service"
status: researched
last_verified: 2026-12-13
confidence: medium
sources:
  - https://docs.rs/axum/latest/axum/
  - https://docs.rs/axum/latest/axum/extract/
  - https://docs.rs/tower/latest/tower/
  - https://docs.rs/tower-http/latest/tower_http/
  - https://docs.rs/tokio/latest/tokio/
related:
  - references/application-types/web/backend.md
  - references/languages/rust/rust-async-and-ffi.md
  - references/engineering/networking/network-reliability.md
---

# Axum

Axum is a Rust HTTP framework built on `hyper`, `tower` and Tokio. Its central idea is composition: a handler is a function whose arguments are extractors, a router is a service, and middleware is a Tower layer wrapped around that service. The type system makes many wiring mistakes compile errors. It does not make blocking work, cancellation, body limits or authorization disappear.

## When to use this page

- Building or reviewing an Axum HTTP service with shared state and typed errors.
- Choosing extractor order, body limits or middleware placement.
- Integrating a database pool, authentication layer or observability stack.
- Writing handler tests without binding a real socket.
- Read `references/languages/rust/rust-async-and-ffi.md` for the future, executor and cancellation model. Read `references/application-types/web/backend.md` for protocol-neutral API and auth concerns.

## The model

A request passes through a stack of services:

```text
TCP listener
  -> hyper connection
  -> Tower service stack (trace, timeout, limit, auth, compression)
  -> Router
  -> method/path route
  -> extractors (parts first, body last)
  -> handler future
  -> IntoResponse
  -> response body
```

| Piece | Contract | Consequence |
| --- | --- | --- |
| `Router` | Maps path/method to a service | Route conflicts are detected at startup |
| Handler | Async function returning `IntoResponse` | Its arguments are extracted before the body runs |
| `FromRequestParts` | Reads method, URI, headers or extensions | Does not consume the body; can run before body extractors |
| `FromRequest` | May consume the body | Must be the last extractor in the argument list |
| `State` | Cloneable application state | Cloning must be cheap; do not clone a database connection per request |
| `IntoResponse` | Converts success or error into a response | Central place to map domain errors to status codes |
| Tower layer | Wraps a service | Order determines whether it sees rejections and response bodies |
| Tokio runtime | Drives connection and handler futures | Blocking the runtime stalls unrelated requests |

Extractor order is not cosmetic. A `Json<T>` extractor consumes the request body. Put it after `State`, `Path`, `Query` or a custom authentication extractor that only needs headers. If a body extractor appears before a parts extractor, the parts extractor may no longer have access to the body or the request may be rejected.

Rejections are responses too: built-in extractors return their own rejection types. Map body, path and authentication failures to a stable public shape, and log the internal cause without exposing parser or database details.

## Working knowledge

### Project layout

```text
service/
  Cargo.toml
  src/
    main.rs
    app.rs
    config.rs
    state.rs
    error.rs
    routes/
      mod.rs
      health.rs
      users.rs
    auth.rs
    db.rs
  tests/
    http_contract.rs
```

Keep `main.rs` responsible for configuration, telemetry, runtime startup and shutdown. Build the `Router` in a library function so tests can construct it without a network listener. Keep domain types independent of Axum extractors where practical; convert at the edge.

### Router, state and handlers

```rust
use axum::{extract::State, routing::get, Json, Router};
use serde::Serialize;
use std::sync::Arc;

#[derive(Clone)]
struct AppState {
    pool: sqlx::PgPool,
}

#[derive(Serialize)]
struct Health {
    status: &'static str,
}

async fn health(State(state): State<AppState>) -> Json<Health> {
    let _ = &state.pool;
    Json(Health { status: "ok" })
}

fn app(state: AppState) -> Router {
    Router::new()
        .route("/health", get(health))
        .with_state(state)
}
```

This is illustrative and was not compiled for this batch. The exact `sqlx` type and feature set must match the project's resolved dependencies. The important part is that `AppState` is cheap to clone: a pool handle, configuration handle or `Arc` around immutable data, not a fresh connection.

### Extractors and validation

```rust
use axum::{
    extract::{Path, Query},
    http::StatusCode,
    response::{IntoResponse, Response},
    Json,
};

#[derive(serde::Deserialize)]
struct Page {
    limit: Option<u32>,
}

async fn get_user(
    Path(id): Path<u64>,
    Query(page): Query<Page>,
) -> Result<Json<User>, AppError> {
    let _ = page.limit;
    let user = load_user(id).await?;
    Ok(Json(user))
}
```

### Errors

```rust
enum AppError {
    NotFound,
    Conflict,
    Internal,
}

impl IntoResponse for AppError {
    fn into_response(self) -> Response {
        let (status, message) = match self {
            AppError::NotFound => (StatusCode::NOT_FOUND, "not found"),
            AppError::Conflict => (StatusCode::CONFLICT, "conflict"),
            AppError::Internal => (StatusCode::INTERNAL_SERVER_ERROR, "internal error"),
        };
        (status, message).into_response()
    }
}
```

Log the internal cause with a request identifier; return a stable public message. Do not return `Display` output from a database or filesystem error. If the service exposes problem details, define the media type and fields centrally so every handler is consistent.

### Tower layers

A typical outer stack has request IDs and tracing, then timeouts, body limits, CORS and compression, then authentication and authorization. The exact order depends on what must observe the response. A timeout layer outside a tracing layer can cancel a request before the trace records completion; a body limit inside authentication may do unnecessary work before rejecting a huge request.

`Router::layer` applies to routes already added; `route_layer` applies only when a route matches. Use that distinction for authentication: an auth layer should not turn a 404 into a 401 if no route exists, unless the API deliberately hides resource existence.

### Tokio integration

Handlers run as futures on Tokio. CPU-heavy work, blocking file I/O and synchronous database drivers must go to `tokio::task::spawn_blocking` or a dedicated worker. `spawn_blocking` is not a magic thread pool for unbounded work; it has a queue and can starve under load.

Use `tokio::time::timeout` for bounded operations, but remember that dropping a future cancels it at an await point. Database operations and external calls need cancellation-safe cleanup or idempotency. For shutdown, stop accepting connections, signal cancellation, wait for in-flight requests up to a deadline, then abort only as a last resort. Axum's `with_graceful_shutdown` is the integration point; the shutdown future must itself complete reliably.

## Testing and debugging

- Build the router in a reusable function and test it with `tower::ServiceExt::oneshot`. This exercises routing, extractors, layers and response conversion without a socket.
- Assert status, content type and body shape. A 200 with an HTML error page is not a passing JSON contract.
- Test malformed JSON, missing headers, oversized bodies, unknown routes, wrong methods and authorization failures explicitly.
- Use a real database or a disposable container for query and transaction tests. A mock pool cannot prove SQL correctness.
- Test shutdown with an in-flight request; assert that the request completes or is cancelled according to the contract.
- Use `tracing` spans around request handling and include request IDs in logs. For latency, measure queue time, handler time and database time separately.

## Security

- Enforce authentication and object-level authorization in a layer or explicit service call. Routing alone is not authorization.
- Apply body-size, header-size, connection and request-time limits at the proxy and in the service.
- Configure CORS explicitly. Do not reflect arbitrary origins with credentials.
- Validate `Content-Type` before parsing; do not assume JSON because a client sent a JSON-looking body.
- Treat path and query parameters as untrusted. Do not pass them into filesystem paths, shell commands or SQL strings.
- Keep secrets out of `Debug` output and error responses. Redact authorization headers and cookies in traces.
- Use TLS at the edge and trust forwarded headers only from known proxies.
- Protect against request smuggling and ambiguous framing by relying on a maintained HTTP stack and a consistent proxy configuration.
- Rate-limit authentication and expensive endpoints; a timeout is not a rate limit.

## Performance

Measure request latency percentiles, in-flight requests, pool wait, allocation rate, CPU per request and error rate. Common wins are fewer serialization copies, pool reuse, no locks in the hot path, early body limits and blocking work moved off the runtime. A larger Tokio worker count does not fix a database bottleneck; change one variable and re-measure on the same host.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Handler never runs | Body extractor ordered before a parts extractor | Put body-consuming extractors last |
| Service stalls under load | Blocking call on the Tokio runtime | Move to `spawn_blocking` or a worker |
| Requests time out at the proxy but not in traces | Timeout layer inside tracing or missing upstream timeout | Put limits at the edge; instrument end-to-end |
| Pool exhaustion | Connections held across await or leaked | Scope transactions; return connections promptly; bound concurrency |
| Shutdown drops in-flight writes | Listener closes and runtime exits immediately | Drain with a deadline; make handlers cancellation-safe |
| Errors leak SQL or paths | `Display` of internal error returned | Map to stable public errors; log details separately |

## Verification

This page is documentation-only. No Axum service, test or build was executed for this batch. When implementing it, verify against the project's resolved crate versions:

```bash
cargo check
cargo test
```

Then exercise the real HTTP surface: malformed input, unknown route, unauthorized object, oversized body, downstream timeout and graceful shutdown with an in-flight request. Record the status, body and logs for each. A compile is not evidence that the service authorizes correctly.

## Sources

- Axum crate documentation: <https://docs.rs/axum/latest/axum/>
- Axum extractor documentation: <https://docs.rs/axum/latest/axum/extract/>
- Tower service abstraction: <https://docs.rs/tower/latest/tower/>
- Tower HTTP middleware: <https://docs.rs/tower-http/latest/tower_http/>
- Tokio runtime and task documentation: <https://docs.rs/tokio/latest/tokio/>

All source URLs returned HTTP 200 when checked on 2026-12-13. APIs and feature flags are version-sensitive; resolve them from `Cargo.lock` and the crate documentation for that version.

## Related

- `references/application-types/web/backend.md` — request lifecycle, auth, error and deployment rules independent of Axum.
- `references/languages/rust/rust-async-and-ffi.md` — futures, Tokio, cancellation and native boundaries.
- `references/engineering/networking/network-reliability.md` — timeouts, retries, partitions and failure behaviour at the network edge.
