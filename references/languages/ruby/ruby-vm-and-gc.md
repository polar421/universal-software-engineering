---
title: "Ruby VM and GC: YARV, MRI objects, the GVL and native extensions"
topic: "languages/ruby/ruby-vm-and-gc"
scope: "How CRuby compiles and executes YARV bytecode, manages objects and garbage collection, schedules threads and fibers, and keeps C extensions safe"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://docs.ruby-lang.org/en/master/GC.html
  - https://docs.ruby-lang.org/en/master/GC/Profiler.html
  - https://docs.ruby-lang.org/en/master/ObjectSpace.html
  - https://docs.ruby-lang.org/en/master/RubyVM/InstructionSequence.html
  - https://docs.ruby-lang.org/en/master/Fiber.html
  - https://docs.ruby-lang.org/en/master/Fiber/Scheduler.html
  - https://github.com/ruby/ruby/blob/master/gc/README.md
  - https://github.com/ruby/ruby/blob/master/thread.c
related:
  - references/languages/ruby/ruby.md
  - references/languages/families/php-ruby.md
  - references/application-types/web/backend.md
  - references/engineering/performance/advanced-performance.md
---

# Ruby VM and GC

CRuby, the standard Ruby implementation, compiles source to YARV instruction
sequences and executes them on a stack-based virtual machine. Objects live in
MRI-managed heaps, a tracing collector reclaims unreachable ones, and a global
VM lock coordinates Ruby bytecode across native threads. Fibers add cooperative
concurrency above that model, and C extensions must cooperate with both the
collector and the lock.

This page owns the implementation model. Read `references/languages/ruby/ruby.md`
for the object model, Bundler, Rails and application delivery. Read this page
when memory growth, GC pauses, thread contention or a native extension needs an
explanation below the language surface.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- RSS grows in a long-lived process and you need to separate retention from
  fragmentation.
- GC pauses or allocation rate dominate a request or job.
- A C extension crashes, leaks or breaks when compaction runs.
- Threads appear concurrent but CPU-bound work does not scale.
- Fibers starve or a non-blocking scheduler does not resume I/O.
- You need to inspect YARV bytecode or an instruction sequence.

## The model

### From source to YARV

CRuby parses and compiles Ruby source to an instruction sequence (`iseq`) for
YARV, a stack-based virtual machine. The sequence contains instructions, inline
caches, exception tables and metadata about local variables and source
locations. `RubyVM::InstructionSequence` exposes compilation and disassembly,
but the documentation states that the output is MRI-specific and can change
between Ruby versions.

```text
Ruby source
  -> parser
  -> AST / node tree
  -> iseq compiler
  -> YARV instruction sequence
  -> YARV virtual machine
```

YARV is not a register machine and it is not a stable bytecode format for
distribution. Treat disassembly as a diagnostic view of one Ruby version, not as
an ABI.

### Objects, slots and pages

An MRI object is referenced by a `VALUE`, which is often a tagged immediate for
small integers, symbols, `nil`, `true` and `false`. Heap objects occupy slots in
heap pages. Different object types have different internal layouts, but Ruby
code sees them through the object model rather than raw memory.

The collector starts from roots: global variables, constants, VM stacks, thread
and fiber stacks, machine registers and other registered references. It marks
reachable objects, then sweeps unmarked slots back to free lists. Modern CRuby
adds generational and incremental behaviour around that core:

- **Minor collection** marks young objects and remembered old objects.
- **Major collection** marks the full heap and can reclaim old objects.
- **Incremental marking** splits major marking into steps to reduce pauses.
- **Compaction** can move objects to reduce fragmentation.

The default collector is not a simple stop-the-world sweep on every allocation.
It is also not a real-time collector: a major collection can still pause the
process, and a large live heap costs time to scan.

### Write barriers and remembered sets

A generational collector must not miss an old object that starts pointing to a
young object. When Ruby code mutates a reference field in a mature object, a
write barrier records that object in a remembered set. A minor collection then
treats the remembered old objects as additional roots. A missing barrier would
let a live young object be collected while an old object still points at it.

This is an implementation invariant, not something application code manages
directly. It becomes relevant to C extensions: if native code stores Ruby
references without the correct write barrier, the collector can free an object
that is still reachable from native memory.

### Compaction and object movement

Compaction moves objects. Most Ruby code does not observe an address, so moving
is safe. C extensions can observe addresses and can hold references outside the
GC's normal root set. CRuby provides APIs for marking movable objects and for
updating references after movement. An extension that stores a raw `VALUE` in a
C global or a manually managed buffer must either register it correctly or pin
the object so compaction does not move it.

`GC.compact` is MRI-specific. The core documentation exposes compaction
statistics and warns that automatic compaction on every major collection
degrades major-collection performance. Compaction is a fragmentation tool, not
a default memory strategy.

### The GVL and threads

MRI has a global VM lock. Only one thread executes Ruby bytecode at a time.
Threads still help with blocking I/O because CRuby releases the GVL around many
blocking operations. A CPU-bound Ruby loop holds the GVL and does not scale
across cores in one process.

```text
Thread A: run Ruby bytecode (GVL held)
Thread B: blocked in read(2) (GVL released)
Thread C: waiting for GVL
```

The practical consequences:

- Use processes for CPU parallelism in MRI.
- Use threads for I/O concurrency and for libraries that release the GVL.
- Do not assume a thread-safe data structure makes a multi-step operation
  atomic; Ruby-level operations can interleave at safepoints.
- JRuby and TruffleRuby do not use MRI's GVL. Their concurrency behaviour is
  different, so benchmark the implementation you deploy.

### Fibers and schedulers

A Fiber is a cooperative execution context with its own stack. It is not
preempted; it yields explicitly or at an operation that the scheduler can
intercept. A non-blocking fiber created with `blocking: false` can yield when it
performs a blocking operation, and a `Fiber::Scheduler` resumes it when the
operation is ready.

The scheduler is a hook layer, not a new threading model. If a blocking call
does not go through a supported scheduler hook, the fiber can still block its
thread. A CPU-bound fiber that never yields also prevents other fibers on that
thread from running.

## Working knowledge

### Inspect an instruction sequence

```bash
ruby -v
ruby --dump=insns -e 'x = [1, 2, 3].map { |n| n * 2 }; puts x'
ruby -e 'puts RubyVM::InstructionSequence.compile("1 + 2").disasm'
```

The exact instructions and output format are version-specific. Use the
disassembly to answer local questions: whether a block allocates an object,
whether a method call is a send, whether an inline cache is present, and where
an exception table points. Do not build tooling that depends on stable opcode
names across Ruby releases.

### Read GC statistics

```ruby
stat = GC.stat
puts stat.keys.sort
puts "count=#{stat[:count]} major=#{stat[:major_gc_count]} minor=#{stat[:minor_gc_count]}"
```

Keys vary by implementation and version; print the available keys instead of
assuming a fixed schema. Useful signals include collection counts, heap pages,
allocated objects, remembered objects, old objects, free slots and compaction
statistics. A single snapshot is not a trend. Record allocation rate, live heap
and pause time over a representative workload.

```ruby
GC::Profiler.enable
# run the workload
puts GC::Profiler.total_time
puts GC::Profiler.report
GC::Profiler.disable
```

The profiler adds overhead. Use it for diagnosis, not as a permanent production
instrument.

### Inspect retained objects

```ruby
require "objspace"

ObjectSpace.trace_object_allocations_start
# run the workload
ObjectSpace.each_object(String) do |s|
  puts [s.bytesize, ObjectSpace.memsize_of(s), ObjectSpace.allocation_sourcefile(s)].inspect
end
ObjectSpace.trace_object_allocations_stop
```

`ObjectSpace` is an MRI-oriented debugging API. The documentation warns that
many methods are for memory profilers and MRI developers. A large `memsize_of`
does not include every referenced object, so use it to find candidates, then
follow the object graph with a heap profiler.

### Tune only after measuring

CRuby exposes environment variables for heap growth and GC parameters, but their
names and defaults are version-sensitive. Start with measurements:

- allocation rate by class and source location;
- live heap after a major collection;
- GC time as a fraction of wall time;
- old-generation growth;
- RSS versus live heap (fragmentation and native allocations).

A larger heap can reduce collection frequency while increasing pause time and
memory use. A smaller heap can increase GC time and hurt throughput. There is no
universal setting; record the change and the workload.

### Write a safe C extension boundary

A native extension should use the typed-data API for wrapped native structs and
mark every Ruby object it retains. If it stores references in memory the
collector cannot scan, it must mark them explicitly. If it stores object
addresses, it must use the movable-mark API and update references after
compaction, or pin the object.

The extension should also release the GVL only around work that does not touch
Ruby objects. Reacquiring the GVL is a safepoint where the collector can run, so
native code must not hold a raw Ruby pointer across that boundary without a
registered root or pin.

## Testing and debugging

- Reproduce with the same Ruby implementation, version and native gems as
  production.
- Run a memory profiler or heap dump for retention; do not infer a leak from RSS
  alone.
- Test a C extension under compaction if it stores object references.
- Exercise a fiber scheduler with a blocking read, sleep and cancellation.
- Measure CPU-bound scaling in separate processes; adding MRI threads will not
  use more cores for Ruby bytecode.
- Use `GC.stat` before and after a workload, and keep the workload repeatable.
- Check `GC.latest_gc_info` / `GC.latest_compact_info` for the current state and
  compaction result; the available keys are version-specific.

```bash
bundle exec ruby -Ilib test/performance/allocations.rb
bundle exec ruby -Ilib -e 'require "objspace"; puts ObjectSpace.memsize_of_all'
```

These commands are illustrative. No Ruby process was measured for this page.

## Security

- A C extension runs with the full privileges of the Ruby process. Treat it as
  native code, not as a safe plugin.
- Validate lengths, indexes and pointers at every native boundary. Ruby's GC
  does not make a C buffer bounds-safe.
- Do not expose `ObjectSpace` or GC internals through a network service.
- Do not load marshaled Ruby objects from untrusted input. This is an object
  construction boundary, not a safe data format.
- Keep native gems and their system libraries patched; a vulnerability in a
  codec or parser is reachable from Ruby.
- A fiber scheduler changes when code yields. Audit locks and shared state for
  interleaving that did not occur under blocking calls.

## Performance

The dominant costs are usually allocation rate, retained heap, query count and
I/O, not the interpreter loop alone.

- Reduce temporary objects in hot paths; prefer frozen strings and reusable
  buffers where the API permits.
- Avoid large intermediate arrays in `map`/`select` chains; use lazy enumeration
  only when it actually reduces work.
- Keep caches bounded and measure hit rate; an unbounded cache is a leak with a
  friendly name.
- Major GC cost grows with the live heap. Reducing retention often helps more
  than changing GC parameters.
- Compaction can reduce fragmentation but costs a major collection; do not run
  it on every request.
- CPU-bound Ruby needs processes or native code that releases the GVL. Threads
  help I/O, not Ruby execution.
- Fibers reduce stack and scheduling cost, not the cost of CPU work. A fiber
  that never yields blocks its thread.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| RSS grows while live heap is stable | Fragmentation or native allocations | Measure `memsize_of_all`, use a native profiler, consider compaction |
| Long GC pauses after a deploy | Large retained graph or a new cache | Bound the cache; inspect old-generation growth; measure major GC |
| Threads do not use multiple cores | MRI GVL and CPU-bound Ruby | Use processes or native code that releases the GVL |
| Fiber blocks other fibers | Unsupported blocking call or CPU loop | Use a scheduler-aware operation; add explicit yields |
| C extension crashes after compaction | Raw object address held without pinning/update | Use movable marking and update references, or pin |
| Object retained after request | Global cache, thread-local, closure or native reference | Trace allocations and inspect the retaining path |
| Different behaviour on JRuby | GVL assumptions and implementation differences | Re-test concurrency and memory on the deployed implementation |

## Verification

This page is documentation-only. No Ruby process, C extension or fiber
scheduler was run for this batch. To verify a real application:

1. Record the Ruby implementation, version, native gems and GC settings.
2. Measure allocation rate, live heap and GC time for a repeatable workload.
3. Run a heap or retention profiler for a suspected leak.
4. Test CPU scaling with processes and with threads.
5. Run the C extension under compaction and with its error paths exercised.
6. Test fiber concurrency with blocking I/O, timeouts and cancellation.

A `GC.stat` change is not proof of a fix until the workload and the user-visible
latency improve together.

## Sources

- Ruby GC: <https://docs.ruby-lang.org/en/master/GC.html>
- GC profiler: <https://docs.ruby-lang.org/en/master/GC/Profiler.html>
- ObjectSpace: <https://docs.ruby-lang.org/en/master/ObjectSpace.html>
- Instruction sequence: <https://docs.ruby-lang.org/en/master/RubyVM/InstructionSequence.html>
- Fiber: <https://docs.ruby-lang.org/en/master/Fiber.html>
- Fiber scheduler: <https://docs.ruby-lang.org/en/master/Fiber/Scheduler.html>
- CRuby GC design: <https://github.com/ruby/ruby/blob/master/gc/README.md>
- CRuby thread/GVL notes: <https://github.com/ruby/ruby/blob/master/thread.c>

## Related

- `references/languages/ruby/ruby.md` — object model, Bundler, Rails,
  concurrency practice and native extension usage.
- `references/languages/families/php-ruby.md` — shared PHP/Ruby process model
  and Linux deployment.
- `references/application-types/web/backend.md` — request handling, jobs,
  authentication and operations around a Ruby service.
- `references/engineering/performance/advanced-performance.md` — measurement,
  profiling and regression discipline.
