---
title: "Dart VM and compiler: Kernel, JIT, AOT and native boundaries"
topic: "languages/dart/dart-vm-and-compiler"
scope: "How Dart source becomes Kernel, JIT or AOT code, and how isolates, the collector, snapshots and dart:ffi behave at runtime"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://dart.dev/tools/dart-compile
  - https://dart.dev/language/isolates
  - https://dart.dev/interop/c-interop
  - https://dart.dev/tools/hooks
  - https://github.com/dart-lang/sdk/blob/main/pkg/kernel/README.md
related:
  - references/languages/dart/dart.md
  - references/languages/families/advanced-other-languages.md
  - references/application-types/mobile/mobile.md
---

# Dart VM and compiler

Dart has one language front end and several execution paths. The common front
end produces Kernel, a typed intermediate form. The Dart VM can run that form
with JIT compilation, compile it ahead of time, or package it as a snapshot. The
web backends consume the same program but emit JavaScript or WebAssembly instead
of native code. The differences that matter in production are not syntax
differences: they are when code is compiled, what metadata remains at runtime,
which libraries exist on the target, and how memory crosses an isolate or native
boundary.

This page owns the compiler and runtime boundary. Language basics, null safety,
package layout and Flutter application setup are in
`references/languages/dart/dart.md`. Mobile lifecycle and store delivery are in
`references/application-types/mobile/mobile.md`.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- Choosing between `dart run`, `dart compile exe`, `aot-snapshot`,
  `jit-snapshot`, Kernel, JavaScript and WebAssembly.
- A release build behaves differently from a JIT run, or a package works only
  on one target.
- Designing isolate communication for a CPU-bound, I/O-bound or long-lived
  worker.
- Calling a C library through `dart:ffi` and deciding who owns native memory.
- A native executable starts slowly, allocates too much, or crashes only after
  AOT compilation.
- Reviewing a native-asset build hook or a dynamic library load for supply-chain
  risk.

Read `references/languages/dart/dart.md` for the language model and Flutter
integration. Read `references/languages/families/advanced-other-languages.md`
when comparing Dart with other managed or native runtimes.

## The model

### One front end, several backends

The Dart compiler pipeline has four useful boundaries:

```text
Dart source
  -> parser and static analysis
  -> Kernel AST (typed, serializable intermediate form)
  -> JIT, AOT snapshot, executable, JavaScript or WebAssembly backend
  -> process, browser or runtime image
```

The common front end is shared by the command-line tools, the analyzer and the
Flutter toolchain. Kernel is a small high-level language derived from Dart. It
is designed for whole-program analysis and transformation, and it can be
serialized as binary or text. The Kernel package itself is unstable and has no
semver contract; treat its internal API as an implementation detail, not a
stable plugin surface.

The VM does not interpret Dart source. It consumes Kernel and either compiles
methods as they become hot or compiles the program ahead of time. A JIT run can
therefore use runtime feedback, while an AOT executable cannot.

### JIT, AOT and snapshots

| Form | Command | Contains | Best use |
| --- | --- | --- | --- |
| JIT run | `dart run bin/app.dart` | VM plus JIT-compiled code | Development, tests, profiling |
| Self-contained executable | `dart compile exe` | Machine code plus a small Dart runtime | Native CLI or server deployment |
| AOT snapshot | `dart compile aot-snapshot` | Machine code without the runtime | Embedding in a host with a matching runtime |
| JIT snapshot | `dart compile jit-snapshot` | Intermediate code plus a training-run profile | Repeatable JIT startup with trained hot code |
| Kernel module | `dart compile kernel` | Portable Kernel AST | Tooling, deferred loading, portable packaging |
| JavaScript | `dart compile js` | JavaScript | Browser deployment |
| WebAssembly | `dart compile wasm` | Wasm module and support files | Browser deployment where supported |

A self-contained executable is architecture-specific. An AOT snapshot is also
architecture-specific and does not include the VM runtime. A Kernel module is
portable across operating systems and CPU architectures, but startup is slower
than architecture-specific AOT output. A JIT snapshot is architecture-specific
and depends on a training run; if the training workload is not representative,
the optimized code is not representative either.

The web backends are not the Dart VM. Code that depends on `dart:io`,
`dart:ffi`, mirrors or VM service APIs does not run in a browser. The compiler
can reject the import or tree-shake an unused path, but a runtime branch that is
reachable in the browser still needs a browser-compatible implementation.

### Isolates and the memory boundary

Each isolate has its own heap, event loop and garbage collector. Ordinary Dart
objects are not shared between isolates. Communication uses `SendPort` and
`ReceivePort`; `Isolate.run` is the concise form for a one-shot computation.
The result of `Isolate.run` is transferred rather than copied when the runtime
can transfer it, and the worker verifies that the objects are allowed to cross.

```dart
import 'dart:isolate';

Future<int> countMatches(String text, String term) {
  return Isolate.run(() {
    var count = 0;
    var start = 0;
    while (true) {
      final index = text.indexOf(term, start);
      if (index < 0) return count;
      count++;
      start = index + term.length;
    }
  });
}
```

The closure must be sendable, and so must the result. A socket, file handle,
`ReceivePort`, isolate-local native pointer or closure that captures unsendable
state cannot cross. For a long-lived worker, use `Isolate.spawn` and define a
message protocol with request ids and explicit shutdown. A worker that crashes
must report the error to the parent; an unhandled isolate error is not silently
converted into a normal result.

Isolates are a scheduling and memory-isolation mechanism, not a security
sandbox. A malicious isolate can still consume CPU, memory and process-wide
resources. If the code is untrusted, use an OS process, a separate runtime or a
platform sandbox.

### The collector

The VM manages the heap per isolate. New objects are allocated in a young
generation and promoted as they survive; the exact collector policy is a VM
implementation detail and can change between releases. The practical rules are
stable:

- Allocation is cheap until it is not. Short-lived objects are usually cheaper
  than a large retained graph, but allocation rate still drives collection work.
- Retaining a large object keeps its reachable graph alive. A cache without an
  eviction policy is a memory leak with a friendly name.
- Finalizers are not a resource-management plan. Close files, sockets and native
  allocations explicitly.
- A collection pause is per isolate. A busy isolate does not stop the whole
  process, but it can still miss a latency budget.
- Memory pressure from native buffers is invisible to the Dart collector unless
  the native allocation is accounted for and released by the binding.

Use DevTools memory views and heap snapshots to distinguish a Dart leak from
native memory that Dart does not own. A rising resident set with a flat Dart
heap points at native memory, mapped files, a subprocess or a cache outside the
managed heap.

### Native memory and `dart:ffi`

`dart:ffi` lets native-platform Dart code call C APIs and read or write native
memory. The binding has three layers:

1. A native library is opened, or a code asset is supplied by a build hook.
2. A Dart `NativeFunction` signature describes the C ABI.
3. A `Pointer`, `Struct`, `Union`, `Array` or opaque type describes memory.

```dart
import 'dart:ffi';
import 'dart:io';

typedef NativeAdd = Int32 Function(Int32 left, Int32 right);
typedef DartAdd = int Function(int left, int right);

void main() {
  final library = DynamicLibrary.open('libexample.so');
  final add = library.lookupFunction<NativeAdd, DartAdd>('example_add');
  print(add(2, 3));
}
```

This example is illustrative and was not compiled. The library name differs by
platform (`libexample.so`, `libexample.dylib`, `example.dll`), and the symbol must
use the platform's C calling convention. For a small surface, manual lookup is
clear. For a large C header, generate bindings with `package:ffigen` and review
the generated signatures rather than hand-writing ABI details.

Dart build hooks can compile or download native assets such as C, C++ or Rust
libraries and expose them as code assets. The `@Native` annotation binds an
`external` Dart declaration to a native symbol supplied by the asset. This is
convenient, but it adds build-time code execution and a native supply chain.
Review the hook, pin its inputs and test the produced asset on each target.

Native memory is not managed by the Dart collector. Every `malloc`, `calloc`,
library allocation or mapped buffer needs an owner and a release path. Do not
retain a `Pointer` after the library that owns the memory is unloaded or the
native object is destroyed. A wrong pointer or struct layout can corrupt memory
or terminate the process; a Dart exception cannot repair that.

## Working knowledge

### Inspect what a build produces

```bash
dart --version
dart pub get
dart analyze
dart compile exe bin/app.dart -o build/app
dart compile aot-snapshot bin/app.dart
dart compile kernel bin/app.dart -o build/app.dill
dart compile js web/main.dart -o build/main.js
```

`dart compile exe` produces a standalone executable. `aot-snapshot` produces a
`.aot` file that needs a matching `dartaotruntime` or host. A Kernel `.dill` is
portable but not self-contained: the receiving runtime must understand the
Kernel version. The JavaScript output needs the web bootstrap and the package
dependencies that support the web target.

### Test the release form, not only the JIT form

```bash
dart run bin/app.dart --help
./build/app --help
printf 'input\n' | ./build/app
```

Run the same smoke path against the compiled artifact. Check command-line
arguments, working-directory assumptions, asset lookup, native library loading,
locale and error output. A JIT run can resolve a source-relative asset that the
compiled artifact does not copy.

For an AOT build, verify that the program does not depend on `dart:mirrors`,
runtime `Type` names, dynamic invocations that the compiler cannot see, or a
package that is native-only. A successful compile is not proof that every
reachable path is supported.

### Keep isolate messages bounded

Keep a long-lived worker protocol small: request id, payload, error and an
explicit shutdown message. A worker that only sends one result is simpler with
`Isolate.run`; a worker that receives many jobs needs a timeout and a bounded
queue. The detailed port lifecycle and Flutter platform-channel examples are in
`references/languages/dart/dart.md`.

### Native allocation with an explicit owner

```dart
import 'dart:ffi';
import 'package:ffi/ffi.dart';

void useNativeBuffer() {
  final buffer = calloc<Uint8>(4096);
  try {
    // Pass buffer to a native function, or fill it from Dart.
    buffer[0] = 42;
  } finally {
    calloc.free(buffer);
  }
}
```

The binding must know whether the native function takes ownership of the
pointer. If it does, the Dart side must not free it. If it borrows it, the Dart
side must keep it alive for the call. Document the contract next to the binding.

## Testing and debugging

`dart test` runs on the Dart VM. It does not automatically prove an AOT build or
a browser build. Add a release-smoke job that compiles the same entry point and
runs a small set of paths. For a Flutter app, `flutter test` and a widget test
still do not prove a device build; run the platform artifact on the target.

| Boundary | Test | What it proves |
| --- | --- | --- |
| Pure Dart logic | `dart test` | Deterministic unit behaviour on the VM |
| Isolate protocol | Worker with fake messages and a timeout | Message shape, errors and shutdown |
| FFI binding | Host harness with valid and invalid arguments | ABI, memory ownership and error path |
| AOT executable | Build and run the artifact | Compilation and startup path |
| Web target | Browser test in the supported browser | Web-compatible imports and APIs |
| Flutter platform channel | Device/emulator test | Host implementation and permission path |

For JIT debugging, `dart run --enable-asserts` enables assertions and
`dart run --observe` exposes the VM service to DevTools. Do not expose that
service on an untrusted network. An AOT executable has less runtime metadata;
use structured logs, OS crash dumps and a native debugger for native faults.
`dart analyze` catches type and import errors that a successful runtime path may
never exercise.

When a release-only failure appears, compare the compilation target, the
resolved package versions, the asset manifest and the native library search
path. Rebuild from a clean checkout and run the exact artifact. A difference
between `dart run` and the compiled binary is usually an asset, reflection,
native-library or tree-shaking assumption, not a random runtime bug.

## Security

- Treat every native library and build hook as executable supply chain. A hook
  runs build-time code; a dynamic library can read process memory and call OS
  APIs. Pin sources and review the build script.
- Do not load a library from an untrusted directory. Prefer a code asset or an
  absolute path controlled by the application.
- Validate every pointer, length and struct layout at the FFI boundary. Do not
  trust a length supplied by a script, file or network peer.
- Keep secrets out of Dart source, logs, crash reports and generated Kernel
  files. A Kernel module contains program structure and constants; it is not an
  encrypted artifact.
- Do not expose the VM service, debug port or an administrative HTTP endpoint on
  a public interface.
- An isolate is not a security boundary. Use an OS process or platform sandbox
  for untrusted code, and apply resource limits outside the isolate.
- Audit packages that use build hooks, native assets or platform channels. A
  package can execute code before the application starts.

## Performance

Start with the target artifact and a repeatable workload:

```bash
/usr/bin/time -v ./build/app <workload>
dart run --observe bin/app.dart
```

JIT and AOT have different warm-up and peak-performance behaviour. A JIT run can
optimize hot code using actual types; AOT pays less warm-up but cannot use the
same runtime feedback. A short benchmark that measures JIT startup is not a
measurement of steady-state throughput. A JIT snapshot trained on a narrow input
can make a different workload slower.

The first-order costs are usually:

1. **Startup:** runtime initialization, asset loading, native library loading and
   Kernel or snapshot size.
2. **Allocation:** retained object graphs and high allocation rates increase
   collection work.
3. **Isolate messaging:** large messages copy or transfer memory; chatty
   per-item messages add scheduling overhead.
4. **Native calls:** FFI crossings are not free, and a blocking native call on
   the UI isolate freezes the app.
5. **Code size:** tree shaking removes unreachable Dart code, but native assets,
   fonts and data files remain part of the package.

Measure with the actual target, release mode and representative data. Do not
quote a speedup without the command, hardware, build mode and workload.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `dart run` works, compiled executable cannot find an asset | Asset was resolved relative to the source tree | Declare and load the asset through the package asset mechanism; test the artifact |
| AOT build rejects a library or reflection path | The target lacks `dart:mirrors` or a VM-only library | Remove the dependency, isolate it behind a target-specific implementation, or keep a JIT/server target |
| Isolate throws "illegal argument in isolate message" | An unsendable object crossed the port | Send primitives, records, typed data or a serialized representation |
| Worker never responds | The reply port was not sent, the listener was closed, or the worker crashed | Add a ready handshake, request timeout and error channel |
| Process crashes after an FFI call | Wrong signature, struct layout, lifetime or ownership | Regenerate bindings, verify the C ABI and document who frees the memory |
| Memory grows with a flat Dart heap | Native allocations or mapped files are not owned by the collector | Track native allocations and free them explicitly; inspect RSS and native leaks |
| Web build fails on `dart:io` or `dart:ffi` | Native-only import reached a web target | Split the implementation by target and keep the web path free of native imports |
| Build is slow or output is unexpectedly large | Kernel/snapshot mode, retained debug data or native assets | Compare build modes, inspect the artifact and remove unused assets |

## Verification

This page is documentation only. No Dart program, native library or benchmark on
this page was compiled or executed. Verify the following on the SDK and target
you actually ship:

```bash
dart --version
dart pub get
dart analyze
dart test
dart compile exe bin/app.dart -o build/app
./build/app --help
dart compile aot-snapshot bin/app.dart
dart compile js web/main.dart -o build/main.js
```

Record the SDK version, target OS and architecture, build command, package
lockfile and whether the test ran on the JIT VM, an AOT artifact, a browser or a
device. A successful `dart analyze` proves static consistency, not runtime
behaviour. A successful desktop build does not prove Flutter Android or iOS
behaviour, store signing or platform-channel integration.

## Sources

- Dart, `dart compile`: <https://dart.dev/tools/dart-compile>
- Dart, isolates: <https://dart.dev/language/isolates>
- Dart, C interop with `dart:ffi`: <https://dart.dev/interop/c-interop>
- Dart, build hooks and native assets: <https://dart.dev/tools/hooks>
- Dart SDK, Kernel package: <https://github.com/dart-lang/sdk/blob/main/pkg/kernel/README.md>

## Related

- `references/languages/dart/dart.md` — language basics, null safety, pub and
  Flutter integration.
- `references/application-types/mobile/mobile.md` — mobile lifecycle, signing,
  store delivery and cross-platform release constraints.
- `references/languages/families/advanced-other-languages.md` — runtime
  comparison with Swift, Zig, Julia and other non-mainstream languages.
