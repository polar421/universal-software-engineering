---
title: "Plugin engineering: extension contracts, isolation and lifecycle"
topic: "application-types/plugins/advanced-plugins"
scope: "How to design, implement, secure, version and operate plugin systems across native, .NET, WebAssembly and script hosts"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://man7.org/linux/man-pages/man3/dlopen.3.html
  - https://learn.microsoft.com/en-us/windows/win32/dlls/dynamic-link-library-best-practices
  - https://learn.microsoft.com/en-us/dotnet/core/tutorials/creating-app-with-plugin-support
  - https://docs.wasmtime.dev/security.html
  - https://www.lua.org/manual/5.4/manual.html
  - https://developer.chrome.com/docs/extensions/develop/migrate/what-is-mv3
  - https://code.visualstudio.com/api/advanced-topics/extension-host
related:
  - references/languages/families/advanced-multi-language.md
  - references/engineering/architecture/advanced-architecture.md
  - references/application-types/plugins/browser-extensions-and-plugins.md
  - references/engineering/security/advanced-security.md
---

# Plugin engineering

A plugin system is a compatibility contract, a trust boundary and a failure-containment
strategy, not an API with a loader attached. The expensive mistakes are
architectural: an ABI that cannot evolve, an unload path that leaves threads
running, or a manifest that requests permissions the host never enforces. This
page covers the mechanisms behind extension systems on desktop, in IDEs,
browsers, games and developer tools, and the rules that keep them from becoming
a remote-code-execution path with a version number.

**Coverage: Level 4.** It assumes working knowledge of one host language and the
C ABI; read `references/languages/families/advanced-multi-language.md` first if that is new.

## Contents

- [When to use this page](#when-to-use-this-page) · [Choose the isolation boundary](#choose-the-isolation-boundary-first) · [The five contracts](#the-five-contracts) · [Manifest and trust](#manifest-discovery-and-trust)
- [Static plugins](#static-plugins) · [Native dynamic plugins](#native-dynamic-plugins) · [Rust](#rust-plugin-hosts-and-guests) · [C++](#c-plugin-interfaces) · [.NET](#net-plugins-and-assemblyloadcontext)
- [WebAssembly](#webassembly-plugins) · [Script plugins](#script-plugins) · [Capabilities](#capabilities-and-permissions) · [Lifecycle](#lifecycle-and-safe-unload) · [Events and commands](#events-hooks-and-commands)
- [Version compatibility](#version-compatibility) · [Dependency isolation](#dependency-isolation) · [Security](#security-boundaries) · [Crashes](#crash-isolation-and-observability)
- [Ecosystem notes](#ecosystem-notes) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- Designing a plugin API that third parties will depend on across releases.
- Choosing between static registration, a shared library, WebAssembly, a
  script, or an out-of-process helper.
- Debugging ABI drift, duplicate symbols, unload crashes or version skew.
- Deciding whether a plugin can escape its sandbox.
- Read `references/application-types/plugins/browser-extensions-and-plugins.md` for
  browser packaging, and `references/languages/families/advanced-multi-language.md` for FFI basics.

## Choose the isolation boundary first

The boundary determines what a plugin can break. Choose it before writing the
API, because changing it later invalidates every plugin.

| Form | Isolation | Update cost | Typical use | Main risk |
| --- | --- | --- | --- | --- |
| Static registration | None; linked into host | Host rebuild | First-party modules, firmware | Feature combinations, binary size |
| Native shared library | Shared address space | Drop-in file | Desktop apps, media hosts, game mods | ABI drift, memory corruption, unload crash |
| .NET assembly | Shared runtime, separate load context | Drop-in assembly | .NET desktop and server | Type identity, unload leaks |
| WebAssembly | Linear-memory sandbox | Drop-in module | Untrusted extensions, edge | Host-function capability leaks |
| Script (Lua/JS/Python) | Usually none unless separate VM/process | Source or bytecode | Games, automation, macros | Ambient authority, exhaustion |
| Out of process | OS process | Executable + protocol | Browsers, language servers, codecs | IPC latency and complexity |
| Remote service | Network | Independent deploy | SaaS integrations | Auth, versioning, availability |

Untrusted code needs a process or WebAssembly boundary. In-process native or
script plugins are for code the user already trusts, and even then a crash must
not lose user data.

## The five contracts

1. **Identity** — stable ID, version, publisher, signature status.
2. **Interface** — host API version, entry points, data layout, ownership.
3. **Lifecycle** — discover, validate, load, init, enable, disable, unload, crash.
4. **Capability** — what the plugin may do, declared and enforced by the host.
5. **Failure** — timeouts, containment, quarantine, rollback, user notice.

If a contract is implicit, a support incident will make it explicit.

```text
discover -> validate -> verify -> check API range -> resolve deps -> load
        -> init(host) -> enable -> [commands, events, UI] -> disable -> deinit
                                             \-> crash -> quarantine -> notify
```

## Manifest, discovery and trust

The manifest is data, never code. Parse it against a schema, reject unknown
required fields, bound strings and lists, and resolve paths relative to the
plugin directory after canonicalisation.

```json
{
  "id": "org.example.format-markdown",
  "version": "2.3.1",
  "publisher": "Example Org",
  "host_api": ">=3.2 <4.0",
  "entrypoint": {"linux-x86_64": "libformat.so", "windows-x86_64": "format.dll"},
  "capabilities": ["document.read", "document.write", "ui.command"],
  "signature": "ed25519:base64..."
}
```

| Scope | Linux | Windows | Trust |
| --- | --- | --- | --- |
| Bundled | `<app>/plugins` | `<app>\\plugins` | Same signer as host |
| System | `/usr/lib/<app>/plugins` | `%ProgramFiles%\\<app>\\plugins` | Package manager |
| User | `$XDG_DATA_HOME/<app>/plugins` | `%LOCALAPPDATA%\\<app>\\plugins` | Verify signature |
| Development | explicit `--plugin-dir` | explicit flag | Developer only |

Never load from the working directory, a temp directory or a world-writable
path: Windows DLL search order and Linux `LD_LIBRARY_PATH` make both a hijack
vector. A signature proves origin, not safety; verify the file digest before
mapping it, pin the publisher for bundled plugins, and show the publisher and
capabilities before enabling a user-installed one.

## Static plugins

Static plugins are linked into the host and registered at startup. They avoid
ABI and unload problems and suit first-party modules and platforms that forbid
dynamic loading. The cost is a combinatorial feature matrix: every combination
must build and test.

```rust
pub trait Exporter: Send + Sync {
    fn id(&self) -> &'static str;
    fn run(&self, input: &[u8]) -> Result<Vec<u8>, String>;
}

pub struct Registry { exporters: Vec<Box<dyn Exporter>> }

impl Registry {
    pub fn register(&mut self, exporter: Box<dyn Exporter>) { self.exporters.push(exporter); }
    pub fn find(&self, id: &str) -> Option<&dyn Exporter> {
        self.exporters.iter().map(|e| e.as_ref()).find(|e| e.id() == id)
    }
}
```

```toml
[features]
default = ["markdown"]
pdf = ["dep:pdf-writer"]
```

Run `cargo test --all-features` and `--no-default-features`. Linker-section
registration (`inventory`, `linkme`) is convenient but interacts badly with
dead-code elimination, LTO and some static linkers; verify it on every target.
In C++, register into a function-local static constructed on first use, not a
global another global may read before construction.

## Native dynamic plugins

Native plugins share the host address space. The loader is easy; the contract is
not.

| Operation | Linux/BSD | Windows | macOS |
| --- | --- | --- | --- |
| Load | `dlopen(path, RTLD_NOW \| RTLD_LOCAL)` | `LoadLibraryExW` | `dlopen` |
| Symbol | `dlsym` | `GetProcAddress` | `dlsym` |
| Error | `dlerror` | `GetLastError` | `dlerror` |
| Unload | `dlclose` | `FreeLibrary` | `dlclose` |
| Inspect | `nm -D`, `readelf -d` | `dumpbin /exports` | `nm -gU` |

Use `RTLD_NOW` so a missing symbol fails at load, and `RTLD_LOCAL` so plugin
symbols cannot interpose on the host. `RTLD_GLOBAL` is occasionally required by
plugins that share a runtime, but creates collision and ordering problems;
justify it explicitly.

```c
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>

typedef struct plugin_api_v1 {
    uint32_t abi_version;
    uint32_t struct_size;
    const char *(*name)(void);
    int (*run)(const char *input, char **output);
    void (*free_string)(char *value);
} plugin_api_v1;

typedef const plugin_api_v1 *(*entry_fn)(uint32_t host_abi);

int load_plugin(const char *path) {
    void *h = dlopen(path, RTLD_NOW | RTLD_LOCAL);
    if (!h) { fprintf(stderr, "%s\n", dlerror()); return -1; }
    dlerror();
    entry_fn entry = (entry_fn)dlsym(h, "plugin_entry_v1");
    const char *err = dlerror();
    if (err || !entry) { dlclose(h); return -1; }
    const plugin_api_v1 *api = entry(1);
    if (!api || api->abi_version != 1
        || api->struct_size != sizeof(plugin_api_v1)) {
        dlclose(h);
        return -1;
    }
    return 0;
}
```

Rules that prevent most incidents:

- **One exported entry point**, everything else hidden (`-fvisibility=hidden`,
  explicit `__declspec(dllexport)`).
- **C ABI at the boundary**: `extern "C"`, fixed-width types, no STL types.
- **Explicit ownership**: every returned pointer has a documented owner and a
  matching free function; never free another module's allocation.
- **No unwinding across the boundary**: a C++ exception or Rust panic crossing
  `extern "C"` is undefined behaviour. Catch and return a code.
- **Version the struct**: `abi_version` and `size` first, new fields appended,
  unknown majors rejected.
- **Unload only when idle**: stop threads, unregister callbacks, close handles.

On Windows, use `LoadLibraryExW` with `LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR |
LOAD_LIBRARY_SEARCH_DEFAULT_DIRS` and call `SetDefaultDllDirectories` early so
dependent DLLs resolve next to the plugin. On Linux, set
`-Wl,-rpath,'$ORIGIN'` for bundled private libraries.

## Rust plugin hosts and guests

A Rust `cdylib` can export a plain C v-table. Keep layout and ownership in C
terms; `Box<dyn Trait>`, `String`, `Vec` and `Result` are not FFI-safe.

```rust
use std::ffi::c_char;

#[repr(C)]
pub struct PluginV1 {
    pub abi_version: u32,
    pub name: unsafe extern "C" fn() -> *const c_char,
    pub run: unsafe extern "C" fn(*const u8, usize, *mut *mut u8, *mut usize) -> i32,
    pub free_buffer: unsafe extern "C" fn(*mut u8, usize),
}

unsafe extern "C" fn name() -> *const c_char { c"example".as_ptr() }

unsafe extern "C" fn run(input: *const u8, len: usize, out: *mut *mut u8, out_len: *mut usize) -> i32 {
    if input.is_null() || out.is_null() || out_len.is_null() { return 1; }
    let bytes = unsafe { std::slice::from_raw_parts(input, len) };
    let boxed = bytes.to_vec().into_boxed_slice();
    unsafe { *out_len = boxed.len(); *out = Box::into_raw(boxed) as *mut u8; }
    0
}

unsafe extern "C" fn free_buffer(ptr: *mut u8, len: usize) {
    if ptr.is_null() { return; }
    let slice = std::ptr::slice_from_raw_parts_mut(ptr, len);
    drop(unsafe { Box::from_raw(slice) });
}

static PLUGIN: PluginV1 = PluginV1 { abi_version: 1, name, run, free_buffer };

#[unsafe(no_mangle)]
pub extern "C" fn plugin_entry_v1(host_abi: u32) -> *const PluginV1 {
    if host_abi == 1 { &PLUGIN } else { std::ptr::null() }
}
```

Rust 2024 requires `#[unsafe(no_mangle)]`. For Rust-to-Rust contracts,
`abi_stable` encodes layout and version checks with `StableAbi`/`RootModule`; it
is a checked ABI, not a universal one. A Rust `dylib` with `extern "Rust"` is
possible when both sides are rebuilt together but symbol mangling and generic
instantiation are not a stable interface.

To survive a panic, catch at the boundary with `catch_unwind`; a
`panic = "abort"` profile cannot catch, and an abort still kills the host.
Process isolation is the only reliable containment for arbitrary native code.

## C++ plugin interfaces

A C++ abstract interface is ABI-specific. Use it only when host and plugin share
compiler, standard library, runtime settings and architecture, and when the
interface uses ABI-stable types.

```cpp
class IPlugin {
public:
    virtual ~IPlugin() = default;
    virtual const char* name() const noexcept = 0;
    virtual bool run(const std::uint8_t* in, std::size_t len,
                     std::uint8_t** out, std::size_t* out_len) noexcept = 0;
};
extern "C" __attribute__((visibility("default"))) IPlugin* plugin_create();
extern "C" __attribute__((visibility("default"))) void plugin_destroy(IPlugin*);
```

The host must call `plugin_destroy`, never `delete` directly: allocation and
deallocation must use the same module and allocator. Build with
`-fvisibility=hidden -fvisibility-inlines-hidden`. Do not let exceptions escape
`noexcept`. RTTI and `dynamic_cast` across a DSO can fail with hidden symbols,
and `typeid` equality is not guaranteed; use an explicit type/version tag.

On Windows, use `__declspec(dllexport/dllimport)` selected by a build
definition. MSVC's `std::string`/`std::vector` layouts differ between debug and
release runtimes; never pass them across the boundary. For interfaces that must
survive independent rebuilds, use the C v-table, or a COM-style interface with
`IUnknown`-compatible layout and reference counting.

## .NET plugins and AssemblyLoadContext

.NET can unload an assembly only from a collectible `AssemblyLoadContext`, and
only when nothing outside it still references the assembly.

```csharp
public sealed class PluginLoadContext : AssemblyLoadContext
{
    private readonly AssemblyDependencyResolver _resolver;
    public PluginLoadContext(string path) : base($"plugin:{Path.GetFileName(path)}", true)
        => _resolver = new AssemblyDependencyResolver(path);

    protected override Assembly? Load(AssemblyName name)
    {
        var p = _resolver.ResolveAssemblyToPath(name);
        return p is null ? null : LoadFromAssemblyPath(p);
    }
}
```

`AssemblyDependencyResolver` reads the plugin's `.deps.json`, keeping its private
dependencies out of the host's graph. The shared contract assembly must stay in
the default context, or the cast to `IPlugin` fails with a type-identity error.
`Unload()` is a request: static events, timers, threads, native handles and
caches can keep the context alive. Verify with a `WeakReference` after forced
collection, and log when it survives. `AppDomain.CreateDomain` is unsupported in
modern .NET; use a process for untrusted or hang-prone plugins.

## WebAssembly plugins

WASM gives memory isolation and a defined instruction set, but only the
capabilities the host imports. A module that can call `fd_write` can still write
files.

```wat
(module
  (import "host_v1" "log" (func $log (param i32 i32)))
  (import "host_v1" "read_doc" (func $read_doc (param i32) (result i32)))
  (memory (export "memory") 1 16)
  (func (export "run") (param i32) (result i32)
    local.get 0 call $read_doc))
```

- Do not expose WASI by default. Expose capability-scoped host functions that
  validate paths, not a preopened root.
- Bound execution: a fuel budget per call and epoch interruption for a watchdog.
- Bound memory: a maximum and a store limiter, or one plugin OOMs the host.
- Validate/compile once, cache the module, instantiate per session or call.
- Copy data through linear-memory offsets; never hand over a host pointer.
- Version the import namespace (`host_v1`) so mismatches fail clearly.

WASM is a good default for third-party desktop/server extensions: portable,
sandboxed by construction, cheap to instantiate. It is poor for raw GPU access,
arbitrary native libraries, or very high-frequency tiny calls without batching.

## Script plugins

Scripts are easy to distribute and easy to get wrong. Unless the interpreter is
in a separate process, the plugin shares the host's memory and authority.

**Lua.** Open only the libraries you need, remove dangerous globals, and bound
memory and instructions:

```c
lua_State *L = luaL_newstate();
luaL_requiref(L, "_G", luaopen_base, 0);
luaL_requiref(L, "table", luaopen_table, 0);
luaL_requiref(L, "string", luaopen_string, 0);
lua_settop(L, 0);
lua_pushnil(L); lua_setglobal(L, "dofile");
lua_pushnil(L); lua_setglobal(L, "loadfile");
lua_pushnil(L); lua_setglobal(L, "load");
lua_pushnil(L); lua_setglobal(L, "require");
```

A custom allocator passed to `lua_newstate` enforces a memory ceiling, and
`lua_sethook` with `LUA_MASKCOUNT` aborts a runaway script. Never expose
`os.execute`, `io.*`, `package.*` or `debug.*` to untrusted code.

**JavaScript.** Node's `vm` module is explicitly not a security boundary. Use a
Worker with a restricted protocol, a separate process, or an isolate library. In
browsers, a sandbox page/Worker plus CSP is the boundary, and Manifest V3 forbids
remotely hosted executable code.

**Python.** Entry points are discovery, not sandboxing:
`entry_points(group="myapp.plugins")` imports the module and runs its top-level
code with host permissions. For untrusted plugins use a subprocess with a
JSON/stdio protocol or WASM. Removing `eval`, restricting imports or audit hooks
does not create a capability sandbox.

## Capabilities and permissions

Declare capabilities in the manifest, grant them at install or first use, and
enforce them in the host API. A permission the plugin can bypass by calling the
OS is decoration.

| Capability | Example grant | Enforced by | Risk if broad |
| --- | --- | --- | --- |
| `document.read` | Document IDs or workspace | Document service | Exfiltration |
| `document.write` | Workspace root | Save pipeline | Destructive edits |
| `fs.read` | One canonical subtree | Path resolver | Key/credential theft |
| `net.connect` | Explicit hostnames | Host HTTP client | Beaconing, upload |
| `process.spawn` | Denied by default | Process service | Full code execution |
| `secrets.read` | Named secret, scoped | Secret service | Credential theft |
| `clipboard.read` | User gesture only | Clipboard API | Silent collection |

Default deny; request the minimum; separate install-time from run-time grants;
expire them; show publisher and capabilities; make revocation effective without
restart. For native plugins, the OS account is the real sandbox and these
capabilities are cooperative unless a process/WASM boundary enforces them.

## Lifecycle and safe unload

| Transition | Must do | On failure |
| --- | --- | --- |
| Validate | Schema, signature, API range, platform | Reject; keep diagnostics |
| Resolve | Dependency ranges, cycle detection | Disable with named missing dep |
| Load | Map module, resolve entry | Unload, log loader error |
| Init | Pass host API and capabilities | Deinit partial state, unload |
| Enable | Register commands/events/UI, start workers | Roll back registrations |
| Disable | Stop new work, cancel, flush | Quarantine after timeout |
| Deinit | Unregister, join threads, free | Leak rather than crash |
| Unload | `dlclose`/`FreeLibrary`/`Unload` | Mark unload unsafe; keep loaded |

Unload is the hardest transition. A native library cannot be unloaded while a
thread executes its code, a callback pointer remains registered, or TLS with a
destructor is live. glibc may mark a library `NODELETE` when it uses TLS or
`__cxa_atexit`, so `dlclose` can succeed without releasing the mapping. Windows
`FreeLibrary` fails or defers while threads are inside the DLL.

Disable first, wait for in-flight calls with a deadline, unregister every
callback and command, join plugin threads, call `deinit`, then unload and verify.
If unload cannot be proven safe, leave the module loaded and mark the plugin
disabled: a small leak beats a use-after-free.

## Events, hooks and commands

- **Ordering:** priority plus registration sequence; document ties. Never rely
  on hash-map order.
- **Mutation:** iterate a snapshot or copy-on-write vector; a handler that
  subscribes during dispatch must not invalidate the iteration.
- **Error containment:** catch per handler, record plugin ID and error, continue
  or abort by policy. One observer must not corrupt host state.
- **Reentrancy:** guard dispatch or document it; recursive emission without a
  depth limit is a stack overflow.
- **Sync vs async:** veto hooks are synchronous. Do not make a veto asynchronous
  by accident.
- **Timeouts:** bound synchronous hooks; run untrusted hooks off the UI thread.
- **Versioning:** event payloads are API; add fields, never change meaning.

Commands need an ID, display name, optional default shortcut and handler; the
host owns conflicts and revocation. Prefer declarative UI contributions (menu
item, panel, status item) so the host can render consistently and revoke on
disable.

## Version compatibility

Use a host API `major.minor` for the contract and a separate plugin version for
the plugin's releases and data migrations.

1. Additive changes only within a major: optional fields, new commands/events.
   Never reorder struct fields or renumber enum values.
2. Reserve fields and error codes; unknown codes become generic failures.
3. Negotiate at load: host passes API version and capabilities; plugin returns
   what it implements; refuse early with a readable message.
4. Test oldest supported plugin on newest host and newest plugin on oldest
   supported host.
5. Keep a deprecation window that names the replacement.
6. Migrate or reject old manifest fields; never silently reinterpret them.

For native structs put `size` and `abi_version` first and grow at the end. For
.NET keep the contract assembly consistently versioned; for WASM version the
import namespace; for scripts keep old method names as aliases during the window.

## Dependency isolation

- **Native:** bundle private libraries beside the plugin (`$ORIGIN` rpath,
  application-local directory), keep symbols local, statically link private C++
  runtimes where licensing allows. Two versions coexist only with isolated
  symbols, separate processes or symbol versioning.
- **.NET:** one collectible `AssemblyLoadContext` per plugin with
  `AssemblyDependencyResolver`; share only the contract.
- **Python:** imports enter `sys.modules` and can shadow the host. Prefer a
  subprocess for untrusted plugins; pin versions for trusted ones.
- **JS:** bundle the plugin or run it in a worker with its own module graph.
- **WASM:** dependencies compile into the module; cleanest isolation, at the
  cost of rebuilds.

Record the resolved dependency graph in the artifact and diagnostics. "Works on
my machine" is usually a resolution difference.

## Security boundaries

- Assume user-installed plugin code is hostile: in-process native code can read
  host memory, including secrets.
- Run the host as the user, never elevated; do not load plugins into a privileged
  service.
- Sandbox with an AppContainer/restricted token (Windows), seccomp/landlock and
  namespaces (Linux), or WASM. A sandbox sharing filesystem and network is not a
  sandbox.
- Verify signature, hash, publisher and TLS download; use the same checks for
  updates and a rollback path.
- Validate IPC: length-prefixed frames, size caps, known message types,
  authenticated peer (socket permissions, pipe ACL, loopback token), no
  arbitrary deserialisation.
- Keep secrets in the host; expose scoped operations, not values; redact logs
  and crash reports.
- Audit plugin ID, version, capabilities, transitions and failures in a
  user-inspectable log.

## Crash isolation and observability

In-process native plugins cannot be contained: a segfault kills the host. If the
product promises a bad plugin will not take down the app, the plugin must run out
of process. There, supervise the child, restart with backoff, quarantine after
repeated crashes, handshake at startup, bound queues and response sizes,
propagate deadlines, and capture stderr and dumps separately.

For in-process plugins: catch at every boundary, never call a plugin from a
signal handler, keep work off the UI thread, and write a crash marker so the next
launch can disable the last-enabled plugin. Do not promise isolation you do not
have.

## Ecosystem notes

| Host | Boundary | Notes |
| --- | --- | --- |
| Desktop | Process/WASM for third party; native for first party | Provide `--safe-mode` to disable all plugins |
| VS Code | Separate extension-host process | Contains crashes, not malicious code; workspace trust matters |
| JetBrains | IDE JVM | Verifier and `since-build`/`until-build`; background work must cancel |
| Browser MV3 | Extension process + permissions | No remote code; ephemeral worker; declarative network rules |
| Games | Loader-dependent, often full authority | Pin loader/game versions; mods execute arbitrary code |
| Chat clients | Official bot API | Client mods violate terms; do not inject code into the client |
| Dev tools | Separate LSP/DAP process | Bound message sizes; version the capabilities handshake |

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Crash on load | Lazy binding miss or ABI mismatch | `RTLD_NOW`, check `abi_version` and struct size |
| Works locally, fails for users | Different compiler/runtime/dependency | Pin toolchain, bundle private deps, publish compatibility matrix |
| Plugin will not unload | Threads, callbacks, TLS, static refs | Disable, unregister, join, verify; else keep loaded |
| Wrong function called | `RTLD_GLOBAL` or unversioned exports | `RTLD_LOCAL`, hidden visibility, one prefixed entry |
| Heap corruption on free | Cross-module allocation | Plugin-owned free function; never free foreign memory |
| Exception kills host | Unwind across `extern "C"` | Catch at boundary, return code, compile with unwinding |
| .NET cast fails | Contract loaded twice | Share contract in default context; use dependency resolver |
| WASM exhausts host | No fuel/epoch/memory limit | Set budgets and store limits |
| Lua reads files | `io`/`os` opened | Open safe libraries only; remove globals; bound resources |
| Permission bypass | Manifest-only check | Enforce in host API; default deny |
| Crash on shutdown | Unload before threads stop | Ordered shutdown: disable, join, deinit, unload |

## Verification

```bash
nm -D --defined-only build/libexample_plugin.so | head
readelf -d build/libexample_plugin.so | grep -E 'SONAME|RPATH|RUNPATH'
ldd build/libexample_plugin.so
x86_64-w64-mingw32-objdump -p plugin.dll | sed -n '/Export/,/^$/p'
cargo test --workspace --all-features
```

A plugin test must prove: a good plugin loads; a missing entry point and an
incompatible ABI are rejected with readable errors; a panic/exception returns an
error without killing the host; disable stops new work; unload is verified or
explicitly refused; and a second plugin cannot read the first's private state.
For WASM add fuel-exhaustion and memory-limit tests; for scripts add a
removed-global test and an instruction-budget test.

The Rust v-table above was compiled as a `cdylib` with `rustc --edition 2024`
and its entry point inspected with `nm -D`; the C loader and Lua snippets were
not executed as a host. Everything else is documented behaviour, not evidence
for a specific loader or runtime version.

## Sources

- `dlopen(3)`: <https://man7.org/linux/man-pages/man3/dlopen.3.html>
- Windows DLL best practices:
  <https://learn.microsoft.com/en-us/windows/win32/dlls/dynamic-link-library-best-practices>
- .NET plugin tutorial: <https://learn.microsoft.com/en-us/dotnet/core/tutorials/creating-app-with-plugin-support>
- Wasmtime security: <https://docs.wasmtime.dev/security.html>
- Lua 5.4 manual: <https://www.lua.org/manual/5.4/manual.html>
- Chrome Manifest V3: <https://developer.chrome.com/docs/extensions/develop/migrate/what-is-mv3>
- VS Code extension host: <https://code.visualstudio.com/api/advanced-topics/extension-host>

## Related

- `references/languages/families/advanced-multi-language.md` for C ABI, ownership and errors.
- `references/engineering/architecture/advanced-architecture.md` for whether the product needs plugins.
- `references/application-types/plugins/browser-extensions-and-plugins.md` for extension
  packaging, permissions and store review.
- `references/engineering/security/advanced-security.md` for threat modelling and sandbox design.
