---
title: "C: portable systems programming without a safety net"
topic: "languages/c/c"
scope: "C compilation and linking, object and memory model, undefined behaviour, toolchains, sanitizers, ABI and cross-platform packaging"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://www.open-std.org/jtc1/sc22/wg14/www/docs/n3096.pdf
  - https://gcc.gnu.org/onlinedocs/
  - https://clang.llvm.org/docs/
  - https://pubs.opengroup.org/onlinepubs/9699919799/
  - https://www.securecoding.cert.org/
related:
  - references/languages/cpp/cpp.md
  - references/languages/rust/rust.md
  - references/engineering/tooling/compilers-and-linking.md
  - references/engineering/debugging/debugging.md
---

# C

C is the smallest widely available systems language: a thin, stable mapping from
source to machine behaviour with almost no runtime. It is the language of
kernels, firmware, language runtimes, embedded libraries and the ABI that other
languages call through. Its power and its danger come from the same property:
the compiler assumes the program obeys the rules, and the rules include several
that are easy to break without noticing.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The compilation model](#the-compilation-model)
- [The object model](#the-object-model)
- [Undefined behaviour](#undefined-behaviour)
- [Working knowledge](#working-knowledge)
- [Platform notes](#platform-notes)
- [Cross-compilation and packaging](#cross-compilation-and-packaging)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Writing or reviewing a C library, daemon, CLI tool or firmware component.
- Diagnosing a crash, corruption or impossible-looking optimisation result.
- Deciding between static and shared linking, or designing a stable C ABI.
- Porting C between Linux, Windows and macOS, or building with MSVC and GCC.
- Setting up sanitizers, fuzzing or static analysis for an existing codebase.

For C++ (RAII, templates, exceptions, STL) read
`references/languages/cpp/cpp.md`. For memory-safe systems code with C-level
control, read `references/languages/rust/rust.md`. For linker-level detail read
`references/engineering/tooling/compilers-and-linking.md`.

## The compilation model

A C program is built from **translation units**. Each `.c` file is preprocessed
(including headers), compiled to an object file, and linked with libraries into
an executable or shared object.

```text
foo.c  -> cpp -> foo.i -> cc1 -> foo.s -> as -> foo.o
bar.c  -> ...                                      +-> ld -> app
libc, libm, third-party .a/.so --------------------/
```

The important consequences:

- **Declarations are promises; definitions are storage.** A header tells the
  compiler a function exists and what its signature is. The linker checks that
  something defines it. A mismatched declaration compiles and fails at link
  time, or worse, links and misbehaves.
- **`static` at file scope means internal linkage.** The symbol is private to
  the translation unit. `static` inside a function means static storage
  duration, not "constant".
- **`inline` does not guarantee inlining.** It changes linkage rules. A
  `static inline` function in a header gets a private copy per translation
  unit; an `inline` function without `extern` needs one external definition
  somewhere.
- **Headers are textual inclusion.** Order matters, macros leak, and a header
  included twice must be idempotent. Use include guards or `#pragma once`;
  prefer the guard because it is standard.
- **The linker resolves names, not types.** C has no name mangling. Two
  translation units can disagree about a function's parameter types and the
  linker will happily connect them.

### Header hygiene

```c
/* include/db.h */
#ifndef DB_H
#define DB_H

#include <stddef.h>

typedef struct db db;              /* opaque: callers cannot size it */

enum db_status { DB_OK = 0, DB_ERR_IO = 1, DB_ERR_NOMEM = 2 };

db *db_open(const char *path);
int  db_put(db *d, const char *key, const void *val, size_t len);
const void *db_get(db *d, const char *key, size_t *len);
void db_close(db *d);

#endif /* DB_H */
```

Opaque types keep the struct layout out of the ABI, so fields can change
without recompiling callers. The cost is an allocation and a pointer
indirection. Document the lifetime of pointers returned by the library: the
example returns a pointer into the database's memory, valid until the next
write or close.

## The object model

Every object has a **storage duration**, a **lifetime**, an **effective type**
and an **alignment**.

| Storage duration | Created | Destroyed | Typical use |
| --- | --- | --- | --- |
| automatic | block entry | block exit | locals, parameters |
| static | program start | program end | globals, `static` locals, string literals |
| thread | thread start | thread exit | `_Thread_local` |
| allocated | `malloc`/`calloc` | `free` | dynamic data |

Using an object outside its lifetime is undefined behaviour even if the memory
still exists. That is why a dangling pointer can appear to work in a debug build
and fail under optimisation.

**Effective type** matters for aliasing. An object declared `int` may only be
accessed through `int`, `unsigned int`, a character type, or a compatible
qualified type. Reading a `float` through an `int *` violates strict aliasing;
the compiler may reorder or cache the access and produce nonsense. Use
`memcpy` for type punning, or a union only where the implementation documents
it.

**Alignment** is a property of the type. `malloc` returns memory aligned for any
fundamental type; pointer arithmetic on a misaligned address is undefined.
`alignas`, `_Alignof` and `aligned_alloc` are the standard tools.

## Undefined behaviour

Undefined behaviour (UB) is not "the program crashes". It means the standard
imposes no requirements, so the compiler may assume it never happens. Modern
optimisers use that assumption aggressively.

| Construct | Symptom in practice | Correct approach |
| --- | --- | --- |
| Signed integer overflow | Loop removed or wraps unpredictably | Use unsigned for bit patterns, or check before operating |
| Dereferencing NULL | Crash, or code after it deleted | Check pointers; enable `-fno-delete-null-pointer-checks` only for legacy targets |
| Out-of-bounds access | Corruption, silent wrong values | Bounds-check; use `sizeof`-derived counts; ASan in tests |
| Use after `free` | Works until allocator reuses the block | Set pointer to NULL after free; ownership rules |
| Double `free` | Heap corruption, abort | Single owner per allocation |
| Reading uninitialised memory | Arbitrary value; MSan catches it | Initialise at declaration; `calloc` |
| Strict aliasing violation | Value not updated after a write | `memcpy`, character access, or correct types |
| Shift by width or negative | Wrong result on x86, trap elsewhere | Mask the count; check the range |
| Modifying a string literal | Segfault on Linux, silent on some targets | `const char *`, never write |
| `printf` format mismatch | Garbage or crash | Match specifiers; `-Wformat` |
| Data race | Torn values, lost updates | Atomics, mutexes, or single-threaded design |

`-fsanitize=undefined` instruments many of these; it does not catch everything,
and it cannot catch races (that needs ThreadSanitizer).

## Working knowledge

### Project layout

```text
project/
├── CMakeLists.txt
├── include/
│   └── db.h
├── src/
│   ├── db.c
│   └── main.c
└── tests/
    └── test_db.c
```

```cmake
cmake_minimum_required(VERSION 3.20)
project(tool LANGUAGES C)

set(CMAKE_C_STANDARD 17)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS OFF)

add_library(core STATIC src/db.c)
target_include_directories(core PUBLIC include)
target_compile_options(core PRIVATE
  $<$<C_COMPILER_ID:GNU,Clang>:-Wall -Wextra -Wpedantic -Wconversion -Wshadow>
  $<$<C_COMPILER_ID:MSVC>:/W4 /permissive->)

add_executable(tool src/main.c)
target_link_libraries(tool PRIVATE core)

enable_testing()
add_executable(test_db tests/test_db.c)
target_link_libraries(test_db PRIVATE core)
add_test(NAME db COMMAND test_db)
```

`CMAKE_C_EXTENSIONS OFF` requests strict ISO C rather than GNU extensions.
That is right for portable libraries; for Linux-only code the extensions
(`typeof`, statement expressions, `__attribute__`) are often worth enabling.

### Building without CMake

```bash
# Linux/macOS, GCC or Clang
cc -std=c17 -O2 -g -Wall -Wextra -Wpedantic -Wconversion -Wshadow \
   -fstack-protector-strong -D_FORTIFY_SOURCE=3 -fPIE -pie \
   -Wl,-z,relro,-z,now \
   -Iinclude src/db.c src/main.c -o tool

# Windows, MSVC (Developer Command Prompt)
cl /std:c17 /W4 /permissive- /O2 /Zi /Iinclude src\db.c src\main.c /Fe:tool.exe

# Windows, MinGW-w64
x86_64-w64-mingw32-gcc -std=c17 -O2 -Wall -Wextra -Iinclude \
  src/db.c src/main.c -o tool.exe
```

Hardening flags are cheap and catch real bugs: stack protector, fortify
(requires optimisation), PIE, RELRO and immediate binding. They are not a
substitute for correct code, and they differ on Windows, where ASLR and DEP are
controlled by linker flags (`/DYNAMICBASE`, `/NXCOMPAT`, `/GS`).

### Error handling

C has no exceptions. The two conventions that survive are return codes and
out-parameters.

```c
#include <errno.h>
#include <stdlib.h>

db *db_open(const char *path) {
    if (path == NULL) { errno = EINVAL; return NULL; }
    db *d = calloc(1, sizeof *d);
    if (d == NULL) return NULL;        /* errno already ENOMEM */
    /* open resources; on failure: free(d); return NULL; */
    return d;
}
```

Return `0`/negative errno or a `bool` plus an out-parameter. Never mix
conventions in one library. If the caller must distinguish errors, document the
exact `errno` values or define an enum. `errno` is thread-local, but it is only
meaningful after a call that failed and before any other library call.

### Testing

A minimal harness keeps the dependency surface small:

```c
/* tests/test_db.c */
#include <assert.h>
#include <string.h>
#include "db.h"

int main(void) {
    db *d = db_open(":memory:");
    assert(d != NULL);

    const char *key = "alpha";
    assert(db_put(d, key, "value", 5) == DB_OK);

    size_t len = 0;
    const void *v = db_get(d, key, &len);
    assert(v != NULL && len == 5 && memcmp(v, "value", 5) == 0);

    db_close(d);
    return 0;
}
```

For real suites use Unity, CMocka, Check or greatest; they add assertions,
fixtures and test discovery. `assert` disappears under `NDEBUG`, so never put
side effects inside it.

### Static analysis and fuzzing

```bash
clang --analyze -std=c17 -Iinclude src/db.c
clang-tidy src/db.c -- -std=c17 -Iinclude
cppcheck --enable=warning,performance,portability --std=c17 src
gcc -fanalyzer -std=c17 -Iinclude -c src/db.c
```

For parsers and protocol code, fuzz the entry point:

```c
/* fuzz_parse.c, built with clang -fsanitize=fuzzer,address */
#include <stddef.h>
#include <stdint.h>
int parse_message(const uint8_t *buf, size_t len);  /* your target */

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    (void)parse_message(data, size);
    return 0;
}
```

```bash
clang -g -O1 -fsanitize=fuzzer,address fuzz_parse.c src/parse.c -o fuzz_parse
./fuzz_parse corpus/ -max_total_time=300
```

## Platform notes

### Linux

- **libc choice changes deployment.** glibc binaries do not run on musl systems
  (Alpine) without a compatibility layer. Build static with musl when shipping a
  portable binary: `x86_64-linux-musl-gcc -static`.
- **Shared library versioning.** Give the library a soname
  (`-Wl,-soname,libdb.so.1`) and ship `libdb.so.1.4.0` with symlinks. Inspect
  with `readelf -d libdb.so`.
- **Runtime search path.** `-Wl,-rpath,'$ORIGIN/../lib'` makes a relocatable
  install work without `LD_LIBRARY_PATH`. Single quotes keep the shell from
  expanding `$ORIGIN`.
- **pkg-config.** Install a `.pc` file so dependents can find flags:
  `pkg-config --cflags --libs db`.
- Development packages differ by family: `build-essential` (Debian/Ubuntu),
  `base-devel` (Arch), `gcc make` (Fedora), `gcc musl-dev` (Alpine).

### Windows

- **Calling convention and name decoration.** x64 has one convention; x86 has
  `__cdecl`, `__stdcall`, `__fastcall`. Use `__cdecl` for exported C APIs
  unless the platform requires otherwise.
- **DLL exports.** MSVC does not export by default. Use
  `__declspec(dllexport)` or a `.def` file. Consumers use `dllimport`; a common
  header macro switches on `DB_BUILD_DLL`.
- **CRT linkage must match.** Mixing `/MT` (static CRT) and `/MD` (DLL CRT)
  across modules causes double frees and handle mismatches. Pick one for the
  whole product.
- **DLL search order.** The application directory, system directories, then
  `PATH`. Use `SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_DEFAULT_DIRS)` and
  `AddDllDirectory` rather than relying on the working directory.
- **Text mode.** `fopen(..., "r")` translates CRLF; binary data needs `"rb"`.
  Console encoding is not UTF-8 by default; call `SetConsoleOutputCP(CP_UTF8)`
  and use wide APIs for paths (`CreateFileW`).
- **MinGW vs MSVC.** C ABI is compatible for plain C on x64, but struct
  packing, `long double`, and runtime internals differ. Do not pass `FILE *`,
  `time_t` or CRT-allocated memory across the boundary.

### macOS

Clang is the system compiler; `-dynamiclib` builds a `.dylib`, and install
names are absolute by default (`-install_name @rpath/libdb.dylib`). Universal
binaries use `-arch arm64 -arch x86_64`. Hardened runtime and notarisation
apply to distributed apps; command-line tools are less restricted.

## Cross-compilation and packaging

```bash
# Debian/Ubuntu cross toolchain for Windows
sudo apt install mingw-w64
x86_64-w64-mingw32-gcc -std=c17 -O2 app.c -o app.exe -static-libgcc

# Zig as a C compiler with a bundled libc (any host)
zig cc -target x86_64-windows-gnu -O2 app.c -o app.exe
zig cc -target aarch64-linux-musl -O2 app.c -o app-linux-arm64

# Clang with an explicit sysroot
clang --target=aarch64-linux-gnu --sysroot=/usr/aarch64-linux-gnu \
      -O2 app.c -o app-arm64
```

Static linking simplifies distribution but complicates licensing (glibc static
linking has LGPL implications) and security updates (the C library is now part
of your binary). Dynamic linking keeps the system copy patched but adds a
runtime dependency and symbol-version constraints. Decide per product, not by
habit.

For Linux packaging formats (deb, RPM, AppImage, Flatpak) read
`references/platforms/linux/packaging.md`; for Windows installers read
`references/platforms/windows/packaging-distribution.md`.

## Failure modes

| Symptom | Likely cause | Diagnosis | Fix |
| --- | --- | --- | --- |
| Crash only at `-O2` | UB the optimiser exploited | Build with `-O1 -g -fsanitize=address,undefined` | Remove the UB, not the optimisation |
| Heap corruption later | Buffer overflow or double free | ASan, `MALLOC_CHECK_=3`, Valgrind | Fix ownership; add bounds checks |
| "undefined reference" | Missing definition or library order | `nm -u`, linker trace `-Wl,--trace` | Add the object/library; order matters for static libs |
| Works in debug, fails in release | Uninitialised read or race | MSan/TSan; initialise all locals | Initialise; add synchronisation |
| Wrong values after cast | Strict aliasing | Compare with `-fno-strict-aliasing` temporarily | Use `memcpy` or correct types |
| Struct layout mismatch across modules | Different packing, headers or compiler | `sizeof`, `offsetof`, `_Static_assert` | Fix the ABI; use a versioned struct |
| `free(): invalid pointer` | Freeing interior pointer or stack memory | ASan backtrace | Free exactly what `malloc` returned |
| Locale-dependent parse | `atof`, `strtod`, `printf` respect locale | Set `LC_NUMERIC=C` or use locale-independent parsing | Parse explicitly; do not rely on the environment |
| Silent truncation | `size_t` to `int`, narrowing conversion | `-Wconversion`, UBSan implicit-conversion | Use `size_t` end to end; check ranges |
| Works on Linux, crashes on Windows | Text mode, path encoding, CRT mismatch | Reproduce with a debugger and Application Verifier | Use wide APIs, binary mode, one CRT |

## Verification

```bash
# Build with diagnostics and sanitizers
cc -std=c17 -g -O1 -Wall -Wextra -Wpedantic -Wconversion -Wshadow \
   -fsanitize=address,undefined -fno-omit-frame-pointer \
   -Iinclude src/*.c tests/test_db.c -o test_db
ASAN_OPTIONS=detect_leaks=1:abort_on_error=1 ./test_db

# Thread races need a separate build
cc -std=c17 -g -O1 -fsanitize=thread -Iinclude src/*.c tests/test_thread.c -o test_thread
./test_thread

# Leak and invalid-access check without recompiling
valgrind --leak-check=full --track-origins=yes --error-exitcode=1 ./test_db

# ABI check between two library versions
abidiff old/libdb.so.1 new/libdb.so.1
```

What this proves: the exercised paths are free of the classes the tools detect.
It does not prove absence of bugs, and sanitizers miss uninstrumented libraries,
inline assembly and some races. State which build and which tool produced the
result.

## Sources

- ISO/IEC 9899 working drafts and the C23 draft (N3096), Open Standards.
- GCC manual, especially `-fsanitize`, `-fanalyzer` and target options.
- Clang documentation: sanitizers, static analyzer, libFuzzer.
- POSIX.1-2017 for the system interfaces used on Linux and macOS.
- SEI CERT C Coding Standard for the failure classes behind the table above.

## Related

- `references/languages/cpp/cpp.md` — when C++ abstractions are worth the ABI cost.
- `references/languages/rust/rust.md` — memory safety with C-compatible FFI.
- `references/engineering/tooling/compilers-and-linking.md` — linker errors and symbol
  visibility in depth.
- `references/engineering/debugging/debugging.md` — reproducing and localising crashes.
