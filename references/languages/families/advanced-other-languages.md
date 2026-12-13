---
title: "Advanced runtimes: Swift, Zig, Nim, Dart, Haskell, BEAM, PHP, Ruby and Julia"
topic: "languages/families/advanced-other-languages"
scope: "Production runtime models, concurrency, memory and deployment concerns for languages that have practical coverage but no Level 4 page of their own"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.swift.org/documentation/
  - https://ziglang.org/documentation/master/
  - https://nim-lang.org/docs/manual.html
  - https://dart.dev/guides
  - https://www.haskell.org/documentation/
  - https://www.erlang.org/docs
  - https://www.php.net/manual/en/
  - https://www.ruby-lang.org/en/documentation/
related:
  - references/engineering/advanced/index.md
  - references/application-types/mobile/advanced-mobile.md
  - references/engineering/performance/advanced-performance.md
  - references/engineering/debugging/advanced-debugging.md
  - references/languages/families/systems-niche.md
---

# Advanced runtimes

Nine languages below have enough production use to deserve more than a catalog
row, but not enough distinct application surface to justify nine Level 4 pages.
Each section covers the runtime model that explains production behaviour, the
concern that most often causes incidents, one verification command and one
characteristic failure. Toolchain installation, syntax and first-project setup
stay in the Phase 3 pages.

**Coverage level 3 (advanced engineering).** These are not specialist-mastery
treatments: compiler internals, code generation and upstream runtime hacking are
named where relevant but not taught here. Where a claim depends on a release,
the verification command is authoritative.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Comparison](#comparison)
- [Swift](#swift)
- [Zig](#zig)
- [Nim](#nim)
- [Dart and Flutter](#dart-and-flutter)
- [Haskell](#haskell)
- [Elixir and Erlang](#elixir-and-erlang)
- [PHP](#php)
- [Ruby](#ruby)
- [Julia](#julia)
- [Choosing between them](#choosing-between-them)
- [Cross-runtime production checks](#cross-runtime-production-checks)
- [Shared diagnosis workflow](#shared-diagnosis-workflow)
- [Runtime anti-patterns](#runtime-anti-patterns)
- [Host verification status](#host-verification-status)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A service or desktop app in one of these languages is in production and the
  question is memory, scheduling, throughput or deployment.
- You are choosing between two of them and need the runtime consequence, not the
  syntax comparison.
- An incident involves a runtime-specific mechanism: ARC cycles, BEAM
  mailboxes, the Ruby GVL, PHP-FPM pools, Julia type instability, Zig allocator
  lifetime, Dart isolate jank or Haskell thunks.
- You need the command that proves which runtime and version the build uses.

For language selection read `references/languages/catalog/language-catalog.md` and the
family pages. For Swift/Flutter application architecture read
`references/application-types/mobile/advanced-mobile.md`.

## Comparison

| Language | Runtime | Memory management | Concurrency primitive | Typical production concern |
| --- | --- | --- | --- | --- |
| Swift | Native, ARC | Deterministic reference counting; no tracing GC | `async`/`await`, actors, task groups | Actor reentrancy and retain cycles |
| Zig | Native, no runtime | Manual, explicit allocators | OS threads; `std.Thread` | Allocator lifetime and use-after-free |
| Nim | Native via C/C++/JS backend | ARC or ORC (deterministic RC + cycle collection) | OS threads, asyncdispatch/chronos | Cross-thread sharing of managed refs |
| Dart | Dart VM (JIT/AOT) + Flutter engine | Generational GC, isolates | Isolates with message passing | UI-isolate jank |
| Haskell | GHC RTS | Lazy, generational copying GC | Green threads, STM, `async` | Space leaks from retained thunks |
| Elixir/Erlang | BEAM | Per-process GC, copying | Preemptive processes, mailboxes | Unbounded mailboxes and blocking NIFs |
| PHP | PHP-FPM / CLI | Request-scoped refcounting; shared-nothing | Processes; Fibers; async extensions | FPM pool exhaustion and session locks |
| Ruby | MRI (or JRuby/TruffleRuby) | Mark-sweep GC, compaction | Threads with GVL; fibers; Ractors | GVL prevents CPU parallelism |
| Julia | Julia runtime + LLVM JIT | Tracing GC, allocation-heavy by default | Tasks, threads, distributed workers | Type instability and compile latency |

## Swift

**Runtime model.** Swift compiles to native code and manages class instances
with ARC: retain/release calls are inserted at compile time. There is no tracing
collector, so pauses are not GC pauses, but reference cycles leak unless broken
with `weak`/`unowned`. Value types (`struct`, `enum`) avoid most of this;
copy-on-write collections make copies cheap until mutation.

**Concurrency.** `async` functions suspend at `await`; actors serialize access
to their mutable state; task groups provide structured fan-out; `Sendable`
marks values safe to cross isolation domains. Actors are reentrant: while one
task awaits inside an actor method, another task can enter the same actor. That
is deliberate (it prevents deadlock) and is the source of most actor bugs.
Treat an actor method as a transaction only if it contains no suspension points.

```swift
actor Cache {
    private var values: [String: Data] = [:]

    func load(_ key: String, fetch: () async throws -> Data) async throws -> Data {
        if let hit = values[key] { return hit }
        let data = try await fetch()   // suspension: another task may enter here
        values[key] = data             // re-check assumptions after the await
        return data
    }
}
```

**Production concern.** Retain cycles in closures (`self` captured strongly by a
long-lived object), and actor reentrancy that overwrites newer state with an
older in-flight result. Use `[weak self]` where the closure outlives the object,
and re-read state after every `await` before writing.

**Verification.** `swift --version`, `swift build -c release`, `swift test`.
On Linux, verify Foundation and libdispatch availability explicitly; AppKit,
UIKit and most Apple frameworks do not exist there. Swift 5 established ABI
stability on Apple's platforms, but binary distribution on Linux and across
compiler versions has different constraints — check the toolchain you ship.

**Failure mode.** An actor method that awaits a slow call, then writes a result
computed before the await, silently discards a newer write. Reproduce with two
concurrent callers and a controllable delay; fix by versioning the state or
re-checking after the suspension.

## Zig

**Runtime model.** Zig has no hidden runtime, no GC and no operator overloading.
All allocation goes through an explicit `std.mem.Allocator`, which makes
ownership visible in every signature. `comptime` executes code at compile time
for generics, reflection and code generation; there is no separate macro
language. Safety is a build mode: `Debug` and `ReleaseSafe` keep bounds, overflow
and null checks; `ReleaseFast` removes them.

**Production concern.** Allocator lifetime. An arena freed at the end of a
request invalidates every slice allocated from it; a GPA used across threads
needs synchronization. Choose one allocator per lifetime (arena per request,
GPA for process-wide state) and pass it explicitly rather than reaching for a
global.

```zig
const std = @import("std");

pub fn sum(allocator: std.mem.Allocator, values: []const i64) !i64 {
    const copy = try allocator.dupe(i64, values);
    defer allocator.free(copy); // every allocation has a visible owner
    var total: i64 = 0;
    for (copy) |v| total += v;
    return total;
}
```

**Interop.** `export fn` with the C calling convention produces a C ABI symbol;
`zig cc` is a cross-compiler for C/C++ with bundled libc headers. That makes Zig
useful as a build tool even when the application is not written in it.

**Verification.** `zig version`, `zig build test`, `zig build -Doptimize=ReleaseSafe`,
`zig build -Dtarget=x86_64-windows-gnu`. Zig is pre-1.0: pin the compiler
version and expect standard-library API churn between releases.

**Failure mode.** Returning a slice into an arena that is freed by the caller's
`defer` produces a use-after-free that `ReleaseFast` may not detect. Run the
test suite under `ReleaseSafe`, or with the general-purpose allocator's safety
checks enabled, before trusting a memory change.

## Nim

**Runtime model.** Nim compiles to C, C++ or JavaScript. Memory management is
deterministic: ARC uses reference counting with move optimisation; ORC adds a
cycle collector. Nim 2.x uses ORC by default; ARC is appropriate when cycles are
impossible and the last few percent matter. `ref object` is heap-allocated and
managed; `object` is a value. Exceptions and `Result`-style error handling both
exist, and effects like `raises` can be tracked.

**Concurrency.** `--threads:on` enables OS threads with isolated heaps by
default; sharing GC-managed memory across threads requires explicit
`--mm:orc`-aware patterns and is a common source of bugs. `asyncdispatch` (or
the third-party `chronos`) provides event-loop concurrency, but blocking calls
inside it stall every task on that loop.

**Production concern.** Thread isolation and GC interaction. A `ref` created on
one thread and used on another without a copy or a channel transfer breaks the
ownership model. Prefer message passing (`Channel[T]`) or immutable shared data
over shared mutable refs.

**Verification.** `nim --version`, `nim c -r --mm:orc app.nim`,
`nimble test`. The host's Nim 2.4.2 compiled and ran an ORC reference-counted
example (`value=3`) during this build; threading was not exercised.

**Failure mode.** A cycle of `ref` objects without ORC leaks silently. If RSS
grows in a long-lived Nim service, switch the affected module to `--mm:orc` or
break the cycle with a weak reference, then measure again.

## Dart and Flutter

**Runtime model.** The Dart VM runs JIT in development and AOT-compiles release
builds. Memory is generational GC. Concurrency is isolate-based: isolates do not
share a mutable object graph; they exchange messages over ports, with some
transferable buffers to avoid copies. Each isolate has its own event loop.

**Flutter.** The framework renders through its own pipeline: the UI thread
builds and lays out widgets, the raster thread composites, and the platform
thread handles native input. Platform channels carry method and event messages
between Dart and Kotlin/Swift; they are asynchronous and should not carry large
payloads on the UI isolate.

**Production concern.** UI-isolate jank. JSON parsing, image decoding,
cryptography and large list transforms on the UI isolate drop frames. Move them
to `Isolate.run`/`compute`, stream instead of building one giant list, and
measure with the Flutter performance overlay and DevTools frame chart.

**Verification.** `dart --version`, `flutter doctor -v`, `flutter analyze`,
`flutter test`, `flutter build apk --release` (or `ipa`). Device/emulator
behaviour, platform channels and store signing are not proven by a desktop build.

**Failure mode.** A platform channel call awaited inside `build()` causes repeated
work and can deadlock layout. Platform calls belong in lifecycle callbacks or
controllers, never in the widget build path.

## Haskell

**Runtime model.** GHC compiles to native code and runs on a runtime with
generational copying GC and green threads. Evaluation is lazy by default:
expressions become thunks evaluated on demand. That enables composition but
retains unevaluated graphs, which is the classic space leak.

**Concurrency.** Green threads are cheap; `async`/`wait` structure fan-out; STM
gives composable atomic transactions (`atomically`, `TVar`, `retry`). The RTS
scheduler uses capabilities (`-N`), and parallel GC is configured separately.
FFI calls can be `safe` (releases the capability) or `unsafe` (blocks it).

**Production concern.** Space leaks. A lazy accumulator (`foldl`) builds a chain
of thunks; a `Map` holding unevaluated values retains more than the values
themselves. Use strict fields (`!`), `foldl'`, `BangPatterns`, and strict map
values. Profile with `-prof -fprof-auto` and the RTS statistics (`+RTS -s`,
`-hT` heap profiles); do not guess.

**Verification.** `ghc --version`, `cabal build all`, `cabal test`,
`cabal run app -- +RTS -N -s`. Check the reported residency and GC time; a
"fast" program with growing residency is a leak.

**Failure mode.** A long-lived server accumulates thunks in a cache and RSS
climbs while CPU stays flat. Force values at insertion (`!`/`evaluate`) and
re-measure residency under the same request mix.

## Elixir and Erlang

**Runtime model.** BEAM runs millions of lightweight processes, each with a
private heap and mailbox, scheduled preemptively across scheduler threads.
Garbage collection is per-process and copying, so a global heap pause does not
exist; a single process can still become a memory hog. Processes share nothing
except immutable terms and explicit ETS tables.

**Architecture.** OTP supervision trees encode failure policy: a supervisor
restarts children with a defined strategy and intensity. "Let it crash" works
because the process boundary and restart policy are explicit, not because
failures are ignored. Distribution uses Erlang distribution (epmd, cookies,
`Node.connect`); a netsplit is a real partition, so consensus-sensitive state
needs a library such as `:global`, `libcluster` plus a database, or an external
consensus system.

**Production concern.** Mailbox growth and blocking NIFs. An unbounded producer
into a GenServer mailbox converts load into memory; a long-running NIF occupies
a scheduler thread and can stall the VM. Use bounded queues, `handle_continue`
for work, dirty NIF schedulers or a port/OS process for long native work, and
monitor `:erlang.process_info(pid, :message_queue_len)`.

**Verification.** `elixir --version`, `mix test`, `mix release`,
`:observer.start()` in a development node, `:erlang.system_info(:schedulers_online)`.
Hot upgrades require careful application versioning; a release restart is the
safer default unless the upgrade path is rehearsed.

**Failure mode.** A GenServer that calls a slow external service synchronously
becomes a bottleneck and its mailbox grows without bound. Reproduce with a
latency injection, observe queue length, then move the call to a Task or a
bounded pool with a timeout.

## PHP

**Runtime model.** PHP is shared-nothing per request: the engine boots, compiles
(or loads from OPcache), executes, and tears down. PHP-FPM is a master process
with worker pools; each worker handles one request at a time. OPcache stores
compiled bytecode; the JIT (when enabled) optimises hot code but does not change
the request lifecycle.

**Production concern.** FPM pool sizing and session locking. Too few workers
queue requests; too many exhaust memory and database connections. `pm.max_children`
must be derived from measured per-worker RSS and available memory, not guessed.
File-based sessions lock per session ID, so concurrent requests from one user
serialize; use a session store that supports concurrent access or close the
session early with `session_write_close()`.

**Verification.** `php -v`, `php -i | grep -E 'opcache|memory_limit'`,
`php-fpm -t`, `composer audit`, `php -l file.php`. Check the FPM status endpoint
under load for `active processes`, `listen queue` and `max children reached`.

**Failure mode.** A slow third-party API consumes every FPM worker; the listen
queue fills and all endpoints, including health checks, time out. Fix with
per-call timeouts, a separate pool for slow work, circuit breaking and a queue
for non-interactive jobs.

## Ruby

**Runtime model.** MRI uses a mark-sweep GC with incremental marking and
compaction. The GVL allows only one thread to execute Ruby bytecode at a time;
threads still help with I/O because the GVL is released around blocking calls.
Fibers provide cooperative scheduling; Ractors provide isolated parallelism with
restrictions on shareable objects.

**Production concern.** CPU-bound work does not parallelise across threads on
MRI. Use processes (Puma workers, Sidekiq processes), native extensions that
release the GVL, or JRuby/TruffleRuby when true thread parallelism is required.
Measure GC time and major GC frequency before changing pool sizes.

**Verification.** `ruby -v`, `bundle exec rake test`, `GC.stat` in a console,
`bundle exec derailed exec perf:mem` (if the profiling gem is present). Check
`GC.stat[:major_gc_count]` and RSS under a realistic request mix.

**Failure mode.** A memory leak through retained references (class-level arrays,
memoised hashes keyed by unbounded input) grows the old generation and increases
major GC time. Reproduce with a soak test, take a heap dump, and bound the cache.

## Julia

**Runtime model.** Julia compiles specialised native code through LLVM on first
call (JIT), using multiple dispatch. The compiler is fast for dynamic work but
specialisation means the first call to a method can take far longer than later
ones. Memory is GC-managed; allocation is idiomatic but costly in hot loops.

**Production concern.** Type instability. A function whose return type cannot be
inferred boxes values and dispatches dynamically, producing allocations and
slowdowns. Check with `@code_warntype`, `@allocated`, and `@time` after a warm-up;
annotate fields and containers (`Vector{Float64}`, concrete struct fields), and
avoid `Any` in hot paths. Precompilation (`PrecompileTools`) and
PackageCompiler reduce startup latency but do not fix instability.

**Verification.** `julia --version`, `julia --project -e 'using Pkg; Pkg.test()'`,
`julia --project -e 'using BenchmarkTools; @benchmark ...'`, `@code_warntype`.
Measure the second call, not the first, and state the warm-up.

**Failure mode.** A pipeline that is fast in a notebook is slow in a service
because a `Dict{String,Any}` forces dynamic dispatch on every access. Replace
with a concrete struct or a typed `Dict`, verify with `@code_warntype`, then
benchmark before and after.

## Choosing between them

| Constraint | Reasonable choice | Avoid when |
| --- | --- | --- |
| Apple-native app with tight platform integration | Swift | You need the same UI on Linux/Windows |
| Small native binary, C interop, build-time metaprogramming | Zig (pin the compiler) | You need a mature package ecosystem and API stability |
| Native CLI/service with Python-like syntax and C backend | Nim | The team cannot absorb a smaller ecosystem |
| Mobile plus desktop from one UI codebase | Dart/Flutter | Deep native UI fidelity is the product |
| Correctness-heavy backend with strong types and STM | Haskell | Strict latency and a small team new to laziness |
| Fault-tolerant, soft-real-time messaging | Elixir/Erlang | CPU-bound numerical work dominates |
| Request-scoped web delivery with broad hosting | PHP | Long-lived in-process state is central |
| Rapid product development, mature web ecosystem | Ruby | CPU-bound parallel computation dominates |
| Numerical/scientific work needing speed and interactivity | Julia | Startup latency or a small binary is critical |

## Cross-runtime production checks

The same four questions apply before any of these runtimes goes to production,
regardless of language:

| Runtime | Deployable artifact | Graceful stop | Health signal | First metric |
| --- | --- | --- | --- | --- |
| Swift | Binary + Swift runtime/libs (or static) | Handle SIGTERM, finish in-flight tasks | Request/queue depth | Task latency, resident memory |
| Zig | Single native binary | Signal handler, close listeners | Process liveness | CPU, allocator high-water mark |
| Nim | Native binary + chosen GC | Signal handler, drain threads | Process liveness | RSS, GC time, thread count |
| Dart/Flutter | AOT app bundle / desktop bundle | Platform lifecycle callback | Frame timing, crash-free rate | Jank, startup time |
| Haskell | Binary + RTS options | `bracket` shutdown, close sockets | Process + RTS stats | GC time, residency |
| Elixir/Erlang | OTP release | Supervisor shutdown, `:init.stop` | VM liveness, process counts | Mailbox length, scheduler utilisation |
| PHP | Code + FPM pool config | FPM `graceful` reload | FPM status endpoint | Active workers, queue length |
| Ruby | Code + app server | Puma/Unicorn drain | App server stats | GC time, RSS, thread count |
| Julia | Project + sysimage/binary | Signal handler, drain tasks | Process liveness | Compile latency, allocations |

Two checks are routinely skipped and routinely cause outages. First, verify the
shutdown path under load: the process must stop accepting work, finish or
cancel in-flight work within the orchestrator's grace period, and exit non-zero
only on real failure. Second, verify the health signal is cheap and independent
of the dependency it reports on; a health check that queries a saturated
database turns a partial outage into a restart loop.

## Shared diagnosis workflow

When a runtime behaves badly, resist changing configuration first:

1. Record the exact version, backend and build mode (`--version`, `-V`, build
   flags). A behaviour that belongs to one compiler backend is not a language
   property.
2. Reproduce with a fixed input and one thread/worker. If the defect disappears,
   it is a concurrency or resource-limit problem, not an algorithmic one.
3. Capture steady-state CPU, RSS and runtime counters (GC time, mailbox depth,
   worker count, allocation rate) over a bounded window.
4. Compare against a baseline on the same machine with the same workload. A
   number without a baseline is not a regression.
5. Change one runtime knob or one allocation site, then repeat steps 2-4.
6. Exercise shutdown, restart and recovery before declaring the change good.
7. Record which platforms and toolchains were not executed.

This workflow is deliberately language-neutral because the failure categories
are: retained memory, blocked concurrency, excessive allocation, a saturated
pool, or an unverified deployment assumption.

## Runtime anti-patterns

- **Treating a GC as a leak fix.** A tracing collector reclaims unreachable
  memory; it cannot reclaim reachable caches, mailboxes or session maps.
- **Adding threads to a GVL/GIL-bound workload.** Measure CPU utilisation per
  thread first; processes or a native extension are usually the answer.
- **Using an event loop for CPU work.** A blocked loop stalls every task,
  including health checks and cancellation.
- **Sharing managed references across isolation boundaries.** BEAM, Dart
  isolates, Nim threads and Ractors all have rules; copying is cheaper than a
  corrupted heap.
- **Tuning pool sizes without per-worker memory.** `max_children` and thread
  counts are memory budgets, not enthusiasm settings.
- **Trusting a cross-build as a platform test.** Compilation proves the
  toolchain resolved symbols; it does not prove the runtime, filesystem,
  permissions or UI behave on the target.

## Host verification status

| Toolchain | Command | Status on this host |
| --- | --- | --- |
| Nim 2.4.2 | `nim c -r --mm:orc` | Executed: ORC example printed `value=3` |
| Swift | `swift --version` | Not installed; page is researched |
| Zig | `zig version` | Not installed; page is researched |
| Dart/Flutter | `dart --version`, `flutter --version` | Not installed; page is researched |
| GHC | `ghc --version` | Not installed; page is researched |
| Elixir/Erlang | `elixir --version` | Not installed; page is researched |
| PHP | `php --version` | Not installed; page is researched |
| Ruby | `ruby --version` | Not installed; page is researched |
| Julia | `julia --version` | Not installed; page is researched |

A researched section is not evidence that a runtime behaves as described on the
reader's machine. If a toolchain is absent, install it in an isolated
environment (container, version manager or `$HOME` toolchain directory), run
the command, and record the output; do not upgrade the system toolchain to
satisfy a documentation check. Run the verification command before relying on a version-
specific claim, and record the result in the project's own notes.

## Sources

- Swift documentation: <https://www.swift.org/documentation/>
- Zig language reference: <https://ziglang.org/documentation/master/>
- Nim manual: <https://nim-lang.org/docs/manual.html>
- Dart guides: <https://dart.dev/guides>
- Haskell documentation: <https://www.haskell.org/documentation/>
- Erlang/OTP documentation: <https://www.erlang.org/docs>
- PHP manual: <https://www.php.net/manual/en/>
- Ruby documentation: <https://www.ruby-lang.org/en/documentation/>

Julia's manual is the canonical source for type stability and precompilation:
<https://docs.julialang.org/en/v1/manual/>.

## Related

- `references/languages/families/systems-niche.md` for Zig and Nim toolchain setup.
- `references/languages/families/functional.md` for Haskell and BEAM language basics.
- `references/languages/families/php-ruby.md` for Composer, Bundler, Laravel and Rails.
- `references/application-types/mobile/advanced-mobile.md` for Swift/Flutter application architecture.
