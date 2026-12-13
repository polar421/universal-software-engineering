---
title: "Nim: ARC/ORC, macros and C-native builds"
topic: "languages/nim/nim"
scope: "Nim application and systems work: ARC/ORC memory, macros, C interop, nimble, cross-compilation, testing and security"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://nim-lang.org/docs/manual.html
  - https://nim-lang.org/docs/mm.html
  - https://nim-lang.org/docs/macros.html
  - https://nim-lang.org/docs/nimc.html
  - https://nim-lang.org/docs/unittest.html
  - https://nim-lang.org/docs/backends.html
related:
  - references/languages/families/systems-niche.md
  - references/languages/c/c.md
  - references/platforms/cross-platform/build-and-test-matrix.md
  - references/languages/families/embedded-hardware.md
---

# Nim: ARC/ORC, macros and C-native builds

Nim is a statically typed, compiled language that generates C, C++, Objective-C
or JavaScript. It gives the programmer Python-like syntax, generics, object
variants, exceptions, templates and AST macros, but the executable is native and
the memory model is explicit. The default memory manager in current Nim is ORC:
reference counting with cycle collection. ARC is the same ownership model without
cycle collection. Neither is a tracing collector, and both depend on move
semantics to avoid copies.

This page covers the decisions that change a Nim application: ownership, compile
target, macro boundary, C interop, package layout, testing and cross-build
evidence. Language comparison belongs in
`references/languages/families/systems-niche.md`; the C ABI is in
`references/languages/c/c.md`; target-matrix discipline is in
`references/platforms/cross-platform/build-and-test-matrix.md`.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- You are choosing Nim for a CLI, native service, desktop tool, embedded helper
  or C-facing library.
- A reference cycle, copy, destructor or thread transfer needs an ownership
  decision.
- You need to call a C library, export a C ABI, or generate C/C++ for a target
  that Nim does not support directly.
- A macro, template or compile-time function is producing code you cannot
  inspect or debug.
- A build works on the host but the target binary is not executed there.

## The model

### Compilation pipeline

Nim does not emit machine code itself. The compiler parses and type-checks Nim,
expands templates and macros, lowers the program, and emits C, C++, Objective-C
or JavaScript. A native build then invokes the target C/C++ compiler and linker.
This is why a Nim build needs both the Nim compiler and a working C toolchain,
and why C compiler flags matter.

```text
Nim source
  -> parser + semantic analysis
  -> template/macro expansion and lowering
  -> C, C++, Objective-C or JavaScript
  -> C/C++ compiler and linker (native targets)
  -> executable or library
```

The generated C is an implementation detail. Do not edit it and do not treat its
symbol names as a stable API. Use `--nimcache` to inspect generated files when
diagnosing a code-generation or C-compiler problem, then delete the cache.

### ARC and ORC

ARC adds reference counting to types that need ownership. Assignments move a
value where possible; a copy is explicit or required by the operation. ORC adds
cycle collection using trial deletion. The memory-management manual recommends
ORC for new code and documents `--mm:orc` as the default. ARC is useful when the
program has no cycles and the added cycle-collection machinery is unwanted.

The important consequence is that reference-count operations are not atomic.
The runtime moves whole subgraphs between threads rather than sharing counted
references freely. A `ref` value crossing a thread boundary without a channel or
another synchronization boundary is a correctness bug, even if it appears to
work on one core.

```nim
type
  Node = ref object
    value: int
    next: Node

proc makeCycle(): Node =
  result = Node(value: 1)
  result.next = result
```

The cycle above is collectable under ORC. Under ARC it remains allocated unless
the program breaks the cycle. This example was not compiled in this batch.

### Types, effects and errors

Nim is statically typed with local inference, generics, distinct types, object
variants, tuples and `ref`/`ptr` distinctions. A `ref` is a managed reference; a
`ptr` is an unmanaged pointer and can be invalid after its owner dies. Exceptions
are the normal error channel. `CatchableError` is for recoverable failures;
`Defect` represents a programming or runtime invariant failure. Do not catch a
`Defect` and continue as if the state were valid.

```nim
type
  PortError = object of CatchableError

proc parsePort(raw: string): int =
  try:
    result = parseInt(raw)
  except ValueError:
    raise newException(PortError, "port is not an integer")
  if result < 1 or result > 65535:
    raise newException(PortError, "port is outside 1..65535")
```

### Templates and macros

A template is hygienic syntax substitution. A macro receives and returns the
compiler's AST at compile time. Macros are powerful because they can generate
types, procs and control flow; they are dangerous because the generated code is
not visible at the call site unless you inspect it.

```nim
import std/macros

macro debugValue(expression: untyped): untyped =
  result = quote do:
    echo astToStr(`expression`), " = ", `expression`

let answer = 42
debugValue(answer + 1)
```

The macro above is illustrative and was not compiled. `astToStr` is provided by
`std/macros`; `quote do` constructs an AST. Keep macros small, give generated
symbols a clear name, and test the expansion. Do not hide I/O, allocation or
exceptions in a macro that looks like a pure expression.

## Working knowledge

### Project layout

```text
app/
  app.nimble
  config.nims
  src/app.nim
  src/greeting.nim
  tests/test_greeting.nim
  build/                 # generated, not committed
```

`app.nimble` declares package metadata, source directory, binaries and
dependencies. `config.nims` is a NimScript build configuration for project-wide
flags. Keep both under version control; keep `nimcache` and build outputs out.

```nim
# app.nimble
version       = "0.1.0"
author        = "Example Author"
description   = "Small Nim service"
license       = "MIT"
srcDir        = "src"
bin           = @["app"]

requires "nim >= 2.0.0"
```

`nimble` is the package and task runner that ships with the standard toolchain.
It reads the `.nimble` file, resolves dependencies and can run named tasks.
Check the generated `nimble.lock` into the project when the project has
dependencies and the team needs reproducible resolution.

```bash
nim --version
nimble --version
nimble build -d:release
nimble test
```

### A small program and test

```nim
# src/greeting.nim
type
  User* = object
    name*: string
    active*: bool

proc greet*(user: User): string =
  if user.active:
    "hello, " & user.name
  else:
    "inactive user"
```

```nim
# src/app.nim
import greeting

when isMainModule:
  echo greet(User(name: "Ada", active: true))
```

```nim
# tests/test_greeting.nim
import std/unittest
import greeting

suite "greet":
  test "active user":
    check greet(User(name: "Ada", active: true)) == "hello, Ada"

  test "inactive user":
    check greet(User(name: "Ada", active: false)) == "inactive user"
```

```bash
nim c -r src/app.nim
nim c -r tests/test_greeting.nim
nim c -d:release --out:build/app src/app.nim
```

These examples were not compiled here. A release build should still run the
tests; `-d:release` changes optimization and some runtime checks, so a test that
passes only in a debug build is not enough.

### C interop

Nim can import C declarations with `importc`, export a C symbol with `exportc`,
and compile a C file through a pragma or the build system. The C ABI is the
contract; Nim types must match it exactly.

```nim
# math.nim
proc cSqrt(x: cdouble): cdouble {.importc: "sqrt", header: "<math.h>".}

echo cSqrt(9.0)
```

```bash
nim c --passL:"-lm" -r math.nim
```

For a library that C will call:

```nim
proc add*(a, b: int32): int32 {.exportc, cdecl.} =
  a + b
```

```bash
nim c --app:lib --out:libadd.so add.nim
```

`cdecl` selects the C calling convention. The C header must use a compatible
integer width (`int32_t`), and ownership must be written down for pointers,
strings and returned buffers. A Nim `string` is not a C string; use `cstring`
only when the C side expects a null-terminated buffer, and make the lifetime
explicit.

### Threads and channels

Nim threads are OS threads. The `Thread` API and `Channel[T]` provide explicit
transfer; channels copy or move values according to their type. Compile with
thread support when using this API and keep shared mutable data behind a lock,
channel or other synchronization primitive.

```nim
import std/os

var channel: Channel[int]

proc worker() {.thread.} =
  channel.send(42)

channel.open()
var thread: Thread[void]
createThread(thread, worker)
echo channel.recv()
joinThread(thread)
channel.close()
```

This example was not compiled. Do not share a `ref` object between threads just
because both threads can name it; transfer ownership through a channel or use a
documented shared-memory design.

### Cross-compilation

The Nim compiler accepts target selectors such as `--os` and `--cpu`, but the
native build still needs a C toolchain that can produce code for that target.
The generated C must compile and link with the target's headers and libraries.
A successful cross-build is not a successful target run.

```bash
nim c --os:linux --cpu:amd64 --mm:orc --out:build/app-linux src/app.nim
nim c --os:windows --cpu:amd64 --mm:orc --out:build/app.exe src/app.nim
```

Check the exact target spelling for the Nim version in use, and test the
artifact on the target OS or in a documented compatibility environment. For
embedded targets, read `references/languages/families/embedded-hardware.md` and
the target SDK documentation; a hosted Nim runtime is not the same as a
bare-metal runtime.

## Testing and debugging

`std/unittest` provides suites, tests, setup/teardown and `check`. `testament`
is the compiler's test runner and is appropriate for compiler or language
conformance tests, not as a replacement for application tests. Run tests with
`nim c -r` or through a `nimble test` task, and run the release build as a
separate check.

```bash
nim c -r tests/test_greeting.nim
nimble test
nim c -d:release -r tests/test_greeting.nim
```

For debugging, build with debug information and run under GDB or LLDB. Use
`--nimcache` and `--compileOnly` to inspect generated C when the failure is in
code generation or a C compiler warning. `--stackTrace:on` and
`--lineTrace:on` are useful in debug builds; verify the current compiler's
defaults before depending on a trace.

```bash
nim c --debugger:native --out:build/app-debug src/app.nim
gdb --args ./build/app-debug
```

Use `valgrind` only with a compatible build and expect noise from the runtime;
sanitizers apply to the generated C, not to Nim source directly. A crash in the
C backend is still a Nim ownership or ABI bug until proved otherwise.

## Security

- Treat `ptr`, `cast`, `unsafeAddr` and imported C pointers as untrusted until
  their lifetime and bounds are proved. Nim's runtime checks do not cover memory
  outside the language's view.
- Validate lengths before allocation and before passing buffers to C. A `cstring`
  can contain no embedded NUL by construction, but the C callee may still read
  past the terminator if it is given the wrong length.
- Do not build shell commands by string concatenation. Pass argument vectors to
  the process API, or quote with a library that understands the target shell.
- Review `.nimble` tasks and dependencies. Package scripts run with the
  developer's privileges during install or build.
- Do not disable runtime checks (`-d:danger`) in a service that parses untrusted
  input. If a hot path needs it, isolate the path and test its invariants.
- Use OS sandboxing for native plugins. A Nim library loaded into the process is
  not a security boundary.

## Performance

Measure a release build against a realistic workload. Nim's performance comes
from native code generation, value types, move semantics and the absence of a
tracing collector, not from a compiler switch alone.

- Prefer `seq[T]`, arrays and value objects in hot paths; use `ref` when shared
  identity or polymorphism is required.
- Avoid repeated string concatenation in loops. Build into a `string` with
  `add`, or use a `StringStream` when the shape fits.
- Reserve sequence capacity when the final size is known.
- Keep ORC unless profiling shows cycle collection is material; ARC removes
  cycle collection but leaks cycles.
- Check generated C and C compiler flags when a hot loop performs unexpectedly.
- Use `perf`, `valgrind --tool=callgrind`, or platform profilers on the release
  binary. A microbenchmark without a baseline and a workload description is not
  evidence.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Program grows without bound in a long-running service | A reference cycle under ARC | Build with ORC, or break the cycle with a weak reference or explicit teardown |
| Data race or crash after adding threads | A managed reference or mutable global shared without synchronization | Transfer through a channel; guard shared state; compile with thread support |
| C function returns garbage or crashes | Wrong C type, calling convention or ownership | Compare the header, use `cdecl`, match widths and test with a C harness |
| Build fails in generated C | C compiler or target headers do not match the Nim target | Inspect `--nimcache`, install the target toolchain, and check `--passC`/`--passL` |
| Cross-build succeeds but target binary fails | Runtime, libc or CPU assumptions differ | Run on the target; check dynamic dependencies and target architecture |
| Macro expansion is unreadable | Generated identifiers and control flow are hidden | Reduce the macro, use `--expandMacro`, and test the expansion directly |
| Release build behaves differently | Runtime checks or optimization changed the failing path | Reproduce in a release build; do not hide the difference with `-d:danger` |
| Exception is swallowed and state is corrupt | Catching `Defect` or a broad `CatchableError` | Catch only expected errors and restore invariants before continuing |

## Verification

No Nim code on this page was compiled or run in this batch. Verify with the Nim
version the project pins:

```bash
nim --version
nimble --version
nim c -r src/app.nim
nim c -r tests/test_greeting.nim
nimble build -d:release
```

For a C-facing library, compile a small C caller with the same header and link
against the produced library. For a cross-build, run the artifact on the target
OS and record the target, libc, architecture and command. A successful link, a
green unit test on the host, or a generated C file is not proof that the target
program works.

## Sources

- Nim manual: <https://nim-lang.org/docs/manual.html>
- Nim memory management: <https://nim-lang.org/docs/mm.html>
- Nim macros: <https://nim-lang.org/docs/macros.html>
- Nim compiler user guide: <https://nim-lang.org/docs/nimc.html>
- Nim unit testing: <https://nim-lang.org/docs/unittest.html>
- Nim backend integration: <https://nim-lang.org/docs/backends.html>

## Related

- `references/languages/families/systems-niche.md` — Nim, D, Odin, Crystal and
  other compiled-language trade-offs.
- `references/languages/c/c.md` — C memory model, ABI and portability for the
  generated-C boundary.
- `references/platforms/cross-platform/build-and-test-matrix.md` — separate a
  successful cross-build from a target run.
- `references/languages/families/embedded-hardware.md` — bare-metal and RTOS
  constraints when Nim is only the build tool.
