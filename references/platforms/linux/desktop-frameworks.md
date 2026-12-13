---
title: "Linux desktop frameworks: choosing and using a GUI toolkit"
topic: "platforms/linux/desktop-frameworks"
scope: "Compare GTK4, Qt 6, Kirigami, Iced, egui, Slint, Tauri, Electron, Flutter and Avalonia for Linux desktop work, with setup commands and Wayland constraints"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://docs.gtk.org/gtk4/
  - https://gnome.pages.gitlab.gnome.org/libadwaita/doc/
  - https://doc.qt.io/qt-6/
  - https://develop.kde.org/docs/
  - https://iced.rs/
  - https://slint.dev/docs
  - https://tauri.app/start/
  - https://www.electronjs.org/docs/latest/
  - https://docs.flutter.dev/platform-integration/linux
  - https://docs.avaloniaui.net/
related:
  - references/platforms/linux/desktop-integration.md
  - references/platforms/linux/packaging.md
  - references/languages/rust/rust-gui.md
  - references/platforms/cross-platform/strategy-and-abstraction.md
---

# Linux desktop frameworks

A Linux desktop application is a client of the compositor, the D-Bus session
bus and the XDG specifications, not an owner of the screen. The toolkit you
choose determines how much of that contract it hides, how the app looks under
KDE Plasma and GNOME, whether it works on Wayland without patches, and what
you must ship in the package. This page compares the actively maintained
options and shows the minimum viable setup for each.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model every toolkit implements](#the-model-every-toolkit-implements)
- [GTK 4 and libadwaita](#gtk-4-and-libadwaita)
- [Qt 6, Widgets and Qt Quick](#qt-6-widgets-and-qt-quick)
- [KDE Frameworks and Kirigami](#kde-frameworks-and-kirigami)
- [Rust-native toolkits](#rust-native-toolkits)
- [Webview shells: Tauri and Electron](#webview-shells-tauri-and-electron)
- [Flutter and Avalonia](#flutter-and-avalonia)
- [Comparison](#comparison)
- [Wayland constraints by toolkit](#wayland-constraints-by-toolkit)
- [Choosing by constraint](#choosing-by-constraint)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources and related pages](#sources-and-related-pages)

## When to use this page

- You are starting a Linux desktop application and must pick a toolkit.
- An existing app renders correctly on X11 and breaks on Wayland.
- You need one codebase for Linux and Windows and are weighing native
  toolkits against Qt, Flutter, Tauri or Electron.
- A packaged application fails because a runtime, theme or portal is missing.
- You must decide whether a webview shell is acceptable for the product.

Read `references/platforms/linux/desktop-integration.md` for the desktop-entry, D-Bus,
tray and portal work that every toolkit still requires, and
`references/platforms/linux/packaging.md` for shipping the result. If the real question
is Rust-specific API detail, use `references/languages/rust/rust-gui.md`.

## The model every toolkit implements

All of these frameworks sit on the same four layers:

```text
application code
   |  widgets / declarative UI / HTML
toolkit (GTK, Qt, Iced, Slint, webview)
   |  window, input, rendering, clipboard, IM
display protocol
   |  Wayland (xdg-shell) or X11
compositor (KWin, Mutter, wlroots) + GPU driver
```

Three consequences follow, and they explain most porting bugs:

1. **The client does not position top-level windows on Wayland.** There is no
   `move()` for a normal toplevel. The compositor decides placement. Toolkits
   that expose absolute positioning (`QWidget.move`, Electron `setPosition`)
   either no-op or require the layer-shell protocol, which is not available to
   ordinary applications.
2. **Global input is privileged.** Grabbing a keyboard shortcut system-wide is
   a portal request with user consent on Wayland, not a toolkit call. The same
   applies to screen capture and reading other windows.
3. **The theme is negotiated, not owned.** GTK reads GTK settings and
   libadwaita's named colours; Qt reads its own style plus `qt6ct`/KDE settings.
   An app that hard-codes colours will look wrong in one of the two major
   desktops, and unreadable in high-contrast mode.

Everything a toolkit adds — accessibility bridges, input methods, client-side
decorations, fractional scaling — is implemented against these layers. When a
toolkit claims "Wayland support", ask which of the three consequences it
handles and which it leaves to the application.

## GTK 4 and libadwaita

GTK 4 is the GNOME toolkit: C with GObject, language bindings for Rust, Python,
Vala, JavaScript and others. libadwaita adds the GNOME human-interface widgets
and style: `AdwApplicationWindow`, `AdwHeaderBar`, `AdwPreferencesWindow`,
`AdwToastOverlay`, adaptive breakpoints. If the target is GNOME or a
GNOME-like distribution, this combination produces the most native result with
the least styling work.

Minimum C application:

```c
// main.c
#include <gtk/gtk.h>

static void on_activate(GtkApplication *app, gpointer user_data) {
  (void) user_data;
  GtkWidget *window = gtk_application_window_new(app);
  gtk_window_set_title(GTK_WINDOW(window), "Hello");
  gtk_window_set_default_size(GTK_WINDOW(window), 640, 400);
  gtk_window_set_child(GTK_WINDOW(window), gtk_label_new("Hello, Linux"));
  gtk_window_present(GTK_WINDOW(window));
}

int main(int argc, char **argv) {
  GtkApplication *app =
      gtk_application_new("org.example.Hello", G_APPLICATION_DEFAULT_FLAGS);
  g_signal_connect(app, "activate", G_CALLBACK(on_activate), NULL);
  int status = g_application_run(G_APPLICATION(app), argc, argv);
  g_object_unref(app);
  return status;
}
```

```bash
# Debian/Ubuntu
sudo apt install build-essential libgtk-4-dev
# Fedora
sudo dnf install gcc gtk4-devel
# Arch / CachyOS
sudo pacman -S base-devel gtk4

cc main.c -o hello $(pkg-config --cflags --libs gtk4)
./hello
```

The application ID (`org.example.Hello`) is not decoration. GTK uses it to
register on the session bus, enforce single-instance behaviour, and associate
the window with its `.desktop` file. A mismatched ID is why an app shows a
generic icon in the task manager.

Interface files are XML consumed by `GtkBuilder`. Keeping them out of the C
source lets designers edit them and lets you load them per language:

```xml
<!-- window.ui -->
<interface>
  <object class="GtkApplicationWindow" id="window">
    <property name="default-width">640</property>
    <property name="default-height">400</property>
    <child>
      <object class="GtkLabel" id="label">
        <property name="label">Hello, Linux</property>
      </object>
    </child>
  </object>
</interface>
```

```c
GtkWidget *window = GTK_WIDGET(gtk_builder_get_object(builder, "window"));
```

Settings belong in GSettings, not in files next to the binary. A schema is
compiled at build time:

```xml
<!-- org.example.Hello.gschema.xml -->
<schemalist>
  <schema id="org.example.Hello" path="/org/example/Hello/">
    <key name="window-width" type="i">
      <default>640</default>
    </key>
  </schema>
</schemalist>
```

```bash
glib-compile-schemas gschemas/
gsettings get org.example.Hello window-width
```

Bindings: `gtk4-rs` is mature and tracks GTK 4 closely; PyGObject is the
practical Python route and is what most GNOME applications use; `gtk4` in Vala
compiles to C. Accessibility comes through the GTK accessibility bridge
(AT-SPI on the session bus), so native widgets are exposed to Orca without
extra work. Custom-drawn widgets are not — they need an accessibility
implementation of their own.

## Qt 6, Widgets and Qt Quick

Qt 6 is a complete application framework: widgets, declarative QML, networking,
SQL, multimedia, 3D. It targets Linux, Windows, macOS, Android, iOS and
embedded systems from one source tree, which is why it dominates commercial
cross-platform desktop software. Licensing matters before architecture:
LGPLv3/GPLv3 for the open-source build, commercial for the rest. Static linking
and some modules are commercial-only; check before promising a static binary.

Widgets are the native-desktop choice: dense, keyboard-driven, accessible, and
stable over decades. Qt Quick/QML is the choice for fluid, animated or
touch-oriented interfaces, and it can embed widgets. Do not mix the two without
a reason; the integration points are narrow.

```cmake
# CMakeLists.txt
cmake_minimum_required(VERSION 3.21)
project(hello LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 REQUIRED COMPONENTS Widgets)
qt_standard_project_setup()

qt_add_executable(hello main.cpp)
target_link_libraries(hello PRIVATE Qt6::Widgets)
```

```cpp
// main.cpp
#include <QApplication>
#include <QLabel>

int main(int argc, char **argv) {
  QApplication app(argc, argv);
  QLabel label("Hello, Qt");
  label.resize(320, 120);
  label.show();
  return app.exec();
}
```

```bash
# Debian/Ubuntu
sudo apt install build-essential cmake ninja-build qt6-base-dev
# Fedora
sudo dnf install gcc-c++ cmake ninja-build qt6-qtbase-devel
# Arch / CachyOS
sudo pacman -S base-devel cmake ninja qt6-base

cmake -S . -B build -G Ninja
cmake --build build
./build/hello
```

Qt's signal/slot mechanism is type-checked at compile time with the modern
syntax. Prefer it over string-based `SIGNAL`/`SLOT` macros, which fail at
runtime:

```cpp
connect(button, &QPushButton::clicked, this, &MainWindow::save);
```

For QML, the build target is `qt_add_qml_module`, and the entry point is a
`QQmlApplicationEngine`. Keep QML free of business logic; expose C++ objects
with `Q_PROPERTY` and `Q_INVOKABLE`, and test the C++ side without a GUI.

Deployment is where Qt projects fail. On Linux, ship the Qt libraries you use
with an AppImage or Flatpak, or depend on the distribution's Qt and accept that
its version is the floor. `linuxdeploy` with the Qt plugin collects libraries
and plugins; missing platform plugins produce the classic
`qt.qpa.plugin: Could not load the Qt platform plugin "xcb"` at startup.

## KDE Frameworks and Kirigami

KDE Frameworks are libraries layered on Qt: `KConfig` for settings, `KIO` for
network-transparent file access, `KNotification`, `KStatusNotifierItem`,
`KGlobalAccel`, `KAboutData`. They are the natural choice for an application
that must feel native on Plasma, and they work under GNOME with the appropriate
theme.

Kirigami is the KDE UI framework for convergent applications: a Qt Quick-based
component set that adapts from phone to desktop and uses Plasma's styling. A
Kirigami app is still a Qt app; the build uses CMake with
`find_package(KF6 REQUIRED COMPONENTS KirigamiAddons)` and an
`ECM`-based `KDEInstallDirs` layout. Read the KDE developer documentation for
the current `KF6` module names; they changed from `KF5` and old tutorials mix
the two.

The Plasma integration that users notice is not the widget set: it is the
`.desktop` file's `X-KDE-FormFactor`, the correct `StartupWMClass`, KIO-aware
file dialogs, and the global menu. Those are covered in
`references/platforms/linux/desktop-integration.md`.

## Rust-native toolkits

Rust has bindings to GTK and Qt, plus toolkits written in Rust. The bindings
give the most native result; the native toolkits give a single dependency
story and predictable rendering.

| Toolkit | Model | Strengths | Costs |
| --- | --- | --- | --- |
| `gtk4-rs` | Retained widgets, GObject | Native GNOME look, accessibility, mature | C library dependency, GObject concepts leak |
| `cxx-qt` | Qt 6 bindings | Full Qt, QML, cross-platform | C++ toolchain, Qt licensing |
| Iced | Elm-style retained state | Pure Rust, simple mental model, GPU rendering | Smaller widget set, accessibility weaker than GTK |
| egui | Immediate mode | Fast to build tools and debuggers, easy custom painting | Not a native look, text input/IME limits, redraw cost |
| Slint | Declarative DSL | Small binaries, embedded and desktop, good tooling | Younger ecosystem, licence depends on use |
| Dioxus | React-like, webview or native renderer | Familiar component model, desktop and web | Desktop maturity varies by renderer |
| Floem | Reactive, GPU | Fine control, used by Lapce | Small community, API churn |

Choose GTK bindings when the product is a GNOME application; choose Iced or
Slint when a self-contained Rust binary matters more than native widgets;
choose egui for internal tools, inspectors and overlays where iteration speed
beats visual fidelity. Details and code: `references/languages/rust/rust-gui.md`.

## Webview shells: Tauri and Electron

Both wrap a web UI in a native window. The difference is what they ship:

- **Electron** bundles Chromium and Node.js. You get identical rendering on
  every OS, full Node APIs in the main process, and a large download. The
  security model is yours to enforce: disable `nodeIntegration`, enable
  `contextIsolation`, expose a narrow `contextBridge`, validate every IPC
  message, and keep the renderer on a strict CSP.
- **Tauri 2** uses the system webview (WebKitGTK on Linux, WebView2 on Windows,
  WKWebView on macOS) with a Rust core. The binary is much smaller, but
  rendering differs by platform and WebKitGTK bugs become your bugs. Tauri 2's
  capability system gates which commands the frontend may call; treat the
  generated capability files as security policy, not boilerplate.

Tauri setup, in outline:

```bash
# Requires Rust, Node and the platform webview development packages.
# Debian/Ubuntu: sudo apt install libwebkit2gtk-4.1-dev build-essential curl wget file libxdo-dev libssl-dev libayatana-appindicator3-dev librsvg2-dev
cargo install tauri-cli --version "^2" --locked
cargo tauri init          # answer the prompts; creates src-tauri/
cargo tauri dev
cargo tauri build         # produces deb/rpm/AppImage on Linux
```

The frontend is any web stack; the Rust side exposes `#[tauri::command]`
functions. Keep privileged work (filesystem, shell, network credentials) in
Rust commands with explicit path validation, never in the renderer.

Electron's cost is real but so is its consistency: if pixel-identical UI across
Windows, macOS and Linux is a product requirement and the team already writes
web code, Electron is a rational choice. If the app must start in 200 ms or fit
on a 100 MB installer target, it is not.

## Flutter and Avalonia

**Flutter** renders with its own engine (Skia/Impeller) and draws every pixel.
On Linux it embeds into a GTK window, uses GTK for file dialogs and input
methods through the platform channel, and ships its engine with the app. It is
the strongest option for one UI across Android, iOS, Windows, macOS, Linux and
web, at the cost of a non-native look and a large runtime. Linux desktop support
is stable but less exercised than mobile; test tray, notifications and
accessibility explicitly.

**Avalonia** is a .NET XAML framework with its own renderer, targeting Windows,
Linux, macOS, iOS, Android and web. It is the practical route for a C# team
that needs Linux without rewriting in GTK or Qt. XAML and MVVM knowledge
transfers from WPF; platform integration (tray, notifications, file dialogs)
comes through separate packages, and Linux behaviour depends on X11/Wayland
support in the current release.

## Comparison

| Toolkit | Primary languages | Rendering | Licence | Look on Plasma/GNOME | Wayland | Accessibility | Cross-platform |
| --- | --- | --- | --- | --- | --- | --- | --- |
| GTK 4 + libadwaita | C, Rust, Python, Vala | GTK renderer (GSK) | LGPL | Native GNOME, themed on Plasma | Native | Strong (AT-SPI) | Linux/BSD mainly; macOS/Windows unofficial |
| Qt 6 Widgets | C++, Python, Rust bindings | Native widgets | LGPLv3/GPL/commercial | Native Qt, Breeze on Plasma | Native | Strong | Linux, Windows, macOS, embedded |
| Qt Quick/QML | QML + C++ | Scene graph | same as Qt | Native Qt | Native | Good | same as Qt |
| Kirigami | QML + C++ | Qt Quick | LGPL | Native Plasma | Native | Good | Linux, Android |
| Iced | Rust | GPU (wgpu) | MIT | Custom | Yes | Limited | Linux, Windows, macOS, web |
| egui | Rust | GPU (wgpu/glow) | MIT/Apache | Custom | Yes | Limited | Linux, Windows, macOS, web |
| Slint | Slint DSL + Rust/C++/JS | GPU or software | GPL/commercial/royalty-free | Custom | Yes | Growing | Linux, Windows, macOS, embedded |
| Tauri 2 | Rust + web | System webview | MIT/Apache | Web UI | Yes | Web semantics | Linux, Windows, macOS, mobile |
| Electron | JS/TS + web | Bundled Chromium | MIT | Web UI | Yes | Web semantics | Linux, Windows, macOS |
| Flutter | Dart | Impeller/Skia | BSD | Custom | Yes | Improving | Linux, Windows, macOS, mobile, web |
| Avalonia | C#/XAML | Skia | MIT | Custom | Yes | Improving | Linux, Windows, macOS, mobile, web |

"Accessibility strong" means native widgets expose roles, names and actions
through the platform bridge. Webview and custom-rendered toolkits expose what
the web layer or the toolkit implements; verify with Orca or Accerciser rather
than assuming.

## Wayland constraints by toolkit

| Capability | GTK 4 | Qt 6 | Electron/Tauri | Iced/egui/Slint |
| --- | --- | --- | --- | --- |
| Toplevel placement | Compositor decides | Compositor decides | Compositor decides | Compositor decides |
| Client-side decorations | Default | Configurable | Web UI decides | Toolkit-specific |
| Global shortcuts | Portal or compositor | `KGlobalAccel` on Plasma, portal elsewhere | Portal/global-shortcuts plugin | Usually unsupported |
| Screen capture | Portal (PipeWire) | Portal | Portal via desktopCapturer | Not built in |
| Tray icon | SNI via libayatana/GTK | `QSystemTrayIcon` (SNI) | Tray API, SNI backend | Often unsupported |
| Fractional scaling | Supported in GTK 4 | Supported in Qt 6 | Chromium/WebKit dependent | Toolkit-specific |
| Input methods (IME) | Through GTK IM context | Through Qt platform input context | Webview dependent | Common weak point |
| Absolute positioning | Not for toplevels | Not for toplevels | Not for toplevels | Not for toplevels |

If the application depends on any "unsupported" row, that is an architectural
constraint, not a bug to fix later. Layer-shell, for example, is for panels and
overlays, and ordinary apps should not use it.

## Choosing by constraint

| Constraint | Start with | Why |
| --- | --- | --- |
| Must look native on GNOME | GTK 4 + libadwaita | Same widgets, settings and accessibility stack |
| Must look native on Plasma | Qt 6 Widgets or Kirigami | Breeze style, KIO, KGlobalAccel |
| One UI on Linux and Windows, C++ team | Qt 6 | Mature cross-platform, one event model |
| One UI on Linux and Windows, web team | Tauri or Electron | Reuse the frontend; choose by size vs consistency |
| C# product that must run on Linux | Avalonia | XAML/MVVM reuse without WPF dependency |
| Small, fast, self-contained Rust tool | Iced, Slint or egui | No C toolkit dependency, static-ish binary |
| Embedded or kiosk-style UI | Slint or Qt for Device Creation | Declarative UI, constrained rendering |
| Rapid internal tool with custom visuals | egui | Immediate mode, easy drawing, fast iteration |
| Maximum accessibility as a requirement | GTK 4 or Qt | Native AT-SPI bridges, tested widgets |

Do not pick a toolkit because a screenshot looked good. Check: the file dialog
under the target desktop, the tray under GNOME (often absent), the
high-contrast theme, a 200% display, a non-Latin input method, and the
installer size. Those five checks eliminate most wrong choices.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `Failed to load module canberra-gtk-module` | Optional GTK sound module missing | Install the distribution package; harmless if sound is unused |
| Blank window under Wayland, works under X11 | App forces X11 backend or uses a protocol the compositor lacks | Run with `GDK_BACKEND=wayland` (GTK) or `QT_QPA_PLATFORM=wayland` (Qt) to see the real error |
| `qt.qpa.plugin: could not load the "xcb" plugin` | Qt platform plugins not shipped | Bundle `platforms/libqxcb.so` or use the distribution Qt |
| App icon generic in taskbar | `StartupWMClass` or application ID mismatch | Set the same ID in code and `.desktop`; inspect with `xprop WM_CLASS` on X11 |
| Tray icon missing on GNOME | GNOME does not show SNI without an extension | Use notifications or document the requirement |
| Global shortcut silently does nothing on Wayland | X11 grab attempted | Use the GlobalShortcuts portal with user consent |
| Blurry UI at 125% or 150% | Toolkit scaling mode mismatch | GTK 4 handles fractional scale; for Qt set `QT_SCALE_FACTOR` only as a diagnostic |
| Dialog opens behind the window | Parent not set | Pass the parent window to the dialog constructor |
| App crashes at startup only in Flatpak | Sandbox blocks a path or bus name | Check `flatpak run --log-session-bus` and add the narrowest permission |
| Fonts differ between desktops | Hard-coded family or size | Use system font settings and relative sizes |

## Verification

Run these on each target desktop, not only on the development machine:

```bash
# Toolkit and protocol actually in use
echo "$XDG_SESSION_TYPE"          # wayland or x11
loginctl show-session "$XDG_SESSION_ID" -p Type

# GTK: list available backends and settings
GDK_BACKEND=wayland ./hello
gsettings list-recursively org.gnome.desktop.interface | head

# Qt: which platform plugin loaded
QT_DEBUG_PLUGINS=1 ./hello 2>&1 | grep -i "loaded\|platform"

# Window class and desktop association (X11)
xprop WM_CLASS
xdg-mime query default text/plain

# Accessibility tree (AT-SPI)
accerciser   # or: busctl --user list | grep a11y
```

Observable success: the window appears with the expected decoration, the
application ID matches the `.desktop` file, the icon resolves, keyboard
navigation reaches every control, and the same build starts under both a
Wayland and an X11 session. A build that only ran under XWayland is not
evidence of Wayland support.

## Sources and related pages

Canonical documentation: GTK 4 API reference and libadwaita documentation; Qt 6
reference and deployment guide; KDE developer documentation; the project sites
for Iced, Slint, Tauri, Electron, Flutter Linux and Avalonia. Version-sensitive
details (runtime branches, plugin names, packaging flags) were not re-verified
here; check the documentation for the version the project resolves.

Next: `references/platforms/linux/desktop-integration.md` for the desktop contract,
`references/platforms/linux/packaging.md` for shipping, and
`references/platforms/cross-platform/strategy-and-abstraction.md` when the same product
must also run on Windows.

## Related

- `references/platforms/linux/desktop-integration.md` — Linux desktop integration: the contract behind a native application
- `references/platforms/linux/packaging.md` — Linux packaging: from build output to installable software
- `references/languages/rust/rust-gui.md` — Rust GUI frameworks: GTK4, Qt, Slint, Iced, egui, Tauri and Dioxus

