---
title: "Zig: comptime, allocators and cross-compilation"
topic: "languages/zig/zig"
scope: "Zig comptime, explicit allocators, error unions, build.zig, C interop, cross-compilation and testing"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://ziglang.org/documentation/master/
  - https://ziglang.org/learn/overview/
  - https://ziglang.org/learn/build-system/
  - https://ziglang.org/download/
related:
  - references/languages/families/systems-niche.md
  - references/languages/c/c.md
  - references/platforms/cross-platform/build-and-test-matrix.md
---

# Zig: comptime, allocators and cross-compilation

Zig is a systems language built around explicitness. There is no hidden
allocation, no operator overloading, no exceptions and no preprocessor. Memory
comes from an allocator passed through the call graph; failure is an error union
in the return type; generics and reflection are ordinary code evaluated at
compile time. The same toolchain ships a C compiler and cross-compilation
support, which makes Zig useful even in projects that are not written in Zig.

This page covers the language model and the build boundary. Zig's place among
D, Odin, Nim, C and Rust is in
`references/languages/families/systems-niche.md`. C memory and ABI details are
in `references/languages/c/c.md`; multi-platform build matrices are in
`references/platforms/cross-platform/build-and-test-matrix.md`.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- You are evaluating Zig for a CLI, native library, build tool, game support
  code or embedded component and need to know what the language guarantees.
- You need to expose a C ABI from Zig, consume a C library, or use `zig cc` as a
  cross-compiler.
- A memory bug, allocator lifetime or error-propagation path is unclear.
- You need to cross-compile for another OS or architecture and want to separate
  a successful link from a successful run.
- You are reviewing a `build.zig` or a dependency that executes build-time code.

## The model

### No hidden control flow or allocation

Zig tries to make the cost and failure of an operation visible. A function that
can allocate takes an allocator. A function that can fail returns an error
union. A function that can panic says so through the operation that panics.
There are no exceptions, no constructors, no destructors and no implicit
conversions that allocate.

```zig
const std = @import("std");

pub fn duplicate(allocator: std.mem.Allocator, input: []const u8) ![]u8 {
    const copy = try allocator.alloc(u8, input.len);
    errdefer allocator.free(copy);
    @memcpy(copy, input);
    return copy;
}

pub fn main() !void {
    const allocator = std.heap.page_allocator;
    const copy = try duplicate(allocator, "hello");
    defer allocator.free(copy);
    std.debug.print("{s}\n", .{copy});
}
```

The example is illustrative and was not compiled in this batch. `page_allocator`
is a simple allocator suitable for demonstration; production code usually
chooses an allocator based on lifetime and allocation size. The important part
is that the caller owns the returned slice and must free it with the same
allocator.

`defer` runs at scope exit, including on error returns. `errdefer` runs only
when the function returns an error after that point. They are not a garbage
collector: a pointer stored in a longer-lived structure still needs an owner and
a documented lifetime.

### Errors are values

An error union `!T` is either a value of type `T` or an error set value. `try`
propagates an error to the caller; `catch` handles it; `errdefer` cleans up on
the error path. Error sets are inferred unless declared explicitly.

```zig
const ParseError = error{ Empty, TooLarge };

fn parsePort(raw: []const u8) ParseError!u16 {
    if (raw.len == 0) return error.Empty;
    const value = std.fmt.parseInt(u16, raw, 10) catch return error.Empty;
    if (value == 0) return error.Empty;
    return value;
}
```

Do not use `catch unreachable` for input that can actually be invalid. It
asserts that the error cannot happen; in safe modes it panics, and in unsafe
modes it is undefined behaviour. Use a real error, a default with a documented
policy, or an explicit panic only for a programmer invariant.

### comptime is the metaprogramming model

`comptime` evaluates code during compilation. Types are values, so a generic
function can take a type parameter and return a type. `anytype` accepts a value
whose type is inferred at the call site. Reflection uses `@typeInfo`, `@TypeOf`
and builtins rather than a separate macro language.

```zig
fn max(comptime T: type, a: T, b: T) T {
    return if (a > b) a else b;
}

fn sum(comptime T: type, values: []const T) T {
    var total: T = 0;
    for (values) |value| total += value;
    return total;
}

test "generic helpers" {
    try std.testing.expectEqual(@as(i32, 7), max(i32, 3, 7));
    try std.testing.expectEqual(@as(i64, 6), sum(i64, &[_]i64{ 1, 2, 3 }));
}
```

Compile-time execution is powerful, but it is still code with a cost and a
failure mode. Deep comptime recursion can exhaust the compiler; a large
comptime table increases compile time and binary size. Keep generated code
small enough to inspect and compile within the project's budget.

### Allocators are a design decision

Zig has no global allocator hidden in the runtime. A library that allocates
takes an allocator parameter; an application chooses the allocator at the top
and passes it down. Common choices have different lifetimes:

| Allocator | Best for | Main risk |
| --- | --- | --- |
| General-purpose/debug allocator | Development, leak detection, mixed lifetimes | Slower; not ideal for every hot path |
| Arena | Request- or phase-scoped allocations freed together | Any pointer used after the arena is freed |
| Fixed buffer | Predictable, bounded allocation | Exhaustion must be handled |
| Page allocator | Large, page-aligned allocations | Wasteful for small objects |
| C allocator | Interop with C libraries | Must match the C allocator's ownership rules |

Choose the allocator by lifetime, not by benchmark folklore. If a request owns
an arena, every allocation that must outlive the request needs a different
owner. If a cache owns a general-purpose allocator, define an eviction policy
and a maximum size.

### Build and cross-compilation

`zig init` creates a `build.zig`, `build.zig.zon` and a source tree. The build
script is Zig code; it can add executables, libraries, tests, generated files
and install steps. The build API changes between Zig releases, so treat an
existing `build.zig` as source that must be checked against the compiler you
use.

```zig
const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const exe = b.addExecutable(.{
        .name = "app",
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });
    b.installArtifact(exe);

    const tests = b.addTest(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });
    const run_tests = b.addRunArtifact(tests);
    const test_step = b.step("test", "Run unit tests");
    test_step.dependOn(&run_tests.step);
}
```

```bash
zig version
zig build
zig build test
zig build -Doptimize=ReleaseSafe
zig build -Dtarget=x86_64-windows-gnu
```

The target triple selects the object format, ABI and libc. `zig build` can
cross-compile without a target sysroot for many combinations because Zig ships
libc headers and compiler-rt. That is a build capability, not a runtime test:
the produced binary must still be executed on the target OS (or under a
documented compatibility layer) before claiming support.

### C interop

Zig can import C headers with `@cImport`, export a C ABI symbol with `export
fn`, and compile C/C++ with `zig cc`/`zig c++`. The C ABI is the stable boundary;
Zig's own ABI and standard-library types are not a stable plugin ABI across
compiler versions.

```zig
const c = @cImport({
    @cInclude("stdio.h");
});

export fn add(a: c_int, b: c_int) c_int {
    return a + b;
}
```

When exposing a C API, define ownership in the header comments: who allocates,
who frees, which allocator, whether strings are null-terminated, and what happens
on error. A Zig `[]const u8` is not a C string; it has a length and is not
necessarily null-terminated. Use the sentinel type or copy into a buffer that
the C caller expects.

## Working knowledge

### Project shape

```text
app/
  build.zig
  build.zig.zon
  src/main.zig
  src/parser.zig
  src/parser_test.zig
  tests/integration.zig
```

`build.zig.zon` declares the package metadata and dependencies. A dependency is
source code that runs in the build; review its build script and pin its
content. Do not assume a package is trustworthy because it compiles.

### Safety modes

Zig's build modes trade checks for speed:

| Mode | Bounds/overflow/null checks | Use |
| --- | --- | --- |
| `Debug` | On | Development, tests |
| `ReleaseSafe` | On | Production where safety matters |
| `ReleaseFast` | Off | Measured hot paths with tests covering the invariants |
| `ReleaseSmall` | Off | Size-constrained targets with careful review |

Undefined behaviour is still possible in safe modes when the code violates a
language invariant that the checks cannot see, especially around `@ptrCast`,
`@alignCast`, freed memory and C interop. Safety modes are not a proof.

## Testing and debugging

Unit tests are `test` blocks in the source or imported test files. The test
allocator detects leaks when the test runner checks it. `zig build test` is the
normal entry point; add an integration step when the test needs a real process,
file or network socket.

```zig
const std = @import("std");
const parser = @import("parser.zig");

test "rejects an empty port" {
    try std.testing.expectError(error.Empty, parser.parsePort(""));
}

test "accepts a valid port" {
    const port = try parser.parsePort("8080");
    try std.testing.expectEqual(@as(u16, 8080), port);
}
```

Debugging tools depend on the target. On Linux, use GDB/LLDB, `strace` and the
sanitizers available for the C libraries you link. Zig's own safety checks catch
many bounds, overflow and invalid-pointer cases in Debug and ReleaseSafe, but a
use-after-free in ReleaseFast may be silent. Build the failing case in
ReleaseSafe before concluding that the bug is fixed.

## Security

- Validate lengths before allocation and arithmetic. A multiplication for a
  buffer size can overflow; use checked arithmetic and reject unreasonable
  sizes.
- Treat `@intCast`, `@ptrCast`, `@alignCast` and `@bitCast` as assertions about
  invariants. A wrong cast is undefined behaviour, not a recoverable error.
- Do not expose `std.heap.page_allocator` or a raw pointer to untrusted code
  without an ownership contract.
- Keep C strings and slices distinct. A missing sentinel or an embedded NUL can
  truncate a path or a protocol field.
- Review build scripts and dependencies. `build.zig` is executed at build time
  with the developer's privileges.
- Use OS sandboxing for untrusted plugins or scripts. Zig's compile-time checks
  do not create a runtime security boundary.

## Performance

Start with a ReleaseSafe or ReleaseFast build and a measured workload. Do not
compare a Debug build with a release build and attribute the difference to the
language.

- Choose the allocator by lifetime; arena allocation can remove many frees, but
  it increases peak memory.
- Prefer contiguous arrays and struct-of-arrays layouts for hot loops; measure
  cache behaviour rather than assuming.
- Use `@Vector` and SIMD intrinsics only after the scalar version is correct and
  profiled.
- Keep error unions explicit in hot paths; `try` is cheap, but a deep chain of
  error handling is still code.
- Reduce comptime work if compile time or binary size becomes the bottleneck.
- Profile with `perf`, `valgrind`, `strace` or platform tools; a microbenchmark
  without a baseline is not evidence.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `error: expected type ... found ...` after a compiler upgrade | The standard library or build API changed | Read the release notes, update the code and pin the compiler used by CI |
| Use-after-free only in `ReleaseFast` | Arena or allocator memory was freed while a pointer remained | Reproduce in Debug/ReleaseSafe; fix ownership; add a test with the same lifetime |
| `error: integer overflow` in a safe build | Arithmetic exceeded the destination type | Use a wider type, checked arithmetic, or explicitly handle the overflow |
| C library returns corrupted data | Struct layout, calling convention or sentinel mismatch | Verify the C header and ABI; test with a C harness on the same target |
| Cross-build succeeds but the program crashes on target | libc, runtime or target assumptions differ | Run on the target; check dynamic dependencies and syscall behaviour |
| Build script fails after `zig init` from an older project | `build.zig` API drift | Compare with the `zig init` output for the installed compiler and migrate deliberately |
| Test allocator reports a leak | An allocation was not freed on every path | Add `defer`/`errdefer` at the owner, or move the allocation to a scoped arena |
| `@intCast` panics at runtime | The value does not fit the destination type | Validate the range before casting or return an error |

## Verification

This batch is documentation-only. No Zig code on this page was compiled or
executed, and no benchmark or cross-target run was performed. Verify against the
compiler the project pins:

```bash
zig version
zig build
zig build test
zig build -Doptimize=ReleaseSafe
zig build -Dtarget=x86_64-windows-gnu
```

Run the built binary on each target OS you claim, not only through a
compatibility layer. Exercise the error paths with invalid input and a failing
allocator, and run the tests under the test allocator so leaks fail the build.
If the project uses `zig cc`, compile one C file with the same flags and compare
the resulting behaviour with the project's normal compiler.

## Sources

- Zig language reference: <https://ziglang.org/documentation/master/>
- Zig overview: <https://ziglang.org/learn/overview/>
- Zig build system: <https://ziglang.org/learn/build-system/>
- Zig downloads and release notes: <https://ziglang.org/download/>

## Related

- `references/languages/families/systems-niche.md` — Zig, D, Odin, Nim and
  other systems-language trade-offs.
- `references/languages/c/c.md` — C memory model, ABI and portability, which
  matter at the Zig/C boundary.
- `references/platforms/cross-platform/build-and-test-matrix.md` — separating a
  cross-build from a native run.
