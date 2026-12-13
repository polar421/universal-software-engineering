---
title: "Scala compiler and TASTy: typer, erasure, macros and incremental builds"
topic: "languages/scala/scala-compiler-and-tasty"
scope: "How Scala 3 compiles source through typer and erasure, why TASTy exists, and how inline, macros, plugins and incremental builds behave"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://docs.scala-lang.org/scala3/guides/tasty-overview.html
  - https://docs.scala-lang.org/scala3/reference/metaprogramming/
  - https://docs.scala-lang.org/scala3/reference/language-versions/binary-compatibility.html
  - https://docs.scala-lang.org/scala3/reference/changed-features/compiler-plugins.html
  - https://docs.scala-lang.org/overviews/compiler-options/optimizer.html
related:
  - references/languages/scala/scala.md
  - references/languages/families/advanced-java-kotlin.md
  - references/engineering/tooling/build-systems.md
---

# Scala compiler and TASTy

Scala source is not translated directly into JVM bytecode. The compiler parses
and typechecks the program, elaborates contextual abstractions and inline
definitions, erases types that the JVM cannot represent, and only then emits
class files. It also writes TASTy, a typed abstract syntax tree that preserves
the information bytecode loses. TASTy is why separate compilation, macros, the
language server and cross-version tooling can reason about Scala code after the
source is gone.

This page owns the compiler pipeline and TASTy boundary. Language basics, the
type system, givens, collections and application practice are in
`references/languages/scala/scala.md`. JVM loading, JIT and garbage collection are
in `references/languages/families/advanced-java-kotlin.md`.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- A Scala build fails with a type error, an implicit/given ambiguity or a macro
  expansion error that the source alone does not explain.
- You need to publish a library and understand binary compatibility, TASTy
  versioning and what consumers actually read.
- A clean build works but an incremental build does not, or a macro behaves
  differently after a dependency change.
- You are writing an inline definition, a macro or a compiler plugin and need to
  know which phase runs.
- You are optimizing Scala compile time or runtime code generation.
- You are reviewing a build for compile-time code execution and supply-chain
  risk.

## The model

### The compiler pipeline

The exact phase names and order vary by Scala release. The stable shape is:

```text
source
  -> parser
  -> namer and typer
  -> posttyper and inline expansion
  -> erasure and bridge generation
  -> backend (JVM, Scala.js or Scala Native)
  -> class files plus TASTy
```

The **typer** is the important boundary. It resolves names, checks types,
selects overloads, resolves givens and expands inline definitions. Errors may
therefore name a compiler-generated method or a candidate rather than your syntax.

The **posttyper** and inlining phases simplify the typed tree and expand
compile-time definitions. **Erasure** removes generic type arguments and other
information that the JVM cannot represent. The backend then emits bytecode or
another target format. TASTy is written from the typed tree before that
information is lost.

### TASTy is the complete typed tree

TASTy means Typed Abstract Syntax Trees. A `.tasty` file contains the syntactic
structure, complete type information, source positions and documentation. It is
not a replacement for the `.class` file; it complements it. The class file is
what the JVM loads. TASTy is what a Scala compiler or tool reads when it needs
the exact source-level types.

```text
Hello.scala -> Hello.tasty -> Hello.class
```

The class file contains erased JVM signatures. A `List[Int]` becomes a list of
objects with casts at use sites. TASTy retains `List[Int]`, so a downstream
compiler can typecheck against the real type instead of reconstructing it from
erased bytecode. This is why Scala 3 libraries publish TASTy alongside their
class files.

TASTy supports:

- Separate compilation against a binary dependency.
- Language-server features such as hyperlinks, completion and find-references.
- Macro expansion and TASTy inspection.
- Static analysis and recompilation for a different backend or JVM target.
- Cross-version reading between compatible Scala 3 releases.

TASTy is versioned. A newer compiler can read TASTy produced by an older stable
compiler within the supported compatibility rule, but the reverse is not
generally true. Nightly and snapshot compilers have different rules. Publish the
TASTy files with the classes; stripping them breaks downstream Scala compilation
even when the JVM can still run the class files.

### Givens are compile-time resolution

A `given` is a value that the compiler can supply implicitly when a `using`
parameter or context bound asks for it. The search happens at compile time. The
selected given becomes an ordinary argument in the generated code.

```scala
trait Show[A]:
  def show(value: A): String

given Show[Int] with
  def show(value: Int): String = value.toString

def render[A](value: A)(using s: Show[A]): String =
  s.show(value)

@main def run(): Unit =
  println(render(42))
```

This example is illustrative and was not compiled. The compiler resolves
`Show[Int]` at the call site. If two candidates are equally specific, the
program does not compile. If a candidate is in a companion object, it is part of
the implicit scope; if it is imported, the import controls visibility. A
`given` is not a runtime service locator. Its cost is paid at compile time, and
its selection is part of the binary interface of the calling code.

Changing a given can change the meaning of downstream code without changing the
method signature. That is a source-compatibility risk, even when the JVM binary
still links. Test the public API with a consumer build, not only the library's
own tests.

### Erasure and bridges

The JVM has no reified generics. A method that takes `List[String]` and a method
that takes `List[Int]` have the same erased JVM signature. The compiler inserts
casts and may generate bridge methods to preserve polymorphic dispatch.

Consequences:

- Runtime type tests on a generic argument are limited unless a `ClassTag`,
  `TypeTag` or explicit type evidence is passed.
- Overloading solely on a generic type argument is not possible after erasure.
- A cast failure appears at the use site, not necessarily where the value was
  stored.
- TASTy is needed to recover the source-level type for macros and separate
  compilation.
- Java reflection sees erased signatures; Scala reflection or TASTy inspection
  sees more.

Do not use `asInstanceOf` to silence an erasure warning. It moves the failure to
runtime and removes the compiler's ability to help. Prefer a typed boundary, a
type class or explicit evidence.

### Inline, quotes and macros

`inline` is a command to the compiler, not a hint. The definition is expanded at
the use site during the typer phase. Expansion can enable constant folding,
inline pattern matching and type-level programming. It also increases code size
and couples the caller to the inline implementation.

Scala 3 macros use quotes and splices:

```scala
import scala.quoted.*

inline def logged[A](inline value: A): A =
  ${ loggedImpl('value) }

def loggedImpl[A: Type](value: Expr[A])(using Quotes): Expr[A] =
  '{
    val result = $value
    println("computed")
    result
  }
```

This example is illustrative and was not compiled. `'{ ... }` quotes code into
an `Expr`; `${ ... }` splices an `Expr` back into generated code. Macro
implementation code runs inside the compiler process, with access to the build
user's environment. It is executable code, not a declarative annotation
processor. Review macro dependencies and make expansion deterministic.

Macros can inspect TASTy through the reflection API. They can also generate code
that is difficult to read in source. Keep macro surfaces small, document the
generated shape and test both successful and failing expansion. A macro that
depends on the current working directory, environment variables, network access
or the current time makes builds non-reproducible.

### Compiler plugins

A standard compiler plugin adds phases to the pipeline. It is enabled with
`-Xplugin:` and must declare where it runs relative to named phases. A research
plugin can replace or remove phases, but the compiler documentation limits
research plugins to nightly or snapshot releases. Do not ship a research plugin
as a production dependency.

A plugin runs with compiler privileges. It can read source, change trees and
fail the build. Treat it like a build-time executable: pin its version, review
its source and reproduce the build in a clean environment.

### Incremental compilation and the optimizer

Build tools such as sbt and Scala CLI use incremental compilation. The compiler
extracts an API from each source file, and the build tool invalidates dependents
when that API changes. TASTy makes the API extraction richer than erased class
files alone. An implementation-only change can avoid recompiling the world; a
public type change cannot.

The Scala optimizer is a separate concern from incremental compilation. As of
Scala 3.8, `-opt` enables local optimizations and `-opt-inline` controls
cross-method inlining. Global inlining assumes the runtime classpath matches the
compile-time classpath; that is a release-build decision, not a default for a
library. The optimizer can break binary compatibility and incremental
compilation if applied indiscriminately. Measure the runtime benefit and keep
the build reproducible.

## Working knowledge

### Inspect the compiler's output

```bash
scalac -version
scala-cli compile .
scalac Hello.scala
ls -1
scalac -print-tasty Hello.tasty
scalac -decompile Hello.tasty
```

`scalac` writes `.class` and `.tasty` files. `-print-tasty` prints a
human-readable tree; `-decompile` shows a source-like view. Use these when a
macro, inline definition or type error does not match the source you wrote.

For an sbt project:

```bash
sbt compile
sbt Test/compile
sbt test
sbt "show Compile/fullClasspath"
```

Inspect the resolved Scala version and dependency eviction before blaming the
compiler. A library compiled for a different Scala binary version can fail
before your source is typechecked.

### Read a TASTy tree

```scala
// Illustrative, not compiled.
import scala.quoted.*
import scala.tasty.inspector.*

class PrintTree extends Inspector:
  def inspect(using Quotes)(tastys: List[Tasty[quotes.type]]): Unit =
    import quotes.reflect.*
    for tasty <- tastys do
      println(tasty.ast.show)
```

The example shows the inspection shape, not a complete build configuration.
Add the TASTy inspector dependency and run it as a separate tool or test. Do not
put inspection code in the application's runtime path.

### Project layout for macros

```text
build.sbt
project/build.properties
macros/src/main/scala/example/Macros.scala
app/src/main/scala/example/Main.scala
app/src/test/scala/example/MainSpec.scala
```

Macros must be compiled before the code that expands them. Put the macro
implementation in a separate module or compilation unit, and make the dependency
direction explicit. An inline definition can live with the API, but its quoted
implementation still needs a compiled macro module.

## Testing and debugging

Test at three levels:

1. **Type-level tests** compile a small source that must succeed, and a source
   that must fail with a specific error.
2. **Expansion tests** inspect the generated tree or run the expanded code on
   representative inputs.
3. **Consumer tests** compile a separate module against the published artifact,
   including its TASTy files.

```bash
scala-cli test .
sbt test
sbt "Test/compile"
```

A macro test that only checks the happy path misses the most common failure:
the expansion compiles for the author's types but not for a caller's type. Add a
negative compilation test for an expected type error and a test that the error
message names the user's expression, not only an internal tree.

For incremental-build failures, run a clean build and compare the classpath,
Scala version and source timestamps. If clean succeeds and incremental fails,
the build tool's API extraction or a macro's non-determinism is the likely cause.
Record the exact command and the previous build state.

## Security

- Macros and compiler plugins execute code at build time. A malicious dependency
  can read files, environment variables or network resources available to the
  build user.
- TASTy contains source structure, positions and documentation. Do not put
  secrets in comments, generated code or source paths that will be published.
- Publishing TASTy is necessary for downstream Scala compilation. Do not strip
  it to hide implementation details; treat it as part of the artifact.
- A compiler plugin runs with compiler privileges. Pin it, review it and avoid
  research plugins in release builds.
- Build reproducibility requires deterministic macro expansion; avoid current
  time, random values, locale, network calls and unordered iteration.
- Treat a downloaded compiler or plugin as executable supply chain. Verify the
  resolver and artifact source.

Scala's type system is not a security boundary at runtime. A value that crosses a
JSON, database, file or network boundary still needs validation. Erasure means a
runtime cast can fail even when the source type looked correct.

## Performance

Compiler performance and runtime performance are different budgets.

**Compile time:**

- Inline expansion and macros increase the typed tree and can multiply
  compilation work.
- Incremental builds depend on stable public APIs; changing a widely used type
  invalidates many dependents.
- Global inlining increases code size and can slow compilation. Enable it for a
  release artifact, not for every local build.
- A clean build is the reproducible baseline; an incremental build is not a
  compiler benchmark unless the previous state is recorded.

**Runtime:**

- Erasure and boxing can allocate; specialization can help only after
  measurement.
- Inline definitions can remove call overhead, but large expansions hurt
  instruction cache and code size.
- Scala.js and Scala Native have different startup, memory and FFI costs from the
  JVM. A JVM benchmark does not transfer to them.
- JVM JIT warm-up means a short benchmark can measure compilation rather than
  steady-state throughput.

Measure with the target backend and a realistic workload. Record the Scala
version, JVM version, build flags, warm-up and input. Do not quote a speedup from
an optimizer flag without a baseline and a reproducible command.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Given ambiguity at the call site | Two candidates are equally specific or imported twice | Make the intended given more specific; remove wildcard imports; add an explicit argument |
| Type error names a compiler-generated method | Inline expansion or desugaring changed the source shape | Inspect with `-print-tasty` or compile a reduced example; fix the source-level type |
| `ClassCastException` after a generic boundary | Erasure removed the type argument; an unchecked cast failed | Pass explicit type evidence or validate the value at the boundary |
| Downstream project cannot compile against a published library | TASTy was missing, stripped or produced by an incompatible compiler | Publish TASTy with the classes; use a compatible Scala 3 version |
| Clean build passes, incremental build fails | Stale API extraction or non-deterministic macro expansion | Clean the build, inspect the macro inputs and report the build-tool state |
| Macro works in the defining module, fails for a consumer | The macro depends on implementation details or an implicit scope that is not exported | Test from a separate consumer module; export the required givens and types |
| Compiler plugin does nothing | The plugin phase was not scheduled or the artifact was not on the compiler classpath | Check `-Xplugin`, phase constraints and the compiler version |
| Release build behaves differently after `-opt` | Global inlining assumed a different runtime classpath | Use a matching classpath or restrict inlining to owned packages |

## Verification

This page is documentation only. No Scala source, macro or benchmark on this page
was compiled or executed. Verify with the compiler and build tool used by the
project:

```bash
scalac -version
scala-cli compile .
scalac Hello.scala
scalac -print-tasty Hello.tasty
scalac -decompile Hello.tasty
sbt compile
sbt Test/compile
sbt test
```

Check that the published artifact contains both `.class` and `.tasty` files.
Compile a separate consumer against the artifact and run its tests. Record the
Scala version, JVM version, build flags and whether the check used a clean or
incremental build. A successful local compile does not prove binary
compatibility, macro behavior for another caller or runtime performance.

## Sources

- Scala 3, TASTy overview: <https://docs.scala-lang.org/scala3/guides/tasty-overview.html>
- Scala 3, metaprogramming: <https://docs.scala-lang.org/scala3/reference/metaprogramming/>
- Scala 3, binary compatibility: <https://docs.scala-lang.org/scala3/reference/language-versions/binary-compatibility.html>
- Scala 3, compiler plugins: <https://docs.scala-lang.org/scala3/reference/changed-features/compiler-plugins.html>
- Scala compiler inliner and optimizer: <https://docs.scala-lang.org/overviews/compiler-options/optimizer.html>

## Related

- `references/languages/scala/scala.md` — type system, givens, collections, sbt,
  JVM interop and application practice.
- `references/languages/families/advanced-java-kotlin.md` — JVM loading, JIT,
  garbage collection and native images.
- `references/engineering/tooling/build-systems.md` — build graphs,
  incremental builds and reproducible artifacts.
