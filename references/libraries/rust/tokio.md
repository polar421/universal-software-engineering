---
title: "Tokio: runtime, tasks and cancellation boundaries"
topic: "libraries/rust/tokio"
scope: "How Tokio schedules tasks, moves blocking work, carries messages, cancels futures and shuts a service down without losing or duplicating work"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://tokio.rs/tokio/tutorial
  - https://docs.rs/tokio/latest/tokio/
  - https://docs.rs/tokio/latest/tokio/task/
  - https://docs.rs/tokio/latest/tokio/sync/
  - https://tokio.rs/tokio/topics/shutdown
  - https://tokio.rs/tokio/topics/testing
related:
  - references/languages/rust/rust-async-and-ffi.md
  - references/languages/rust/advanced-rust.md
  - references/engineering/performance/performance.md
---

# Tokio

Tokio is an asynchronous runtime for Rust. It provides an executor, an I/O driver, a timer, task spawning, synchronization primitives and a blocking thread pool. The runtime makes I/O concurrency practical; it does not make CPU work faster, make blocking calls safe, or make cancellation free. Those are design decisions at the boundaries where tasks wait.

## When to use this page

- Building a network service, worker or CLI with Tokio.
- Choosing between tasks, threads and blocking work.
- Selecting a channel for backpressure or shutdown.
- A request hangs, a task leaks or shutdown drops work.
- Writing deterministic async tests without sleeping.
- Read `references/languages/rust/rust-async-and-ffi.md` for futures, executors and FFI mechanics. This page owns the Tokio API and operational patterns.

## The model

```text
Runtime
  ├─ reactor: sockets, timers, wakeups
  ├─ executor: runnable tasks on worker threads
  └─ blocking pool: spawn_blocking jobs
       tasks -> futures -> poll -> Pending/Ready
```

A future is a state machine. The runtime polls it; when it returns `Pending`, it registers a waker and moves on. When the I/O or timer is ready, the waker makes the task runnable again. A task is a future spawned onto the runtime, usually with `tokio::spawn`. It must be `Send + 'static` because it may move between worker threads and outlive the current stack frame.

| Tool | Use it for | Cost or constraint |
| --- | --- | --- |
| `tokio::spawn` | Independent work that can run concurrently | Requires `Send + 'static`; panics are captured in `JoinHandle` |
| `spawn_blocking` | File I/O, CPU work, blocking libraries | Bounded pool; queueing under load |
| `mpsc` | Work queues and streams with backpressure | Bounded capacity must be chosen |
| `oneshot` | One response to one request | Single value; sender consumed |
| `broadcast` | Fan-out notifications | Slow receivers can lag and miss values |
| `watch` | Latest-value state | Intermediate values are intentionally dropped |
| `JoinSet` | Managing a group of tasks | Must still handle panics and cancellation |

The multi-thread runtime uses worker threads and work stealing. The current-thread runtime runs tasks on the calling thread and is useful for tests, small tools and runtimes that must not spawn threads. Do not start a runtime from inside an async context; nested runtimes usually indicate a library that should be runtime-agnostic.

## Working knowledge

### Project layout

```text
service/
  Cargo.toml
  src/
    main.rs
    lib.rs
    config.rs
    runtime.rs
    tasks/
  tests/
```

Keep runtime construction in `main.rs` and the testable service in `lib.rs`. A library should not start a runtime in a constructor; let the caller choose the execution context. Put long-running tasks in their own module so their cancellation and shutdown path is visible.

### Runtime setup

```rust
#[tokio::main]
async fn main() -> anyhow::Result<()> {
    let listener = tokio::net::TcpListener::bind("127.0.0.1:8080").await?;
    serve(listener).await
}
```

Use the macro for an application entry point. For tests, libraries and multiple runtimes, build a runtime explicitly with `Builder`. Keep one runtime per process unless there is a measured reason for isolation. A library should accept an executor or use runtime-agnostic primitives instead of silently creating a runtime.

### Tasks and blocking work

```rust
let handle = tokio::spawn(async move {
    process(job).await
});

match handle.await {
    Ok(result) => result,
    Err(error) if error.is_panic() => {
        // The task panicked; decide whether to restart or fail the unit.
        return Err(error.into());
    }
    Err(error) => return Err(error.into()),
}
```

A spawned task is detached in the sense that dropping its `JoinHandle` does not stop it. Dropping the handle only stops the ability to observe completion. If the task must be cancelled when its owner goes away, hold a cancellation token or abort the handle deliberately.

Use `spawn_blocking` for synchronous file operations, compression, CPU-heavy parsing and libraries that block. Do not use it for every small computation; the pool has a queue and thread overhead. Do not call blocking code directly on a worker thread. `block_in_place` can move the current task aside on a multi-thread runtime, but it is not a general escape hatch and does not work on a current-thread runtime.

### Channels and backpressure

```rust
let (tx, mut rx) = tokio::sync::mpsc::channel::<Job>(64);

tokio::spawn(async move {
    while let Some(job) = rx.recv().await {
        handle(job).await;
    }
});

tx.send(job).await?;
```

A bounded channel applies backpressure: when full, the sender waits. An unbounded channel never applies backpressure and can grow until memory is exhausted. Choose a bound from the workload and the acceptable queueing delay, then measure. `oneshot` is for a single reply. `broadcast` drops old values for a lagging receiver and returns a lag error; decide whether that is acceptable. `watch` keeps only the latest value, which is right for configuration or shutdown state and wrong for a work queue.

### Cancellation and timeouts

Dropping a future cancels it at its next await point only if the future is not doing synchronous work. Cancellation safety is a property of the future's state machine: a partially completed operation may have already changed external state. Database transactions, file writes and message acknowledgements need idempotency or explicit rollback.

```rust
let result = tokio::time::timeout(
    std::time::Duration::from_secs(5),
    client.fetch(),
).await;

match result {
    Ok(Ok(value)) => value,
    Ok(Err(error)) => return Err(error.into()),
    Err(_) => return Err(Timeout.into()),
}
```

`tokio::select!` polls multiple branches and cancels the losers when one completes. Do not assume all branches are cancellation-safe. A branch that sends a message and then awaits may have sent it before being cancelled. Use `JoinSet` or a cancellation token when a group of tasks must stop together.

### Graceful shutdown

A reliable shutdown sequence is:

1. Stop accepting new connections.
2. Signal cancellation to request tasks.
3. Stop claiming new jobs from the queue.
4. Wait for in-flight work up to a deadline.
5. Flush logs, metrics and durable state.
6. Abort only work that cannot finish, and record what was abandoned.

`tokio::signal::ctrl_c()` is a signal source, not a complete shutdown design. If the process receives a termination signal from a supervisor, handle that too. Closing a listener does not close accepted connections. A task that holds a transaction must be allowed to commit or roll back.

## Testing and debugging

- Use `#[tokio::test]` for async unit tests. Use a current-thread runtime unless the test specifically needs multi-thread scheduling.
- Control time with Tokio's paused clock instead of sleeping. The test-util feature is required for time control; verify the feature in the project's dependency configuration.
- Test cancellation explicitly: start an operation, drop the future, and assert the external state is what the contract requires.
- Test shutdown with an in-flight request and a full queue; assert completion, timeout and error behaviour.
- Use `JoinSet` in tests that spawn children so a panic is observed rather than lost.
- For a hang, collect a stack trace, inspect task dumps and look for a lock held across await, a full channel, a missing wakeup or a blocking call on the runtime.

### Tracing and task visibility

Instrument the boundary where work enters the system, not only the runtime. A span per request or job should carry an identifier, queue wait, execution time and outcome. `tracing` is the common facade; the subscriber decides where records go. Do not log payloads or secrets. Task count and blocking-pool saturation explain why a trace is slow; a trace alone does not.

## Security

- Bound every queue and connection pool. Unbounded concurrency is a denial-of-service path.
- Apply timeouts to outbound calls. A timeout without cancellation-safe cleanup can still leak work.
- Do not log tokens, authorization headers or message bodies. Instrument spans with identifiers, not secrets.
- Treat task panics as failures of the unit, not as harmless noise. A panicking task may leave shared state inconsistent.
- Do not use `spawn_blocking` for untrusted, unbounded work without a queue limit.
- Validate lengths before allocating buffers; a declared message size is not a trusted size.
- Shut down on supervisor signals and stop accepting work before exiting.

## Performance

Measure throughput, latency percentiles, queue depth, task count, blocking-pool saturation, allocation rate and CPU. A runtime with more worker threads does not fix a database bottleneck. A single hot lock can erase the benefit of many workers. Small messages through a channel are cheaper than spawning a task per item, but batching changes latency; measure both.

Avoid holding a `MutexGuard` across `.await`. Prefer message passing for ownership transfer, and use `Arc` for immutable shared data. Reuse buffers where safe. Do not assume a `spawn_blocking` job is free; its queue is finite and its threads are shared.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Service stops responding | Blocking call on a worker thread | Move it to `spawn_blocking` or a dedicated thread |
| Memory grows without bound | Unbounded channel or task spawn per request | Bound the queue; apply backpressure |
| Shutdown loses work | Listener closed and runtime exits immediately | Drain in-flight tasks with a deadline |
| Request hangs after timeout | Cancellation-unsafe operation or lost wakeup | Make the operation idempotent; inspect task state |
| `JoinHandle` never observed | Task panicked or was detached | Await handles; use `JoinSet`; log panics |
| Test passes locally, fails in CI | Real sleeps or scheduler assumptions | Pause time; avoid ordering assumptions |
| Broadcast receiver misses messages | Receiver lagged | Handle `Lagged`; use a queue if every value matters |

## Verification

This page is documentation-only. No Tokio application, benchmark or test was executed for this batch. When implementing it, run the project's tests and then exercise cancellation, queue saturation, blocking work and shutdown under a supervisor. Record the runtime flavour, worker count and observed queue depth. A test that only awaits a happy-path future does not prove cancellation safety.

## Sources

- Tokio tutorial: <https://tokio.rs/tokio/tutorial>
- Tokio crate documentation: <https://docs.rs/tokio/latest/tokio/>
- Task spawning and `JoinHandle`: <https://docs.rs/tokio/latest/tokio/task/>
- Synchronization primitives: <https://docs.rs/tokio/latest/tokio/sync/>
- Graceful shutdown: <https://tokio.rs/tokio/topics/shutdown>
- Testing async code: <https://tokio.rs/tokio/topics/testing>

All source URLs returned HTTP 200 when checked on 2026-12-13. Tokio feature flags and APIs are version-sensitive; resolve them from `Cargo.lock` and the crate documentation for that version.

## Related

- `references/languages/rust/rust-async-and-ffi.md` — futures, executors, FFI and profiling context.
- `references/languages/rust/advanced-rust.md` — ownership, atomics, unsafe and production Rust.
- `references/engineering/performance/performance.md` — measurement method and honest performance claims.
