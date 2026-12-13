---
title: "Kotlin compiler and IR: K2, FIR, lowering and backends"
topic: "languages/kotlin/kotlin-compiler-and-ir"
scope: "How the Kotlin compiler analyses source with FIR, lowers it through IR, handles value classes and multiplatform actualisation, and targets JVM, JS, Wasm and Native"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://kotlinlang.org/docs/k2-compiler-guide.html
  - https://github.com/JetBrains/kotlin/blob/master/docs/compiler/structure.md
  - https://github.com/JetBrains/kotlin/blob/master/compiler/ir/ReadMe.md
  - https://github.com/JetBrains/kotlin/blob/master/docs/fir/fir-basics.md
  - https://github.com/JetBrains/kotlin/blob/master/docs/fir/k2_kmp.md
  - https://kotlinlang.org/docs/inline-classes.html
  - https://kotlinlang.org/docs/custom-compiler-plugins.html
related:
  - references/languages/kotlin/kotlin.md
  - references/languages/families/advanced-java-kotlin.md
  - references/libraries/jvm/jvm.md
  - references/application-types/mobile/android.md
---

# Kotlin compiler and IR

Kotlin source passes through a frontend that resolves names and types, an
intermediate representation that is progressively lowered, and a backend that
emits JVM bytecode, JavaScript, WebAssembly or native code. Kotlin Multiplatform
adds a second stage: source sets compile to a serialized KLib, and a final
compilation combines those libraries for a target. The compiler is therefore
both a language implementation and a build-system participant.

This page owns the compiler pipeline and the representation boundaries. Read
`references/languages/kotlin/kotlin.md` for language use, coroutines and
application structure. Read this page when a compiler error, a binary
compatibility problem or a generated-code question needs the implementation
model.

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

- A K2 or compiler-plugin upgrade changes diagnostics or generated code.
- A multiplatform build fails during expect/actual actualisation or KLib
  linking.
- A value class, inline function or default argument behaves differently after
  an ABI change.
- You are deciding between KSP, an annotation processor and a compiler plugin.
- A JVM library breaks binary compatibility even though its source compiles.
- You need to inspect FIR, IR, bytecode or a Kotlin metadata mismatch.

## The model

### The K2 pipeline

The current Kotlin frontend is K2. Its central data structure is FIR, the
frontend intermediate representation. FIR is closer to source than backend IR:
it holds declarations, types, symbols and resolved references. The compiler
runs FIR phases in order: resolution, type inference and checking, then
diagnostics. A later phase may rely on information that an earlier phase has
already resolved.

```text
Kotlin and Java sources
  -> parser / syntax tree
  -> FIR frontend (resolution, inference, checkers)
  -> FIR2IR
  -> backend IR
  -> common and target-specific lowerings
  -> JVM bytecode / JS / Wasm / LLVM
```

The compiler documentation describes the frontend as one unified semantic data
structure. That is the main K2 change: resolution and type information are
available in a form that later compiler stages and plugins can use consistently,
instead of a sequence of loosely connected frontend objects.

### FIR and IR are different contracts

| Representation | Level | Main use | Stability |
| --- | --- | --- | --- |
| Syntax tree | Source syntax | Parsing and initial analysis | Compiler-internal |
| FIR | Resolved declarations and types | Frontend checks, IDE analysis, FIR plugins | Compiler-version-sensitive |
| IR | Lower-level code tree | Backend lowering, optimisation, serialization | Compiler-version-sensitive |
| KLib | Serialized library metadata and IR | Multiplatform dependencies | Linked to compiler and metadata versions |
| JVM bytecode | Target code plus Kotlin metadata | JVM execution and Java interop | JVM ABI plus Kotlin metadata rules |

IR still resembles source structure, but it is lower-level than FIR. It is used
by every backend for lowering, optimisation and serialization. Common lowering
phases are shared, while each backend adds target-specific phases. A JVM
backend eventually emits bytecode; a Native backend emits LLVM IR; JS and Wasm
backends emit their own target forms.

### FIR2IR and platform actualisation

In a multiplatform compilation, the frontend runs per module and source set.
The compiler stores FIR, converts it to IR fragments, then combines the
fragments and performs actualisation. At that point it checks that every
`expect` declaration has a matching `actual`, removes the expect declarations,
and produces IR that no longer refers to platform placeholders.

This is why a missing `actual` can fail late in the build even though the common
source type-checks. The common frontend validates the declaration; the platform
pipeline validates that the full graph has a concrete implementation. Different
targets can also lower the same common code differently, so a JVM test does not
prove Native or JS behaviour.

### Lowering and synthetic members

Kotlin features that look primitive in source are often compiler-generated:

- **Data classes** get `equals`, `hashCode`, `toString`, `copy` and component
  functions.
- **Default arguments** generate bridge functions or mask-based dispatch on the
  JVM.
- **Suspend functions** become state machines with continuation objects.
- **Inline functions** expose their bodies to call sites and can change binary
  compatibility.
- **Value classes** usually erase to their underlying value, but may box in
  generics, nullable positions or interface use.
- **Lambdas** may become objects, invokedynamic call sites or specialised
  classes depending on target and compiler settings.

These are not separate language features to memorise. They are lowering
decisions that explain stack traces, bytecode shape and binary compatibility.

### KLib and the two-stage build

Kotlin/Native and other KLib-based targets use two compiler runs:

1. Compile source and dependencies to a KLib. The KLib contains serialized
   metadata and IR.
2. Compile the KLib graph, with all dependencies, to the final binary.

The second run treats the source KLib much like a dependency. This is why
library ABI, metadata version and compiler version must agree. A KLib is not a
portable binary interface in the way a C shared library is; it is a
compiler-versioned artifact.

## Working knowledge

### Inspect compiler stages

The compiler exposes many diagnostic and internal options, and those options
change between releases. Discover them from the installed compiler rather than
copying a flag from an old blog post:

```bash
kotlinc -version
kotlinc -X | grep -iE 'fir|ir|dump|phase|metadata'
./gradlew compileKotlin --info
./gradlew :shared:compileKotlinMetadata --info
```

For JVM output, use the standard bytecode tools:

```bash
javap -classpath build/classes/kotlin/main -c -p com.example.Order
javap -classpath build/classes/kotlin/main -v com.example.Order | grep -i kotlin
```

These commands were not executed for this page. The exact dump flags and output
format depend on the Kotlin compiler version; use the compiler's own `-X` help
as the authority.

### Value classes and boxing

```kotlin
@JvmInline
value class CustomerId(val value: String)

fun load(id: CustomerId): Customer = TODO()
```

A value class has no identity and is normally represented by its underlying
value. That representation is not unconditional. A nullable value class, a
generic use or an interface implementation may require boxing. The official
documentation describes the representation rules; do not assume that adding
`value` removes every allocation.

The JVM ABI also includes mangled function names for functions that accept value
classes. A Java caller may need the generated bridge or a factory function.
Changing a value class's underlying type is an ABI change even if Kotlin callers
recompile cleanly.

### Inline functions and binary compatibility

An inline function's body is compiled into call sites. That enables reified
types and non-local returns, but it also means:

- The body must be available to the client compiler.
- A change to the body can require clients to recompile.
- Public inline functions expose implementation details and increase client
  code size.
- A public inline function cannot freely use private declarations unless they
  are exposed through `@PublishedApi` or a public API.

Use inline for small, stable, genuinely performance- or type-sensitive helpers,
not as a default optimisation.

### Compiler plugins, KSP and annotation processors

| Mechanism | Can inspect | Can generate | Can change code | API stability |
| --- | --- | --- | --- | --- |
| KSP | Declarations and symbols | New source files | No | Designed as a stable processor API |
| kapt | Java annotation model | Java stubs/source | Through generated code | Legacy bridge to Java processors |
| FIR plugin | Frontend declarations and types | Declarations | Frontend behaviour | Compiler-version-sensitive |
| IR plugin | Backend IR | IR transformations | Generated code | Compiler-version-sensitive |
| Compiler plugin | Whole compilation | Code and diagnostics | Yes | Unstable; breaks between releases |

The official compiler-plugin documentation states that the custom compiler
plugin API is unstable and introduces breaking changes in every release. Use
KSP when declaration inspection and source generation are enough. Use an IR or
FIR plugin only when the task genuinely needs compiler internals, and budget
for maintenance on every Kotlin upgrade.

### Multiplatform source sets

A typical layout:

```text
shared/
  src/commonMain/kotlin/   common declarations and logic
  src/commonTest/kotlin/   common tests
  src/jvmMain/kotlin/      JVM actuals
  src/androidMain/kotlin/  Android actuals
  src/iosMain/kotlin/      Native actuals
  src/jsMain/kotlin/       JS actuals
```

`commonMain` may use only common APIs. `expect`/`actual` works best for a small
capability such as a clock, secure random source or file path resolver. It is a
poor fit for a large API whose semantics differ on every platform. Keep
platform lifecycle, permissions and UI in the platform source set.

### Compiler caches and incremental builds

Gradle and the Kotlin compiler cache task outputs, lookups and generated
metadata. An incremental build can be wrong when a plugin generates a
declaration that the incremental analysis does not see, or when a source set's
classpath changes without invalidating the right task. When a clean build
passes and an incremental build fails, record the task inputs and the plugin
version before deleting caches.

Do not make `--rerun-tasks` or a full clean the normal fix. It hides the input
that was missing from the build model.

## Testing and debugging

- Reproduce with the exact compiler, Gradle and plugin versions from the
  failing build.
- Compile a minimal source file with `kotlinc` before blaming Gradle.
- Inspect JVM bytecode with `javap`; inspect Kotlin metadata with the tools that
  match the compiler version.
- Test common logic in `commonTest`, then run each platform's tests.
- For compiler plugins, keep a fixture project that compiles on every supported
  Kotlin version.
- For KMP, verify that every `expect` has an `actual` and that each actual is
  linked into the final artifact.
- Use a build scan or Gradle profile to separate compiler time from
  configuration, dependency resolution and test time.

```bash
./gradlew clean compileKotlin --no-build-cache
./gradlew :shared:allTests
./gradlew :app:assembleDebug
```

A clean build is a diagnostic step, not proof that incremental builds are
correct.

## Security

- A compiler plugin executes inside the build. Treat a third-party plugin as
  build-time code execution and pin its version.
- KSP processors and annotation processors can read source and generate code;
  review their dependencies and generated output.
- Generated serializers and deserializers are part of the input boundary. Do
  not deserialize untrusted polymorphic payloads without an allow-list.
- Kotlin metadata and JVM bytecode can disagree. Validate libraries with the
  compiler version used by the application.
- Do not expose internal compiler flags or debug artifacts in production.
- Keep dependency verification and lockfiles; a Kotlin build resolves JVM,
  JavaScript and native artifacts with different trust paths.

## Performance

Compiler performance and runtime performance are different measurements.

For compilation:

- K2 and the current Gradle plugin usually improve analysis speed, but plugin
  compatibility matters more than the headline.
- Inline functions and generic specialization increase generated code and
  compile time.
- KSP is generally cheaper than kapt because it avoids Java stub generation.
- Configuration cache, build cache and incremental compilation help only when
  task inputs are modelled correctly.
- A cold build includes dependency resolution and Kotlin/Native toolchain
  downloads; separate that from steady-state compile time.

For runtime:

- Value classes can remove wrappers but may box at boundaries.
- Inline functions can remove call overhead but increase code size.
- Coroutines reduce blocked threads, not the cost of the work.
- JVM JIT warmup, allocation rate and GC dominate many Kotlin services; measure
  the running process, not the compiler output.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Compiler plugin fails after a Kotlin upgrade | Internal FIR/IR API changed | Pin the plugin, update it with the compiler, or replace it with KSP |
| `No actual declaration` for an expect | Platform source set missing or not linked | Add the actual to every target and check the source-set graph |
| KMP dependency metadata error | KLib compiled by an incompatible compiler | Align all modules and dependencies; rebuild the KLib |
| Value class allocates in a hot path | Nullable, generic or interface use forces boxing | Inspect bytecode; use a non-null concrete type or accept the boxing |
| Public inline function breaks clients | Body or private API changed | Treat it as ABI; recompile clients or avoid public inline |
| Incremental build misses generated code | Plugin output is not a declared task input | Fix the Gradle task model; use clean only to confirm |
| Java caller cannot call a value-class function | JVM name mangling or missing bridge | Expose a factory or a Java-friendly signature |
| Kotlin metadata mismatch at runtime | Library compiled with a different Kotlin version | Align compiler and library versions; rebuild the dependency |

## Verification

This page is documentation-only. No Kotlin source was compiled and no
multiplatform target was built for this batch. To verify a real project:

1. Record `kotlinc -version`, the Gradle version and every compiler-plugin
   version.
2. Compile the smallest failing source with `kotlinc` and with Gradle.
3. Inspect the JVM class with `javap` or the target artifact with the appropriate
   tool.
4. Build every KMP target in CI, not only the JVM target.
5. Run the compiler-plugin fixture against the next Kotlin version before
   upgrading.

A successful JVM build does not prove Native, JS or Wasm behaviour, and a clean
build does not prove incremental correctness.

## Sources

- K2 compiler guide: <https://kotlinlang.org/docs/k2-compiler-guide.html>
- Compiler structure: <https://github.com/JetBrains/kotlin/blob/master/docs/compiler/structure.md>
- IR overview: <https://github.com/JetBrains/kotlin/blob/master/compiler/ir/ReadMe.md>
- FIR basics: <https://github.com/JetBrains/kotlin/blob/master/docs/fir/fir-basics.md>
- KMP FIR pipeline: <https://github.com/JetBrains/kotlin/blob/master/docs/fir/k2_kmp.md>
- Inline value classes: <https://kotlinlang.org/docs/inline-classes.html>
- Custom compiler plugins: <https://kotlinlang.org/docs/custom-compiler-plugins.html>

## Related

- `references/languages/kotlin/kotlin.md` — nullability, coroutines, KMP source
  sets and application practice.
- `references/languages/families/advanced-java-kotlin.md` — JVM bytecode,
  class loading, JIT, GC and native images.
- `references/libraries/jvm/jvm.md` — JVM ecosystem, build tools and packaging.
- `references/application-types/mobile/android.md` — Android lifecycle,
  Gradle, native code and store release.
