---
title: "Advanced C and C++: memory, ABI and production binaries"
topic: "languages/cpp/advanced-c-cpp"
scope: "Production C and C++ engineering: object lifetime, allocators, templates, coroutines, atomics, ABI stability, CMake architecture, linking, performance and sanitizer-driven debugging"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://eel.is/c++draft/
  - https://en.cppreference.com/w/c/language/object
  - https://itanium-cxx-abi.github.io/cxx-abi/
  - https://learn.microsoft.com/en-us/cpp/build/reference/abi-compatibility
  - https://clang.llvm.org/docs/AddressSanitizer.html
  - https://clang.llvm.org/docs/ThreadSanitizer.html
  - https://cmake.org/cmake/help/latest/
  - https://gcc.gnu.org/onlinedocs/gcc/Optimize-Options.html
related:
  - references/languages/rust/advanced-rust.md
  - references/languages/families/advanced-multi-language.md
  - references/languages/cpp/cpp.md
  - references/engineering/debugging/debugging.md
---

# Advanced C and C++

C and C++ give direct control over storage, layout and timing, which is why they
remain the languages of operating-system interfaces, runtimes, media stacks and
native libraries. That control is safe only when lifetimes, ownership and binary
interfaces are deliberate. Most failures here are not syntax errors; they are
violated invariants the compiler was entitled to assume.

**Coverage: Level 4 (specialist mastery) for C17 and C++20/23.** This page owns
allocator design, ABI stability, coroutine frames, memory ordering, linking and
measurement-driven optimisation. Setup and packaging basics live in
`references/languages/c/c.md`, `references/languages/cpp/cpp.md` and
`references/engineering/tooling/compilers-and-linking.md`.

## Contents

- [C object model and allocators](#the-c-object-and-memory-model)
- [C++ lifetime, templates and coroutines](#c-lifetime-and-value-semantics)
- [Undefined behaviour, concurrency, ABI and CMake](#undefined-behaviour-concretely)
- [Performance, debugging and failures](#performance-engineering)

## When to use this page

- Designing a native library that other languages or teams will link against.
- Diagnosing a crash, corruption or miscompile that appears only in release.
- Choosing an arena, pool or `std::pmr` resource for a latency-sensitive path.
- Stabilising a C++ boundary across compilers or standard-library versions.

## The C object and memory model

A C object has a **storage duration** (automatic, static, thread or allocated),
a **lifetime**, an **effective type** and an **alignment**. Duration decides when
space exists, lifetime decides when access is defined, effective type decides
through which types the object may be read or written, and alignment decides
where it may live.

A pointer to storage is not a pointer to a live object. `free` ends the
lifetime; reading freed bytes is undefined even if the allocator has not
unmapped them. An object declared `int` may be accessed through `int`,
`unsigned int`, a qualified version, or a character type. Accessing it through
`float *` violates the aliasing rules, and the compiler may keep the `int` in a
register and never observe the `float` write. Use `memcpy` for type punning:

```c
#include <string.h>

float reinterpret_bits(int bits) {
    float out;
    memcpy(&out, &bits, sizeof out);   /* defined; compiles to a move */
    return out;
}
```

**Alignment.** `malloc` returns storage aligned for any fundamental type; a
misaligned pointer is UB even if never dereferenced as the larger type.
`aligned_alloc` (C11) needs a multiple of the alignment; `posix_memalign` does not.

**`restrict`** promises that the pointed-to object is accessed only through that
pointer and expressions based on it; overlapping arrays are undefined behaviour,
not a fallback. **Sequencing:** between two sequence points an object may be
modified at most once and read only to determine the stored value. `i = i++` and
`f(i++, i++)` are undefined; C11's "sequenced before" means do not rely on
evaluation order for side effects.

### Allocator engineering

`malloc`/`free` are general-purpose: metadata, locking, fragmentation and
unpredictable latency. Arenas trade individual free for a pointer bump and a
bulk reset; pools trade generality for fixed-size free-list operations;
`std::pmr` lets C++ containers choose a resource without changing their type.

```c
#include <stddef.h>

typedef struct { unsigned char *base; size_t cap; size_t used; } arena;

void arena_init(arena *a, void *buffer, size_t cap) {
    a->base = (unsigned char *)buffer; a->cap = cap; a->used = 0;
}

void *arena_alloc(arena *a, size_t size, size_t align) {
    if (align == 0 || (align & (align - 1)) != 0) return NULL;
    size_t start = (a->used + align - 1) & ~(align - 1);
    if (start > a->cap || size > a->cap - start) return NULL;
    a->used = start + size;
    return a->base + start;
}
```

Compiled with GCC 16 as C17 under ASan/UBSan; the test printed
`sum=9 d=3.5 used=24`. An arena has no individual `free`; reset it at a phase
boundary, and never return an arena pointer to a caller that outlives the reset.

C++ exposes `std::pmr`: `monotonic_buffer_resource` is an arena,
`unsynchronized_pool_resource` a single-threaded pool. Propagation is the trap:
`polymorphic_allocator` does not propagate on copy/move assignment or swap, and
`select_on_container_copy_construction` returns the default resource, so copying
a `pmr` container without its resource changes the allocator.

Handle allocation failure. `malloc` returns `NULL`; C++ `new` throws
`std::bad_alloc` unless `nothrow` is used. On Linux the OOM killer may terminate
the process first, so a null check is necessary but not sufficient. Check
multiplication first: `if (count && size > SIZE_MAX / count) return NULL;`.

## C++ lifetime and value semantics

RAII ties resource release to lifetime. Compiler-generated copy and move
operations are correct when every member manages itself. Write special members
only for a resource-owning primitive, consistently: a destructor or copy
constructor suppresses move generation; a move constructor deletes the copy
constructor; a `noexcept` move lets `std::vector` move.

A moved-from object is valid but unspecified: destroy or assign it, never read
the old value. Copy elision is guaranteed for returning a prvalue, so write
`return Widget{...};`, not `return std::move(Widget{...});`.

`std::launder` is narrow: it applies when a pointer to an object whose lifetime
ended accesses a new object in the same storage, in the standard's specific
const-member, reference-member and union cases. It is not a fix for dangling
pointers. Deletion through a base pointer requires a virtual destructor.

### Templates, concepts and instantiation cost

Templates compile per instantiation: inlining and type-specific optimisation at
the cost of build time, binary size and error complexity.

```cpp
#include <concepts>
#include <cstddef>

template <class T>
concept ByteSink = requires(T sink, const unsigned char *data, std::size_t n) {
    { sink.write(data, n) } -> std::same_as<std::size_t>;
};

template <ByteSink Sink>
std::size_t emit(Sink &sink, const unsigned char *data, std::size_t n) {
    return sink.write(data, n);
}
```

Concepts replace most SFINAE. Recognise `std::enable_if` and `std::void_t` in
older code; do not write new overload sets that depend on substitution failure
for user-facing diagnostics. A concept documents the requirement at the
declaration site, which a `static_assert` inside the body does not.

CRTP gives static polymorphism without a vtable but embeds the base in every
derived ABI; prefer concepts unless the interface is genuinely structural.
Variadic templates should fold rather than recurse:
`(sink.write(data, n) + ...)` compiles faster than a recursive base case.

**Instantiation control.** A header-only template is instantiated in every
translation unit that uses it. For a fixed type set, declare the template in the
header, define it in a `.cpp`, and use `extern template class Registry<Widget>;`
in the header plus `template class Registry<Widget>;` in the source. This cuts
compile time and binary size at the cost of closing the set. Measure with
`-ftime-trace` (Clang) or `/Bt+` (MSVC).

## Coroutines and their frames

A coroutine contains `co_await`, `co_yield` or `co_return`. The compiler builds
a state machine and allocates a **frame** holding the promise, parameters and
locals that live across suspension. The frame is typically heap-allocated;
elision is permitted only in narrow cases, so do not assume a coroutine is
allocation-free.

| Promise member | Role |
| --- | --- |
| `get_return_object()` | Value returned to the caller |
| `initial_suspend()` | Suspend before the body, or start eagerly |
| `final_suspend()` | Suspend at completion; controls frame destruction |
| `yield_value(v)` | Publish a value and return an awaiter |
| `return_void()` / `return_value(v)` | Handle `co_return` |
| `unhandled_exception()` | Handle an exception escaping the body |

C++23 provides `std::generator`; earlier code implemented the promise above by
hand. A hand-written generator with a move-only frame owner was compiled with
GCC 16 as C++20, and a `range(2, 5)` test printed `sum=9`.

```cpp
#include <generator>
std::generator<int> range(int from, int to) {
    for (int i = from; i < to; ++i) co_yield i;
}
```
Lifetime hazards are why many teams restrict coroutines to library code: a
reference parameter in the frame must outlive every suspension; a local captured
by reference in an async lambda dangles when the coroutine dies; a generator that
yields references into its own frame is invalid once destroyed; `final_suspend`
must not be `suspend_never` if the result reads the promise afterwards. Do not
use a coroutine where a loop or callback is clearer.

## Undefined behaviour, concretely

The optimiser may assume UB never occurs, so "it worked in debug" is not
evidence.

| Defect | Example | Symptom | Detector |
| --- | --- | --- | --- |
| Signed overflow | `INT_MAX + 1` | Branch removed, loop miscompiled | UBSan |
| Null dereference | `*p` when `p == NULL` | Crash or following code deleted | ASan, UBSan |
| Out-of-bounds | `a[n]` with `n == len` | Corruption, wrong value | ASan |
| Use after free | Read after `delete` | Works until reuse | ASan, Valgrind |
| Double free | Two owners | Allocator abort | ASan |
| Uninitialised read | `int x; return x;` | Arbitrary value | MSan, Valgrind |
| Data race | Unsynchronised writes | Torn values, lost updates | TSan |

Compile tests with the sanitizer that matches the defect class; one sanitizer
does not find the others. Treat `-Warray-bounds`, `-Wstrict-aliasing`,
`-Wshift-count-overflow` and `-Wreturn-type` as errors in CI.

## Threads, atomics and memory ordering

`std::thread` requires an explicit join or detach; destroying a joinable thread
terminates. `std::jthread` joins in its destructor and carries a
`std::stop_source`, making cooperative cancellation the default.

Atomics are not a substitute for a locking design. They suit counters, flags and
single-producer/single-consumer handoff; for more complex sharing, start with a
mutex. A correct lock-free structure is a research project with a proof.

| Order | Guarantee | Use |
| --- | --- | --- |
| `relaxed` | Atomicity only | Statistics, sequence counters |
| `acquire` | Later accesses cannot move before the load | Consumer of published data |
| `release` | Earlier accesses cannot move after the store | Publisher |
| `acq_rel` | Both, for read-modify-write | Reference counts, queues |
| `seq_cst` | Total order across seq_cst operations | When in doubt; default |

Publishing an immutable object with release/acquire is canonical:

```cpp
#include <atomic>
struct Message { int id; int payload[4]; };
std::atomic<Message *> slot{nullptr};
void publish(Message *m) { slot.store(m, std::memory_order_release); }
Message *consume() { return slot.load(std::memory_order_acquire); }
```

This makes the contents visible to a reader that observes the pointer. It does
not solve reclamation: deleting while a reader holds the pointer is a
use-after-free, which needs hazard pointers, epochs or reference counting. False
sharing is a performance defect: hot atomics on one cache line ping-pong between
cores, so separate them and measure with `perf c2c` instead of guessing.

## ABI and binary interfaces

An ABI is the contract for calling a function: register/stack layout, name
mangling, exception propagation, object and vtable layout, alignment and memory
ownership. C has a per-platform ABI; C++ has no stable cross-compiler ABI.

| Boundary | Across compilers? | Across versions? | Required discipline |
| --- | --- | --- | --- |
| C function, opaque handle | Yes, same platform ABI | Yes if signature unchanged | Fixed-width types, one allocator owner |
| C++ virtual interface + factory | No | Fragile | Same compiler/stdlib, virtual dtor |
| C++ class or template in header | Source-compatible only | No | Rebuild consumers; explicit instantiation |
| `std::string`, `std::vector` by value | No | No | Never cross module/compiler/CRT |
| C++ exception across boundary | One runtime only | No | Catch at boundary; return codes |
| Rust `extern "C"`, `#[repr(C)]` | Yes via C ABI | Yes if layout unchanged | No unwinding across FFI |
| .NET P/Invoke | Yes via C ABI | Yes | Blittable types, calling convention |

Itanium (GCC/Clang on Linux, macOS, Unix) and MSVC differ in mangling, vtable
layout, exception handling and standard-library types. `foo(int)` is `_Z3fooi`
under Itanium and `?foo@@YAHH@Z` under MSVC; `c++filt` and `undname` decode
them. Neither compiler links the other's C++ objects reliably.

**Stable interface recipe.** Export C functions with opaque pointers and status
codes, plus create/destroy. If C++ is required, use a pure-virtual class with a
virtual destructor, factory and destroy function; keep exceptions inside.

```cpp
struct Engine;
extern "C" {
    __attribute__((visibility("default"))) Engine *engine_create(const char *config);
    __attribute__((visibility("default"))) int engine_run(Engine *engine);
    __attribute__((visibility("default"))) void engine_destroy(Engine *engine);
}
```

On Windows replace the attribute with `__declspec(dllexport/dllimport)` behind a
macro. Compile with `-fvisibility=hidden`, or export nothing by default (MSVC),
then export only the intended symbols; fewer exports mean fewer collisions.
**Pimpl** hides layout behind a `std::unique_ptr<Impl>` with out-of-line
destructor and moves, costing an indirection and an allocation while letting
private members change without recompiling consumers. Run `abidiff` in CI when
a shared library ships to third parties.

Native APIs stay at the edge: put each capability behind a narrow interface
whose header contains no `windows.h` or `unistd.h`, implement it per platform,
and translate errors into domain errors. Details:
`references/platforms/windows/advanced-windows-integration.md` and
`references/platforms/linux/advanced-linux-integration.md`.

## CMake architecture

CMake is a build-graph generator. Model **targets** and their usage
requirements; directories are organisation only.

```cmake
cmake_minimum_required(VERSION 3.24)
project(engine VERSION 1.4.0 LANGUAGES C CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
add_library(engine_warnings INTERFACE)
target_compile_options(engine_warnings INTERFACE
  $<$<CXX_COMPILER_ID:GNU,Clang>:-Wall -Wextra -Wpedantic -Wconversion -Wshadow>
  $<$<CXX_COMPILER_ID:MSVC>:/W4 /permissive- /Zc:__cplusplus>)
add_library(engine_core src/core.cpp src/codec.cpp)
target_include_directories(engine_core PUBLIC
  $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
  $<INSTALL_INTERFACE:include>)
target_link_libraries(engine_core PRIVATE engine_warnings)
add_library(engine_shared SHARED src/api.cpp)
target_link_libraries(engine_shared PRIVATE engine_core)
set_target_properties(engine_shared PROPERTIES
  OUTPUT_NAME engine VERSION ${PROJECT_VERSION} SOVERSION 1
  CXX_VISIBILITY_PRESET hidden VISIBILITY_INLINES_HIDDEN ON)

install(TARGETS engine_shared engine_core EXPORT engineTargets
  LIBRARY DESTINATION lib ARCHIVE DESTINATION lib RUNTIME DESTINATION bin)
```

Rules that prevent decay: put include paths and language features on targets
(`PUBLIC`/`PRIVATE`), never in global flags; use generator expressions for
per-compiler options; keep `BUILD_INTERFACE` and `INSTALL_INTERFACE` separate so
installed packages do not point at the build tree; export a package config for
`find_package`; encode the matrix in `CMakePresets.json`; describe cross builds
in a toolchain file. `FetchContent` downloads at configure time with no lockfile:
pin a commit and prefer a package manager for sensitive dependencies.

## Linking and load-time behaviour

| Concern | Linux | Windows |
| --- | --- | --- |
| Shared library | `.so` with `soname` | `.dll` plus import `.lib` |
| Search path | `RPATH`/`RUNPATH`, `$ORIGIN`, `LD_LIBRARY_PATH` | App dir, system dirs, `PATH` |
| Symbol lookup | Global scope, interposition, `LD_PRELOAD` | Import table, `GetProcAddress` |
| Dynamic runtime | glibc, libstdc++ | `/MD`, UCRT |

`$ORIGIN` makes a bundle relocatable: link with
`-Wl,-rpath,'$ORIGIN/../lib'` (single quotes stop shell expansion). On Linux,
also set a `soname` and a version script (`-Wl,--version-script=libengine.map`)
to export only the intended surface. Symbol interposition is a feature and a
hazard: an executable or `LD_PRELOAD` library can override a shared library's
symbol, so two libraries may silently call different code. `-Wl,-Bsymbolic`
binds internal references to the library's own definitions and can break RTTI
and exception identity.

Never statically link `libstdc++` into a shared library beside another C++
runtime: duplicate RTTI, separate exception runtimes and allocator mismatches
follow. Confine C++ to one runtime or expose C.

Plugins use `dlopen(path, RTLD_NOW | RTLD_LOCAL)`, `dlsym` and `dlclose`; never
`dlclose` while its code is executing or its callbacks are reachable. Windows
uses `LoadLibraryExW` with `LOAD_LIBRARY_SEARCH_DEFAULT_DIRS`, `GetProcAddress`
and `FreeLibrary`, plus `AddDllDirectory` rather than the current directory.

## Performance engineering

Measure the workload, not the language. A C++ program can be slower than Python
when it allocates per element, copies strings and defeats the cache.

| Level | Tool | Question |
| --- | --- | --- |
| Whole program | `perf stat -d ./app` | Cycles, instructions, cache/branch misses |
| Function | `perf record -g ./app` | Where is time spent? |

Optimise in this order: algorithm and data layout; remove hot-path allocations;
improve locality (contiguous arrays, fewer pointer chases, structure-of-arrays
for columnar access); `-O2`, then `-O3` only if measured; LTO/PGO for release,
validated by the full suite; hand-written SIMD last. `-march=native` is not
portable and must not ship in a generic binary. PGO and BOLT use profiles for
branch and code layout; vectorisation reports (`-fopt-info-vec-optimized`,
`-Rpass=loop-vectorize`) show whether a loop vectorised before you hand-write
SIMD. Report percentiles, not averages, and state CPU, compiler, flags and input
size.

## Debugging, sanitizers and hardening

| Defect | ASan | UBSan | TSan | MSan | Valgrind |
| --- | --- | --- | --- | --- | --- |
| Heap/stack OOB | Yes | No | No | No | Yes |
| Use-after-free / double free | Yes | No | No | No | Yes |
| Leak | Yes (LSan) | No | No | No | Yes |
| Uninitialised read | No | No | No | Yes | Yes |
| Signed overflow / bad shift | No | Yes | No | No | No |
| Misaligned access | Partial | Yes | No | No | Yes |
| Data race | No | No | Yes | No | Helgrind |

Sanitizers compose poorly: ASan and TSan cannot share a build, and MSan needs
every dependency instrumented. Build separate configurations and test each.

```bash
g++ -std=c++20 -g -O1 -fsanitize=address,undefined -fno-omit-frame-pointer \
    -fno-sanitize-recover=all src/*.cpp tests/*.cpp -o tests-asan
ASAN_OPTIONS=detect_leaks=1:abort_on_error=1 ./tests-asan
g++ -std=c++20 -g -O1 -fsanitize=thread src/*.cpp tests/*.cpp -o tests-tsan
./tests-tsan
clang-tidy src/*.cpp -- -std=c++20 -Iinclude
```

Core dumps are often the only production evidence: `coredumpctl gdb app`, then
`thread apply all bt full` and `info sharedlibrary`. On Windows use WinDbg or
`cdb` with the matching PDB; on macOS `lldb` with the `.dSYM`. Without exact
debug information a backtrace is a list of addresses. `-D_GLIBCXX_ASSERTIONS`
adds cheap standard-library checks to test builds; `gcc -fanalyzer` flags some
lifetime and null-dereference paths. Release hardening:
`-D_FORTIFY_SOURCE=3 -fstack-protector-strong -fstack-clash-protection
-fcf-protection=full -fPIE -pie -Wl,-z,relro,-z,now -Wl,-z,noexecstack`; MSVC
uses `/GS /guard:cf /DYNAMICBASE /NXCOMPAT /HIGHENTROPYVA /CETCOMPAT /sdl`.

## MSVC, GCC and Clang differences

MSVC and the Itanium compilers differ in C++ ABI, standard library, symbol
export defaults, debug format and thread API. MinGW-w64 is not MSVC: it uses the
Itanium C++ ABI and a different runtime, so a C interface is the reliable
bridge. `long` is 32-bit on Windows and 64-bit on Linux x86-64, `wchar_t` is
16-bit on Windows and 32-bit elsewhere, and paths are UTF-16 on Windows. Use
`<cstdint>` types in any structure that crosses a boundary.

## Failure modes

| Symptom | Cause | Diagnosis | Fix |
| --- | --- | --- | --- |
| Crash only at `-O2` | UB exploited by the optimiser | Rebuild `-O1 -g` with ASan/UBSan | Remove the UB |
| Works in debug, hangs in release | Race or uninitialised flag | TSan build | Synchronise; initialise |
| Works on build host only | Newer glibc, missing rpath | `ldd`, `readelf -d`, `LD_DEBUG=libs` | Oldest target, `$ORIGIN` |

## Verification

```bash
cmake --preset release && cmake --build --preset release --parallel
ctest --test-dir build/asan --output-on-failure && ctest --test-dir build/tsan --output-on-failure
ldd build/release/engine | grep -i "not found"   # expect none
nm -D --defined-only build/release/libengine.so
abidiff old/libengine.so.1 new/libengine.so.1
perf stat -r 5 ./before --benchmark; perf stat -r 5 ./after --benchmark
```

The CMake skeleton configured and built under CMake 4.5/Ninja. Compiling proves
the units agree with their headers; running proves the paths work here, but not
the Windows build, ABI compatibility, or the absence of a latent race.

## Sources

- ISO C++ working draft (eel.is): object model, coroutines, atomics, library.
- cppreference: `std::pmr`, `std::jthread`, atomics, feature availability.
- Microsoft Learn: ABI compatibility, `/MD` vs `/MT`, DLL export, PDBs.
- Clang ASan/TSan documentation: detector scope and limitations.

## Related

- `references/languages/rust/advanced-rust.md` — memory safety behind the same C ABI.
- `references/languages/families/advanced-multi-language.md` — ownership and errors across a
  mixed-language system.
- `references/languages/cpp/cpp.md` — language fundamentals and project setup.
- `references/engineering/debugging/debugging.md` — crash triage beyond this workflow.
