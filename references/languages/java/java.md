---
title: "Java: type model, virtual threads and production JVM engineering"
topic: "languages/java/java"
scope: "Java toolchain, generics and exceptions, virtual threads, JVM deployment, testing and native interop"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://docs.oracle.com/en/java/
  - https://dev.java/learn/
  - https://openjdk.org/jeps/444
  - https://docs.oracle.com/javase/specs/
related:
  - references/languages/families/java-kotlin.md
  - references/libraries/jvm/jvm.md
  - references/application-types/web/backend.md
---

# Java

Java is a statically typed, garbage-collected language whose bytecode runs on a JVM. Its long compatibility promise and
enormous library ecosystem make it a default choice for services, Android code, data tooling and long-lived enterprise
systems. This page covers the parts that decide whether a Java codebase is correct and operable: the generic type model,
exception boundaries, virtual threads, deployment, testing and native interop. JVM class loading, garbage collectors,
Gradle and Spring Boot basics are owned by `references/languages/families/java-kotlin.md`; this page does not repeat
them.

## When to use this page

- Designing a public Java API with generics, wildcards or checked exceptions.
- Moving blocking request handling to virtual threads, or diagnosing carrier
  thread pinning.
- Deciding where a Java service runs, how it is packaged, and what the runtime
  must be told at startup.
- Calling C, C++ or a native library through JNI or the Foreign Function and
  Memory API.
- Reviewing a change for deserialization, reflection, classpath or remote
  debugging risk.
- For JVM memory management and collector selection, read the family page. For
  Spring Boot application structure, read
  `references/application-types/web/backend.md`.

## The model

A Java source file is compiled to class files containing bytecode, a constant pool and metadata. The JVM loads classes
lazily, verifies them, and then executes them through an interpreter and JIT compilers. The language type system is
checked mostly at compile time, but two boundaries escape that check:

1. **Erasure.** Generic type arguments exist for the compiler, not for the
   runtime. `List<String>` and `List<Integer>` are both `List` at runtime. This
   is why you cannot create a generic array, catch a generic exception type, or
   overload on type arguments alone.
2. **Native and reflective boundaries.** JNI, serialization, reflection, method
   handles and bytecode generation can construct values or invoke members that
   the compiler never checked.

Java exceptions are checked or unchecked. A checked exception is part of the method contract; an unchecked exception
signals a programming or environment failure. The distinction is useful at API boundaries but harmful when every layer
wraps every failure in a new checked type. Define a small error model, translate at boundaries, and preserve the cause.

Virtual threads change the cost model for blocking code. A virtual thread is scheduled by the JDK onto a small pool of
carrier threads. When it blocks on a supported operation, it unmounts and frees the carrier. The programming model
remains thread-per-request: blocking code is allowed, but CPU-bound work still needs a bounded pool. Virtual threads are
not a replacement for backpressure; unbounded task creation can still exhaust sockets, database connections or memory.

## Working knowledge

### Project layout

A conventional Maven/Gradle tree keeps `src/main/java`, `src/main/resources` and `src/test/java` separate. Use modules
(`module-info.java`) only for strong encapsulation or a trimmed runtime image; keep the public package surface small and
domain types free of framework annotations.

### Generics: invariance, wildcards and erasure

Generic types are invariant by default: a `List<Integer>` is not a `List<Number>`, even though `Integer` extends
`Number`. Use a wildcard at the consumer boundary:

```java
static double sum(List<? extends Number> values) {
    double total = 0;
    for (Number value : values) total += value.doubleValue();
    return total;
}

static void addInts(List<? super Integer> target) {
    target.add(1);
    target.add(2);
}
```

The rule is commonly stated as PECS: producer `extends`, consumer `super`. A method that both reads and writes should
usually take an exact type parameter, not a wildcard.

Erasure has practical consequences:

- `new T[10]` is illegal; use `Array.newInstance(type, size)` or a collection.
- `instanceof List<String>` is illegal; only the raw `List` can be tested.
- Overloads that differ only by generic argument do not compile.
- A cast to a parameterized type is unchecked unless it is provably safe.

Do not suppress an unchecked warning without explaining the invariant that makes the cast safe. Put the suppression on
the smallest possible declaration.

### Exceptions that survive production

```java
try (var in = Files.newInputStream(path);
     var out = Files.newOutputStream(target)) {
    in.transferTo(out);
} catch (NoSuchFileException e) {
    throw new ConfigurationException("missing input: " + path, e);
}
```

Try-with-resources closes in reverse order and attaches close failures as suppressed exceptions. Log the full chain, not
only `e.getMessage()`.

Rules that prevent most exception bugs:

- Never catch `Exception` or `Throwable` in application code unless you are a
  top-level boundary that logs, maps and terminates the operation.
- Never swallow `InterruptedException`; restore the interrupt flag with
  `Thread.currentThread().interrupt()` and stop.
- Do not use exceptions for ordinary control flow in a hot loop.
- Do not include secrets or full request bodies in exception messages.
- Preserve the cause when translating: `new DomainException("...", cause)`.

### Virtual threads without pinning

```java
try (var executor = Executors.newVirtualThreadPerTaskExecutor()) {
    for (var id : ids) {
        executor.submit(() -> service.handle(id));
    }
}
```

This is illustrative, not an executed example. The executor must be closed so the application can terminate. In a
server, the framework or a shared executor owns the lifetime; do not create a new executor per request.

Common mistakes:

- **Pooling virtual threads.** They are cheap; a fixed pool recreates the
  platform-thread limit you were trying to remove.
- **Unbounded fan-out.** Use a `Semaphore` or a bounded queue to limit database
  connections and downstream concurrency.
- **Pinning.** A virtual thread blocked inside a `synchronized` block or a
  native call can hold its carrier. Prefer `ReentrantLock` around blocking
  sections, and measure pinning with JFR rather than guessing.
- **ThreadLocal caches.** Millions of virtual threads multiplied by a large
  `ThreadLocal` can retain memory. Prefer explicit request context or scoped
  values.

### Toolchain and deployment

```bash
java --version
javac --version
javac --release "$TARGET_RELEASE" ...
jdeps --multi-release <release> --ignore-missing-deps -summary app.jar
jar --describe-module --file app.jar
```

`--release` is not the same as `-source`/`-target`: it also restricts the platform API surface to the chosen release.
Compile against the oldest runtime you promise to support, and run tests on that runtime.

A deployable Java service needs more than a JAR:

| Artifact | What it proves | What it does not prove |
| --- | --- | --- |
| JAR | Classes and resources are packaged | Runtime dependencies, config or native libraries work |
| Fat JAR | Dependencies are bundled | Service-loader files merged correctly; image is minimal |
| `jlink` image | A runtime with selected modules | Third-party native libraries or reflection config |
| Container image | A repeatable filesystem and entry point | Graceful shutdown, memory limits or health behaviour |
| Native image | A platform-specific executable | Reflection, JNI, resources or dynamic proxies configured correctly |

Set the container memory limit before tuning the heap. A JVM that sees the container limit can size the heap from it; a
hard `-Xmx` larger than the limit gets the process killed by the kernel. Enable exit on out-of-memory only after you
have a supervisor that restarts the process and a log path that preserves the evidence.

### Native interop

Choose JNI for a stable high-performance boundary, the Foreign Function and Memory API for direct C calls (status is
release-dependent; verify the resolved JDK), or JNA for quick access with reflection overhead. Keep the native surface
narrow, convert to primitive arrays or direct buffers, never let a native exception unwind into Java, and confine FFM
segments to a scope. A native crash takes down the JVM; a Java exception does not.

## Testing and debugging

- Unit-test pure domain logic; use Testcontainers for real databases and brokers, because an in-memory substitute does
  not prove SQL, locking or driver behaviour.
- Test exception translation, including the cause chain, and virtual-thread code under a realistic concurrency limit.
- Use JFR for pinning, allocation and latency; use thread dumps for deadlocks.

```bash
./gradlew test
./gradlew test --tests 'com.acme.orders.*'
jcmd <pid> Thread.dump_to_file -format=json /tmp/threads.json
jcmd <pid> JFR.start duration=60s filename=/tmp/app.jfr
```

A green unit suite does not prove that the service starts with the production classpath, binds the configured port,
reaches the database, or shuts down on `SIGTERM`. Those are separate integration checks.

## Security

- Never deserialize untrusted Java serialized data. Prefer a schema-based format; if legacy serialization is
  unavoidable, use an allow-list and isolate the parser.
- Treat class names, method names and expressions from users as code execution attempts.
- Inspect the resolved classpath for shadowed versions, and bind JDWP to loopback or a private network only.
- Keep credentials out of committed `application.properties`; inject them from the environment or a secret manager.
- Use the platform's `javax.crypto` and TLS providers with published parameters; do not invent a protocol or reuse an IV.

## Performance

Measure with a stated workload and warm-up policy. JIT compilation makes the first requests unrepresentative. Report
percentiles, allocation rate, GC pause distribution and CPU time, not a single average. For virtual threads, measure
carrier-thread count and pinning, queue wait before a task starts, downstream pool saturation, and heap retained by
request context or `ThreadLocal`. Virtual threads improve blocking-I/O throughput when the downstream is bounded; they
do not improve CPU-bound throughput or make an unbounded queue safe.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `ClassCastException` at a generic boundary | Erasure plus an unchecked cast | Add a runtime type token or redesign the API; remove unsafe suppression |
| `UnsupportedClassVersionError` | Bytecode target newer than runtime | Compile with `--release` against the deployed runtime |
| `NoSuchMethodError` after a build | Conflicting dependency versions on the runtime classpath | Inspect the dependency graph and align versions |
| Virtual threads do not improve throughput | Downstream pool, lock or CPU is saturated | Measure queue and pool wait; bound concurrency; remove pinning |
| Requests hang after cancellation | Blocking call ignores interruption | Use interruptible APIs; restore the interrupt flag; add timeouts |
| Native library fails only on one OS | Wrong architecture, ABI or library path | Build per target, inspect with `file`/`ldd`/`dumpbin`, load by absolute path |

## Verification

This page is documentation-only. No snippet was compiled or executed for this batch. To verify a real project, run the
build with the project's wrapper, then start the packaged artifact with the production configuration and exercise the
actual endpoint. Confirm the runtime version with `java --version`, the bytecode target with `javap -verbose`, the
dependency graph with the build tool, and shutdown behaviour by sending `SIGTERM` and observing the termination log. On
Windows, repeat the service and path checks on a real Windows host; a Linux build is not evidence that the Windows
service wrapper works.

## Sources

- Java platform documentation: <https://docs.oracle.com/en/java/>
- Dev.java learning path: <https://dev.java/learn/>
- OpenJDK virtual threads JEP: <https://openjdk.org/jeps/444>
- Java Language and Virtual Machine Specifications: <https://docs.oracle.com/javase/specs/>

## Related

- `references/languages/families/java-kotlin.md` — JVM runtime, Gradle/Maven,
  Spring Boot and Kotlin basics that this page deliberately does not repeat.
- `references/libraries/jvm/jvm.md` — the wider JVM language and deployment
  ecosystem.
- `references/application-types/web/backend.md` — service architecture,
  authentication, API contracts and operational concerns around a Java service.
