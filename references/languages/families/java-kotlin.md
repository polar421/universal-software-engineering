---
title: "Java and Kotlin: JVM runtime, build, services and Android"
topic: "languages/families/java-kotlin"
scope: "How the JVM executes code, how to build and package Java and Kotlin projects, and where the two languages diverge in practice"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://docs.oracle.com/en/java/
  - https://kotlinlang.org/docs/home.html
  - https://docs.gradle.org/current/userguide/userguide.html
  - https://spring.io/projects/spring-boot
  - https://junit.org/junit5/
  - https://openjdk.org/
related:
  - references/languages/families/jvm-scala-groovy.md
  - references/languages/csharp/csharp-dotnet.md
  - references/application-types/mobile/mobile.md
  - references/platforms/linux/linux.md
---

# Java and Kotlin

Java and Kotlin share a runtime and an ecosystem, but not a design philosophy.
Java optimises for long-term compatibility and a very large library surface;
Kotlin optimises for concise, null-safe code and coroutines while remaining
fully interoperable with Java. The JVM underneath provides the same class
loading, JIT compilation, garbage collection and observability tools for both.
Most production problems are therefore build, memory, dependency or
concurrency problems rather than language problems.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The JVM model](#the-jvm-model)
- [Installing a JDK](#installing-a-jdk)
- [Build systems and project layout](#build-systems-and-project-layout)
- [Java that matters in real code](#java-that-matters-in-real-code)
- [Kotlin that matters in real code](#kotlin-that-matters-in-real-code)
- [Coroutines and concurrency](#coroutines-and-concurrency)
- [Services with Spring Boot](#services-with-spring-boot)
- [Packaging and deployment](#packaging-and-deployment)
- [Linux and Windows differences](#linux-and-windows-differences)
- [Testing and diagnostics](#testing-and-diagnostics)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Setting up or repairing a Gradle or Maven build, especially dependency
  conflicts and toolchain selection.
- Writing a Spring Boot service, a Ktor/Quarkus service or a JVM CLI.
- Diagnosing heap growth, GC pauses, thread leaks or class-loading errors.
- Choosing between Java and Kotlin for a new module, or mixing them safely.
- For Android specifics read `references/application-types/mobile/mobile.md`; for Scala and Groovy
  read `references/languages/families/jvm-scala-groovy.md`.

## The JVM model

Source compiles to bytecode in `.class` files, packaged into a JAR. The JVM
loads classes lazily through class loaders, verifies bytecode, interprets first,
then JIT-compiles hot methods with C1 (fast, low optimisation) and C2
(optimised, slower to compile). This is why a JVM service often gets faster in
the first minute and why startup benchmarks must state the warm-up policy.

Memory is divided into heap (young generation Eden/survivor, old generation),
metaspace (class metadata), code cache, thread stacks and direct buffers. The
collector is chosen at startup:

| Collector | Flag | Strength | Cost |
| --- | --- | --- | --- |
| G1 | default | Balanced, predictable pauses | Not the lowest latency at very large heaps |
| ZGC | `-XX:+UseZGC` | Sub-millisecond pauses, large heaps | More memory and CPU headroom |
| Shenandoah | `-XX:+UseShenandoahGC` | Low pauses, available in many distributions | Not universal across vendors |
| Parallel | `-XX:+UseParallelGC` | Throughput on batch jobs | Long pauses |

Do not tune the GC before measuring. Enable unified logging and JFR first:

```bash
java -Xlog:gc*:file=/tmp/gc.log:time,uptime,level,tags -jar app.jar
java -XX:StartFlightRecording=filename=/tmp/app.jfr,duration=60s -jar app.jar
jcmd <pid> GC.heap_info
jcmd <pid> Thread.print
```

`OutOfMemoryError: Java heap space` means live objects exceed the heap;
`Metaspace` means class metadata growth (often repeated class loading or
generated proxies); `Direct buffer memory` means NIO buffers outside the heap.
Raising `-Xmx` treats the symptom, not the retention.

## Installing a JDK

Use a distribution with a clear support policy (Temurin, Corretto, Microsoft
OpenJDK, Zulu, or the distribution's OpenJDK). Recent LTS lines include 17, 21
and 25; confirm your vendor's support window rather than assuming "latest" is
LTS.

```bash
# Arch / CachyOS
sudo pacman -S jdk-openjdk

# Fedora
sudo dnf install java-21-openjdk-devel

# Debian / Ubuntu
sudo apt install openjdk-21-jdk

# Windows (PowerShell) - search first, IDs vary by vendor
winget search OpenJDK
winget install EclipseAdoptium.Temurin.21.JDK

# Per-project version management (Linux, macOS, WSL, Git Bash)
curl -s "https://get.sdkman.io" | bash
sdk list java
sdk install java 21.0.5-tem
sdk use java 21.0.5-tem
```

Verify the actual runtime, not the `JAVA_HOME` shell variable:

```bash
java -version
javac -version
echo "$JAVA_HOME"
```

Multiple JDKs on one machine is normal. Pin the build with Gradle toolchains or
Maven's `maven.compiler.release`, and pin the runtime in the container image.
A build that compiles with JDK 25 and runs on JDK 17 fails on missing APIs;
`--release 17` makes the compiler reject them at build time.

## Build systems and project layout

Gradle is the default for new Kotlin and Android work; Maven remains common in
enterprise Java. Both support reproducible builds, but only if versions are
pinned and timestamps are controlled.

A Gradle Kotlin DSL project:

```text
settings.gradle.kts
build.gradle.kts
gradle/libs.versions.toml
gradle/wrapper/gradle-wrapper.properties
gradlew, gradlew.bat
src/main/kotlin/com/acme/App.kt
src/main/resources/
src/test/kotlin/com/acme/AppTest.kt
```

```kotlin
// build.gradle.kts
plugins {
    kotlin("jvm") version "2.2.0"   // use the version the project resolves
    application
}

kotlin { jvmToolchain(21) }

repositories { mavenCentral() }

dependencies {
    implementation("io.ktor:ktor-server-core:3.2.0")
    testImplementation(kotlin("test"))
    testImplementation("org.junit.jupiter:junit-jupiter:5.13.0")
}

application { mainClass.set("com.acme.AppKt") }

tasks.test { useJUnitPlatform() }
```

The wrapper is part of the repository. Run `./gradlew`, never the machine's
`gradle`, so every developer and CI job uses the same version. The same rule
applies to Maven's `./mvnw`. Dependency and plugin versions in the example are
illustrative: resolve the versions the project actually uses, and do not copy a
number from a tutorial into a build file without checking the registry.

Use a version catalog (`gradle/libs.versions.toml`) for multi-module builds:
one place for versions, typed accessors in build scripts, and no version drift
between modules.

```bash
./gradlew dependencies --configuration runtimeClasspath
./gradlew dependencyInsight --dependency jackson-databind --configuration runtimeClasspath
./gradlew build --scan
```

Dependency conflicts on the JVM are resolved by "nearest wins" (Gradle) or
"first declaration wins" (Maven), not by semver. Two libraries requesting
different major versions of the same artifact can produce `NoSuchMethodError`
at runtime with a perfectly green build. Inspect the resolved graph, then use
platform/BOM constraints or explicit `resolutionStrategy` rules.

## Java that matters in real code

**Records** are immutable data carriers with generated accessors, `equals`,
`hashCode` and `toString`:

```java
public record Money(long cents, String currency) {
    public Money {
        if (cents < 0) throw new IllegalArgumentException("negative");
        Objects.requireNonNull(currency);
    }
}
```

**Sealed interfaces and pattern matching** make closed hierarchies explicit:

```java
sealed interface Shape permits Circle, Square {}
record Circle(double r) implements Shape {}
record Square(double side) implements Shape {}

static double area(Shape shape) {
    return switch (shape) {
        case Circle c -> Math.PI * c.r() * c.r();
        case Square s -> s.side() * s.side();
    };
}
```

**Virtual threads** (stable in recent LTS releases) make blocking I/O cheap by
scheduling many virtual threads onto a small carrier pool:

```java
try (var executor = Executors.newVirtualThreadPerTaskExecutor()) {
    var futures = urls.stream()
        .map(url -> executor.submit(() -> fetch(url)))
        .toList();
    for (var future : futures) System.out.println(future.get());
}
```

Virtual threads do not make CPU-bound work faster, and they punish code that
pins the carrier thread: `synchronized` blocks around blocking I/O, native
methods, or thread-local-heavy libraries. Prefer `ReentrantLock` in code that
blocks inside a virtual thread.

**Optional** is a return type for "may be absent", not a general-purpose null
replacement. Do not use it for fields, parameters or collections; do not call
`get()` without a check.

## Kotlin that matters in real code

Kotlin's type system distinguishes `String` from `String?`. The compiler forces
you to handle null at the boundary, but Java interop reintroduces *platform
types* (`String!`) whose nullability is unknown. Annotate Java APIs with
`@Nullable`/`@NonNull` or wrap them immediately.

```kotlin
sealed interface Result<out T> {
    data class Ok<T>(val value: T) : Result<T>
    data class Err(val error: Throwable) : Result<Nothing>
}

fun parsePort(raw: String?): Result<Int> =
    raw?.toIntOrNull()
        ?.takeIf { it in 1..65535 }
        ?.let { Result.Ok(it) }
        ?: Result.Err(IllegalArgumentException("invalid port: $raw"))
```

Kotlin idioms that prevent bugs:

- `data class` for value semantics, `sealed` for closed unions, `value class` for
  typed wrappers without allocation in many positions.
- Extension functions for local helpers; do not use them to fake methods on
  types you do not own in public API without documenting the import.
- `use { }` for `Closeable`, `runCatching` only where you will inspect the
  failure (it catches `Throwable`, including cancellation).
- `@JvmStatic`, `@JvmOverloads`, `@JvmName` and `@file:JvmName` when Java callers
  matter. Kotlin's default parameters do not exist in Java bytecode without
  `@JvmOverloads`.

## Coroutines and concurrency

Kotlin coroutines are suspending functions scheduled by dispatchers. Structured
concurrency is the point: a parent scope waits for its children, and cancelling
the parent cancels them.

```kotlin
suspend fun loadDashboard(userId: String): Dashboard = coroutineScope {
    val profile = async(Dispatchers.IO) { repo.profile(userId) }
    val orders = async(Dispatchers.IO) { repo.orders(userId) }
    Dashboard(profile.await(), orders.await())
}
```

Rules:

- Never call `runBlocking` in a server request path. It blocks a thread and
  defeats the dispatcher. It is acceptable in `main` and in tests that must
  bridge blocking APIs.
- `Dispatchers.IO` is for blocking I/O; `Dispatchers.Default` for CPU work.
  Moving CPU work to `IO` does not make it parallel beyond the pool.
- Cancellation is cooperative. A `while (true)` loop that never suspends and
  never checks `isActive` cannot be cancelled.
- `withTimeout` throws `TimeoutCancellationException`; catch it at the boundary
  if a timeout is a normal outcome, and never swallow `CancellationException`.
- `GlobalScope` leaks work. Use an application-scoped `CoroutineScope` with a
  `SupervisorJob` and shut it down on application stop.

Java's `CompletableFuture` and Kotlin coroutines interoperate through
`kotlinx-coroutines-jdk8`; do not mix them casually in the same layer.

## Services with Spring Boot

Spring Boot's value is auto-configuration and a consistent programming model.
Its cost is a large runtime graph and startup time, which matters for
serverless and CLI tools.

```java
@SpringBootApplication
public class App {
    public static void main(String[] args) {
        SpringApplication.run(App.class, args);
    }
}

@RestController
@RequestMapping("/orders")
class OrderController {
    private final OrderService service;

    OrderController(OrderService service) { this.service = service; }

    @GetMapping("/{id}")
    ResponseEntity<Order> get(@PathVariable long id) {
        return service.find(id)
            .map(ResponseEntity::ok)
            .orElseGet(() -> ResponseEntity.notFound().build());
    }
}
```

Use constructor injection, `@ConfigurationProperties` for typed configuration,
and profiles only for environment differences, not for behaviour forks that
tests never exercise. Validate configuration at startup so a missing environment
variable fails the deploy immediately rather than on the first request.

For lighter services, Ktor, Quarkus and Micronaut are reasonable; Quarkus and
Micronaut optimise build-time wiring and native images, Ktor is a Kotlin-first
HTTP toolkit. Choose based on startup, native-image support and team knowledge,
not on benchmark headlines.

## Packaging and deployment

| Artifact | Command | Use |
| --- | --- | --- |
| Plain JAR | `./gradlew jar` | Libraries; not runnable without a classpath |
| Fat/uber JAR | `./gradlew shadowJar` or Spring Boot `bootJar` | Simple service deployment |
| `jlink` runtime | `jlink --add-modules ...` | Trimmed runtime for a known module set |
| `jpackage` | `jpackage --type deb` / `--type msi` / `--type app-image` | Desktop app installers with a bundled runtime |
| Native image | GraalVM `native-image` | Fast startup, low memory; reflection config required |
| Container | Multi-stage Dockerfile | The normal server deployment unit |

A multi-stage container build keeps the JDK out of the final image:

```dockerfile
FROM eclipse-temurin:21-jdk AS build
WORKDIR /src
COPY . .
RUN ./gradlew --no-daemon bootJar

FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /src/build/libs/app.jar app.jar
RUN useradd --system --uid 10001 app
USER app
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75", "-jar", "/app/app.jar"]
```

`-XX:MaxRAMPercentage` respects container limits; a hard `-Xmx` that exceeds the
container memory gets the process OOM-killed by the kernel, not by the JVM.
Set `-XX:+ExitOnOutOfMemoryError` in containers so the orchestrator restarts a
dead process instead of a zombie that cannot serve.

## Linux and Windows differences

| Area | Linux | Windows |
| --- | --- | --- |
| Signals | `SIGTERM` for graceful shutdown (`Runtime.addShutdownHook`) | Console CTRL events; services need a service wrapper |
| Paths | Case-sensitive, `/`, no drive letters | Case-insensitive by default, `\`, drive letters |
| Line endings | `\n` | `\r\n`; text-mode streams can translate |
| File locks | Advisory `flock`/`fcntl`; deletion of open files allowed | Mandatory sharing rules; open files often cannot be deleted |
| Native libs | `lib*.so`, `java.library.path`, `LD_LIBRARY_PATH` | `*.dll`, `PATH`, `System.loadLibrary` |
| Running as a service | systemd unit with `Restart=on-failure` | WinSW, NSSM, or a native service wrapper |
| Default charset | UTF-8 on modern JVMs | UTF-8 on modern JVMs, but legacy code may assume the platform charset |
| Firewall/ports | `ufw`/`firewalld`/nftables | Windows Defender Firewall rules per profile |

Always specify `StandardCharsets.UTF_8` when reading or writing text across
platforms, and never rely on `File.separator` being `/`. Use `Path.of(...)` and
`Files` APIs.

## Testing and diagnostics

JUnit 5 is the baseline; AssertJ for readable assertions, Mockito for
collaborators, Testcontainers for real databases and brokers. Kotlin projects
often use Kotest or kotlin.test on top of JUnit.

```bash
./gradlew test
./gradlew test --tests "com.acme.OrderServiceTest"
./gradlew jacocoTestReport
```

Diagnostic tools, all shipped with the JDK unless noted:

```bash
jps -lv                       # JVM processes
jstack <pid>                  # thread dump; look for BLOCKED and deadlocks
jmap -histo:live <pid>        # live object histogram
jcmd <pid> VM.flags           # effective flags
jcmd <pid> JFR.start duration=60s filename=/tmp/app.jfr
```

For CPU profiling, async-profiler produces flame graphs with low overhead and
does not require a commercial tool. For allocation pressure, JFR's
`jdk.ObjectAllocationInNewTLAB` and `jdk.ObjectAllocationOutsideTLAB` events are
usually enough to find the hot allocation site.

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | Any current JDK; `jpackage` produces deb/rpm; containers need `-XX:MaxRAMPercentage`. |
| Windows | JDK per vendor; `jpackage` produces MSI/EXE; services via WinSW or a wrapper. |
| Cross-compilation | Bytecode is portable; `jpackage` and GraalVM native images are platform-specific and run on the target. |
| Packaging | Fat/assembly jar, `jlink` runtime image, `jpackage` installer, container image. |
| Security | Deserialization filters, Spring Security, dependency CVE scanning, `keytool` keystores. |
| Debugging | JFR, async-profiler, heap dumps, `jdb`; remote JDWP only on trusted networks. |

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `NoClassDefFoundError` / `NoSuchMethodError` at runtime | Dependency conflict or missing runtime scope | Inspect the resolved graph; align versions; check `runtimeOnly` |
| `ClassNotFoundException` only in a fat JAR | Service loader files overwritten during shading | Use a merger for `META-INF/services`; avoid naive uber-JARs |
| Build passes, app fails on older JVM | Compiled against newer APIs | `--release` / Gradle toolchain targeting the deployed JDK |
| Heap grows until OOM | Retention (caches, listeners, ThreadLocal, static collections) | Heap dump, dominator tree, fix the reference |
| Long GC pauses | Heap too large for the collector or allocation rate too high | Try ZGC/region sizing, reduce allocation, then tune |
| Container killed with exit 137 | Heap plus metaspace exceeds container limit | `MaxRAMPercentage`, explicit `-Xmx`, memory limit review |
| `UnsupportedClassVersionError` | Runtime older than bytecode target | Align `targetCompatibility` and base image |
| Coroutine hang | `runBlocking` in a request path or non-cooperative cancellation | Remove blocking; check `isActive`; add timeouts |
| Spring starts slowly in serverless | Full context and classpath scanning | Lazy initialization, narrower context, native image or another framework |

## Verification

```bash
./gradlew clean build
java -jar build/libs/app.jar --server.port=8080 &
curl -fsS http://127.0.0.1:8080/actuator/health
jcmd <pid> Thread.print | head -40
kill -TERM <pid>
```

For a container image, run it with a memory limit and confirm the process stays
alive under load, honours `SIGTERM`, and logs the shutdown sequence. For a
desktop `jpackage` artifact, install it on a clean VM, launch it, and uninstall
it; the bundled runtime is the part most likely to be missing a module.

## Sources

- Java platform documentation: <https://docs.oracle.com/en/java/>
- OpenJDK: <https://openjdk.org/>
- Kotlin documentation: <https://kotlinlang.org/docs/home.html>
- Gradle user manual: <https://docs.gradle.org/current/userguide/userguide.html>
- Spring Boot: <https://spring.io/projects/spring-boot>
- JUnit 5: <https://junit.org/junit5/>

## Related

- `references/languages/families/jvm-scala-groovy.md` — Scala and Groovy on the same
  runtime, including sbt and Gradle build logic.
- `references/application-types/mobile/mobile.md` — Android project structure, emulators, signing
  and store submission.
- `references/platforms/linux/linux.md` — systemd, permissions and packaging
  for JVM services on Linux.
- `references/engineering/performance/performance.md` — measurement discipline that applies to
  JVM warm-up, GC and throughput claims.
