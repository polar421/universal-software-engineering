---
title: "Performance engineering: measurement, bottlenecks and proof"
topic: "engineering/performance/advanced-performance"
scope: "How to measure, diagnose and improve CPU, memory, GPU, I/O, startup, battery and build performance without trading away correctness or quality"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://perf.wiki.kernel.org/index.php/Main_Page
  - https://www.brendangregg.com/systems-performance-2nd-edition-book.html
  - https://learn.microsoft.com/en-us/windows-hardware/test/wpt/
  - https://learn.microsoft.com/en-us/dotnet/core/diagnostics/
  - https://www.kernel.org/doc/html/latest/filesystems/io_uring.html
  - https://github.com/sharkdp/hyperfine
  - https://bheisler.github.io/criterion.rs/book/
  - https://openjdk.org/projects/jmh/
related:
  - references/engineering/performance/performance.md
  - references/engineering/debugging/advanced-debugging.md
  - references/engineering/deployment/advanced-build-release.md
  - references/application-types/games/advanced-graphics.md
---

# Performance engineering

Performance is a property of a workload on a machine, not a property of source
code. A change that halves one benchmark can double p99 latency for real users,
and an optimisation that looks obvious in a profile can move cost into a layer
the profile does not show. This page is the Level 4 procedure: define the
measurement, find the dominant cost, change one thing, and prove the effect
without losing correctness, visual quality or reliability.

It assumes the Phase 3 material on profiling tools and the language pages. What
it adds is the engineering discipline around those tools: cost models, triage,
platform-specific measurement, benchmark statistics and regression control.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Measurement discipline](#measurement-discipline)
- [The cost model](#the-cost-model)
- [Triage: symptom to first measurement](#triage-symptom-to-first-measurement)
- [CPU profiling](#cpu-profiling)
- [Memory profiling](#memory-profiling)
- [Stack and recursion](#stack-and-recursion)
- [Cache behaviour and data layout](#cache-behaviour-and-data-layout)
- [Startup and initialisation](#startup-and-initialisation)
- [Rendering performance](#rendering-performance)
- [Async runtimes and thread contention](#async-runtimes-and-thread-contention)
- [Network performance](#network-performance)
- [Disk and filesystem](#disk-and-filesystem)
- [Database performance](#database-performance)
- [Battery and thermal limits](#battery-and-thermal-limits)
- [Binary size](#binary-size)
- [Build performance](#build-performance)
- [Benchmark methodology](#benchmark-methodology)
- [Regression detection in CI](#regression-detection-in-ci)
- [Reporting a performance result](#reporting-a-performance-result)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A user reports slowness, memory growth, slow startup, fan noise or battery drain.
- A change is claimed to improve performance and the claim needs evidence.
- Choosing a data layout, pool size, cache policy, batch size or concurrency limit.
- Investigating a tail-latency problem that averages do not show.
- Deciding whether a regression is real before bisecting or reverting.
- Read `references/engineering/performance/performance.md` for the first-pass tool survey,
  `references/engineering/debugging/advanced-debugging.md` when the symptom is a hang, crash or
  correctness failure, and `references/application-types/games/advanced-graphics.md` for GPU internals.

## Measurement discipline

Every investigation starts with a written measurement, not a tool. If a field
below cannot be filled in, the result will not be comparable later.

```text
Claim:            p95 search latency below 150 ms at 200 rps
Workload:         1.2M documents, 8-term queries, 10% cache-cold
Environment:      Linux x86-64, 8 vCPU, 16 GiB, NVMe, kernel 7.x, commit abc123
Build:            release, LTO on, symbols retained, same flags both sides
Metric:           server-side duration p50/p95/p99; errors; CPU per request
Baseline:         3 runs x 60 s, 50 VUs, 30 s warm-up; p50 61, p95 208, p99 640 ms
Candidate:        same script and data, one change, same host and power profile
Decision rule:    p95 improves by >=10% and p99 does not regress beyond 5%
Artifacts:        profile, raw results, command lines, commit hashes
```

Three rules make the rest of the page usable:

1. **One variable at a time.** Change the algorithm, the layout or the pool size,
   not all three. If a change requires another to compile, measure the pair and
   say so.
2. **Compare distributions, not single runs.** At least three runs, ideally
   five, after warm-up. Record p50, p95, p99, max, error rate and throughput.
3. **Measure the real build.** Debug builds, sanitizer builds, JIT-cold runs and
   software-rendered GPUs are different systems. Say which produced a number.

If run-to-run p95 varies by 8%, a 3% improvement is not measurable on that host.
Reduce noise (pin CPUs, stop background work, use a dedicated runner) or pursue
a larger effect.

## The cost model

Most application performance reduces to a small set of relationships. Knowing
which one dominates prevents tool-driven fishing.

| Model | Statement | Consequence |
| --- | --- | --- |
| Little's law | `concurrency = throughput x latency` | At fixed latency, more throughput needs more in-flight work |
| Utilisation | response time grows as utilisation approaches 1 | A queue at 90% has far worse tails than at 50%; leave headroom |
| Amdahl | speed-up is limited by the serial fraction | Parallelising 90% of a task caps the gain well below 10x |
| Memory hierarchy | each level is roughly an order of magnitude slower | A pointer chase per element can cost more than the arithmetic |
| Roofline | `min(peak compute, bandwidth x arithmetic intensity)` | Memory-bound kernels do not improve by adding compute units |
| Queueing | wait grows with arrival variance, not only mean rate | Bursty traffic needs admission control, not just faster handlers |
| Coordination | shared mutable state serialises | More threads can reduce throughput once a lock or cache line contends |

Use the model to predict which resource should be saturated, then measure it. If
CPU is at 30%, memory bandwidth at 20% and p99 is high, the answer is probably
waiting (I/O, locks, a pool, a retry), not instruction count.

## Triage: symptom to first measurement

| Symptom | First measurement | Likely layer | Do not start with |
| --- | --- | --- | --- |
| Uniform slowness | `perf stat -d`, utilisation, p50/p95 | CPU or memory bandwidth | Rewriting the algorithm |
| Tail latency spike | p99 over time, queue depth, GC, retries | Queueing, GC, lock convoy, dependency | Mean latency |
| Memory grows over time | RSS/heap over hours, allocation rate | Leak, unbounded cache, fragmentation | Raising the heap limit |
| Slow startup | Trace to first interactive frame, `strace -c` | Static init, lazy loading, disk, antivirus | Micro-optimising requests |
| Frame drops | Frame-time distribution, CPU/GPU timeline | Overdraw, synchronisation, shader cost | Lowering resolution first |
| Battery drain | Power profile, wakeups, CPU residency | Polling, timers, background work, GPU | Removing features |
| Slow build | Per-target timing, dependency graph, cache hits | Serialisation, import fan-out, cold cache | Buying a larger machine |
| Slow query | Plan and buffers, rows examined, locks | Index, statistics, N+1 | Adding RAM |
| Throughput plateau | Utilisation per resource, concurrency sweep | Saturation, contention, pool size | Raising concurrency further |

## CPU profiling

Sampling profilers interrupt the program at a fixed rate and attribute the
instruction pointer to a call stack. Instrumentation counts every call, is more
precise and much slower; use it for call counts and phase attribution, not for
production-like timing.

```bash
# Linux: sample at ~1 kHz with call graphs, optimised build with symbols
perf record -F 999 -g -- ./app --input fixtures/large.json
perf report --stdio --sort comm,dso,symbol
perf stat -d -- ./app --input fixtures/large.json
```

`perf stat -d` reports cycles, instructions, IPC, cache references/misses and
stalled cycles where the hardware supports them. Low IPC with high cache misses
points at memory; high IPC with high instruction count points at work.

```bash
perf record -e cycles:u -g -- ./app           # user space only
perf record -e sched:sched_switch -g -- ./app # off-CPU stacks (may need privileges)
perf c2c record -- ./app && perf c2c report    # cache-line contention
perf lock record -- ./app && perf lock report  # lock contention where supported
perf sched record -- ./app && perf sched latency
```

Off-CPU time is often the larger number. A request spending 2 ms on CPU and 80 ms
waiting on a database is not improved by a faster parser. Sample both: on-CPU
stacks explain where time goes while running; off-CPU stacks explain why it is
not running.

Reading a profile:

- **Inclusive** time includes callees; **exclusive** time is the function body.
  A wide frame with thin self-time is a caller, not the culprit.
- **Inlining** merges frames and can make a small function look large, or hide
  it inside its caller. Change inlining only for investigation.
- **Missing symbols** mean stripped binaries or a different build. Retain debug
  info for profiling builds; split it for release.
- **Sampling bias** exists: short-lived functions may never be sampled. Call
  counts from instrumentation or tracing complement samples.

| Platform | Sampling | Timeline / trace | Managed runtime |
| --- | --- | --- | --- |
| Linux | `perf`, `hotspot`, `bpftrace` | `perf sched`, `perf trace`, Tracy | JFR, `dotnet-trace`, pprof, `py-spy` |
| Windows | WPA/WPR, PerfView, Visual Studio | ETW, GPUView, PIX | PerfView, `dotnet-trace`, JFR |
| macOS | Instruments Time Profiler | Instruments, `powermetrics` | JFR, `dotnet-trace` |

## Memory profiling

Memory problems are not only leaks. Peak RSS, allocation rate, fragmentation,
copy volume and GC promotion all change latency and capacity.

```bash
grep -E 'VmRSS|VmHWM|VmSize' /proc/<pid>/status
pmap -x <pid> | tail -5
heaptrack ./app
valgrind --tool=massif --massif-out-file=massif.out ./app
valgrind --tool=dhat --dhat-out-file=dhat.out ./app
valgrind --leak-check=full --show-leak-kinds=definite ./app
```

```bash
jcmd <pid> GC.heap_info
jcmd <pid> JFR.start duration=60s filename=recording.jfr
dotnet-counters monitor --process-id <pid> --counters System.Runtime
go tool pprof -http=:0 http://127.0.0.1:6060/debug/pprof/heap
```

| Observation | Meaning | Action |
| --- | --- | --- |
| RSS rises then plateaus | Warm caches, JIT, arenas | Bound the plateau; not a leak |
| RSS rises with requests | Retained objects, listener leak, unbounded cache | Find the retaining path; bound the cache |
| High allocation, stable live set | Churn and GC pressure | Reuse buffers, avoid intermediate copies |
| Fragmentation after long uptime | Mixed sizes, arena growth | Size classes, pooling, restart policy |
| Peak near cgroup/mobile limit | Capacity problem | Reduce peak or raise the limit deliberately |

`VmSize` includes reserved and shared mappings and is a poor proxy for cost. Use
RSS or the cgroup's `memory.current` for capacity, and runtime heap metrics for
internal pressure.

## Stack and recursion

Stack usage is a separate budget. A deep recursion or a large frame in a worker
thread can overflow under load even when total memory looks healthy.

```bash
ulimit -s                      # default stack limit, often 8 MiB on Linux
gcc -fstack-usage -c app.c     # .su files with per-function frame sizes
clang -Wframe-larger-than=4096 -c app.c
```

On Windows the default thread stack is recorded in the PE header; on Linux it is
a process or thread attribute. Reduce large frames or give the worker an explicit
stack size; do not simply raise the limit everywhere. Tail calls are not
guaranteed in C, C++ or Rust, so deep recursion must be bounded by design.

## Cache behaviour and data layout

A cache miss costs far more than an arithmetic instruction. When a profile shows
high stalled cycles and low IPC, inspect the access pattern before the code.

- **Locality**: iterate contiguous memory in storage order. A linked list or map
  traversal turns a linear scan into a pointer chase.
- **Layout**: array-of-structs is convenient; struct-of-arrays is faster when a
  loop uses a few fields. Choose by access pattern, not fashion.
- **False sharing**: two threads writing different fields on one cache line
  serialise it. Pad or separate hot per-thread state; verify with `perf c2c`.
- **Prefetch**: hardware prefetchers handle regular streams; software prefetch
  can help irregular predictable access and hurt when it evicts useful data.
- **Allocation locality**: many small objects spread across the heap. Arenas and
  pools improve locality and reduce metadata.

```c
/* Two hot counters on one line: every increment contends with the other core. */
struct counters { _Atomic uint64_t reads; _Atomic uint64_t writes; };

/* Separate cache lines; alignment is a platform property, verify it. */
struct padded_counter { _Atomic uint64_t value; char pad[64]; };
```

Measure with the workload that matters. A layout that improves one traversal by
3x can regress a different one by 20%.

## Startup and initialisation

Startup is a sequence of costs: process creation, dynamic loading, runtime init,
static constructors, configuration, network calls and first paint. Measure the
phase boundaries, not only the total.

```bash
hyperfine --warmup 1 --runs 10 './app --version'
strace -tt -f -e trace=openat,connect,read ./app 2>&1 | head -80
LD_DEBUG=statistics ./app 2>&1 | head -40
```

Techniques, in usual payoff order:

1. Remove synchronous network calls and credential lookups from the critical path.
2. Defer non-critical modules, plugins and telemetry until after first paint.
3. Reduce static initialisation and large global constructors.
4. Precompute or cache immutable data at build time.
5. Improve disk locality: fewer files, smaller bundles, no scan-hostile patterns.
6. For managed runtimes, consider ReadyToRun or AOT, but measure the trade
   against peak throughput and binary size.

Report "time to first interactive window" or "time to first successful request",
not "process spawned". A process that starts in 40 ms and shows a blank window
for two seconds has a two-second startup problem.

## Rendering performance

Frame time is the metric; FPS is its inverse and hides spikes. At 60 Hz a frame
has 16.7 ms; at 120 Hz, 8.3 ms. A p99 frame time above the budget means visible
stutter even when the average is comfortable.

- Measure CPU and GPU timelines together (Tracy, PIX, Nsight, Instruments,
  Chrome tracing). GPU-bound and CPU-bound frames need different fixes.
- Check presentation mode and vsync. An uncapped renderer can burn power and
  still tear; triple buffering adds latency.
- Reduce draw calls with batching/instancing, state changes and texture binds;
  avoid per-frame uploads and readbacks.
- Synchronisation stalls look like idle GPU and busy CPU. Inspect the timeline.
- Profile the actual renderer: a VM or remote session may be on llvmpipe.

Pipeline, shader and resource detail is in `references/application-types/games/advanced-graphics.md`.

## Async runtimes and thread contention

Async performance is dominated by scheduling and by work that accidentally
blocks the executor.

| Runtime | First measurement | Common cause |
| --- | --- | --- |
| Tokio | `tokio-console`, off-CPU `perf`, task latency | Blocking on a worker, lock across `.await`, unbounded spawn |
| Node.js | event-loop delay, `--cpu-prof` | Synchronous CPU work, unbounded promise concurrency, large parse |
| Python asyncio | loop debug mode, `py-spy`, task counts | Blocking I/O in a coroutine, CPU work on the loop |
| .NET | thread-pool counters, EventPipe | Sync-over-async, starvation, `Task.Run` in a request |
| JVM | JFR, async-profiler, pinning trace | Pinning, lock convoy, unbounded executor queue |
| Go | `pprof` block/mutex, goroutine dump | Unbuffered rendezvous, lock contention, goroutine leak |

Contention checklist:

1. Is the critical section doing I/O, allocation or logging? Move it out.
2. Is a lock held across an await or callback? Restructure ownership.
3. Are readers and writers balanced? Consider an RW lock or a copy-on-write
   snapshot before reaching for a mutex.
4. Is the pool sized to the bottleneck? More threads than cores adds context
   switching; fewer than in-flight blocking calls adds queueing.
5. Is work batched? Per-item locks and commits dominate at scale.

## Network performance

Most request/response systems are latency-bound before they are bandwidth-bound.
Count round trips before shrinking payloads.

```bash
curl -sS -o /dev/null -w 'dns=%{time_namelookup} connect=%{time_connect} tls=%{time_appconnect} ttfb=%{time_starttransfer} total=%{time_total}\n' https://api.github.com/
ss -ti
tcpdump -i any -c 200 -nn 'tcp port 443'
```

- Connection reuse avoids DNS, TCP and TLS setup. Verify pool limits and idle
  timeouts on both sides; a pool smaller than concurrency queues.
- HTTP/2 multiplexing removes per-request setup but introduces stream flow
  control and TCP-level head-of-line blocking; HTTP/3 moves that to QUIC.
- Timeouts and retries interact. Retries without jitter and a budget turn a
  transient slowdown into a retry storm.
- Measure server and client time separately. The gap is network, proxy, queueing
  or middleware.

Protocol selection and resilience patterns are in
`references/engineering/networking/advanced-networking.md`.

## Disk and filesystem

```bash
iostat -xz 1
pidstat -d 1
strace -c -f ./app
```

- Sequential I/O is cheaper than random I/O on spinning media and still matters
  on flash. Batch and sort writes where the format allows.
- `fsync` is a durability cost, not a throughput primitive. Group commits; never
  fsync per record in a loop.
- The page cache hides read cost until memory pressure evicts it. Measure cold
  and warm; cold-cache is the honest capacity number.
- Direct I/O and `io_uring` change the syscall and completion model, not the
  device's physical limits. Use them when syscall overhead or queue depth is the
  measured bottleneck, not by default.
- Check free space and inode exhaustion; a full disk produces latency spikes
  before it produces errors.

## Database performance

Start with the plan and the rows actually examined.

```sql
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT) SELECT ...;
```

```sql
-- SQLite
EXPLAIN QUERY PLAN SELECT ...;
```

| Symptom | Check | Frequent cause |
| --- | --- | --- |
| One query slow | Plan, buffers, rows examined | Missing/incorrect composite index, stale statistics |
| All queries slow under load | Sessions, lock waits, CPU/IO | Pool exhaustion, contention, undersized instance |
| Latency grows with table size | Index usage, scans | Unindexed filter or function on an indexed column |
| Periodic spikes | Checkpoints, autovacuum, backups | Maintenance competing with traffic |
| Replica reads stale | Replication lag | Read-after-write routed to a replica |

Measure the database's own time, not only the client's. Client p99 includes pool
wait, network and serialisation. Size the pool from measured concurrent demand
and the database's useful parallelism; a larger pool can reduce throughput.

## Battery and thermal limits

Battery and thermal behaviour are first-class on laptops, phones and fanless
devices. A benchmark that is fast for ten seconds can be slow for ten minutes
once the CPU throttles.

- Measure sustained performance over minutes, and record package temperature and
  frequency where available.
- Reduce wakeups: coalesce timers, avoid polling, use event-driven I/O and
  platform background APIs.
- Move work to the GPU only when it is more energy-efficient for that workload;
  a discrete GPU can cost more power than the CPU for short tasks.
- Test on battery and in the lowest power profile the product supports.

| Platform | Tool |
| --- | --- |
| Linux | `powertop`, `turbostat`, `perf stat -e power/energy-*` where supported |
| Windows | `powercfg /energy`, `powercfg /batteryreport`, WPA power profiles |
| macOS | `powermetrics` (requires privileges) |

## Binary size

Binary size affects download, startup, memory and attack surface. Treat it as a
budgeted metric when distribution matters.

```bash
size ./app
readelf -S ./app | sort -k6 -n | tail -15
nm --size-sort -S ./app | tail -20
cargo bloat --release --crates
bloaty ./app -d symbols
```

Usual levers: remove unused dependencies, disable default features, strip debug
symbols into a separate artifact, enable section garbage collection
(`-Wl,--gc-sections`, `-ffunction-sections -fdata-sections`), use LTO, hide
symbols (`-fvisibility=hidden`), avoid monomorphisation explosions, and choose a
smaller runtime or static linking deliberately. Each has a cost: stripping
removes diagnosability, LTO slows builds, and static linking changes the update
and CVE-response model.

## Build performance

Build time is developer throughput. Measure the critical path and cache hit rate
before adding hardware.

```bash
cargo build --timings
ninja -d stats
ccache -s
sccache --show-stats
bazel build --profile=profile.json //...
bazel analyze-profile profile.json
gradle build --profile
msbuild /bl:build.binlog
```

Common causes, in order: unnecessary recompilation from over-broad dependencies,
header/import fan-out, serialised link steps, missing or ineffective caching,
cold package caches, and tests running inside the build graph. Fix the dependency
graph before parallelising the wrong thing. Reproducibility and release artifacts
belong in `references/engineering/deployment/advanced-build-release.md`.

## Benchmark methodology

| Tool | Best for | Notes |
| --- | --- | --- |
| `hyperfine` | CLI wall-clock comparisons | Warm-up, runs, summary, outlier warnings |
| Criterion | Rust microbenchmarks | Statistical analysis and regression detection |
| JMH | JVM microbenchmarks | Correct warm-up, dead-code guards, forks |
| Google Benchmark | C++ microbenchmarks | Repetitions, counters, complexity estimates |
| `pytest-benchmark` | Python functions | Calibration, rounds, comparison |
| `wrk`/`wrk2` | HTTP throughput and latency | `wrk2` corrects for coordinated omission |
| k6 | Scripted load scenarios | Thresholds, stages, checks |

Rules that separate a benchmark from a number:

1. **Warm up** the JIT, caches, pools and page cache; discard warm-up samples.
2. **Report a distribution.** p50, p95, p99 and max, with the sample count.
3. **Control the environment.** Same host, flags, data, power profile; no
   concurrent builds or video calls.
4. **Avoid coordinated omission.** A closed-loop client waits for a response
   before sending the next request and under-samples slow periods. Use an
   open-loop or corrected tool for latency-under-load claims.
5. **Do not average percentiles.** Aggregate raw samples or use a hierarchical
   model; the mean of per-run p99 values is not the p99 of the whole run.
6. **Guard against dead-code elimination.** Consume results (checksum, sink,
   `black_box`) or the optimiser may delete the work being measured.
7. **State the effect and uncertainty.** A 12% gain with overlapping confidence
   intervals is not a 12% gain.

## Regression detection in CI

A performance gate needs a stable runner, a committed baseline and a decision
rule that tolerates noise.

```text
1. Run the same benchmark on a dedicated runner, not a shared CI pool.
2. Warm up, then collect N runs; store raw samples as an artifact.
3. Compare against the stored baseline with a robust statistic
   (median ratio, bootstrap interval, or Mann-Whitney U).
4. Fail only when the regression exceeds a relative threshold (e.g. 8%)
   and an absolute floor (e.g. 2 ms), sustained across runs.
5. Alert on variance growth as well as mean shift.
6. Version the baseline; update it deliberately in a reviewed commit.
```

Pin CPU affinity and frequency where possible, and record kernel, runtime,
governor and container limits with the result. A gate that fires randomly gets
disabled, which is worse than no gate.

## Reporting a performance result

Use this shape; every field is part of the claim.

```text
Result:      p95 improved from 208 ms to 141 ms (-32%) at 200 rps
Workload:    1.2M docs, 8-term queries, 10% cache-cold, 60 s per run
Environment: 8 vCPU / 16 GiB / NVMe, Linux 7.x, release build abc123, same host
Method:      5 runs after 30 s warm-up; p50/p95/p99 from a server histogram
Baseline:    p50 61, p95 208, p99 640 ms; 0.4% errors
Candidate:   p50 58, p95 141, p99 402 ms; 0.3% errors
Correctness: full test suite passes; result-set checksum unchanged
Trade-off:   +18 MiB RSS from the new index; cold start +40 ms
Limitations: single host, no multi-tenant noise, cache-cold share estimated
Artifacts:   raw JSON, profile, commit range, reproduce script
```

Do not say "2x faster" without naming the metric. A throughput doubling at the
cost of a p99 regression is not a win for an interactive product.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Improvement disappears in production | Benchmark measured a different workload or cache state | Rebuild it from production traces; measure cold and warm |
| p50 improves, p99 worsens | Work moved to a queue, lock or background thread | Compare full distributions; inspect depth and GC |
| Profile shows a huge function that is not hot | Inlining, missing symbols or sampling bias | Use inclusive/exclusive views and a symbolised release build |
| Memory "leak" that is a cache | Unbounded retention with a plateau | Bound the cache and measure steady state |
| Benchmark fast only on the first run | Cold cache/JIT effects | Separate warm-up from measurement and report both |
| Numbers vary wildly | Noisy host, thermal throttling, frequency scaling | Dedicated runner, longer runs, record temperature/governor |
| Optimisation breaks output subtly | Algorithm change without an oracle | Property tests, golden outputs, before/after checksum |
| Build faster but artifacts differ | Cache reuse or skipped steps | Compare hashes and clean-build time |
| Low GPU utilisation but slow frames | CPU-bound submission or sync stall | Inspect the combined timeline, not GPU utilisation |
| Battery test passes on AC | Unrepresentative power profile | Repeat on battery and in the lowest supported mode |

## Verification

A performance change is verified when all of the following hold:

1. The same workload, data and build configuration produced baseline and
   candidate results on the same host.
2. The metric is a distribution with a stated sample count, not one run or a
   bare average.
3. Correctness is unchanged: tests pass, outputs match a checksum or golden
   file, and no feature or visual quality was removed to win the number.
4. The improvement exceeds measured noise and the stated decision rule.
5. Resource trade-offs are recorded: memory, binary size, startup, power,
   complexity and build time.
6. Raw artifacts and exact commands are retained so another person can reproduce
   the result.

If any of these cannot be established, report the measurement as inconclusive
rather than claiming a speed-up. An unmeasured optimisation is a hypothesis with
a diff attached.

## Sources

- Linux `perf`: https://perf.wiki.kernel.org/index.php/Main_Page
- Brendan Gregg, *Systems Performance* (2nd edition):
  https://www.brendangregg.com/systems-performance-2nd-edition-book.html
- Windows Performance Toolkit:
  https://learn.microsoft.com/en-us/windows-hardware/test/wpt/
- .NET diagnostics: https://learn.microsoft.com/en-us/dotnet/core/diagnostics/
- Linux `io_uring`:
  https://www.kernel.org/doc/html/latest/filesystems/io_uring.html
- `hyperfine`: https://github.com/sharkdp/hyperfine
- Criterion.rs: https://bheisler.github.io/criterion.rs/book/
- OpenJDK JMH: https://openjdk.org/projects/jmh/

## Related

- `references/engineering/performance/performance.md` — first-pass tools and the
  measure-explain-improve-prove loop this page extends.
- `references/engineering/debugging/advanced-debugging.md` — when the symptom is a hang, crash, race
  or correctness failure rather than a latency or throughput budget.
- `references/engineering/deployment/advanced-build-release.md` — reproducible builds, artifacts and CI
  pipelines that carry performance gates.
- `references/application-types/games/advanced-graphics.md` — GPU pipeline, frame pacing and graphics
  profiling in depth.
