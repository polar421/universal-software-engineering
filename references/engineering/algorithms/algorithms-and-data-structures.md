---
title: "Algorithms and data structures: complexity, memory and measurement"
topic: "engineering/algorithms/algorithms-and-data-structures"
scope: "How to choose data structures and algorithms from operation mix, memory layout and measured workload instead of asymptotic notation alone"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://doc.rust-lang.org/std/collections/
  - https://en.cppreference.com/w/cpp/container
  - https://docs.python.org/3/tutorial/datastructures.html
  - https://opendsa-server.cs.vt.edu/
  - https://valgrind.org/docs/manual/cg-manual.html
  - https://perf.wiki.kernel.org/index.php/Main_Page
related:
  - references/engineering/performance/performance.md
  - references/engineering/performance/advanced-performance.md
  - references/languages/cpp/cpp.md
---

# Algorithms and data structures

A data structure is a bet about which operations matter. The same map can be a hash table with constant-time average lookup, a balanced tree with ordered traversal, or a sorted array with excellent cache behaviour and expensive inserts. Asymptotic complexity narrows the choice; it does not finish it.

This page supports engineering decisions about collections, indexing, graph work, scheduling and probabilistic structures. It is not a replacement for a textbook or for profiling the actual workload. The language pages explain syntax and standard-library types; the performance pages explain measurement.

## When to use this page

- You are choosing a collection for a hot path, a large dataset or a service with strict latency.
- You need to explain why an algorithm with a better big-O bound is slower on the target machine.
- You are designing an index, cache, scheduler, rate limiter or deduplication pipeline.
- You need to review code for accidental quadratic work, hash flooding or unbounded memory growth.
- Do not use this page for language-specific API details; read the relevant language page and the standard-library documentation.

## The model

### Complexity is a shape, not a measurement

Big-O describes how work grows as input size grows, after dropping constants and lower-order terms. It is useful for rejecting algorithms that cannot scale. It does not tell you whether a particular implementation is fast at your input size.

The same `O(n log n)` sort can differ by an order of magnitude because of cache locality, branch prediction, allocation count, comparator cost or parallel scaling. At small `n`, a linear scan over a contiguous array often beats a tree or hash table because it avoids hashing, indirection and allocation.

State the workload before comparing:

| Question | Why it changes the answer |
| --- | --- |
| What is `n`, and what is the distribution? | Average and worst cases can differ sharply |
| Which operations dominate? | Lookup, insert, delete, iterate, range query and concurrency have different costs |
| Is the data in cache? | Pointer-heavy structures pay a cache-miss cost per node |
| Is memory bounded? | An index can be larger than the data it accelerates |
| Is order required? | Ordered traversal rules out an unordered hash table |
| Is concurrency required? | A lock-free structure may cost more single-threaded |
| How often does the structure change? | Rebuild-on-write can beat incremental mutation |

### Memory layout is part of the algorithm

Modern CPUs fetch cache lines, not individual objects. A contiguous array of structs streams well; a linked list or tree follows pointers and may miss cache on every step. An array of indices into a compact data array can be faster than an array of boxed objects because it reduces allocation and pointer chasing.

```text
contiguous:  [key value][key value][key value]  -> sequential cache lines
node-based:  [node]->[node]->[node]             -> pointer chase, allocator overhead
index-based: [index][index][index] -> data[]    -> compact order, one indirection
```

This is why a `BTreeMap` can beat a `HashMap` for small ordered maps, why a sorted vector can beat a tree for read-mostly data, and why a `Vec` of structs can beat a `Vec` of pointers.

### Amortization and worst cases

Dynamic arrays grow by reallocating and copying. The occasional resize is expensive, but the average cost per append is constant. Amortized bounds assume the workload continues; a latency-sensitive service can still see a spike at the resize. Preallocate when the upper bound is known.

Hash tables have average constant-time operations but degrade under collisions. A poor hash function, adversarial keys or a low load factor can turn lookups into linear scans. Many standard libraries mitigate this with random seeding or tree-backed buckets, but the guarantee is implementation-specific. Do not assume an attacker cannot influence your keys.

## Working knowledge

### Choose by operation mix

| Need | Reasonable default | Avoid when |
| --- | --- | --- |
| Append and iterate | Dynamic array / slice | Frequent insertion or deletion in the middle |
| Key lookup, no order | Hash map | Ordered range queries; adversarial keys without protection |
| Ordered map or range scan | Balanced tree or B-tree | Very small maps where a sorted array is simpler |
| Priority queue | Binary heap | Need arbitrary deletion or stable ordering by multiple keys |
| FIFO/LIFO with both ends | Deque | Random access in the middle |
| Deduplication | Hash set | Need approximate membership with bounded memory (use a Bloom filter) |
| Graph traversal | Adjacency list | Dense graph where a matrix is cheaper |
| Connectivity or cycle detection | Union-find | Need the actual path, not just connectivity |
| Recency cache | Hash map + intrusive list | Multithreaded access without a defined locking strategy |
| Rate limiting | Token bucket or sliding window | Exact global limits across distributed nodes without shared state |

Do not choose a data structure because it is famous. Choose it because its operation costs match the request mix.

### Hash maps

- A good hash function distributes keys uniformly and is cheap relative to the operation.
- Iteration order is usually unspecified. Do not serialize a map and assume a stable order; sort explicitly.
- Deletion may leave tombstones; a long-lived map with churn can degrade.
- Resizing is amortized but can spike latency. Reserve capacity when the size is known.
- In security-sensitive services, use a hash map with collision resistance or random seeding, and cap the number of keys derived from untrusted input.
- Do not use a mutable object as a key if its hash can change after insertion.

### Trees and indexes

Balanced trees provide ordered operations and predictable worst-case bounds. B-trees and B+ trees are the usual choice for disk-backed indexes because they keep fan-out high and tree height low. A database index is a data structure with a write cost, a storage cost and a query planner contract; it is not a free speed-up.

For in-memory ordered maps, a B-tree can outperform a binary search tree because it stores multiple keys per node and improves cache locality. For small maps, a sorted array with binary search may be simpler and faster. Measure at the sizes you actually serve.

### Graphs

Represent a graph as an adjacency list when edges are sparse; use a matrix when the graph is dense and constant-time edge lookup matters. Choose the traversal by the question:

- BFS for shortest paths in an unweighted graph.
- DFS for reachability, cycles and topological ordering.
- Dijkstra for non-negative weighted shortest paths.
- Bellman-Ford when negative edges exist and no negative cycle is reachable.
- A* when a admissible heuristic can focus the search.
- Topological sort for dependency order; detect cycles before scheduling.

Beware recursion depth on large graphs. An explicit stack avoids a process stack overflow and makes the traversal state easier to checkpoint.

### Scheduling and rate limiting

A priority queue is the core of many schedulers, but fairness is a separate problem. A strict priority queue can starve low-priority work. Use aging, weighted fair queuing or per-tenant queues when fairness is a requirement.

A token bucket allows bursts up to the bucket size and refills at a defined rate. A sliding-window counter is easier to explain but needs accurate time and shared state if the limit is global. Distributed rate limiting needs a consensus or a relaxed limit; a local cache per node gives per-node limits, not a global guarantee.

### Probabilistic structures

Bloom filters answer "definitely not present" or "possibly present" with a configurable false-positive rate. They cannot delete safely without a counting variant, and they cannot return the stored value. Count-min sketches estimate frequencies; HyperLogLog estimates cardinality. These structures trade accuracy and membership semantics for bounded memory.

Use them when the cost of a false positive is acceptable and the memory bound is real. Do not use them for authorization, billing or anything that requires exactness.

### Benchmarking an algorithm choice

1. Define the operation mix and input distribution.
2. Implement both candidates behind the same interface.
3. Warm up the runtime and the caches.
4. Measure latency percentiles, throughput, allocations and peak memory.
5. Use a profiler to explain the difference, not just to produce a number.
6. Test adversarial and worst-case inputs separately.
7. Keep the benchmark with the code so the claim can be rechecked.

## Testing and debugging

Algorithmic bugs often hide at boundaries: empty input, one element, duplicate keys, maximum size, overflow, negative values or concurrent mutation.

- Write property-based tests for invariants: a map returns the last value written, a sort is ordered and preserves duplicates, a graph traversal visits every reachable node once.
- Use model-based testing against a simple reference implementation for complex structures.
- Fuzz parsers and key inputs; cap input size before allocating.
- Test worst-case collision patterns and deeply nested graphs.
- Check integer overflow in size calculations and index arithmetic.
- Run sanitizers for native code and memory diagnostics for managed runtimes.
- Use differential tests when replacing an algorithm or library.

For debugging, log the operation mix and input size, not the entire data structure. A failing invariant is easier to reproduce with a seed and a minimized input. Keep the minimized case as a regression test.

## Security

- **Algorithmic complexity attacks.** Untrusted input can force collisions, deep recursion or quadratic string operations. Cap sizes, use randomized hashing and choose algorithms with predictable worst cases.
- **Memory exhaustion.** A length field from the network must not become an allocation without a limit. Validate before allocating.
- **Integer overflow.** Size multiplication can wrap and under-allocate. Use checked arithmetic in native code.
- **Hash flooding.** Do not expose a hash map keyed by attacker-controlled strings without a mitigation.
- **Timing leaks.** A lookup that short-circuits on secret bytes can leak information. Use constant-time comparison for secrets, not for ordinary map keys.
- **Deserialization.** A graph or tree decoder can recurse without bound. Limit depth and node count.

## Performance

Measure the actual workload on the target hardware. A benchmark run on a different CPU, allocator or data distribution is evidence for that environment, not a universal claim.

- Use percentiles and tail latency; averages hide resize and GC pauses.
- Count allocations and cache misses, not only wall-clock time.
- Pin the workload and data; random input can make comparisons noisy.
- Separate cold-start from steady-state performance.
- Measure memory, not just time; a faster structure that doubles resident memory may be the wrong trade.
- Re-test after a compiler, runtime or allocator upgrade.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Service slows sharply under load | Hash collisions, lock contention or quadratic work | Profile; randomize hashing; cap input; choose a better structure |
| Memory grows without bound | Unbounded cache, tombstones, or retained keys | Add eviction and size limits; measure live objects |
| Iteration order changes between runs | Unordered map serialized directly | Sort keys explicitly or use an ordered structure |
| Recursion crashes on large input | Deep tree or graph traversal | Use an explicit stack and a depth limit |
| Index makes writes slower than expected | Every insert maintains too many indexes | Review the query mix and remove unused indexes |
| Benchmark says faster, production says slower | Different data, hardware or concurrency | Reproduce with production-like workload and profile |
| Rate limiter allows too much | Per-node state or burst semantics misunderstood | Define global versus local limits; test at the boundary |

## Verification

This page is documentation-only. No algorithm, benchmark or data structure was executed for this batch. To verify a choice:

1. Resolve the language/runtime and standard-library implementation in use.
2. Run the benchmark on the target hardware with the real input distribution.
3. Record latency percentiles, throughput, allocations and peak memory.
4. Test boundary and adversarial inputs.
5. Confirm the chosen structure's complexity assumptions against the actual implementation, not only the textbook description.
6. State which claims are measured and which are inferred.

## Sources

- Rust standard collections: <https://doc.rust-lang.org/std/collections/>
- C++ containers reference: <https://en.cppreference.com/w/cpp/container>
- Python data structures tutorial: <https://docs.python.org/3/tutorial/datastructures.html>
- OpenDSA data structures textbook: <https://opendsa-server.cs.vt.edu/>
- Valgrind Cachegrind: <https://valgrind.org/docs/manual/cg-manual.html>
- perf wiki: <https://perf.wiki.kernel.org/index.php/Main_Page>

## Related

- [Performance](../performance/performance.md): profiling, measurement and regression gates.
- [Advanced performance](../performance/advanced-performance.md): CPU, memory, I/O and startup optimisation.
- [C++](../../languages/cpp/cpp.md): value semantics, containers, allocators and ABI concerns for native implementations.