---
title: "Windows cross-builds, Wine checks and CI runners"
topic: "platforms/windows/windows-cross-build"
scope: "Cross-compiling PE artifacts from Linux, MinGW and Go examples, Wine as a compatibility layer, hosted Windows runners, automated checks and honest evidence labels"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://mstorsjo.github.io/llvm-mingw/
  - https://www.winehq.org/
  - https://doc.rust-lang.org/rustc/platform-support.html
  - https://go.dev/doc/install/source
  - https://docs.github.com/actions/using-github-hosted-runners/about-github-hosted-runners
related:
  - references/platforms/windows/windows-compatibility.md
  - references/platforms/cross-platform/build-and-test-matrix.md
  - references/platforms/windows/packaging-distribution.md
  - labs/cross-platform-compat/README.md
---

# Windows cross-builds, Wine checks and CI runners

A Linux-first Windows workflow has three distinct layers:

1. compile a PE artifact for a Windows target;
2. inspect and, where possible, exercise it under a compatibility layer;
3. run the same source on a real Windows runner.

Only the third layer is native Windows evidence. The first is a toolchain
claim, the second is a compatibility-layer claim. Conflating them is the most
common cross-platform reporting error.

This page shows how to build and check PE artifacts from Linux, how to use Wine
without overclaiming it, and how to write a Windows CI job that will produce
native evidence when it actually runs.

## Cross-compilation options

| Source | Linux-hosted route | Artifact | Caveats |
| --- | --- | --- | --- |
| C/C++ | MinGW-w64 (`x86_64-w64-mingw32-gcc`) | PE32+ | Runtime/ABI differs from MSVC; test dependencies |
| C/C++ | Clang + Windows SDK/sysroot | PE32+ | SDK availability and licensing; not installed here |
| Rust | `x86_64-pc-windows-gnu` + MinGW linker | PE32+ | Panic/unwind and runtime choices |
| Rust | `x86_64-pc-windows-msvc` | PE32+ | Linker/SDK usually on Windows |
| Go | `GOOS=windows GOARCH=amd64` | PE32+ | Pure Go easiest; CGO needs a C toolchain |
| .NET | `dotnet publish -r win-x64` | Managed PE/apphost | Native AOT/Windows-specific workloads need Windows |
| Electron/Tauri | Node/Rust cross-build plus Windows packaging | PE/NSIS/MSIX | Installer and signing usually need Windows |

For a portable core, start with a language that has a reproducible cross-build
and no C dependencies. The Phase 7 compatibility lab uses pure Go in a pinned
`golang:1.24-alpine` container. That proves a PE can be emitted and inspected;
it does not prove a Windows runtime.

## C and MinGW

A minimal cross-compile:

```bash
x86_64-w64-mingw32-gcc -std=c17 -O2 -Wall -Wextra -Werror \
  -DUNICODE -D_UNICODE -D_WIN32_WINNT=0x0A00 \
  -o app.exe src/app.c -luser32 -ladvapi32
file app.exe
x86_64-w64-mingw32-objdump -p app.exe | grep -E 'Subsystem|DLL Name'
```

Use `windres` for manifests and version resources. A GUI subsystem binary is
built with `-mwindows`; a console diagnostic tool with `-municode` or the
default console subsystem. The older `labs/windows-win32` project does this and
runs its selftest under Wine. It is still not a Windows run.

MinGW does not provide the MSVC C++ ABI. If a DLL or static library is built
with MSVC, do not link it into a MinGW binary unless the ABI boundary is
C-compatible and the runtime ownership rules are explicit.

## Rust

```bash
rustup target add x86_64-pc-windows-gnu
cargo build --target x86_64-pc-windows-gnu --release
file target/x86_64-pc-windows-gnu/release/app.exe
```

The GNU target needs a MinGW linker in `PATH`. The MSVC target needs
`link.exe` and the Windows SDK, which usually means a Windows runner. For GUI
frameworks, check that the framework's Windows backend and native dependencies
support the chosen target; a pure-Rust CLI is a much smaller claim than a Qt or
GTK app.

## Go

```bash
CGO_ENABLED=0 GOOS=windows GOARCH=amd64 \
  go build -trimpath -ldflags "-s -w" -o app.exe .
```

Pure Go produces a self-contained PE with no C runtime dependency. If CGO is
enabled, a Windows C toolchain and target libraries are required; cross-build
errors often come from host `pkg-config` or host libraries leaking into the
target.

Inspect provenance:

```bash
go version -m app.exe
```

The build settings should show `GOOS=windows` and `GOARCH=amd64`. `-trimpath`
removes build-directory paths; it does not make the build bit-for-bit
reproducible if timestamps or toolchain paths remain.

## Wine: useful, limited, and not Windows

Wine implements Windows APIs on top of Linux. It is excellent for:

- checking that a PE loads and imports resolve;
- exercising path and wide-character handling;
- testing a console selftest, registry access and some window/message paths;
- catching a missing DLL before a Windows runner is available.

It does not provide:

- a Windows kernel, SCM, ACL, Defender or Authenticode implementation;
- complete COM, MSI, WinRT or driver coverage;
- the same DLL search policy, registry hive or service session;
- a guarantee that a UI, DPI transition or installer works.

Run a probe and label the result:

```bash
export WINEPREFIX=/tmp/phase7-wine WINEDEBUG=-all
if [ ! -d "$WINEPREFIX/drive_c" ]; then wineboot --init; fi
wine build/compatprobe-windows-amd64.exe -selftest
```

Observed on the evidence host:

```text
selftest=ok platform=windows/amd64 paths=windows unicode=ok
case_sensitive=false executable_suffix=".exe"
```

The output says `platform=windows` because that is what the Go runtime reports
under Wine. The evidence record says `compatibilityLayerTested: true` and
`nativelyExecuted: false` for Windows. The binary's own label is not the
evidence label.

Wine prefixes are disposable but can contain user data and registry state. Keep
them outside the repository, pin the Wine version in the record, and remove
them when finished.

## Hosted Windows runners

A GitHub Actions job is a plan until it runs. A useful Windows job:

```yaml
windows:
  runs-on: windows-latest
  steps:
    - uses: actions/checkout@v4
    - uses: actions/setup-go@v5
      with:
        go-version: "1.24.x"
    - run: go test ./...
    - run: go build -trimpath -o compatprobe.exe .
    - run: .\compatprobe.exe -selftest
    - shell: pwsh
      run: .\scripts\check-windows.ps1 -Binary .\compatprobe.exe
```

Record:

- the exact runner image (`windows-2025`, `windows-latest`, etc.);
- the toolchain version printed by the job;
- the job URL and commit SHA;
- whether the job was a pull request, a scheduled run or a manual dispatch;
- what the job did not test (installer, service, signing, GUI).

`windows-latest` moves. A release gate should pin an explicit image or record
the resolved image from the run. Hosted runners are ephemeral and usually
unprivileged; they cannot validate a service installation or a machine-wide
installer without elevation and a disposable VM. Do not label a workflow
`self-hosted` unless that runner actually exists; the Phase 7 workflow uses
GitHub-hosted labels and records `hostedTested: false` until one runs.

## Automated compatibility checks

A useful check set:

| Check | Tool | Evidence class |
| --- | --- | --- |
| PE format and machine | `file`, `llvm-objdump -p` | static |
| Subsystem GUI/console | `llvm-objdump -p` | static |
| Imported DLLs | `llvm-objdump -p` | static |
| Go build target | `go version -m` | static/provenance |
| Manifest XML | XML parser | static |
| PowerShell syntax | PowerShell parser | static |
| Wine selftest | Wine | compatibility layer |
| Windows selftest | Windows runner | hosted/native |
| MSI/NSIS install | Windows VM | native integration |
| Authenticode | `signtool verify` | native/signing |

The Phase 7 lab automates the first six and the Wine run. It leaves the Windows
native run, installer, service and signing unexecuted.

## CI matrix design

A Linux-first repository can have:

```yaml
jobs:
  linux:
    runs-on: ubuntu-latest
  windows:
    runs-on: windows-latest
  macos-arm64:
    runs-on: macos-15
  macos-intel:
    runs-on: macos-15-intel
```

Run unit tests on every host, build the native artifact, and run a smoke test.
Keep platform-specific integration tests (services, installers, signing) in
separate jobs with clear names. Do not let a Windows job "pass" by skipping all
Windows-specific tests because a dependency is missing; report the skip.

Cache carefully. A cache keyed only by OS can mix toolchains or stale source.
Use the lockfile and compiler version in the key. Caches are an optimization,
not evidence.

## Workflow

1. Choose the toolchain by artifact requirement: MinGW-w64 for C/C++, Rust's
   GNU or MSVC targets, Go for a pure-Go PE; record what the cross-toolchain
   cannot reproduce.
2. Build the PE and inspect `file`, PE headers, imports and architecture; keep
   the build log and artifact hash.
3. Run the PE under Wine only as a compatibility-layer smoke test, and record
   the Wine version and the limitations of its filesystem, registry and SCM
   emulation.
4. Author a `windows-latest` CI job that builds with the intended toolchain and
   runs native checks; validate the YAML without calling it hosted evidence.
5. Add automated PE, import, path and service-configuration checks to the Linux
   pipeline so a broken cross-build fails before CI.
6. Record hosted-tested as zero until the Windows runner actually executes, and
   never describe Wine as Windows.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `x86_64-w64-mingw32-gcc: command not found` | MinGW not installed | Install the distro package or use a pinned container |
| `undefined reference to __imp_...` | Missing import library or wrong ABI | Add the correct `-l` library; use compatible toolchain |
| PE has GUI subsystem but no output | `-mwindows` or missing console | Use console subsystem for diagnostics; log to a file |
| Wine runs, Windows fails | Missing API/runtime/SCM/ACL behavior | Run on a Windows runner/VM; inspect event log |
| Windows job passes but no artifacts | Build output path or shell syntax | Print `Get-Location`, list files, use explicit paths |
| `macos-latest` is the wrong architecture | Runner label drift | Use explicit labels and record `uname -m` |
| CI caches a broken compiler | Broad cache key | Include toolchain version and lockfile hash |
| Cross-build picks host libraries | No sysroot/target flags | Use a target sysroot/toolchain file; inspect `NEEDED`/imports |

## Validation

```bash
cd labs/cross-platform-compat
make windows
file build/compatprobe-windows-amd64.exe
llvm-objdump -p build/compatprobe-windows-amd64.exe | grep -E 'Subsystem|DLL Name'
docker run --rm -v "$PWD":/src -w /src golang:1.24-alpine \
  go version -m build/compatprobe-windows-amd64.exe
WINEPREFIX=/tmp/phase7-wine WINEDEBUG=-all \
  wine build/compatprobe-windows-amd64.exe -selftest
./scripts/check-powershell.sh
```

The expected result is a PE32+ console, `GOOS=windows`, a Wine selftest and a
parsed PowerShell script. The workflow is configuration, not a hosted run.

## Sources and related pages

- LLVM-MinGW: https://mstorsjo.github.io/llvm-mingw/
- Wine: https://www.winehq.org/
- Rust platform support: https://doc.rust-lang.org/rustc/platform-support.html
- Go source installation/cross compilation: https://go.dev/doc/install/source
- GitHub-hosted runners: https://docs.github.com/actions/using-github-hosted-runners/about-github-hosted-runners
- `references/platforms/windows/windows-compatibility.md`
- `references/platforms/cross-platform/build-and-test-matrix.md`
- `labs/cross-platform-compat/README.md`
