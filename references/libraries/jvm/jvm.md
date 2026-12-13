---
title: "JVM ecosystem: one runtime, many languages, one deployment model"
topic: "libraries/jvm/jvm"
scope: "How the JVM executes code, how Java, Kotlin, Scala, Groovy and other JVM languages differ, and how to build, diagnose, package and deploy JVM applications"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.oracle.com/javase/specs/jvms/se21/html/index.html
  - https://openjdk.org/groups/hotspot/
  - https://docs.gradle.org/current/userguide/java_plugin.html
  - https://maven.apache.org/guides/
  - https://quarkus.io/guides/
  - https://www.graalvm.org/latest/reference-manual/native-image/
related:
  - references/languages/families/java-kotlin.md
  - references/engineering/tooling/build-systems.md
  - references/application-types/mobile/mobile.md
---

# JVM ecosystem

The JVM is a specification with several implementations: OpenJDK, Oracle JDK, Eclipse Temurin, Amazon Corretto and Azul Zulu among them. Java, Kotlin, Scala, Groovy and Clojure compile to the same class-file format, so they share one runtime, observability toolchain and deployment model. They do not share source semantics: Kotlin nullability and Scala implicits disappear at the Java boundary.

This page covers execution, language choice, builds, frameworks, native compilation and deployment. For Java/Kotlin syntax, read `references/languages/families/java-kotlin.md`.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Class files and bytecode](#class-files-and-bytecode)
- [Class loading and JPMS](#class-loading-and-jpms)
- [JIT and garbage collection](#jit-and-garbage-collection)
- [Choosing a JVM language](#choosing-a-jvm-language)
- [Gradle and Maven](#gradle-and-maven)
- [Frameworks](#frameworks)
- [JavaFX and Android](#javafx-and-android)
- [GraalVM native image](#graalvm-native-image)
- [Diagnostics](#diagnostics)
- [Testing](#testing)
- [Packaging and deployment](#packaging-and-deployment)
- [Failure modes](#failure-modes)

## When to use this page

- Starting a JVM service, desktop tool or data application.
- Choosing between Java, Kotlin, Scala, Groovy or a niche JVM language.
- Diagnosing classpath, module, GC, memory or native-library failures.
- Choosing between a fat JAR, custom runtime, native image and container.
- Porting a JVM service to Linux or Windows and fixing its launch contract.

For build-system internals read `references/engineering/tooling/build-systems.md`; for Android packaging read `references/application-types/mobile/mobile.md`.

## Class files and bytecode

A class file starts with `0xCAFEBABE`, then versions, a constant pool, access flags, fields, methods and attributes. A method's `Code` attribute holds stack-oriented bytecode such as `aload_0`, `invokevirtual` and `ireturn`. Verification checks type safety and access rules before the class is used.

```bash
javac -d out src/main/java/com/example/App.java
javap -classpath out -c -p com.example.App
```

The class-file major version sets the minimum runtime. A class compiled by a newer JDK fails on an older JRE with `UnsupportedClassVersionError`; compile with `javac --release 21` (or the deployment target) when compatibility matters. Verification is not a sandbox: a JVM process has the host permissions of its user.

Kotlin, Scala and Groovy add metadata their compilers understand. Java sees the classes but not the source guarantees, so publish Java-friendly APIs deliberately.

## Class loading and JPMS

The class path is flat; the first matching class wins. A class is identified by its binary name *and* its defining loader. Two copies loaded by different loaders are different types, which explains `ClassCastException` in plugin systems and application servers. The bootstrap loader loads core runtime classes, the platform loader loads other JDK modules, and the application loader loads the class path or module path.

The Java Platform Module System replaces the flat path with named modules:

```java
// src/main/java/module-info.java
module com.example.app {
    requires java.logging;
    exports com.example.api;
    opens com.example.model to com.fasterxml.jackson.databind;
    uses com.example.spi.Plugin;
    provides com.example.spi.Plugin with com.example.internal.DefaultPlugin;
}
```

```bash
javac -d mods/com.example.app $(find src/main/java -name '*.java')
java --module-path mods -m com.example.app/com.example.App
```

`exports` grants compile-time and runtime access; `opens` is for deep reflection by frameworks such as Jackson, Hibernate and Spring. A JAR without `module-info.class` becomes an automatic module whose name comes from its manifest or file name; do not depend on that name. Split packages across named modules are rejected. Do not mix class path and module path for the same dependency without knowing which wins.

JPMS is optional for an application but required for a reliable `jlink` image.

## JIT and garbage collection

HotSpot interprets bytecode, profiles it, then compiles hot methods with C1 and later C2. Code can be deoptimised when an assumption becomes invalid, so a benchmark that warms only one path misleads. Measure before tuning; the useful levers are heap size, collector, container awareness and allocation rate.

| Collector | Best fit | Trade-off |
| --- | --- | --- |
| Serial | Small heaps, single-CPU tools | Stop-the-world pauses |
| Parallel | Throughput batch jobs | Longer pauses on large heaps |
| G1 | Default general-purpose server collector | More overhead on tiny heaps |
| ZGC | Very large heaps, low pause | Higher CPU/memory overhead |
| Shenandoah | Low pauses on large heaps | JDK-build dependent |

```bash
java -XX:+UseG1GC -Xms2g -Xmx2g -jar app.jar
java -XX:+UseZGC -Xmx16g -jar app.jar
java -XX:+UseShenandoahGC -Xmx16g -jar app.jar
```

In a container, leave room for metaspace, code cache, thread stacks, direct buffers and native libraries. A 512 MiB container with a 512 MiB heap is killed by the OOM killer, not by a Java `OutOfMemoryError`.

```bash
jcmd <pid> GC.heap_info
jcmd <pid> GC.class_histogram
jcmd <pid> GC.heap_dump /tmp/app.hprof
```

## Choosing a JVM language

| Language | Strength | Interop reality | Main risk |
| --- | --- | --- | --- |
| Java | Stable, explicit, strongest tooling | JVM baseline | Verbosity |
| Kotlin | Null safety, coroutines, Android, multiplatform | Excellent Java interop | Gradle/compiler coupling |
| Scala | Advanced types, FP/OO hybrid, Spark | Collections and implicits differ | Compile times, binary fragility |
| Groovy | Dynamic scripting, Gradle DSL, Spock | Very good Java interop | Runtime-only errors |
| Clojure | Immutable data, REPL-driven work | Calls Java freely | Hiring, startup/interop friction |
| JRuby | Ruby on the JVM | Java integration from Ruby | Gem and native-extension gaps |
| Jython | Python syntax on the JVM | Java integration from Python | Python 2-era; verify maintenance |
| Frege | Haskell-like purity on the JVM | Compiles to bytecode | Tiny community |
| Eta | Haskell on the JVM | JVM backend for Haskell-style code | Limited activity; verify first |

Choose Java when team and ecosystem stability dominate. Choose Kotlin for Android, coroutines or modern service style. Choose Scala when its type system or Spark is the real constraint. Use Groovy for Gradle logic, Spock or small scripts, not as the core of a large service. Treat JRuby, Jython, Frege and Eta as specialized or legacy bets and check release activity, supported JDKs and library compatibility before committing.

## Gradle and Maven

Both use the same conventional layout:

```text
example/
├── settings.gradle.kts
├── build.gradle.kts
├── gradlew
├── gradle/wrapper/
└── src/
    ├── main/java/com/example/App.java
    ├── main/resources/application.properties
    └── test/java/com/example/AppTest.java
```

A complete small Gradle build:

```kotlin
// settings.gradle.kts
rootProject.name = "example"

// build.gradle.kts
plugins { application }
repositories { mavenCentral() }
dependencies {
    testImplementation(platform("org.junit:junit-bom:5.11.4"))
    testImplementation("org.junit.jupiter:junit-jupiter")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}
java { toolchain { languageVersion = JavaLanguageVersion.of(21) } }
application { mainClass = "com.example.App" }
tasks.test { useJUnitPlatform() }
```

```java
// src/main/java/com/example/App.java
package com.example;

public final class App {
    public static void main(String[] args) {
        System.out.println(greeting(args.length == 0 ? "world" : args[0]));
    }

    static String greeting(String name) {
        return "hello, " + name;
    }
}
```

```java
// src/test/java/com/example/AppTest.java
package com.example;

import static org.junit.jupiter.api.Assertions.assertEquals;
import org.junit.jupiter.api.Test;

class AppTest {
    @Test
    void greetsByName() {
        assertEquals("hello, Ada", App.greeting("Ada"));
    }
}
```

```bash
gradle wrapper
./gradlew test
./gradlew run --args=Ada
./gradlew installDist
./gradlew dependencies
```

On Windows use `gradlew.bat`. Commit the wrapper so CI uses the same Gradle version. The pins above are known-good examples, not a claim that they are newest.

Maven uses the same source layout and standard lifecycle:

```bash
mvn test
mvn package
java -cp target/classes com.example.App
mvn dependency:tree
```

Maven is convention-first and stable. Gradle is programmable and fast on incremental builds but couples the build to a DSL and plugin versions. Use what the repository already uses.

## Frameworks

| Framework | Model | Strength | Cost |
| --- | --- | --- | --- |
| Spring Boot | Runtime DI and auto-configuration | Fast path to production; huge ecosystem | Reflection/proxies, footprint |
| Quarkus | Build-time augmentation | Fast startup, low memory, native image | Extension ecosystem, build-time debugging |
| Micronaut | Ahead-of-time DI | Low reflection, serverless fit | Smaller ecosystem |
| Jakarta EE | Specification, app-server implemented | Portable enterprise APIs | Container complexity |

Spring Boot is the default when the team knows Spring: a `@SpringBootApplication` class starts the context, and `@RestController` methods map HTTP routes. Generate projects from `start.spring.io` and include only used starters. Quarkus and Micronaut move work to build time, so test the packaged artifact, not only dev mode. Jakarta EE applications are WAR/EAR deployments; do not assume Spring annotations work there, and do not mix `javax.*` and `jakarta.*` imports.

## JavaFX and Android

JavaFX uses a scene graph, CSS and FXML; an `Application` subclass builds a `Scene` from controls and shows it on a `Stage`. It fits data-heavy internal tools where the team knows Java, but does not provide native Windows or GNOME look. Bundle JavaFX modules with `jlink`/`jpackage` and build separately on each target OS.

Android is not HotSpot: class files become DEX for ART, so `jlink`, `jpackage`, JFR and most Java SE desktop APIs do not apply. Use the Android SDK and Gradle plugin described in `references/application-types/mobile/mobile.md`. Kotlin plus Rust uses JNI or UniFFI and needs per-ABI native builds, not only an x86 emulator run.

## GraalVM native image

Native Image performs ahead-of-time compilation into a platform-specific executable with no JVM startup. It suits CLIs, serverless functions and small containers.

```bash
native-image -jar app.jar app
./app
```

The cost is the closed-world assumption. Reflection, dynamic proxies, JNI and resource loading may be omitted without metadata. Build on the target OS/architecture and test the native executable, not only the JVM build. A runtime `ClassNotFoundException` usually means missing reflection metadata. Native image is not automatically faster: benchmark the real workload.

## jlink and jpackage

`jlink` builds a runtime containing only required modules:

```bash
jdeps --print-module-deps --ignore-missing-deps app.jar
jlink --add-modules java.base,java.logging \
  --strip-debug --no-man-pages --no-header-files \
  --output runtime
runtime/bin/java -jar app.jar
```

`jpackage` wraps an application and runtime into a native installer:

```bash
jpackage --type deb --name example \
  --input build/libs --main-jar example-1.0.0.jar \
  --main-class com.example.App --runtime-image runtime \
  --linux-shortcut
```

Use `--type msi` on Windows. `jpackage` needs platform tools: dpkg-deb/rpmbuild on Linux, WiX for MSI, productbuild on macOS. Test install, launch, upgrade and uninstall cleanly.

## Diagnostics

```bash
jps -lv
jcmd <pid> VM.version
jcmd <pid> VM.flags
jcmd <pid> Thread.print
jcmd <pid> GC.heap_info
```

Java Flight Recorder is built in:

```bash
jcmd <pid> JFR.start name=profile settings=profile duration=60s filename=/tmp/app.jfr
jfr summary /tmp/app.jfr
jfr print --events jdk.GarbageCollection,jdk.ExecutionSample /tmp/app.jfr
```

Use `jstack <pid>` for a thread dump and `jcmd GC.heap_dump` for HPROF analysis in Eclipse MAT or VisualVM.

| Symptom | First check | Likely cause |
| --- | --- | --- |
| Heap OOM | Heap info, dump, allocation profile | Live set too large or leak |
| Metaspace OOM | `jcmd VM.metaspace` | Classloader leak, generated classes |
| High CPU, low throughput | JFR samples, thread dump | Spin, contention, GC |
| Long pauses | GC log, JFR GC events | Heap, collector, allocation rate |
| Exit 137, no Java error | cgroup limit, `dmesg` | Heap plus native memory over limit |
| `NoClassDefFoundError` | Dependency tree, module path | Missing dependency or loader mismatch |

## JNI

```java
public final class NativeMath {
    static { System.loadLibrary("nativemath"); }
    public static native long add(long a, long b);
}
```

Generate the header with `javac -h include`, then implement the exported name:

```c
#include <jni.h>
#include "com_example_NativeMath.h"

JNIEXPORT jlong JNICALL Java_com_example_NativeMath_add
  (JNIEnv *env, jclass cls, jlong a, jlong b) {
    return a + b;
}
```

```bash
cc -shared -fPIC -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/linux" \
  -o libnativemath.so native.c
```

Never let a C++ exception cross into Java. Local references die with the native frame; delete global references explicitly. Do not use a `JNIEnv *` across threads without `AttachCurrentThread`; check `ExceptionCheck` after callbacks. A native crash kills the JVM. Prefer the Foreign Function & Memory API for new code where available; JNA is easier but slower.

## Testing

JUnit 5 is the baseline. Use parameterized tests, AssertJ, Mockito and Testcontainers for real dependencies. A parameterized test can map CSV rows directly to arguments with `@ParameterizedTest` and `@CsvSource`.

```bash
./gradlew test --tests '*AppTest'
mvn -Dtest=AppTest test
```

Test the packaged artifact once: run the distribution with a representative argument and assert exit code and output. A class-path unit test does not prove a shaded JAR, module path, native image or installer starts.

## Packaging and deployment

| Artifact | Use when | Notes |
| --- | --- | --- |
| Thin JAR + libs | Services, containers | Explicit class path |
| Fat/uber JAR | Simple distribution, Spring Boot | Duplicate resources, signed JARs |
| `jlink` image | Smaller controlled runtime | Needs modules |
| `jpackage` installer | Desktop Linux/Windows/macOS | Native tooling, per-OS build |
| Native executable | CLI, serverless, fast startup | Reflection metadata |
| Container image | Server deployment | Pin digest, run non-root |
| WAR/EAR | Jakarta EE estate | Container classloader rules |

```bash
java -XX:MaxRAMPercentage=75 -XX:+ExitOnOutOfMemoryError \
  -jar /opt/example/app.jar
```

Run under systemd with `Restart=on-failure`, a dedicated user and explicit working directory. Send `SIGTERM` and allow graceful shutdown; do not use `SIGKILL` as the normal stop path. On Windows, use a service wrapper that handles JVM signals and restart policy. Keep JVM, application and DLL architecture consistent. In containers, pin the base image by digest, run non-root, and inject secrets at runtime.

## Failure modes

| Failure | Symptom | Fix |
| --- | --- | --- |
| Class-path conflict | `NoSuchMethodError`, `LinkageError` | Align/exclude via dependency tree |
| Module access | `IllegalAccessError`, `InaccessibleObjectException` | Add narrowest exports/opens |
| Wrong class version | `UnsupportedClassVersionError` | Compile with `--release` |
| Container OOM | Exit 137, no dump | Lower heap, cap buffers/metaspace |
| Missing native library | `UnsatisfiedLinkError` | Ship per-platform libraries |
| Native-image reflection | `ClassNotFoundException` | Add metadata and rebuild |
| Thread leak | Growing threads, OOM | Close executors, bound shutdown |
| Installer failure | `jpackage` error | Install WiX/dpkg/rpmbuild |

## Verification

```bash
java -version
./gradlew clean test installDist
build/install/example/bin/example Ada
./gradlew dependencies --configuration runtimeClasspath
jdeps --print-module-deps --ignore-missing-deps build/libs/example.jar
```

Start the packaged artifact on a clean machine or container; check health, one real request and graceful shutdown; confirm SIGTERM handling; inspect heap and threads under load. For native image, exercise reflection, serialization and resources on the target OS. For `jpackage`, install, launch, upgrade and uninstall.

These examples were written from specifications and official documentation; they were not compiled or executed on this host.

## Sources
- JVM Specification, SE 21: <https://docs.oracle.com/javase/specs/jvms/se21/html/index.html>
- OpenJDK HotSpot: <https://openjdk.org/groups/hotspot/>
- Gradle Java plugin: <https://docs.gradle.org/current/userguide/java_plugin.html>
- Apache Maven guides: <https://maven.apache.org/guides/>
- Quarkus guides: <https://quarkus.io/guides/>
- GraalVM Native Image: <https://www.graalvm.org/latest/reference-manual/native-image/>

## Related
- `references/languages/families/java-kotlin.md` for syntax and Android details.
- `references/engineering/tooling/build-systems.md` for build systems beyond the JVM.
- `references/application-types/mobile/mobile.md` for Android packaging and device testing.
