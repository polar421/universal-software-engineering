---
title: "Multi-language application engineering: boundaries that survive"
topic: "languages/families/advanced-multi-language"
scope: "How to split responsibility across languages, choose a boundary mechanism, preserve ownership and errors, coordinate builds and debug a mixed-runtime application"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://doc.rust-lang.org/nomicon/ffi.html
  - https://pyo3.rs/latest/
  - https://mozilla.github.io/uniffi-rs/
  - https://docs.oracle.com/en/java/javase/21/docs/specs/jni/intro.html
  - https://learn.microsoft.com/dotnet/standard/native-interop/best-practices
  - https://nodejs.org/api/n-api.html
  - https://webassembly.org/docs/security/
related:
  - references/engineering/architecture/advanced-architecture.md
  - references/languages/rust/advanced-rust.md
  - references/languages/families/interoperability.md
  - references/application-types/plugins/browser-extensions-and-plugins.md
---

# Multi-language application engineering

A multi-language application is not a language feature. It is an ownership
agreement: which runtime owns each object, who may block, how failure crosses the
boundary, which build produces which artifact, and how a developer reads a stack
trace that spans two runtimes. Most failures come from an unstated part of that
agreement, not from syntax. For individual binding APIs see
`references/languages/families/interoperability.md`; for Rust internals see
`references/languages/rust/advanced-rust.md`.

## When to use this page

- One language has a library or performance characteristic the application needs.
- A native core must serve a web, desktop, mobile or managed UI.
- A Python or TypeScript product needs a Rust/C++ compute path.
- Two teams own different runtimes and must integrate.
- A boundary already exists and is leaking memory, deadlocking or crashing.
- Read `references/languages/families/interoperability.md` for compiler flags and APIs.

## Contents

- [1. Decide what each language owns](#1-decide-what-each-language-owns)
- [2. Boundary mechanisms](#2-boundary-mechanisms)
- [3. The 13 practical combinations](#3-the-13-practical-combinations)
- [4. Ownership and data across the boundary](#4-ownership-and-data-across-the-boundary)
- [5. Error propagation](#5-error-propagation)
- [6. ABI rules](#6-abi-rules)
- [7. Worked architecture: Rust core and TypeScript UI](#7-worked-architecture-rust-core-and-typescript-ui)
- [8. Worked architecture: Python orchestration and Rust compute](#8-worked-architecture-python-orchestration-and-rust-compute)
- [9. Build and dependency coordination](#9-build-and-dependency-coordination)
- [10. Debugging across boundaries](#10-debugging-across-boundaries)
- [11. Testing the boundary](#11-testing-the-boundary)
- [12. Packaging and platform compatibility](#12-packaging-and-platform-compatibility)
- [13. Failure modes](#13-failure-modes)
- [14. Verification](#14-verification)
- [Sources](#sources)
- [Related](#related)

## 1. Decide what each language owns

Assign by capability, not preference. A boundary is justified when one side has
something the other cannot reasonably provide: a mature native library, a verified
kernel, a platform API, a UI ecosystem, a managed runtime's libraries or a
sandbox.

| Responsibility | Prefer owning it in | Reason |
| --- | --- | --- |
| Business rules and invariants | The language the team maintains best | Rules change most; keep feedback short |
| Hot numeric loops, parsing, codecs | Rust, C, C++ | Predictable layout, no GC pauses, SIMD |
| Platform APIs (Win32, COM, JNI, Apple) | C/C++/Objective-C or the native language | The ABI is defined there |
| UI, accessibility, design system | The UI framework's language | Reimplementing widgets loses platform behaviour |
| Orchestration, plugins, scripting | Python, TypeScript, Lua | Ecosystem and iteration speed |
| Untrusted extensions | WASM or a separate process | Memory and capability isolation |

Rules that prevent most pain:

1. **One owner per object.** Write down allocator, freer, lifetime, thread affinity.
2. **One direction of dependency.** UI may call core; core must not import UI types.
3. **A narrow, versioned interface.** Ten functions with plain data beat a shared
   object model.
4. **Boundary data is plain.** Integers, floats, byte slices, UTF-8 strings and
   opaque handles. No runtime objects, exceptions, closures or threads.
5. **Put the boundary where failure is contained.** In-process for trusted, hot,
   small data; process/WASM for untrusted, crash-prone or independently versioned code.

## 2. Boundary mechanisms

| Mechanism | Direction | Ownership | Error model | Build cost | Debug | Use when |
| --- | --- | --- | --- | --- | --- | --- |
| C ABI | Any → C-compatible library | Explicit free; opaque handles | Return code + out-params | Low | Medium | Stable native core for many hosts |
| C++ ABI | C++ ↔ C++ | Constructors/destructors, same allocator | Exceptions within one ABI | Low | Medium | Both sides share toolchain and stdlib |
| PyO3 | Rust ↔ Python | Python refcounts + Rust ownership | `PyResult`, wrapper exceptions | Medium | Medium | Python product with a Rust core |
| UniFFI | Rust → Kotlin/Swift/Python | Generated wrappers, Rust owns internals | Typed errors per language | Medium | Medium | One Rust core for mobile and desktop |
| JNI | Java/Kotlin ↔ native | Local/global refs, explicit release | `ThrowNew`, status codes | High | High | Android/JVM hot path needing native |
| JNA | Java ↔ C library | Java-side memory, native pointers | Last-error/return codes | Low | Medium | Admin tools, low call volume |
| P/Invoke | .NET ↔ native | Marshalled/pinned memory, `SafeHandle` | HRESULT/return + last error | Low | Medium | Windows APIs or a C library |
| C++/CLI | .NET ↔ C++ (Windows) | Mixed-mode assembly | Managed exceptions at wrapper | Medium | High | Legacy Windows C++ only |
| WebAssembly | Host ↔ sandboxed module | Linear memory, host copies | Traps + imported errors | Medium | Medium | Untrusted plugins, portable compute |
| Shared library | Process → library | ABI + symbol visibility | Return codes | Medium | Medium | Plugins, system libraries |
| Static library | Link time | Copied into consumer | Return codes | Low | Low | One artifact, no discovery |
| REST/JSON | Service ↔ service | Each owns its data | HTTP status + error body | Low | Low | Different teams/runtimes |
| gRPC | Service ↔ service | Message ownership, no shared memory | Status codes, deadlines | Medium | Medium | Typed, streaming, polyglot services |
| Message queue | Producer → consumer | Serialised payload, broker retains | Retry/DLQ, at-least-once | Medium | High | Async work, spikes, decoupling |

Shortcut: trusted, same-release, hot calls justify an in-process ABI; otherwise
prefer a process boundary; untrusted code needs WASM or a sandbox.

## 3. The 13 practical combinations

| Combination | Useful when | Responsibility split | Communication | Hardest failure |
| --- | --- | --- | --- | --- |
| Rust + TypeScript | Native performance with a web UI | Rust: compute/IO; TS: UI/state | Node-API, WASM, JSON-lines sidecar | Addon rebuild per Node ABI; blocking the loop |
| Rust + Python | Python product needs a fast core | Python: glue; Rust: hot path | PyO3/maturin, UniFFI, CLI+JSON | GIL held during compute; wheel matrix |
| Rust + C/C++ | Reuse a C/C++ library or expose Rust | C/C++: existing; Rust: safe layer | bindgen/cbindgen, C ABI, cxx | UB and allocator mismatch at the seam |
| Rust + C# | .NET app with a Rust core | C#: UI/domain; Rust: native work | C ABI + P/Invoke | String/array marshalling and layout |
| C++ + C# | Windows app reusing C++ | C++: engine; C#: UI/business | C ABI or C++/CLI | C++/CLI pins the app to MSVC and Windows |
| Python + C++ | Scientific or imaging library | Python: workflow; C++: kernels | pybind11, Cython, C API | Refcounts and C++ stdlib ABI |
| Python + Rust | Rust-first version of the above | Python: API; Rust: core | PyO3/maturin, UniFFI, sidecar | Panic across FFI; abi3 limits |
| Java + Kotlin | JVM application with mixed code | Kotlin: new; Java: legacy/libs | Same JVM, direct calls | Kotlin features invisible from Java |
| JavaScript + Rust | Browser or Node performance | JS: UI/glue; Rust: compute | WASM, Node-API, sidecar | WASM copies; async boundary |
| Go + TypeScript | Go service with a web frontend | Go: API/jobs; TS: UI | REST/JSON, gRPC-Web, SSE | Schema and error-shape drift |
| C + Python | Legacy C library or CPython extension | C: library; Python: orchestration | CPython API, ctypes, cffi | A segfault kills the interpreter |
| Swift + C++ | Apple app using a C++ engine | Swift: UI; C++: engine | C ABI, Objective-C++, Swift interop | ARC vs C++ lifetime; toolchain coupling |
| Kotlin + Rust | Android app with a Rust core | Kotlin: UI/platform; Rust: logic | JNI or UniFFI | Local-ref overflow, thread attach, ABIs |

**C++ + C#** through C++/CLI is Windows-only and pins the build to MSVC; prefer a
C ABI unless legacy code already depends on mixed-mode assemblies. **Java +
Kotlin** looks trivial, but default arguments, value classes, suspend functions
and nullability do not map cleanly to Java; design that surface deliberately.

## 4. Ownership and data across the boundary

| Pattern | Contract | Cost | Use when |
| --- | --- | --- | --- |
| Caller-owned buffer | Caller passes pointer + capacity; callee returns length | Two calls or size query | Fixed-size or streaming data |
| Callee-allocated + free function | Callee returns pointer; caller calls matching free | Leak if free is forgotten | Strings, variable-size results |
| Opaque handle | Handle + accessor functions + explicit destroy | Indirection, lifetime discipline | Long-lived objects and plugins |
| Copy in / copy out | Each runtime owns its representation | Allocation and latency | Small payloads, safety over speed |

- **Allocator symmetry.** Memory allocated by one CRT/heap must be freed by the
  same one. Windows DLL and EXE heaps can differ. Expose `free_*` or pass an
  allocator vtable.
- **Strings are bytes plus a contract.** UTF-8 with pointer + length at a generic
  boundary; UTF-16 at Win32/COM. Never assume NUL termination for binary data.
- **Arrays and structs need layout.** Pointer, count, element size and alignment;
  check `size_of` and offsets on both sides. Packing changes alignment.
- **Handles and callbacks have lifetimes.** A non-null handle can be stale;
  version-tag it. Callbacks need user data, a destructor and documented
  reentrancy and threading.
- **GC objects must be pinned or copied.** .NET can move objects; JVM needs a
  global reference; Python needs an owned reference. Thread affinity is ownership:
  COM apartments, UI toolkits and some GPU APIs require a specific thread.

## 5. Error propagation

Never let a native panic or language exception cross an FFI frame; the behaviour
is undefined or aborts.

```c
typedef enum { ENGINE_OK = 0, ENGINE_INVALID_ARGUMENT = 1,
               ENGINE_NOT_FOUND = 2, ENGINE_IO = 3, ENGINE_INTERNAL = 4 } engine_status;
typedef struct { engine_status code; int retryable; char message[256]; } engine_error;
```

- **Catch at the boundary.** Rust `catch_unwind`, C++ `catch (...)`, then convert.
- **Map at the wrapper.** A status becomes a Python/.NET/Java exception or a Rust
  `Result`; the core does not know host exception types.
- **Keep codes stable.** Hosts branch on them; changing meaning breaks callers.
- **Include context and retryability.** Operation, input shape, path, cause; a
  busy lock is retryable, bad input is not.
- **Preserve the cause in logs** before conversion; include the operation and input shape.
- **Test the error path:** null, empty, oversized, invalid UTF-8, permission denied.

## 6. ABI rules

| Rule | Detail |
| --- | --- |
| `#[repr(C)]` / `extern "C"` | Rust's default layout is unspecified; C++ mangling is not portable |
| Fixed-width integers | `int32_t`, `uint64_t`; `long` differs on Windows |
| No C++ standard-library types | `std::string`, `vector`, `unique_ptr`, exceptions cross badly |
| Explicit alignment/packing | Document and assert it |
| Version the interface | `abi_version` and `struct_size` first |
| Append-only growth | Never insert fields in the middle; pass size for compatibility |
| Opaque handles over structs | Implementation can grow without breaking callers |
| No unwinding across FFI | Catch panics/exceptions inside |
| Symbol visibility | Export only the API (`-fvisibility=hidden`; Rust `pub` is not C visibility) |
| Threading and lifetime contract | State who may call and how long pointers live |
| Semantic versioning | Breaking ABI needs a new soname/major and a window |

A versioned table is a robust plugin ABI:

```c
typedef struct {
  uint32_t abi_version; uint32_t struct_size; const char *name;
  int (*process)(void *state, const uint8_t *in, size_t in_len,
                 uint8_t **out, size_t *out_len, char *err, size_t err_len);
  void (*destroy)(void *state);
} plugin_api;
const plugin_api *plugin_entry(uint32_t host_abi_version);
```

The host rejects a null entry, a mismatched major, or a `struct_size` smaller than
the fields it reads. C++ ABIs get none of this portability: `_GLIBCXX_USE_CXX11_ABI`,
libc++ vs libstdc++, or MSVC versions can fail to link or crash.

## 7. Worked architecture: Rust core and TypeScript UI

Use a JSON-lines process boundary when UI and core ship together but you want
crash containment, no Node-API rebuild matrix and a language-neutral contract.
Use Node-API only when per-call latency dominates; use WASM in a browser or
untrusted context.

```text
rust-ts-app/
├── crates/engine-core/src/lib.rs      # pure Rust, unit-tested
├── crates/engine-cli/src/main.rs      # JSON-lines adapter
├── contract/engine.schema.json        # versioned request/response schema
├── packages/engine-client/src/client.ts
├── tests/boundary.test.mjs
└── package.json               # build/test orchestration
```

Requests and responses are one JSON object per line, with `id`, `method` and
`params`, answered by `ok` plus `result` or a typed `error`.

```rust
use std::io::{self, BufRead, Write};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};

#[derive(Deserialize)]
struct Request { id: u64, method: String, #[serde(default)] params: Value }
#[derive(Serialize)]
struct Response { id: u64, ok: bool,
  #[serde(skip_serializing_if = "Option::is_none")] result: Option<Value>,
  #[serde(skip_serializing_if = "Option::is_none")] error: Option<ApiError> }
#[derive(Serialize)]
struct ApiError { code: &'static str, message: String, retryable: bool }

fn invalid(message: impl Into<String>) -> ApiError {
    ApiError { code: "invalid_argument", message: message.into(), retryable: false }
}
fn summarize(values: &[f64]) -> Result<Value, ApiError> {
    if values.is_empty() || values.iter().any(|v| !v.is_finite()) {
        return Err(invalid("values must be finite and non-empty"));
    }
    let sum: f64 = values.iter().sum();
    Ok(json!({ "count": values.len(), "sum": sum, "mean": sum / values.len() as f64 }))
}
fn handle(request: Request) -> Response {
    let outcome = match request.method.as_str() {
        "summarize" => request.params.get("values").and_then(Value::as_array)
            .ok_or_else(|| invalid("params.values must be an array"))
            .and_then(|items| items.iter().map(Value::as_f64).collect::<Option<Vec<_>>>()
                .ok_or_else(|| invalid("values must be numbers")))
            .and_then(|values| summarize(&values)),
        other => Err(ApiError { code: "unknown_method",
            message: format!("unknown method: {other}"), retryable: false }),
    };
    match outcome {
        Ok(result) => Response { id: request.id, ok: true, result: Some(result), error: None },
        Err(error) => Response { id: request.id, ok: false, result: None, error: Some(error) },
    }
}
fn main() -> io::Result<()> {
    let mut out = io::BufWriter::new(io::stdout());
    for line in io::stdin().lock().lines() {
        let line = line?;
        if line.trim().is_empty() { continue; }
        let response = serde_json::from_str::<Request>(&line).map(handle)
            .unwrap_or_else(|e| Response { id: 0, ok: false, result: None,
                error: Some(ApiError { code: "invalid_json", message: e.to_string(), retryable: false }) });
        serde_json::to_writer(&mut out, &response)?;
        out.write_all(b"\n")?;
        out.flush()?;
    }
    Ok(())
}
```


The TypeScript client spawns the binary, correlates ids, buffers partial lines,
rejects pending calls on exit, forwards stderr to diagnostics and exposes typed
methods generated from the schema.

```ts
export interface Summary { count: number; sum: number; mean: number }
export interface EngineClient {
  call(method: "summarize", params: { values: number[] }): Promise<Summary>;
  close(): void;
}
```

The implementation spawns the binary, reads stdout with `readline`, keeps a
`Map<id, pending>`, rejects every pending call when the child exits, and forwards
stderr to diagnostics.

```bash
cargo build -p engine-cli --locked
node --test tests/boundary.test.mjs
```

The test must use the real binary, assert a success shape and a typed error, and
run a process-exit case. It must not mock the boundary it is meant to prove.

## 8. Worked architecture: Python orchestration and Rust compute

Use PyO3 with maturin when Python owns the workflow and Rust owns a CPU-heavy
function; keep the module narrow and map errors at the wrapper.

```text
py-rust/
├── crates/engine/{Cargo.toml,src/lib.rs}
├── pyproject.toml
├── python/engine/__init__.py          # Python facade and typing
└── tests/test_engine.py
```

```toml
# pyproject.toml
[build-system]
requires = ["maturin>=1.7,<2.0"]
build-backend = "maturin"
[project]
name = "engine"
version = "0.1.0"
requires-python = ">=3.10"
dependencies = []
[tool.maturin]
python-source = "python"
module-name = "engine._engine"
features = ["pyo3/extension-module"]
```

```rust
// crates/engine/src/lib.rs
use pyo3::create_exception;
use pyo3::exceptions::PyException;
use pyo3::prelude::*;

create_exception!(engine, EngineError, PyException);

fn checked(values: &[f64]) -> PyResult<()> {
    if values.is_empty() || values.iter().any(|value| !value.is_finite()) {
        return Err(EngineError::new_err(("invalid_argument", "values must be finite and non-empty")));
    }
    Ok(())
}

#[pyfunction]
fn summarize(values: Vec<f64>) -> PyResult<(usize, f64, f64)> {
    checked(&values)?;
    let sum: f64 = values.iter().sum();
    Ok((values.len(), sum, sum / values.len() as f64))
}

#[pyfunction]
fn summarize_release(py: Python<'_>, values: Vec<f64>) -> PyResult<(usize, f64, f64)> {
    checked(&values)?;
    let result = py.allow_threads(|| {
        let sum: f64 = values.iter().sum();
        (values.len(), sum, sum / values.len() as f64)
    });
    Ok(result)
}

#[pymodule]
fn _engine(module: &Bound<'_, PyModule>) -> PyResult<()> {
    module.add("EngineError", module.py().get_type::<EngineError>())?;
    module.add_function(wrap_pyfunction!(summarize, module)?)?;
    module.add_function(wrap_pyfunction!(summarize_release, module)?)?;
    module.add("__version__", env!("CARGO_PKG_VERSION"))?;
    Ok(())
}
```

The crate is a `cdylib` named `_engine`, with
`pyo3 = { version = "0.23", features = ["extension-module", "abi3-py310"] }`;
pin the release your maturin supports.

```python
# python/engine/__init__.py
from ._engine import EngineError, __version__, summarize, summarize_release
__all__ = ["EngineError", "__version__", "summarize", "summarize_release"]
```

The PyO3 pin is illustrative: the code uses the `Bound` API introduced in 0.21.
Use the release your maturin supports and read the migration notes. `abi3-py310`
produces one wheel across CPython 3.10+ at the cost of the limited API.

```bash
python3 -m venv .venv
.venv/bin/pip install maturin pytest
.venv/bin/maturin develop --release
.venv/bin/pytest -q
```

The boundary test covers success, empty, non-finite, a large input that releases
the GIL, and the exception type/attributes.

## 9. Build and dependency coordination

```bash
cargo build --workspace --locked
npm ci --prefix packages/ui
node scripts/check-contract.mjs
```

- **Pin toolchains and commit lockfiles.** `rust-toolchain.toml`, `.nvmrc`,
  `requires-python`, `global.json`, plus `Cargo.lock` and `package-lock.json`.
  Floating graphs make boundary bugs irreproducible.
- **Build native artifacts once per platform**, then package. Do not compile in a
  user's post-install script unless that is the product.
- **Version the contract and generated code.** A schema hash rejects incompatible
  builds early; CI regeneration must produce no diff.
- **Keep build outputs out of source control** (`target/`, `build/`, `bin/`,
  `obj/`, `node_modules/`).

## 10. Debugging across boundaries

| Symptom | First tool | Capture |
| --- | --- | --- |
| Crash in native code | gdb/lldb, core dump | Both stacks, library paths, symbols |
| Python extension exception | `PYTHONFAULTHANDLER=1` | Native cause before conversion |
| JNI crash/ref overflow | `-Xcheck:jni`, `jcmd` | Attached threads, ref counts |
| .NET native call fails | `Marshal.GetLastWin32Error` | HRESULT/errno, library resolution |
| Node addon crash | `--abort-on-uncaught-exception`, core | ABI, addon path, loop state |
| Symbol not found | `ldd`, `nm -D`, `objdump -T`, `dumpbin /exports` | soname, rpath, visibility |
| Deadlock | gdb, `py-spy dump`, JFR, `dotnet-dump` | Locks across boundary, thread affinity |
| Memory growth | ASan/valgrind/heaptrack, `tracemalloc` | Allocation owner, retained handle |

Build with symbols and pass an explicit request id across the boundary; timestamps
will not correlate concurrent calls. Reproduce with the smallest host and
sanitizers on. Never continue after a cross-boundary crash.

## 11. Testing the boundary

| Layer | Test | Proves |
| --- | --- | --- |
| Core | Unit and property tests in its language | Logic correct without the host |
| Interface | Golden calls, null/empty/oversized, bad encoding | Contract handles hostile input |
| Layout | `sizeof`/`offsetof` assertions on both sides | Structs agree |
| Error | Every status/exception path | Host sees typed failure |
| Lifecycle | Create/use/destroy, repeated init, unload | No leak or stale handle |
| Concurrency | Parallel calls, callback reentrancy, affinity | Threading contract is real |
| Integration | Real host loads real artifact | Packaging and loading work |

Fuzz the boundary parser, not just the core: length checks, UTF-8 validation, size
overflow and ownership on error paths are where memory-safety bugs live.

## 12. Packaging and platform compatibility

| Host | Artifact | Watch |
| --- | --- | --- |
| Python | Wheel (manylinux, musllinux, macOS, Windows) | ABI tag, glibc baseline, auditwheel/delvewheel |
| Node | Node-API addon or prebuilt binary | N-API version, platform/arch, Electron ABI |
| JVM | Jar with native libs or classifier | Extract to temp, `java.library.path`, Android `jniLibs` |
| .NET | RID-specific native assets | `runtimes/<rid>/native`, trimming, AOT |
| Android | `.so` per ABI | 16 KB page alignment, NDK ABI |
| iOS | XCFramework/static library | Signing, simulator vs device slices |
| Linux | Shared library with soname + rpath | `$ORIGIN`, Flatpak sandbox, missing system libs |
| Windows | DLL beside EXE or versioned directory | DLL search order, VC++ runtime, Authenticode |
| macOS | Universal binary or two slices | Hardened runtime, notarisation, `@rpath` |

A cross-build is not a platform test; record unexercised targets as unexecuted.

## 13. Failure modes

| Failure | Symptom | Cause | Fix |
| --- | --- | --- | --- |
| Double free | Crash/heap corruption at shutdown | Both sides free one pointer | One owner; document the freer |
| Use-after-free | Intermittent corruption under load | Borrowed pointer outlives owner | Copy or take ownership |
| Allocator mismatch | Heap assertion or glibc abort | Free in a different CRT/heap | Free function from allocator side |
| Exception across FFI | Abort or undefined behaviour | Panic/throw escapes the library | Catch at boundary, return status |
| ABI drift | Wrong values after upgrade | Layout or symbol version changed | Version + size fields, layout tests |
| GC moved object | Corruption after collection | Native pointer to managed object | Pin or copy |
| Reference leak | Memory grows per call | Missing DECREF/global-ref release | Ownership rules, leak test |
| GIL deadlock | Python hangs | Callback re-enters Python with GIL held | Release GIL around blocking work |
| JNI local-ref overflow | JVM abort in a loop | Local refs not released | `DeleteLocalRef`, scoped frames |
| Callback reentrancy | Deadlock or stack overflow | Host lock held during callback | No locks across callbacks |
| Symbol collision | Wrong function called | Two libraries export one name | Visibility, namespacing, version script |
| Missing native lib | Import/DLL error on user machines | Artifact not packaged or wrong arch | Wheel/RID packaging, clean-env smoke |
| Blocked event loop | UI freezes | Synchronous native call on main thread | Worker/process or async API |

## 14. Verification

```bash
nm -D --defined-only target/release/libengine.so | head
cargo test --workspace --locked
cc -std=c17 -Wall -Wextra -Werror tests/abi_layout.c -o /tmp/abi_layout && /tmp/abi_layout
.venv/bin/maturin develop --release
.venv/bin/pytest -q
node --test tests/boundary.test.mjs
java -Xcheck:jni -Djava.library.path=./native -cp build demo.NativeMath
node scripts/check-contract.mjs --against contract/engine.schema.json
```

Record host, runtime versions and artifact paths with the result. A boundary test
that passes with a locally built debug library is not evidence that the packaged
release loads.

## Sources

- Rust FFI and soundness, https://doc.rust-lang.org/nomicon/ffi.html
- PyO3 user guide, https://pyo3.rs/latest/
- UniFFI, https://mozilla.github.io/uniffi-rs/
- JNI specification, https://docs.oracle.com/en/java/javase/21/docs/specs/jni/intro.html
- .NET native interop, https://learn.microsoft.com/dotnet/standard/native-interop/best-practices
- Node-API, https://nodejs.org/api/n-api.html
- WebAssembly security, https://webassembly.org/docs/security/

## Related

- `references/languages/families/interoperability.md` for binding APIs and examples.
- `references/languages/rust/advanced-rust.md` for `unsafe`, FFI and crate types.
- `references/application-types/plugins/browser-extensions-and-plugins.md` for versioned
  extension interfaces and sandboxing.
- `references/engineering/deployment/ci-cd-and-release.md` for artifact pipelines.
