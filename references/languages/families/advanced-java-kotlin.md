---
title: "Java and Kotlin at depth: JVM internals, concurrency and native deployment"
topic: "languages/families/advanced-java-kotlin"
scope: "How the JVM compiles, loads, collects and schedules Java and Kotlin code, and how to diagnose and deploy production systems on it"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.oracle.com/javase/specs/jvms/se21/html/index.html
  - https://openjdk.org/groups/hotspot/docs/HotSpotGlossary.html
  - https://docs.oracle.com/en/java/javase/21/gctuning/
  - https://kotlinlang.org/docs/coroutines-guide.html
  - https://kotlinlang.org/docs/flow.html
  - https://docs.oracle.com/en/java/javase/21/docs/api/jdk.jfr/module-summary.html
  - https://www.graalvm.org/latest/reference-manual/native-image/
related:
  - references/languages/csharp/advanced-dotnet.md
  - references/application-types/mobile/advanced-mobile.md
  - references/libraries/jvm/jvm.md
  - references/engineering/performance/performance.md
---

# Java and Kotlin at depth

Java and Kotlin compile to the same class-file format and run on the same
virtual machine, but production failures live below the source language: class
loading, JIT assumptions, heap shape, lock and park behaviour, thread scheduling
and native boundaries. For setup, syntax and framework selection, read
`references/languages/families/java-kotlin.md` and `references/libraries/jvm/jvm.md` first.

**Coverage level: 4 (specialist mastery).** The page supports runtime internals,
JIT/GC diagnosis, concurrency design, native interoperability and release
engineering. It does not enumerate every HotSpot flag; it teaches how to read
the runtime in front of you.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Version baseline and evidence](#version-baseline-and-evidence)
- [Class files, bytecode and verification](#class-files-bytecode-and-verification)
- [Loading, linking and modules](#loading-linking-and-modules)
- [JIT compilation](#jit-compilation)
- [Garbage collection](#garbage-collection)
- [Java concurrency and the memory model](#java-concurrency-and-the-memory-model)
- [Virtual threads](#virtual-threads)
- [Kotlin coroutines and reactive systems](#kotlin-coroutines-and-reactive-systems)
- [Native interoperability and images](#native-interoperability-and-images)
- [Desktop and Android architecture](#desktop-and-android-architecture)
- [Observability](#observability)
- [Build and dependency architecture](#build-and-dependency-architecture)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A JVM service has latency spikes, heap growth, thread leaks or unexplained CPU.
- You must choose a collector, heap shape or thread model and defend the choice.
- A Kotlin coroutine leaks, never cancels, or starves its dispatcher.
- Java or Kotlin crosses into C, C++, Rust or a native-image build.
- The build is green but the deployed artifact fails with linkage errors.
- Read `references/languages/families/advanced-multi-language.md` when the native boundary is the
  main design problem rather than an implementation detail.

## Version baseline and evidence

Examples target Java 21 (LTS) and Kotlin 2.x. A Java 21 probe compiled and ran
here (OpenJDK 21.0.13.1, G1) and printed `handle=49 virtual=42`; a pinning probe
with `-Djdk.tracePinnedThreads=full` printed `reason:MONITOR` for `Thread.sleep`
inside `synchronized`. Kotlin snippets were not compiled (no compiler installed).

```bash
java -version
java -XX:+PrintFlagsFinal -version | grep -E 'UseG1GC|MaxHeapSize|MaxGCPauseMillis'
jcmd <pid> VM.flags
```

`PrintFlagsFinal` is the authority for a running JDK. Defaults differ by vendor,
release and ergonomics based on CPU count and memory; never copy a flag value
from an article without reading it there.

## Class files, bytecode and verification

A class file starts with `0xCAFEBABE`, then versions (Java 21 emits major 65), a
constant pool, access flags, fields, methods and attributes. Method bodies are
stack-oriented `Code` instructions (`aload_0`, `invokedynamic`, `ireturn`);
descriptors encode types as `(ILjava/lang/String;)V` (`int, String -> void`).

`invokedynamic` defers linkage to a bootstrap method returning a `CallSite`.
Lambdas, string concatenation and some Kotlin constructs use it, which is why a
lambda is not an anonymous class and stack traces show synthetic `lambda$...`
frames. Verification is a static type and access check over stack-map frames; it
is not a sandbox and does not make native code safe. Do not disable it:
`-Xverify:none` and `-noverify` are deprecated diagnostic options. Compile with
`--release` and inspect with `javap -v -p`; the class major version is a minimum
runtime, not a suggestion.

Kotlin metadata is read only by Kotlin consumers: Java sees no nullability,
default parameters or suspend semantics, so design the Java-facing API with
`@JvmStatic`, `@JvmOverloads` and explicit nullability annotations.

## Loading, linking and modules

Loading finds bytes; linking verifies, prepares and optionally resolves;
initialisation runs `<clinit>`. Class identity is the pair (defining loader,
binary name). Two copies of `com.acme.Model` loaded by different loaders are
different types, the root cause of `ClassCastException` in plugin containers,
application servers and hot-reload systems.

The built-in loaders are bootstrap, platform and application. Normal delegation
is child to parent, so application classes cannot shadow JDK classes. A custom
loader that reverses delegation or caches classes creates duplicate types; make
that choice explicit. Diagnose with `-Xlog:class+load=info`,
`jcmd VM.classloader_stats` and `jdeps`.

JPMS replaces the flat path with named modules: `requires transitive` re-exports
a dependency, `exports` grants access, `opens` permits deep reflection, and
`uses`/`provides` wire services without class-path scanning. Split packages are
rejected; automatic modules derive a name from the manifest or file name, which
is not a contract. `jlink` needs a closed graph, so automatic modules may prevent
clean linking.

## JIT compilation

HotSpot interprets, profiles, then compiles hot methods with C1 or C2; the common
path is interpreter → level 3 (C1 with full profiling) → level 4 (C2). Methods can
be recompiled, inlined or deoptimised when an assumption becomes invalid.

```bash
java -XX:+PrintCompilation -jar app.jar | head -40
java -XX:+UnlockDiagnosticVMOptions -XX:+PrintInlining -version
java -XX:+UnlockDiagnosticVMOptions -XX:+LogCompilation -jar app.jar
```

`PrintCompilation` lines are `timestamp compileId attributes tier method (size)`.
Attributes include `%` (on-stack replacement), `s` (synchronized), `!` (exception
handlers), `b` (blocking) and `n` (native wrapper). Tier 1–3 are C1 variants; 4
is C2. Read the stream to see what actually became hot.

C2 inlines, performs escape analysis with scalar replacement and lock elision,
unrolls loops, vectorises, eliminates null and bounds checks, folds constants and
replaces `Math`, `String`, `Arrays` and concurrent primitives with intrinsics.
Escape analysis is not a guarantee: an object may still allocate because it
escapes through a virtual call, a lock or a debugger. Do not design around an
allocation being eliminated; measure it.

Deoptimisation is normal: an uncommon trap, class-hierarchy change or failed
speculation returns to the interpreter and may recompile. A benchmark measuring
the first second measures the interpreter and C1; use JMH for warm-up and forks
(not installed here, so no benchmark is claimed). For startup, consider
`-XX:TieredStopAtLevel=1`, class-data sharing or a native image.

## Garbage collection

Collectors share the generational hypothesis; they differ in how they find live
objects, compact and work concurrently.

| Collector | Flag | Profile | Use when | Avoid when |
| --- | --- | --- | --- | --- |
| Parallel | `-XX:+UseParallelGC` | Throughput, stop-the-world | Batch jobs tolerant of pauses | Interactive p99 targets |
| G1 | `-XX:+UseG1GC` (default since JDK 9) | Region-based, balanced | General services, roughly 4–32 GiB | Very small heaps |
| ZGC | `-XX:+UseZGC` | Concurrent, very short pauses | Large heaps, latency-sensitive services | CPU- or memory-constrained hosts |
| Shenandoah | `-XX:+UseShenandoahGC` | Concurrent compaction | Low pause with large heaps | JDK builds without it |

ZGC has a generational mode: opt-in in JDK 21 with `-XX:+ZGenerational`, default
in later releases; verify the pair on the JDK you ship. Shenandoah is present in
many OpenJDK builds but not all; confirm with
`java -XX:+UseShenandoahGC -version` before designing around it.

G1 treats objects larger than half a region as humongous and allocates them in
contiguous regions. Large arrays or buffers can create humongous pressure while
total heap use looks moderate; inspect region size and humongous events before
adding heap.

```bash
java -Xms4g -Xmx4g -XX:MaxGCPauseMillis=200 \
  -Xlog:gc*,gc+heap=info:file=/tmp/gc.log:time,uptime,level,tags -jar app.jar
jcmd <pid> GC.heap_info
jcmd <pid> GC.class_histogram
jcmd <pid> GC.heap_dump /tmp/app.hprof
```

Tune in this order: define the SLO (pause, throughput, footprint), measure,
remove retention and allocation waste, choose the collector matching heap and
SLO, then size the heap. `-Xms` equal to `-Xmx` avoids resize pauses at the cost
of committed memory. In a container, leave room outside the heap for metaspace,
code cache, thread stacks, direct buffers and native libraries;
`-XX:MaxRAMPercentage=75` is a starting point, not a guarantee.

Heap dumps contain credentials and personal data: restrict access, transfer
encrypted and delete them afterwards. In Eclipse MAT start from the dominator
tree and retained sizes. Class unloading requires a collector that performs it;
a `Metaspace` OOM after redeploys usually means a classloader leak, not a limit
that is too low.

## Java concurrency and the memory model

The Java Memory Model defines *happens-before*. The edges that matter are program
order, monitor unlock → later lock, volatile write → later read, thread start,
thread join and transitivity. Without an edge there is a data race, and the
model gives the program undefined behaviour even if one CPU appears to work.

`volatile` guarantees visibility and ordering for that field; it does not make
`count++` atomic. `synchronized` gives mutual exclusion and visibility but can pin
virtual threads in JDK 21. `Atomic*` and `VarHandle` give explicit atomic
operations; `LongAdder` reduces contention for hot counters.

Use `VarHandle` for CAS loops and acquire/release access: `getVolatile` plus
`compareAndSet` is the primitive pattern; `AtomicLong` is the ergonomic one. A CAS
loop can starve under contention, so measure before preferring it to a lock.

| Need | Primitive | Cost and caveat |
| --- | --- | --- |
| Mutual exclusion | `synchronized`, `ReentrantLock` | Locks can pin virtual threads in JDK 21 |
| Visibility and ordering | `volatile`, `VarHandle` acquire/release | No compound atomicity |
| Hot counter | `LongAdder`, `AtomicLong` | `LongAdder` trades instant accuracy for throughput |
| Composite atomic state | `VarHandle` CAS loop, `StampedLock` | CAS loops can starve under contention |
| Producer/consumer | `ArrayBlockingQueue` | Bounded queues provide backpressure |
| Task composition | `CompletableFuture`, `StructuredTaskScope` (preview in 21) | Supply an executor |

Safe publication matters as much as locking. A `final` field has special
initialisation guarantees; a mutable object shared through a static field without
synchronisation can be observed partially constructed. Prefer immutable records,
concurrent collections and explicit handoff through a blocking queue.

`CompletableFuture` callbacks run on the completing thread unless an executor is
supplied. Blocking in the common `ForkJoinPool` reduces parallelism for the whole
process; use it for CPU work only. False sharing between independent counters can
dominate a profile; `@Contended` pads fields, but applying it to application
classes requires `-XX:-RestrictContended`. Measure before adding it.

## Virtual threads

A virtual thread is a continuation scheduled onto a small carrier pool; blocking
I/O unmounts it. Virtual threads make thread-per-request designs affordable but
do not speed up CPU-bound work or remove the need for bounded concurrency.

```java
try (var executor = Executors.newVirtualThreadPerTaskExecutor()) {
    var futures = urls.stream().map(url -> executor.submit(() -> fetch(url))).toList();
    for (var future : futures) System.out.println(future.get());
}
```

Do not pool virtual threads. Create one per task and bound concurrency with a
`Semaphore` or bounded queue. Scheduler parallelism defaults to the processor
count; the `jdk.virtualThreadScheduler.*` properties exist, but raising them
rarely fixes pinning.

In JDK 21 a virtual thread pins its carrier inside a `synchronized` block that
blocks, in a native frame or during class initialisation. The host probe showed:

```text
VirtualThread[#19]/runnable@ForkJoinPool-1-worker-1 reason:MONITOR
    java.base/java.lang.VirtualThread.parkNanos(VirtualThread.java:635)
    Pin.lambda$main$0(Pin.java:6) <== monitors:1
```

Diagnose with `-Djdk.tracePinnedThreads=full` (JDK 21) or JFR park events.
Replace the monitor around the blocking call with `ReentrantLock`, keeping the
critical section short. JDK 24 removed this pinning case (JEP 491); re-test on
the JDK you ship. `StructuredTaskScope` and `ScopedValue` were preview in 21: use
them only on a verified JDK and never call preview code stable production design.

## Kotlin coroutines and reactive systems

A `suspend` function compiles to a method taking a `Continuation` and a
state-machine object. The compiler generates a `label`, spills locals into fields
across suspension points and returns the `COROUTINE_SUSPENDED` sentinel when it
suspends. Each suspension allocates or reuses a continuation and each resumption
goes through a dispatcher.

```kotlin
suspend fun loadDashboard(userId: String): Dashboard = coroutineScope {
    val profile = async(Dispatchers.IO) { repo.profile(userId) }
    val orders = async(Dispatchers.IO) { repo.orders(userId) }
    Dashboard(profile.await(), orders.await())
}
```

`Dispatchers.Default` is the CPU scheduler; `Dispatchers.IO` shares it with more
blocking threads (64 by default, or the core count if larger); `Dispatchers.Main`
needs a UI dependency; `Unconfined` is for tests. Structured concurrency is
enforced by the `Job` hierarchy: `coroutineScope` waits and propagates failure,
`supervisorScope` isolates siblings. A root `SupervisorJob` prevents one failure
from cancelling the scope but does not make failures disappear; handle them at
the root or at each `await`.

Cancellation is cooperative. A loop that never suspends and never checks
`isActive` cannot be cancelled. Use `ensureActive()`, `yield()` in CPU-heavy
sections and timeouts at the boundary. Never catch `CancellationException` and
continue; for cleanup during cancellation use `withContext(NonCancellable)`.

`Flow` is cold and sequential. `buffer` decouples producer and consumer,
`conflate` keeps the newest value, `collectLatest` cancels the previous body, and
`flatMapMerge`/`flatMapLatest` choose concurrency versus cancellation.
`StateFlow`/`SharedFlow` are hot; `stateIn(..., WhileSubscribed(5_000))` is the
Android pattern, and `flowOn` changes the upstream context only.

`runBlocking` is for `main` and tests only; on a server it blocks a platform
thread and defeats the dispatcher. For a virtual-thread executor, adapt it with
`asCoroutineDispatcher()` and close it with the application; for blocking JDBC,
keep `Dispatchers.IO` and size the pool and dispatcher together.

Reactive Streams invert the pull model: a subscriber requests `n` items and the
publisher must not exceed that demand. Reactor's `Mono` and `Flux` are lazy until
`subscribe`; `subscribeOn` affects subscription and the upstream source, while
`publishOn` affects downstream operators. Reactive code is not automatically
non-blocking: JDBC, `Thread.sleep` and file I/O block the caller; use R2DBC or a
bounded elastic scheduler and never block a `parallel()` worker. Backpressure
operators choose a policy, they do not create capacity. Use reactive for
streaming; for CRUD with blocking libraries, virtual threads are simpler.

## Native interoperability and images

JNI is the stable boundary. A `native` method receives a `JNIEnv*` valid only on
the current thread; local references die when the native frame returns, while
global references must be released explicitly. A C++ exception must never cross
into Java. After calling back into Java, check `ExceptionCheck`. Run tests with
`-Xcheck:jni`; a native crash kills the JVM.

| Boundary | Mechanism | Strength | Cost |
| --- | --- | --- | --- |
| JNI | `native` methods, `JNIEnv` | Stable, universal | Verbose, crash-prone, manual references |
| FFM API | `Linker`, `MemorySegment`, `Arena` | Safer lifetime and bounds | Finalised in JDK 22; preview in 21 |
| JNA | `Native.load`, interface mapping | Fast to write | Reflection and call overhead |
| Process | JSON/gRPC/stdio sidecar | Isolation, language freedom | Serialisation, lifecycle, packaging |
| WebAssembly | Wasm runtime | Sandboxed, portable | Boundary types, runtime startup |

The Foreign Function & Memory API was preview in JDK 21 and finalised in JDK 22
(JEP 454). A downcall handle is built from `SymbolLookup`, `FunctionDescriptor`
and `Linker`; memory is an `Arena`-owned `MemorySegment`, so lifetime is explicit
and out-of-bounds access is checked. `jextract` generates bindings from C headers.

GraalVM Native Image compiles ahead of time under a closed-world assumption.
Reflection, resources, dynamic proxies and JNI need metadata; the tracing agent
(`-agentlib:native-image-agent=config-output-dir=...`) records what a
representative run used. Build on the target OS and architecture, then test the
executable, not the JVM build. It improves startup and footprint but can reduce
peak throughput; benchmark the real workload. Agents and JVMTI tools may not work
on the executable, so plan observability for the artifact you ship.

Build the image with `native-image -jar app.jar app`, trim a runtime with
`jlink --add-modules ...`, and wrap a desktop app with
`jpackage --type deb|msi|app-image --runtime-image ...`.

## Desktop and Android architecture

JavaFX runs one application thread: mutate the scene graph only there,
`Platform.runLater` schedules work, and `Task`/`Service` move blocking work to
background threads. Virtualise large lists rather than creating thousands of
nodes. JavaFX is not part of the JDK since 11; declare OpenJFX modules and
package with `jlink`/`jpackage`. Swing's event dispatch thread imposes the same
confinement, with `SwingWorker` as the supported background mechanism.

Android is not HotSpot: class files become DEX for ART, and JFR/jlink/jpackage do
not apply. Compose or Views run on the main thread; process death requires saved
or reloadable state; Room and WorkManager cover persistence and deferrable work;
R8 needs keep rules; native code needs per-ABI builds. Read
`references/application-types/mobile/advanced-mobile.md` for that architecture and release path.

## Observability

JFR is the lowest-friction production recorder: it ships with the JDK and has low
overhead with bounded settings. Useful events include `jdk.GarbageCollection`,
`jdk.ExecutionSample`, `jdk.JavaMonitorEnter`, `jdk.ThreadPark`,
`jdk.ObjectAllocationInNewTLAB`, `jdk.SocketRead` and `jdk.ClassLoad`.

```bash
java -XX:StartFlightRecording=duration=60s,filename=/tmp/app.jfr,settings=profile -jar app.jar
jcmd <pid> JFR.start name=diag settings=profile duration=30s filename=/tmp/diag.jfr
jfr summary /tmp/diag.jfr
jfr print --events jdk.GarbageCollection,jdk.ExecutionSample /tmp/diag.jfr
jcmd <pid> Thread.print -l
jcmd <pid> VM.native_memory summary
```

Native Memory Tracking must be enabled at startup and adds overhead; it is
diagnostic, not a permanent default. A thread dump is a sample, not a timeline;
take three a few seconds apart before concluding a deadlock. Export heap,
non-heap, GC, thread and class counts, queue depth and latency percentiles, and
correlate logs through coroutine/reactive context, not a plain MDC.

## Build and dependency architecture

Use `java-library` for modules that expose types and `application` for the
runnable artifact. Put contract types in `api` and internals in
`implementation`; `api` leaks a dependency into consumers' compile class path
and turns a library upgrade into a breaking change. Pin the toolchain with
`java.toolchain.languageVersion`, centralise versions in a catalog, lock the
resolved graph and test a clean build before trusting configuration or build
caches.

Use a version catalog and dependency locking, and verify checksums. Toolchains
select a JDK but need a resolver plugin to auto-provision, so CI should install
it explicitly. Configuration and build caches expose build-script bugs; test a
clean build. Maven equivalents are an imported BOM, `maven-enforcer-plugin`,
`dependency:analyze` and `project.build.outputTimestamp`. Neither Gradle nor
Maven ran here; these snippets are configuration, not evidence.

## Failure modes

| Symptom | First check | Likely cause | Fix |
| --- | --- | --- | --- |
| `Metaspace` OOM after redeploys | `jcmd VM.metaspace`, class histogram | Classloader leak: static state, ThreadLocal, JDBC driver | Remove the reference; restart is mitigation |
| `unable to create native thread` | Thread dump, count by name | Unbounded executor or leaked pools | Bound pools, close executors, virtual threads |
| Virtual threads stall, CPU low | Pin trace, JFR park events | `synchronized` around blocking I/O, native frame | Use `ReentrantLock`, move the native call |
| GC pauses dominate | GC log, allocation profile | Allocation rate, humongous objects, live set | Reduce allocation, fix retention, resize |
| `NoSuchMethodError` at runtime | `dependencyInsight`, `jdeps` | Duplicate versions, shaded classes | Align via BOM/constraint |
| Container exits 137 | cgroup limit, NMT | Heap plus native memory above the limit | Lower heap, cap buffers, raise the limit |

## Verification

A JVM change is verified when a runtime observation matches the claim, not when
the build is green.

```bash
java -XX:+PrintFlagsFinal -version | grep -E 'UseG1GC|MaxHeapSize|MaxGCPauseMillis'
javap -classpath out -v -p com.acme.App | grep 'major version'
jdeps --multi-release 21 --print-module-deps app.jar
java -jar build/libs/app.jar --self-test
jcmd <pid> JFR.start name=verify settings=profile duration=30s filename=/tmp/verify.jfr
jfr summary /tmp/verify.jfr
jcmd <pid> Thread.print -l | grep -A3 'BLOCKED'
```

Compare p50/p99 latency, throughput and CPU at the same load and warm-up. For a
virtual-thread change, show that pin traces are gone and concurrency is bounded.
For a native boundary, run with `-Xcheck:jni` and exercise the error path. For a
native image, test reflection and resources on the executable, on the target OS.
A green build or class-path test is not evidence that the packaged app runs.

## Sources

- JVM Specification, Java SE 21: <https://docs.oracle.com/javase/specs/jvms/se21/html/index.html>
- HotSpot glossary: <https://openjdk.org/groups/hotspot/docs/HotSpotGlossary.html>
- HotSpot garbage collection tuning guide: <https://docs.oracle.com/en/java/javase/21/gctuning/>
- Kotlin coroutines guide: <https://kotlinlang.org/docs/coroutines-guide.html>
- Kotlin Flow: <https://kotlinlang.org/docs/flow.html>
- JFR API, JDK 21: <https://docs.oracle.com/en/java/javase/21/docs/api/jdk.jfr/module-summary.html>
- GraalVM Native Image: <https://www.graalvm.org/latest/reference-manual/native-image/>

## Related

- `references/libraries/jvm/jvm.md` — JVM languages, frameworks and deployment.
- `references/languages/csharp/advanced-dotnet.md` — the comparable managed-runtime model.
- `references/application-types/mobile/advanced-mobile.md` — Android/Kotlin architecture and release.
- `references/engineering/performance/performance.md` — measurement discipline for warm-up and
  percentile claims.
