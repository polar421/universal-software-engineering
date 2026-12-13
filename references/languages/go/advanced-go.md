---
title: "Advanced Go: scheduler, memory and production services"
topic: "languages/go/advanced-go"
scope: "Go runtime internals and production engineering: GMP scheduling, goroutine lifetime, channels, GC, interfaces, profiling, network services and cross-compilation"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://go.dev/doc/
  - https://go.dev/src/runtime/proc.go
  - https://go.dev/doc/gc-guide
  - https://pkg.go.dev/net/http
  - https://go.dev/blog/pprof
  - https://go.dev/ref/mem
related:
  - references/engineering/advanced/index.md
  - references/languages/rust/advanced-rust.md
  - references/engineering/networking/advanced-networking.md
  - references/languages/go/go.md
  - references/engineering/performance/performance.md
---

# Advanced Go

Go hides its runtime behind a small language, which makes it easy to write a
service and hard to explain why that service stalls, leaks goroutines or grows
without bound. This page covers the mechanisms that decide production
behaviour: scheduling, collector pacing, channel and context discipline, and
the measurements that turn a guess into a diagnosis.

**Coverage level 4 (specialist mastery).** It assumes the Phase 3 page's
toolchain and module material. Read `references/languages/go/go.md` first for
installation, layout and syntax; read this page when the service builds and the
question is load, latency, memory or shutdown.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The runtime model](#the-runtime-model)
- [Goroutine lifetime and cancellation](#goroutine-lifetime-and-cancellation)
- [Channels, select and backpressure](#channels-select-and-backpressure)
- [Memory and the collector](#memory-and-the-collector)
- [Interfaces and generics](#interfaces-and-generics)
- [Network services and lifecycle](#network-services-and-lifecycle)
- [Profiling and observability](#profiling-and-observability)
- [Cross-compilation and cgo](#cross-compilation-and-cgo)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Goroutine count or RSS grows and a restart only masks the problem.
- Requests queue behind a lock, a channel or a blocked syscall and you need to
  know which one.
- You are choosing buffer sizes, worker counts or `GOMAXPROCS` and want a
  measured answer.
- Graceful shutdown or connection draining is incomplete.
- You need to decide whether cgo, a native library or a separate service is the
  right boundary.

## The runtime model

Execution is organised around three structures:

| Structure | Meaning | Consequence |
| --- | --- | --- |
| **G** | Goroutine: stack, instruction pointer, state, scheduling metadata | Cheap to create, but every live G retains its stack |
| **M** | OS thread executing Go code or blocked in a syscall | Expensive and OS-bounded; cgo and blocking syscalls consume threads |
| **P** | Processor context: local run queue, allocation cache, scheduler state | `GOMAXPROCS` sets the number of Ps; only a P runs Go code |

```text
             global run queue
            ┌───────────────┐
            │ G G G G ...   │
            └──────┬────────┘
                   │ work stealing
     ┌─────────────┼─────────────┐
     ▼             ▼             ▼
 ┌───────┐     ┌───────┐     ┌───────┐
 │ P0    │     │ P1    │     │ P2    │
 │ G G G │     │ G G   │     │ G     │
 └───┬───┘     └───┬───┘     └───┬───┘
     ▼             ▼             ▼
    M0            M1            M2   ──► OS scheduler
```

- An idle P steals roughly half of another P's local queue. A CPU-bound fan-out
  spreads across cores without a central dispatcher.
- `GOMAXPROCS` is not "number of threads". It bounds Ps executing Go code at
  once; a program can have many more Ms blocked in syscalls or cgo.
- A goroutine entering a blocking syscall hands its P to another M. Network I/O
  is non-blocking underneath: the netpoller parks the goroutine and wakes it on
  readiness, so thousands of connections do not need thousands of threads.
- `sysmon` runs without a P, retakes Ps from long syscalls and triggers GC at
  the heap goal. Asynchronous preemption prevents a tight loop from starving
  the scheduler, but the loop still consumes a P.

Verify the host rather than assuming defaults:

```bash
go version
GODEBUG=schedtrace=1000 ./service   # one line per second; diagnostic, not stable
GODEBUG=gctrace=1 ./service
```

## Goroutine lifetime and cancellation

A goroutine that cannot be stopped is a leak with a stack. Four rules keep
lifetimes finite:

1. Every goroutine that can block observes cancellation.
2. The function that starts a goroutine knows when it exits.
3. `context.Context` carries cancellation, deadlines and request-scoped values
   across API boundaries — not required dependencies.
4. Do not pass a request context into long-lived background work unless that
   work should die with the request.

```go
func StartWorker(parent context.Context, timeout time.Duration) (stop func()) {
    ctx, cancel := context.WithTimeout(parent, timeout)
    done := make(chan struct{})

    go func() {
        defer close(done)
        for {
            select {
            case <-ctx.Done():
                return
            case <-tick():
                // one unit of work
            }
        }
    }()

    return func() {
        cancel()
        <-done // turn "asked to stop" into "has stopped"
    }
}
```

| Call | Use |
| --- | --- |
| `context.WithCancel` | Explicit shutdown signal |
| `context.WithTimeout` / `WithDeadline` | Bound an operation and its retries |
| `context.WithValue` | Trace ID, tenant, request metadata only |
| `context.WithoutCancel` | Detach cleanup/audit work while keeping values |
| `context.AfterFunc` | Cleanup when a context ends, without a goroutine per registration |
| `signal.NotifyContext` | Turn SIGINT/SIGTERM into cancellation |

For a fixed task set, `sync.WaitGroup.Go` (Go 1.25+) is the smallest correct
pattern:

```go
var wg sync.WaitGroup
for _, shard := range shards {
    wg.Go(func() { process(ctx, shard) }) // must return when ctx ends
}
wg.Wait()
```

It does not propagate errors; when tasks can fail, use `errgroup.Group` with
`g.SetLimit` (`golang.org/x/sync/errgroup`, a dependency decision).

Leaks usually come from a send or receive nobody services, a `select` without a
`ctx.Done()` arm, a per-request worker outliving the request, an unstopped
ticker, an HTTP client without a timeout, or a `WaitGroup` whose task returned
early without `Done`. Find them with a goroutine profile rather than by
inspection:

```go
pprof.Lookup("goroutine").WriteTo(os.Stderr, 1) // all goroutines with stacks
```

In a test, assert a bounded goroutine delta after the operation, not an exact
count.

## Channels, select and backpressure

| Operation | Unbuffered | Buffered (n) | Closed |
| --- | --- | --- | --- |
| Send | Blocks until a receiver is ready | Blocks when full | Panics |
| Receive | Blocks until a sender is ready | Blocks when empty | Returns zero value, `ok=false` |
| `close` | Wakes receivers | Wakes receivers after drain | Panics on second close |
| Send on `nil` | Blocks forever | Blocks forever | — |

Only the sender closes a channel; closing is a broadcast ("no more values"),
not cancellation of a receiver. With several producers, coordinate and close
once from the owner.

`select` chooses uniformly at random among ready cases and has no priority. If
one case must win, use a non-blocking check first:

```go
select {
case <-ctx.Done():
    return ctx.Err()
default:
}

select {
case <-ctx.Done():
    return ctx.Err()
case job := <-jobs:
    handle(job)
}
```

An unbounded queue converts a throughput problem into a memory problem. Choose a
bound and a policy:

| Policy | Behaviour | Use when |
| --- | --- | --- |
| Block producer | Natural backpressure; latency rises | The caller can wait and has a deadline |
| Reject | Fast failure; caller retries or sheds | Request paths with an SLO |
| Drop oldest | Keeps newest data | Telemetry, live views |
| Drop newest | Preserves accepted ordering | Some ingest pipelines |
| Coalesce | Replaces pending work with the latest | UI updates, config refreshes |

```go
func (q *Queue) Enqueue(ctx context.Context, job Job) error {
    select {
    case q.ch <- job:
        return nil
    case <-ctx.Done():
        return ctx.Err() // never block a producer forever
    }
}
```

Size the pool by the bottleneck (CPU, database connections, remote rate limit),
not by incoming requests. Two hundred workers against twenty database
connections move the queue into the database and worsen latency.
Bound outbound work with `semaphore.Weighted` or a token channel; give retries a
total budget, jitter, an idempotency check and the caller's context as deadline.

## Memory and the collector

Go's collector is concurrent tri-colour mark-sweep with a write barrier:

- Allocation rate, not just live heap, drives GC frequency. A service allocating
  hundreds of MB/s collects often even if it retains little.
- The pacer derives a heap goal from live heap and `GOGC`. `GOGC=off` removes
  the target, not the collector; the heap grows until `GOMEMLIMIT` or the OS
  intervenes.
- `GOMEMLIMIT` is soft. The runtime works harder to stay under it but cannot
  prevent an allocation larger than the live set. It is not a leak fix.
- Goroutine stacks start small and grow by copying; deep recursion multiplies
  cost across a fan-out.
- `sync.Pool` reduces churn but may be cleared at any GC. Never pool state that
  must survive, and never return an object while another goroutine references it.

```bash
go build -gcflags='-m=2' ./... 2>&1 | grep -E 'escapes to heap|moved to heap'
go test -run '^$' -bench . -benchmem -memprofile mem.out
go tool pprof -http=:0 mem.out
```

A value escapes when the compiler cannot prove its lifetime ends in the call:
it is returned through an interface, stored globally, captured by an
outliving closure, or its address reaches unanalysable code. Escapes are a cost
to confirm with a profile, not automatically a bug.

Tune in order: measure live heap and allocation rate under representative load;
record GC CPU fraction and tail latency; reduce allocations (reuse buffers,
preallocate, avoid `fmt` in hot paths, stream); only then adjust `GOGC` or
`GOMEMLIMIT` and re-measure the same workload. A CPU-for-memory trade is a
product decision, not a free win.

## Interfaces and generics

An interface value is a type descriptor (itab) plus a data pointer. It is nil
only when both words are nil, so a nil pointer stored in an interface is not a
nil interface:

```go
type Store interface{ Get(string) (string, bool) }

func describe(s Store) string {
    if s == nil {
        return "nil store"
    }
    return "non-nil interface"
}

var m *memoryStore // nil pointer
fmt.Println(describe(m)) // non-nil interface
```

Return an explicit nil interface, or make the zero value usable. Do not use an
interface-versus-nil check to detect a nil underlying pointer.

Dynamic dispatch is cheap against I/O but not free in a tight loop, and an
interface boundary can force boxing and defeat inlining. Profile before
replacing a clear interface with a type switch.

Generics are for containers and algorithms with identical operations across
types, not for behaviour that differs:

```go
type Number interface{ ~int | ~int64 | ~float64 }

func Sum[T Number](values []T) T {
    var total T
    for _, v := range values {
        total += v
    }
    return total
}
```

`~` admits defined types with a matching underlying type. Use the narrowest
constraint that provides the operations; `any` gives up what makes the generic
useful.

## Network services and lifecycle

`net/http` defaults are safe for a demo and dangerous on the public internet:

```go
srv := &http.Server{
    Addr:              ":8080",
    Handler:           mux,
    ReadHeaderTimeout: 5 * time.Second,  // Slowloris defence
    ReadTimeout:       30 * time.Second,
    WriteTimeout:      30 * time.Second,
    IdleTimeout:       120 * time.Second,
    MaxHeaderBytes:    1 << 20,
    BaseContext:       func(net.Listener) context.Context { return rootCtx },
}

go func() {
    if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
        log.Fatal(err)
    }
}()

<-shutdownSignal
ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
defer cancel()
if err := srv.Shutdown(ctx); err != nil {
    _ = srv.Close() // force-close after the drain budget
}
```

`Shutdown` stops accepting connections and waits for active requests. It does
not wait for hijacked WebSockets or background goroutines; register those with
`srv.RegisterOnShutdown` and keep the drain shorter than the orchestrator's
termination grace period.

Client defaults matter as much:

Set `http.Client.Timeout` for the whole call and a `Transport` with explicit
`MaxIdleConnsPerHost` (the default of 2 is often too low), `IdleConnTimeout`,
`ResponseHeaderTimeout` and `ForceAttemptHTTP2`. Always `defer resp.Body.Close()`
and drain small bodies with `io.Copy(io.Discard, resp.Body)`; a leaked body
removes a connection from the pool, and the symptom is a latency cliff, not a
file-descriptor error.

## Profiling and observability

| Question | Profile | Command |
| --- | --- | --- |
| Where is CPU going? | CPU | `go test -cpuprofile cpu.out`; `/debug/pprof/profile?seconds=30` |
| What is retained? | Heap `inuse_space` | `/debug/pprof/heap`; `go tool pprof -sample_index=inuse_space` |
| What allocates? | Heap `alloc_space` | `go tool pprof -sample_index=alloc_space` |
| Why are goroutines blocked? | Block | `runtime.SetBlockProfileRate`, `/debug/pprof/block` |
| Which mutex contends? | Mutex | `runtime.SetMutexProfileFraction`, `/debug/pprof/mutex` |
| What is the scheduler doing? | Execution trace | `go tool trace trace.out` |
| Is GC the problem? | GC trace | `GODEBUG=gctrace=1` |

`net/http/pprof` registers on `DefaultServeMux`. Mount it on a separate listener
bound to `127.0.0.1`; publishing it is an information leak and a denial-of-service
surface.

Benchmarks must state the workload and report allocations:

```bash
go test -run '^$' -bench 'BenchmarkParse' -benchmem -count 5 ./...
go test -bench . -benchtime=2s -cpu 1,2,4,8
```

Report `ns/op`, `B/op` and `allocs/op` with variance; keep the input size in
the benchmark name. A benchmark without a baseline is a number, not evidence.
For production, instrument health, per-request time and dependency failure with
OpenTelemetry-compatible metrics, logs and traces. See
`references/engineering/performance/advanced-performance.md`.

## Cross-compilation and cgo

```bash
CGO_ENABLED=0 GOOS=linux   GOARCH=amd64 go build -trimpath -ldflags='-s -w' -o app-linux ./cmd/app
CGO_ENABLED=0 GOOS=windows GOARCH=amd64 go build -trimpath -ldflags='-s -w' -o app.exe ./cmd/app
CGO_ENABLED=0 GOOS=darwin  GOARCH=arm64 go build -trimpath -ldflags='-s -w' -o app-macos ./cmd/app
```

`CGO_ENABLED=0` also selects the pure-Go DNS resolver and a file-based
`os/user`, and fails packages that require cgo. That is usually better for
containers, but test it. With cgo enabled, the target needs a matching C cross
toolchain and sysroot; Windows from Linux commonly uses
`x86_64-w64-mingw32-gcc` via `CC`/`CXX`. A cgo call occupies an M and is not
preemptible by the Go scheduler: bound long cgo calls and test callbacks into
Go from C explicitly.

`-trimpath` removes local paths from the binary; `-ldflags='-s -w'` strips
symbols and DWARF, making binaries smaller and core dumps less useful. Keep an
unstripped build for debugging.

## Failure modes

| Symptom | Likely cause | Diagnosis | Fix |
| --- | --- | --- | --- |
| Goroutines rise with requests | Worker outlives request | Goroutine profile, two snapshots | Tie lifetime to `ctx`, wait for exit, stop tickers |
| `all goroutines are asleep - deadlock!` | Every goroutine blocked | Read the dump; find a send with no receiver | Fix ownership/close; buffer or supervise |
| RSS grows, heap flat | Off-heap: cgo, mmap, stacks, pool retention | gctrace, `pmap`, heap vs RSS | Bound concurrency, release native memory |
| Periodic latency spikes | GC assist under allocation pressure | gctrace, CPU + heap profiles | Cut allocation; preallocate; tune with evidence |
| `context canceled` in background work | Request context reused for detached work | Trace context parentage | `context.WithoutCancel` or a service context |

## Verification

```bash
gofmt -l . && go vet ./...
go test -race -count=1 ./...
go test -run '^$' -bench . -benchmem -count 5 ./...
go build -trimpath -ldflags='-s -w' ./...
CGO_ENABLED=0 GOOS=windows GOARCH=amd64 go build ./cmd/app
GODEBUG=gctrace=1 ./service   # bounded run under representative load
```

`gofmt`/`vet` prove style and static correctness classes; `-race` covers only
exercised paths; benchmarks cover only the measured workload; a cross-build
proves compilation, not Windows execution. State the gap.

## Sources

- Go documentation and language reference: <https://go.dev/doc/>
- Runtime scheduler source, including its design comments: <https://go.dev/src/runtime/proc.go>
- GC guide: <https://go.dev/doc/gc-guide>
- `net/http`: <https://pkg.go.dev/net/http>
- Profiling: <https://go.dev/blog/pprof>
- Memory model: <https://go.dev/ref/mem>

## Related

- `references/languages/go/go.md` for toolchain, modules and project setup.
- `references/engineering/networking/advanced-networking.md` for protocol behaviour and resilience.
- `references/engineering/performance/advanced-performance.md` for measurement methodology.
- `references/engineering/debugging/debugging.md` for systematic defect investigation.
