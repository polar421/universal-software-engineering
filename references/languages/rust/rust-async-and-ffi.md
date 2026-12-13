---
title: "Rust async, FFI and native interop"
topic: "languages/rust/rust-async-and-ffi"
scope: "How Tokio-based async works, how to cross a C or C++ boundary safely, and how to profile, fuzz and audit the result"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://docs.rs/tokio/latest/tokio/
  - https://tokio.rs/tokio/tutorial
  - https://docs.rs/tracing/latest/tracing/
  - https://doc.rust-lang.org/nomicon/
  - https://github.com/dtolnay/cxx
  - https://pyo3.rs/
  - https://napi.rs/
  - https://github.com/rust-lang/miri
  - https://github.com/rust-fuzz/cargo-fuzz
related:
  - references/languages/rust/rust.md
  - references/languages/cpp/cpp.md
  - references/engineering/performance/performance.md
  - references/engineering/security/quality-security.md
---

# Rust async, FFI and native interop

Two boundaries cause most of the hard bugs in production Rust: the boundary
between a future and the executor that polls it, and the boundary between Rust
and code written in another language. Both are places where the compiler's
guarantees stop being complete — cancellation can drop state mid-operation, and
`unsafe` FFI can violate aliasing or ownership without a diagnostic.

This page covers the async model and its runtime, then the mechanics of exposing
and consuming C and C++ APIs, and finally the tooling that makes both
reviewable: tracing, Miri, Loom, benchmarks, fuzzing and dependency audits.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Async is not threads](#async-is-not-threads)
- [The Future contract](#the-future-contract)
- [Tokio in practice](#tokio-in-practice)
- [Channels and shared state](#channels-and-shared-state)
- [Cancellation and timeouts](#cancellation-and-timeouts)
- [Backpressure and graceful shutdown](#backpressure-and-graceful-shutdown)
- [Tracing async code](#tracing-async-code)
- [The FFI boundary](#the-ffi-boundary)
- [Exposing Rust to C](#exposing-rust-to-c)
- [Consuming C with bindgen](#consuming-c-with-bindgen)
- [C++ interop with cxx](#cpp-interop-with-cxx)
- [Python and Node extensions](#python-and-node-extensions)
- [Unsafe review, Miri and Loom](#unsafe-review-miri-and-loom)
- [Profiling and benchmarking](#profiling-and-benchmarking)
- [Fuzzing](#fuzzing)
- [Supply-chain auditing](#supply-chain-auditing)
- [Plugins and shared libraries](#plugins-and-shared-libraries)
- [Pitfalls](#pitfalls)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Moving a service to async, or deciding that threads are the better tool.
- A task hangs, a channel deadlocks, or shutdown drops in-flight work.
- Wrapping a C library, exporting a Rust library to C/C++, or writing a Python
  or Node extension.
- An `unsafe` block needs review before it ships.
- A performance claim needs a benchmark rather than an anecdote.
- Read `references/languages/rust/rust.md` first if ownership, traits or Cargo are
  still unfamiliar.

## Async is not threads

Async is a way to multiplex many tasks on few threads. A future is a state
machine that yields when it cannot make progress; the executor resumes it when
the thing it waits for is ready. This is efficient for I/O-bound work with many
concurrent operations. It is not a speed-up for CPU-bound work, and it does not
create parallelism by itself.

| Workload | Better default |
| --- | --- |
| Many network connections, little CPU per request | Async (Tokio) |
| CPU-bound computation | Threads or `rayon`; async only at the edges |
| Blocking filesystem or legacy C library | `spawn_blocking` pool |
| A CLI that does one thing | Synchronous code; async adds complexity |
| Mixed | Async runtime plus a bounded blocking pool |

A common mistake is making everything async because the web framework is async.
The result is blocking calls hidden inside futures, which stalls the executor
thread and produces latency spikes that look like network problems.

## The Future contract

```rust
pub trait Future {
    type Output;
    fn poll(self: Pin<&mut Self>, cx: &mut Context<'_>) -> Poll<Self::Output>;
}
```

`Poll::Pending` means "not ready; wake me later". The future registers the
`Waker` from `Context` with whatever resource it waits on. When the resource
becomes ready, it calls `wake`, and the executor polls again. `Poll::Ready`
ends the future. `.await` is a loop that polls and yields to the executor
between `Pending` results.

Consequences that matter in review:

- **Dropping a future cancels it.** Cancellation is not a signal; it is the
  destructor running at an await point. Any protocol state held only in that
  future is lost.
- **`poll` must not block.** A blocking call inside `poll` blocks the executor
  thread and every task assigned to it.
- **Futures are lazy.** Creating a future does nothing until it is polled; a
  future stored and never awaited performs no work.
- **`Pin` exists because futures can be self-referential.** The async transform
  may hold references to its own fields across await points. Once pinned, the
  future cannot move, so those references stay valid.

`std` has the `Future` trait and combinators but no executor. A runtime is a
dependency, not part of the language.

## Tokio in practice

Tokio is the most widely used runtime, but it is not the only one. `async-std`
and `smol` exist; libraries should depend on `futures` traits and accept the
runtime the application chose where practical.

```toml
[dependencies]
tokio = { version = "1", features = ["rt-multi-thread", "macros", "time", "sync", "signal"] }
```

```rust
#[tokio::main]
async fn main() -> anyhow::Result<()> {
    let handle = tokio::spawn(async {
        tokio::time::sleep(std::time::Duration::from_millis(50)).await;
        42
    });

    let value = handle.await?;
    println!("{value}");
    Ok(())
}
```

Runtime flavours:

| Flavour | Threads | Use |
| --- | --- | --- |
| `new_current_thread` | One | Tests, small CLIs, `!Send` workloads with `LocalSet` |
| `new_multi_thread` | Worker pool | Servers; `worker_threads` defaults to CPU count |
| `#[tokio::main]` | Multi-thread unless `flavor = "current_thread"` | Application entry points |

Build a runtime explicitly when the application owns the lifecycle or needs
configuration:

```rust
fn main() -> anyhow::Result<()> {
    let runtime = tokio::runtime::Builder::new_multi_thread()
        .worker_threads(4)
        .max_blocking_threads(64)
        .enable_all()
        .thread_name("worker")
        .build()?;
    runtime.block_on(serve())
}

async fn serve() -> anyhow::Result<()> {
    Ok(())
}
```

`tokio::spawn` requires the future to be `Send + 'static`: it may run on any
worker thread and outlive the current stack frame. Borrowed data must be cloned
into an `Arc`, moved in, or handled with `tokio::task::LocalSet` on a
current-thread runtime.

```rust
use std::sync::Arc;

let state = Arc::new(load_state()?);
let mut tasks = tokio::task::JoinSet::new();

for shard in 0..8 {
    let state = Arc::clone(&state);
    tasks.spawn(async move {
        process_shard(shard, state).await
    });
}

while let Some(result) = tasks.join_next().await {
    result??;
}
```

`JoinSet` aborts its remaining tasks when dropped. That is a useful default for
request-scoped work and a dangerous one for work that must finish; call
`join_next` until empty, or keep the handles elsewhere, when completion matters.

Never call `std::thread::sleep`, blocking file I/O or a synchronous database
driver directly in an async task. Wrap it:

```rust
let text = tokio::task::spawn_blocking(move || std::fs::read_to_string(path)).await??;
```

The blocking pool is separate from the worker pool. Saturating it stalls other
blocking work but does not stop the reactor; that is why it is safer than
blocking a worker.

## Channels and shared state

| Primitive | Pattern | Backpressure | Notes |
| --- | --- | --- | --- |
| `mpsc::channel(n)` | Many producers, one consumer | Yes, `send().await` waits | Bounded is the safe default |
| `mpsc::unbounded_channel()` | Same, no cap | No | Memory grows with the backlog |
| `oneshot::channel()` | One request, one response | n/a | Common for reply paths |
| `broadcast::channel(n)` | Many consumers, every message | Lagging receivers get `RecvError::Lagged` | Slow consumers lose data by design |
| `watch::channel(v)` | Many consumers, latest value only | No queue | Configuration and shutdown flags |
| `Semaphore` | Limit concurrent operations | Yes | Permits, not messages |

```rust
use tokio::sync::mpsc;

// A bounded queue feeding a small pool. tokio's mpsc receiver is
// single-consumer, so the dispatcher owns it and hands work to per-worker
// channels. This keeps the backpressure point in one place.
let (job_tx, mut job_rx) = mpsc::channel::<Job>(128);
let mut workers = Vec::new();

for _ in 0..4 {
    let (tx, mut rx) = mpsc::channel::<Job>(16);
    workers.push(tx);
    tokio::spawn(async move {
        while let Some(job) = rx.recv().await {
            handle(job).await;
        }
    });
}

let mut next = 0;
while let Some(job) = job_rx.recv().await {
    if workers[next].send(job).await.is_err() {
        break; // that worker exited; a real pool would respawn or rebalance
    }
    next = (next + 1) % workers.len();
}
```

`tokio::sync::mpsc` is a single-consumer queue: cloning the sender is fine,
cloning the receiver is not possible. If several workers must pull from one
queue directly, use `async_channel` (multi-consumer) or an actor that owns the
receiver. Wrapping a `Receiver` in a `Mutex` technically works and usually
serialises exactly the contention the pool was meant to remove.

Shared state:

```rust
use std::sync::Arc;
use tokio::sync::Mutex;

let counter = Arc::new(Mutex::new(0u64));
{
    let mut guard = counter.lock().await;
    *guard += 1;
} // drop before the next await
```

`std::sync::Mutex` is faster when the critical section contains no await; it is
a bug to hold its guard across an await because the task may resume on another
thread and the guard is not `Send` in that context. `tokio::sync::Mutex` is
async-aware and can be held across awaits, at the cost of a heavier lock. Prefer
`std` when the section is short and synchronous.

Atomics suit counters and flags. `Ordering::Relaxed` is for statistics;
`Acquire`/`Release` for publishing data; `SeqCst` when unsure and the cost is
irrelevant. Getting this wrong produces bugs that appear only on weakly ordered
CPUs (ARM), not on x86.

## Cancellation and timeouts

```rust
use tokio::time::{timeout, Duration};

match timeout(Duration::from_secs(5), fetch(url)).await {
    Ok(Ok(body)) => Ok(body),
    Ok(Err(error)) => Err(error.into()),
    Err(_elapsed) => Err(anyhow::anyhow!("timed out after 5s")),
}
```

`timeout` drops the inner future on expiry. If the future was in the middle of
a protocol step, that step is now half-done. This is the core cancellation
hazard:

- A half-written request may have reached the server.
- A database transaction may be open until its connection is dropped.
- A file may be partially written.
- A `select!` branch that loses is dropped, not paused.

Cancellation safety is a property of each operation. Reads that either complete
or leave the stream untouched are usually safe. Writes are usually not: a
cancelled write may have transmitted a prefix. Design for it with idempotency
keys, transactions with rollback on drop, or explicit state machines that can
resume.

```rust
use tokio::select;

select! {
    result = read_message(&mut socket) => handle(result?).await?,
    _ = shutdown.cancelled() => break,
}
```

`select!` polls branches in random order by default; `biased;` makes it
deterministic. Losing branches are dropped, so only use cancel-safe operations
inside it. When a branch must not be cancelled, run it in a spawned task and
await the handle from `select!`.

`tokio_util::sync::CancellationToken` is a cloneable shutdown signal that works
with `select!` and propagates to child tasks. It is preferable to a boolean
flag because it wakes waiters.

## Backpressure and graceful shutdown

Unbounded queues convert a slow consumer into an out-of-memory crash. Bound the
queue at the point where work enters the system, and decide what happens when
it is full: wait, reject, or shed load.

```rust
let (tx, mut rx) = tokio::sync::mpsc::channel(256);

let producer = tokio::spawn(async move {
    for item in source {
        if tx.send(item).await.is_err() {
            break; // consumer stopped
        }
    }
});

let consumer = tokio::spawn(async move {
    while let Some(item) = rx.recv().await {
        process(item).await;
    }
});
```

Graceful shutdown sequence for a service:

1. Stop accepting new work (close the listener, return 503, or unsubscribe).
2. Signal children with a `CancellationToken`.
3. Wait for in-flight work with a deadline.
4. Flush buffers, commit or roll back transactions, close connections.
5. Exit non-zero if the deadline expired, so the supervisor knows.

```rust
async fn shutdown_signal() {
    let ctrl_c = async {
        tokio::signal::ctrl_c().await.expect("install handler");
    };

    #[cfg(unix)]
    let terminate = async {
        tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate())
            .expect("install handler")
            .recv()
            .await;
    };

    #[cfg(not(unix))]
    let terminate = std::future::pending::<()>();

    tokio::select! {
        _ = ctrl_c => {},
        _ = terminate => {},
    }
}
```

On Windows, console control events and service stop requests are different
mechanisms; a service should use the service control handler to trigger the same
cancellation token. See `references/platforms/windows/application-frameworks.md`.

## Tracing async code

```toml
[dependencies]
tracing = "0.1"
tracing-subscriber = { version = "0.3", features = ["env-filter", "fmt"] }
```

```rust
fn init_tracing() {
    use tracing_subscriber::{fmt, EnvFilter};
    fmt()
        .with_env_filter(EnvFilter::from_default_env())
        .with_target(true)
        .init();
}

#[tracing::instrument(skip(state), fields(request_id = %id))]
async fn handle(id: uuid::Uuid, state: Arc<State>) -> anyhow::Result<()> {
    tracing::info!("handling request");
    Ok(())
}
```

Spans survive await points, so a request keeps its context across tasks. Log
values, not just messages: `tracing::info!(rows = n, "query finished")` is
searchable, a formatted sentence is not. Never record secrets, tokens, full
payloads or personal data. Redact at the field definition with
`tracing::field::Empty` and a custom visitor, or simply do not log the value.

## The FFI boundary

Rust has no stable ABI. Any boundary that another language can call must use the
C ABI (`extern "C"`), `#[repr(C)]` types, and an explicit ownership contract.
The contract answers four questions for every pointer:

1. Who allocates it?
2. Who frees it, with which allocator?
3. How long is it valid?
4. What happens on null, error and partial data?

Without written answers, the boundary is a memory-safety bug waiting for a
second caller.

```rust
use std::ffi::{c_char, CStr, CString};
use std::os::raw::c_int;

#[repr(C)]
pub struct Point {
    pub x: f64,
    pub y: f64,
}

#[unsafe(no_mangle)]
pub extern "C" fn point_distance(a: *const Point, b: *const Point) -> f64 {
    if a.is_null() || b.is_null() {
        return f64::NAN;
    }
    // SAFETY: both pointers are non-null and required by the contract to point
    // to valid, aligned Point values for the duration of the call.
    let (a, b) = unsafe { (&*a, &*b) };
    ((a.x - b.x).powi(2) + (a.y - b.y).powi(2)).sqrt()
}
```

Edition 2024 requires `#[unsafe(no_mangle)]` and `unsafe extern "C" { ... }`
blocks. In earlier editions the attribute is `#[no_mangle]`; the unsafe form is
accepted from Rust 1.82 onward. If the crate must build on both, use the
edition-appropriate form or keep the crate on edition 2021 until consumers
migrate.

## Exposing Rust to C

```toml
[lib]
crate-type = ["cdylib", "staticlib"]
```

```c
/* include/mylib.h — the header is part of the public contract */
#include <stdint.h>

typedef struct MyHandle MyHandle;

/* Returns NULL on failure and writes a Rust-owned message to *err.
   Free it with mylib_string_free, not free(). */
MyHandle *mylib_open(const char *path, char **err);

/* Returns 0 on success, negative error code on failure. */
int32_t mylib_step(MyHandle *handle);

/* Frees the handle. Safe on NULL. */
void mylib_close(MyHandle *handle);

/* Frees a string returned through *err. */
void mylib_string_free(char *value);
```

```rust
use std::ffi::{c_char, CStr, CString};

pub struct MyHandle {
    inner: std::fs::File,
}

#[unsafe(no_mangle)]
pub extern "C" fn mylib_open(
    path: *const c_char,
    err: *mut *mut c_char,
) -> *mut MyHandle {
    if path.is_null() {
        set_error(err, "path is null");
        return std::ptr::null_mut();
    }

    // SAFETY: the caller guarantees a NUL-terminated string for the call.
    let path = match unsafe { CStr::from_ptr(path) }.to_str() {
        Ok(value) => value,
        Err(_) => {
            set_error(err, "path is not valid UTF-8");
            return std::ptr::null_mut();
        }
    };

    match std::fs::File::open(path) {
        Ok(file) => Box::into_raw(Box::new(MyHandle { inner: file })),
        Err(error) => {
            set_error(err, &error.to_string());
            std::ptr::null_mut()
        }
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn mylib_close(handle: *mut MyHandle) {
    if handle.is_null() {
        return;
    }
    // SAFETY: the pointer came from Box::into_raw and is freed exactly once.
    drop(unsafe { Box::from_raw(handle) });
}

fn set_error(err: *mut *mut c_char, message: &str) {
    if err.is_null() {
        return;
    }
    let value = CString::new(message).unwrap_or_default();
    // SAFETY: err is non-null and writable per the contract; the caller frees
    // the pointer with mylib_string_free.
    unsafe { *err = value.into_raw() };
}

#[unsafe(no_mangle)]
pub extern "C" fn mylib_string_free(value: *mut c_char) {
    if value.is_null() {
        return;
    }
    drop(unsafe { CString::from_raw(value) });
}

```

Rules that keep this reviewable:

- `panic = "abort"` for the FFI-facing library, or wrap every entry point in
  `catch_unwind`. An unwind across an `extern "C"` frame aborts the process on
  current compilers, which is safe but hard to diagnose.
- Never let a Rust panic message be the only error reporting path. Return codes
  and an out-parameter survive languages that do not understand Rust's panic
  runtime.
- `CString::new` fails on interior NUL bytes. Handle it; do not `unwrap` in a
  library that receives untrusted paths.
- Document which allocator owns each returned pointer. `Box::into_raw` memory
  must be reclaimed by Rust, not `free()`.
- Do not expose `&str`, `String`, `Vec`, trait objects or generic types across
  the C ABI. They have no stable layout.

## Consuming C with bindgen

`bindgen` generates Rust declarations from a C header. Run it in `build.rs`
only when the header is stable; commit the generated file when the build
environment cannot install libclang.

```rust
// build.rs
fn main() {
    println!("cargo:rerun-if-changed=wrapper.h");
    println!("cargo:rerun-if-changed=vendor/libfoo/include/foo.h");

    let bindings = bindgen::Builder::default()
        .header("wrapper.h")
        .clang_arg("-Ivendor/libfoo/include")
        .allowlist_function("foo_.*")
        .allowlist_type("foo_.*")
        .generate()
        .expect("generate bindings");

    let out = std::path::PathBuf::from(std::env::var("OUT_DIR").unwrap());
    bindings
        .write_to_file(out.join("bindings.rs"))
        .expect("write bindings");
}
```

```rust
// src/lib.rs
#![allow(non_upper_case_globals, non_camel_case_types, non_snake_case)]
include!(concat!(env!("OUT_DIR"), "/bindings.rs"));
```

Bindgen output is `unsafe` by nature: it describes C, not Rust's rules. Wrap it
in a safe module with a narrow API and document the invariants each wrapper
upholds. `allowlist_*` keeps the generated surface small and the build fast;
without it, a large header can generate tens of thousands of items.

## C++ interop with cxx

`cxx` provides a checked bridge for the common case: C++ types with Rust
equivalents, `std::string`, `std::unique_ptr`, and shared structs. It generates
both sides of the boundary and enforces that the signatures match.

```rust
#[cxx::bridge]
mod ffi {
    struct Statistics {
        count: u64,
        mean: f64,
    }

    extern "Rust" {
        fn summarize(values: &[f64]) -> Statistics;
    }

    unsafe extern "C++" {
        include!("demo/include/engine.h");
        fn engine_run(config: &str) -> bool;
    }
}

fn summarize(values: &[f64]) -> ffi::Statistics {
    let count = values.len() as u64;
    let mean = if values.is_empty() {
        0.0
    } else {
        values.iter().sum::<f64>() / count as f64
    };
    ffi::Statistics { count, mean }
}
```

```toml
[build-dependencies]
cxx-build = "1"

[dependencies]
cxx = "1"
```

```rust
// build.rs
fn main() {
    cxx_build::bridge("src/lib.rs")
        .file("src/engine.cc")
        .include("include")
        .std("c++17")
        .compile("demo");
    println!("cargo:rerun-if-changed=src/engine.cc");
    println!("cargo:rerun-if-changed=include/engine.h");
}
```

`cxx` is the right tool when the C++ API is small, stable and expressible in
the supported type set. It is the wrong tool when the API is template-heavy or
exposes C++ ownership models that do not map cleanly. For those, write a thin
C ABI wrapper in C++ (a "shim") and bind that with bindgen or plain `extern
"C"`. The shim is more code, but the boundary becomes inspectable.

Qt applications can use `cxx-qt` to expose Rust to QML/Qt objects; see
`references/languages/rust/rust-gui.md`.

## Python and Node extensions

PyO3 builds native Python modules. The GIL means Python calls into Rust hold the
GIL unless explicitly released; release it around long computations.

```rust
use pyo3::prelude::*;

#[pyfunction]
fn fib(n: u64) -> u64 {
    let (mut a, mut b) = (0u64, 1u64);
    for _ in 0..n {
        let next = a + b;
        a = b;
        b = next;
    }
    a
}

#[pymodule]
fn fastlib(m: &Bound<'_, PyModule>) -> PyResult<()> {
    m.add_function(wrap_pyfunction!(fib, m)?)?;
    Ok(())
}
```

```bash
cargo add pyo3 --features extension-module
maturin develop --release      # install into the active virtualenv
maturin build --release        # produce a wheel
```

Set `crate-type = ["cdylib"]` under `[lib]`. Pin the PyO3 release that matches
the Python versions you support: PyO3's API changes between minor releases, and
the wheel ABI tag depends on the interpreter. `cargo add pyo3` followed by a
compile is the check. Do not hand-copy the `.so` into site-packages; the
platform and Python ABI tags matter. Use `abi3` when one wheel must span Python
versions, and accept the reduced API surface.

For Node, `napi-rs` generates the addon and the TypeScript declarations:

```rust
#[napi]
pub fn add(a: i32, b: i32) -> i32 {
    a + b
}
```

```bash
npx @napi-rs/cli new
npx napi build --platform --release
```

Both ecosystems require attention to the host runtime's memory model: Python
objects are reference-counted by Python, Node objects by V8. Never store a raw
pointer to a GC-managed object without a rooted reference.

## Unsafe review, Miri and Loom

`unsafe` shifts the proof obligation to the programmer. The obligations are
specific and reviewable:

| Obligation | Typical violation |
| --- | --- |
| Pointer is valid and aligned | Casting an integer, using after free |
| Reference is dereferenceable and initialized | Reading uninitialized memory |
| Aliasing rules hold | Two `&mut` to the same data, or `&` while a `&mut` exists |
| Lifetime is respected | Returning a pointer to a dropped value |
| `Send`/`Sync` claims are true | Manual impl on a type containing `Rc` |
| No data race | Unsynchronised access from two threads |
| Unwind safety | Panic crossing an FFI boundary |

Write the safety argument as a `// SAFETY:` comment next to every `unsafe`
block. A reviewer who cannot follow the argument should reject the block. Keep
unsafe code in a small module with a safe public interface; do not scatter it
through the application.

Miri interprets Rust's mid-level IR and detects undefined behaviour that normal
tests miss: out-of-bounds, use-after-free, invalid aliasing, uninitialized reads
and some data races.

```bash
rustup +nightly component add miri
cargo +nightly miri test
MIRIFLAGS="-Zmiri-strict-provenance" cargo +nightly miri test
```

Miri does not support most FFI, inline assembly or platform syscalls, so it
validates the pure-Rust core, not the whole program. It is also much slower than
native execution; run it on the unit tests that exercise unsafe code.

Loom explores thread interleavings for concurrent data structures. It is
expensive and designed for small, focused models:

```rust
#[cfg(loom)]
#[test]
fn counter_is_linearizable() {
    loom::model(|| {
        let counter = std::sync::Arc::new(loom::sync::atomic::AtomicUsize::new(0));
        let handles: Vec<_> = (0..2)
            .map(|_| {
                let counter = counter.clone();
                loom::thread::spawn(move || {
                    counter.fetch_add(1, loom::sync::atomic::Ordering::SeqCst);
                })
            })
            .collect();
        for handle in handles {
            handle.join().unwrap();
        }
        assert_eq!(counter.load(loom::sync::atomic::Ordering::SeqCst), 2);
    });
}
```

Loom requires the code under test to use `loom` types behind a `cfg` alias; a
sizable investment, justified only for lock-free or custom synchronization code.

## Profiling and benchmarking

Measure the release build with symbols, on the workload that matters.

```bash
cargo build --release
perf record -g --call-graph dwarf ./target/release/my-service
perf report
cargo install flamegraph
cargo flamegraph --release -- ./target/release/my-service
```

On Windows use the Visual Studio profiler, Windows Performance Recorder/Analyzer
or `superluminal`; `perf` is Linux-specific. On macOS, Instruments or
`cargo instruments -t time`.

For memory, `heaptrack` (Linux) and DHAT (`dhat` crate) attribute allocations to
call stacks; `valgrind --tool=massif` gives a coarse heap profile. Allocation
count is often the real latency problem in Rust services, not CPU.

Benchmarks belong in `benches/` with Criterion:

```rust
use std::hint::black_box;

use criterion::{criterion_group, criterion_main, Criterion};

fn parse_benchmark(c: &mut Criterion) {
    let input = "key=value\nother=42\n";
    c.bench_function("parse config", |b| {
        b.iter(|| parse(black_box(input)))
    });
}

criterion_group!(benches, parse_benchmark);
criterion_main!(benches);
```

```bash
cargo bench --bench parse
```

Criterion reports confidence intervals and detects regressions against the
previous run. Do not quote a benchmark without the workload, the machine and
the build profile; a microbenchmark of an inlined function says little about
service latency. For instruction-count benchmarks that are more stable in CI,
`iai-callgrind` uses Valgrind's cache simulator and is less sensitive to noisy
neighbours, at the cost of Linux-only support.

## Fuzzing

`cargo-fuzz` drives libFuzzer against a function that accepts arbitrary bytes.
It generally needs a nightly toolchain because it relies on sanitizer flags.

```bash
cargo install cargo-fuzz
cargo fuzz init
cargo fuzz add parse_config
cargo fuzz run parse_config -- -max_total_time=60
```

```rust
// fuzz/fuzz_targets/parse_config.rs
#![no_main]
use libfuzzer_sys::fuzz_target;

fuzz_target!(|data: &[u8]| {
    if let Ok(text) = std::str::from_utf8(data) {
        let _ = my_crate::parse(text);
    }
});
```

A fuzz target should assert invariants, not just "does not crash": round-trip
equality, no panic on arbitrary input, output within documented bounds. Keep a
corpus of interesting inputs in `fuzz/corpus/` and run a bounded time budget in
CI. A crash produces an input file that becomes a regression test.

## Supply-chain auditing

```bash
cargo install cargo-audit cargo-deny
cargo audit
cargo deny check advisories bans licenses sources
```

`cargo-audit` checks the lockfile against the RustSec advisory database.
`cargo-deny` adds licence policy, duplicate-version policy and source
restrictions (for example, only crates.io). Both are only as good as the
lockfile: run them on the committed lockfile, and re-run on a schedule because
new advisories affect old dependencies.

`cargo vet` records human audits of dependency versions and enforces them in CI;
it is useful for organisations that must justify every dependency. For the
general dependency review method, see `references/engineering/security/quality-security.md`.

## Plugins and shared libraries

Rust has no stable ABI across compiler versions, so a plugin boundary must be
one of:

1. **C ABI** (`cdylib` plus a header): works across languages, requires manual
   ownership rules and version negotiation.
2. **A process boundary** (JSON-RPC, gRPC, stdio): isolates crashes and ABI
   differences at the cost of IPC.
3. **WebAssembly** (wasmtime, extism): sandboxed, language-agnostic, stable
   interface; the host controls capabilities.
4. **`abi_stable`**: emulates a stable Rust ABI for `dyn` traits; useful but a
   niche dependency with its own constraints.

```rust
use libloading::{Library, Symbol};

fn load_plugin(path: &std::path::Path) -> anyhow::Result<Library> {
    // SAFETY: loading arbitrary code executes its initializers. Only load
    // libraries from a trusted, integrity-checked location.
    let library = unsafe { Library::new(path)? };
    let init: Symbol<unsafe extern "C" fn() -> i32> =
        unsafe { library.get(b"plugin_init\0")? };
    let version = unsafe { init() };
    anyhow::ensure!(version == 1, "unsupported plugin ABI version {version}");
    Ok(library)
}
```

Loading a shared library is arbitrary code execution. Treat the plugin
directory as a trust boundary: signature or hash verification, no world-writable
paths, and a version check before calling anything else.

## Pitfalls

| Symptom | Cause | Fix |
| --- | --- | --- |
| Service latency spikes under load | Blocking call inside async | `spawn_blocking`, or a synchronous pool |
| Request hangs forever | No timeout on an I/O await | Wrap in `timeout`; propagate deadlines |
| Shutdown loses in-flight work | Tasks aborted by dropping `JoinSet` | Drain the set, or use a token and wait |
| `future is not Send` | Holding a non-`Send` guard across `.await` | Drop before await; use the async-aware primitive |
| Duplicate side effects after timeout | Request reached the server, client retried | Idempotency key, dedupe store |
| `SIGSEGV` in a Rust library called from C | Contract violation: null, lifetime, allocator | Document and validate every pointer; add a C test |
| Python process crashes with no traceback | Panic across FFI | `catch_unwind` or `panic = "abort"` plus error codes |
| Node addon fails to load | ABI or platform tag mismatch | Rebuild with the matching Node ABI; use prebuilds |
| Miri reports UB but tests pass | Undefined behaviour that happens to work | Fix the aliasing/provenance; add the test to Miri's suite |
| Plugin crashes on upgrade | Rust ABI changed | Use C ABI or WASM, and negotiate a version |

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | C dependencies via pkg-config; musl for static binaries; `perf` for async profiling. |
| Windows | MSVC or GNU target; C libraries need a matching ABI; `panic=abort` for FFI release builds. |
| Cross-compilation | `--target` plus a linker and sysroot; bindgen needs target headers; C++ interop needs a C++ toolchain. |
| Packaging | `cdylib`/`staticlib`, PyPI wheels via maturin, npm via napi-rs, system packages. |
| Security | Every `unsafe` block needs a safety comment; catch panics at FFI boundaries; audit dependencies. |
| Debugging | `tokio-console`, `tracing`, `perf`/flamegraph, Miri for UB, Loom for concurrency. |

## Verification

```bash
cargo test --workspace --all-features
cargo +nightly miri test                    # unsafe core
cargo clippy --workspace --all-targets -- -D warnings
cargo audit                                 # advisories
cargo deny check                            # licences, bans, sources
cargo bench --bench parse                   # performance claim
cargo fuzz run parse_config -- -max_total_time=60
```

For an FFI library, build a small C or C++ consumer against the header and run
it under AddressSanitizer. A Rust test that calls the function directly does not
exercise the C ABI, the header, or the caller's allocator. For an async service,
verify shutdown under load: send requests, send `SIGTERM`, and confirm the
process exits after draining rather than dropping work.

The C-ABI example on this page was compiled and run with `rustc 1.100.0` under
edition 2024. The Tokio, cxx, PyO3, napi-rs, Loom and cargo-fuzz examples were
not compiled here: they need their crates and, for the interop ones, a C++ or
Python toolchain that this environment does not provide.

## Sources

- Tokio documentation: <https://docs.rs/tokio/latest/tokio/>
- Tokio tutorial: <https://tokio.rs/tokio/tutorial>
- `tracing` documentation: <https://docs.rs/tracing/latest/tracing/>
- The Rustonomicon: <https://doc.rust-lang.org/nomicon/>
- `cxx`: <https://github.com/dtolnay/cxx>
- PyO3 guide: <https://pyo3.rs/>
- napi-rs: <https://napi.rs/>
- Miri: <https://github.com/rust-lang/miri>
- cargo-fuzz: <https://github.com/rust-fuzz/cargo-fuzz>

## Related

- `references/languages/rust/rust.md` — toolchain, Cargo, ownership and release
  builds.
- `references/languages/cpp/cpp.md` — the C++ side of an interop boundary, including
  ABI and exception rules.
- `references/engineering/performance/performance.md` — measurement method and benchmark
  hygiene beyond a single microbenchmark.
- `references/engineering/security/quality-security.md` — dependency review, unsafe-code policy and
  supply-chain controls.
