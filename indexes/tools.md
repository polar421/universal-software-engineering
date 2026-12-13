---
title: "Tool index: build, debug, test, profile and ship"
topic: "indexes/tools"
scope: "Lookup from a development tool to the corpus page that explains its use"
status: verified
last_verified: 2026-12-04
confidence: high
sources: []
related:
  - references/tooling/build-systems.md
  - references/quality/debugging.md
---

# Tool index

## Build and dependency

| Tool | Use | Page |
| --- | --- | --- |
| Cargo | Rust build, tests, dependencies | `references/tooling/build-systems.md` |
| rustup | Rust toolchains and targets | `references/languages/rust.md` |
| CMake | C/C++ build generation | `references/tooling/build-systems.md` |
| Meson | C/C++ build definition | `references/tooling/build-systems.md` |
| Ninja | Fast build executor | `references/tooling/build-systems.md` |
| Make | Generic build automation | `references/tooling/build-systems.md` |
| Bazel | Hermetic multi-language builds | `references/tooling/build-systems.md` |
| Gradle | JVM/Android builds | `references/tooling/build-systems.md` |
| Maven | JVM builds | `references/tooling/build-systems.md` |
| MSBuild / dotnet CLI | .NET builds | `references/tooling/build-systems.md` |
| SCons | Python-based builds | `references/tooling/build-systems.md` |
| Just / Task | Command runners | `references/tooling/build-systems.md` |
| Nix / flakes | Reproducible environments | `references/tooling/build-systems.md` |
| ccache / sccache | Compiler caching | `references/tooling/build-systems.md` |
| vcpkg / Conan | C++ package managers | `references/tooling/build-systems.md` |
| pkg-config | Native library discovery | `references/tooling/compilers-and-linking.md` |
| pnpm / npm / yarn / Bun | JS package managers | `references/languages/javascript-typescript.md` |
| uv / pip / poetry | Python environments | `references/languages/python.md` |
| Go modules | Go dependencies | `references/languages/go.md` |
| NuGet | .NET packages | `references/languages/csharp-dotnet.md` |

## Compilers and linkers

| Tool | Use | Page |
| --- | --- | --- |
| gcc / g++ | C/C++ compilation | `references/tooling/compilers-and-linking.md` |
| clang / clang++ | C/C++/Objective-C | `references/tooling/compilers-and-linking.md` |
| MSVC (cl.exe) | Windows C/C++ | `references/tooling/compilers-and-linking.md` |
| lld / ld.gold / mold | Fast linkers | `references/tooling/compilers-and-linking.md` |
| MinGW-w64 | Windows GNU toolchain | `references/cross-platform/build-and-test-matrix.md` |
| zig cc | Cross-compiling C/C++ | `references/languages/systems-niche.md` |
| LLVM tools (llvm-objdump, llvm-readelf) | Binary inspection | `references/tooling/compilers-and-linking.md` |
| pkgconf | Library flags | `references/tooling/compilers-and-linking.md` |

## Debugging

| Tool | Platform | Use | Page |
| --- | --- | --- | --- |
| GDB | Linux | Native debugging, cores | `references/quality/debugging.md` |
| LLDB | Linux/macOS | Native debugging | `references/quality/debugging.md` |
| WinDbg | Windows | Kernel/user dumps | `references/quality/debugging.md` |
| Visual Studio debugger | Windows | .NET/native | `references/quality/debugging.md` |
| ProcDump | Windows | Crash/hang dumps | `references/quality/debugging.md` |
| strace / ltrace | Linux | Syscall/library tracing | `references/quality/debugging.md` |
| perf | Linux | CPU profiling | `references/quality/performance.md` |
| bpftrace / eBPF | Linux | Dynamic tracing | `references/quality/debugging.md` |
| Valgrind | Linux | Memory/leaks/races | `references/quality/debugging.md` |
| AddressSanitizer | cross | Memory errors | `references/quality/debugging.md` |
| ThreadSanitizer | cross | Data races | `references/quality/debugging.md` |
| Miri | Rust | Undefined behaviour in unsafe | `references/languages/rust-async-and-ffi.md` |
| RenderDoc | cross | Graphics frames | `references/games/graphics-apis.md` |
| Tracy | cross | Frame profiler | `references/quality/performance.md` |
| PerfView / WPA | Windows | ETW analysis | `references/quality/performance.md` |
| JFR / async-profiler | JVM | CPU/alloc/latency | `references/languages/java-kotlin.md` |
| py-spy | Python | Sampling profiler | `references/languages/python.md` |
| pprof | Go | CPU/heap/goroutine | `references/languages/go.md` |

## Testing

| Tool | Ecosystem | Use | Page |
| --- | --- | --- | --- |
| cargo test / nextest | Rust | Unit/integration | `references/quality/testing.md` |
| proptest / quickcheck | Rust | Property testing | `references/quality/testing.md` |
| cargo-fuzz / AFL | Rust/C | Fuzzing | `references/quality/testing.md` |
| pytest / Hypothesis | Python | Tests/property | `references/quality/testing.md` |
| Vitest / Jest | JS/TS | Unit tests | `references/quality/testing.md` |
| Playwright / Cypress | Web | End-to-end | `references/quality/testing.md` |
| JUnit 5 / Testcontainers | JVM | Unit/integration | `references/quality/testing.md` |
| xUnit / NUnit | .NET | Unit tests | `references/quality/testing.md` |
| Go testing / fuzz | Go | Tests/fuzzing | `references/quality/testing.md` |
| GoogleTest / Catch2 | C++ | Unit tests | `references/quality/testing.md` |
| k6 / wrk / hey | HTTP | Load testing | `references/quality/performance.md` |
| Criterion / JMH / BenchmarkDotNet | Rust/JVM/.NET | Microbenchmarks | `references/quality/performance.md` |

## Packaging and release

| Tool | Output | Page |
| --- | --- | --- |
| linuxdeploy / appimagetool | AppImage | `references/linux/packaging.md` |
| flatpak-builder | Flatpak | `references/linux/packaging.md` |
| snapcraft | Snap | `references/linux/packaging.md` |
| dpkg-deb / debhelper | deb | `references/linux/packaging.md` |
| rpmbuild / mock | RPM | `references/linux/packaging.md` |
| makepkg | Arch packages | `references/linux/packaging.md` |
| WiX Toolset | MSI | `references/windows/packaging-distribution.md` |
| Inno Setup / NSIS | Windows installers | `references/windows/packaging-distribution.md` |
| MSIX Packaging Tool | MSIX | `references/windows/packaging-distribution.md` |
| winget / Chocolatey / Scoop | Windows package channels | `references/windows/packaging-distribution.md` |
| signtool | Authenticode | `references/windows/packaging-distribution.md` |
| codesign / notarytool | macOS signing | `references/operating-systems/macos-bsd-chromeos.md` |
| jpackage | JVM app images | `references/languages/java-kotlin.md` |
| PyInstaller | Python executables | `references/languages/python.md` |
| pkg / nfpm | Cross-platform packages | `references/delivery/packaging-and-updates.md` |

## CI and infrastructure

| Tool | Use | Page |
| --- | --- | --- |
| GitHub Actions | CI/CD | `references/delivery/ci-cd-and-release.md` |
| GitLab CI | CI/CD | `references/delivery/ci-cd-and-release.md` |
| Jenkins | CI automation | `references/delivery/ci-cd-and-release.md` |
| Gitea/Forgejo Actions | Self-hosted CI | `references/delivery/ci-cd-and-release.md` |
| Docker / Podman | Containers | `references/operating-systems/wsl-and-containers.md` |
| Terraform / OpenTofu | Infrastructure as code | `references/operating-systems/embedded-and-cloud.md` |
| Ansible | Configuration management | `references/operating-systems/embedded-and-cloud.md` |
| Kubernetes / Helm | Orchestration | `references/operating-systems/embedded-and-cloud.md` |

## Editors and developer tools

| Tool | Use | Page |
| --- | --- | --- |
| VS Code | Cross-language editor | `references/tooling/editors-and-toolchains.md` |
| Visual Studio | .NET/Windows development | `references/tooling/editors-and-toolchains.md` |
| JetBrains IDEs | JVM, Python, C++, Rust | `references/tooling/editors-and-toolchains.md` |
| Neovim / Vim | Terminal editing | `references/tooling/editors-and-toolchains.md` |
| Zed | Collaborative editor | `references/tooling/editors-and-toolchains.md` |
| Qt Creator | Qt/C++ | `references/tooling/editors-and-toolchains.md` |
| Kate | KDE editor | `references/tooling/editors-and-toolchains.md` |
| LSP / DAP | Language/debug protocols | `references/tooling/editors-and-toolchains.md` |
| rust-analyzer | Rust IDE support | `references/languages/rust.md` |
| clangd | C/C++ IDE support | `references/tooling/editors-and-toolchains.md` |
| Git | Version control | `references/delivery/ci-cd-and-release.md` |
| ripgrep / fd | Code search | `references/method/repository-analysis.md` |
| hyperfine | CLI benchmarking | `references/quality/performance.md` |
