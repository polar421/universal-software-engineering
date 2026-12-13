---
title: "Windows application frameworks"
topic: "platforms/windows/application-frameworks"
scope: "Choosing and building Windows desktop apps across Win32, WinUI 3, WPF, WinForms, MAUI, Avalonia, Qt, Electron, Tauri and Flutter"
status: researched
last_verified: 2026-12-04
confidence: medium
sources:
  - https://learn.microsoft.com/en-us/windows/apps/
  - https://learn.microsoft.com/en-us/dotnet/desktop/wpf/
  - https://learn.microsoft.com/en-us/dotnet/maui/
  - https://docs.avaloniaui.net/
  - https://doc.qt.io/qt-6/
  - https://www.electronjs.org/docs/latest/
  - https://v2.tauri.app/
  - https://docs.flutter.dev/platform-integration/windows
related:
  - references/platforms/windows/windows.md
  - references/platforms/windows/packaging-distribution.md
  - references/platforms/linux/desktop-frameworks.md
---

# Windows application frameworks

Windows desktop development has more viable frameworks than any other platform:
three generations of Microsoft UI stacks, two mature cross-platform .NET stacks,
three web-technology shells, and native toolkits that predate all of them. The
choice is decided by distribution requirements, accessibility, binary size,
team language and whether Linux/macOS are real targets — not by which framework
has the nicest sample gallery.

Use this page to choose a framework, understand its packaging consequences, and
avoid the integration mistakes specific to each. For the underlying OS services
(registry, services, DLLs, COM, permissions) read `operating-systems/windows.md`.
For installers, MSIX and signing read `windows/packaging-distribution.md`.

## Contents

- [Decision table](#decision-table)
- [The Microsoft stacks](#the-microsoft-stacks)
- [Cross-platform .NET](#cross-platform-net)
- [Native and web-technology shells](#native-and-web-technology-shells)
- [Comparison](#comparison)
- [Windows shell integration](#windows-shell-integration)
- [Services and background apps](#services-and-background-apps)
- [Worked examples](#worked-examples)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources and further reading](#sources-and-further-reading)

## Decision table

| Constraint | First choice | Reason |
| --- | --- | --- |
| Windows-only, deepest shell/OS integration | WinUI 3 or WPF | First-party APIs, packaging, accessibility |
| Windows-only internal tool, fastest delivery | WinForms | Designer, data binding, minimal ceremony |
| Windows-only, existing .NET team, rich desktop | WPF | Mature ecosystem, MVVM, XAML |
| Windows + Linux + macOS, .NET team | Avalonia | XAML-like, Skia rendering, single codebase |
| Windows + Linux, C++ team, native performance | Qt 6 | Mature widgets and QML, broad platform support |
| Web team, rich UI, acceptable size | Electron or Tauri | Web UI, different memory/size trade-offs |
| Small binary, Rust core, web UI | Tauri 2 | System webview, Rust backend, capability model |
| Mobile plus desktop from one codebase | Flutter or .NET MAUI | Shared UI and platform channels |
| Legacy Win32 codebase | Stay on Win32/MFC, wrap incrementally | Rewriting the shell is rarely the task |
| Accessibility is a hard requirement | WinUI 3, WPF, WinForms, Qt | Mature UIA support; verify per control |

## The Microsoft stacks

### Win32

The original API. Every other Windows framework ultimately calls it. Use it for
shell extensions, tray utilities, installers, launchers and code that must not
depend on a runtime. It is verbose, has no data binding, and requires manual DPI,
theming and accessibility work, but it starts instantly and ships in hundreds of
kilobytes.

### WinUI 3 / Windows App SDK

WinUI 3 is the current first-party XAML UI stack, delivered through the Windows
App SDK rather than the OS. It supports packaged (MSIX) and unpackaged apps,
Fluent styling, Mica/acrylic materials, and modern input.

```xml
<!-- App.xaml -->
<Application
    x:Class="MyApp.App"
    xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
    xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Application.Resources>
    <ResourceDictionary>
      <ResourceDictionary.MergedDictionaries>
        <XamlControlsResources xmlns="using:Microsoft.UI.Xaml.Controls" />
      </ResourceDictionary.MergedDictionaries>
    </ResourceDictionary>
  </Application.Resources>
</Application>
```

Operational facts that decide projects:

- **Windows App SDK runtime dependency.** Packaged apps declare the dependency in
  the MSIX manifest. Unpackaged apps need the runtime installed or must use the
  self-contained deployment option; without it, startup fails with a missing
  runtime error. Set `<WindowsPackageType>None</WindowsPackageType>` and use the
  bootstrapper for unpackaged builds.
- **Minimum OS.** WinUI 3 targets Windows 10 version 1809 and later according to
  Microsoft's current documentation; confirm the current support matrix for the
  Windows App SDK release you pin.
- **Packaging is not optional in practice.** Some capabilities and identity
  features assume MSIX. Decide packaged vs unpackaged before writing the app,
  because it affects updates, file associations and startup.
- **XAML compilation and trimming.** .NET Native is gone; Native AOT support in
  WinUI 3 is limited by XAML/reflection. Check before promising a trimmed binary.

```xml
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>WinExe</OutputType>
    <TargetFramework>net10.0-windows10.0.19041.0</TargetFramework>
    <TargetPlatformMinVersion>10.0.17763.0</TargetPlatformMinVersion>
    <UseWinUI>true</UseWinUI>
    <WindowsPackageType>None</WindowsPackageType>
    <EnableMsixTooling>true</EnableMsixTooling>
    <Nullable>enable</Nullable>
  </PropertyGroup>
  <ItemGroup>
    <PackageReference Include="Microsoft.WindowsAppSDK" Version="$(WindowsAppSdkVersion)" />
  </ItemGroup>
</Project>
```

Set `WindowsAppSdkVersion` to the current stable release from NuGet; do not copy
a version from an old tutorial.

### WPF

WPF is mature, Windows-only, and still the best fit for complex data-centric
desktop applications on .NET. It renders through DirectX, supports resolution
independence, templating, data binding and MVVM, and has a large control
ecosystem.

```xml
<!-- MainWindow.xaml -->
<Window x:Class="MyApp.MainWindow"
        xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="MyApp" Height="600" Width="900">
  <DockPanel>
    <StackPanel DockPanel.Dock="Top" Orientation="Horizontal" Margin="12">
      <TextBox Text="{Binding Query, UpdateSourceTrigger=PropertyChanged}"
               Width="320" Margin="0,0,8,0" />
      <Button Content="Search" Command="{Binding SearchCommand}" />
    </StackPanel>
    <ListBox ItemsSource="{Binding Results}" DisplayMemberPath="Name" />
  </DockPanel>
</Window>
```

```xml
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>WinExe</OutputType>
    <TargetFramework>net10.0-windows</TargetFramework>
    <UseWPF>true</UseWPF>
    <Nullable>enable</Nullable>
  </PropertyGroup>
</Project>
```

Use `INotifyPropertyChanged` or the CommunityToolkit.Mvvm source generators;
manual property-change plumbing is where WPF codebases rot. For per-monitor DPI,
WPF on modern .NET handles it better than .NET Framework but custom windows and
WinForms interop still need attention.

### WinForms

WinForms is the fastest route to a functional internal tool. The designer,
`BindingSource`, `DataGridView` and native controls are hard to beat for CRUD
forms. It is not a good choice for custom-drawn, animation-heavy or
high-DPI-perfect interfaces, although .NET 8+ improved scaling considerably.

```csharp
ApplicationConfiguration.Initialize();
Application.Run(new MainForm());
```

`ApplicationConfiguration.Initialize()` applies the generated high-DPI and
default-font settings. Keep business logic out of the form class; WinForms makes
it easy to write an app that cannot be tested.

### .NET MAUI

MAUI is the successor to Xamarin.Forms: one XAML UI for Windows, Android, iOS and
macOS. On Windows it renders through WinUI 3. Use it when mobile and desktop must
share UI and the UI is not deeply platform-specific. Expect to write handlers and
platform code for controls that do not map cleanly, and verify each target
separately — a MAUI app that builds for Windows is not evidence that the Android
build works.

```bash
dotnet workload install maui
dotnet new maui -n MyApp
dotnet build -f net10.0-windows10.0.19041.0
```

## Cross-platform .NET

### Avalonia

Avalonia is a mature, MIT-licensed, XAML-inspired UI framework rendering through
Skia. It targets Windows, Linux, macOS and mobile, and is the usual choice when a
WPF team needs Linux support without rewriting in Qt or Electron.

```bash
dotnet new install Avalonia.Templates
dotnet new avalonia.mvvm -n MyApp
dotnet run
```

Avalonia's styling system differs from WPF (selectors, `Style` blocks, control
themes), so porting XAML is not a copy-paste. Its Linux support includes X11 and
Wayland; test both, and test under the desktop environment your users actually
run.

## Native and web-technology shells

### Qt 6

Qt offers Widgets (classic desktop controls) and Qt Quick/QML (declarative,
GPU-accelerated, animation-friendly). It is C++ with bindings for Python and
Rust, licensed under LGPL/GPL or commercially. Qt is the strongest choice for
complex native cross-platform desktop software that must also look native.

```cmake
cmake_minimum_required(VERSION 3.21)
project(MyApp LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
find_package(Qt6 REQUIRED COMPONENTS Widgets)
qt_standard_project_setup()
qt_add_executable(MyApp main.cpp mainwindow.cpp)
target_link_libraries(MyApp PRIVATE Qt6::Widgets)
```

Deployment on Windows copies the platform plugins and runtime with
`windeployqt`. Missing `platforms/qwindows.dll` produces the classic "This
application failed to start because no Qt platform plugin could be initialized".

### Electron

Electron bundles Chromium and Node.js. The main process owns windows and OS
integration; renderer processes run the web UI; a preload script bridges them
with `contextBridge`.

```javascript
// main.js
const { app, BrowserWindow } = require('electron');
const path = require('node:path');

function createWindow() {
  const win = new BrowserWindow({
    width: 1200,
    height: 800,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
    },
  });
  win.loadFile('index.html');
}

app.whenReady().then(createWindow);
app.on('window-all-closed', () => app.quit());
```

Never enable `nodeIntegration` in a renderer that loads remote content. Expose a
narrow API in the preload instead. Budget for 100+ MB installers, higher memory
use and slower cold start than native frameworks; Electron's strength is UI
velocity and a single codebase across all three desktop platforms.

### Tauri 2

Tauri pairs a Rust backend with the operating system's webview (WebView2 on
Windows, WebKitGTK on Linux, WKWebView on macOS). It produces much smaller
binaries than Electron and exposes OS capabilities through a permission model.

```json
{
  "productName": "MyApp",
  "version": "1.0.0",
  "identifier": "com.example.myapp",
  "build": { "frontendDist": "../dist" },
  "app": {
    "windows": [{ "title": "MyApp", "width": 1000, "height": 700 }]
  },
  "bundle": {
    "active": true,
    "targets": ["msi", "nsis"],
    "icon": ["icons/icon.ico"]
  }
}
```

Windows requires the WebView2 runtime. It is present on current Windows 10/11
installations in most cases, but not guaranteed on older or stripped images; the
installer can embed the bootstrapper. Capabilities and permissions are declared
per window and command — do not grant broad filesystem or shell access by
default.

### Flutter

Flutter renders its own UI with Dart. Windows desktop support is stable, and the
same code can target Android, iOS, Linux, macOS and web. It is a good fit when a
custom, consistent design matters more than native control fidelity; plugin
coverage for Windows-specific shell features is thinner than for the Microsoft
stacks.

```bash
flutter config --enable-windows-desktop
flutter create --platforms=windows .
flutter run -d windows
flutter build windows --release
```

## Comparison

| Framework | Language | Rendering | Licence | Windows target | Linux | macOS | Typical installer size | Accessibility |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Win32 | C/C++ | GDI/Direct2D | SDK | All supported Windows | No | No | Tiny | Manual, full control |
| WinUI 3 | C#, C++ | DirectX/XAML | MIT | Windows 10 1809+ | No | No | Medium | Good (UIA) |
| WPF | C#, F# | DirectX | MIT | Windows only | No | No | Medium | Good (UIA) |
| WinForms | C#, VB.NET | GDI+ | MIT | Windows only | No | No | Small–medium | Good, legacy patterns |
| MAUI | C# | Native per platform | MIT | Windows 10 1809+ | No | Yes (Mac Catalyst) | Medium | Platform-dependent |
| Avalonia | C# | Skia | MIT | Windows 7+ (verify) | Yes | Yes | Medium | Improving |
| Qt 6 | C++, Python, Rust | Raster/GPU | LGPL/GPL/commercial | Windows 10+ | Yes | Yes | Medium–large | Good |
| Electron | JS/TS | Chromium | MIT | Windows 10+ | Yes | Yes | Large | Web a11y |
| Tauri 2 | Rust + JS/TS | System webview | MIT/Apache-2.0 | Windows 7+ (WebView2 limits) | Yes | Yes | Small | Web a11y |
| Flutter | Dart | Impeller/Skia | BSD-3 | Windows 10+ | Yes | Yes | Medium | Improving, semantics tree |

Sizes are qualitative because they depend on runtime, assets and trimming. Do not
quote a number without measuring your own build.

## Windows shell integration

These features are what make a desktop app feel installed rather than merely
present. Each framework exposes them differently.

| Feature | Mechanism | Notes |
| --- | --- | --- |
| System tray | `Shell_NotifyIcon` / WinForms `NotifyIcon` / framework tray API | Use a context menu; provide an exit item |
| Toast notification | Windows App SDK `AppNotificationManager`, WinRT toast XML | Requires an AppUserModelID for unpackaged apps |
| File association | MSIX manifest extension, or `HKCU\Software\Classes` | Per-user registration avoids elevation |
| Protocol handler | MSIX `uap:Protocol`, or registry `URL Protocol` | Validate every URL argument |
| Jump list | `ICustomDestinationList` | Recent files and tasks |
| Single instance | Named mutex or named pipe | Activate the existing window instead of starting a second process |
| Start at login | `Run` key, Startup folder, or Task Scheduler | Make it opt-in and visible in settings |
| Dark mode | Read `AppsUseLightTheme`, honour high contrast | Framework theme APIs vary |
| DPI | Per-monitor v2 manifest + framework support | Test at 100%, 150%, 200% and mixed monitors |

A named mutex for single-instance behaviour:

```csharp
using var mutex = new Mutex(initiallyOwned: true, @"Global\Example.MyApp",
                            out bool createdNew);
if (!createdNew) {
    // Signal the running instance and exit.
    return;
}
Application.Run(new MainForm());
```

Toast notifications from an unpackaged WinUI/WPF app need a registered
AppUserModelID; without it, the notification silently does not appear. Packaged
MSIX apps get identity automatically.

## Services and background apps

| Need | Use | Why |
| --- | --- | --- |
| Work before login, no UI | Windows service | Runs in session 0 under a service account |
| Tray icon and occasional background work | Tray application + startup entry | Lives in the user session, can show UI |
| Periodic maintenance | Task Scheduler | Handles missed runs, credentials and idle conditions |
| Long-running per-user sync | Tray app plus a service broker | UI and privileges are separated |

A service cannot show UI or reliably interact with the logged-in user. If a
background component must notify the user, run a per-user agent and communicate
over a named pipe or local socket. Do not run a service as `LocalSystem` merely
because it makes file access easy; grant the minimum ACLs instead.

## Worked examples

### Tray application with WinForms

```csharp
using var icon = new NotifyIcon
{
    Icon = SystemIcons.Application,
    Text = "MyApp",
    Visible = true,
    ContextMenuStrip = new ContextMenuStrip
    {
        Items = { new ToolStripMenuItem("Exit", null, (_, _) => Application.Exit()) }
    }
};
Application.Run();
icon.Visible = false;
```

### Packaged vs unpackaged decision

```text
Need Store distribution, automatic updates, clean uninstall,
file associations without elevation?        -> MSIX (packaged)
Need a Windows service, driver, or shell extension? -> MSI/EXE + service
Need to run from a USB stick with no install?        -> portable EXE
Need per-user install without admin rights?          -> MSIX or per-user EXE
```

The packaging choice constrains the framework: WinUI 3 unpackaged needs the
bootstrapper, Tauri needs WebView2, Electron can ship everything, and MSIX cannot
install a Windows service by itself.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| WinUI app fails at startup with a runtime error | Windows App SDK runtime missing (unpackaged) | Install the runtime or use self-contained deployment |
| "No Qt platform plugin could be initialized" | `platforms/qwindows.dll` not deployed | Run `windeployqt`, ship the plugin directory |
| WPF window is blurry on a secondary monitor | DPI awareness or manifest missing | Per-monitor v2 manifest, update custom rendering |
| Toast notification never appears | No AppUserModelID for unpackaged app | Register an AUMID or package as MSIX |
| Electron app has remote code execution risk | `nodeIntegration: true`, no context isolation | Preload + `contextBridge`, keep sandbox on |
| Tauri command works in dev, not installed | Capability/permission not granted in production config | Declare the permission; rebuild the bundle |
| App launches a second copy instead of focusing | No single-instance guard | Named mutex or pipe, activate existing window |
| Installer works for admin, fails for standard user | Per-machine paths and HKLM writes | Per-user install or elevate only the installer |
| Flutter Windows build misses a plugin | Plugin lacks Windows implementation | Check platform support before adopting the plugin |
| MAUI build fails after clone | Workloads not installed | `dotnet workload restore` |

## Verification

```powershell
dotnet --list-sdks
dotnet build -c Release
dotnet publish -c Release -r win-x64 --self-contained false
```

Then, on a clean Windows VM without SDKs:

1. Install using the actual artifact, not `dotnet run`.
2. Launch as a standard user; confirm the app does not request elevation.
3. Resize and move the window across 100% and 150% displays.
4. Toggle dark mode and high contrast.
5. Navigate the main flows with Narrator and Keyboard only.
6. Uninstall and confirm no orphaned files, services or registry keys.
7. Check Event Viewer for application errors.

Compiling and launching on the build machine is necessary but not sufficient;
the failures above appear on machines that lack the SDK, the runtime, or the
developer's per-user state.

## Sources and further reading

- Microsoft Learn, *Windows app development*: https://learn.microsoft.com/en-us/windows/apps/
- Microsoft Learn, *WPF documentation*: https://learn.microsoft.com/en-us/dotnet/desktop/wpf/
- Microsoft Learn, *.NET MAUI documentation*: https://learn.microsoft.com/en-us/dotnet/maui/
- Avalonia documentation: https://docs.avaloniaui.net/
- Qt 6 documentation: https://doc.qt.io/qt-6/
- Electron documentation: https://www.electronjs.org/docs/latest/
- Tauri 2 documentation: https://v2.tauri.app/
- Flutter Windows platform integration: https://docs.flutter.dev/platform-integration/windows

## Related

- `operating-systems/windows.md` — services, registry, COM, DLLs and permissions
  behind every framework on this page.
- `windows/packaging-distribution.md` — turning the chosen framework into an
  installer users can actually run.
- `linux/desktop-frameworks.md` — the same decision problem for Linux, with GTK,
  Kirigami and Wayland constraints.
