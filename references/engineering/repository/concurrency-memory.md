---
title: "Concurrency and memory: diagnose, fix, regress"
topic: "engineering/repository/concurrency-memory"
scope: "A cross-language procedure for designing shared-state code and diagnosing races, deadlocks, leaks and retention growth with evidence"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.python.org/3/library/faulthandler.html
  - https://docs.python.org/3/library/tracemalloc.html
  - https://clang.llvm.org/docs/ThreadSanitizer.html
  - https://go.dev/doc/articles/race_detector
  - https://docs.oracle.com/en/java/javase/21/troubleshoot/troubleshoot-process-hangs.html
  - https://learn.microsoft.com/en-us/dotnet/core/diagnostics/
  - https://developer.chrome.com/docs/devtools/memory-problems/
  - https://man7.org/linux/man-pages/man5/core.5.html
related:
  - references/engineering/debugging/advanced-debugging.md
  - references/engineering/performance/advanced-performance.md
  - references/languages/cpp/advanced-c-cpp.md
  - references/languages/rust/advanced-rust.md
  - references/engineering/repository/performance-engineering.md
---

# Concurrency and memory

Concurrency defects and memory defects share a property that makes them expensive:
they are usually invisible in the code path that reports the symptom. A deadlock
shows up as a timeout in a request handler; the cause is two lock acquisitions in
different orders in two unrelated modules. A leak shows up as an out-of-memory
kill; the cause is a cache keyed by a request id that is never evicted. The
investigation has to move from the symptom to the retaining path or the wait-for
cycle, and the fix has to leave a regression test that fails on the old design.

This page is the engineering procedure. Mechanism catalogues live in
`references/engineering/debugging/advanced-debugging.md` (races, deadlocks, cores, sanitizers),
`references/engineering/performance/advanced-performance.md` (profilers, allocation, benchmark method)
and the language pages. Use this page to choose an ownership model, run the
investigation, and decide what evidence is enough.

## Contents

- [When to use this page](#when-to-use-this-page)
- [When not to use this page](#when-not-to-use-this-page)
- [Design before diagnosis](#design-before-diagnosis)
- [Workflow](#workflow)
- [Worked example: lock-order deadlock and a retained cache](#worked-example-lock-order-deadlock-and-a-retained-cache)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A service hangs, times out or stops making progress under load.
- A test passes alone and fails when run with others, or only on CI.
- CPU is idle while throughput collapses, or latency grows with concurrency.
- Memory grows across requests, restarts are the only cure, or the OOM killer
  names your process.
- Adding a lock, a sleep or a retry "fixes" a flaky failure.
- Reviewing shared mutable state, thread pools, queues, caches or listeners.
- Choosing between threads, async tasks, processes and message passing.
- A native extension, FFI boundary or GPU resource is suspected of leaking.

## When not to use this page

- A single-threaded performance problem with no shared state. Use
  `references/engineering/repository/performance-engineering.md`.
- A database deadlock caused by transaction lock order. Use
  `references/engineering/databases/advanced-databases.md` and `references/engineering/repository/schema-migrations.md`.
- A distributed-system duplicate or lost message. Use
  `references/application-types/backend-services/distributed-systems.md`.
- A crash with no concurrency or memory hypothesis. Start with
  `references/engineering/debugging/advanced-debugging.md` and reproduce it first.

## Design before diagnosis

Most concurrency bugs are designed in. Choose the ownership model explicitly and
write down what is shared.

| Model | Good fit | Cost | Failure mode |
| --- | --- | --- | --- |
| Single-threaded event loop | I/O-bound work, modest CPU per task | one blocking call stalls everything | event-loop starvation |
| Thread pool + shared state | CPU-bound work with coarse tasks | locks, contention, context switches | races, deadlocks, pool exhaustion |
| Async tasks | many concurrent I/O operations | cancellation and lifetime complexity | blocked executor, leaked tasks |
| Processes | isolation, CPU parallelism, crash containment | IPC, serialization, memory duplication | orphan processes, IPC backpressure |
| Actors / message passing | ownership per actor, explicit mailboxes | mailbox growth, supervision, ordering | unbounded mailbox, deadlock via ask |
| Immutable data + pure functions | shared read-only data | copying/allocation cost | retention through old versions |
| GPU / device queues | data-parallel work | synchronization and transfer costs | device memory leak, missing fence |

Rules that prevent most defects:

1. **One writer per mutable object.** If two threads can write, the object needs a
   lock, an atomic protocol or a queue; document which.
2. **A lock protects an invariant, not a line of code.** Name the invariant in a
   comment. A lock around a field that is also read outside the lock protects
   nothing.
3. **Never hold a lock across an unbounded wait.** No network, disk, user code,
   `await`, condition wait or callback while holding a lock unless the design
   proves the wait is bounded and cannot re-enter.
4. **Define a global lock order.** If two locks can be held together, the order is
   part of the API. Encode it in one function or a lock hierarchy; never rely on
   call-site discipline.
5. **Bound every queue and pool.** An unbounded queue turns a slow consumer into
   an OOM. Define the rejection policy and surface it as backpressure.
6. **Own cancellation.** Every task has a cancellation path; every wait is
   interruptible or has a deadline. A thread that cannot be stopped is a leak.
7. **Do not use sleeps as synchronization.** A sleep encodes a guess about
   scheduling. Use a barrier, latch, condition variable with a predicate, or an
   explicit event.
8. **Measure retention, not RSS alone.** RSS includes allocator arenas, caches and
   freed-but-unreturned pages. A leak is a growing reachable set or an unbounded
   resource count.

## Workflow

### 1. Write the symptom as a falsifiable statement

Bad: "the service is slow." Good: "with 32 concurrent clients, p99 latency rises
from 40 ms to 12 s, CPU stays below 15%, and goroutine/thread count grows without
bound; after 10 minutes the process is OOM-killed at 2 GB."

Record: workload, concurrency, duration, environment, version, recent changes,
and whether a restart clears it. A leak that clears on restart is a retention
problem, not a traffic problem.

### 2. Reproduce deterministically, or capture the failing state

A race that needs a production schedule is not reproducible on demand. Do both:

- **Deterministic reproduction**: inject a clock, a scheduler hook, a barrier or a
  seeded delay at the suspected interleaving. Make the bad schedule happen every
  run. This is the only way to prove a fix.
- **Failing-state capture**: enable core dumps, thread dumps, heap snapshots and
  verbose GC/allocator logs before the next occurrence. A captured deadlocked
  process or a heap snapshot is evidence even if the schedule is gone.

```bash
ulimit -c unlimited
cat /proc/sys/kernel/core_pattern
coredumpctl list
coredumpctl gdb <pid>
```

For a hang, capture two thread dumps 10–30 seconds apart. One dump shows where
threads are; two show whether they are progressing. A thread that is `RUNNABLE`
in both dumps but makes no progress may be spinning; a thread waiting on a lock
in both is blocked.

### 3. Classify the defect

| Class | Signature | First evidence |
| --- | --- | --- |
| Data race | unsynchronized read/write, torn value, lost update | race detector, stress with barriers, code audit |
| Deadlock | threads wait forever in a cycle | all-thread dump, wait-for graph, lock order |
| Livelock | threads run but no progress, state changes | CPU profile, state transition log |
| Starvation | one task never scheduled | scheduler/queue metrics, per-key latency |
| Event-loop block | all requests stall, one stack busy | event-loop lag, stack sample |
| Thread/pool exhaustion | queue grows, tasks wait for a worker | pool metrics, thread dump |
| Leak (reachable) | heap grows, GC does not reclaim | heap snapshot diff, retaining path |
| Leak (native/handle) | RSS/fd/GPU memory grows, heap flat | allocator/LSan, `lsof`, device counters |
| Fragmentation | RSS high, live heap lower | allocator stats, arena behaviour |
| Cache retention | growth tied to cardinality | cache size/keys, snapshot by type |

Do not skip classification. "Add a mutex" to a pool-exhaustion bug converts a
throughput problem into a deadlock. "Increase the heap" to a leak buys time and
makes the eventual failure larger.

### 4. Gather evidence with the right tool

| Runtime | Threads / deadlock | Races | Memory |
| --- | --- | --- | --- |
| C/C++/Rust | `gdb -p PID -batch -ex 'thread apply all bt full'`; core + `gdb app core` | ThreadSanitizer (`-fsanitize=thread`); Rust `loom` for modelled interleavings | ASan/LSan (`-fsanitize=address`), Valgrind, heaptrack, `perf` |
| Go | `SIGQUIT` for all goroutines; `pprof` goroutine profile | `go test -race`, `go run -race` | `pprof` heap, `runtime.MemStats`, `GODEBUG=gctrace=1` |
| Java/JVM | `jcmd PID Thread.print`, `jstack`, JFR | stress + JFR, thread dumps, `jcstress` for algorithms | `jmap -histo:live`, heap dump + MAT, JFR allocation |
| .NET | `dotnet-stack report -p PID`, `dotnet-dump` | stress + dumps, `dotnet-counters` | `dotnet-counters`, `dotnet-gcdump`, `dotnet-dump` |
| Python | `faulthandler.dump_traceback(all_threads=True)`, `py-spy dump` if available | deterministic barriers; free-threaded builds need extra care | `tracemalloc` snapshots, `gc.get_objects`, `objgraph` if available |
| Node.js | `SIGUSR1` inspector / `node --inspect`, async stack traces | stress + `--trace-warnings`; no built-in race detector | heap snapshots, `--inspect` allocation timeline |
| Browser | DevTools performance/CPU profile, task queue | deterministic event ordering, `SharedArrayBuffer` care | DevTools heap snapshot, allocation instrumentation |
| GPU | device debugger, API validation layers | race/fence validation | device memory counters, API leak check |

Two commands worth memorising:

```bash
# Every thread and its native stack, without stopping the process for long.
gdb -p "$PID" -batch -ex 'set pagination off' -ex 'thread apply all bt' > /tmp/threads.txt

# Python: dump every thread's traceback on a hang or signal.
python3 -X faulthandler -c 'import faulthandler; faulthandler.dump_traceback(all_threads=True)'
```

Sanitizers change timing and memory layout. A clean TSan run is strong evidence
against a data race in the exercised schedule, not proof that no race exists. A
race that only occurs with production timing may still be invisible. Combine
detector evidence with a code-level happens-before argument.

### 4a. Decide what evidence would change your mind

Before running a tool, write the observation that would confirm or reject each
hypothesis. This prevents a clean sanitizer run or a flat heap reading from being
mistaken for proof of absence.

- A clean race-detector run rejects a race only for the schedules it exercised.
- One stack sample is an anecdote; two dumps separated in time show progress or
  a stable wait cycle.
- A heap snapshot shows reachability, not why the code retained the object. The
  retaining path and the lifecycle owner are the actionable evidence.
- A flat live heap with growing RSS points to allocator behaviour or native
  memory, not necessarily a managed-object leak.
- A timeout in a test proves that one schedule failed, not that the design is
  correct. Pair it with a passes-on-fixed and fails-on-old assertion.

Write the evidence table into the debugging record. It becomes the regression
rationale and the handover material.

### 5. Build the wait-for or retention graph

For a deadlock, list every thread, the lock it holds and the lock it waits for.
A cycle is the proof. For a leak, list the object types that grew, their count,
their retained size, and the shortest path from a GC root or global to the
objects. The retaining path is the bug; the allocation site alone is usually not.

```text
Thread A: holds orders.lock, waits customers.lock
Thread B: holds customers.lock, waits orders.lock
=> cycle; fix by imposing orders.lock -> customers.lock everywhere
```

```text
12,000 retained Session objects
root: app.cache (dict, 18 MB)
path: cache -> Session -> request -> body (4 KB each)
cause: cache keyed by request id, no eviction, entries never removed
```

### 6. Fix the invariant, not the symptom

- **Race**: make the shared state immutable, confine it to one thread, or protect
  every access with the same lock/atomic. A `volatile` flag is not a lock for a
  compound update.
- **Deadlock**: impose a global order, remove a lock from the long path, or
  replace nested locks with one owner. Reducing the critical section can turn a
  deadlock into a race if the invariant no longer holds; re-check.
- **Livelock**: add randomized backoff or a queue; retrying in lockstep repeats
  the collision.
- **Pool exhaustion**: separate slow work from fast work, bound the queue, add
  backpressure, or make the blocking call asynchronous. Adding threads moves the
  limit.
- **Leak**: remove the retention (evict, unsubscribe, close, dispose), bound the
  cache, or break the cycle. If the object must live, account for its growth and
  expose it as a metric.
- **Fragmentation**: reuse buffers, change allocation size classes, or restart
  with a documented operational cost. Do not call it a leak without retained-set
  evidence.

### 7. Add a regression that fails on the old design

The test must encode the bad schedule or the retention assertion:

- barrier-controlled interleaving that produces the lost update;
- watchdog with a timeout that fails if the deadlock returns;
- heap/object-count growth bound after N iterations;
- cache size/eviction assertion under unique keys;
- sanitizer job in CI for the native component.

A test that only asserts "no exception" does not catch a deadlock that hangs the
suite. Use a per-test timeout and a watchdog that dumps stacks on expiry.

### 8. Re-measure under the original workload

Run the original reproduction, the regression, and a load test that resembles
production. Check throughput, p99, CPU, memory, thread count, queue depth and
error rate. A fix that makes the test pass but halves throughput is not done.

## Worked example: lock-order deadlock and a retained cache

A Python service transfers money between accounts and caches customer profiles.
Under load it occasionally hangs; memory also grows. The reproduction uses two
threads, a barrier and two locks.

### The deadlock

```python
lock_a = threading.Lock()
lock_b = threading.Lock()
barrier = threading.Barrier(2)

def transfer_ab():
    with lock_a:
        barrier.wait()
        with lock_b:
            move()

def transfer_ba():
    with lock_b:
        barrier.wait()
        with lock_a:
            move()
```

Both threads pass the barrier holding one lock and wait for the other. A
watchdog starts both, joins with a timeout, then dumps all stacks:

```python
faulthandler.dump_traceback(all_threads=True)
```

The dump shows:

```text
Thread-1: transfer_ab -> acquire lock_b
Thread-2: transfer_ba -> acquire lock_a
```

That is a wait-for cycle: A holds A waits B; B holds B waits A. The fix is a
global order, usually by a stable account id:

```python
def transfer(src, dst, amount):
    first, second = sorted((src, dst), key=lambda a: a.id)
    with first.lock:
        with second.lock:
            debit_credit(src, dst, amount)
```

Now every path acquires the lower id first. A regression test runs 1,000
transfers in both directions with a timeout and asserts the totals are conserved
and all workers exit. A watchdog that dumps stacks on timeout makes a future
deadlock diagnosable instead of hanging CI.

### The retention leak

The profile cache is a module-level dict:

```python
CACHE = {}

def profile(customer_id):
    if customer_id not in CACHE:
        CACHE[customer_id] = load_profile(customer_id)  # grows forever
    return CACHE[customer_id]
```

The heap snapshot shows `dict` growth and a retaining path through `CACHE`.
The fix is a bounded LRU with an explicit metric:

```python
from collections import OrderedDict

class ProfileCache:
    def __init__(self, capacity=10_000):
        self.capacity = capacity
        self._items = OrderedDict()
        self.evictions = 0

    def get(self, customer_id):
        value = self._items.get(customer_id)
        if value is not None:
            self._items.move_to_end(customer_id)
            return value
        value = load_profile(customer_id)
        self._items[customer_id] = value
        if len(self._items) > self.capacity:
            self._items.popitem(last=False)
            self.evictions += 1
        return value
```

A test feeds 20,000 unique ids and asserts the cache never exceeds its capacity,
the oldest entries were evicted, and the hit path still returns the right value.
A second test uses `tracemalloc` to compare snapshots around 10,000 repeated
operations and asserts retained growth stays below a documented bound. The
bound is a regression threshold, not a proof of zero allocation.

### What the evidence proves

| Claim | Evidence |
| --- | --- |
| The deadlock is a lock-order cycle | two thread stacks, each holding one lock and waiting for the other |
| The fix removes that cycle | 1,000 transfers complete under timeout; totals conserved |
| The cache was the leak | snapshot retaining path through the module-level dict; growth tracks unique ids |
| The fix bounds retention | capacity assertion and bounded tracemalloc growth |
| Throughput did not regress | same load test, p99 and CPU within the recorded budget |

It does not prove there are no other deadlocks or leaks. The validation section
lists what still needs coverage.

## Failure cases

| Failure | Mechanism | Symptom | Prevention |
| --- | --- | --- | --- |
| Sleep as synchronization | test passes because the scheduler happened to cooperate | flaky CI, production race | barrier/latch/condition predicate |
| Lock added around the symptom | critical section grows, throughput falls, new deadlock | slower but "stable" | prove the invariant and lock ownership first |
| Inconsistent lock order | two paths acquire the same locks in opposite order | hang under specific interleaving | global order/hierarchy, tested |
| Lock held across I/O | slow dependency blocks every waiter | thread pool exhaustion | narrow critical section, async I/O outside lock |
| Unbounded queue | producer outruns consumer | memory growth, latency, OOM | bounded queue, backpressure, load shedding |
| Thread-per-request | concurrency grows with traffic | context switches, memory, scheduler collapse | bounded pool + queue |
| GC as leak cure | more heap delays the failure | OOM later, worse pause times | retaining-path analysis, eviction/close |
| RSS as leak proof | allocator arenas/fragmentation inflate RSS | false leak, wasted tuning | live-set/heap snapshots, allocation counters |
| Missing unsubscribe | listener/observer holds callback forever | growth tied to connections/tenants | lifecycle ownership, weak refs where valid, close |
| Thread-local accumulation | per-thread caches survive worker reuse | slow growth, hard to reproduce | bounded thread-local state, cleanup hooks |
| Native handle leak | file/socket/GPU buffer not closed | fd or device memory exhaustion | RAII/context managers, LSan, handle counts |
| Sanitizer-only confidence | detector misses an unexercised schedule | race returns in production | happens-before review + deterministic test |
| Test timeout absent | regression hangs CI forever | blocked pipeline | per-test watchdog with stack dump |

**The "just add a mutex" trap.** A mutex protects only the accesses that take it.
If one reader still reads without the lock, the race remains, now with more
contention. If the lock is held across a callback that re-enters, it deadlocks.
The fix is an ownership invariant, not a mutex-shaped bandage.

**The "GC will handle it" trap.** A garbage collector frees unreachable objects.
It cannot free an object still referenced by a cache, a listener list, a static
registry or a thread-local. Reachability is the question; collection is not.

## Validation checklist

Design:

- [ ] Every mutable shared object has one owner or a documented synchronization
      protocol.
- [ ] Every lock names the invariant it protects.
- [ ] No lock is held across an unbounded wait, callback or re-entrant call.
- [ ] A global lock order exists, or nested locks are impossible by construction.
- [ ] Pools, queues and caches are bounded with a rejection/eviction policy.
- [ ] Cancellation, shutdown and resource cleanup are defined.

Diagnosis:

- [ ] The symptom has a workload, concurrency, duration and baseline.
- [ ] A deterministic schedule exists, or a failing state (core/dump/snapshot)
      was captured.
- [ ] The defect is classified before a fix is chosen.
- [ ] A wait-for graph or retaining path explains the failure.
- [ ] Sanitizer/detector evidence is paired with a happens-before argument.
- [ ] The original workload was re-run after the fix.

Regression:

- [ ] The test fails or hangs on the old design and passes on the new one.
- [ ] The test has a bounded timeout and dumps stacks on failure.
- [ ] Retained growth has a documented threshold, not an absolute zero.
- [ ] Cache capacity/eviction, listener cleanup and handle counts are asserted.
- [ ] A sanitizer/race job runs in CI where the runtime supports one.
- [ ] Remaining unexercised schedules, platforms and loads are reported.

## Sources

- Python, `faulthandler` (all-thread traceback dumps):
  https://docs.python.org/3/library/faulthandler.html
- Python, `tracemalloc` (allocation snapshots and tracebacks):
  https://docs.python.org/3/library/tracemalloc.html
- Clang, ThreadSanitizer:
  https://clang.llvm.org/docs/ThreadSanitizer.html
- Go, Race Detector:
  https://go.dev/doc/articles/race_detector
- Oracle, Troubleshooting Process Hangs (thread dumps):
  https://docs.oracle.com/en/java/javase/21/troubleshoot/troubleshoot-process-hangs.html
- .NET diagnostics tools:
  https://learn.microsoft.com/en-us/dotnet/core/diagnostics/
- Chrome DevTools, Memory problems:
  https://developer.chrome.com/docs/devtools/memory-problems/
- Linux `core(5)`:
  https://man7.org/linux/man-pages/man5/core.5.html

## Related

- `references/engineering/debugging/advanced-debugging.md` for the full investigation contract,
  sanitizers, cores and race/deadlock mechanism detail.
- `references/engineering/performance/advanced-performance.md` for profilers, allocation measurement and
  benchmark methodology.
- `references/languages/cpp/advanced-c-cpp.md` and `references/languages/rust/advanced-rust.md` for ownership,
  atomics, lifetimes and FFI-specific memory rules.
- `references/engineering/repository/performance-engineering.md` for turning a memory or
  latency finding into a regression gate.
