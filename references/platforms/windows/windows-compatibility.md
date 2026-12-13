---
title: "Windows compatibility engineering from Linux"
topic: "platforms/windows/windows-compatibility"
scope: "Win32/Win64 concepts, MSVC and MinGW toolchains, PE binaries, paths and filesystems, services, DLL loading, PowerShell and automated checks without claiming native Windows execution"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://learn.microsoft.com/windows/win32/
  - https://learn.microsoft.com/windows/win32/dlls/dynamic-link-library-search-order
  - https://learn.microsoft.com/windows/win32/services/service-control-manager
  - https://learn.microsoft.com/powershell/
  - https://learn.microsoft.com/cpp/build/
related:
  - references/platforms/windows/application-frameworks.md
  - references/platforms/windows/packaging-distribution.md
  - references/platforms/windows/windows-cross-build.md
  - references/platforms/linux/linux-first-index.md
  - labs/cross-platform-compat/README.md
---

# Windows compatibility engineering from Linux

Windows is not "Linux with backslashes". It has a different executable format,
loader, path grammar, filesystem policy, service manager, registry, scripting
environment and signing chain. A Linux developer can design and cross-build for
Windows, but native Windows evidence requires a Windows kernel or a hosted
Windows runner. Wine is a compatibility layer and must be labelled as such.

This page covers the knowledge needed to build and review a Windows port from
Linux. The command-level cross-build and CI strategy is in
[windows-cross-build.md](windows-cross-build.md).

## The API families

| Term | Meaning | Important consequence |
| --- | --- | --- |
| Win32 | The classic C API surface, also used by 64-bit apps | "Win32" does not mean 32-bit |
| Win64 | 64-bit Windows APIs and ABI | LLP64 model: pointers are 64-bit, but `long` remains 32-bit on x64 |
| Win32s | Obsolete 16/32-bit subsystem | Do not use the term for modern Windows |
| UWP/WinRT | Sandboxed application platform | Different lifecycle, permissions and packaging |
| .NET | Managed runtime and BCL | Cross-platform APIs differ from Windows-specific ones |
| WSL | Linux subsystem, not native Windows | WSL tests Linux behaviour with Windows interop |

The Windows API is wide but not arbitrary. Most desktop applications need a
small set: files, processes, threads, synchronization, registry, services,
COM, networking and UI. Learn the error model (`GetLastError`, `HRESULT`,
`NTSTATUS`), the handle model (kernel handles are not file descriptors) and the
UTF-16 wide-character convention.

## Win32 versus Win64

- **Calling convention**: x64 has one primary calling convention; x86 has
  `__stdcall`, `__cdecl`, `__fastcall`. A mismatched callback declaration can
  corrupt the stack on x86 and is hidden on x64.
- **Pointer size**: `sizeof(void*)` and `sizeof(long)` differ between LLP64
  Windows and LP64 Linux. Use `SIZE_T`, `DWORD_PTR`, `ULONG_PTR` or fixed-width
  types at ABI boundaries.
- **Structure packing**: `#pragma pack` and alignment differ across toolchains.
  Do not exchange raw structs between MSVC and MinGW without a documented ABI.
- **Registry views**: 32-bit and 64-bit processes see different `HKLM\Software`
  views unless `KEY_WOW64_64KEY`/`KEY_WOW64_32KEY` is used deliberately.
- **File system redirection**: `SysWOW64` and `System32` are redirected for
  32-bit processes.

Win64 is not a separate API; it is the 64-bit build of the same Win32 surface
with different pointer and ABI rules.

## Toolchains

| Toolchain | Output | Strengths | Limits from Linux |
| --- | --- | --- | --- |
| MSVC (Visual Studio Build Tools) | PE/COFF, MSVC runtime | Canonical Windows ABI, debugger, SDK | Runs natively on Windows/Windows runner; not a Linux-native toolchain |
| MinGW-w64 | PE/COFF, usually GNU runtime | Cross-compiles on Linux, open toolchain | ABI/runtime differences from MSVC; test dependencies and exceptions |
| Clang/LLVM + Windows SDK | PE/COFF | Modern diagnostics, cross targets | Windows SDK licensing/availability; not installed here |
| Rust GNU target | PE/COFF | `x86_64-pc-windows-gnu` cross build | Needs MinGW linker; runtime/panic strategy matters |
| Rust MSVC target | PE/COFF | Canonical MSVC ABI | Linker/SDK usually on Windows |
| Go | PE/COFF | Pure-Go cross build, no C toolchain | CGO/Windows-specific APIs need more setup |
| .NET SDK | Managed PE + apphost | Cross-publish for win-x64 | Native AOT and Windows-specific workloads need Windows |

On the Phase 7 host, MinGW-w64 and Wine were available; MSVC was not. The
compatibility lab uses Go for a dependency-free cross-build, and the older
Win32 lab uses MinGW. Neither is an MSVC build.

### Runtime libraries

MSVC has `/MD` (dynamic CRT), `/MT` (static CRT), debug variants and the
Universal CRT. Mixing runtimes across DLL boundaries can cause heap corruption
when memory is allocated in one runtime and freed in another. Define the
ownership rule for every allocation crossing a DLL boundary.

MinGW may use msvcrt, UCRT or a bundled runtime depending on the distribution.
Do not assume a binary built with one MinGW flavour runs with another's runtime.

## PE binaries

A Windows executable is PE/COFF, usually PE32+ for 64-bit:

```bash
file app.exe
llvm-objdump -p app.exe | grep -E 'Subsystem|DLL Name|ImageBase|MajorSubsystemVersion'
objdump -p app.exe | grep -i 'Subsystem'
```

Key fields:

- **Subsystem**: GUI (`2`) versus console (`3`). A GUI app launched from a
  console does not automatically attach to it.
- **Machine**: x86, x64, ARM64.
- **Imports**: DLLs and functions resolved by the loader.
- **Manifest**: requested execution level, DPI awareness, common controls,
  supported OS versions.
- **Resources**: icon, version info, strings.
- **Signature**: Authenticode, separate from the PE checksum.

The Phase 7 compatibility artifact is PE32+ console, x86-64, imports
`kernel32.dll`, and runs under Wine. That is useful shape evidence. It does not
prove a Windows loader, SCM or ACL path.

## Paths and filesystem semantics

Windows paths are not POSIX paths with a different separator:

- drive letters (`C:\`), UNC paths (`\\server\share`), extended-length paths
  (`\\?\C:\...`) and device paths (`\\.\COM1`);
- case-insensitive by default, but case-preserving; a case-sensitive directory
  can be enabled per-directory on newer Windows;
- backslash separator; forward slash is often accepted by APIs but not by every
  program;
- reserved names (`CON`, `NUL`, `AUX`, `COM1`) and trailing dots/spaces have
  special rules;
- `MAX_PATH` (260) is a legacy limit; long paths need manifest/policy and
  `\\?\` prefixes;
- ACLs, not POSIX mode bits, decide access; `chmod` is an emulation in some
  runtimes;
- sharing modes matter: a file opened without `FILE_SHARE_READ` blocks another
  opener;
- newline conventions differ; do not assume `\n` in text files;
- file locking and rename-over-existing differ from POSIX.

Use `std::filesystem`, Go's `filepath`, Python's `pathlib` or a platform
abstraction, and still test the Windows-specific edge cases. Do not concatenate
paths with `/` and hope.

## Services

A Windows service is managed by the Service Control Manager (SCM). An installer
or administrator registers it with `CreateServiceW` and starts it with
`StartServiceW`; the service process calls `StartServiceCtrlDispatcherW`,
registers a `SERVICE_STATUS_HANDLE` and reports `SERVICE_RUNNING`,
`SERVICE_STOP_PENDING` and `SERVICE_STOPPED`. The SCM starts the process; the
process does not own the service lifecycle in the Unix daemon sense.

Key concepts:

| Concept | Meaning |
| --- | --- |
| Service name | Stable SCM identifier, not the display name |
| Start type | Boot, system, automatic, automatic delayed, manual, disabled |
| Recovery | Restart/reboot actions after failures |
| Dependencies | Services that must start first |
| Account | LocalSystem, LocalService, NetworkService or a virtual/service account |
| Session 0 | Services run in session 0, isolated from the interactive desktop |
| Event log | Primary diagnostic channel |
| `sc.exe` | Query, configure, start and stop services |

A service must not show UI in session 0. If it needs per-user UI, use a separate
interactive process and IPC. Do not install a service just to run a background
task at login; a scheduled task or startup app may be the right tool.

The compatibility lab includes a WinSW XML wrapper (a service host around a
normal executable), but the service was not installed. XML validation is not
service evidence.

## DLL dependencies

The Windows loader searches for DLLs using a documented order that includes the
application directory, system directories, the current directory (subject to
settings) and `PATH`. This is a security boundary: a malicious DLL next to an
application or in a writable current directory can be loaded.

Mitigations:

- call `SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_SYSTEM32 |
  LOAD_LIBRARY_SEARCH_APPLICATION_DIR)` early;
- use `LoadLibraryExW` with explicit search flags;
- do not call `SetDllDirectory` with a user-writable path;
- sign binaries and use installer-controlled directories;
- inspect imports with `llvm-objdump -p` or a dependency walker;
- ship the correct Visual C++ runtime or use a static CRT deliberately.

DLL hell is not only a version problem; it is a search-order and architecture
problem. A 64-bit process cannot load a 32-bit DLL, and a mixed runtime can
corrupt the heap.

## Registry and COM

The registry is a hierarchical configuration database with per-user (`HKCU`)
and machine (`HKLM`) hives. Use it for small settings and integration, not as a
general database. Respect 32/64-bit views and do not require elevation for
per-user settings.

COM adds reference counting, apartments, threading models and registration.
A Linux-first project should use COM only when a Windows API or shell
integration requires it. Test apartment initialization and lifetime on Windows;
Wine's COM coverage is incomplete.

## PowerShell

PowerShell is the automation shell, not `cmd.exe` with different syntax. Use it
for Windows-specific checks:

```powershell
$ErrorActionPreference = "Stop"
$file = Get-Item -LiteralPath $Binary
$output = & $Binary -selftest
if ($LASTEXITCODE -ne 0) { throw "selftest failed" }
if ($output -notmatch '^selftest=ok platform=windows/') { throw "unexpected output" }
```

Rules:

- quote paths with `-LiteralPath` where available;
- check `$LASTEXITCODE` after native commands; `$?` is not enough;
- use `$ErrorActionPreference = 'Stop'` for fail-fast;
- distinguish Windows PowerShell 5.1 from PowerShell 7;
- do not parse human-readable output when a structured exit code or JSON exists;
- run the script on Windows; parsing it on Linux only validates syntax.

The Phase 7 lab parses its PowerShell script with PowerShell 7 on Linux, but
does not execute it against Windows. That is static validation.

## Workflow

1. State the target: x86 or x64, minimum Windows version, UI framework and
   whether MSVC or MinGW is the supported toolchain.
2. Keep Windows calls behind a narrow adapter; use UTF-16 wide APIs and
   `SIZE_T`/`DWORD_PTR` at ABI boundaries, never `long` as a pointer-sized type.
3. Test path behavior explicitly: separators, drive letters, case-insensitive
   lookup, reserved names, long paths, ACLs and per-user versus machine data.
4. Inspect the PE header, imports and subsystem; record DLL dependencies and
   whether they are system, redistributable or application-local.
5. Validate service XML, PowerShell scripts and installer configuration
   statically, then run them on Windows or a hosted runner.
6. Treat Wine as a compatibility layer only; label native Windows, MSVC and SCM
   behavior as unexecuted until a Windows kernel actually runs the code.

## Failure modes

| Symptom | Cause | Check |
| --- | --- | --- |
| App works in Wine, fails on Windows | Wine covers a subset of APIs/COM/SCM | Run on a Windows runner; inspect event log |
| `The application was unable to start correctly (0xc000007b)` | Wrong architecture or missing/invalid DLL | `file`, `llvm-objdump -p`, dependency inspection |
| DLL not found despite being in the folder | Search order or architecture mismatch | Use explicit loader flags; inspect imports |
| Service starts then stops | SCM protocol not implemented or error not reported | Event log; `sc query`; service status handle |
| Path works on Linux, fails on Windows | Separator, drive, reserved name or long path | Use platform path APIs; add Windows path tests |
| Registry write fails | Wrong hive/view or no permission | Check `HKCU` vs `HKLM`, WOW64 flags |
| PowerShell exits 0 on failure | `$LASTEXITCODE` ignored | Assert exit code explicitly |
| GUI app has no console output | Subsystem is Windows GUI | Use a log file or console subsystem for diagnostics |

## Validation

```bash
cd labs/cross-platform-compat
file build/compatprobe-windows-amd64.exe
llvm-objdump -p build/compatprobe-windows-amd64.exe | grep -E 'Subsystem|DLL Name'
WINEPREFIX=/tmp/phase7-wine WINEDEBUG=-all \
  wine build/compatprobe-windows-amd64.exe -selftest
python3 tests/verify_artifacts.py
```

Expected: PE32+ console x86-64, kernel32 import, and a Wine selftest reporting
`platform=windows/amd64 ... executable_suffix=".exe"`. The last line is a
compatibility-layer run. It is not a native Windows run and does not validate
MSVC, SCM, ACLs, Defender, Authenticode or a hosted runner.

## Sources and related pages

- Win32 API: https://learn.microsoft.com/windows/win32/
- DLL search order: https://learn.microsoft.com/windows/win32/dlls/dynamic-link-library-search-order
- Service Control Manager: https://learn.microsoft.com/windows/win32/services/service-control-manager
- PowerShell: https://learn.microsoft.com/powershell/
- MSVC build: https://learn.microsoft.com/cpp/build/
- `references/platforms/windows/application-frameworks.md`
- `references/platforms/windows/packaging-distribution.md`
- `references/platforms/windows/windows-cross-build.md`
