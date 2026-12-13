---
title: "Windows system model for developers"
topic: "platforms/windows/windows"
scope: "How Windows actually works under an application: Win32 objects, registry, services, DLLs, COM, permissions, and the shell/CLI surface"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://learn.microsoft.com/en-us/windows/win32/
  - https://learn.microsoft.com/en-us/windows/win32/services/services
  - https://learn.microsoft.com/en-us/windows/win32/dlls/dynamic-link-library-search-order
  - https://learn.microsoft.com/en-us/windows/win32/com/component-object-model--com--portal
  - https://learn.microsoft.com/en-us/powershell/
related:
  - references/platforms/windows/application-frameworks.md
  - references/platforms/windows/packaging-distribution.md
  - references/platforms/wsl-containers/wsl-and-containers.md
---

# Windows system model for developers

Windows is not POSIX with different path separators. It has a kernel object
model, a registry instead of scattered configuration files, a service control
manager instead of init, a component registration database instead of shared
object conventions, and a security model built on tokens and integrity levels.
Code that ignores those differences usually compiles and then fails in ways that
look unrelated to the cause.

Use this page when porting software to Windows, writing a service, debugging
DLL load failures, deciding where to store configuration, or explaining why an
app behaves differently from its Linux build. For UI framework choice see
`windows/application-frameworks.md`; for installers and Store packaging see
`windows/packaging-distribution.md`.

## Contents

- [The model](#the-model)
- [Win32 API and the message loop](#win32-api-and-the-message-loop)
- [The registry](#the-registry)
- [Services](#services)
- [DLLs and loading](#dlls-and-loading)
- [COM and WinRT](#com-and-winrt)
- [Security and permissions](#security-and-permissions)
- [Filesystem conventions](#filesystem-conventions)
- [Shell, PowerShell and the CLI](#shell-powershell-and-the-cli)
- [Graphics, audio and input](#graphics-audio-and-input)
- [Windows Server differences](#windows-server-differences)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources and further reading](#sources-and-further-reading)

## The model

Windows separates user mode from kernel mode. An application calls into
`kernel32.dll`, `user32.dll`, `advapi32.dll` and friends, which forward to
`ntdll.dll` and then cross into the kernel through a system call stub. The kernel
contains the executive (object, memory, process, I/O, cache, PnP, power
managers), the security reference monitor, the graphics subsystem, and device
drivers.

| Concept | Linux analogue | Consequence for developers |
| --- | --- | --- |
| Handle to a kernel object | File descriptor, but typed | `HANDLE` is not interchangeable with an fd; close with `CloseHandle`, not `close` |
| Security token | Credentials + capabilities | A process carries user SID, groups, privileges and integrity level |
| Registry | Many config files plus databases | Reads/writes are API calls with a 32/64 view and ACLs |
| Service Control Manager | systemd/init | Services run in session 0, cannot show UI on the user desktop |
| COM registration | D-Bus activation, shared libraries | Class IDs resolved from the registry, not from a socket |
| DLL | `.so` | Name resolution follows a documented search order, not `LD_LIBRARY_PATH` |
| Named object | POSIX name | `CreateMutexW(NULL, FALSE, L"Global\\Name")` shares across sessions |
| Job object | cgroup | Groups processes for limits and kill-on-close |

Two consequences dominate porting work:

1. **Everything is UTF-16 at the API boundary.** The `W` functions take
   `wchar_t`; the `A` functions convert through the active code page. Call the
   `W` variants and convert at the edges. Do not assume the ANSI code page is
   UTF-8: it is a legacy locale code page unless the machine opted into the
   UTF-8 system setting.
2. **Paths, newlines and locking differ.** `\` is a separator, `C:` is a drive,
   `\\.\` and `\\?\` prefixes change parsing, files can be locked against
   deletion, and path length is constrained unless long-path support is enabled.

## Win32 API and the message loop

A classic desktop window is a class registration plus a message loop. The window
procedure runs on the thread that created the window; this *thread affinity* is
why UI work cannot be moved to a worker thread at will.

```c
#include <windows.h>

static LRESULT CALLBACK WndProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
    case WM_DESTROY:
        PostQuitMessage(0);
        return 0;
    default:
        return DefWindowProcW(hwnd, msg, wp, lp);
    }
}

int WINAPI wWinMain(HINSTANCE inst, HINSTANCE prev, PWSTR cmd, int show) {
    const wchar_t CLASS[] = L"MainWindow";
    WNDCLASSEXW wc = { .cbSize = sizeof wc, .lpfnWndProc = WndProc,
                       .hInstance = inst, .lpszClassName = CLASS };
    RegisterClassExW(&wc);
    HWND hwnd = CreateWindowExW(0, CLASS, L"App", WS_OVERLAPPEDWINDOW,
                                CW_USEDEFAULT, CW_USEDEFAULT, 900, 600,
                                NULL, NULL, inst, NULL);
    ShowWindow(hwnd, show);
    MSG msg;
    while (GetMessageW(&msg, NULL, 0, 0) > 0) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
    return (int)msg.wParam;
}
```

Key behaviours:

- `GetMessageW` blocks and returns 0 on `WM_QUIT`, -1 on error. Loop while
  `> 0`, not `!= 0`, or an error becomes a busy loop.
- `PostMessage` queues and returns; `SendMessage` calls the window procedure
  synchronously and can deadlock if two threads send to each other.
- `WM_*` messages carry meaning in `wParam`/`lParam` that depends on the message.
  Never assume they are pointers or integers without checking the documentation.
- `WM_DPICHANGED` must be handled for per-monitor DPI awareness, or windows
  become blurry or wrongly sized when dragged between monitors.
- A process can be console (`main`) or GUI (`WinMain`) subsystem. A GUI binary
  launched from a terminal does not inherit stdio in the way a console binary
  does.

Use `RegisterClassExW` + `CreateWindowExW` for new native code, or a framework
that wraps them. Raw Win32 is appropriate for shell extensions, small utilities,
installers, and code that must avoid a runtime dependency.

## The registry

The registry is a hierarchical database of keys and typed values. Applications
read and write it through `RegOpenKeyEx`/`RegQueryValueEx` or the .NET
`Microsoft.Win32.Registry` API.

| Root | Contents | Typical use |
| --- | --- | --- |
| `HKLM\SOFTWARE` | Machine-wide application settings | Installed components, service configuration |
| `HKLM\SYSTEM` | Driver and OS configuration | Do not write directly |
| `HKCU\SOFTWARE` | Per-user application settings | User preferences, per-user installs |
| `HKCR` | Merged view of `HKLM\SOFTWARE\Classes` and `HKCU\SOFTWARE\Classes` | File associations, COM classes |
| `HKU` | Loaded user hives | Rarely addressed directly |

Value types that matter: `REG_SZ` (string), `REG_EXPAND_SZ` (string with
`%VAR%` expansion), `REG_MULTI_SZ` (string list), `REG_DWORD` (32-bit),
`REG_QWORD` (64-bit), `REG_BINARY`. Writing the wrong type produces values that
look present but are ignored.

**WOW64 redirection.** A 32-bit process on 64-bit Windows sees
`HKLM\SOFTWARE\WOW6432Node` when it opens `HKLM\SOFTWARE`. Use
`KEY_WOW64_64KEY` or `KEY_WOW64_32KEY` explicitly when the view matters, or read
the wrong settings and conclude the install failed. The same redirection exists
for `%ProgramFiles%` (`Program Files (x86)`).

```powershell
# Read the OS build (works in Windows PowerShell 5.1 and PowerShell 7)
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' |
    Select-Object ProductName, DisplayVersion, CurrentBuild, UBR

# Read a value with the 32-bit view explicitly
reg query "HKLM\SOFTWARE\WOW6432Node\Example\App" /v InstallDir /reg:32

# Export a key before changing it
reg export "HKCU\Software\Example" "$env:TEMP\example-backup.reg" /y
```

Do not use the registry as a general-purpose store for large data, logs or
caches. It is loaded in memory, has no streaming API, and is a single point of
corruption. Use `%LOCALAPPDATA%` for machine-local state and `%APPDATA%` for
roaming state.

## Services

A Windows service is a process managed by the Service Control Manager (SCM).
Services run in session 0, isolated from the interactive desktop since Windows
Vista. A service that calls `MessageBox` will appear to hang; nobody can see the
dialog.

The lifecycle is `SERVICE_START_PENDING` → `SERVICE_RUNNING` →
`SERVICE_STOP_PENDING` → `SERVICE_STOPPED`, with `SERVICE_PAUSED` and
`SERVICE_CONTINUE_PENDING` if supported. The process must call
`StartServiceCtrlDispatcher`, register a `SERVICE_TABLE_ENTRY`, and report status
within the SCM timeout.

```powershell
sc.exe query ExampleAgent
sc.exe qc ExampleAgent
sc.exe create ExampleAgent binPath= "C:\Program Files\Example\agent.exe" start= auto obj= "NT AUTHORITY\LocalService"
sc.exe start ExampleAgent
sc.exe stop ExampleAgent
sc.exe delete ExampleAgent
```

The spaces after `sc.exe` `=` are required. `sc.exe` is the command-line front
end; `New-Service` and `Get-Service` are the PowerShell equivalents.

Accounts:

| Account | Use | Notes |
| --- | --- | --- |
| `LocalSystem` | Highest local privilege | Has network credentials as the machine; avoid for network-facing services |
| `LocalService` | Least privilege, network as anonymous | Default choice for local daemons |
| `NetworkService` | Network as the machine | Use when the service must authenticate to remote resources |
| Virtual accounts (`NT SERVICE\<name>`) | Per-service identity | Preferred for new services; grant file ACLs explicitly |
| User account | Access to user profile or network shares | Requires stored credentials; harder to operate |

Services should log to the Windows Event Log or a file, not stdout. Configure
recovery actions (`sc.exe failure`) so a crash does not leave the service down
until someone notices. For work that must run once or on a schedule, a scheduled
task is usually better than a service with a timer.

## DLLs and loading

A DLL is a PE image exporting functions and data. Implicit linking resolves
imports at load time through the import table; explicit linking uses
`LoadLibraryW`/`GetProcAddress`.

The standard search order for a DLL name without a path is:

1. The directory of the executable.
2. `%SystemRoot%\System32`.
3. The 16-bit system directory (legacy).
4. `%SystemRoot%`.
5. The current working directory.
6. Directories in `%PATH%`.

This order is why copying a DLL next to your executable works, and also why
"planting" a malicious DLL in the working directory can hijack a process that
loads by bare name. Prefer:

- `SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_SYSTEM32 |
  LOAD_LIBRARY_SEARCH_USER_DIRS)` plus `AddDllDirectory` for your own directory.
- Full paths with `LoadLibraryExW(path, NULL, LOAD_LIBRARY_SEARCH_APPLICATION_DIR)`.
- `LoadLibraryExW` flags such as `LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR` when a DLL
  has its own sibling dependencies.

Native dependencies also bring the Visual C++ runtime. Link the static runtime
(`/MT`) for self-contained tools, or ship the VC++ redistributable and declare
it in the installer. "Works on my machine" is frequently a missing
`vcruntime140.dll` or a different `ucrtbase.dll`.

Diagnose with:

```powershell
dumpbin /dependents .\app.exe
where.exe foo.dll
Get-ChildItem -Path . -Filter *.dll | Select-Object Name, Length
```

`dumpbin` comes with Visual Studio Build Tools. `Dependencies.exe` and Process
Monitor are the modern replacements for the old Dependency Walker.

Side-by-side (SxS) assemblies and activation contexts solve "two versions of the
same DLL in one process". They are powerful and easy to misconfigure. Prefer
private DLLs next to the executable and distinct file names over global SxS
assemblies unless a framework requires otherwise.

## COM and WinRT

COM is a binary interface standard: `IUnknown` with `QueryInterface`,
`AddRef`, `Release`, vtables in a documented order, `HRESULT` return codes, and
registration under `HKCR\CLSID\{...}`. It underpins shell integration, Office
automation, DirectX, media foundation and much of Windows.

Rules that prevent most COM bugs:

- Initialise the apartment before using COM: `CoInitializeEx(NULL,
  COINIT_APARTMENTTHREADED)` for STA (UI threads), `COINIT_MULTITHREADED` for
  worker threads. Mismatched apartments produce `RPC_E_CHANGED_MODE`.
- Every successful `CoCreateInstance` and `QueryInterface` needs a matching
  `Release`. Reference leaks keep servers alive after your process exits.
- Never block an STA thread waiting for a COM call that needs the same
  apartment; that deadlocks. Use asynchronous patterns or a separate MTA thread.
- Check `HRESULT` with `SUCCEEDED`/`FAILED`; `0x80040154`
  (`REGDB_E_CLASSNOTREG`) means the class is not registered in the view the
  process sees, often a 32/64-bit mismatch.
- Registration writes belong in the installer, not in the application at
  startup. Per-user registration goes under `HKCU\Software\Classes`.

WinRT (Windows Runtime) is the modern component model used by WinUI, media and
device APIs. It is COM-based but projected into C++/WinRT, C#/WinRT and Rust
(`windows` crate). Use the projection rather than raw ABI calls.

## Security and permissions

Windows authorisation is token-based. A process token contains the user SID,
group SIDs, privileges and an integrity level. Access checks compare the token
against the object's security descriptor (DACL).

| Mechanism | What it controls | Developer consequence |
| --- | --- | --- |
| UAC | Elevation from standard to administrator | An app that writes `Program Files` or `HKLM` needs elevation |
| Integrity levels | Low/medium/high/system | A low-integrity process cannot write to medium-integrity locations |
| ACLs | Per-object read/write/execute | `icacls` shows and edits them |
| Privileges | Specific operations (backup, debug, shutdown) | Being administrator is not the same as holding a privilege |
| AppContainer | Sandbox with explicit capabilities | UWP/WinUI packaged apps and some services |
| Defender/ASR | Runtime malware and behaviour blocking | Unsigned, packed or script-heavy installers get blocked |

```powershell
icacls "C:\ProgramData\Example" /grant "NT AUTHORITY\LocalService:(OI)(CI)M"
icacls "C:\ProgramData\Example" /inheritance:r
Get-Acl "C:\ProgramData\Example" | Format-List
whoami /priv
whoami /groups
```

Store mutable machine-wide state in `%ProgramData%`, per-user state in
`%LOCALAPPDATA%` or `%APPDATA%`, and never write into `%ProgramFiles%` at
runtime. UAC file and registry virtualisation redirects legacy writes, which
makes them appear to succeed while landing somewhere else — a debugging trap,
not a compatibility strategy.

## Filesystem conventions

| Path | Meaning | Use |
| --- | --- | --- |
| `%ProgramFiles%` | 64-bit program files | Installed binaries, read-only at runtime |
| `%ProgramFiles(x86)%` | 32-bit program files | 32-bit installs on 64-bit Windows |
| `%ProgramData%` | Machine-wide mutable data | Caches, shared configuration, logs |
| `%LOCALAPPDATA%` | Per-user, machine-local | Caches, databases, large state |
| `%APPDATA%` | Per-user, roaming | Small settings that should follow the user |
| `%TEMP%` | Per-user temp | Scratch files; may be cleaned at any time |
| `%USERPROFILE%` | User profile root | Documents, Desktop, Downloads |

NTFS adds ACLs, alternate data streams, junctions, symbolic links, compression,
encryption and sparse files. Junctions (`mklink /J`) redirect a directory without
requiring privilege; symbolic links (`mklink /D`) require Developer Mode or
elevation by default. Do not assume a directory move is atomic or that a file can
be deleted while another process has it open: Windows locks are mandatory, not
advisory.

`MAX_PATH` is 260 characters for many legacy APIs. Long-path support requires
the `LongPathsEnabled` policy and a manifest opting in, and even then some APIs
still fail. Prefer the `\\?\` prefix for absolute paths near the limit, and test
with deep directory trees.

## Shell, PowerShell and the CLI

`cmd.exe` is the legacy command interpreter. PowerShell is the automation shell;
Windows PowerShell 5.1 ships with Windows, PowerShell 7+ is a separate install.
They are not interchangeable: 5.1 uses .NET Framework, 7 uses .NET, and module
compatibility is imperfect.

```powershell
$PSVersionTable.PSVersion
Get-ExecutionPolicy -List
Get-ChildItem Env: | Sort-Object Name
Get-Command python | Select-Object Source, Version
```

Execution policy is not a security boundary; it controls accidental script
execution, not what a process can do. Sign scripts for distribution and set
policy per scope rather than changing the machine-wide default.

Argument passing through `cmd` → PowerShell → native program is a quoting swamp.
Prefer arrays and `--%` only when necessary; avoid building command strings from
untrusted input. Use `Start-Process -ArgumentList` with an array, and
`& $exe $args` for direct invocation.

Windows Terminal is the modern host for cmd, PowerShell, WSL and SSH profiles.
It does not change the shell semantics underneath.

## Graphics, audio and input

- **Graphics.** Direct3D 11/12 and DXGI are the native 3D APIs. The Desktop
  Window Manager (DWM) composites every top-level window; there is no
  application-owned framebuffer for normal windows. DirectComposition and
  Windows.UI.Composition handle layered/animated content. WARP is the software
  rasteriser fallback. For 2D, Direct2D; for text, DirectWrite.
- **Audio.** WASAPI is the native audio API, in shared mode (mixer resamples) or
  exclusive mode (application owns the device format). Sample-rate and channel
  mismatches are a common source of "no sound" or crackling. Media Foundation
  handles decoding and capture.
- **Input.** Raw Input (`WM_INPUT`) for keyboards, mice and HID; XInput for
  Xbox-compatible gamepads; Windows.Gaming.Input for modern controllers. Do not
  poll `GetAsyncKeyState` for global hotkeys; register a hotkey or use Raw Input.
- **DPI.** Declare per-monitor v2 awareness in the manifest and handle
  `WM_DPICHANGED`. Otherwise Windows bitmap-stretches the window and text blurs.
- **Dark mode.** `AppsUseLightTheme` under
  `HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize` is the
  user preference; frameworks expose it differently. Honour high-contrast mode
  as well, and never hard-code colours without a contrast check.

## Windows Server differences

Windows Server shares the kernel and Win32 surface but differs operationally:
Server Core has no desktop shell or Store, Remote Desktop Services changes
session behaviour, Windows Update and Defender are policy-managed, and service
accounts are often domain accounts. Test services under the same account and
session type they will use in production. A service that assumes an interactive
user will fail on Server Core.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| App runs in Visual Studio, fails when double-clicked | Working directory or DLL search path differs | Use absolute paths, `AddDllDirectory`, or install dependencies beside the exe |
| `0xc000007b` on launch | 32/64-bit mix of exe and DLL | Rebuild the whole dependency chain for one architecture |
| Service starts then stops with error 1053 | Did not report `SERVICE_RUNNING` in time | Report status early, move long work to a worker thread |
| Service shows no UI | Session 0 isolation | Use a tray app or a broker process in the user session |
| Settings written but never read back | WOW64 registry redirection | Read/write the intended 32- or 64-bit view explicitly |
| File write "succeeds" but file is elsewhere | UAC virtualisation | Write to `%ProgramData%`/`%LOCALAPPDATA%`, add a manifest |
| Path operations fail at ~260 chars | `MAX_PATH` | Enable long paths, use `\\?\`, shorten the layout |
| COM class not registered | Wrong bitness or missing registration | Register per-user/machine correctly; check `HKCR\CLSID` |
| Window content blurry on a second monitor | DPI awareness not per-monitor | Manifest per-monitor v2, handle `WM_DPICHANGED` |
| Antivirus deletes the installer | Heuristic false positive | Sign binaries, avoid packers, submit to Microsoft |
| Text is mojibake | ANSI APIs and a non-UTF-8 code page | Use `W` APIs and UTF-8 at the boundaries |
| `sc.exe create` fails with invalid syntax | Missing space after `=` | Write `binPath= "..."`, `start= auto` exactly |

## Verification

```powershell
# Environment and build
[Environment]::Is64BitProcess
[Environment]::OSVersion.Version
Get-ComputerInfo | Select-Object WindowsProductName, WindowsVersion, OsBuildNumber

# Service behaviour
sc.exe query ExampleAgent
Get-WinEvent -LogName Application -MaxEvents 50 |
    Where-Object ProviderName -eq 'ExampleAgent'

# DLL and signature
dumpbin /dependents .\app.exe
Get-AuthenticodeSignature .\app.exe | Format-List Status, StatusMessage, SignerCertificate

# Registry view
reg query "HKLM\SOFTWARE\Example" /reg:64
reg query "HKLM\SOFTWARE\Example" /reg:32
```

A Windows build is verified when it launches outside the IDE, on a machine
without the build toolchain, under the intended user account, at 100% and 150%
scaling, with the target Windows version. Compiling is not verification.

## Sources and further reading

- Microsoft Learn, *Windows API documentation* (Win32, services, DLLs, COM,
  registry): https://learn.microsoft.com/en-us/windows/win32/
- Microsoft Learn, *Service Control Manager*: https://learn.microsoft.com/en-us/windows/win32/services/services
- Microsoft Learn, *Dynamic-Link Library Search Order*: https://learn.microsoft.com/en-us/windows/win32/dlls/dynamic-link-library-search-order
- Microsoft Learn, *PowerShell documentation*: https://learn.microsoft.com/en-us/powershell/
- Microsoft Learn, *WASAPI*: https://learn.microsoft.com/en-us/windows/win32/coreaudio/wasapi

## Related

- `windows/application-frameworks.md` — choosing Win32, WinUI 3, WPF, WinForms,
  Avalonia, Qt, Tauri, Electron or Flutter.
- `windows/packaging-distribution.md` — installers, MSIX, signing and updates.
- `operating-systems/wsl-and-containers.md` — using Linux toolchains on Windows.
