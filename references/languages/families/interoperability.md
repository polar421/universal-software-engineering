---
title: "Language interoperability: crossing a boundary without losing safety"
topic: "languages/families/interoperability"
scope: "How to choose and implement boundaries between C, C++, Rust, Python, JVM, .NET, WebAssembly and process-level services without corrupting memory or ownership."
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://doc.rust-lang.org/nomicon/ffi.html
  - https://docs.python.org/3/extending/extending.html
  - https://docs.oracle.com/en/java/javase/21/docs/specs/jni/intro.html
  - https://learn.microsoft.com/en-us/dotnet/standard/native-interop/pinvoke
  - https://webassembly.github.io/spec/core/
  - https://grpc.io/docs/what-is-grpc/introduction/
related:
  - references/languages/rust/rust-async-and-ffi.md
  - references/languages/c/c.md
  - references/engineering/tooling/compilers-and-linking.md
---

# Language interoperability

Every language boundary is an agreement about memory, errors, threading and
lifetime. The call syntax is short; the expensive part is deciding who owns each
allocation, which side may block, what happens when the callee fails, and how the
ABI survives a compiler upgrade. This page covers those rules.

## Contents

- [When to use this page](#when-to-use-this-page)
- [1. Decide whether a boundary is justified](#1-decide-whether-a-boundary-is-justified)
- [2. The C ABI is the common language](#2-the-c-abi-is-the-common-language)
- [3. Ownership, allocation and error rules](#3-ownership-allocation-and-error-rules)
- [4. C++ boundaries](#4-c-boundaries)
- [5. Rust: bindgen, cbindgen and a complete C example](#5-rust-bindgen-cbindgen-and-a-complete-c-example)
- [6. Python extensions, Cython, SWIG and PyO3](#6-python-extensions-cython-swig-and-pyo3)
- [7. JVM: JNI and JNA](#7-jvm-jni-and-jna)
- [8. .NET: P/Invoke, C++/CLI and COM](#8-net-pinvoke-ccli-and-com)
- [9. WebAssembly and WASI](#9-webassembly-and-wasi)
- [10. Process boundaries: gRPC, REST and CLI](#10-process-boundaries-grpc-rest-and-cli)
- [11. Shared and static libraries](#11-shared-and-static-libraries)
- [12. Decision matrix and checklist](#12-decision-matrix-and-checklist)

## When to use this page

- Reusing a C, C++ or Rust library from Python, Java, .NET or another language.
- Moving a hot path into a native extension while keeping the application managed.
- Designing a plugin ABI, native messaging host or shared library.
- Choosing between an in-process call and a process boundary such as gRPC.

Use `references/languages/rust/rust-async-and-ffi.md` for Rust ownership and unsafe
detail, `references/languages/c/c.md` for C memory rules, and
`references/engineering/tooling/compilers-and-linking.md` for linker mechanics.

## 1. Decide whether a boundary is justified

Integrate when an existing implementation is valuable and reimplementing it
would be riskier: a mature native library, a hot loop needing predictable
layout, a platform API exposed only through C or COM, a plugin ecosystem
produced by other teams, or two runtimes that must share one rule.

A process boundary is safer than an in-process ABI when the sides differ in
failure domain, cadence or trust. Price build complexity, crash blast radius,
debugging, packaging and ABI compatibility.

## 2. The C ABI is the common language

Most cross-language calls converge on the platform C ABI because every toolchain
implements it. The rules are narrow:

| Concern | Rule |
| --- | --- |
| Names | Use `extern "C"`; check the exported symbol with `nm` or `dumpbin` |
| Types | Use fixed-width integers (`int32_t`, `uint64_t`), not `long` |
| Structs | Agree on field order, alignment, padding and packing |
| Calling convention | Match the platform default; be explicit on 32-bit Windows |
| Strings | NUL-terminated bytes with an encoding contract, or pointer + length |
| Ownership | State which side allocates and which side frees |
| Errors | Return a status code; do not throw across the boundary |
| Lifetime | Never retain a pointer after the owner may free it |
| Threading | State whether calls are thread-safe and which thread may call |

`long` is 32-bit on Windows LLP64 and 64-bit on Linux LP64. `char` signedness
and C++ `bool` layout are not portable assumptions; use `uint8_t` for a
byte-sized boolean. Prefer an opaque handle to a public struct:

```c
typedef struct session session;
session *session_open(const char *path, char *error, size_t error_len);
int session_read(session *s, void *buffer, size_t len);
void session_close(session *s);
```

The caller never knows the struct size, so the library can grow it. Validate
every handle, including older ones; a non-null address is not proof of a live
object.

## 3. Ownership, allocation and error rules

Allocator symmetry is non-negotiable. A library must free what it allocates, or
both sides must share an allocator and CRT; mixing Windows DLL heaps crashes.
Expose a free function:

```c
char *render_name(const char *input); /* caller must call render_name_free */
void render_name_free(char *value);
```

- **No unwinding across the boundary.** A Rust panic or C++ exception crossing
  a C frame is undefined or aborts. Catch inside and return an error code.
- **No foreign locks held across a callback.** Document whether callbacks may
  re-enter or block.
- **Copy when lifetime is unclear.** Borrowed pointers are an optimisation, not
  a default.
- **Lengths are explicit.** `(pointer, length)` supports binary data and avoids
  repeated `strlen`.
- **Errors carry context.** Use a status code plus an immediately readable
  thread-local message, not a shared global buffer.
- **Callbacks need user data and a destroy function.**

## 4. C++ boundaries

C++ has no stable cross-compiler ABI. Name mangling, standard-library layout,
exception handling and RTTI differ between GCC/libstdc++, Clang/libc++ and MSVC,
and sometimes between versions of one standard library. Do not expose
`std::string`, `std::vector`, `std::unique_ptr` or exceptions in a public
boundary unless every consumer uses the same toolchain and flags.

```cpp
// widget.hpp
#pragma once
#ifdef __cplusplus
extern "C" {
#endif
typedef struct widget widget;
widget *widget_new(int width, int height);
int widget_resize(widget *handle, int width, int height);
void widget_free(widget *handle);
#ifdef __cplusplus
}
#endif
```

```cpp
// widget.cpp
#include "widget.hpp"
struct widget { int width; int height; };
extern "C" widget *widget_new(int w, int h) {
  try { return new widget{w, h}; } catch (...) { return nullptr; }
}
extern "C" int widget_resize(widget *w, int width, int height) {
  if (!w || width <= 0 || height <= 0) return -1;
  w->width = width; w->height = height; return 0;
}
extern "C" void widget_free(widget *w) { delete w; }
```

Compile with the same standard library and exception model as the consumers. If
a C program consumes it, keep the interface C. MSVC and MinGW are not
ABI-compatible for C++ objects; never put C++ types in that boundary.

## 5. Rust: bindgen, cbindgen and a complete C example

`bindgen` generates Rust declarations from C headers. `cbindgen` generates a C
header from Rust items. Review generated integer widths, nullability, ownership
and callback lifetimes; the generator cannot infer your contract.

```c
/* c/add.h */
#ifndef ADD_H
#define ADD_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct { int64_t value; } add_result;
add_result add_i64(int64_t a, int64_t b);
char *add_greet(const char *name);
void add_string_free(char *value);
#ifdef __cplusplus
}
#endif
#endif
```

```c
/* c/add.c */
#include "add.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
add_result add_i64(int64_t a, int64_t b) { add_result r = { a + b }; return r; }
char *add_greet(const char *name) {
  if (!name) return NULL;
  size_t n = strlen(name); char *out = malloc(n + 7);
  if (!out) return NULL; snprintf(out, n + 7, "hello %s", name);
  return out;
}
void add_string_free(char *value) { free(value); }
```

```rust
// build.rs
use std::{env, path::PathBuf};
fn main() {
    let root = PathBuf::from(env::var("CARGO_MANIFEST_DIR").unwrap());
    println!("cargo:rustc-link-search=native={}", root.join("c").display());
    println!("cargo:rustc-link-lib=static=add");
    println!("cargo:rerun-if-changed=c/add.c");
}
```

```rust
// src/main.rs (Cargo edition 2024)
use std::ffi::{CStr, CString};
use std::os::raw::{c_char, c_longlong};
#[repr(C)]
struct AddResult { value: c_longlong }
#[link(name = "add", kind = "static")]
unsafe extern "C" {
    fn add_i64(a: c_longlong, b: c_longlong) -> AddResult;
    fn add_greet(name: *const c_char) -> *mut c_char;
    fn add_string_free(value: *mut c_char);
}
fn main() {
    let name = CString::new("world").expect("name contains NUL");
    unsafe {
        assert_eq!(add_i64(2, 3).value, 5);
        let ptr = add_greet(name.as_ptr());
        assert!(!ptr.is_null(), "allocation failed");
        let text = CStr::from_ptr(ptr).to_string_lossy().into_owned();
        add_string_free(ptr); println!("{text}");
    }
}
```

```bash
cc -O2 -fPIC -c c/add.c -o c/add.o
ar rcs c/libadd.a c/add.o
cargo run
```

Rust uses `#[repr(C)]`, fixed-width types and the library's free function; C
returns NULL rather than throwing. These choices are not style preferences.

## 6. Python extensions, Cython, SWIG and PyO3

A CPython extension is a shared library exporting `PyInit_<module>`. The C API
is powerful and version-coupled; `Py_LIMITED_API` reduces that coupling at the
cost of some functions.

```c
#define PY_SSIZE_T_CLEAN
#include <Python.h>
static PyObject *fast_add(PyObject *self, PyObject *args) {
    long a, b;
    if (!PyArg_ParseTuple(args, "ll", &a, &b)) return NULL;
    return PyLong_FromLong(a + b);
}
static PyMethodDef methods[] = {
    {"add", fast_add, METH_VARARGS, "Add two integers."}, {NULL, NULL, 0, NULL}
};
static struct PyModuleDef module = { PyModuleDef_HEAD_INIT, "fastadd", NULL, -1, methods };
PyMODINIT_FUNC PyInit_fastadd(void) { return PyModule_Create(&module); }
```

```bash
cc -shared -fPIC $(python3-config --includes) fastadd.c \
  -o "fastadd$(python3-config --extension-suffix)"
python3 -c 'import fastadd; print(fastadd.add(2, 3))'
```

Reference counting is the main hazard: every `PyObject *` has an ownership rule,
and returning a borrowed reference where a new one is expected causes
use-after-free. The GIL protects the interpreter, not your data structures.
Cython compiles a typed Python dialect to C; SWIG generates bindings from
interface files, though its layer can be hard to debug. PyO3 lets Rust own the
extension; UniFFI serves Kotlin, Swift and Python from one Rust core.

## 7. JVM: JNI and JNA

JNI is fast, stable and unsafe. Native methods are declared in Java and
implemented under a name derived from the package and class. Underscores in
names are escaped (`_1`), so keep exported class names simple.

```java
// src/demo/NativeMath.java
package demo;
public final class NativeMath {
    static { System.loadLibrary("nativemath"); }
    private static native int add(int a, int b);
    public static void main(String[] args) { System.out.println(add(2, 3)); }
}
```

```c
/* native/demo_NativeMath.c */
#include <jni.h>
JNIEXPORT jint JNICALL Java_demo_NativeMath_add
  (JNIEnv *env, jclass cls, jint a, jint b) { return a + b; }
```

```bash
javac -h native src/demo/NativeMath.java
cc -shared -fPIC \
  -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/linux" \
  native/demo_NativeMath.c -o libnativemath.so
java -Djava.library.path=. -cp src demo.NativeMath
```

Local JNI references are limited and released at return; create global
references for objects kept across calls. Check `ExceptionCheck` after calling
back into Java, and attach unknown threads with `AttachCurrentThread`.
`System.loadLibrary` searches `java.library.path`, not the current directory.

JNA maps a C interface to a Java interface without hand-written JNI: slower and
less precise about memory, but good for administration tools. The Panama/FFM API
is the modern JDK route; check the JDK before choosing it over JNI or JNA.

## 8. .NET: P/Invoke, C++/CLI and COM

P/Invoke is the normal managed-to-native boundary. Prefer source-generated
`LibraryImport` over `DllImport` on current .NET: it catches marshalling errors
at build time and avoids runtime IL stubs.

```csharp
using System.Runtime.InteropServices;
[StructLayout(LayoutKind.Sequential)]
internal struct AddResult { public long value; }
internal static partial class NativeAdd {
    [LibraryImport("add", EntryPoint = "add_i64")]
    internal static partial long Add(long a, long b);
}
```

Blittable types (`int`, `long`, pointers, sequential structs of blittable
fields) avoid marshalling copies. Strings and arrays need explicit marshalling
and lifetime rules. Native code must not throw through managed frames; return an
error code or HRESULT, and keep the library beside the executable.

C++/CLI is a Microsoft-only bridge for wrapping native C++ for .NET on Windows,
not a portable architecture. COM is the Windows component ABI: `IUnknown`,
reference counting, `HRESULT`, vtables and apartment rules. C++/WinRT and
CsWinRT are modern projections; raw COM is for maintenance.

## 9. WebAssembly and WASI

Wasm modules expose functions and import host functions. They do not share
pointers; linear memory is a byte array indexed by offsets. A host passing a
string must allocate in the module's memory, copy bytes, call the export and read
the result using an agreed ABI. The component model and WASI define higher-level
interfaces, but support differs by runtime and toolchain; verify the runtime.

```c
/* add.c: clang --target=wasm32 -nostdlib -Wl,--no-entry -Wl,--export=add */
__attribute__((visibility("default")))
int add(int a, int b) { return a + b; }
```

```js
const { instance } = await WebAssembly.instantiateStreaming(fetch("add.wasm"));
console.log(instance.exports.add(2, 3));
```

Wasm is a strong sandbox and a good plugin boundary for untrusted code, but a
poor fit for unrestricted filesystem, GPU or OS access unless the host exposes
those capabilities deliberately.

## 10. Process boundaries: gRPC, REST and CLI

When components differ in runtime, release cadence, security domain or failure
tolerance, a process boundary is usually cheaper than an ABI: the OS gives
memory isolation, crash containment and a versionable contract.

| Boundary | Strengths | Costs |
| --- | --- | --- |
| gRPC | Typed schema, streaming, codegen, deadlines | HTTP/2, protobuf toolchain, network ops |
| REST/JSON | Ubiquitous, debuggable, cacheable | Looser schema, serialization, versioning discipline |
| CLI + JSON | Simple, scriptable, easy to sandbox | Spawn cost, limited streaming, shell quoting |
| Message queue | Decoupling, retries, backpressure | Operational complexity, eventual consistency |

For gRPC, treat the `.proto` as a public contract: reserve removed field numbers,
never reuse them, add fields rather than changing meaning, set deadlines and
propagate cancellation. For CLI integration, write machine output to stdout,
diagnostics to stderr, define exit codes, and offer JSON.

## 11. Shared and static libraries

A static library is copied into the consumer at link time: no runtime search
path, but every consumer gets its own global state and runtime, and LGPL static
linking has obligations. A shared library is loaded once, can be updated
independently and is required for plugins, but brings ABI, soname and search-path
problems.

Linux libraries carry a soname (`libfoo.so.1`); the loader searches RPATH/RUNPATH,
`LD_LIBRARY_PATH`, the cache and system directories. Prefer `$ORIGIN`-relative
runpaths for bundled libraries. Windows searches the application directory,
system directories and `PATH`; macOS uses install names and `@rpath`.

For plugins, export one versioned entry point (`plugin_init(host_abi_version)`)
returning a struct whose first field is `abi_version`, and reject a mismatch
before calling anything. Never add fields in the middle of a public struct; append and size it, or use
opaque handles. Sandbox untrusted plugins in a separate process or Wasm runtime.

## 12. Decision matrix and checklist

| Situation | Preferred boundary | Avoid |
| --- | --- | --- |
| Mature C library from Rust | C ABI + bindgen, static or shared | Reimplementing a subtle parser |
| Rust core used by Python | PyO3 or UniFFI | Hand-written CPython refcounting |
| Rust core used by Android/iOS | UniFFI or C ABI + platform bindings | Exposing Rust types directly |
| Java service calling native code | JNI for hot paths, JNA for tools | JNI for one admin call |
| .NET calling Windows API | P/Invoke with `LibraryImport` | C++/CLI on Linux |
| C++ library consumed by C | `extern "C"` wrapper, opaque handles | Passing `std::string` across |
| Untrusted plugin code | WASM or separate process | `dlopen` in the host |
| Services owned by different teams | gRPC/REST with a schema | Shared memory and ad hoc structs |
| One-off automation | CLI with JSON output | Embedding a runtime |

Before shipping, verify: exported symbols (`nm -D`, `dumpbin /exports`,
`otool -L`); calls from C and the real host language; allocator symmetry under
ASan/valgrind and Windows; defined errors for null and oversized lengths; struct
size assertions on both sides; version mismatch rejected; clean library search;
and a fuzz test of the boundary parser, not only the happy path.

## Verification

The snippets are reference implementations, not a claim that every combination
was compiled. The C/Rust example is intended to build as written on Linux with a
C compiler, `ar` and Cargo; the Python, JNI and P/Invoke snippets need SDK
headers and platform library names. Record the compiler, runtime and platform.

## Related

See `references/languages/rust/rust-async-and-ffi.md` for Rust `unsafe` and callbacks,
`references/languages/c/c.md` for C undefined behaviour, and
`references/engineering/tooling/compilers-and-linking.md` for symbols and link errors.
