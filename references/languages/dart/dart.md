---
title: "Dart: sound null safety, isolates and Flutter integration"
topic: "languages/dart/dart"
scope: "Dart null safety, isolates, async, pub, AOT and JIT builds, Flutter integration and testing"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://dart.dev/language
  - https://dart.dev/language/isolates
  - https://dart.dev/tools/pub/packages
  - https://dart.dev/tools/dart-compile
related:
  - references/languages/families/advanced-other-languages.md
  - references/application-types/mobile/mobile.md
  - references/application-types/mobile/android.md
---

# Dart: sound null safety, isolates and Flutter integration

Dart combines a familiar object-oriented surface with a sound static type
system, a single-threaded event loop per isolate, and a toolchain that can run
code just in time for development or compile it ahead of time for release. The
language is also the implementation language of Flutter, but Dart is a general
language with its own package manager, server and command-line use cases, and
tests. This page explains the parts of Dart that change application
architecture: nullability, isolate isolation, asynchronous control flow, and
the JIT/AOT split.

The runtime-level comparison with Swift, Zig, Julia and the other advanced
runtimes is in `references/languages/families/advanced-other-languages.md`.
Mobile lifecycle, signing and store delivery are in
`references/application-types/mobile/mobile.md` and
`references/application-types/mobile/android.md`. This page does not repeat
those application-level procedures.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- You are starting a Dart command-line tool, server component or package and
  need to choose a project layout, SDK constraint and build mode.
- A Flutter application has jank, an isolate communication bug, or a platform
  channel that deadlocks or blocks the UI isolate.
- You need to decide whether a Dart package should be published, vendored or
  kept private, and which lockfile policy applies.
- A team is moving code between the Dart VM, AOT executables and the web
  compiler and needs to know what changes at each boundary.
- You are reviewing a Dart change for null-safety mistakes, unawaited futures,
  unsendable isolate messages or package supply-chain risk.

## The model

### Sound null safety

Dart's null safety is sound when the whole program, including dependencies, is
opted in. A variable of type `String` cannot hold `null`; a nullable variable
has type `String?`. The compiler performs flow analysis so that a null check,
an early return, or a pattern match promotes a nullable value to a non-nullable
one inside the guarded region.

```dart
String greeting(String? name) {
  if (name == null || name.trim().isEmpty) {
    return 'hello, anonymous';
  }
  // Flow analysis promotes name to String here.
  return 'hello, ${name.trim()}';
}
```

`late` postpones initialization but does not make a value nullable. A `late`
field that is read before assignment throws a `LateInitializationError` at
runtime. Use it for values that are genuinely initialized by a lifecycle
method, not to silence the analyzer. The `!` operator asserts non-null and
throws if the assertion is wrong; it is a runtime check, not a proof.

Null safety does not remove the need to validate external data. JSON, platform
channel replies, environment variables and user input arrive as dynamic or
nullable values. Parse them at the boundary into typed objects, and keep
`dynamic` out of the domain layer.

### Isolates, not shared threads

Each Dart isolate has its own heap, its own event loop and its own garbage
collector. Isolates do not share mutable objects. They communicate by sending
messages over ports; the receiving isolate gets a copy, except for a small set
of transferable types. That design removes data races on ordinary objects, but
it does not make every object sendable.

`Isolate.run` is the shortest way to move a pure computation off the main
isolate in current SDKs. It spawns an isolate, runs the callback, returns the
result and shuts the isolate down. For long-lived workers, use
`Isolate.spawn` with a `ReceivePort` and `SendPort` pair, and define an explicit
message protocol.

```dart
import 'dart:isolate';

Future<int> countPrimes(int limit) {
  return Isolate.run(() {
    var count = 0;
    for (var n = 2; n <= limit; n++) {
      if (_isPrime(n)) count++;
    }
    return count;
  });
}

bool _isPrime(int n) {
  if (n < 2) return false;
  for (var d = 2; d * d <= n; d++) {
    if (n % d == 0) return false;
  }
  return true;
}
```

The callback passed to `Isolate.run` must be sendable. A closure can capture
sendable values, but it must not capture isolate-local handles or unsendable
state. If in doubt, use a top-level or static function and pass the data
explicitly. The result must also be sendable. If the SDK in use does not provide
`Isolate.run`, use `Isolate.spawn` with ports instead of assuming the newer API
exists.

Sendable values include primitive values, strings, lists and maps whose
elements are sendable, `SendPort`, and certain transferable buffers. Sockets,
file handles, `ReceivePort` objects, closures that capture isolate-local state
and most native resources are not sendable. Sending a large typed buffer by
copy can dominate the computation; use the documented transferable buffer type
when ownership can move instead of being copied.

### Event loop, futures and streams

Dart code runs on an event loop. Synchronous code runs to completion before the
loop dispatches the next event. A `Future` represents one eventual value; a
`Stream` represents a sequence. `async`/`await` is syntax over futures, not a
separate thread. Awaiting a future yields control so other events can run, but
CPU-bound code between awaits still blocks the isolate.

```dart
Future<void> loadAll(List<Uri> uris) async {
  final results = await Future.wait(
    uris.map((uri) async {
      final response = await fetch(uri);
      return parse(response);
    }),
  );
  for (final item in results) {
    consume(item);
  }
}
```

`Future.wait` fails fast by default when one future fails, but the other
futures continue running; decide whether to cancel, ignore or collect their
errors. An unawaited future can fail after the surrounding function has
returned, producing an unhandled asynchronous error. Enable the analyzer's
`unawaited_futures` lint where appropriate, and use `unawaited()` only when the
fire-and-forget behaviour is deliberate and the error path is handled.

### JIT, AOT and the web target

The Dart VM runs JIT code during development, which supports fast edit-run
cycles and runtime introspection. Release executables use AOT compilation. The
web target compiles Dart to JavaScript or WebAssembly through a different
backend, and not every library is available there.

| Target | Typical command | Important constraint |
| --- | --- | --- |
| JIT run | `dart run bin/app.dart` | Development speed; runtime reflection may exist |
| Native executable | `dart compile exe bin/app.dart` | AOT; `dart:mirrors` is not available |
| AOT snapshot | `dart compile aot-snapshot bin/app.dart` | Needs a matching runtime to execute |
| JavaScript | `dart compile js web/main.dart` | Browser APIs and package compatibility differ |
| Flutter release | `flutter build <target>` | Flutter toolchain and platform SDK are involved |

A successful JIT run does not prove that the AOT build works. Reflection,
dynamic imports, asset paths, native libraries and tree shaking can behave
differently after compilation. Build the release artifact and run the paths
that depend on those features.

### Pub and project shape

A Dart package is described by `pubspec.yaml`. Applications commit
`pubspec.lock` so every environment resolves the same versions; reusable
packages generally do not commit a lockfile, because consumers must resolve
against their own SDK and dependency graph. Follow the repository's policy, but
do not mix the two models silently.

```text
my_tool/
  bin/my_tool.dart
  lib/src/parser.dart
  lib/my_tool.dart
  test/parser_test.dart
  pubspec.yaml
  analysis_options.yaml
```

```yaml
name: my_tool
description: A small command-line tool.
publish_to: none
environment:
  sdk: ">=3.0.0 <4.0.0"
dependencies:
  args: ^2.0.0
dev_dependencies:
  lints: ^5.0.0
  test: ^1.25.0
```

The lower SDK bound is a compatibility promise. If the code uses a language
feature introduced later, raise the bound rather than letting older SDKs fail
with a confusing parse or analyzer error. `publish_to: none` prevents an
internal package from being published accidentally.

Common commands:

```bash
dart pub get
dart pub upgrade
dart pub outdated
dart analyze
dart format --output=none --set-exit-if-changed .
dart test
dart run bin/my_tool.dart --help
dart compile exe bin/my_tool.dart -o build/my_tool
```

`dart pub upgrade` changes the lockfile; `dart pub get` resolves it. Review the
diff before committing. A dependency can be sound for null safety and still be
unmaintained, platform-incompatible or a supply-chain risk.

## Working knowledge

### Flutter integration boundary

A Flutter app runs Dart on the UI isolate, which builds and lays out widgets,
and on a raster thread and platform thread managed by the engine. Platform
channels carry messages between Dart and the host platform (Kotlin/Java on
Android, Swift/Objective-C on Apple platforms). Those calls are asynchronous;
they do not make the underlying platform work free, and they should not be
issued from a widget's `build` method.

Keep the boundary narrow:

- Put platform channel calls in a service or controller, never in `build`.
- Validate and type the reply before it enters application state.
- Do not send large byte arrays through a method channel if a streaming or
  shared-memory mechanism is available and appropriate.
- Treat a missing plugin implementation, a denied permission and a platform
  exception as normal failure paths.
- Test the Dart-side contract with a fake implementation, then test the real
  channel on a device or emulator.

`dart:ffi` is a different boundary: it calls native code directly and is not
available on the web. A native crash in FFI code can terminate the process; a
Dart exception cannot be caught across an invalid native call. Keep the native
surface small, document ownership of every pointer, and run the native library
under sanitizers where the platform permits it.

### Packages and privacy

A package's public surface is what is exported from `lib/<package>.dart`.
Files under `lib/src/` are implementation details by convention and should not
be imported by consumers. Use `part`/`part of` sparingly; it couples files into
one library and makes the public surface harder to see.

For internal packages, prefer a monorepo or a private package repository over
copying source between applications. Record the source repository and review
process in the package metadata. For published packages, check the licence,
the publisher identity, the release history and whether the package supports
the platforms you target.

## Testing and debugging

`package:test` is the standard test runner. Keep pure logic in `lib/` so it can
be tested without a Flutter widget tree or a platform device.

```dart
import 'package:test/test.dart';
import 'package:my_tool/my_tool.dart';

void main() {
  group('parsePort', () {
    test('accepts a valid port', () {
      expect(parsePort('8080'), 8080);
    });

    test('rejects a value above the port range', () {
      expect(() => parsePort('70000'), throwsFormatException);
    });
  });
}
```

Use `dart test --coverage=coverage` and the repository's coverage tool if the
project requires a gate. Coverage shows which lines ran, not whether the
assertions are meaningful. Add tests for null boundaries, malformed JSON,
cancelled futures, isolate errors and platform-channel failures.

For debugging:

```bash
dart run --enable-asserts bin/my_tool.dart
dart run --observe bin/my_tool.dart
dart analyze
dart test --reporter expanded
```

`--enable-asserts` enables `assert` statements in JIT runs; release AOT builds
do not execute them. The observatory/DevTools endpoint is a development tool,
not a production service. Do not expose it on a public interface. For Flutter
frame problems, use the performance overlay and DevTools frame chart; a desktop
build is not evidence that a mobile device renders at the target frame rate.

## Security

Dart's type system is not a security boundary at process boundaries. Validate
every value that arrives from JSON, a platform channel, a file, a socket or a
subprocess. Do not use `dynamic` to avoid writing a parser; write the parser and
test its failure cases.

- Keep secrets out of `pubspec.yaml`, source, logs and crash reports.
- Treat `dart:io` file paths as untrusted. Resolve them, reject traversal where
  the application exposes a path, and avoid following symlinks blindly.
- Do not pass user data through a shell string. Use `Process.run` with an
  argument list, and validate the executable path.
- Audit third-party packages before adding them. A package can execute code at
  build time through build hooks or native assets; review those paths.
- Do not expose the VM service, a debug port or an administrative HTTP endpoint
  on an untrusted network.
- In Flutter, keep platform permissions minimal and explain why each is needed.
  A permission granted to the app is available to every plugin that runs in it.

A sandbox that runs untrusted Dart code needs an OS-level boundary. Dart
isolates are isolation for scheduling and memory, not a security sandbox
against malicious native code or a compromised runtime.

## Performance

Measure with a release build, a realistic workload and a baseline on the same
machine. Useful first steps:

```bash
dart compile exe bin/my_tool.dart -o build/my_tool
/usr/bin/time -v build/my_tool <workload>
dart run --observe bin/my_tool.dart
```

For CPU-bound work, move the work to an isolate and keep the UI or request
isolate responsive. For I/O-bound work, use asynchronous APIs and bound the
number of concurrent operations; an unbounded `Future.wait` can exhaust file
descriptors, sockets or memory. Avoid `dynamic` in hot paths, avoid rebuilding
large collections in loops, and prefer typed lists for numeric buffers when the
data is genuinely numeric.

The Dart VM's JIT can optimize hot code, but a short benchmark that never warms
up measures compilation as much as execution. AOT builds remove JIT warm-up but
also remove runtime reflection. Do not compare a JIT development run with an
AOT release run and call the difference a language improvement.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `Null check operator used on a null value` | `!` asserted a nullable value that was null at runtime | Replace the assertion with a check, a default or a typed parse at the boundary |
| `LateInitializationError` | A `late` field was read before its lifecycle assignment | Initialize in the constructor or make the nullable state explicit |
| UI freezes while parsing a large payload | CPU-bound work ran on the UI isolate | Move pure work to `Isolate.run` or a worker isolate; stream large inputs |
| `Invalid argument(s): Illegal argument in isolate message` | A non-sendable object was sent to an isolate | Send primitives, typed buffers or a serialized representation; keep native handles in the owning isolate |
| Unhandled asynchronous error after a function returns | A future was not awaited and no error handler was attached | Await it, return it, or attach an explicit `catchError`/`unawaited` policy |
| AOT build fails or behaves differently from `dart run` | Reflection, dynamic imports or an unsupported library | Remove the unsupported feature, adjust the SDK constraint and test the release artifact |
| Flutter platform call hangs | The channel was called during `build` or before the engine/plugin was ready | Move the call to a lifecycle callback or controller; add a timeout and a failure path |
| Package resolves locally but not in CI | Lockfile or SDK constraint differs | Commit the application lockfile, pin the SDK in CI, run `dart pub get` from a clean checkout |

## Verification

This batch is documentation-only. No Dart code on this page was compiled or
executed, and no performance claim was measured. Run the following against the
toolchain and platform you actually ship:

```bash
dart --version
dart pub get
dart analyze
dart format --output=none --set-exit-if-changed .
dart test
dart compile exe bin/my_tool.dart -o build/my_tool
./build/my_tool --help
```

For a Flutter application, also run `flutter doctor -v`, `flutter analyze`,
`flutter test` and a release build for each target. A successful desktop build
does not prove Android or iOS behaviour, store signing, platform-channel
integration or device performance. Record the SDK version, target platform and
the exact commands that ran.

## Sources

- Dart language tour: <https://dart.dev/language>
- Dart isolates: <https://dart.dev/language/isolates>
- Dart pub packages: <https://dart.dev/tools/pub/packages>
- Dart compilation: <https://dart.dev/tools/dart-compile>

## Related

- `references/languages/families/advanced-other-languages.md` — runtime
  comparison with Swift, Zig, Julia and other non-mainstream runtimes.
- `references/application-types/mobile/mobile.md` — mobile architecture,
  signing and store delivery across Flutter and native toolkits.
- `references/application-types/mobile/android.md` — Android SDK, Gradle,
  Compose, native code and Play release constraints.
