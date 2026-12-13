---
title: "Scala and Groovy: functional JVM work and dynamic build logic"
topic: "languages/families/jvm-scala-groovy"
scope: "When Scala or Groovy is the right JVM language, how their toolchains work, and how to keep their flexibility from becoming a maintenance cost"
status: researched
last_verified: 2026-12-04
confidence: medium
sources:
  - https://docs.scala-lang.org/
  - https://www.scala-sbt.org/1.x/docs/
  - https://groovy-lang.org/documentation.html
  - https://spockframework.org/
  - https://docs.gradle.org/current/userguide/userguide.html
related:
  - references/languages/families/java-kotlin.md
  - references/engineering/tooling/build-systems.md
  - references/engineering/testing/testing.md
---

# Scala and Groovy

Scala and Groovy occupy opposite ends of the JVM's design space. Scala is a
statically typed language that merges object-oriented and functional programming,
with an expressive type system and a strong preference for immutability. Groovy
is a dynamic language that reads like a scripting layer over Java, and its main
production role today is Gradle build logic, Jenkins pipelines and Spock tests.
Both compile to JVM bytecode and interoperate with Java, but they fail in
different ways and should not be chosen for the same reasons.

## Contents

- When to use this page
- The shared JVM baseline
- Scala
- Groovy
- Failure modes
- Verification
- Sources
- Related

## When to use this page

- Deciding whether Scala is justified for a new service, data pipeline or
  domain model, and what the compile-time and hiring costs will be.
- Maintaining an sbt or Mill build, or diagnosing slow Scala compilation.
- Writing Gradle build logic, a Jenkins shared library, or Spock specifications
  in Groovy.
- Calling Java from Scala or Groovy (or the reverse) without fighting
  collections, overloads or nullability.
- For the JVM itself, Gradle fundamentals and packaging read
  `references/languages/families/java-kotlin.md`; for build-system comparison read
  `references/engineering/tooling/build-systems.md`.

## The shared JVM baseline

Both languages run on the same JVM, so the runtime behaviour in
`references/languages/families/java-kotlin.md` applies unchanged: class loading, JIT,
GC, JFR, thread dumps and container memory limits. Neither language replaces the
need to understand heap retention or thread pools.

What differs is the source-level model:

| Property | Java | Kotlin | Scala 3 | Groovy |
| --- | --- | --- | --- | --- |
| Typing | Static, nominal | Static, nominal + null safety | Static, advanced (variance, givens, union types) | Dynamic by default, optional static |
| Immutability | Opt-in (`final`, records) | Encouraged (`val`, data classes) | Default in practice (`val`, immutable collections) | Opt-in |
| Concurrency | Threads, executors, virtual threads | Coroutines, flows | Futures, effect systems, actors | Threads, GPars |
| Compile speed | Fast | Moderate | Slow, especially with heavy implicits/givens | Fast (dynamic) |
| Best fit | Enterprise services, Android | Android, backend, multiplatform | Data engineering, complex domains, functional services | Build scripts, tests, CI glue |

## Scala

### The model

Scala 3 is expression-oriented: nearly everything returns a value, and
`if`/`match`/`for` are expressions. Algebraic data types are expressed with
`enum` or sealed traits, and exhaustive pattern matching is checked by the
compiler. `given`/`using` replaces Scala 2 implicits for type-class-style
abstraction, and `extension` adds methods without inheritance.

```scala
enum Payment:
  case Card(number: String, expiry: String)
  case Bank(iban: String)
  case Cash

def describe(p: Payment): String = p match
  case Payment.Card(_, expiry) => s"card expiring $expiry"
  case Payment.Bank(iban)      => s"bank transfer from ${iban.takeRight(4)}"
  case Payment.Cash            => "cash"
```

The compiler is doing real work here: the match is checked for exhaustiveness,
and adding a `Payment` case turns every non-exhaustive match into a warning or
error. That is the main reason to accept Scala's compile times.

`Option`, `Either` and `Try` replace null and exceptions for expected failure:

```scala
def parsePort(raw: String): Either[String, Int] =
  raw.toIntOption
    .filter(p => p >= 1 && p <= 65535)
    .toRight(s"invalid port: $raw")
```

Do not wrap every method in `Either`; use it where callers must branch on the
failure. Unexpected failures remain exceptions and should be allowed to reach a
supervisor that logs them with context.

### Toolchain and project layout

Install with Coursier, which manages the JVM, sbt, Scala CLI and scalac:

```bash
# Linux, macOS, WSL
curl -fL https://github.com/coursier/coursier/releases/latest/download/cs-x86_64-pc-linux.gz \
  | gzip -d > cs && chmod +x cs && ./cs setup

cs install scala-cli sbt
scala-cli version
sbt --version
```

`scala-cli` is the fastest way to run a single file or a small script and is
useful for verifying a language question:

```bash
scala-cli run hello.scala
scala-cli test .
scala-cli package . -o app
```

An sbt project:

```text
build.sbt
project/build.properties
project/plugins.sbt
src/main/scala/com/acme/App.scala
src/main/resources/
src/test/scala/com/acme/AppSuite.scala
```

```scala
// build.sbt - replace the Scala version with the one your organisation pins.
ThisBuild / scalaVersion := "3.3.6"
ThisBuild / organization := "com.acme"
ThisBuild / version      := "0.1.0-SNAPSHOT"

lazy val root = (project in file("."))
  .settings(
    name := "acme-service",
    libraryDependencies ++= Seq(
      "com.typesafe" % "config" % "1.4.3",
      "org.scalameta" %% "munit" % "1.0.0" % Test
    ),
    Test / parallelExecution := false
  )
```

The `%%` operator appends the Scala binary version to the artifact name; `%`
does not. Using the wrong one produces a dependency that resolves but does not
work, or does not resolve at all. Check the resolved version with
`sbt "show scalaVersion"` and `sbt dependencyTree`. Versions in the sample are
illustrative; take the current ones from the registry or the organisation's
baseline rather than from a page.

Common commands:

```bash
sbt compile
sbt Test/compile
sbt test
sbt "testOnly com.acme.AppSuite"
sbt run
sbt assembly            # with the sbt-assembly plugin
sbt dependencyTree
```

For multi-module builds, define sub-projects and make dependencies explicit;
sbt's incremental compiler is good, but it cannot save a build whose module
graph is cyclic or whose plugins recompile the world on every change.

### Java interop

Scala runs on the JVM and calls Java directly, but the ergonomics need care:

- Java collections are mutable and invariant; convert with
  `scala.jdk.CollectionConverters._` at the boundary and keep immutable Scala
  collections internally.
- Java methods returning `null` are not tracked by Scala's type system. Wrap
  them in `Option(...)` immediately.
- Overloads, varargs and SAM conversion can confuse type inference; annotate the
  expected type at the call site.
- `@main def run(args: String*): Unit` generates a JVM entry point that sbt and
  `java -jar` can invoke.

### Testing and performance

MUnit is lightweight and integrates with sbt; ScalaTest offers more styles;
ScalaCheck provides property-based testing. Use property tests for parsers,
serialisers and arithmetic invariants, and example tests for integration
behaviour.

Performance traps specific to Scala:

- Boxing in generic collections and `Option[Int]` in hot loops. Specialised
  collections (`Array[Int]`, `scala.collection.immutable.ArraySeq`) avoid it.
- Accidental quadratic work from `List` appends (`:+`), repeated `length`, or
  `map` chains over large collections; use `Vector`, `ArrayBuffer` or a view.
- `implicit`/`given` resolution that explodes compile time; measure with
  `-Xprint:typer` only when necessary, and keep given scopes narrow.
- Future composition without a bounded execution context; pass an explicit
  `ExecutionContext` rather than importing `global`.

For effect-heavy services, Cats Effect and ZIO are mature, but they impose a
programming model on the whole team. Do not introduce one for a CRUD service
that plain Futures or Java virtual threads handle.

## Groovy

### The model

Groovy is a dynamic JVM language with optional typing. It supports closures,
GStrings, operator overloading, builders and runtime metaprogramming. That makes
it excellent for expressing build configuration and test fixtures, and dangerous
for large application code where typos only surface at runtime.

```groovy
def total = orders
    .findAll { it.status == 'PAID' }
    .collect { it.amount }
    .sum(0.0G)
```

`@CompileStatic` (or `@TypeChecked`) moves method resolution to compile time for
a class or method. Use it for anything that is production code rather than build
glue; it catches misspelled methods and wrong argument types that dynamic Groovy
would happily defer to runtime.

### Gradle build logic

Gradle's Groovy DSL is still the most common form in existing repositories. The
same build can be written in Kotlin DSL; do not rewrite a working build for
style alone.

```groovy
plugins {
    id 'java'
    id 'application'
}

java {
    toolchain { languageVersion = JavaLanguageVersion.of(21) }
}

repositories { mavenCentral() }

dependencies {
    implementation 'com.google.guava:guava:33.2.1-jre'
    testImplementation platform('org.junit:junit-bom:5.10.2')
    testImplementation 'org.junit.jupiter:junit-jupiter'
}

application { mainClass = 'com.acme.App' }

tasks.named('test') { useJUnitPlatform() }
```

Put reusable logic in `buildSrc/` (Groovy or Kotlin) or an included build, not
copy-pasted across twenty `build.gradle` files. A convention plugin is the
supported way to share configuration while keeping each module's file small.

### Testing with Spock

Spock's specification style makes the given/when/then structure explicit and
produces useful failure output:

```groovy
class PricingSpec extends Specification {
    def "applies the bulk discount above the threshold"() {
        given:
        def pricing = new Pricing(bulkThreshold: 10, bulkRate: 0.9G)

        expect:
        pricing.total(quantity, unitPrice) == expected

        where:
        quantity | unitPrice | expected
        9        | 10.0G     | 90.0G
        10       | 10.0G     | 90.0G
        11       | 10.0G     | 99.0G
    }
}
```

Data tables run the feature once per row. Keep the table small enough to read;
a 40-row table is a sign the logic belongs in a parameterised unit test or a
property test.

### Jenkins and CI glue

Groovy is the language of Jenkinsfiles and shared libraries. Two rules keep
pipeline code maintainable: keep logic in `vars/` or `src/` of a shared library
rather than a 600-line Jenkinsfile, and avoid ` Groovy` metaprogramming in
pipeline code because the Jenkins sandbox blocks much of it and the rest is
hard to debug. Prefer declarative pipeline for structure and scripted steps only
where needed.

### When Groovy is the wrong choice

- A new backend service with a long life and a large team: use Java or Kotlin.
- A library consumed by other JVM projects: static typing and binary
  compatibility matter more than terseness.
- Performance-sensitive code: dynamic dispatch, boxing and runtime
  metaprogramming cost measurable time, and the cost is invisible in the source.
- Android: Groovy is not a supported application language; Kotlin or Java.

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | JDK and sbt/Mill/Gradle; `jpackage` for deb/rpm; containers with memory limits. |
| Windows | JDK, sbt/Mill/Gradle; `jpackage` for MSI/EXE; long paths and file locking differ. |
| Cross-compilation | JVM bytecode is portable; native images and installers are target-specific. |
| Packaging | Assembly jar, `jlink` image, `jpackage`, container; publish to Maven Central. |
| Security | Deserialization, dependency CVEs, native-image reflection config, secrets. |
| Debugging | JFR, async-profiler, `jdb`, heap dumps; Scala and Groovy stack traces are deeper. |

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Scala build takes minutes for a small change | Heavy macro/given use, many modules, clean build triggered | Narrow the module graph; avoid full clean; profile with `-Ystatistics` |
| `NoSuchMethodError` at runtime | Scala binary version mismatch (`%%` resolved a different 3.x) | Align `scalaVersion` across modules; inspect `dependencyTree` |
| `ClassNotFoundException` for a Scala class in a fat JAR | Shading omitted Scala library or merged service files | Include the Scala library consistently; use a merge strategy |
| Groovy method missing at runtime | Dynamic dispatch hid a typo | Add `@CompileStatic`/`@TypeChecked`; add a test that calls the path |
| Gradle build works locally, fails in CI | Build logic depends on local files, env or daemon state | `--no-daemon`, clean checkout, pin wrapper, avoid absolute paths |
| Spock test order dependence | Shared mutable fixtures | Fresh fixture per feature; avoid static state |
| Jenkins pipeline fails in sandbox | Non-whitelisted Groovy calls | Move logic to a shared library and use approved steps |
| Scala Future never completes | Blocking inside the execution context or lost exception | Bounded pool for blocking; `Await` only at the edge; log failures |

## Verification

```bash
# Scala
sbt clean Test/compile test
scala-cli run src/main/scala/com/acme/App.scala

# Groovy / Gradle
./gradlew clean test
./gradlew build --no-daemon
groovy -e 'println new File(".").absolutePath'
```

For a packaged artifact, run it with `java -jar` on a JRE-only image and call a
real endpoint or CLI path. For Gradle plugins, test with
`./gradlew functionalTest` (or the project's equivalent) and with the minimum
supported Gradle version, not only the wrapper version on your machine.

## Sources

- Scala 3 documentation: <https://docs.scala-lang.org/>
- sbt reference: <https://www.scala-sbt.org/1.x/docs/>
- Groovy documentation: <https://groovy-lang.org/documentation.html>
- Spock framework: <https://spockframework.org/>
- Gradle user manual: <https://docs.gradle.org/current/userguide/userguide.html>

Version note: this page deliberately avoids pinning Scala, Groovy or Gradle
versions. Scala's binary compatibility is per minor line (3.x), Groovy's
`groovy-all` packaging changed across major versions, and Gradle's Kotlin DSL
requires a matching embedded Kotlin. Confirm all three with
`sbt "show scalaVersion"`, `groovy --version` and `./gradlew --version`.

## Related

- `references/languages/families/java-kotlin.md` — JVM runtime model, Gradle/Maven
  fundamentals, Spring Boot and diagnostics.
- `references/engineering/tooling/build-systems.md` — comparing Gradle, Maven, sbt, Mill and
  Bazel for a repository.
- `references/engineering/testing/testing.md` — test strategy and where property-based
  testing pays for itself.
