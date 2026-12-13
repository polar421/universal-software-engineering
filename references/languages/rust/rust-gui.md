---
title: "Rust GUI frameworks: GTK4, Qt, Slint, Iced, egui, Tauri and Dioxus"
topic: "languages/rust/rust-gui"
scope: "How to choose a Rust desktop UI stack, with working examples, platform behaviour, packaging and accessibility trade-offs"
status: researched
last_verified: 2026-12-05
confidence: medium
sources:
  - https://gtk-rs.org/gtk4-rs/stable/latest/book/
  - https://gnome.pages.gitlab.gnome.org/libadwaita/doc/1-latest/
  - https://doc.qt.io/qt-6/
  - https://iced.rs/
  - https://github.com/emilk/egui
  - https://slint.dev/
  - https://v2.tauri.app/
  - https://dioxuslabs.com/learn/0.7/
  - https://github.com/lapce/floem
related:
  - references/languages/rust/rust.md
  - references/platforms/linux/desktop-frameworks.md
  - references/platforms/linux/desktop-integration.md
  - references/platforms/windows/application-frameworks.md
---

# Rust GUI frameworks

Rust has no single blessed GUI toolkit. The choice is really a choice of UI
architecture: native widgets through a C library, a Rust-native retained or
immediate-mode renderer, or a web front end with a Rust backend. Each has a
different answer for accessibility, binary size, platform fidelity and how much
of the UI can be written in Rust.

This page compares the actively maintained options, shows a minimal working
application in the three most common shapes, and states where Rust is the wrong
choice for a desktop product.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Four architectures](#four-architectures)
- [Framework profiles](#framework-profiles)
- [GTK4 and libadwaita](#gtk4-and-libadwaita)
- [Qt 6 from Rust](#qt-6-from-rust)
- [Slint](#slint)
- [Iced](#iced)
- [egui](#egui)
- [Tauri 2](#tauri-2)
- [Dioxus and Floem](#dioxus-and-floem)
- [Comparison](#comparison)
- [Choose by constraint](#choose-by-constraint)
- [Platform notes](#platform-notes)
- [Packaging](#packaging)
- [Accessibility and internationalisation](#accessibility-and-internationalisation)
- [Pitfalls](#pitfalls)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Starting a Linux or cross-platform desktop application in Rust.
- Deciding whether to wrap an existing GTK or Qt application or build a custom
  renderer.
- A UI stalls, renders blurry on HiDPI, or fails only on Wayland.
- Packaging a Rust GUI as a Flatpak, MSI or macOS bundle.
- Read `references/platforms/linux/desktop-frameworks.md` for the C/C++/Python side of the
  same decision, and `references/platforms/windows/application-frameworks.md` for
  Windows-first options.

## Four architectures

| Architecture | Examples | What you get | What you pay |
| --- | --- | --- | --- |
| Native widgets via C libraries | GTK4, Qt 6 | Platform integration, accessibility, mature widgets | C ABI, system dependencies, larger install |
| Rust-native retained UI | Iced, Slint, Dioxus (native), Floem | One language, one build, memory safety | Younger ecosystems, fewer platform integrations |
| Immediate-mode renderer | egui | Fast iteration, trivial state, easy custom drawing | Redraw cost, limited native a11y, non-native feel |
| Web UI plus Rust backend | Tauri, Dioxus (webview) | Web ecosystem, tiny app binary, Rust backend | WebView dependency and version differences, IPC boundary |

The architecture determines the hard constraints more than the framework name
does. A team that needs NVDA and Orca to read every control should start with
native widgets. A team shipping an internal tool to 40 engineers can accept
egui's limitations and move much faster.

## Framework profiles

### GTK4 and libadwaita

GTK is the GNOME toolkit, written in C with GObject introspection. `gtk4-rs`
generates safe Rust bindings; `libadwaita` adds GNOME-style widgets and styling.
This is the most native-feeling option on Linux/GNOME and the best-supported
Rust GUI for Linux accessibility.

- Crates: `gtk4` (imported as `gtk`) and `libadwaita` (imported as `adw`).
- System prerequisite: GTK 4 development headers and `pkg-config`.
- Licence: GTK and libadwaita are LGPL-2.1-or-later; the Rust bindings are MIT.
- Windows/macOS: works, but needs the GTK stack shipped or installed, and does
  not follow native widget conventions.

**Version and MSRV.** `gtk4` 0.11 (the line this page targets) depends on the
`glib`/`gio` 0.22 stack and requires **Rust 1.92**. A workspace with
`rust-version = "1.85"` will still resolve it on a newer compiler, but the
resolved dependency graph no longer matches the declared MSRV. Set the
workspace `rust-version` to at least the highest requirement in the graph, or
stay on `gtk4` 0.10 if the toolchain is pinned below 1.92. `cargo add gtk4`
chooses the current version; check the `rust-version` it reports rather than
assuming the workspace value still applies.

```bash
# Arch / CachyOS
sudo pacman -S gtk4 libadwaita pkgconf
# Debian / Ubuntu
sudo apt install libgtk-4-dev libadwaita-1-dev pkg-config
# Fedora
sudo dnf install gtk4-devel libadwaita-devel pkgconf-pkg-config
# Windows (MSYS2 UCRT64 shell)
pacman -S mingw-w64-ucrt-x86_64-gtk4 mingw-w64-ucrt-x86_64-libadwaita
```

```rust
use gtk::prelude::*;

fn main() -> gtk::glib::ExitCode {
    let app = gtk::Application::builder()
        .application_id("org.example.Counter")
        .build();

    app.connect_activate(|app| {
        let window = gtk::ApplicationWindow::builder()
            .application(app)
            .title("Counter")
            .default_width(320)
            .build();

        let button = gtk::Button::with_label("Clicked 0 times");
        let count = std::cell::Cell::new(0u32);

        button.connect_clicked(move |button| {
            count.set(count.get() + 1);
            button.set_label(&format!("Clicked {} times", count.get()));
        });

        window.set_child(Some(&button));
        window.present();
    });

    app.run()
}
```

```bash
cargo add gtk4 libadwaita
```

GTK's `Application::run()` parses the process arguments itself. Passing an
application-specific flag such as `--smoke` produces `Unknown option --smoke`
before any window is created. Consume your flags first and call
`run_with_args(&["app-name"])`, or keep application flags out of `argv`.

The bindings track GTK minor releases, and the feature flags (`v4_12`, `v4_14`,
...) gate APIs added after the baseline. Using an API behind a feature flag
without the flag produces a compile error, which is the intended behaviour.

For a GNOME-style application, use `adw::Application` and `adw::ApplicationWindow`
with an `adw::HeaderBar` and `adw::ToolbarView`. The win is not cosmetic: it
gives you the platform's window controls, adaptive layout and accessibility
semantics without reimplementing them.

### Qt 6 from Rust

Qt is the most complete cross-platform native toolkit, with Widgets for desktop
forms and Qt Quick/QML for animated or touch-oriented UIs. Rust integration is
less mature than GTK's:

- `cxx-qt` generates a bridge between Rust types and Qt/QML objects. It is the
  most actively developed option and is used by KDE projects.
- `qmetaobject` exposes QML to Rust with a lighter-weight binding.
- `qt_core`/`qml` crates exist but are less maintained; check activity before
  depending on them.

Qt's licensing matters. The open-source edition is LGPL-3.0 (with some modules
GPL-3.0); static linking and some commercial terms require a commercial licence.
Dynamic linking with relocatable libraries is the usual LGPL path, and it
obliges you to let users replace the Qt libraries. Legal review belongs in the
plan, not at release time.

Qt is the right choice when the product needs a mature widget set, strong
accessibility, complex models/views, or an existing C++ codebase. It is the
wrong choice when the team wants a pure-Rust dependency graph or cannot accept
the licence.

### Slint

Slint is a declarative UI language with Rust, C++ and JavaScript bindings. The
`.slint` file describes layout, properties and callbacks; the generated Rust
module exposes a struct with typed properties.

- Licence: GPL-3.0, a royalty-free option, or commercial — check the current
  terms for your distribution model.
- Strengths: small runtime, embedded and MCU targets, live preview, a designer
  workflow, good performance on modest hardware.
- Weaknesses: a smaller widget ecosystem than GTK/Qt, and platform integration
  (tray, file dialogs, accessibility) is less complete.

```slint
// ui/app.slint
export component AppWindow inherits Window {
    in-out property <int> count: 0;
    VerticalLayout {
        alignment: center;
        spacing: 12px;
        Text { text: "Count: \{root.count}"; font-size: 32px; horizontal-alignment: center; }
        Button { text: "Increment"; clicked => { root.count += 1; } }
    }
}
```

```rust
slint::include_modules!();

fn main() -> Result<(), slint::PlatformError> {
    let ui = AppWindow::new()?;
    ui.run()
}
```

```rust
// build.rs
fn main() {
    slint_build::compile("ui/app.slint").expect("compile Slint UI");
}
```

### Iced

Iced is a pure-Rust, Elm-inspired retained UI: application state, a `Message`
enum, an `update` function and a `view` function. It renders through `wgpu`
(Vulkan, Metal, Direct3D 12, OpenGL fallback) and has a growing widget set,
including canvas, tables and a text editor.

- Licence: MIT.
- Strengths: no C dependencies, predictable state flow, good cross-platform
  rendering, easy custom widgets.
- Weaknesses: APIs still move between minor releases; accessibility and native
  menu integration are limited; the widget set is smaller than Qt's.

The example targets the iced 0.13 API line; check `iced.rs` for the current
builder signatures before copying it into a new project.

```bash
cargo add iced
```

```rust
use iced::widget::{button, column, text};

fn main() -> iced::Result {
    iced::application("Counter", Counter::update, Counter::view).run()
}

#[derive(Default)]
struct Counter {
    value: i64,
}

#[derive(Debug, Clone, Copy)]
enum Message {
    Increment,
}

impl Counter {
    fn update(&mut self, message: Message) -> iced::Task<Message> {
        match message {
            Message::Increment => self.value += 1,
        }
        iced::Task::none()
    }

    fn view(&self) -> iced::Element<'_, Message> {
        column![
            button("Increment").on_press(Message::Increment),
            text(self.value).size(48),
        ]
        .spacing(16)
        .padding(24)
        .into()
    }
}
```

### egui

egui is an immediate-mode GUI: the UI is rebuilt every frame from current state.
There is no widget tree to synchronise and no message enum to maintain, which
makes it excellent for tools, inspectors, debug overlays and internal
dashboards. `eframe` provides the windowing and renderer integration.

- Licence: MIT or Apache-2.0.
- Strengths: fastest iteration of any Rust GUI, trivial custom painting, works
  on desktop and web (WASM), tiny dependency surface.
- Weaknesses: continuous redraw costs battery and CPU unless you request
  repaints carefully; native accessibility is limited; it looks like egui, not
  like the platform.

```bash
cargo add eframe
```

```rust
use eframe::egui;

fn main() -> eframe::Result {
    eframe::run_native(
        "Counter",
        eframe::NativeOptions::default(),
        Box::new(|_cc| Ok(Box::new(Counter::default()))),
    )
}

#[derive(Default)]
struct Counter {
    value: i64,
}

impl eframe::App for Counter {
    fn update(&mut self, ctx: &egui::Context, _frame: &mut eframe::Frame) {
        egui::CentralPanel::default().show(ctx, |ui| {
            if ui.button("Increment").clicked() {
                self.value += 1;
            }
            ui.label(self.value.to_string());
        });
    }
}
```

This example targets the 0.3x `eframe` API line. Check the changelog before
copying it: the closure return type and `NativeOptions` fields have changed
across releases.

### Tauri 2

Tauri puts a web front end in the platform's WebView and exposes Rust commands
over an IPC bridge. The app binary is small because the browser engine is
provided by the OS; the cost is a WebView dependency and a JavaScript/Rust
boundary that must be designed like any other API.

- Licence: MIT or Apache-2.0.
- Strengths: any web UI stack, small installers, strong security model with
  capabilities and CSP, mobile targets in Tauri 2.
- Weaknesses: WebView differences (WebView2 on Windows, WebKitGTK on Linux,
  WKWebView on macOS), no native widgets, IPC serialisation overhead, and the
  UI's accessibility is only as good as the web UI.

```bash
cargo install create-tauri-app --locked
cargo install tauri-cli --locked --version "^2"
cargo create-tauri-app counter   # or: npm create tauri-app@latest
cd counter
cargo tauri dev
cargo tauri build
```

```rust
// src-tauri/src/main.rs
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

#[tauri::command]
fn greet(name: &str) -> String {
    format!("Hello, {name}!")
}

fn main() {
    tauri::Builder::default()
        .invoke_handler(tauri::generate_handler![greet])
        .run(tauri::generate_context!())
        .expect("error while running tauri application");
}
```

```js
import { invoke } from "@tauri-apps/api/core";

const message = await invoke("greet", { name: "Ada" });
document.querySelector("#greeting").textContent = message;
```

```json
{
  "productName": "Counter",
  "version": "0.1.0",
  "identifier": "org.example.counter",
  "build": {
    "frontendDist": "../dist",
    "devUrl": "http://localhost:5173",
    "beforeDevCommand": "npm run dev",
    "beforeBuildCommand": "npm run build"
  },
  "app": {
    "windows": [{ "title": "Counter", "width": 480, "height": 320 }],
    "security": { "csp": "default-src 'self'; style-src 'self' 'unsafe-inline'" }
  },
  "bundle": { "active": true, "targets": "all" }
}
```

Treat every command as a public API: validate inputs, never pass file paths
straight to `std::fs` without a scope check, and keep the capability list
minimal. Tauri 2's permissions live in `src-tauri/capabilities/*.json`; a
command that is not allowed fails at runtime, which is the intended boundary.

### Dioxus and Floem

Dioxus uses an RSX macro and a component model similar to React, with desktop
(webview or native renderer), web and mobile targets. It suits teams that want
Rust everywhere and are comfortable with a fast-moving framework.

Floem is a reactive UI library from the Lapce editor project. It is optimized
for IDE-like applications: fine-grained reactivity, custom rendering, and a
widget set aimed at tooling rather than general desktop forms. It is a smaller
ecosystem and should be chosen for its architecture, not as a general default.

## Comparison

| Framework | UI language | Rendering | Licence | Linux | Windows | macOS | Accessibility |
| --- | --- | --- | --- | --- | --- | --- | --- |
| GTK4 + libadwaita | Rust (or `.ui` XML) | Native GTK | LGPL-2.1+ | Excellent | Workable | Workable | Strong on Linux; limited elsewhere |
| Qt 6 (cxx-qt) | Rust + QML/C++ | Native Qt | LGPL-3/GPL/commercial | Excellent | Excellent | Excellent | Strong, platform bridges |
| Slint | `.slint` DSL | Custom renderer | GPL-3 / royalty-free / commercial | Good | Good | Good | Limited, improving |
| Iced | Rust | wgpu | MIT | Good | Good | Good | Limited |
| egui | Rust | wgpu/GL | MIT/Apache-2.0 | Good | Good | Good | Limited |
| Tauri 2 | Web (HTML/CSS/JS) | System WebView | MIT/Apache-2.0 | Good (WebKitGTK) | Good (WebView2) | Good (WKWebView) | As good as the web UI |
| Dioxus | Rust RSX | WebView/native | MIT/Apache-2.0 | Good | Good | Good | Depends on renderer |
| Floem | Rust | Custom | MIT | Good | Good | Good | Limited |

"Maturity" is not a column because it is not one number. GTK and Qt are mature
in widget coverage and platform integration; Iced and egui are mature in
stability of their core loop but younger in ecosystem; Tauri is mature in
packaging and security model but inherits WebView fragmentation.

## Choose by constraint

| Constraint | Start with | Why |
| --- | --- | --- |
| GNOME application, Linux first | GTK4 + libadwaita | Native widgets, HIG, accessibility, Flatpak SDK |
| Complex cross-platform desktop product | Qt 6 | Widget breadth, models/views, platform integration |
| Existing C++/Qt codebase | Qt 6 + cxx-qt | Incremental Rust without rewriting the UI |
| Small internal tool, fast iteration | egui | No state plumbing; easy custom drawing |
| Rust-only dependency graph, custom look | Iced or Slint | No C toolchain, single binary |
| Embedded or MCU display | Slint | Small runtime, declarative, embedded targets |
| Web team, Rust backend, small installer | Tauri 2 | Reuse web skills; Rust owns privileged work |
| IDE or developer tool | Floem or egui | Fine-grained reactivity or immediate mode |
| Must pass a screen-reader audit | GTK4 or Qt | Native accessibility trees; verify on each OS |
| Need native tray, global shortcuts, file dialogs | GTK4 or Qt | Integration is part of the toolkit, not an add-on |

Two constraints that should make a team reconsider Rust for the UI layer:

1. **The product is a form-heavy business application and the team knows .NET
   or Qt/C++.** Writing it in Rust may cost more than it saves, even if the
   backend stays Rust.
2. **The schedule assumes a mature widget for a niche control** (rich text,
   spreadsheet grid, accessibility-complete data table). Check the ecosystem
   before committing; a missing widget can cost months.

Rust remains an excellent choice for the backend, CLI or daemon behind any of
these UIs, and a mixed architecture is often the honest answer.

## Platform notes

**Linux and Wayland.** GTK4 and Qt 6 have native Wayland backends. Iced and egui
go through `winit`, which supports Wayland; test with `WAYLAND_DISPLAY=wayland-0`
and `GDK_BACKEND=wayland` (GTK) or `QT_QPA_PLATFORM=wayland` (Qt). Common
failures are global shortcuts (not available without a portal), screen capture
(needs PipeWire and the ScreenCast portal), and window positioning (Wayland
compositors may ignore requested coordinates). Read
`references/platforms/linux/desktop-integration.md` before implementing tray icons,
notifications or shortcuts.

**Windows.** GTK and Qt need their runtime DLLs beside the executable or on
`PATH`; use `windeployqt` for Qt and the MSYS2 runtime DLLs for GTK. Tauri needs
WebView2, which is present on current Windows 10/11 but can be installed by the
bootstrapper on older images. Iced and egui need a working Direct3D 12 or Vulkan
driver; a remote desktop session may only expose a software adapter.

**macOS.** GTK and Qt applications need an `.app` bundle with an `Info.plist`,
an icon and a code signature; a bare binary launched from Terminal will not
behave like an application. Tauri produces the bundle through `cargo tauri
build`. Universal binaries require both architectures (`cargo tauri build
--target universal-apple-darwin` for Tauri; `lipo` for manual bundles).

**HiDPI.** GTK4 and Qt handle fractional scaling through the toolkit. egui
exposes `ctx.set_pixels_per_point(scale)`; Iced reads the window scale factor.
Test at 125%, 150% and 200%, not only at 100%; blurry custom rendering usually
means a fixed pixel size was used instead of a logical unit.

## Packaging

| Stack | Linux | Windows | macOS |
| --- | --- | --- | --- |
| GTK4 | Flatpak (`org.gnome.Sdk`), deb/RPM with GTK dependency | MSYS2 bundle or installer with GTK DLLs | `.app` bundle with Homebrew/jhbuild libraries |
| Qt 6 | Flatpak (`org.kde.Sdk`), deb/RPM, AppImage | `windeployqt` + Inno/NSIS/MSIX | `macdeployqt` + signing/notarisation |
| Slint/Iced/egui | Single binary; AppImage/Flatpak | Single `.exe`; MSI/MSIX | `.app` bundle, sign and notarise |
| Tauri 2 | `.deb`, `.rpm`, AppImage, Flatpak | `.msi`, `.exe` (NSIS), MSIX | `.dmg`, `.app` |

The packaging details, signing steps and store requirements live in
`references/platforms/linux/packaging.md` and `references/platforms/windows/packaging-distribution.md`.
Two rules apply to every stack: test the installed artifact on a machine without
the development toolchain, and sign before publishing.

## Accessibility and internationalisation

Accessibility is where the architecture shows. GTK4 and Qt expose native
accessibility trees that Orca (Linux), NVDA (Windows) and VoiceOver (macOS) can
read. egui and Iced have partial AccessKit integration; verify the specific
widget before promising conformance. Tauri inherits whatever the web UI does —
semantic HTML, labels, focus order and ARIA are the developer's responsibility.

A practical checklist:

- Every control is reachable by keyboard, with a visible focus indicator.
- Labels are associated with inputs; icon-only buttons have accessible names.
- Colour is not the only carrier of state.
- Text scales with the system font setting, and layouts do not clip at 200%.
- The app respects the system light/dark preference.
- Strings are externalised before the first translation, not after.

For the full method, see `references/engineering/design/accessibility-i18n.md`.

## Pitfalls

| Symptom | Cause | Fix |
| --- | --- | --- |
| GTK build fails on `pkg-config` | GTK4 development headers missing | Install the `-dev`/`-devel` package; check `pkg-config --modversion gtk4` |
| GTK app runs on X11 but not Wayland | A plugin or global shortcut assumes X11 | Use portals; test `GDK_BACKEND=wayland`; avoid `XGrabKey` |
| Qt app fails to start on a clean Windows VM | Qt DLLs not deployed | Run `windeployqt` on the release `.exe` |
| Tauri window is blank in production | `frontendDist` wrong, or assets not built | Run the `beforeBuildCommand`; verify the path |
| Tauri command "not allowed" | Capability missing in `capabilities/*.json` | Add the narrowest permission; do not disable the system |
| Iced/egui window is black on a VM | No GPU adapter / remote session | Force a software or GL backend; update the driver |
| UI freezes during work | Blocking task on the UI thread | Move work to a thread and marshal the result back |
| Touch input or scroll is inverted | Coordinate scaling mismatch | Use logical points; test on the target DPI |
| macOS build is rejected by Gatekeeper | Unsigned or unnotarised bundle | Sign with a Developer ID and notarise |
| Binary is 200 MB in debug | Debug info and unoptimised dependencies | Measure release builds; strip and enable LTO |

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | GTK4/libadwaita or Qt development packages; Wayland session; Flatpak SDK for builds. |
| Windows | MSVC toolchain for GTK/Qt binaries; WebView2 for Tauri; MSIX packaging. |
| Cross-compilation | Cross-compiling GUI apps needs target native libraries and a sysroot; test on the target. |
| Packaging | Flatpak/AppImage, MSIX, Tauri bundles, `.deb`; ship the runtime dependencies. |
| Security | Portal-mediated file access under Flatpak, updater signature verification, WebView isolation. |
| Debugging | GTK Inspector, Qt Creator, WebView devtools, RenderDoc. |

## Verification

```bash
cargo run --release
cargo build --release --locked
cargo clippy --workspace --all-targets -- -D warnings
```

Then verify the behaviour that the compiler cannot:

- Resize the window to its minimum and to a large size; nothing clips or
  overlaps.
- Switch the system theme and scale factor; restart to confirm persistence.
- Run under Wayland and X11 if both are supported (`GDK_BACKEND`,
  `QT_QPA_PLATFORM`).
- Use the app with the keyboard only.
- Start it with the screen reader enabled and confirm the main controls are
  announced.
- Install the packaged artifact on a clean VM; launch, use, uninstall.
- On Windows, check the produced installer for the required runtime
  (WebView2, MSVC redistributable, Qt/GTK DLLs).

The GTK4 example was compiled against `gtk4` 0.11.5 and run on GTK 4.24.2 under
a headless Wayland compositor as part of the executable evaluation suite. The
Iced, eframe and Tauri examples were not compiled for this build: they need a
GPU-capable display or the Tauri toolchain. Treat those as starting points and
compile before copying them into a product.

## Sources

- gtk4-rs book: <https://gtk-rs.org/gtk4-rs/stable/latest/book/>
- libadwaita documentation:
  <https://gnome.pages.gitlab.gnome.org/libadwaita/doc/1-latest/>
- Qt 6 documentation: <https://doc.qt.io/qt-6/>
- Iced: <https://iced.rs/>
- egui: <https://github.com/emilk/egui>
- Slint: <https://slint.dev/>
- Tauri 2: <https://v2.tauri.app/>
- Dioxus: <https://dioxuslabs.com/learn/0.7/>
- Floem: <https://github.com/lapce/floem>

Framework APIs move. The GTK, Iced and eframe examples were written against the
current documented API lines at the time of writing; compile them before
copying, and prefer `cargo add` over hand-pinned versions.

## Related

- `references/languages/rust/rust.md` — Cargo, ownership and release builds.
- `references/platforms/linux/desktop-frameworks.md` — the same decision across C, C++,
  Python and web stacks.
- `references/platforms/linux/desktop-integration.md` — .desktop files, portals, tray,
  notifications and shortcuts.
- `references/platforms/windows/application-frameworks.md` — WinUI, WPF and the Windows
  integration surface.
