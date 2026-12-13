---
title: "Windows integration: Win32, shell, services and security boundaries"
topic: "platforms/windows/advanced-windows-integration"
scope: "How to build Windows applications that integrate with the shell, run in the background, cross process boundaries and respect Windows security boundaries"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://learn.microsoft.com/en-us/windows/win32/
  - https://learn.microsoft.com/en-us/windows/apps/windows-app-sdk/
  - https://learn.microsoft.com/en-us/windows/win32/com/component-object-model--com--portal
  - https://learn.microsoft.com/en-us/windows/msix/overview
  - https://learn.microsoft.com/en-us/windows/win32/seccrypto/cryptography-tools
  - https://learn.microsoft.com/en-us/windows/win32/ipc/named-pipes
  - https://learn.microsoft.com/en-us/windows/win32/services/service-programs
related:
  - references/application-types/desktop/advanced-desktop.md
  - references/platforms/linux/advanced-linux-integration.md
  - references/engineering/security/advanced-security.md
  - references/platforms/windows/application-frameworks.md
---

# Windows integration

A Windows application is a process with a token, a window station, a message
queue on each GUI thread and handles into kernel objects. Most "Windows
integration" bugs are not framework bugs: a process in the wrong session, a
thread in the wrong COM apartment, a DLL resolved from the wrong directory, or a
write redirected by UAC virtualisation.

This page covers the layer beneath the UI framework. Read
`windows/application-frameworks.md` first when choosing the UI stack and
`windows/packaging-distribution.md` for installer mechanics.

## When to use this page

- Adding tray, notifications, file associations, jump lists or single-instance
  activation to an existing app.
- Deciding between a service, a scheduled task, a tray agent and a normal app.
- Crossing a process boundary with pipes, COM, shared memory or a local socket.
- Loading a native DLL or shipping a plugin interface.
- Diagnosing elevation, session, DPI, registry or DLL-search failures.
- Reviewing trust boundaries before release.

For cross-platform design read `advanced/desktop.md` first; for packaging only,
read `windows/packaging-distribution.md`.

## Contents

- [The process and security model](#the-process-and-security-model)
- [Choosing the UI stack](#choosing-the-ui-stack)
- [Window management and activation](#window-management-and-activation)
- [Shell integration](#shell-integration)
- [Background execution](#background-execution)
- [Inter-process communication](#inter-process-communication)
- [COM, WinRT and apartment rules](#com-winrt-and-apartment-rules)
- [Native DLLs and load order](#native-dlls-and-load-order)
- [Application manifests](#application-manifests)
- [Packaging, signing and updates](#packaging-signing-and-updates)
- [Security boundaries](#security-boundaries)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## The process and security model

```text
logon session
└── window station (WinSta0, or a service window station)
    └── desktop (Default, or a secure desktop for UAC/lock screen)
        └── process (token: user SID, integrity level, privileges, AppContainer?)
            ├── GUI thread -> message queue -> windows owned by the thread
            └── worker threads -> no message queue unless they create windows
```

Consequences that drive design:

- **Session 0 is not interactive.** Services started by the Service Control
  Manager (SCM) run in session 0 with no visible desktop: no dialog, tray icon or
  normal window. Run a per-user agent and communicate over IPC when the user
  must see something.
- **A window belongs to the thread that created it.** That thread's loop
  dispatches its messages; a blocking call freezes the window and its close
  button.
- **The token, not the executable path, determines access.** Two launches of the
  same binary can have different integrity levels and registry views.
- **UAC elevation creates a new process with a different token.** State is not
  shared; design a separate elevated entry point, not "the app, but admin".
- **Handles are process-local references to kernel objects.** Sharing one needs
  `DuplicateHandle` and the right access; named objects are the usual rendezvous.

| Integrity level | Typical source | Can write to | Cannot normally |
| --- | --- | --- | --- |
| Low | AppContainer, sandboxed browser | AppContainer storage | Most user profile, HKLM |
| Medium | Standard user, unelevated admin | HKCU, user profile | Program Files, HKLM, services |
| High | Elevated admin (`runas`) | Machine-wide locations | Kernel, protected processes |
| System | LocalSystem service | Most of the machine | Interactive desktop (session 0) |

UAC virtualisation is a compatibility shim, not a security boundary. A 32-bit
process without a manifest that writes to `Program Files` or `HKLM\Software`
may be silently redirected to
`%LOCALAPPDATA%\VirtualStore\...`. The write "succeeds"; the data is in the
wrong place and other tools cannot see it. Fix the manifest and the path, do
not rely on the shim.

## Choosing the UI stack

The stack decides which integration APIs are ergonomic, not which ones are
possible. Every framework ultimately reaches Win32.

| Stack | Language | Best at | Integration cost | Packaging consequence |
| --- | --- | --- | --- | --- |
| Win32 | C/C++ | Tray utilities, shell extensions, launchers, tiny binaries | Lowest-level; all APIs direct | Any; no runtime |
| WinUI 3 / WASDK | C#, C++ | Modern first-party UI, Fluent, MSIX identity | Windows App SDK runtime, XAML threading | MSIX preferred; unpackaged needs bootstrapper |
| WPF | C#, F# | Data-heavy desktop, MVVM, mature controls | Dispatcher, `HwndSource` interop | MSI/EXE or MSIX |
| WinForms | C#, VB.NET | Internal CRUD tools, fastest delivery | `NotifyIcon`, `NativeWindow`, P/Invoke | MSI/EXE or MSIX |
| .NET MAUI | C# | Mobile + Windows from one UI | Handlers for platform features | MSIX recommended |
| Qt 6 | C++, Python, Rust | Complex cross-platform native apps | Native event filter, platform plugins | `windeployqt` payload |
| Avalonia | C# | Cross-platform XAML, Linux parity | Native interop via handles | Self-contained or framework-dependent |
| Tauri 2 | Rust + web UI | Small shell, web UI, capability model | Rust commands, WebView2 | MSI/NSIS bundle |
| Electron | JS/TS | Web-team velocity, rich UI | Main/preload/renderer split | Large payload |
| Flutter | Dart | Custom consistent UI across platforms | Platform channels | Self-contained bundle |

Verify the framework exposes the integration surface you need without a fragile
P/Invoke layer; a tray icon and a global hotkey are easy in Win32/WinForms/Qt
and awkward in a sandboxed webview.

A minimal Win32 GUI skeleton, shown as an excerpt rather than a complete
application:

```c
static LRESULT CALLBACK WndProc(HWND h, UINT m, WPARAM w, LPARAM l) {
    if (m == WM_DESTROY) { PostQuitMessage(0); return 0; }
    return DefWindowProcW(h, m, w, l);
}

int WINAPI wWinMain(HINSTANCE inst, HINSTANCE prev, PWSTR cmd, int show) {
    (void)prev; (void)cmd;
    WNDCLASSEXW wc = { .cbSize = sizeof wc, .lpfnWndProc = WndProc,
                       .hInstance = inst, .lpszClassName = L"Example" };
    if (!RegisterClassExW(&wc)) return 1;
    HWND hwnd = CreateWindowExW(0, wc.lpszClassName, L"Example",
        WS_OVERLAPPEDWINDOW, CW_USEDEFAULT, CW_USEDEFAULT, 900, 600,
        NULL, NULL, inst, NULL);
    if (!hwnd) return 1;
    ShowWindow(hwnd, show);

    MSG msg;
    while (GetMessageW(&msg, NULL, 0, 0) > 0) {
        TranslateMessage(&msg); DispatchMessageW(&msg);
    }
    return (int)msg.wParam;
}
```

Build with `cl example.c user32.lib /link /SUBSYSTEM:WINDOWS` (MSVC) or
`x86_64-w64-mingw32-gcc -municode -mwindows example.c -o example.exe` (MinGW;
cross-compiled and inspected here, not run on Windows). A GUI binary allocates
no console; a console binary launched from Explorer shows one.

## Window management and activation

**Single instance.** A second copy duplicates tray icons, locks and background
work. Use a named object and forward activation to the first instance.

```csharp
using var mutex = new Mutex(true, @"Local\Example.App.Instance", out bool first);
if (!first) {
    using var pipe = new NamedPipeClientStream(".", "Example.App.Activate", PipeDirection.Out);
    pipe.Connect(2000);
    using var writer = new StreamWriter(pipe) { AutoFlush = true };
    writer.WriteLine(string.Join('\n', args));
    return;   // first instance listens and focuses an existing window
}
Application.Run(new MainForm());
```

`Local\` scopes the object to the logon session; `Global\` spans sessions and is
rarely needed per-user. The pipe carries the second launch's command line, so
"Open with" still works.

**Foreground activation is restricted.** `SetForegroundWindow` can fail or only
flash the taskbar. Restore in response to a legitimate user launch and design
for "flash and wait", not stolen focus.

**Per-monitor DPI.** Handle `WM_DPICHANGED` and use the suggested rectangle from
`lParam`; do not derive it from the old size. `GetDpiForWindow` and
`AdjustWindowRectExForDpi` give the current scale and correct non-client sizes.

```c
case WM_DPICHANGED: {
    const RECT *suggested = (const RECT *)lParam;
    SetWindowPos(hwnd, NULL, suggested->left, suggested->top,
                 suggested->right - suggested->left,
                 suggested->bottom - suggested->top,
                 SWP_NOZORDER | SWP_NOACTIVATE);
    return 0;
}
```

WinForms needs `Application.SetHighDpiMode(HighDpiMode.PerMonitorV2)` before the
first window; WPF on modern .NET is per-monitor aware but custom rendering and
WinForms interop still need checks. Qt 6 is per-monitor DPI aware by default on
Windows; do not force `QT_SCALE_FACTOR` globally.

**Multiple windows.** Each top-level window has its own HWND but shares the
thread's message queue. A modal dialog blocks its owner, not the process. For
document-style apps, keep a document model per window and one application-level
service container; do not tie global state to the first window's handle.

## Shell integration

| Feature | API | Critical detail |
| --- | --- | --- |
| Tray icon | `Shell_NotifyIconW` (`NIM_ADD`/`NIM_MODIFY`/`NIM_DELETE`) | Re-add on the `TaskbarCreated` message; Explorer restarts lose icons |
| Notifications | Windows App SDK `AppNotificationManager`, WinRT toast XML | Register an AppUserModelID for unpackaged apps; respect Do Not Disturb |
| File association | MSIX extension or `HKCU\Software\Classes` | User choice/default app is controlled by the user, not the installer |
| Protocol handler | MSIX `uap:Protocol` or registry `URL Protocol` | Treat every URL as hostile input |
| Jump list | `ICustomDestinationList` | Recent files must still exist; prune stale entries |
| Context menu | `IExplorerCommand` in a sparse MSIX package | Requires package identity; legacy verbs appear under "Show more options" |
| Thumbnails | `IThumbnailProvider`, `IThumbnailToolBar` | Handler DLL registered per file type; keep it isolated from the app |
| Start at login | `Run` key, Startup folder, Task Scheduler | Opt-in, visible and reversible in settings |
| Global hotkey | `RegisterHotKey` | Conflicts are silent; report failure and let the user rebind |

A tray icon that survives Explorer restarts:

```c
static UINT g_taskbar_created;
// Startup: g_taskbar_created = RegisterWindowMessageW(L"TaskbarCreated");
// Window procedure:
if (msg == g_taskbar_created) { add_tray_icon(hwnd); return 0; }
```

`NOTIFYICONDATAW.cbSize` must be `sizeof(NOTIFYICONDATAW)`; a mismatch is the
usual reason `Shell_NotifyIcon` returns false. Always provide a context-menu
Exit item: a tray app with no window and no exit path is a support incident.

Unpackaged notifications need a Start-menu shortcut carrying the
AppUserModelID, or the toast is accepted and never displayed; MSIX apps get
identity automatically. Do not use notifications for errors the user must act
on; use an in-app state and a persistent indicator.

## Background execution

| Need | Mechanism | Session | UI allowed | Credentials |
| --- | --- | --- | --- | --- |
| Machine-wide work before/without login | Windows service (SCM) | 0 | No | Service account |
| Per-user sync or watcher | Tray app + startup entry | User | Yes | User token |
| Periodic maintenance, missed-run handling | Task Scheduler | Configurable | Optional | Stored or interactive |
| One-off privileged operation | Elevated helper via `runas` | User (high IL) | Yes | User consent |
| Long-running child process | Job object + process | Caller's | No | Inherited or restricted |

A service is a console program that calls `StartServiceCtrlDispatcherW` with a
`SERVICE_TABLE_ENTRYW` and `ServiceMain`. It must report `SERVICE_RUNNING`
promptly, handle `SERVICE_CONTROL_STOP`/`SHUTDOWN`, never block the SCM, and
register recovery actions:

```bat
sc.exe create ExampleAgent binPath= "C:\Program Files\Example\agent.exe" ^
       start= auto obj= "NT AUTHORITY\LocalService"
sc.exe failure ExampleAgent reset= 86400 actions= restart/5000/restart/30000/none/0
```

Run as `LocalService` or a dedicated service account, not `LocalSystem`, unless
the task needs machine-wide privilege. Grant ACLs on the specific paths and
keys it uses. A service writing to "the user's profile" writes to the service
account's profile instead — the classic "works when run manually" bug.

If an operation needs consent, expose IPC and let a per-user agent ask.
`ShellExecuteEx` with the `runas` verb is the supported elevation prompt; it
requires a separate process and a clear reason.

## Inter-process communication

| Mechanism | Shape | Best for | Limits |
| --- | --- | --- | --- |
| Named pipe | Byte or message stream | Local service/agent IPC, activation | Name squatting, ACLs, message framing |
| Local socket | TCP/UDP on loopback | Cross-language, HTTP/gRPC | Firewall prompts, port conflicts |
| `WM_COPYDATA` | Window message with copied buffer | Small messages to a window in the same session | Synchronous, size-limited, no security boundary |
| COM/RPC | Interface calls with marshalling | Rich object APIs, out-of-process servers | Registration, apartments, lifetime |
| Shared memory | `CreateFileMapping` + views | Large buffers, low latency | Manual synchronisation, no message boundary |
| gRPC/HTTP | IDL + network stack | Cross-machine or polyglot services | Overhead for local calls |

A named pipe server with a restrictive default and explicit message mode:

```c
SECURITY_ATTRIBUTES sa = { .nLength = sizeof sa, .lpSecurityDescriptor = NULL,
                           .bInheritHandle = FALSE };
HANDLE pipe = CreateNamedPipeW(
    L"\\\\.\\pipe\\Example.Agent",
    PIPE_ACCESS_DUPLEX | FILE_FLAG_FIRST_PIPE_INSTANCE,
    PIPE_TYPE_MESSAGE | PIPE_READMODE_MESSAGE | PIPE_WAIT |
        PIPE_REJECT_REMOTE_CLIENTS,
    PIPE_UNLIMITED_INSTANCES, 64 * 1024, 64 * 1024, 0, &sa);
if (pipe == INVALID_HANDLE_VALUE) { /* ERROR_ACCESS_DENIED means another owner */ }
```

`FILE_FLAG_FIRST_PIPE_INSTANCE` stops another process creating the name first;
without it, a local attacker can squat the pipe and impersonate the service.
`PIPE_REJECT_REMOTE_CLIENTS` blocks remote SMB access. Set an explicit security
descriptor for the intended SID and validate every message as untrusted input.

If the server impersonates the client, call `ImpersonateNamedPipeClient` only
after authentication, do the privileged work, then `RevertToSelf` immediately.
Apply read timeouts: a client can connect and send nothing, pinning a thread.

`WM_COPYDATA` is convenient but unsuitable for secrets, large payloads or
cross-integrity commands. Use it for "raise the window, here is a path", not as
a protocol.

## COM, WinRT and apartment rules

COM is a binary interface standard: `IUnknown` (`QueryInterface`, `AddRef`,
`Release`), interface IDs, a vtable and a threading model. Windows shells, the
clipboard, drag and drop, thumbnails and many system APIs are COM.

| Apartment | Initialisation | Threading rule | Typical use |
| --- | --- | --- | --- |
| STA | `CoInitializeEx(NULL, COINIT_APARTMENTTHREADED)` | One thread; calls marshalled via a message pump | UI, shell dialogs, clipboard, drag and drop |
| MTA | `CoInitializeEx(NULL, COINIT_MULTITHREADED)` | Any MTA thread may call directly | Background workers, servers |

A GUI thread must be STA and pump messages. Using an STA object from a worker
without marshalling is undefined behaviour, usually a hang or
`RPC_E_WRONG_THREAD`. Use `CoMarshalInterThreadInterfaceInStream` or the Global
Interface Table to move an interface between apartments. Initialise with
`CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED)` and uninitialise on the same
thread; shell calls like `SHCreateItemFromParsingName` must run there.

Reference counting is manual. Use RAII wrappers (`Microsoft::WRL::ComPtr`,
C++/WinRT smart pointers, CsWinRT projections), never raw `AddRef`/`Release`,
and never `delete` a COM object.

WinRT is COM with `IInspectable`, activation factories, async operations and
metadata. C++/WinRT and CsWinRT provide projections; initialise the apartment
first:

```cpp
winrt::init_apartment(winrt::apartment_type::single_threaded);
// winrt::Windows::... calls
winrt::uninit_apartment();
```

`IAsyncAction`/`IAsyncOperation<T>` are not `std::future`. `.get()` blocks and
can deadlock on an STA; use `.Completed(...)` or co_await in a coroutine that
preserves the apartment. Callbacks arrive on an arbitrary thread unless you
capture the context.

## Native DLLs and load order

Windows resolves a DLL by a search order that historically included the current
working directory. That is a hijacking vector: a malicious `version.dll` next to
a document can be loaded by an app that calls `LoadLibraryW(L"version.dll")`.

The safe pattern is to remove the ambient search path and add explicit
directories:

```c
#include <windows.h>
SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_SYSTEM32 |
                         LOAD_LIBRARY_SEARCH_USER_DIRS);
AddDllDirectory(L"C:\\Program Files\\Example\\plugins");

HMODULE plugin = LoadLibraryExW(L"example_plugin.dll", NULL,
                                LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
```

Additional rules:

- Prefer `LoadLibraryExW` with explicit flags over `LoadLibraryW`, and call
  `SetDefaultDllDirectories` before any third-party code loads libraries.
- Match architecture: a 64-bit process cannot load a 32-bit DLL (`dumpbin
  /headers` or `file` on the PE).
- Do not mix Debug and Release C runtimes across a DLL boundary; each has its
  own heap. Use a stable C ABI with explicit allocator/free functions, or the
  same toolset and runtime.
- Delay-load hides a missing dependency until first use; SxS assemblies need
  manifests and are easy to get wrong. Prefer explicit paths and a private
  application directory for new code.

## Application manifests

The manifest is embedded in the executable (or shipped beside it) and controls
UAC, DPI, long paths and compatibility. Without one, Windows applies legacy
defaults that cause avoidable bugs.

```xml
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<assembly xmlns="urn:schemas-microsoft-com:asm.v1" manifestVersion="1.0">
  <assemblyIdentity version="1.0.0.0" processorArchitecture="amd64"
                    name="Example.App" type="win32"/>
  <trustInfo xmlns="urn:schemas-microsoft-com:asm.v3">
    <security>
      <requestedPrivileges>
        <requestedExecutionLevel level="asInvoker" uiAccess="false"/>
      </requestedPrivileges>
    </security>
  </trustInfo>
  <application xmlns="urn:schemas-microsoft-com:asm.v3">
    <windowsSettings>
      <dpiAwareness xmlns="http://schemas.microsoft.com/SMI/2016/WindowsSettings">PerMonitorV2</dpiAwareness>
      <longPathAware xmlns="http://schemas.microsoft.com/SMI/2016/WindowsSettings">true</longPathAware>
    </windowsSettings>
  </application>
</assembly>
```

- `asInvoker` is the default for a normal app. Use `requireAdministrator` only
  for a dedicated elevated tool; an app that always elevates cannot be started
  by standard users and breaks Store/MSIX rules.
- `uiAccess="true"` is for accessibility tools and requires signing and a
  trusted location; it is not a general elevation mechanism.
- Set `dpiAwareness` to `PerMonitorV2`, then handle `WM_DPICHANGED`. Claiming
  awareness without handling it produces tiny or clipped UI on scaled monitors.
- Long paths also require machine policy and the `\\?\` prefix in some APIs.
  Do not add `supportedOS` entries for versions you never test.

Embed with `mt.exe -manifest app.manifest -outputresource:app.exe;#1` (MSVC) or
pass the `.manifest`/`.rc` to the resource compiler in CMake/MinGW.

## Packaging, signing and updates

| Format | Identity | Services | Auto-update | Best for |
| --- | --- | --- | --- | --- |
| MSIX | Yes | No (separate installer) | App Installer / Store | Store apps, clean install/uninstall, per-user |
| MSI | Optional | Yes | Custom or updater | Enterprise deployment, machine-wide installs |
| EXE (Inno/NSIS) | No | Yes | Custom updater | Per-user or per-machine classic installs |
| Portable ZIP | No | No | Manual | Utilities, USB use, diagnostics |

MSIX gives clean uninstall, containerised files and identity for notifications
and file associations, but constrains writes and cannot install a service. A
product that needs a service ships an MSI/EXE or an MSIX plus a service installer.

Sign every shipped binary and installer with Authenticode:

```bat
signtool sign /fd SHA256 /td SHA256 /tr http://timestamp.digicert.com ^
        /a ExampleApp.exe ExampleApp.msix
signtool verify /pa /v ExampleApp.exe
```

Timestamping keeps the signature valid after the certificate expires. A new or
unnamed certificate can still trigger SmartScreen warnings: reputation is earned
over time, and EV certificates may shorten but do not eliminate the warning.

Updates need a signed manifest, downgrade-resistant version comparison, a hash
per artifact, atomic or staged replacement, and a rollback path. Never execute
an updater from a user-writable directory without verifying its signature.

## Security boundaries

- **Elevation is a boundary.** An elevated helper must validate every request
  from the unelevated app; never expose a "run any command" pipe.
- **Integrity levels and ACLs are the access boundary.** Medium integrity reads
  much of the user's data; use AppContainer or a restricted token for untrusted
  content, and grant a specific SID rather than `Everyone`.
- **Secrets belong in Credential Manager or DPAPI**, not plaintext config or
  registry values. `CryptProtectData` ties data to the user; `CredWrite` stores
  credentials for the logon session.
- **IPC endpoints are attack surface.** Authenticate the client, validate and
  bound messages, apply timeouts and set an explicit DACL.
- **Child processes inherit the token.** Use a job object with
  `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE` and drop privileges where possible.
- **Logs and plugins leak or run with your authority.** Redact paths, names and
  tokens; isolate untrusted native plugins in a separate process, because an
  in-process "safe API" is not a sandbox.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Service starts, UI never appears | Service in session 0 | Move UI to a per-user agent; IPC between them |
| Settings write "succeeds" but another app cannot read it | UAC virtualisation to VirtualStore | Add a manifest, write to `%LOCALAPPDATA%` |
| Notification API succeeds, nothing shows | No AppUserModelID for unpackaged app | Register AUMID/Start-menu shortcut or package as MSIX |
| Tray icon vanishes after Explorer restart | Icon not re-added on `TaskbarCreated` | Handle the registered message and re-add |
| App loads the wrong DLL | Current-directory/`PATH` search | `SetDefaultDllDirectories`, `LoadLibraryEx` with explicit paths |
| `RPC_E_WRONG_THREAD` or a hang | COM object used from the wrong apartment | Marshal the interface or call on the owning thread |
| Window blurry on a second monitor | DPI-unaware process or no `WM_DPICHANGED` handling | PerMonitorV2 manifest and DPI handling |
| `SetForegroundWindow` fails | Foreground lock | Flash the taskbar; activate in response to user input |
| Named pipe client hangs the server | No read timeout, client sends nothing | Overlapped I/O with `CancelIoEx`, or a worker per client |
| Installer works elevated, app fails as user | Per-machine paths/HKLM writes at runtime | Per-user data paths or explicit ACLs |

## Verification

Run these on Windows; none was executed on the Linux host that authored this
page. A MinGW cross-build proves compilation, not integration.

```powershell
dumpbin /headers .\ExampleApp.exe | Select-String "machine|subsystem"
Get-AuthenticodeSignature .\ExampleApp.exe | Format-List Status
mt.exe "-inputresource:.\ExampleApp.exe;#1" -out:extracted.manifest
sc.exe qc ExampleAgent; sc.exe queryex ExampleAgent
reg query "HKCU\Software\Classes\example" /s
reg query "HKLM\Software\Example" /reg:64
icacls "C:\Program Files\Example"
Get-Process ExampleApp | Select-Object Id, SessionId, Path
```

Acceptance: install/uninstall as a standard user; drag between 100% and 150%
monitors; restart Explorer and confirm the tray returns; start the service before
login and the agent after; pass a file to a second instance; confirm another user
is denied by the pipe ACL; check Event Viewer and the app log.

## Sources

- Microsoft Learn, *Windows API documentation*: https://learn.microsoft.com/en-us/windows/win32/
- Microsoft Learn, *Windows App SDK*: https://learn.microsoft.com/en-us/windows/apps/windows-app-sdk/
- Microsoft Learn, *COM portal*: https://learn.microsoft.com/en-us/windows/win32/com/component-object-model--com--portal
- Microsoft Learn, *MSIX packaging*: https://learn.microsoft.com/en-us/windows/msix/overview
- Microsoft Learn, *Named pipes and service programs*: https://learn.microsoft.com/en-us/windows/win32/ipc/named-pipes

## Related

- `references/application-types/desktop/advanced-desktop.md` for toolkit-neutral desktop architecture and
  state management.
- `references/platforms/linux/advanced-linux-integration.md` for the equivalent Linux surface:
  Wayland, D-Bus, portals and Flatpak sandboxing.
- `references/engineering/security/advanced-security.md` for threat modelling, IPC authentication and privilege separation.
- `references/platforms/windows/application-frameworks.md` for choosing WinUI 3, WPF,
  WinForms, MAUI, Qt, Avalonia, Tauri or Electron before integrating.
