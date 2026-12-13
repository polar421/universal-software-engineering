---
title: "Kotlin: nullability, coroutines and multiplatform boundaries"
topic: "languages/kotlin/kotlin"
scope: "Kotlin null safety, coroutines and Flow, KMP boundaries, Gradle, Android and server practice, and testing"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://kotlinlang.org/docs/home.html
  - https://kotlinlang.org/docs/null-safety.html
  - https://kotlinlang.org/docs/coroutines-guide.html
  - https://kotlinlang.org/docs/multiplatform.html
related:
  - references/languages/families/java-kotlin.md
  - references/libraries/jvm/jvm.md
  - references/application-types/mobile/android.md
---

# Kotlin

Kotlin is a statically typed language that compiles to JVM bytecode, JavaScript or native code. It is the default
Android language and a common choice for JVM services, Gradle build logic and shared mobile code. Its distinctive
features are nullability in the type system, coroutines for structured asynchronous work, and multiplatform source sets
that share domain code without pretending the platforms are identical. This page covers those mechanisms and their
failure modes. The JVM execution model, Gradle basics and Spring Boot setup live in
`references/languages/families/java-kotlin.md`.

## When to use this page

- Designing a Kotlin API that must be safe from both Kotlin and Java callers.
- Choosing between coroutines, `Flow`, Java executors and platform threads.
- Adding Kotlin Multiplatform to an existing Android or server project.
- Diagnosing cancellation, leaked scopes, blocked dispatchers or Flow
  backpressure.
- Deciding what belongs in `commonMain` and what must stay platform-specific.
- For Android lifecycle and packaging, read
  `references/application-types/mobile/android.md`; for JVM memory and
  deployment, read the family page.

## The model

### Nullability is compile-time information

Kotlin distinguishes `T` from `T?`. A nullable value cannot be dereferenced without a check, a safe call, or an explicit
assertion. This is a compile-time guarantee for Kotlin-to-Kotlin calls, not a runtime guarantee at every boundary.

Java interop introduces **platform types**, written `T!` in compiler messages. The compiler does not know whether the
Java method can return null. It permits both nullable and non-null use, and the failure appears at runtime if you chose
wrong. The fix is not a blanket `!!`; it is an explicit boundary:

```kotlin
fun parseName(raw: String?): String =
    raw?.trim()?.takeIf { it.isNotEmpty() }
        ?: throw IllegalArgumentException("name is required")
```

For Java APIs you own, add nullability annotations. For APIs you do not own, wrap the call once, validate the result,
and expose a Kotlin type that states the contract.

### Coroutines are a scheduling and cancellation model

A `suspend` function is compiled into a state machine that can suspend without blocking a thread. A `CoroutineScope`
owns a `Job` and a `CoroutineContext`; a `Dispatcher` decides where continuations run. Structured concurrency means a
parent waits for its children and cancellation propagates downward.

`Flow` is a cold asynchronous stream: the builder runs when collection starts, and each collector gets its own
execution. It is not a broadcast bus. Use `SharedFlow` or `StateFlow` when multiple collectors must share one upstream.
`Flow` is sequential by default; `buffer`, `conflate` and `collectLatest` change the backpressure and cancellation
behaviour, not the upstream cost.

### Multiplatform is source-set separation

Kotlin Multiplatform compiles shared Kotlin for several targets. `commonMain` may use only common APIs; `androidMain`,
`iosMain`, `jvmMain` and `jsMain` hold platform implementations. `expect`/`actual` declares a common API and supplies
per-target implementations. The compiler checks that every target has an `actual`, but it cannot prove that the
implementations behave the same. That is a test obligation.

## Working knowledge

### Project layout

Use `settings.gradle.kts`, a committed Gradle wrapper, a version catalog, and source sets such as `commonMain`,
`androidMain`, `iosMain`, `jvmMain` and `commonTest`. A shared module can expose a small `expect` API; platform modules
own permissions, lifecycle and UI. Do not add a target that CI cannot build and test.

### Nullability at boundaries

```kotlin
data class Customer(val id: String, val email: String?)

fun requireEmail(customer: Customer): String =
    customer.email?.takeIf { it.contains('@') }
        ?: throw ValidationException("customer ${customer.id} has no valid email")
```

Rules:

- Use `?` for values that can genuinely be absent; do not make everything
  nullable to avoid design decisions.
- Use `requireNotNull`/`checkNotNull` only at a boundary where absence is a
  programming error, and include a useful message.
- Avoid `!!` in production code. If you use it, the invariant must be local and
  obvious, not "this usually works".
- Do not rely on `lateinit` for optional state; it throws a generic
  `UninitializedPropertyAccessException` far from the cause.
- Validate collections received from Java: a non-null `List` can still contain
  null elements if the Java side allows them.

### Coroutines: scope, cancellation and limits

```kotlin
class OrderService(private val repo: OrderRepository, private val scope: CoroutineScope) {
    fun refresh(id: String) = scope.launch { repo.save(repo.load(id)) }
}
```

This is only safe if `scope` has a defined lifetime and failure policy. A `SupervisorJob` stops one child failure from
cancelling siblings but still requires observation. Never use `GlobalScope`; never call `runBlocking` in a request path
or on Android's main thread. `Dispatchers.IO` is for blocking calls, `Dispatchers.Default` for CPU work. Cancellation is
cooperative: long loops must check `isActive`, and `CancellationException` must not be swallowed. Bound fan-out with a
semaphore or channel; one coroutine per item is not a limit.

### Flow: cold streams and backpressure

A `Flow` is cold: the builder runs per collector, so each collector gets its own execution. Use `SharedFlow` or
`StateFlow` for shared upstream state. `flowOn` changes the upstream context; `buffer` moves the queue rather than making
a slow consumer fast; `conflate` drops intermediates; `collectLatest` cancels the previous body and can interrupt a
write. A `StateFlow` always has a value and conflates; expose it read-only, never as a `MutableStateFlow`.

### Multiplatform boundaries

`expect`/`actual` fits a small capability (clock, path, secure random), not a large API with different semantics on
every platform. Keep `commonMain` free of Java, Android, Darwin and browser types. Test common logic in common tests,
then test each `actual` on its target. iOS exposes Kotlin through generated Objective-C headers: suspend functions need
a Swift-friendly wrapper, and cancellation and threading rules must be documented. JavaScript and Wasm targets have
different exception, number and concurrency semantics; do not assume JVM behaviour.

### Gradle and dependency hygiene

```bash
./gradlew build
./gradlew :shared:compileKotlinMetadata
./gradlew dependencyInsight --dependency kotlinx-coroutines-core
```

Keep the Kotlin plugin and stdlib versions aligned through the catalog; mismatches produce metadata errors. Enable
explicit API mode for libraries, and do not add a target you cannot build and test in CI.

### Android and server notes

On Android, nullability does not protect against platform-null Java framework values, and coroutine work must be tied
to a UI lifecycle, not a process-global scope. On the JVM server, a `suspend` method that blocks JDBC still blocks a
thread; wrap it in the correct dispatcher and size the pool from the database's capacity.

## Testing and debugging

- `kotlin.test` gives common assertions; JUnit 5 is still the JVM runner.
- `kotlinx-coroutines-test` provides `runTest` and virtual time. Advance time explicitly; do not sleep.
- Inject dispatchers so tests can replace them; a hard-coded `Dispatchers.IO` makes timing tests flaky.
- Test cancellation and cleanup, Flow with a slow collector, and every platform `actual` that ships.

```bash
./gradlew test
./gradlew :shared:allTests
./gradlew :androidApp:connectedDebugAndroidTest
```

A suspended coroutine has no ordinary thread stack. Enable coroutine debug mode in tests or development when you need
creation stacks; do not enable it in production without measuring the overhead.

## Security

- Treat Java platform types as untrusted at the boundary; validate nullability and content.
- Do not log data classes blindly; generated `toString()` includes every constructor property.
- Restrict polymorphic serializers; do not deserialize untrusted polymorphic payloads.
- Android exported components need explicit permissions and intent validation.
- Use each platform's vetted crypto and random APIs; do not port a JVM routine by copy.
- Keep dependency verification and lockfiles because one build resolves Maven, npm and native artifacts.

## Performance

Coroutines reduce blocked-thread cost, not the cost of work. Measure task latency, queue wait, dispatcher saturation and
allocation rate. Bound any `buffer`; it can hide a slow consumer until memory grows. `inline` and `value class` can
remove wrappers, but measure first. On Android, startup and frame time matter; on the server, p99 latency and pool
saturation matter more than average throughput.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `NullPointerException` on a value typed non-null | Java platform type returned null | Annotate or wrap the Java boundary; validate before exposing |
| Coroutine never completes | Scope uses a non-cancelled job, or a child is stuck in blocking code | Inspect the job tree; add timeouts; move blocking work to the right dispatcher |
| Cancellation does not stop work | Loop never suspends or checks `isActive` | Add cooperative cancellation points |
| `Flow` emits out of order or duplicates | Multiple collectors on a cold flow, or retry without idempotency | Use a shared flow or make collection single-owner; make retries idempotent |
| UI updates after screen destruction | Coroutine tied to a global scope | Use a lifecycle-aware scope and cancel it |
| Gradle metadata resolution fails | Plugin, Kotlin and stdlib versions disagree | Align versions through the version catalog; inspect the resolved graph |

## Verification

This page is documentation-only. No Kotlin source was compiled and no test was run for this batch. To verify a real
project, run `./gradlew build` and the target-specific test tasks, then run the application on each target platform.
Check nullability at the Java boundary with a deliberately null input, verify cancellation with a long-running child,
and verify Flow backpressure with a slow collector. A JVM test does not prove Android, iOS, JavaScript or native
behaviour; each target needs its own build and runtime evidence.

## Sources

- Kotlin documentation: <https://kotlinlang.org/docs/home.html>
- Null safety: <https://kotlinlang.org/docs/null-safety.html>
- Coroutines guide: <https://kotlinlang.org/docs/coroutines-guide.html>
- Kotlin Multiplatform: <https://kotlinlang.org/docs/multiplatform.html>

## Related

- `references/languages/families/java-kotlin.md` — JVM runtime, Gradle/Maven,
  Spring Boot and the shared Java/Kotlin deployment story.
- `references/libraries/jvm/jvm.md` — the JVM ecosystem, bytecode, build tools
  and packaging options.
- `references/application-types/mobile/android.md` — Android lifecycle,
  permissions, Gradle, native code and store release.
