---
title: "Crystal: inferred types, fibers and native builds"
topic: "languages/crystal/crystal"
scope: "Crystal application work: type inference, nilability, fibers and channels, C bindings, Shards, testing, packaging and performance"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://crystal-lang.org/reference/
  - https://crystal-lang.org/reference/master/guides/concurrency.html
  - https://crystal-lang.org/reference/master/syntax_and_semantics/c_bindings/index.html
  - https://crystal-lang.org/reference/master/guides/testing.html
  - https://crystal-lang.org/reference/master/man/shards/index.html
  - https://crystal-lang.org/reference/master/guides/performance.html
related:
  - references/languages/families/systems-niche.md
  - references/languages/ruby/ruby.md
  - references/application-types/web/backend.md
  - references/engineering/testing/testing.md
---

# Crystal: inferred types, fibers and native builds

Crystal is a statically typed, compiled language with Ruby-like syntax. The
compiler infers local and method types across the program, checks nilability,
and emits native code through LLVM. Concurrency uses lightweight fibers scheduled
by the runtime; parallelism is opt-in. C bindings are part of the language rather
than an external generator. The result is a small native program with Ruby-like
expression, but the compiler is whole-program and errors can surface far from
the line that caused them.

This page covers the decisions that matter in a Crystal application: type
inference boundaries, nil handling, fiber scheduling, C interop, Shards, tests,
release builds and the failure modes that differ from Ruby. Language comparison
is in `references/languages/families/systems-niche.md`. Ruby's object model and
Rails practice are in `references/languages/ruby/ruby.md`; backend architecture
is in `references/application-types/web/backend.md`.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- You are choosing Crystal for a CLI, API service, background worker or native
  tool and need to know the compiler and runtime constraints.
- A type-inference error, union type or nil check is blocking a build.
- You need to call a C library, expose a C entry point, or ship a static binary.
- Fibers appear to block, starve or race under load.
- A Shards dependency is missing, duplicated or incompatible with the target.

## The model

### Whole-program type inference

Crystal does not require type annotations on every local variable or method.
It infers types from the code that calls a method, then checks all call sites
against the inferred signature. This is not dynamic typing: a method has one
type-checked body for the program, and an invalid call is a compile error. It
also means that an unused or unreachable branch can still affect inference, and
that a library method's accepted types are the union of what its callers pass.

```crystal
class User
  getter name : String
  getter active : Bool

  def initialize(@name : String, @active : Bool)
  end
end

def greet(user : User) : String
  user.active ? "hello, #{user.name}" : "inactive user"
end

puts greet(User.new("Ada", true))
```

The example was not executed. Explicit parameter and return types are useful at
public boundaries: they document the contract and stop an accidental union from
spreading through the program. Local variables can stay inferred.

### Nil is a union member

`Nil` is a type. `String?` is shorthand for `String | Nil`. The compiler rejects
a call on a value that may be nil unless control flow proves otherwise. `if
value` and `case` narrow the type; `not_nil!` asserts, and a wrong assertion is a
runtime exception. Prefer an explicit branch or a default over `not_nil!`.

```crystal
def display(name : String?) : String
  if name
    name.upcase
  else
    "anonymous"
  end
end
```

A method that returns `nil` in one path and a value in another returns a union.
That union propagates until it is handled. This is useful, but it makes public
API return types part of the design, not an afterthought.

### Fibers, the event loop and parallelism

A fiber is a lightweight execution context. `spawn` creates one; the scheduler
runs runnable fibers on an event loop. A fiber yields when it performs a
supported blocking operation, such as waiting on a channel or socket. A long CPU
loop or a blocking C call does not yield and can stall other fibers on that
thread.

Crystal is concurrent by default but not parallel by default. Parallel execution
requires an execution context or runtime configuration; check the concurrency
and parallelism guides for the version in use. Do not assume that `spawn` uses a
new OS thread.

```crystal
channel = Channel(Int32).new

spawn do
  channel.send(42)
end

puts channel.receive
```

`Channel` is typed and provides synchronization. A buffered channel can hold a
fixed number of values; an unbuffered channel rendezvous with a receiver. Close a
channel when no more values will arrive and handle `Channel::ClosedError` where
the consumer can outlive the producer.

### C bindings are typed declarations

`lib` declares an external library, `fun` declares a C function, and `struct`
declares a C layout. The compiler does not verify the C header for you. A wrong
width, calling convention or struct layout corrupts data. Use `@[Link]` to name
the library and test the binding with a small C harness.

```crystal
@[Link("m")]
lib LibM
  fun sqrt(value : Float64) : Float64
end

puts LibM.sqrt(9.0)
```

The example was not compiled. C strings need explicit conversion: a Crystal
`String` is not a `UInt8*` with a terminator. Use `to_unsafe` only while the
string is alive, and keep the pointer out of code that can outlive it. For
callbacks, keep a reference to the Crystal object and define who owns it.

## Working knowledge

### Project layout

```text
app/
  shard.yml
  shard.lock
  src/app.cr
  src/greeting.cr
  spec/spec_helper.cr
  spec/greeting_spec.cr
  bin/                    # generated, not committed
```

`shard.yml` declares the package, targets, Crystal version and dependencies.
`shard.lock` records resolved versions and should be committed for an
application. A library usually commits `shard.yml` but not a lock file, because
its consumers resolve dependencies.

```yaml
name: app
version: 0.1.0
authors:
  - Example Author <example@example.invalid>
description: Small Crystal service
license: MIT
crystal: ">= 1.0.0"

targets:
  app:
    main: src/app.cr
```

```bash
crystal --version
shards install
shards build
crystal spec
crystal build src/app.cr -o bin/app --release
```

`shards build` builds the targets declared in `shard.yml`. A direct
`crystal build` is useful for a one-file experiment but bypasses the target
definition. Use one path in CI so the local build and release build agree.

### A small HTTP service

The standard library includes an HTTP server. It is enough for a small internal
service, health endpoint or webhook receiver; a larger application usually adds
a routing and middleware layer.

```crystal
require "http/server"

server = HTTP::Server.new do |context|
  case context.request.path
  when "/health"
    context.response.content_type = "text/plain"
    context.response.print "ok"
  else
    context.response.status_code = 404
    context.response.print "not found"
  end
end

address = server.bind_tcp(8080)
puts "Listening on http://#{address}"
server.listen
```

This example was not executed. `server.listen` blocks the main fiber. The
handler must not perform unbounded CPU work or a blocking C call without moving
it off the scheduler. Set explicit request limits at the reverse proxy as well
as in the application; a stdlib server is not a complete production edge.

### C interop

Crystal can call a C library without a binding generator:

```crystal
@[Link("sqlite3")]
lib LibSQLite3
  type Database = Void*

  fun open(filename : UInt8*, db : Database*) : Int32
  fun close(db : Database) : Int32
end

db = Pointer(Void).null
status = LibSQLite3.open("app.db".to_unsafe, pointerof(db))
raise "sqlite open failed: #{status}" unless status == 0
LibSQLite3.close(db)
```

This example was not compiled or run. It shows the important boundary: the
header's `sqlite3**` becomes `Database*`, and `NULL` is represented by a null
pointer. Do not copy it as a complete SQLite wrapper; the real header has many
more declarations and ownership rules. For a C library that returns allocated
memory, the Crystal side must call the matching free function.

### Shards and dependencies

Shards resolves Git and path dependencies. A dependency is source code compiled
into the program; it can run macros at compile time. Review the dependency's
`shard.yml`, licence, Crystal version constraint and macro use. `shards update`
changes resolution; `shards install` follows the lock file.

```yaml
dependencies:
  example:
    github: example/example
    version: ~> 1.2
```

Pin a version range that matches the API used by the project. A Git branch or
`HEAD` dependency is not reproducible. If the dependency compiles native C code,
the target needs the same headers and libraries as the build host.

## Testing and debugging

The standard `Spec` library provides `describe`, `it`, `before_each`,
`after_each`, expectations and mocks. `crystal spec` compiles and runs the spec
suite. A spec that only checks the happy path does not prove the service behaves
under invalid input, closed channels or a failing C call.

```crystal
require "spec"
require "../src/greeting"

describe "greet" do
  it "greets an active user" do
    greet(User.new("Ada", true)).should eq("hello, Ada")
  end

  it "marks an inactive user" do
    greet(User.new("Ada", false)).should eq("inactive user")
  end
end
```

```bash
crystal spec
crystal spec spec/greeting_spec.cr
crystal tool format --check
```

For a compile-time failure, reduce the program to the smallest call that
reproduces it and read the whole type error. Crystal errors often point at the
call site while the cause is in an inferred union or a macro expansion. Use
`crystal build --verbose` to see the compiler and linker commands.

At runtime, build a debug binary and use GDB or LLDB. For a release-only crash,
rebuild with debug information and the same optimization level. A fiber deadlock
is often an unbuffered channel with no receiver or a blocking call that never
yields; reproduce it with a small timeout and a stack dump.

## Security

- Treat `Pointer`, `to_unsafe`, `uninitialized` and C structs as unsafe until
  bounds and lifetime are proved. Crystal's array and string bounds checks do
  not extend through a raw pointer.
- Validate C string lengths and encodings at the boundary. A Crystal `String` is
  UTF-8; a C library may expect bytes, a different encoding or a null terminator.
- Do not use `not_nil!` on input that can be absent. Raise a domain error or
  return a typed failure instead.
- Do not build shell commands by interpolation. Use process arguments and
  validate executable names.
- Review macros and dependencies. Both can execute code at compile time with the
  build user's privileges.
- Run untrusted plugins in a separate process. A Crystal library loaded into the
  process shares its memory and permissions.
- Use TLS and authentication at the edge for an HTTP service; the stdlib server
  does not make an exposed endpoint safe by itself.

## Performance

Crystal compiles to native code through LLVM. Performance still depends on
allocation, bounds checks, dispatch and scheduling.

- Build with `--release` for production and measure the same binary you ship.
- Avoid allocating a new string for every log line or JSON field in a hot path.
- Prefer `Slice`, `StaticArray` and pre-sized buffers when the size is bounded.
- Do not use `not_nil!` or unsafe casts to remove checks in a hot loop unless a
  test and a profile justify the invariant.
- Keep CPU-bound work off the event loop or run it in a separate execution
  context where the runtime version supports it.
- Measure with `perf`, `valgrind --tool=callgrind` or platform tools; use a
  repeatable workload and report the hardware, build mode and input size.
- A benchmark that only measures a micro-function does not predict service
  latency under concurrency.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Type error points at a caller, not the method | Whole-program inference produced an unexpected union | Add explicit parameter/return types and reduce the call graph |
| `Nil assertion failed` in production | `not_nil!` on an optional value | Handle the nil branch or return a typed error |
| One request stalls all fibers | CPU loop or blocking C call on the scheduler thread | Yield, move to a worker/execution context, or use a non-blocking API |
| Deadlock after `spawn` | Unbuffered channel with no receiver, or a missed close | Bound the channel, add a timeout, and close producers |
| C call corrupts memory | Wrong type width, struct layout or ownership | Check the header, use a C harness, and match alloc/free |
| Build fails after `shards update` | A dependency changed its Crystal or API requirement | Read the lock diff, pin a compatible version, and rebuild |
| Release binary crashes but spec passes | Optimization or a release-only code path | Rebuild with debug info and run the failing integration scenario |
| `shards install` cannot find a compiler | No Crystal toolchain on the build machine | Install the compiler first; Shards is not a compiler installer |

## Verification

No Crystal code on this page was compiled or run in this batch. Verify with the
compiler the project pins:

```bash
crystal --version
shards install
crystal spec
crystal build src/app.cr -o bin/app --release
./bin/app
```

For a C binding, build a tiny C caller with the same header and link it against
the same library. For a service, send a request to `/health` and an unknown path,
then verify status codes and logs. For a fiber bug, run the reproducer repeatedly
with a timeout and inspect the stack of the blocked process. A successful build
does not prove the C ABI or the scheduler behaviour.

## Sources

- Crystal language reference: <https://crystal-lang.org/reference/>
- Crystal concurrency guide: <https://crystal-lang.org/reference/master/guides/concurrency.html>
- Crystal C bindings: <https://crystal-lang.org/reference/master/syntax_and_semantics/c_bindings/index.html>
- Crystal testing guide: <https://crystal-lang.org/reference/master/guides/testing.html>
- Shards manual: <https://crystal-lang.org/reference/master/man/shards/index.html>
- Crystal performance guide: <https://crystal-lang.org/reference/master/guides/performance.html>

## Related

- `references/languages/families/systems-niche.md` — Crystal, Nim, D, Odin and
  other compiled-language trade-offs.
- `references/languages/ruby/ruby.md` — the object model Crystal resembles, and
  where Rails practice does not transfer.
- `references/application-types/web/backend.md` — routing, validation and
  deployment above the HTTP server.
- `references/engineering/testing/testing.md` — test levels and evidence beyond
  a single spec suite.
