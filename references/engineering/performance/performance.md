---
title: "Performance engineering: measure, explain, improve, prove"
topic: "engineering/performance/performance"
scope: "How to profile CPU, memory, GPU, I/O and startup time on Linux and Windows, and how to prove an optimisation worked"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://perf.wiki.kernel.org/
  - https://learn.microsoft.com/windows-hardware/test/wpt/
  - https://github.com/google/pprof
  - https://bheisler.github.io/criterion.rs/book/
related:
  - references/engineering/debugging/debugging.md
  - references/engineering/databases/databases.md
  - references/application-types/web/frontend.md
  - references/engineering/testing/testing.md
---

# Performance engineering

Performance work fails in two directions: optimising without measuring, and
measuring something that does not resemble the real workload. The discipline is
to define the workload, establish a baseline, find the dominant cost, change one
thing, and re-measure under the same conditions.

## When to use this page

- A user reports slowness, high memory, slow startup or battery drain.
- A change may regress latency, throughput or footprint.
- Choosing between algorithms, data layouts or concurrency models.
- Sizing a pool, cache, batch or instance.
- Making a performance claim in a report or release note.

For finding the cause of a crash or hang, see `quality/debugging.md`. For query
plans and indexes, see `data/databases.md`.

## Contents

1. Define the measurement
2. Establish a baseline
3. CPU profiling
4. Memory profiling
5. GPU and rendering
6. I/O, network and startup
7. Benchmarking honestly
8. Optimisation strategies
9. Platform procedures
10. Trade-offs and regressions
11. Failure modes
12. Verification

## 1. Define the measurement

Write down:

- **Workload**: input size, concurrency, data shape, cache state, device class.
- **Metric**: latency (p50/p95/p99), throughput, CPU time, peak RSS, allocations,
  bytes read/written, frames per second, startup to interactive.
- **Budget**: what number is acceptable, and for whom.
- **Environment**: CPU, RAM, disk, OS, runtime version, power profile, whether
  the machine is shared.

"Make it faster" is not a requirement. "p95 checkout latency under 300 ms at 200
requests per second on a 4-vCPU container" is.

Prefer percentiles. Averages hide the tail that users experience, and a single
slow dependency can dominate p99 while the mean looks healthy.

## 2. Establish a baseline

Before changing code:

1. Reproduce the slow behaviour with a repeatable script or load test.
2. Record the metric three to five times; note variance.
3. Capture a profile of the baseline.
4. Save the exact command and dataset.

```bash
hyperfine --warmup 3 --runs 10 './app --input fixtures/large.json'
```

```bash
k6 run --vus 50 --duration 60s load.js
```

If the baseline varies by more than a few percent, the environment is too noisy
for a small optimisation to be measurable. Fix the noise (CPU pinning, fewer
background processes, longer runs) or choose a larger effect to pursue.

## 3. CPU profiling

Look for where time is spent, not where you suspect it is.

**Linux: perf**

```bash
perf record -F 999 -g -- ./app --input fixtures/large.json
perf report --stdio --sort comm,dso,symbol | head -40
perf stat -d -- ./app --input fixtures/large.json
```

Generate a flame graph:

```bash
perf script | stackcollapse-perf.pl | flamegraph.pl > flame.svg
```

**Off-CPU / blocking**: `perf record -e sched:sched_switch -g` or `bpftrace`
to see where threads wait. High CPU is only one kind of slow.

**Other tools**

| Platform | Tool | Use |
| --- | --- | --- |
| Linux | `perf`, `hotspot`, `bpftrace` | Sampling, off-CPU, syscalls |
| Linux | `valgrind --tool=callgrind` | Instruction-level counts (slow) |
| Windows | WPA/WPR, PerfView, ETW | Sampling, CPU stacks, waits |
| Windows | Visual Studio Profiler | CPU, memory, concurrency |
| macOS | Instruments (Time Profiler) | Sampling |
| JVM | JFR, async-profiler | Allocation and CPU |
| .NET | `dotnet-trace`, `dotnet-counters` | CPU, GC, exceptions |
| Python | `py-spy`, cProfile | Sampling and deterministic |
| Go | `pprof` | CPU, heap, goroutine, block |
| Rust | `perf`, `cargo-flamegraph`, DHAT | CPU and allocation |

Reading a profile:

- Inclusive time includes callees; exclusive time is the function itself.
- A wide box is not automatically the fix: it may be I/O wait or a necessary
  computation.
- Look for repeated small costs (allocations, formatting, locks) and one large
  cost (an O(n²) loop, a full scan).
- A profile of a debug build is misleading. Profile release/optimised builds
  with symbols.

## 4. Memory profiling

Questions: peak RSS, steady-state growth, allocation rate, leak, fragmentation,
GC pressure.

```bash
# Linux: heap summary and leak check
valgrind --leak-check=full --show-leak-kinds=all ./app
heaptrack ./app            # allocation sites and peaks
massif-visualizer massif.out.*

# Live process
pmap -x <pid>
smem -p -P <name>
grep -E 'VmRSS|VmHWM' /proc/<pid>/status
```

```powershell
# Windows
Get-Process <name> | Select-Object WorkingSet64, PrivateMemorySize64
# VMMap / PerfView / dotMemory for managed heaps
```

Rules:

- Distinguish a leak from a cache that is allowed to grow. Bound caches.
- Measure after warm-up; JIT and lazy loading inflate early numbers.
- Allocation rate matters even without a leak: GC pauses and fragmentation.
- For managed runtimes, look at gen0/gen1/gen2 sizes and promotion rate.
- A memory limit (cgroup, container, mobile jetsam) turns growth into a crash;
  test near the limit.

## 5. GPU and rendering

- **Frame time** is the metric; FPS is its inverse and hides spikes. Measure
  p95/p99 frame time and missed vsync deadlines.
- Use the platform's profiler: RenderDoc (graphics debugging), Nsight
  Graphics/Compute, PIX (DirectX), Xcode GPU Frame Capture, Tracy for CPU/GPU
  timeline correlation.
- Common causes: overdraw, excessive draw calls, shader complexity, texture
  bandwidth, synchronization stalls, uploading data every frame.
- Batching and instancing reduce draw calls; texture atlases reduce binds;
  compute shaders move work off the raster path.
- On Linux, check the actual renderer (`glxinfo -B`, `vulkaninfo`) and whether
  the app is on a software fallback (llvmpipe) in a VM or remote session.

## 6. I/O, network and startup

I/O:

```bash
iostat -xz 1
iotop -o
strace -c -f ./app            # syscall counts and time
```

- Sequential vs random access, block size, fsync frequency, page cache.
- Batch writes; avoid per-record fsync; use transactions.
- Measure cold cache as well as warm.

Network:

- Latency vs bandwidth: most request/response systems are latency-bound.
- Count round trips before optimising payload size.
- Connection reuse, DNS, TLS handshake, HTTP/2/3 multiplexing.
- Use `curl -w` phase timings and server-side tracing.

Startup:

```bash
hyperfine --warmup 1 './app --version'
systemd-analyze blame        # boot, not app
strace -tt -f ./app 2>&1 | head -100
```

- Lazy-load non-critical work; defer plugins and telemetry.
- Avoid synchronous network calls during startup.
- Package format affects startup: interpreted runtimes, JIT warm-up, dynamic
  linking, antivirus scanning on Windows.
- Measure to first interactive frame/window, not to process spawn.

## 7. Benchmarking honestly

- **Warm up** JITs, caches and connection pools.
- **Prevent dead-code elimination**: consume results; use `std::hint::black_box`
  in Rust, `JMH` blackholes in Java, `Benchmark` in Go.
- **Run enough iterations** and report variance, not one number.
- **Pin the environment**: same machine, same power profile, no concurrent
  builds, fixed CPU governor where relevant.
- **Compare like with like**: same compiler flags, same dataset, same
  concurrency.
- **Measure the tail**, not only the mean.
- **Include the cost you added**: a cache that speeds reads but doubles memory
  is a trade, not a free win.

Tools: `hyperfine` (CLI), `criterion` (Rust), JMH (JVM), `pytest-benchmark`
(Python), `testing.B` (Go), `BenchmarkDotNet` (.NET), `k6`/`wrk` (HTTP),
`Tracy` (frame timeline).

## 8. Optimisation strategies

In rough order of payoff:

1. **Do less**: remove work, cache results, avoid redundant calls, reduce N+1
   queries, skip hidden UI updates.
2. **Choose a better algorithm/data structure**: complexity beats micro-tuning.
3. **Reduce allocations and copies**: reuse buffers, reserve capacity, stream
   instead of materialising, use views/slices.
4. **Improve locality**: arrays of structs vs structs of arrays, cache-friendly
   iteration, columnar storage.
5. **Batch and amortise**: bulk inserts, vectorised operations, larger I/O.
6. **Parallelise**: threads, processes, async I/O, GPU — only after the serial
   bottleneck is understood.
7. **Move work off the critical path**: background jobs, precomputation,
   streaming, lazy loading.
8. **Tune the runtime**: GC, pool sizes, compiler flags, JIT thresholds.
9. **Upgrade the platform**: kernel, runtime, database version, hardware.

Do not start at step 8. Configuration tuning rarely fixes an algorithmic
problem, and it is hard to reason about.

## 9. Platform procedures

**Linux**

```bash
# CPU: sampling profile with call stacks
perf record -F 999 -g -- <command>

# Blocking and syscalls
strace -c -f <command>
bpftrace -e 'tracepoint:syscalls:sys_enter_read { @[comm] = count(); }'

# Memory
heaptrack <command>
valgrind --tool=massif <command>

# Scheduler / CPU frequency
cpupower frequency-info
taskset -c 0-3 <command>
```

**Windows**

```powershell
# ETW capture
wpr -start CPU -filemode
# ... run workload ...
wpr -stop trace.etl

# Analyze in WPA, or:
perfview collect
```

- Use Release builds with optimisations and symbols.
- Check Windows Defender exclusions for build/output directories on developer
  machines, but do not weaken production security for a benchmark.
- Measure both cold start (after reboot or cache clear) and warm start.

## 10. Trade-offs and regressions

Every optimisation has a cost: memory, complexity, latency elsewhere, battery,
maintainability, correctness risk.

- State the trade explicitly in the change and report.
- Keep the old path behind a flag only if it will be removed; otherwise it is
  untested code.
- Add a regression guard: a benchmark with a threshold, a performance test in
  CI, or a metric alert.
- Do not remove features, accessibility, visual quality or error handling to win
  a benchmark unless the user explicitly asked for that trade.
- Re-measure on the target hardware. A laptop win can be a server loss.

## 11. Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Optimisation shows no change | Wrong bottleneck; measured the wrong thing | Profile the actual workload |
| Fast locally, slow in production | Different data size, cold cache, noisy neighbour, debug build | Reproduce with production shape; profile there |
| Throughput rises, latency tail collapses | Queueing; unbounded concurrency | Bound concurrency and measure p99 |
| Memory grows after caching | Unbounded cache | Eviction policy and size limit |
| Benchmark varies wildly | Environment noise, too few runs | Pin CPU, longer runs, report variance |
| GC pauses dominate | Allocation rate or heap sizing | Reduce allocations, tune heap |
| Startup regressed | New synchronous work or dependency | Profile startup phases; defer |

## 12. Verification

Report a performance change with a table:

| Metric | Before | After | Change | Method |
| --- | --- | --- | --- | --- |
| p95 latency | 412 ms | 287 ms | -30% | k6, 50 VUs, 60 s, same host |
| Peak RSS | 1.8 GB | 1.1 GB | -39% | `/usr/bin/time -v`, 1M records |
| Startup | 840 ms | 310 ms | -63% | hyperfine, 20 runs, warm cache |

Include the command, workload, environment and variance. If the improvement is
within noise, say so. A number without a method is an anecdote.

## Sources

- perf wiki, https://perf.wiki.kernel.org/
- Windows Performance Toolkit, https://learn.microsoft.com/windows-hardware/test/wpt/
- Google pprof, https://github.com/google/pprof
- Criterion.rs book, https://bheisler.github.io/criterion.rs/book/

## Related

- `references/engineering/debugging/debugging.md` for diagnosing the cause.
- `references/engineering/databases/databases.md` for query and index optimisation.
- `references/application-types/web/frontend.md` for Core Web Vitals.
- `references/engineering/testing/testing.md` for regression tests.
