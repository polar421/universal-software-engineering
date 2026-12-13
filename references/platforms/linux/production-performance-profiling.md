---
title: "Linux performance engineering: profiling, debugging, leaks and honest benchmarks"
topic: "platforms/linux/production-performance-profiling"
scope: "Investigate CPU, memory, I/O, network, startup, contention and leaks with perf, GDB, sanitizers, Valgrind, heaptrack, strace, ltrace and bpftrace, and prove an optimization with reproducible before-and-after measurements"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://perf.wiki.kernel.org/
  - https://sourceware.org/gdb/documentation/
  - https://valgrind.org/docs/manual/manual.html
  - https://github.com/KDE/heaptrack
  - https://strace.io/
  - https://ltrace.org/
  - https://bpftrace.org/
  - https://clang.llvm.org/docs/AddressSanitizer.html
  - https://clang.llvm.org/docs/LeakSanitizer.html
  - https://www.brendangregg.com/linuxperf.html
related:
  - references/engineering/performance/performance.md
  - references/engineering/performance/advanced-performance.md
  - references/engineering/debugging/debugging.md
  - references/platforms/linux/linux-first-linux-debugging-profiling.md
  - labs/linux-perf-investigation/README.md
---

# Linux performance engineering

Performance work starts with a question that can be measured: “Why does this
request take 40 ms?”, “Why does startup allocate 200 MB?”, “Which lock is
contended?” It does not start with a language feature or a compiler flag. The
sequence is:

1. reproduce the workload;
2. measure a baseline with variance;
3. profile to find the dominant cost;
4. change one thing;
5. measure again with the same harness;
6. verify correctness and keep the evidence.

A speedup without a measured baseline is marketing. A benchmark without a
workload description is not reproducible. A profiler that samples the wrong
process or a debugger that changes timing can send you in the wrong direction.

## Contents

- [Workflow](#workflow)
- [perf](#perf)
- [GDB](#gdb)
- [Sanitizers](#sanitizers)
- [Valgrind and heaptrack](#valgrind-and-heaptrack)
- [strace, ltrace and bpftrace](#strace-ltrace-and-bpftrace)
- [CPU profiling](#cpu-profiling)
- [Memory profiling](#memory-profiling)
- [I/O and network](#io-and-network)
- [Startup time](#startup-time)
- [Thread contention](#thread-contention)
- [Benchmark methodology](#benchmark-methodology)
- [Failure modes](#failure-modes)
- [Validation](#validation)
- [Sources and related pages](#sources-and-related-pages)

## Workflow

1. Define the metric: wall time, CPU time, peak RSS, allocated bytes, I/O
   operations, syscalls, frames per second, startup latency, error rate.
2. Pin the environment: CPU model, frequency governor, kernel, compiler, build
   flags, container/host, background load, dataset.
3. Warm up the cache/JIT/page cache, then run multiple samples. Report median,
   spread and sample count, not one run.
4. Record a baseline artifact and checksum the output.
5. Profile with the least invasive tool that answers the question: `perf stat`
   for counters, `perf record` for hotspots, GDB for a specific path,
   sanitizers for memory errors, Valgrind/heaptrack for allocations, strace for
   syscalls, ltrace for library calls.
6. Optimize one dominant cost. Keep algorithm, data structure, I/O, allocation
   and concurrency changes separate.
7. Re-run the same correctness tests and benchmark. A faster wrong answer is
   not an optimization.
8. Record the speedup with its workload, host and limits. Revert changes that
   do not survive repeated measurement.

## perf

`perf stat` gives counters without modifying the binary:

```bash
perf stat -r 5 -e task-clock,cycles,instructions,cache-misses,branches,branch-misses \
  ./bench --case slow
```

`perf record` samples call stacks:

```bash
perf record -F 999 -g -- ./bench --case slow
perf report --stdio --sort=dso,symbol
```

`perf trace` can summarize syscalls if the kernel/permissions allow it. Access
depends on `perf_event_paranoid`, `CAP_PERFMON` and the container's seccomp
profile. A “permission denied” is not a performance result; record it and use a
userspace timer or sanitizer instead.

`perf stat` on a short process has high relative overhead and may report `0.00`
for counters. Use a workload long enough to measure, repeat it, and report
variance. CPU cycles are not wall time when the process sleeps or blocks.

## GDB

GDB answers “what is the call path/value at this point?”, not “where is the
program slow?” Use it to confirm a suspected code path, inspect a lock, or catch
a crash:

```bash
gdb -q ./bench \
  -ex 'break group_fast' \
  -ex 'run --case fast' \
  -ex 'bt 5' \
  -ex 'continue' \
  -ex 'quit'
```

Build with `-g` and without stripping. Optimized builds may inline or reorder
code; use `-O2 -g` for realistic behavior, and a separate `-O0` build only when
the optimized view is insufficient. A breakpoint hit proves the path executed;
it does not prove the path is a bottleneck.

## Sanitizers

AddressSanitizer catches out-of-bounds, use-after-free and some leaks:

```bash
cc -O1 -g -fsanitize=address -fno-omit-frame-pointer app.c -o app-asan
ASAN_OPTIONS=detect_leaks=1 ./app-asan --leak
```

LeakSanitizer reports allocations still reachable at exit. A “still reachable”
block in a global cache may be intentional; an unreachable block after a
request is a leak. Fix the ownership and rerun both the leak case and the normal
path. ASan changes memory layout and timing; do not use it for performance
numbers.

UndefinedBehaviorSanitizer (`-fsanitize=undefined`) and ThreadSanitizer
(`-fsanitize=thread`) cover different classes. TSan is useful for data races but
has high overhead and false positives around custom synchronization; confirm
findings with code review and stress.

## Valgrind and heaptrack

Valgrind's Memcheck is a dynamic binary instrumentation tool:

```bash
valgrind --leak-check=full --show-leak-kinds=all --error-exitcode=99 \
  ./app --leak
```

It is slow (often 10–50×) and changes timing, but gives detailed allocation
stacks. heaptrack records allocations with lower overhead and provides a GUI or
CLI summary:

```bash
heaptrack ./app --workload
heaptrack_print heaptrack.app.*.zst | head -60
```

If these tools are absent, do not install them silently on a user's workstation
and do not invent their output. Use ASan/LSan, `malloc` instrumentation, or the
allocator's stats, and record the tool gap. The Phase 8 lab did not have
Valgrind or heaptrack available.

## strace, ltrace and bpftrace

`strace` shows syscalls and is ideal for “why is it opening this file?”:

```bash
strace -f -tt -T -e trace=file,network,desc -o /tmp/app.strace ./app
```

`ltrace` shows library calls; it depends on PLT instrumentation and may not work
with static or heavily optimized binaries. `bpftrace` uses eBPF for kernel and
userspace probes:

```bash
bpftrace -e 'tracepoint:syscalls:sys_enter_openat { @[comm] = count(); }'
```

eBPF usually needs root or `CAP_BPF`/`CAP_PERFMON`; an unprivileged container
may deny it. Absence or permission failure is a limitation, not a zero result.
Do not run tracing tools on a shared production host without a bounded filter
and a plan for the overhead.

## CPU profiling

Find the dominant CPU cost before changing code. Common causes:

- an accidental O(n²) loop or repeated linear search;
- allocation in a hot loop;
- cache-unfriendly access patterns;
- lock contention or false sharing;
- excessive syscalls or context switches;
- a slow serialization format.

A profile that shows `memcpy` or `malloc` at the top is often a symptom, not the
root cause. Follow the call stack to the code that requested the copy/allocation.
Use `perf annotate` or a source-level profiler for line-level hotspots.

## Memory profiling

Measure peak RSS, allocated bytes and allocation count. A process that grows
slowly may be leaking, caching, or fragmenting. Use:

```bash
/usr/bin/time -v ./app --workload
perf stat -e page-faults,minor-faults,major-faults ./app --workload
```

For a server, sample RSS over a sustained workload and force a GC if the runtime
has one. A leak test needs a repeated operation, not one iteration. A memory
limit can turn a leak into an OOM kill; inspect the kernel log and the
application's allocation behavior.

## I/O and network

For file I/O, separate page-cache hits from device I/O. A 512-byte read
benchmark may be dominated by syscall overhead; a 64 KiB read may be dominated
by copy bandwidth. Use `fio` for storage, `perf`/`strace` for syscall counts and
`ss`/`tcpdump` for network. Measure throughput and latency under a defined
concurrency; a single-threaded loop is not a database benchmark.

For network, record request rate, payload size, connection reuse, TLS, DNS and
retransmits. `curl -w` gives client timing; `ss -ti` gives socket state. A local
loopback test excludes the network and should be labeled as such.

## Startup time

Startup is a sequence: loader, dynamic linking, runtime init, config, caches,
first paint, first request. Measure the stage you care about:

```bash
for i in $(seq 1 20); do
  /usr/bin/time -f '%e' ./app --selftest 2>&1 >/dev/null
done
```

Use `LD_DEBUG=statistics` for loader costs, `perf record` for init hotspots, and
a trace for first-paint/first-response. A warm-cache startup is not a cold-start
measurement. Do not average a few runs without reporting the spread.

## Thread contention

A lock benchmark should compare a serial baseline, a contended lock, and a
sharded/local-counter design. Report the operation count, thread count,
iterations and correctness value. A 300× improvement from removing a global
mutex may be real for the microbenchmark but meaningless if the real workload is
I/O-bound. Use ThreadSanitizer or a race detector to check correctness
separately.

False sharing can make independent counters slow; alignment/padding may help.
Do not add padding everywhere without a profile. Context-switch counts and
scheduler traces can distinguish contention from CPU starvation.

## Benchmark methodology

A credible benchmark report states:

- the question and workload;
- hardware, kernel, compiler, flags and runtime versions;
- input size, distribution and cache state;
- warmup, sample count, statistic and variance;
- correctness check and output digest;
- the change tested and whether it is the only change;
- limitations: microbenchmark, synthetic input, page cache, container, etc.

Run the baseline and the optimized version in the same session where possible.
Alternate order to reduce drift. Pin CPU frequency/governor if the comparison is
sensitive. Do not compare numbers from different machines, kernels or builds and
call it a speedup. A regression budget can gate CI, but a single noisy run should
not fail a build; require repeated evidence.

## Failure modes

| Symptom | Likely cause | Next check |
| --- | --- | --- |
| high CPU, low throughput | hot loop, contention, syscalls | `perf record`, `perf stat` |
| memory grows without bound | leak, cache, fragmentation | repeated workload, LSan/heaptrack |
| latency spikes | GC, lock, I/O, scheduling | traces, `perf sched`, logs |
| startup slower after change | loader, config, first paint | stage timings, `LD_DEBUG` |
| benchmark faster but wrong | dead-code elimination, skipped work | output parity/digest |
| perf permission denied | paranoid setting/capability | record limitation, use timer |
| tracing changes behavior | overhead, Heisenberg | reduce filter, compare without |
| container numbers differ | CPU quota, cgroup, host load | record limits and host |

## Validation

A performance lab should print both correctness and timing:

```text
bench records=16000 keys=512 equal=yes digest=c4cc08ecec5758d0
group slow_ms=4.448 fast_ms=0.090 speedup=49.46x samples=5
threads count=4 value=600000
io bytes=8388608 digest=...
startup runs=20 median_ms=0.413
perf_slow=ok perf_fast=ok
gdb=breakpoint-hit function=group_fast
asan=leak-detected-and-fixed
tool_inventory perf=present gdb=present valgrind=absent heaptrack=absent
perf_record=blocked reason=perf_event_paranoid
```

The speedup is for this host, workload and build. If the output digest differs,
the benchmark compared different work. If the tool inventory says absent, do not
claim its result.

## Sources and related pages

- perf wiki and Linux perf examples for counters, sampling and tracepoints.
- GDB documentation for breakpoints, backtraces and optimized code.
- Valgrind, heaptrack, strace, ltrace and bpftrace documentation.
- AddressSanitizer/LeakSanitizer documentation.
- Brendan Gregg's Linux performance material for methodology.
- Related: `references/engineering/performance/performance.md`,
  `references/engineering/performance/advanced-performance.md`,
  `references/engineering/debugging/debugging.md`,
  `references/platforms/linux/linux-first-linux-debugging-profiling.md`.
- Executed evidence: `labs/linux-perf-investigation/README.md`.
