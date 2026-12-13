---
title: "Compilers and linking: from source to a loadable binary"
topic: "engineering/tooling/compilers-and-linking"
scope: "Compilation stages, object formats, static and dynamic linking, LTO/PGO, debug info and link errors"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://gcc.gnu.org/onlinedocs/
  - https://clang.llvm.org/docs/
  - https://lld.llvm.org/
  - https://learn.microsoft.com/en-us/cpp/build/reference/compiler-options
  - https://sourceware.org/binutils/docs/
  - https://reproducible-builds.org/docs/
  - https://ccache.dev/documentation.html
related:
  - references/languages/c/c.md
  - references/languages/cpp/cpp.md
  - references/engineering/tooling/build-systems.md
---

# Compilers and linking

Most build failures that look mysterious are one of four things: the wrong
toolchain, a missing symbol, a symbol resolved from the wrong library, or a
runtime library that is not present where the loader looks. Understanding the
pipeline from source to loaded process turns those into ordinary problems with
nameable causes.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The pipeline](#the-pipeline)
- [Object files and symbols](#object-files-and-symbols)
- [Static and dynamic linking](#static-and-dynamic-linking)
- [Shared libraries on Linux](#shared-libraries-on-linux)
- [DLLs on Windows](#dlls-on-windows)
- [Link order and resolution](#link-order-and-resolution)
- [Optimisation: LTO, PGO and BOLT](#optimisation-lto-pgo-and-bolt)
- [Debug information](#debug-information)
- [Sanitizers and hardening](#sanitizers-and-hardening)
- [Cross-compilation](#cross-compilation)
- [Compiler caches and reproducible builds](#compiler-caches-and-reproducible-builds)
- [Inspection commands](#inspection-commands)
- [Common link errors](#common-link-errors)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A link fails with undefined, duplicate or missing symbols.
- A program runs on the build machine but not on another machine.
- Choosing between static and dynamic linking, or debugging a library version
  conflict.
- Setting up LTO, PGO, split debug info or a symbol server.
- Cross-compiling for another OS or architecture.
- Making a build reproducible or cacheable.

Build-graph configuration (targets, dependencies, presets) belongs in
`references/engineering/tooling/build-systems.md`.

## The pipeline

```text
source (.c/.cpp/.rs)
  -> preprocess        (includes, macros)         -> .i
  -> compile           (parse, optimise)          -> .s
  -> assemble          (encode instructions)      -> .o / .obj
  -> link              (resolve symbols, layout)  -> executable / .so / .dll
  -> load              (dynamic loader, relocs)   -> process
```

Each stage can fail differently:

| Stage | Typical failure | Message shape |
| --- | --- | --- |
| Preprocess | Missing header, macro misuse | `fatal error: foo.h: No such file or directory` |
| Compile | Syntax, type, template error | `error: ...` with a source location |
| Assemble | Invalid instruction for target | `Error: no such instruction` |
| Link | Missing/duplicate symbol, wrong library | `undefined reference`, `multiple definition`, `LNK2019` |
| Load | Missing shared library, symbol version | `error while loading shared libraries` |

Compile with `-v` (GCC/Clang) or `/VERBOSE` (MSVC) once when the toolchain is in
doubt. The search paths and the linker invocation are printed, which usually
answers "which header/library is it actually using".

## Object files and symbols

| Format | Platform | Notes |
| --- | --- | --- |
| ELF | Linux, BSD, Android | Sections, program headers, dynamic section |
| Mach-O | macOS, iOS | Load commands, two-level namespace, dylibs |
| PE/COFF | Windows | Sections, import/export tables, PDB debug info |

Important ELF sections:

| Section | Contents |
| --- | --- |
| `.text` | Executable code |
| `.rodata` | Read-only constants |
| `.data` | Initialised writable data |
| `.bss` | Zero-initialised writable data (no file bytes) |
| `.symtab` / `.dynsym` | Static / dynamic symbol tables |
| `.rela.dyn` / `.rela.plt` | Relocations |
| `.debug_*` | DWARF debug info |
| `.comment` | Compiler identification |

Symbols have binding (local, global, weak), type (function, object, TLS) and
visibility (default, hidden, protected). `static` in C gives internal linkage;
`-fvisibility=hidden` makes symbols private by default, which shrinks the
dynamic symbol table and prevents collisions.

C++ name mangling encodes namespaces, parameter types and return types (in some
ABIs) into the symbol name. `extern "C"` disables it, which is why C is the
common FFI boundary. `c++filt` (Linux) or `undname` (Windows) decodes a mangled
name.

## Static and dynamic linking

| Property | Static | Dynamic |
| --- | --- | --- |
| Binary contains library code | Yes | No (reference only) |
| Startup | No loader work for that library | Loader resolves and maps |
| Size | Larger per binary | Smaller per binary, shared pages |
| Updates | Rebuild and redistribute | Replace the library (ABI permitting) |
| Failure mode | None at load time | Missing/incompatible library at runtime |
| Licence implications | LGPL static linking has obligations | Usually simpler for LGPL |

Static linking is attractive for CLI tools and containers; dynamic linking is
the norm for system libraries and plugin architectures. A fully static binary
still depends on kernel interfaces and, for glibc, on NSS modules loaded at
runtime — "static" does not always mean "no runtime files".

## Shared libraries on Linux

```bash
# Build a versioned shared library
cc -fPIC -O2 -c foo.c -o foo.o
cc -shared -Wl,-soname,libfoo.so.1 -o libfoo.so.1.2.3 foo.o
ln -sf libfoo.so.1.2.3 libfoo.so.1
ln -sf libfoo.so.1 libfoo.so      # development symlink, used at link time

# Link an executable against it
cc main.c -L. -lfoo -Wl,-rpath,'$ORIGIN/../lib' -o app
```

| Concept | Meaning | Practical consequence |
| --- | --- | --- |
| `soname` | ABI identity embedded in the library (`libfoo.so.1`) | The loader looks for this name at runtime |
| Development symlink | `libfoo.so` → current version | Needed only at link time |
| `RPATH` | Search path embedded in the binary (DT_RPATH) | Deprecated in favour of RUNPATH; searched before system paths |
| `RUNPATH` | Search path searched after `LD_LIBRARY_PATH` | Set with `-Wl,-rpath,...` on modern linkers |
| `$ORIGIN` | Directory of the executable/library | Makes relocatable bundles possible |
| `LD_LIBRARY_PATH` | Runtime search path override | Useful for debugging; dangerous in production |
| Symbol versioning | `GLIBC_2.34`, `FOO_1.2` | Allows incompatible versions to coexist |

Version scripts control exported symbols:

```text
/* libfoo.map */
FOO_1.0 {
  global:
    foo_init;
    foo_process;
  local:
    *;
};
```

```bash
cc -shared -Wl,--version-script=libfoo.map -Wl,-soname,libfoo.so.1 \
   -o libfoo.so.1.0.0 foo.o
```

An ABI break requires a new `soname` (`libfoo.so.2`), not a new file name with
the same soname. Packaging systems rely on this to allow side-by-side installs.

## DLLs on Windows

```c
/* foo.h */
#ifdef _WIN32
#  ifdef FOO_EXPORTS
#    define FOO_API __declspec(dllexport)
#  else
#    define FOO_API __declspec(dllimport)
#  endif
#else
#  define FOO_API __attribute__((visibility("default")))
#endif

FOO_API int foo_process(const char *input);
```

```bat
cl /LD /DFOO_EXPORTS foo.c /link /OUT:foo.dll /IMPLIB:foo.lib
cl main.c foo.lib /OUT:app.exe
dumpbin /exports foo.dll
```

Key differences from ELF:

- A DLL has an **import library** (`.lib`) used at link time and the DLL used at
  runtime. Shipping one without the other is a common packaging bug.
- The loader searches the application directory, system directories, and PATH,
  in a documented order. A DLL placed beside the executable wins; this enables
  DLL planting if the directory is writable by an attacker.
- The C runtime is linked either dynamically (`/MD`) or statically (`/MT`).
  Mixing them across DLL boundaries causes heap and `FILE*` corruption. Pick one
  for the whole product.
- Calling convention must match (`__cdecl`, `__stdcall`, `__fastcall`); a
  mismatch corrupts the stack or produces unresolved decorated names.
- Symbol visibility is explicit; by default, nothing is exported from a DLL.
- Delay loading (`/DELAYLOAD`) can make optional dependencies non-fatal at
  startup.

## Link order and resolution

On ELF linkers, static libraries are processed left to right, and only the
symbols needed at that point are pulled in. A library that depends on another
must appear before its dependency:

```bash
# Wrong: libbar symbols are not yet needed when libbar is scanned
cc main.o -lbar -lfoo

# Right: objects, then dependents, then dependencies
cc main.o -lfoo -lbar
```

For circular dependencies between static libraries, use
`-Wl,--start-group ... -Wl,--end-group` (GNU ld) or restructure the libraries.
`--as-needed` drops libraries that provide no used symbols; it is a good default
but can surprise code that relies on constructor side effects.

`-Wl,--no-undefined` makes unresolved symbols in a shared library a link error
instead of a load-time error. Use it for libraries you ship.

## Optimisation: LTO, PGO and BOLT

**Link-time optimisation (LTO)** lets the compiler optimise across translation
units. It improves inlining and dead-code elimination at the cost of link time
and memory.

```bash
# GCC
cc -O2 -flto=auto -ffat-lto-objects -c a.c b.c
cc -O2 -flto=auto a.o b.o -o app

# Clang/LLD
clang -O2 -flto=thin -fuse-ld=lld a.c b.c -o app
```

**Profile-guided optimisation (PGO)** compiles with instrumentation, runs a
representative workload, and recompiles using the profile.

```bash
# GCC
cc -O2 -fprofile-generate -o app.prof main.c
./app.prof --benchmark-workload
cc -O2 -fprofile-use -fprofile-correction -o app main.c

# Clang
clang -O2 -fprofile-generate -o app.prof main.c
./app.prof --benchmark-workload
llvm-profdata merge -o app.profdata default.profraw
clang -O2 -fprofile-use=app.profdata -o app main.c
```

PGO helps branch-heavy code (parsers, interpreters, dispatch loops). It can hurt
if the training workload is unrepresentative. Measure before shipping.

**BOLT** post-processes a linked binary using a profile to improve code layout:

```bash
llvm-bolt app -o app.bolt -data=app.fdata -reorder-blocks=ext-tsp \
  -reorder-functions=hfsort -split-functions -split-all-cold
```

These are release-engineering steps; keep them behind a build flag and verify
that the optimised binary still passes the full test suite.

## Debug information

| Platform | Format | Flags |
| --- | --- | --- |
| Linux | DWARF | `-g`, `-g3`, `-gdwarf-5` |
| macOS | DWARF + dSYM | `-g`, `dsymutil` |
| Windows | PDB | `/Zi`, `/DEBUG`, `/Z7` |

```bash
# Split DWARF: smaller objects, separate .dwo files
cc -g -gsplit-dwarf -c foo.c

# Build ID: identify the exact binary in a debugger or symbol server
cc -Wl,--build-id=sha1 app.c -o app
readelf -n app | grep -A1 'Build ID'
```

Debug info is large. Ship **separate** debug files and keep them for crash
symbolication:

```bash
objcopy --only-keep-debug app app.debug
objcopy --strip-debug app
objcopy --add-gnu-debuglink=app.debug app
```

On Windows, keep PDBs from the exact build; a mismatched PDB gives wrong line
numbers. Publish them to a symbol server (or an artifact store) as part of the
release, and configure the debugger to find them.

## Sanitizers and hardening

```bash
# Address + undefined behaviour
cc -g -O1 -fsanitize=address,undefined -fno-omit-frame-pointer app.c -o app

# Thread sanitizer (separate build; do not combine with ASan)
cc -g -O1 -fsanitize=thread app.c -o app-tsan

# Memory sanitizer (Clang, instrumented libc++ required)
clang -g -O1 -fsanitize=memory -fPIE -pie app.c -o app-msan
```

Hardening flags for release builds:

```bash
cc -O2 -D_FORTIFY_SOURCE=3 -fstack-protector-strong -fPIE -pie \
   -Wl,-z,relro,-z,now -Wl,-z,noexecstack app.c -o app
```

MSVC equivalents include `/GS`, `/guard:cf`, `/DYNAMICBASE`, `/NXCOMPAT`,
`/HIGHENTROPYVA` and `/CETCOMPAT`. Verify with `dumpbin /headers`.

Sanitizers change memory layout and timing. A clean ASan run is strong evidence
against a class of memory bugs; it is not evidence that the program is
race-free, leak-free or correct.

## Cross-compilation

A cross toolchain needs three things: a compiler targeting the other platform,
a sysroot with that platform's headers and libraries, and a linker that
understands the output format.

```bash
# Linux -> Windows (MinGW-w64)
x86_64-w64-mingw32-gcc -O2 app.c -o app.exe -lws2_32

# Linux -> Linux musl (static)
x86_64-linux-musl-gcc -O2 -static app.c -o app

# Clang with an explicit target and sysroot
clang --target=aarch64-linux-gnu --sysroot=/usr/aarch64-linux-gnu \
      -O2 app.c -o app

# CMake toolchain file
cmake -S . -B build-win -DCMAKE_TOOLCHAIN_FILE=toolchains/mingw-w64.cmake
```

```cmake
# toolchains/mingw-w64.cmake
set(CMAKE_SYSTEM_NAME Windows)
set(CMAKE_SYSTEM_PROCESSOR x86_64)
set(CMAKE_C_COMPILER x86_64-w64-mingw32-gcc)
set(CMAKE_CXX_COMPILER x86_64-w64-mingw32-g++)
set(CMAKE_RC_COMPILER x86_64-w64-mingw32-windres)
set(CMAKE_FIND_ROOT_PATH /usr/x86_64-w64-mingw32)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
```

Cross-compiling does not test the result. A Windows build produced on Linux
still needs a Windows (or Wine, for a subset) run to validate paths, registry,
DLL loading and UI behaviour.

## Compiler caches and reproducible builds

```bash
# ccache: compiler output cache keyed on preprocessed input and flags
export CC="ccache gcc"
ccache --show-stats
ccache -C            # clear when the cache is suspect

# sccache: shared cache, supports Rust and C/C++
export RUSTC_WRAPPER=sccache
sccache --show-stats
```

Reproducibility requires removing nondeterminism:

```bash
export SOURCE_DATE_EPOCH=1700000000
cc -O2 -ffile-prefix-map=$PWD=. -fdebug-prefix-map=$PWD=. app.c -o app
```

Also: sort file lists, avoid embedding the build user or host, use `ar rcsD`
(deterministic archives), and strip timestamps from generated files. Verify by
building in two different directories and comparing hashes.

## Inspection commands

| Question | Linux | macOS | Windows |
| --- | --- | --- | --- |
| File type/arch | `file app` | `file app` | `dumpbin /headers` |
| Dynamic dependencies | `ldd app`, `readelf -d app` | `otool -L app` | `dumpbin /dependents` |
| Exported symbols | `nm -D --defined-only lib.so` | `nm -gU lib.dylib` | `dumpbin /exports dll` |
| Undefined symbols | `nm -u app` | `nm -u app` | `dumpbin /symbols` |
| Section sizes | `size app`, `readelf -S` | `size -m app` | `dumpbin /section` |
| Disassemble | `objdump -d app` | `otool -tvV app` | `dumpbin /disasm` |
| Debug info | `readelf --debug-dump=info` | `dwarfdump app` | `dumpbin /pdbpath` |
| Relocations | `readelf -r app` | `otool -r app` | `dumpbin /relocations` |
| String table | `strings -a app` | `strings -a app` | `strings -a app` |

With LLVM, `llvm-readelf`, `llvm-nm`, `llvm-objdump` and `llvm-size` accept the
same inputs and are useful on Windows too.

## Common link errors

| Error | Cause | Fix |
| --- | --- | --- |
| `undefined reference to 'foo'` | Missing object/library, wrong order, C++ name mangling, symbol hidden | Add the library after the object; use `extern "C"`; check `nm` |
| `multiple definition of 'foo'` | Non-inline function/variable in a header included twice | Mark `inline`, move to one TU, or use an anonymous namespace |
| `cannot find -lfoo` | Library not in the search path or not installed | Add `-L`, install the `-dev`/`-devel` package |
| `libfoo.so.1: cannot open shared object file` | Runtime library missing or not in the search path | Install it, set `rpath`/`$ORIGIN`, check `ldd` |
| `version 'GLIBC_2.34' not found` | Built on a newer glibc than the target | Build on the oldest supported distro or in a matching container |
| `LNK2019: unresolved external symbol` | Missing `.lib`, wrong calling convention, missing `__declspec(dllimport)` | Add the import library; check the declaration |
| `LNK4098: defaultlib 'MSVCRT' conflicts` | Mixed `/MD` and `/MT` | Use one runtime setting everywhere |
| `LNK1104: cannot open file 'foo.lib'` | Wrong library path or missing package | Add the path via `vcpkg`/property sheet |
| `error while loading shared libraries: libfoo.so: wrong ELF class` | 32-bit library with 64-bit binary (or vice versa) | Install the matching architecture |
| `symbol lookup error: undefined symbol: foo` | Library version mismatch; symbol removed | Rebuild against the installed version; bump soname |
| `cannot allocate memory in static TLS block` | TLS model with `dlopen` | Use `initial-exec`/`local-dynamic` appropriately; load earlier |
| `relocation R_X86_64_32 against ... can not be used` | Non-PIC object into a shared library | Compile with `-fPIC` |

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Works on build machine, fails elsewhere | rpath pointing at build dir, newer glibc, missing library | Use `$ORIGIN`, build in the oldest supported environment, ship dependencies |
| Static and dynamic copies of a library | Both linked in different dependencies | Audit `ldd`, unify the dependency |
| Crash in `free` across a DLL boundary | Different C runtimes / allocators | Allocate and free in the same module; use one CRT |
| LTO build miscompiles or fails | ODR violation, type mismatch across TUs, plugin mismatch | Build without LTO to confirm; fix ODR; match compiler versions |
| Debugger shows wrong lines | Stale/mismatched debug info, optimisation | Rebuild with matching symbols; use `-O0 -g` for diagnosis |
| Binary much larger after change | Debug info, static libs, template instantiations | Check `size`/`bloaty`; strip debug into separate files |
| `ldd` shows "not found" but the app runs | `ldd` uses a different environment; library loaded via `dlopen` | Check `LD_DEBUG=libs`, `rpath`, and the actual load path |

## Verification

```bash
# 1. The binary loads with no unresolved dependencies.
ldd ./app | grep -i "not found"    # expect no output
readelf -d ./app | grep -E 'RPATH|RUNPATH|NEEDED'

# 2. The intended symbols are exported and no internals leak.
nm -D --defined-only ./libfoo.so

# 3. The build is reproducible (if claimed).
./build.sh && sha256sum dist/app
rm -rf build dist && ./build.sh && sha256sum dist/app

# 4. Debug info matches the binary.
readelf -n ./app | grep 'Build ID'
```

On Windows: `dumpbin /dependents app.exe`, `dumpbin /exports foo.dll`, and a
launch from a clean machine or VM without the build tree on `PATH`. On macOS:
`otool -L app`, `codesign --verify --deep --strict app`, and a launch after
moving the bundle to `/Applications`.

## Sources

- GCC manual (optimisation, LTO, PGO, visibility, sanitizers).
- Clang documentation (LTO, sanitizers, cross-compilation, `-ffile-prefix-map`).
- LLD documentation (linker flags and ELF/COFF/Mach-O behaviour).
- Microsoft C/C++ build reference (`/MD`, `/MT`, `/Zi`, `/DELAYLOAD`, `/GS`).
- GNU binutils documentation (`readelf`, `nm`, `objdump`, `ld`).
- Reproducible Builds project (deterministic archives and timestamps).
- ccache documentation (cache keys and configuration).

## Related

- `references/languages/c/c.md` — C compilation model and undefined behaviour.
- `references/languages/cpp/cpp.md` — ODR, ABI and DLL boundaries.
- `references/engineering/tooling/build-systems.md` — invoking these tools from a build graph.
- `references/engineering/security/quality-security.md` — hardening flags and memory-safety mitigations.
