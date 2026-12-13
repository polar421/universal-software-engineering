---
title: "Tool index: build, debug, test, profile and ship"
topic: "indexes/tools"
scope: "Lookup from a development tool to the corpus page that explains its use"
status: verified
last_verified: 2026-12-13
confidence: high
sources: []
related:
  - references/engineering/tooling/build-systems.md
  - references/engineering/debugging/debugging.md
---

# Tool index

## Build and dependency

| Tool | Use | Page |
| --- | --- | --- |
| Cargo | Rust build, tests, dependencies | `references/engineering/tooling/build-systems.md` |
| rustup | Rust toolchains and targets | `references/languages/rust/rust.md` |
| CMake | C/C++ build generation | `references/engineering/tooling/build-systems.md` |
| Meson | C/C++ build definition | `references/engineering/tooling/build-systems.md` |
| Ninja | Fast build executor | `references/engineering/tooling/build-systems.md` |
| Make | Generic build automation | `references/engineering/tooling/build-systems.md` |
| Bazel | Hermetic multi-language builds | `references/engineering/tooling/build-systems.md` |
| Gradle | JVM/Android builds | `references/engineering/tooling/build-systems.md` |
| Maven | JVM builds | `references/engineering/tooling/build-systems.md` |
| MSBuild / dotnet CLI | .NET builds | `references/engineering/tooling/build-systems.md` |
| SCons | Python-based builds | `references/engineering/tooling/build-systems.md` |
| Just / Task | Command runners | `references/engineering/tooling/build-systems.md` |
| Nix / flakes | Reproducible environments | `references/engineering/tooling/build-systems.md` |
| ccache / sccache | Compiler caching | `references/engineering/tooling/build-systems.md` |
| vcpkg / Conan | C++ package managers | `references/engineering/tooling/build-systems.md` |
| pkg-config | Native library discovery | `references/engineering/tooling/compilers-and-linking.md` |
| pnpm / npm / yarn / Bun | JS package managers | `references/languages/families/javascript-typescript.md` |
| uv / pip / poetry | Python environments | `references/languages/python/python.md` |
| Go modules | Go dependencies | `references/languages/go/go.md` |
| NuGet | .NET packages | `references/languages/csharp/csharp-dotnet.md` |

## Language-specific toolchains

| Tool | Use | Page |
| --- | --- | --- |
| GHC, GHCup, Cabal, Stack | Haskell compiler, toolchain and packages | `references/languages/haskell/haskell.md` |
| opam, dune | OCaml packages and build | `references/languages/ocaml/ocaml.md` |
| renv, CRAN | R project libraries and packages | `references/languages/r/r.md` |
| Nimble | Nim packages and builds | `references/languages/nim/nim.md` |
| Shards | Crystal dependency management | `references/languages/crystal/crystal.md` |
| SwiftPM, swiftc | Swift builds and toolchains | `references/languages/swift/swift.md` |
| pub, dart | Dart packages and toolchain | `references/languages/dart/dart.md` |
| Composer | PHP dependencies | `references/languages/php/php.md` |
| Bundler, gem | Ruby dependencies | `references/languages/ruby/ruby.md` |
| LuaRocks | Lua packages | `references/languages/lua/lua.md` |
| sbt, Scala CLI, Mill | Scala builds | `references/languages/scala/scala.md` |
| Pkg.jl, juliaup | Julia packages and versions | `references/languages/julia/julia.md` |

## Compilers and linkers

| Tool | Use | Page |
| --- | --- | --- |
| gcc / g++ | C/C++ compilation | `references/engineering/tooling/compilers-and-linking.md` |
| clang / clang++ | C/C++/Objective-C | `references/engineering/tooling/compilers-and-linking.md` |
| MSVC (cl.exe) | Windows C/C++ | `references/engineering/tooling/compilers-and-linking.md` |
| lld / ld.gold / mold | Fast linkers | `references/engineering/tooling/compilers-and-linking.md` |
| MinGW-w64 | Windows GNU toolchain | `references/platforms/cross-platform/build-and-test-matrix.md` |
| zig cc | Cross-compiling C/C++ | `references/languages/families/systems-niche.md` |
| LLVM tools (llvm-objdump, llvm-readelf) | Binary inspection | `references/engineering/tooling/compilers-and-linking.md` |
| pkgconf | Library flags | `references/engineering/tooling/compilers-and-linking.md` |
| GHC | Haskell compilation | `references/languages/haskell/haskell.md` |
| ocamlopt / ocamlc | OCaml native and bytecode | `references/languages/ocaml/ocaml.md` |
| swiftc | Swift compilation | `references/languages/swift/swift.md` |
| kotlinc, K2 FIR/IR | Kotlin compilation | `references/languages/kotlin/kotlin-compiler-and-ir.md` |
| scalac, TASTy | Scala compilation and typed artifacts | `references/languages/scala/scala-compiler-and-tasty.md` |
| Julia compiler | Julia inference, LLVM and precompilation | `references/languages/julia/julia-compiler-and-runtime.md` |
| YARV | Ruby bytecode VM | `references/languages/ruby/ruby-vm-and-gc.md` |
| PHP OPcache / JIT | PHP engine cache and compilation | `references/languages/php/php-engine-and-opcache.md` |
| Lua VM / LuaJIT | Lua bytecode and tracing JIT | `references/languages/lua/lua-vm-and-gc.md` |
| Dart VM / AOT | Dart JIT, snapshots and AOT | `references/languages/dart/dart-vm-and-compiler.md` |
| crystal build | Crystal native compilation | `references/languages/crystal/crystal.md` |

## Debugging

| Tool | Platform | Use | Page |
| --- | --- | --- | --- |
| GDB | Linux | Native debugging, cores | `references/engineering/debugging/debugging.md` |
| LLDB | Linux/macOS | Native debugging | `references/engineering/debugging/debugging.md` |
| WinDbg | Windows | Kernel/user dumps | `references/engineering/debugging/debugging.md` |
| Visual Studio debugger | Windows | .NET/native | `references/engineering/debugging/debugging.md` |
| ProcDump | Windows | Crash/hang dumps | `references/engineering/debugging/debugging.md` |
| strace / ltrace | Linux | Syscall/library tracing | `references/engineering/debugging/debugging.md` |
| perf | Linux | CPU profiling | `references/engineering/performance/performance.md` |
| bpftrace / eBPF | Linux | Dynamic tracing | `references/engineering/debugging/debugging.md` |
| Valgrind | Linux | Memory/leaks/races | `references/engineering/debugging/debugging.md` |
| AddressSanitizer | cross | Memory errors | `references/engineering/debugging/debugging.md` |
| ThreadSanitizer | cross | Data races | `references/engineering/debugging/debugging.md` |
| Miri | Rust | Undefined behaviour in unsafe | `references/languages/rust/rust-async-and-ffi.md` |
| RenderDoc | cross | Graphics frames | `references/application-types/games/graphics-apis.md` |
| Tracy | cross | Frame profiler | `references/engineering/performance/performance.md` |
| PerfView / WPA | Windows | ETW analysis | `references/engineering/performance/performance.md` |
| JFR / async-profiler | JVM | CPU/alloc/latency | `references/languages/families/java-kotlin.md` |
| py-spy | Python | Sampling profiler | `references/languages/python/python.md` |
| pprof | Go | CPU/heap/goroutine | `references/languages/go/go.md` |

## Testing

| Tool | Ecosystem | Use | Page |
| --- | --- | --- | --- |
| cargo test / nextest | Rust | Unit/integration | `references/engineering/testing/testing.md` |
| proptest / quickcheck | Rust | Property testing | `references/engineering/testing/testing.md` |
| cargo-fuzz / AFL | Rust/C | Fuzzing | `references/engineering/testing/testing.md` |
| pytest / Hypothesis | Python | Tests/property | `references/engineering/testing/testing.md` |
| Vitest / Jest | JS/TS | Unit tests | `references/engineering/testing/testing.md` |
| Playwright / Cypress | Web | End-to-end | `references/engineering/testing/testing.md` |
| JUnit 5 / Testcontainers | JVM | Unit/integration | `references/engineering/testing/testing.md` |
| xUnit / NUnit | .NET | Unit tests | `references/engineering/testing/testing.md` |
| Pester | PowerShell | Unit/integration tests | `references/languages/powershell/powershell.md` |
| testthat | R | Unit tests | `references/languages/r/r.md` |
| Go testing / fuzz | Go | Tests/fuzzing | `references/engineering/testing/testing.md` |
| GoogleTest / Catch2 | C++ | Unit tests | `references/engineering/testing/testing.md` |
| k6 / wrk / hey | HTTP | Load testing | `references/engineering/performance/performance.md` |
| Criterion / JMH / BenchmarkDotNet | Rust/JVM/.NET | Microbenchmarks | `references/engineering/performance/performance.md` |

## Packaging and release

| Tool | Output | Page |
| --- | --- | --- |
| linuxdeploy / appimagetool | AppImage | `references/platforms/linux/packaging.md` |
| flatpak-builder | Flatpak | `references/platforms/linux/packaging.md` |
| snapcraft | Snap | `references/platforms/linux/packaging.md` |
| dpkg-deb / debhelper | deb | `references/platforms/linux/packaging.md` |
| rpmbuild / mock | RPM | `references/platforms/linux/packaging.md` |
| makepkg | Arch packages | `references/platforms/linux/packaging.md` |
| WiX Toolset | MSI | `references/platforms/windows/packaging-distribution.md` |
| Inno Setup / NSIS | Windows installers | `references/platforms/windows/packaging-distribution.md` |
| MSIX Packaging Tool | MSIX | `references/platforms/windows/packaging-distribution.md` |
| winget / Chocolatey / Scoop | Windows package channels | `references/platforms/windows/packaging-distribution.md` |
| signtool | Authenticode | `references/platforms/windows/packaging-distribution.md` |
| codesign / notarytool | macOS signing | `references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md` |
| jpackage | JVM app images | `references/languages/families/java-kotlin.md` |
| PyInstaller | Python executables | `references/languages/python/python.md` |
| pkg / nfpm | Cross-platform packages | `references/engineering/deployment/packaging-and-updates.md` |

## CI and infrastructure

| Tool | Use | Page |
| --- | --- | --- |
| GitHub Actions | CI/CD | `references/engineering/deployment/ci-cd-and-release.md` |
| GitLab CI | CI/CD | `references/engineering/deployment/ci-cd-and-release.md` |
| Jenkins | CI automation | `references/engineering/deployment/ci-cd-and-release.md` |
| Gitea/Forgejo Actions | Self-hosted CI | `references/engineering/deployment/ci-cd-and-release.md` |
| Docker / Podman | Containers | `references/platforms/wsl-containers/wsl-and-containers.md` |
| Terraform / OpenTofu | Infrastructure as code | `references/platforms/embedded-cloud/embedded-and-cloud.md` |
| Ansible | Configuration management | `references/platforms/embedded-cloud/embedded-and-cloud.md` |
| Kubernetes / Helm | Orchestration | `references/platforms/embedded-cloud/embedded-and-cloud.md` |

## Editors and developer tools

| Tool | Use | Page |
| --- | --- | --- |
| VS Code | Cross-language editor | `references/engineering/tooling/editors-and-toolchains.md` |
| Visual Studio | .NET/Windows development | `references/engineering/tooling/editors-and-toolchains.md` |
| JetBrains IDEs | JVM, Python, C++, Rust | `references/engineering/tooling/editors-and-toolchains.md` |
| Neovim / Vim | Terminal editing | `references/engineering/tooling/editors-and-toolchains.md` |
| Zed | Collaborative editor | `references/engineering/tooling/editors-and-toolchains.md` |
| Qt Creator | Qt/C++ | `references/engineering/tooling/editors-and-toolchains.md` |
| Kate | KDE editor | `references/engineering/tooling/editors-and-toolchains.md` |
| LSP / DAP | Language/debug protocols | `references/engineering/tooling/editors-and-toolchains.md` |
| rust-analyzer | Rust IDE support | `references/languages/rust/rust.md` |
| clangd | C/C++ IDE support | `references/engineering/tooling/editors-and-toolchains.md` |
| Git | Version control | `references/engineering/deployment/ci-cd-and-release.md` |
| ripgrep / fd | Code search | `references/engineering/method/repository-analysis.md` |
| hyperfine | CLI benchmarking | `references/engineering/performance/performance.md` |
