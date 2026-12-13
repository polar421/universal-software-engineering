---
title: "Swift runtime and ABI: SIL, ARC, dispatch and binary boundaries"
topic: "languages/swift/swift-runtime-and-abi"
scope: "How Swift lowers source to SIL and native code, represents values and protocols, manages ARC, and preserves binary interfaces across compiler and module boundaries"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.swift.org/documentation/swift-compiler
  - https://github.com/swiftlang/swift/blob/main/docs/SIL/SIL.md
  - https://github.com/swiftlang/swift/blob/main/docs/Runtime.md
  - https://github.com/swiftlang/swift/blob/main/docs/ABIStabilityManifesto.md
  - https://www.swift.org/blog/library-evolution/
  - https://docs.swift.org/latest/documentation/the-swift-programming-language/automaticreferencecounting
  - https://www.swift.org/documentation/concurrency/
related:
  - references/languages/swift/swift.md
  - references/languages/families/swift-objective-c.md
  - references/platforms/macos/macos-compatibility.md
  - references/application-types/mobile/apple.md
---

# Swift runtime and ABI

Swift source is not executed directly. The compiler type-checks it, lowers it
through a Swift-specific intermediate representation, optimises that form, and
then emits LLVM IR and a target binary. The runtime supplies metadata, dynamic
dispatch, reference counting and concurrency support. The boundary between
those layers explains why a small source change can alter binary size, why a
protocol call can allocate, and why a framework built with one compiler may not
load into an app built with another.

This page owns implementation depth. Read `references/languages/swift/swift.md`
for ARC use, concurrency syntax, SwiftPM and app packaging. Read this page when
the question is what the compiler or runtime does underneath that code.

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

- A binary framework fails to load after a compiler or SDK upgrade.
- A protocol-heavy hot path allocates or dispatches dynamically more than
  expected.
- You need to inspect SIL, LLVM IR or a symbol to explain generated code.
- A package uses `@frozen`, `@inlinable` or library evolution and you need to
  know which promises that makes.
- A C or C++ boundary crashes, leaks or violates an ownership rule.
- You are deciding whether to distribute source, a `.swiftmodule`, or a binary
  framework.

## The model

### The compiler pipeline

The Swift compiler performs these stages:

1. **Parse and type-check.** The frontend builds an abstract syntax tree,
   resolves names, checks types and diagnoses invalid code.
2. **Generate raw SIL.** SILGen lowers the typed AST to Swift Intermediate
   Language. Raw SIL retains high-level Swift semantics and is not yet
   canonical.
3. **Run guaranteed and optimisation passes.** Mandatory dataflow passes
   diagnose or fix correctness properties, then optimisation passes reduce
   ownership operations, devirtualise calls, inline and specialize. The result
   is canonical SIL.
4. **Emit LLVM IR.** SIL is lowered to LLVM IR for target-specific optimisation
   and code generation.
5. **Link and package.** The linker combines object files, the Swift runtime and
   system libraries. The module also carries metadata used by other Swift code.

SIL is an SSA-form intermediate representation with Swift-level concepts such
as classes, protocol witness tables, ownership and dynamic casts. It is not a
stable distribution format: textual SIL and binary `.swiftmodule` files are
compiler-version-bound. The ABI is a different promise, and it applies only to
the platforms and library modes that explicitly provide it.

```text
Swift source
  -> parse and type-check
  -> raw SIL
  -> mandatory SIL passes
  -> optimised SIL
  -> LLVM IR
  -> target object code
  -> link with Swift runtime and system libraries
```

### Values, references and metadata

Swift has value types and reference types. A struct or enum is copied according
to its stored properties; a class instance has identity and a reference count.
A struct that contains a class reference is not deeply value-semantic, because
copying the struct copies the reference.

Every class instance has runtime metadata that describes its type, size,
alignment, superclass, vtable and protocol conformances. A class method can be
dispatched through a vtable. A protocol requirement can be dispatched through a
witness table stored with the conforming type. A generic function can be
specialised for concrete types, or use runtime metadata when specialization is
not possible.

| Form | Representation | Dispatch or access | Main cost |
| --- | --- | --- | --- |
| Struct | Inline stored properties | Static field access | Copying large values |
| Enum | Tag plus payload | Switch on tag | Payload layout and indirect cases |
| Class | Heap object plus metadata | Vtable for class methods | Allocation and ARC traffic |
| Protocol value (`any P`) | Existential container plus witness table | Witness table | Boxing and indirect calls |
| Generic `T` | Specialised code or metadata-driven code | Static or witness dispatch | Code size or runtime lookup |
| Closure | Function pointer plus context | Indirect call | Context allocation and captures |

### ARC and ownership in SIL

ARC is compiler-inserted reference counting, not a tracing collector. SIL makes
retain, release, copy and destroy operations visible. The optimizer can move or
delete balanced operations, but it must preserve the object's lifetime for every
use. A `weak` reference must handle the object becoming nil; an `unowned`
reference assumes the object outlives the use and traps if that promise is
broken.

`is_unique` is a SIL-level check of whether a reference has a single strong
owner. It supports copy-on-write implementations for arrays and other
copy-on-write values. The check is an implementation tool, not a language
guarantee that user code can rely on.

The important consequence is that ARC traffic is part of the generated code.
A chain of temporary class objects can produce retain/release pairs even when
the source looks simple. Value types reduce that traffic, but large value copies
have their own cost.

### ABI, module stability and library evolution

These are separate promises:

| Promise | Question it answers | Mechanism |
| --- | --- | --- |
| ABI stability | Can a binary built with an older Swift runtime load code built with a newer compiler? | Stable calling conventions, metadata and runtime entry points |
| Module stability | Can a module built by one compiler be imported by another compiler version? | `.swiftinterface` textual module interface |
| Library evolution | Can a framework add or change API without breaking existing clients? | Resilience, indirect access and layout constraints |
| Source compatibility | Does the same source still compile? | Language and compiler evolution rules |

Swift 5 established ABI stability on Apple's platforms. That does not mean every
Swift platform has a stable ABI, and it does not make a `.swiftmodule` portable
across compiler versions. A binary framework intended for distribution normally
enables library evolution and ships a `.swiftinterface`; the interface is the
compiler-version-independent description clients import.

`@frozen` tells clients that an enum or struct layout will not change. It is a
promise to every client and limits future changes. Without it, a public type in
a library-evolution module is accessed resiliently, often through metadata and
indirect calls. `@inlinable` exposes a function body to clients so it can be
inlined or specialised; that body becomes part of the ABI contract. Do not mark
a body inlinable unless its implementation is safe to expose and stable enough
to support.

### Dynamic dispatch and specialization

Swift uses several dispatch mechanisms:

- Direct calls when the compiler can prove the callee.
- Class vtables for overridable class methods.
- Protocol witness tables for conformances.
- Existential containers for `any Protocol` values.
- Runtime metadata for generics that cannot be specialized.

Whole-module optimisation and cross-module optimisation can expose more direct
calls. Generic specialization can create a separate implementation for a hot
concrete type, which improves speed but increases code size. Protocol
existentials are flexible but can box values and prevent inlining. Choose based
on measured behaviour and API constraints, not on a blanket rule.

### Concurrency runtime

A task is a unit of asynchronous work with a parent, priority, task-local values
and cancellation state. An executor schedules tasks. An actor protects isolated
state, but actor methods can suspend at `await`, so another task may interleave
between suspension points. `Sendable` describes values that can cross isolation
domains safely.

The compiler and runtime enforce part of this model, but not every imported
reference is safe. A C pointer, a global mutable singleton or a database handle
does not become safe because it is called from an actor. The isolation boundary
must match the ownership of the resource.

## Working knowledge

### Inspect the compiler output

The exact flags and emitted text vary by toolchain. Start with the compiler's
help and use a small file so the output is readable:

```bash
swiftc -version
swiftc -help | grep -E 'emit-sil|emit-ir|emit-assembly|whole-module'
swiftc -emit-silgen example.swift > example.raw.sil
swiftc -emit-sil -O example.swift > example.optimized.sil
swiftc -emit-ir -O example.swift > example.ll
swiftc -emit-assembly -O example.swift > example.s
```

Read the SIL in this order:

1. Find the function and its ownership conventions.
2. Check whether class or protocol calls are direct or indirect.
3. Look for `alloc`, `retain`, `release`, `copy_value`, `destroy_value` and
   `is_unique`.
4. Compare raw and optimized SIL; an operation that disappears was redundant or
   was optimized away.
5. Only then inspect LLVM IR or assembly for code generation details.

These commands were not executed for this page. The available flags depend on
the installed Swift toolchain.

### Inspect symbols and interfaces

```bash
nm -m .build/release/libExample.dylib | head
swift-demangle <mangled-symbol>
swiftc -emit-module-interface -enable-library-evolution Sources/Example/Example.swift
```

A `.swiftinterface` is text and is reviewable in a diff. A `.swiftmodule` is a
binary compiler artifact; do not treat it as a stable interchange format. A
framework that ships only a binary module without an interface creates a
compiler-version coupling that is easy to miss until a client upgrades.

### ARC at a boundary

```swift
final class Cache {
    private var entries: [String: Data] = [:]
    var onEvict: ((String) -> Void)?

    func configure() {
        onEvict = { [weak self] key in
            guard let self else { return }
            self.entries.removeValue(forKey: key)
        }
    }
}
```

This example was not executed. It shows the ownership decision: a closure stored
by the object must not strongly retain the object unless the cycle is intended.
`weak` makes the reference optional and requires a nil check. `unowned` is
appropriate only when the referenced object is guaranteed to outlive the
reference; a broken assumption traps.

Use a capture list when the closure outlives the current scope. Do not add
`[weak self]` mechanically to every closure: a closure that is consumed
synchronously does not need it, and making the reference weak can hide a
lifetime bug.

### ABI-safe framework design

For a binary framework:

- Enable library evolution for targets that will be distributed as binaries.
- Emit a `.swiftinterface` and test that a client can compile against it.
- Avoid `@frozen` unless the layout is intentionally fixed.
- Mark only genuinely stable implementations `@inlinable`.
- Keep public types and protocol requirements small; every requirement is a
  client-visible contract.
- Avoid exposing implementation-only types in public signatures.
- Test with a client built by a different compiler version and on a clean
  machine.

A framework that works in the same build as its client has not proved module
stability. Build the client separately, with the interface and without the
framework's source.

### C and C++ interop

Swift can call C through a module map or a system-library target. C pointers are
not managed by ARC. Define ownership in the API: who allocates, who frees, how
long the pointer is valid, and what happens on error. For callbacks, use a C
function pointer plus an opaque context pointer; do not capture a Swift object
directly in a C callback.

C++ interop is version- and toolchain-sensitive. Keep the exposed surface small,
prefer value types and plain functions, and check the current Swift documentation
for the supported C++ features. A C++ type that is not trivially copyable may
need an ownership wrapper rather than a direct Swift value.

### Concurrency and ABI

Actors, tasks and `Sendable` are part of the language and runtime model, but
their implementation continues to evolve. A binary framework that exposes
concurrency types must be tested against the client's Swift runtime and
deployment target. Do not assume that source compatibility implies binary
compatibility for every concurrency feature.

## Testing and debugging

- Compile the smallest reproducer with `-emit-silgen` and `-emit-sil -O`; compare
  the two forms.
- Use `swift test` for behaviour and a separate client package for interface
  compatibility.
- Check ARC behaviour with weak-reference assertions and a memory graph or
  allocations instrument on the target platform.
- Test protocol-heavy code with a fake conformance and inspect whether the call
  is direct in optimized SIL.
- For a crash at a C boundary, reproduce with AddressSanitizer where available
  and inspect the ownership contract before changing Swift code.
- Demangle symbols before searching for them; raw Swift symbols are difficult
  to compare by eye.

```bash
swift test
swift build -c release
swiftc -emit-sil -O Sources/Example/Example.swift > /tmp/example.sil
```

A passing Swift test proves behaviour in the test configuration. It does not
prove that a separately built framework loads, that an interface is stable, or
that a C library's ownership rules are correct.

## Security

- Treat imported C pointers, file descriptors and handles as untrusted until
  their lifetime and bounds are validated.
- Do not expose a generic command or memory-write API through a framework or
  plugin boundary.
- Avoid `unowned` for objects whose lifetime depends on user input or external
  events.
- Do not disable hardened runtime, library validation or code signing to make a
  binary load. Fix the signing and ABI boundary.
- Review `@inlinable` bodies: they expose implementation details and can become
  a security-sensitive part of every client.
- Keep private keys and credentials out of Swift source, logs and crash reports;
  use the platform key store.
- A C or C++ dependency has its own vulnerability and licence surface. It is not
  made safe by being called from Swift.

## Performance

Measure with a release build and a realistic workload. The common levers are:

- **Specialization.** Generic code can be specialized for hot concrete types,
  but specialization increases code size and compile time.
- **Existentials.** `any P` can box and dispatch indirectly. Use a generic or
  concrete type when the hot path does not need runtime polymorphism.
- **ARC traffic.** Reduce temporary class instances and avoid retaining large
  object graphs in closures. Do not assume every `retain`/`release` pair is
  avoidable; the optimizer already removes balanced pairs.
- **Copying.** Large structs can be expensive to copy. Copy-on-write helps only
  when the implementation checks uniqueness and the value is not shared.
- **Inlining.** `@inlinable` can expose optimization opportunities but increases
  client code size and ties clients to the implementation.
- **Concurrency.** Actor hops and executor scheduling cost more than a direct
  call. Do not put CPU-bound work behind an actor unless isolation is required.

No benchmark number belongs in this page without a measurement on the target
toolchain and hardware. Inspect optimized SIL before attributing a cost to a
language feature.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Binary framework fails to load after an SDK update | Compiler/module version mismatch or missing interface | Rebuild the framework; ship a `.swiftinterface`; test a separately built client |
| Client cannot see a new protocol requirement | Library evolution changed the witness table contract | Treat the requirement as an ABI change; version the protocol or add a default implementation |
| Hot protocol call allocates | Value boxed in an existential | Use a generic or concrete type; inspect optimized SIL |
| Memory grows after a screen closes | Closure, delegate or timer retains its owner | Add a capture list; clear stored closures; use `weak` where absence is valid |
| `unowned` access traps | Object died before the reference was used | Use `weak` and handle nil, or fix the ownership graph |
| C callback crashes | Swift object captured or freed before the callback | Use an opaque context with a documented lifetime |
| Framework works in-tree but not for clients | Built without library evolution or interface | Enable the distribution mode and test a separate client |
| `@inlinable` change breaks clients | Body is part of the client-visible contract | Treat it as API; avoid exposing unstable implementation details |

## Verification

This page is documentation-only. No Swift source was compiled and no framework
was built or loaded for this batch. To verify a real project:

1. Build with the release configuration and run the test suite.
2. Emit raw and optimized SIL for one hot function and confirm the dispatch and
   ownership operations you expect.
3. Build a binary framework with library evolution, emit its `.swiftinterface`,
   and compile a separate client against it.
4. Run the client on a clean target machine with the deployment target and
   runtime you support.
5. Exercise a C callback and a weak reference under the memory tooling available
   on the platform.

A successful local build is not evidence of ABI or module stability.

## Sources

- Swift compiler documentation: <https://www.swift.org/documentation/swift-compiler>
- SIL design: <https://github.com/swiftlang/swift/blob/main/docs/SIL/SIL.md>
- Swift runtime: <https://github.com/swiftlang/swift/blob/main/docs/Runtime.md>
- ABI stability manifesto: <https://github.com/swiftlang/swift/blob/main/docs/ABIStabilityManifesto.md>
- Library evolution: <https://www.swift.org/blog/library-evolution/>
- Automatic Reference Counting: <https://docs.swift.org/latest/documentation/the-swift-programming-language/automaticreferencecounting>
- Swift concurrency: <https://www.swift.org/documentation/concurrency/>

## Related

- `references/languages/swift/swift.md` — language use, ARC patterns, concurrency
  syntax, SwiftPM and app packaging.
- `references/languages/families/swift-objective-c.md` — Objective-C interop and
  the shared Apple toolchain.
- `references/platforms/macos/macos-compatibility.md` — Mach-O, bundles,
  hardened runtime and macOS binary compatibility.
- `references/application-types/mobile/apple.md` — iOS app structure, signing and
  App Store delivery.
