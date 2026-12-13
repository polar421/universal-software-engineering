---
title: "Performance engineering: from workload to regression gate"
topic: "engineering/repository/performance-engineering"
scope: "Run a repository-level performance programme: define the workload, baseline and profile, prove parity, optimize in cost order, and install regression and capacity gates"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://perf.wiki.kernel.org/index.php/Main_Page
  - https://docs.python.org/3/library/profile.html
  - https://docs.python.org/3/library/tracemalloc.html
  - https://github.com/google/benchmark/blob/main/docs/user_guide.md
  - https://brendangregg.com/flamegraphs.html
  - https://valgrind.org/docs/manual/manual.html
  - https://sre.google/sre-book/service-level-objectives/
related:
  - references/engineering/performance/advanced-performance.md
  - references/engineering/performance/performance.md
  - references/engineering/debugging/advanced-debugging.md
  - references/engineering/testing/testing.md
  - labs/performance-memory/README.md
---

# Performance engineering

Performance work in a repository is not a hunt for a clever micro-optimisation.
It is a chain of evidence: a workload that represents real use, a baseline that
can be reproduced, a profile that localises cost, a change that preserves
behaviour, and a gate that stops the gain from silently disappearing. Break any
link and the result is benchmark theatre — a number that looks impressive and
predicts nothing.

This page owns the **programme around the measurement**: how a team defines
budgets, runs an investigation inside an existing codebase, decides what to
change, and keeps the result. The mechanism-level detail for profilers, cache
behaviour, allocators, GPU timing and language-specific tools lives in
`references/engineering/performance/advanced-performance.md`; the short measurement procedure is in
`references/engineering/performance/performance.md`. Read those when the question is *how to
observe*; read this page when the question is *how to run and defend the work*.

## When to use this page

- A user-visible path is slower than its budget, or regressed across releases.
- A service is approaching a capacity limit and the team must decide whether to
  optimise, cache, shard or add hardware.
- A profiling result exists but no one can say whether the fix is worthwhile.
- A change claims a speedup and a reviewer must decide what evidence is enough.
- A repository needs a performance gate that is stable enough not to be ignored.
- An optimisation is being proposed before correctness and output parity have
  been established.

## When not to use this page

- The system is failing, crashing or returning wrong results. Stability first;
  `references/engineering/debugging/advanced-debugging.md` owns that investigation.
- The workload is unknown and the request is "make it faster". Define the
  workload first; otherwise any change can be declared a success.
- The cost is dominated by a dependency, network hop or database query that the
  repository cannot change. Measure the boundary, then take it to the owner.
- The only goal is a lower startup time on a developer laptop. Treat that as a
  separate, narrower budget rather than as evidence about production.

## Contents

- [Workflow](#workflow)
- [1. The performance contract](#1-the-performance-contract)
- [2. Define the workload](#2-define-the-workload)
- [3. Establish a reproducible baseline](#3-establish-a-reproducible-baseline)
- [4. Localise cost with a profile](#4-localise-cost-with-a-profile)
- [5. Choose the optimisation in cost order](#5-choose-the-optimisation-in-cost-order)
- [6. Prove behavioural parity](#6-prove-behavioural-parity)
- [7. Measure the change honestly](#7-measure-the-change-honestly)
- [8. Install a regression gate](#8-install-a-regression-gate)
- [9. Capacity, memory and startup](#9-capacity-memory-and-startup)
- [10. Continuous profiling and production samples](#10-continuous-profiling-and-production-samples)
- [11. Worked example: a real lab](#11-worked-example-a-real-lab)
- [12. Report the result](#12-report-the-result)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)

## Workflow

1. **Pin the workload and correctness oracle.** Data shape, size, operation
   mix, concurrency and expected output; store the generator and seed.
2. **Record a baseline.** Same revision, build flags, host, warmup and raw
   samples; include the correctness result.
3. **Profile the real workload.** Localise cost to a call path, allocation site,
   I/O boundary or lock before choosing a change.
4. **State a hypothesis and a falsifier.** Name the expected metric movement and
   the observation that would disprove it.
5. **Preserve behaviour, then optimise.** Compare old and new outputs on the
   fixture and edge cases before timing the new path.
6. **Re-measure under the same controls.** Report median and spread, not one
   ratio; treat a result inside noise as inconclusive.
7. **Add a gate.** Tie a stable metric or bound to the workload and make it fail
   when the optimisation is reverted.
8. **Report and monitor.** Name the unmeasured surfaces and keep a production
   sample or nightly trend for paths the benchmark cannot see.

## 1. The performance contract

A performance requirement is only actionable when it names four things:

| Field | Bad | Actionable |
| --- | --- | --- |
| Workload | "the app is slow" | "2,000-record report, one warm process, 20 requests/s" |
| Metric | "fast" | "p95 server time under 300 ms" |
| Budget | "as low as possible" | "median under 5 ms; p95 under 12 ms on the CI runner" |
| Consequence | "users complain" | "above 300 ms the checkout SLO burns twice its budget" |

Write the contract before optimising. It decides which measurement is relevant,
which machine is representative, and when the work stops. A budget with no
workload is a wish; a workload with no budget cannot fail.

Link each repository-level budget to a product or reliability signal where one
exists. A background indexing job that has no interactive SLO still needs a
completion window, because it competes for the same CPU and I/O as the request
path. The absence of a p95 does not mean the job is free.

## 2. Define the workload

A workload definition is an executable input, not a sentence. It should be
checked into the repository or generated from a checked-in seed so two engineers
measure the same thing.

| Dimension | What to pin | Why it changes the answer |
| --- | --- | --- |
| Data size | rows, documents, payload bytes | algorithmic complexity dominates at scale |
| Data shape | duplicates, cardinality, skew, empty fields | averages hide hot keys and degenerate cases |
| Operation mix | read/write ratio, query mix | cache and index choices depend on it |
| Concurrency | workers, connections, queue depth | contention appears only under overlap |
| Duration | single call, burst, soak | leaks and compaction need time |
| Warmth | cold start, warm cache, JIT tier | first request is a different system |
| Environment | CPU, memory, disk, network, OS | a laptop result is not a server result |
| Correctness oracle | expected output or checksum | a fast wrong answer is not an optimisation |

Prefer production-derived shapes when they can be obtained without personal
data. If production data cannot leave its environment, build a generator with
the same cardinality and skew, and say which properties were reproduced and
which were guessed. A synthetic uniform distribution is often the easiest
workload and the least representative one.

Store the workload next to the benchmark. A benchmark that downloads its input
at run time is not reproducible offline, and a benchmark that mutates a shared
fixture creates order-dependent results. Generate into a temporary directory,
seed all randomness, and assert the input digest before timing.

## 3. Establish a reproducible baseline

The baseline answers: *what does the current commit do, on this machine, with
this workload?* It must include the code revision, toolchain versions, command,
environment and raw samples. One number is not a baseline.

Before recording anything:

1. Check out the exact revision to be used as the reference.
2. Build in the release configuration that production uses, or state why not.
3. Disable debug assertions, sanitizers and profilers for the timed run.
4. Pin the CPU governor or record it; avoid a machine that is compiling or
   indexing in the background.
5. Warm up the process until timings stop falling.
6. Run enough repetitions to see the spread, not just the mean.
7. Record the median, p95, minimum, maximum and sample count.
8. Record the correctness result from the same run.

On a shared CI runner, cross-host comparisons are meaningless. Compare against a
baseline recorded on the same runner class, or normalize by a calibration
workload. When neither is possible, use a generous absolute ceiling and treat
the result as a smoke test, not a performance proof.

## 4. Localise cost with a profile

A profile is a map, not a verdict. Start with the coarsest measurement that can
distinguish the competing hypotheses, then narrow:

| Question | First tool | What it can tell you | What it cannot |
| --- | --- | --- | --- |
| Which function is hot? | sampling or deterministic profiler | inclusive/self time by call path | why the work exists |
| Is allocation the cost? | heap profiler, allocation trace | allocation sites and retained size | CPU time |
| Is I/O waiting? | strace, async traces, query logs | syscall/query latency and count | application-level cause |
| Is there lock contention? | thread dump, lock profiler | waiters and owning frames | whether the lock is necessary |
| Is startup slow? | phase timers, cold-run trace | import/init/compile phases | steady-state throughput |
| Is the database slow? | query plan, pg_stat_statements | plan shape, rows, buffers | code path that issued it |

Profile the workload, not a toy input. A profiler that changes the timing
enough to hide the bottleneck (for example, a deterministic profiler on a
tight loop) should be paired with sampling or wall-clock phase timers. Report
the overhead and do not compare absolute times across different instrumentation.

Use flame graphs to see breadth and callers, not to prove a cause. A wide frame
means time is attributed there; it may be waiting on a lock held elsewhere or
formatting a string that a caller requested. Follow the call path and inspect the
work at the boundary before changing it.

## 5. Choose the optimisation in cost order

Optimise in this order unless measurement says otherwise:

1. **Remove the work.** Cache a pure result, avoid a redundant query, skip an
   unused field, stop recomputing an invariant inside a loop.
2. **Change the algorithm or data structure.** Replace a nested scan with a
   map, a repeated sort with a maintained order, a linear membership test with
   a set. This is where order-of-magnitude gains usually live.
3. **Reduce data movement.** Select fewer columns, stream instead of buffering,
   batch small writes, avoid copying large buffers, compress where the link is
   the bottleneck.
4. **Improve locality.** Make the hot loop contiguous, avoid pointer chasing,
   keep the working set in cache, separate hot and cold fields.
5. **Reduce synchronization.** Narrow lock scope, shard counters, use
   per-thread buffers, replace a lock with a queue only when the semantics
   remain correct.
6. **Tune the runtime or compiler.** Flags, allocators, pool sizes, GC settings.
   These are configuration changes and should be labelled as such; they often
   move the cost rather than remove it.

Do not start with step 6 because it is the easiest to demonstrate. A compiler
flag that yields 8% on a path that performs an unnecessary full scan is not the
solution to the user's latency. Conversely, do not reject a one-line algorithmic
fix because it is "too simple"; simplicity is a virtue when the profile supports
it.

Every optimisation needs a falsifiable hypothesis:

```text
Observation: 68% of report time is in find_duplicates; it scans the list for
             every record, so cost grows with n^2.
Hypothesis: a single pass with a seen-set removes the repeated scan and reduces
            the 2,000-record path below 5 ms while preserving order.
Prediction: median drops by at least 3x; output digest is unchanged.
Falsified if: the profile still shows the scan, or the digest differs.
```

## 6. Prove behavioural parity

Performance changes are behaviour changes until proven otherwise. Before timing
the new path, compare it with the old one on:

- the full fixture and generated edge cases;
- ordering, duplicates, empty input and maximum size;
- error cases and partial failures;
- serialization, rounding and locale-sensitive output;
- concurrency behaviour and cancellation;
- resource cleanup and observable side effects.

Use a digest, golden output or an equivalence test that compares every field.
For a pure function, a property test over generated inputs is strong evidence.
For a side-effecting path, compare the resulting state and the externally visible
events, not just the return value.

Run the old and new implementations in the same test process where practical.
This catches a difference in shared state, import order or exception type that a
separate-process comparison misses. Keep the old implementation only as long as
it is useful as an oracle; do not leave two production paths without an owner.

## 7. Measure the change honestly

A credible before/after comparison holds everything except the change constant:

| Control | Why it matters |
| --- | --- |
| Same commit base and build flags | compiler or dependency drift becomes the "win" |
| Same host and load | CPU model and neighbours change the absolute time |
| Same input digest | a smaller input can make any change look fast |
| Same warmup | cold-start effects dominate short runs |
| Same repetition count | one run cannot distinguish signal from noise |
| Same correctness check | speed without parity is not a result |
| Interleaved runs | thermal drift and background load bias sequential blocks |

Report a distribution, not a single ratio. For a small number of samples, the
median is more robust than the mean; include the spread and the sample count.
If the change is within the noise, say so. A 4% improvement measured with 30%
run-to-run variance is not evidence, and shipping a complex change for it is a
net loss.

Use `hyperfine` or a language benchmark harness for command-level measurements,
and a microbenchmark harness for functions. Both need warmup and repetitions.
Beware benchmarks that optimize away the result: consume the output, prevent
dead-code elimination, and keep setup outside the timed region.

## 8. Install a regression gate

A performance improvement that is not guarded will be undone by the next
reasonable-looking change. Gate the smallest metric that is stable and tied to
the workload:

| Gate | Good use | Risk |
| --- | --- | --- |
| Absolute ceiling | startup under 200 ms on a known runner | hardware changes cause false failures |
| Relative to recorded baseline | median within 120% of the previous release | baseline can drift silently |
| Complexity assertion | 10x input causes at most ~10x work | does not catch constant-factor regressions |
| Allocation/retained bound | cache entries <= 128, no growth after 20k operations | threshold may hide a slow leak |
| Query-count assertion | one query per request, not N+1 | does not measure query cost |
| Nightly trend | p95 over the last 30 runs | too slow for per-PR blocking |

For per-PR gates, use a dedicated runner or a ratio against a calibration run.
Set the tolerance from observed noise, not from a round number. If the gate
fails intermittently, fix the measurement before widening the threshold; a gate
that is routinely overridden trains reviewers to ignore it.

Keep the raw baseline JSON and the command that produced it in the repository.
Regenerate it deliberately when the workload or runner changes, and record why.
A baseline updated on every commit measures nothing.

## 9. Capacity, memory and startup

Throughput and latency are not the only budgets.

**Capacity.** Find the knee, not just the maximum. Run a stepped load until
latency or error rate leaves the SLO. Record the sustainable rate, the bottleneck
resource (CPU, memory, connections, disk IOPS, lock), and the headroom needed for
failover and bursts. A system at 95% utilization has no room for a node loss.

**Memory.** Measure both peak and retained memory. Peak determines the OOM
boundary; retained growth determines whether a soak test will eventually fail.
Attribute retained allocations to source lines with a heap profiler, then bound
the owner: cache size, queue depth, buffer pool, session table. Do not conclude
"the GC will handle it" without a soak measurement.

**Startup.** Break startup into phases (process launch, imports, configuration,
connection pools, cache warm, first request). Optimise the dominant phase.
Lazy-loading can improve startup while moving cost to the first request; measure
both. A cold-start budget is especially important for serverless, CLI and desktop
launch paths.

## 10. Continuous profiling and production samples

A benchmark predicts; production observes. Once the workload and budgets are
stable, add a low-overhead production sample so the repository can detect a
regression that no synthetic fixture reproduced. The two measurements answer
different questions and should not be confused:

| Measurement | Question | Cost | Retention |
| --- | --- | --- | --- |
| Benchmark | did this change alter the known workload? | minutes per run | repository/CI |
| Continuous profile | where is production spending time now? | 0.1–2% CPU typical | days, aggregated |
| Trace sample | which request path is slow for a user? | storage per span | days, sampled |
| Load test | what is the sustainable capacity? | dedicated environment | per release |
| Soak test | what grows over hours? | long-running environment | per release train |

A continuous profiler labels samples by service, version and operation, then
aggregates stacks. It is not a replacement for a controlled benchmark: traffic
mix, data shape and host load vary, and the profiler itself perturbs timing.
Use it to generate hypotheses and to catch regressions in paths that synthetic
workloads miss; confirm a suspected regression with a reproducible benchmark
before changing code.

Production sampling needs the same privacy review as logs. Stack traces can
contain function arguments, SQL text, file paths, tenant identifiers and
sometimes secrets. Sample at a rate the service can afford, aggregate before
storage, restrict access, and document retention. A profiler that captures
every request body is a data-collection system with a performance budget, not
a diagnostics tool.

For per-release comparison, record the profiler's sampling rate and the
aggregation window. A profile from a 1% sample cannot be compared by absolute
sample count to a 10% sample; normalize by requests or wall time. If the
profiler changes between releases, treat the comparison as a new baseline.

## 11. Worked example: a real lab

`labs/performance-memory` is a dependency-free Python lab that encodes the whole
sequence. A reporting path groups 2,000 records with an O(n²) scan, and a cache
retains every report it has ever seen. The engineer must preserve output, replace
the algorithm, attribute retained memory, bound the cache and leave a gate.

The observed run on this host was:

```text
tests=ok assertions=33
before_ms=41.848 after_ms=0.198 speedup=210.97 equal=yes
leak=detected site=.../app/legacy.py growth_kb=4194.2 entries=12000
fixed_growth_kb=14.5 entries=128 bounded=yes
regression=ok allowed_ms=6.000 budget_ms=5.000
demo=ok
```

What the evidence supports:

- the optimised function returned byte-identical output for the 2,000-record
  fixture and the generated edge cases;
- the median of repeated runs fell from 41.848 ms to 0.198 ms in the latest recorded run;
- the old cache retained roughly 4.1 MB after 12,000 entries, attributed by
  `tracemalloc` to the legacy cache site;
- the bounded cache held 128 entries and retained about 14.5 KB after 20,000
  operations;
- a 5 ms budget with 20% tolerance accepted the new path and would reject the
  old one.

What it does **not** support:

- a 210.97x speedup in production: the fixture, interpreter, CPU and input shape
  are fixed and local;
- a claim about p95 latency, concurrency or database cost: the lab is
  single-process and in-memory;
- a claim that 128 is the right cache size for a real service, or that the
  retained-memory threshold generalizes to another Python version;
- a substitute for a production load test or a soak test.

The lab is useful precisely because it separates those claims. The page's
workflow is visible in executable form: parity, baseline, profile, algorithmic
change, memory attribution, bound, and gate.

## 12. Report the result

A performance report should let a reviewer reproduce the claim and decide
whether it applies to their environment:

```text
Workload:     2,000 records, one process, seed 1234, digest ab12...
Revision:     base 4f2c1a; change 9d0e77
Environment:  Linux x86-64, 8 vCPU, Python 3.14.0, release mode
Command:      make bench (5 warmups, 15 measured runs)
Before:       median 45.749 ms, min 43.1, max 49.8
After:        median 0.195 ms, min 0.184, max 0.221
Correctness:  output digest equal on fixture and 500 generated cases
Memory:       old +4.1 MB retained; new +14.5 KB with 128-entry bound
Gate:         median <= 6.0 ms, checked in CI
Not measured: p95 under concurrent load, production data, other platforms
```

Lead with the workload and the metric. Put the ratio after the raw numbers. Name
the unmeasured surfaces in the same report, not in a footnote. If the result is
within noise, report it as inconclusive and recommend the next measurement
rather than shipping complexity.

## Failure cases

| Failure | Symptom | Root cause | Correction |
| --- | --- | --- | --- |
| Microbenchmark without a workload | huge speedup, no user impact | timed a loop that is not on the hot path | profile the real workload first |
| Single-run comparison | contradictory results | noise treated as signal | warmup, repetitions, median and spread |
| Cross-host comparison | "regression" after a runner change | CPU/load changed with the code | same runner or calibration ratio |
| Optimising cold code | complex change, no latency change | profile was never consulted | rank by inclusive time and call count |
| Skipping parity | faster but wrong output | correctness treated as separate work | equivalence test before timing |
| Unbounded cache "fix" | memory grows in soak | cache moved the leak, did not bound it | cap entries/bytes and test 20k+ operations |
| Benchmark mutates fixture | later runs faster or wrong | shared state between iterations | fresh input per run, seeded generator |
| Gate tolerance widened | alerts ignored | flaky measurement | dedicated runner, ratio baseline, noise study |
| Throughput-only target | latency collapses at the knee | queueing ignored | measure p95/p99 and sustainable rate |
| Peak memory only | OOM after hours | retained growth not measured | soak test and heap attribution |

## Validation checklist

- [ ] The workload is checked in or generated from a checked-in seed.
- [ ] The correctness oracle is defined before the optimisation.
- [ ] The baseline records revision, toolchain, host, command and raw samples.
- [ ] Warmup and repetition counts are documented.
- [ ] The profile localises cost to a call path, allocation site or boundary.
- [ ] The hypothesis predicts a measurable change and a falsifier.
- [ ] Old and new outputs are compared field by field or by digest.
- [ ] The after measurement uses the same workload, host and build flags.
- [ ] Memory is measured as peak and retained, with source attribution.
- [ ] A gate exists and fails when the optimisation is reverted.
- [ ] The report names what was not measured.
- [ ] The speedup is described as host-specific, not as a production promise.

## Sources

- Linux `perf` wiki: sampling, counters and tracepoints.
  <https://perf.wiki.kernel.org/index.php/Main_Page>
- Python `cProfile` and `pstats`: deterministic profiling.
  <https://docs.python.org/3/library/profile.html>
- Python `tracemalloc`: allocation traces and source attribution.
  <https://docs.python.org/3/library/tracemalloc.html>
- Google Benchmark user guide: warmup, repetitions and statistics.
  <https://github.com/google/benchmark/blob/main/docs/user_guide.md>
- Brendan Gregg, flame graphs: visualising sampled stacks.
  <https://brendangregg.com/flamegraphs.html>
- Valgrind manual: memory checking and callgrind.
  <https://valgrind.org/docs/manual/manual.html>
- Google SRE Book, service level objectives: linking latency to reliability.
  <https://sre.google/sre-book/service-level-objectives/>
