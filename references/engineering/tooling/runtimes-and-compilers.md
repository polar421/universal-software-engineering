---
title: "Runtimes, compilers and language toolchains: what executes your code"
topic: "engineering/tooling/runtimes-and-compilers"
scope: "How to identify, install and integrate the compiler or runtime behind a language, including JavaScript runtimes, JVM/CLR, Python implementations, native compilers and language tooling"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://nodejs.org/docs/latest/api/
  - https://bun.sh/docs
  - https://docs.deno.com/
  - https://docs.python.org/3/reference/
  - https://openjdk.org/
  - https://learn.microsoft.com/dotnet/core/
  - https://llvm.org/docs/
related:
  - references/engineering/tooling/build-systems.md
  - references/engineering/tooling/compilers-and-linking.md
  - references/engineering/tooling/editors-and-toolchains.md
---

# Runtimes, compilers and language toolchains

A language name does not identify an executable. “Python” may mean CPython,
PyPy or a bundled interpreter; “JavaScript” may run on V8, JavaScriptCore or
SpiderMonkey; “.NET” may be the shared runtime, a self-contained app or Native
AOT. Bugs that look like language bugs are often a toolchain mismatch. Identify
the implementation, version and target before changing code.

Build-system mechanics and linker details live in
`references/engineering/tooling/build-systems.md` and
`references/engineering/tooling/compilers-and-linking.md`; this page is the map of
implementations and the tools that drive them.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Identify the implementation](#identify-the-implementation)
- [Native compilers](#native-compilers)
- [Managed runtimes: JVM and CLR](#managed-runtimes-jvm-and-clr)
- [JavaScript runtimes](#javascript-runtimes)
- [Python implementations](#python-implementations)
- [BEAM, Dart, Swift and other runtimes](#beam-dart-swift-and-other-runtimes)
- [Build systems and task runners](#build-systems-and-task-runners)
- [Package managers by ecosystem](#package-managers-by-ecosystem)
- [Language servers, debuggers and profilers](#language-servers-debuggers-and-profilers)
- [Toolchain selection and pinning](#toolchain-selection-and-pinning)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A build works on one machine and fails on another with the same language.
- Choosing between Node, Bun and Deno for a CLI or service.
- Deciding between CPython, PyPy and a bundled interpreter.
- Setting up a compiler matrix for Linux, Windows and macOS.
- Adding LSP/DAP support to an editor.
- Auditing which toolchain a CI job actually uses.

For language syntax and libraries, read the language page. For package manager
resolution and lockfiles, read the ecosystem page linked below.

## Identify the implementation

Run the command the build runs, not the one you assume:

```bash
command -v python3 python node bun deno java javac dotnet rustc cargo gcc clang
python3 -VV
node --version
bun --version
deno --version
java -version
dotnet --info
rustc -vV
gcc -v
clang --version
```

Then inspect the project's own pinning:

| Ecosystem | Pin location | Tool that honours it |
| --- | --- | --- |
| Rust | `rust-toolchain.toml`, `Cargo.lock` | rustup, Cargo |
| Node | `.nvmrc`, `package.json` engines, lockfile | nvm/fnm/volta, npm/pnpm/yarn |
| Python | `.python-version`, `requires-python`, lockfile | uv/pyenv/poetry |
| JVM | Gradle toolchain, Maven compiler release | Gradle/Maven |
| .NET | `global.json`, TargetFramework | dotnet/MSBuild |
| Go | `go.mod` toolchain line | Go |
| Swift | `Package.swift` tools version | SwiftPM |
| CMake | `cmake_minimum_required`, presets | CMake |

A version manager that is not active in CI is not pinning anything. Print the
resolved version in the build log.

## Native compilers

| Language | Compiler/driver | Notable targets | Notes |
| --- | --- | --- | --- |
| C | gcc, clang, MSVC, zig cc | Linux, Windows, macOS, embedded | ABI and libc differ; `zig cc` is a cross-compiler |
| C++ | g++, clang++, MSVC, clang-cl | same | Standard library/ABI compatibility is the hard part |
| Rust | rustc (via rustup) | Linux, Windows, macOS, wasm, embedded | Target std libraries must be installed |
| Go | gc | Linux, Windows, macOS, wasm | Cross-compiles with `GOOS`/`GOARCH`; cgo changes that |
| Zig | zig | many via LLVM | `zig build`, `zig cc`; pre-1.0 |
| Nim | nim | C/C++/JS backends | Generated C/C++ is part of the build |
| Crystal | crystal | LLVM, native | Ruby-like; smaller platform matrix |
| D | dmd, ldc, gdc | native | Three compilers with different backends |
| Swift | swiftc | Apple, Linux, Windows (varies) | SwiftPM/Xcode; runtime ships with app |
| Fortran | gfortran, ifx, flang | HPC/native | Library ABI and compiler flags matter |

Cross-compilation needs three things: a compiler that targets the platform, a
sysroot/libraries for that platform, and a runtime/linker that can produce the
final artifact. `rustup target add` or `GOOS=windows go build` solves only the
first two in specific ecosystems; a C dependency still needs a cross toolchain.

## Managed runtimes: JVM and CLR

The JVM executes class files; the CLR executes CIL. Both use JIT compilation,
managed memory and a large standard library. Both also support AOT/native
images with different trade-offs.

| Concern | JVM | .NET CLR |
| --- | --- | --- |
| Bytecode | class files | assemblies/CIL |
| Main JITs | HotSpot C1/C2, Graal | RyuJIT |
| GC | G1, ZGC, Shenandoah, serial/parallel | workstation/server, background GC |
| Modules | JPMS, classpath | assemblies, NuGet |
| Native image | GraalVM Native Image | Native AOT |
| Runtime install | JDK/JRE | .NET runtime/SDK |
| Diagnostics | JFR, jcmd, jstack | dotnet-counters/trace/dump |

JVM runtime choice matters: a `--release 21` build can run on a newer JVM but may
use APIs not present on the target. Use `jdeps`/`jlink` or a tested runtime image.
.NET `TargetFramework` is a compile-time contract; `dotnet publish` determines
whether the target needs a shared runtime installed.

## JavaScript runtimes

| Runtime | Engine | Strengths | Constraints |
| --- | --- | --- | --- |
| Node.js | V8 | Largest ecosystem, mature HTTP/CLI, native addons | Event-loop blocking, packaging size |
| Bun | JavaScriptCore | Fast startup, built-in bundler/test runner/package manager | Younger compatibility surface; test native modules |
| Deno | V8 | Secure-by-default permissions, TypeScript built in, web APIs | Different permission/module model; npm compatibility improving |
| Browsers | V8/JSC/SpiderMonkey | DOM, Web APIs | No filesystem/process; CSP and CORS apply |

A package that works on Node may use native addons or Node-specific globals and
fail on Bun/Deno. Test the actual runtime, not only `node --version`. For server
code, pin the runtime in the container image and in CI.

## Python implementations

| Implementation | Runtime | Strengths | Caveats |
| --- | --- | --- | --- |
| CPython | C | Reference implementation, C extensions, broad wheels | GIL (unless free-threaded build), startup |
| PyPy | RPython JIT | Long-running pure-Python workloads | C-extension compatibility varies |
| GraalPy | GraalVM | JVM interop, some NumPy support | Ecosystem coverage differs |
| MicroPython/CircuitPython | Bare-metal | Microcontrollers | Subset of stdlib and language |

Wheels are built per interpreter/ABI/platform. `pip install` succeeding on
CPython does not imply PyPy support. For embedded, the firmware and library
versions are part of the toolchain.

## BEAM, Dart, Swift and other runtimes

- **BEAM** runs Erlang/Elixir/Gleam. Releases bundle the VM; hot upgrades are
  possible but operationally expensive. NIFs run in-process and can crash the VM.
- **Dart VM** runs JIT during development and AOT for release; Flutter ships the
  engine and Dart code together. Web output is JavaScript/Wasm, not the Dart VM.
- **Swift runtime** is part of the OS on Apple platforms and bundled on Linux;
  deployment target and Swift version both matter.
- **Lua/LuaJIT** embed a small VM; C modules must match the Lua ABI and version.
- **Tcl, Perl, Ruby** each have a main interpreter plus alternative runtimes
  (JRuby, TruffleRuby); native extensions may not port.

## Build systems and task runners

| Tool | Ecosystem | Use | Watch |
| --- | --- | --- | --- |
| Cargo | Rust | build/test/publish | Features, target dirs, workspace resolver |
| CMake | C/C++/Swift | generate Ninja/Make/VS projects | Presets, toolchain files |
| Meson/Ninja | C/C++/Linux | fast builds | Dependency discovery via pkg-config |
| Make | generic | explicit rules | Shell quoting, parallel races |
| MSBuild | .NET/C++ | project builds | SDK imports, configuration names |
| Gradle | JVM/Android | build logic, toolchains | Daemon, configuration cache |
| Maven | JVM | lifecycle/dependency management | Plugin versions, BOMs |
| Bazel | multi-language | hermetic large builds | Toolchains, remote cache, learning curve |
| Buck2 | multi-language | fast monorepos | Ecosystem/toolchain maturity |
| SCons | Python-defined builds | custom native builds | Performance at scale |
| Nix | reproducible environments | dev shells, packages | Store paths, flakes |
| Just/Task | command runners | project recipes | Not dependency-aware build systems |
| Buildroot | embedded Linux | cross-built rootfs | Package versions, reproducibility |
| Yocto | embedded Linux | BSP/distro images | Layer/recipe complexity, build time |

Do not add a second build system to a project that already has one unless the
first cannot express the requirement. Generated build files belong to the
generator, not to hand edits.

## Package managers by ecosystem

| Ecosystem | Manager | Lockfile | Notes |
| --- | --- | --- | --- |
| Rust | Cargo | `Cargo.lock` | Commit for binaries; libraries may omit |
| Node | npm/pnpm/yarn/Bun | lockfile | One manager per repo; do not mix |
| Python | uv/pip/poetry/conda | lock/requirements | Pin interpreter and index |
| JVM | Gradle/Maven | lockfiles/checksums | BOMs manage versions |
| .NET | NuGet | `packages.lock.json` | Enable central package management |
| Go | Go modules | `go.sum` | `GONOSUMDB`/proxy policy |
| Swift | SwiftPM | `Package.resolved` | Pin for apps |
| C/C++ | vcpkg/Conan/system | manifest/lock | ABI and compiler must match |
| Ruby | Bundler | `Gemfile.lock` | Native gems need build tools |
| PHP | Composer | `composer.lock` | Platform requirements in lock |

A lockfile is only useful if CI installs from it (`npm ci`, `cargo build
--locked`, `uv sync --frozen`, `dotnet restore --locked-mode`).

## Language servers, debuggers and profilers

| Tool | Protocol/use | Works with |
| --- | --- | --- |
| clangd | LSP/C++ | clang compilation database |
| rust-analyzer | LSP/Rust | Cargo projects |
| gopls | LSP/Go | Go modules |
| pyright/basedpyright | LSP/Python | Type checking |
| OmniSharp/Roslyn LSP | LSP/C# | .NET solutions |
| jdtls | LSP/Java | Maven/Gradle projects |
| LuaLS | LSP/Lua | Lua workspace |
| Delve | DAP/Go | Go binaries |
| debugpy | DAP/Python | CPython |
| lldb/gdb | native debugging | C/C++/Rust/Swift |
| WinDbg | Windows debugging | native/.NET (with extensions) |
| perf/VTune | profiling | Linux/Windows native |
| JFR/jcmd | JVM diagnostics | running JVMs |
| dotnet-trace/counters | .NET diagnostics | running .NET apps |

Editor extensions are wrappers around these tools. Configure the toolchain path,
compilation database or project file first; reinstalling the extension rarely
fixes a missing compiler.

## Toolchain selection and pinning

1. Read the project's pin files and CI configuration.
2. Use the same major/minor toolchain locally and in CI.
3. Record the resolved versions in build logs and bug reports.
4. For cross-platform builds, use a container or a declared toolchain file, not
   whatever is on the developer's PATH.
5. Test the oldest supported runtime, not only the newest.
6. Remove unused toolchains only after checking scripts and editor configuration.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| “Works locally, fails in CI” | Different compiler/runtime version | Pin and print versions; align images |
| Native module fails after Node upgrade | ABI mismatch | Rebuild against the new runtime |
| C++ link error across libraries | Different standard library/ABI | Use one toolchain and ABI; rebuild deps |
| Python wheel not found | Interpreter/ABI/platform mismatch | Build from source or use a supported wheel |
| JVM `UnsupportedClassVersionError` | Compiled for newer JDK | Set `--release`/toolchain to target |
| .NET app missing runtime | Framework-dependent publish on clean host | Self-contained publish or install runtime |
| Go cgo build fails cross-compiling | C toolchain/sysroot missing | Use a cross toolchain or pure-Go path |
| Wasm module missing imports | Host/glue mismatch | Rebuild module and JS glue together |

## Verification

- `--version`/`--info` output for every tool in the build.
- A clean build from the lockfile in a fresh environment.
- The produced artifact runs on the oldest supported target.
- The debugger/LSP attaches to a real build, not a toy file.
- CI logs contain the resolved toolchain versions.

This page is a researched map, not a test report. Version-specific support must
be checked against the project and vendor documentation on the target date.

## Sources

- Node.js, Bun and Deno documentation.
- Python language reference and CPython documentation.
- OpenJDK and GraalVM documentation.
- Microsoft .NET documentation.
- LLVM/Clang, GCC and Cargo documentation.
- CMake, Meson, Gradle, Maven and Bazel documentation.
- Buildroot and Yocto project documentation.

## Related

- `references/engineering/tooling/build-systems.md` for build graph mechanics.
- `references/engineering/tooling/compilers-and-linking.md` for linkers and ABI.
- `references/engineering/tooling/editors-and-toolchains.md` for LSP/DAP configuration.
