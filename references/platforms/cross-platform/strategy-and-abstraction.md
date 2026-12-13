---
title: "Cross-platform strategy: sharing code without pretending platforms are the same"
topic: "platforms/cross-platform/strategy-and-abstraction"
scope: "Architectures for Linux and Windows applications, conditional compilation, and the platform seams that must be isolated and tested per OS"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://doc.rust-lang.org/reference/conditional-compilation.html
  - https://learn.microsoft.com/dotnet/standard/analyzers/platform-compat-analyzer
  - https://go.dev/cmd/go/#hdr-Build_constraints
  - https://doc.qt.io/qt-6/cmake-get-started.html
  - https://tauri.app/concept/architecture/
  - https://learn.microsoft.com/windows/win32/fileio/naming-a-file
related:
  - references/platforms/cross-platform/build-and-test-matrix.md
  - references/languages/rust/rust.md
  - references/platforms/windows/application-frameworks.md
  - references/platforms/linux/desktop-frameworks.md
---

# Cross-platform strategy

Cross-platform software is not software that compiles everywhere; it is software
whose behaviour has been designed for each platform's differences and tested
there. The failures are rarely in the algorithm. They are in path separators,
case sensitivity, process quoting, permissions, DPI, fonts, notification APIs and
the assumption that a POSIX call exists on Windows.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Three architectures](#three-architectures)
- [Choosing an architecture](#choosing-an-architecture)
- [The shared-core layout](#the-shared-core-layout)
- [Designing the platform seam](#designing-the-platform-seam)
- [Conditional compilation](#conditional-compilation)
- [The seams that actually break](#the-seams-that-actually-break)
- [Worked example: Rust](#worked-example-rust)
- [Worked example: C#](#worked-example-c)
- [Worked example: JavaScript shell](#worked-example-javascript-shell)
- [Anti-patterns](#anti-patterns)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources and related pages](#sources-and-related-pages)

## When to use this page

- You are starting an application that must run on Linux and Windows.
- An existing app has `#ifdef` branches scattered through its business logic.
- You need to decide between a native UI per platform and one shared UI.
- File handling, subprocesses or permissions behave differently per OS.
- You are porting a Linux application to Windows, or the reverse.
- You need a testable contract for "supported on this platform".

For build and CI mechanics, read
`references/platforms/cross-platform/build-and-test-matrix.md`. For toolkit choice, read
`references/platforms/linux/desktop-frameworks.md` and
`references/platforms/windows/application-frameworks.md`.

## Three architectures

**1. Native per platform.** Separate UI and platform code, shared protocol or
none. Highest fidelity and highest cost. Appropriate when the product is sold on
platform integration (menu bar, accessibility, shell extensions) or when the
platforms' UI conventions are the product.

**2. Shared core with native shells.** Domain logic, validation, persistence
interfaces and use cases live in a platform-neutral core; each OS gets a thin UI
and adapter layer. This is the default for serious cross-platform desktop
software, because it keeps the tested core small and the platform-specific
surface explicit.

**3. One UI runtime everywhere.** Qt, Flutter, Avalonia, Tauri or Electron draw
the same interface on every OS. Highest code reuse and lowest per-platform cost;
the trade-off is visual fidelity, binary size, startup time and access to
platform-native features.

```text
native per platform        shared core + shells        one UI runtime
┌──────┐ ┌──────┐          ┌──────┐ ┌──────┐          ┌──────────────┐
│ UI A │ │ UI B │          │ UI A │ │ UI B │          │  shared UI   │
├──────┤ ├──────┤          ├──────┴─┴──────┤          ├──────────────┤
│ OS A │ │ OS B │          │     core      │          │  runtime +   │
└──────┘ └──────┘          └───────┬───────┘          │  platform    │
                                   │                  │  adapters    │
                            ┌──────┴──────┐           └──────────────┘
                            │ A adapter   │
                            │ B adapter   │
                            └─────────────┘
```

## Choosing an architecture

| Requirement | Native per OS | Shared core + shells | One UI runtime |
| --- | --- | --- | --- |
| Pixel/native fidelity on each OS | Best | Best if shells are native | Limited |
| Code reuse | Low | High for logic, low for UI | Highest |
| Platform API access | Direct | Direct in adapters | Through plugins/bindings |
| Team with one UI skill set | Hard | Needs both | Easy |
| Small binary and fast startup | Best | Good | Runtime-dependent |
| Accessibility and IME quality | Native | Native | Verify per toolkit |
| Time to first cross-platform release | Slowest | Medium | Fastest |
| Long-term maintenance | Two apps | One core, two thin shells | One app, runtime upgrades |

Pick the shared-core architecture unless the UI itself must be identical on
every platform (then a single runtime) or the product depends on deep native
integration (then native shells). "We will abstract the UI later" is how a
codebase ends up with two half-maintained UIs and no shared logic.

## The shared-core layout

```text
hello/
├── core/                    # no OS imports; unit-testable everywhere
│   ├── domain/              # entities, value objects, invariants
│   ├── usecases/            # open_document, save_document
│   ├── ports/               # traits/interfaces: FileStore, Notifier, Clock
│   └── tests/
├── platform/                # one implementation per port per OS
│   ├── linux/
│   ├── windows/
│   └── macos/
├── ui/                      # one shell per OS, or one shared UI
│   ├── linux-gtk/
│   └── windows-winui/
├── assets/                  # shared icons, translations
└── packaging/               # per-format manifests
```

The dependency rule points inward: `core` does not import `platform` and does
not call `std::fs`, `System.IO`, `os.path` or `QFile` directly. It defines the
port and receives an implementation. This is what makes the core testable on a
CI runner without a display, and it is what keeps platform conditionals out of
business rules.

If you cannot move a call behind a port yet, put a thin function in `platform`
and call that. The important property is that the number of OS-specific call
sites is small, named and reviewable.

## Designing the platform seam

A good seam has four properties:

1. **It expresses intent, not mechanism.** `open_url(&str)` rather than
   `spawn("xdg-open")`. On Windows the implementation uses the shell; on Linux
   it uses the portal or `xdg-open`.
2. **It is narrow.** One trait per capability, not one giant `Platform` object
   with forty methods. Small interfaces are easier to fake in tests.
3. **It reports capability, not just failure.** `notifications_supported()`
   lets the UI hide a feature instead of showing a dead control.
4. **It maps errors into domain terms.** `PermissionDenied`, `NotFound`,
   `Cancelled` — not raw errno values or HRESULTs leaking into the UI.

```rust
// core/src/ports.rs
pub trait Notifier: Send + Sync {
    fn supported(&self) -> bool;
    fn notify(&self, title: &str, body: &str) -> Result<(), NotifyError>;
}

pub enum NotifyError {
    Unsupported,
    PermissionDenied,
    Failed(String),
}
```

Tests use a fake `Notifier` that records calls. The UI uses the real one. The
core never knows which.

## Conditional compilation

Conditional compilation is for *implementations* and for small platform
differences, not for branching through domain logic. When a branch changes what
the program does, it belongs behind a port; when it changes how a platform call
is made, a conditional is fine.

| Ecosystem | Mechanism | Notes |
| --- | --- | --- |
| Rust | `#[cfg(target_os = "linux")]`, `cfg!(windows)`, `#[cfg(unix)]`, `#[cfg(target_arch = "aarch64")]` | Checked at compile time; unknown cfg warnings can be denied |
| C/C++ | `#if defined(_WIN32)`, `__linux__`, `__APPLE__`; `__has_include` | `_WIN32` is defined for 32- and 64-bit Windows |
| C# | `#if WINDOWS`, `OperatingSystem.IsWindows()`, `[SupportedOSPlatform]` | Prefer runtime checks for single binaries; analyzers enforce guards |
| Go | `//go:build linux`, filename suffixes `_linux.go`, `_windows.go` | Build tags must be followed by a blank line |
| Java/Kotlin | Usually separate modules or runtime `os.name` checks | `jpackage` builds per OS; no cross-OS native code |
| JavaScript/TypeScript | `process.platform` (`win32`, `darwin`, `linux`), `os.platform()` | Bundlers may replace `process`; keep checks server/main-process side |
| Python | `sys.platform`, `platform.system()` | Avoid string-prefix checks like `startswith("win")` |
| CMake | `if(WIN32)`, `if(UNIX AND NOT APPLE)`, `CMAKE_SYSTEM_NAME` | Use toolchain files for cross builds |

Three rules:

- **One conditional per capability, not per call site.** If `open_url` has five
  `cfg` branches across the codebase, the seam is in the wrong place.
- **Compile both paths in CI.** A branch that is never compiled rots silently;
  a branch that is compiled but never run is still unverified.
- **Do not use the target OS to decide business behaviour.** "On Windows, save
  with CRLF" is a file-format decision, not a platform decision; make it
  explicit in the format settings.

## The seams that actually break

| Seam | Linux | Windows | What to isolate |
| --- | --- | --- | --- |
| Paths | `/`, case-sensitive, no drive letters | `\`, case-insensitive, drive letters, UNC, reserved names | Join/split/normalise through the platform API; never concatenate |
| Executable lookup | `PATH`, shebang, executable bit | `PATH`/`PATHEXT`, `.exe`, no shebang | Process launcher that resolves the program correctly |
| Process arguments | `argv` array | `CreateProcess` command line, quoted by MSVC rules | Use an array API; never build a shell string |
| Environment | Case-sensitive; `$VAR` | Case-insensitive; `%VAR%` | Read through a settings abstraction; do not assume case |
| Permissions | POSIX mode bits, umask, ACLs | ACLs, integrity levels, UAC | Ask for the capability, not the mode |
| Newlines | `\n` | `\r\n` convention in text files | Normalise on read; choose explicitly on write |
| Encoding | UTF-8 generally | UTF-16 APIs; UTF-8 manifests | Use Unicode APIs end to end; declare the manifest charset |
| Config location | `XDG_CONFIG_HOME` | `%APPDATA%` | `directories`/`SpecialFolder`/`QStandardPaths` |
| Secrets | Secret Service, KWallet | Credential Manager, DPAPI | A `SecretStore` port with a keyring implementation |
| Notifications | D-Bus / portal | Toast + AppUserModelID | `Notifier` port |
| File dialogs | GTK/Qt/portal | `IFileDialog`/WinRT picker | `FileDialog` port returning paths/handles |
| Single instance | D-Bus name or lock file | Named mutex | `InstanceLock` port |
| DPI | Fractional scaling via compositor | Per-monitor DPI awareness | Declare DPI awareness; use logical units |
| Fonts | Fontconfig | DirectWrite, Segoe UI | Use system UI font; do not hard-code a family |
| Line input | `\n` in terminal | Console line endings and code pages | Set UTF-8 console mode; test with non-ASCII |
| Long paths | Usually 4096 bytes | 260 chars unless long-path enabled | Prefix `\\?\` or enable long paths; test deep trees |
| Case collisions | Two files `Readme`/`README` coexist | They collide | Avoid case-only duplicates in shared assets |

## Worked example: Rust

The core defines the port. Platform modules implement it. One function selects
the implementation at compile time, so the core has no runtime platform checks.

```rust
// core/src/platform/mod.rs
use std::path::PathBuf;

pub trait Platform: Send + Sync {
    fn config_dir(&self) -> PathBuf;
    fn open_url(&self, url: &str) -> Result<(), PlatformError>;
    fn notify(&self, title: &str, body: &str) -> Result<(), PlatformError>;
}

#[derive(Debug)]
pub enum PlatformError {
    Unsupported(&'static str),
    Io(std::io::Error),
}

pub fn current() -> &'static dyn Platform {
    #[cfg(target_os = "linux")]
    {
        &linux::Linux
    }
    #[cfg(windows)]
    {
        &windows::Windows
    }
    #[cfg(target_os = "macos")]
    {
        &macos::Mac
    }
    #[cfg(not(any(target_os = "linux", windows, target_os = "macos")))]
    {
        &unsupported::Unsupported
    }
}

#[cfg(windows)]
mod windows; // platform/windows.rs
#[cfg(target_os = "macos")]
mod macos; // platform/macos.rs
#[cfg(not(any(target_os = "linux", windows, target_os = "macos")))]
mod unsupported; // platform/unsupported.rs

#[cfg(target_os = "linux")]
mod linux {
    use super::{Platform, PlatformError};
    use std::path::PathBuf;
    use std::process::Command;

    pub struct Linux;

    impl Platform for Linux {
        fn config_dir(&self) -> PathBuf {
            let base = std::env::var_os("XDG_CONFIG_HOME")
                .map(PathBuf::from)
                .unwrap_or_else(|| {
                    PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(".config")
                });
            base.join("hello")
        }

        fn open_url(&self, url: &str) -> Result<(), PlatformError> {
            if !(url.starts_with("https://") || url.starts_with("http://")) {
                return Err(PlatformError::Unsupported("only http(s) URLs are allowed"));
            }
            let status = Command::new("xdg-open")
                .arg(url)
                .status()
                .map_err(PlatformError::Io)?;
            status
                .success()
                .then_some(())
                .ok_or(PlatformError::Unsupported("xdg-open failed"))
        }

        fn notify(&self, title: &str, body: &str) -> Result<(), PlatformError> {
            let status = Command::new("notify-send")
                .arg(title)
                .arg(body)
                .status()
                .map_err(PlatformError::Io)?;
            status
                .success()
                .then_some(())
                .ok_or(PlatformError::Unsupported("no notification service"))
        }
    }
}
```

A Windows implementation uses the `windows` crate (`ShellExecuteW`,
`ToastNotificationManager`) or a small wrapper crate; the point is that the
implementation lives in one module and the core never sees a `cfg`. When the
platform differs only by a path or a flag, a `cfg` inside the adapter is fine.

Build verification for both targets is covered in
`references/platforms/cross-platform/build-and-test-matrix.md`. A `cargo check` for a
target that is not installed will fail with "can't find crate for `std`"; that
means the target was not added, not that the code is wrong.

## Worked example: C#

.NET supports a single binary with runtime checks, and partial classes for
compile-time separation. Prefer runtime checks for capability differences that
can be detected; use separate platform projects when the implementation pulls in
different native references.

```csharp
// Core/INotifier.cs
public interface INotifier
{
    bool IsSupported { get; }
    Task NotifyAsync(string title, string body, CancellationToken ct = default);
}

// Platform/WindowsNotifier.cs
using System.Runtime.Versioning;
using Microsoft.Windows.AppNotifications;
using Microsoft.Windows.AppNotifications.Builder;

[SupportedOSPlatform("windows")]
public sealed class WindowsNotifier : INotifier
{
    public bool IsSupported => true;

    public Task NotifyAsync(string title, string body, CancellationToken ct = default)
    {
        // Windows App SDK toast. The AppUserModelID must match the installed
        // shortcut, or Windows accepts the call and never shows the toast.
        var notification = new AppNotificationBuilder()
            .AddText(title)
            .AddText(body)
            .BuildNotification();
        AppNotificationManager.Default.Show(notification);
        return Task.CompletedTask;
    }
}

// Platform/PlatformServices.cs
public static class PlatformServices
{
    public static INotifier CreateNotifier() =>
        OperatingSystem.IsWindows() ? new WindowsNotifier() :
        OperatingSystem.IsLinux()   ? new LinuxNotifier() :
        new NullNotifier();
}
```

For code that must not even reference a Windows-only package on Linux, use
partial classes across platform-specific compilation items:

```csharp
// PlatformPaths.cs (shared)
public partial class PlatformPaths
{
    public partial string ConfigDirectory();
    public string SettingsFile => Path.Combine(ConfigDirectory(), "settings.json");
}

// PlatformPaths.Windows.cs
public partial class PlatformPaths
{
    public partial string ConfigDirectory() =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Hello");
}

// PlatformPaths.Linux.cs
public partial class PlatformPaths
{
    public partial string ConfigDirectory() =>
        Path.Combine(
            Environment.GetEnvironmentVariable("XDG_CONFIG_HOME")
                ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".config"),
            "hello");
}
```

Include only the matching `.Windows.cs`/`.Linux.cs` file per target framework in
the project file. The compiler then guarantees that the Linux build cannot call
a Windows API, which a runtime `if` does not.

## Worked example: JavaScript shell

In Electron or Tauri, platform code belongs in the main process or the Rust
core, not in the renderer. The renderer should call a narrow command surface:

```ts
// main/platform.ts (Node/Electron main process)
import { app, shell, Notification } from "electron";
import path from "node:path";

export const platform = {
  configDir(): string {
    return path.join(app.getPath("appData"), "Hello");
  },
  async openUrl(url: string): Promise<void> {
    const parsed = new URL(url);
    if (parsed.protocol !== "https:" && parsed.protocol !== "http:") {
      throw new Error("unsupported protocol");
    }
    await shell.openExternal(url);
  },
  notify(title: string, body: string): void {
    if (!Notification.isSupported()) return;
    new Notification({ title, body }).show();
  },
};
```

`app.getPath("appData")` resolves to the correct per-OS location, `shell`
handles URL opening, and `Notification` uses the platform service. Do not
reimplement these with `process.platform` switches and string concatenation;
the library already encodes the per-OS rules.

## Anti-patterns

| Anti-pattern | Why it hurts | Replace with |
| --- | --- | --- |
| `#ifdef` in domain logic | Doubles the logic under test; both branches drift | A port with one implementation per OS |
| Lowest-common-denominator UI | Feels foreign everywhere; users notice | Native shells, or accept a deliberate cross-platform look |
| Path string concatenation | Breaks on separators, drive letters, UNC paths | `Path`, `filepath`, `System.IO.Path`, `pathlib` |
| Treating Windows as POSIX with a different separator | Permissions, processes, signals and locks differ | A platform adapter for each seam |
| Shelling out with interpolated strings | Injection, quoting bugs, spaces in paths | Argument arrays and validated inputs |
| Assuming case-sensitive files | Assets collide on Windows/macOS | Enforce unique case-insensitive names |
| Copying config to the install directory | Read-only prefix, UAC virtualisation, lost on upgrade | Per-user config directory |
| One giant `Platform` interface | Every test fakes forty methods | Small capability interfaces |
| "It compiles for Windows" as support | Runtime, packaging and UI are untested | Run the target platform in CI or a VM |
| Platform checks in the renderer | Renderer is untrusted and sandboxed | Main-process/Rust command with validation |

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| File not found only on Windows | Path built with `/` and a missing drive/escape | Use the platform path API; log the resolved absolute path |
| Two assets overwrite each other | Case-insensitive filesystem | Rename to unique case-insensitive names |
| Subprocess fails when the path has spaces | Shell string built without quoting | Pass an argument array; do not use a shell |
| `Permission denied` on Linux, works on Windows | POSIX mode or ownership; Windows ACLs are different | Set intended mode explicitly; check the parent directory |
| Settings written to `Program Files` | Assumed install dir is writable | User config dir; no admin requirement |
| Notification never appears on Windows | AppUserModelID not registered by a shortcut | Register the AUMID in the installer; match the toast API |
| Tray icon missing on Linux | No StatusNotifier host | Make it optional; use notifications |
| Window tiny on a 4K display | DPI awareness not declared | Declare per-monitor v2 on Windows; use logical units |
| Text garbled in Windows console | Console code page not UTF-8 | Set UTF-8 console mode; avoid legacy APIs |
| Crash on macOS but not Linux | Main-thread UI requirement | Marshal UI work to the main thread |

## Verification

The core can be verified anywhere. The platform adapters cannot.

```bash
# Core tests, no display, no OS-specific code
cargo test -p core
dotnet test tests/Core.Tests

# Compile every target in CI or locally with the toolchain installed
rustup target add x86_64-pc-windows-gnu
cargo check --target x86_64-pc-windows-gnu
dotnet build -f net10.0-windows

# Inspect what the binary actually links against
ldd target/debug/hello            # Linux
dumpbin /dependents hello.exe     # Windows Developer Command Prompt
```

Evidence of support is a run on the target OS: the window opens, the file
dialog returns a path, the notification appears, the settings file lands in the
documented directory, and an uninstall removes the app without removing user
data. A cross-compiled binary that was never executed is a build artifact, not
a supported platform.

## Sources and related pages

Rust conditional compilation is specified in the Rust Reference; Go build
constraints in `go help buildconstraint`; .NET platform-analyzer behaviour in
the .NET SDK documentation; Windows path rules in Microsoft's file-naming
documentation. Toolkit-specific integration is in the platform pages.

Next: `references/platforms/cross-platform/build-and-test-matrix.md` to build and test
each target, `references/platforms/windows/application-frameworks.md` for the Windows
shell, and `references/platforms/linux/desktop-integration.md` for the Linux desktop
contract.

## Related

- `references/platforms/cross-platform/build-and-test-matrix.md` — Cross-platform builds and test matrices
- `references/engineering/method/architecture-selection.md` — Architecture selection: choosing structure from forces
- `references/platforms/linux/desktop-frameworks.md` — Linux desktop frameworks: choosing and using a GUI toolkit

