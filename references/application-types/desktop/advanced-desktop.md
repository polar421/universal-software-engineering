---
title: "Desktop application architecture: windows, state, lifecycle and platform services"
topic: "application-types/desktop/advanced-desktop"
scope: "How to structure a long-lived desktop application across GTK, Qt, Rust-native, webview, .NET and Flutter toolkits: windows, state, background work, settings, capabilities, packaging and update paths"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.gtk.org/gtk4/
  - https://doc.qt.io/qt-6/
  - https://learn.microsoft.com/windows/apps/design/
  - https://tauri.app/
  - https://www.electronjs.org/docs/latest/
  - https://docs.avaloniaui.net/
  - https://iced.rs/
  - https://slint.dev/docs
related:
  - references/engineering/advanced/index.md
  - references/platforms/linux/advanced-linux-integration.md
  - references/platforms/linux/desktop-frameworks.md
  - references/platforms/cross-platform/strategy-and-abstraction.md
---

# Desktop application architecture

A desktop application is a long-lived, stateful process inside a user session.
It owns windows, local files, background work and an update path, and it is
judged against native conventions it did not define. The toolkit decides how
widgets are drawn; the architecture decides whether the app survives a second
window, a cancelled save, a suspended laptop and a failed update.

Toolkit selection is in `references/platforms/linux/desktop-frameworks.md`. This page covers
the expensive-to-change structures: window ownership, state flow, settings
migration, background work, capability fallbacks, sandboxing and release.

**Coverage: level 3 — advanced engineering.**

## Contents

- [When to use this page](#when-to-use-this-page)
- [What makes desktop different](#what-makes-desktop-different)
- [The application model](#the-application-model)
- [Framework comparison by architectural consequence](#framework-comparison-by-architectural-consequence)
- [A layered structure that survives a toolkit change](#a-layered-structure-that-survives-a-toolkit-change)
- [Multi-window architecture](#multi-window-architecture)
- [State, commands and undo](#state-commands-and-undo)
- [Settings and configuration](#settings-and-configuration)
- [Background work and lifecycle](#background-work-and-lifecycle)
- [Desktop capabilities as ports](#desktop-capabilities-as-ports)
- [Accessibility, HiDPI and localisation](#accessibility-hidpi-and-localisation)
- [Updates, sandboxing and packaging](#updates-sandboxing-and-packaging)
- [When a local web UI is the right choice](#when-a-local-web-ui-is-the-right-choice)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Starting a desktop application that will grow beyond one window and one file,
  or whose state is scattered across widgets, globals and settings files.
- A second launch duplicates the instance, or a second window loses data.
- Background work freezes the UI, or the app exits before a save completes.
- A feature works unpackaged and fails in Flatpak, MSIX or the Store.
- Planning auto-update, crash reporting or a toolkit migration.

Wayland, D-Bus and portal mechanics: `references/platforms/linux/advanced-linux-integration.md`.
Interface design: `references/engineering/design/ui-ux.md`.

## What makes desktop different

| Property | Web application | Desktop application |
| --- | --- | --- |
| Lifetime | Request or tab session | Hours to days, across suspend and network loss |
| State | Server or tab memory | Local process plus files; must survive restart |
| Deployment | One server rollout | Per-user installs, multiple versions, package managers |
| Failure | Reload the page | Crash loses unsaved work; no reload |
| Integration | Browser APIs | Files, tray, notifications, shortcuts, protocols, shell |
| Updates | Automatic | Signed packages, staged rollout, rollback |

Local state therefore needs a durability boundary, every OS capability needs a
fallback, and the process needs an explicit shutdown and recovery story.

## The application model

```text
process
├── UI thread / event loop          owns widgets and window state
│   ├── window registry             primary, documents, tools, modals
│   ├── command dispatch            user actions -> application commands
│   └── view models                 derived, read-only projections
├── application services            use cases, validation, undo history
├── worker pool                     I/O, parsing, indexing, network
├── platform adapters               files, notifications, tray, dialogs
└── persistence                     document store, settings, cache, journal
```

Most toolkits require all widget access on the UI thread. Enforce one rule:
**widgets are touched only on the UI thread, and workers return messages, not
pointers into UI state.** Split work into user-blocking (save, open, export;
progress and cancellation), background (indexing, sync; must not block quitting
and must resume after restart) and periodic (update checks; jittered, paused
when suspended or offline).

A desktop app should be **crash-only** where possible: durable state is on disk,
in-memory state is reconstructible, and a crash is recovered on the next start
rather than repaired by hand.

## Framework comparison by architectural consequence

| Framework | UI model | State ownership | Multi-window | Background rule | Settings primitive | Runtime shipped |
| --- | --- | --- | --- | --- | --- | --- |
| GTK 4 + libadwaita | Retained widgets, GObject | Widgets plus app objects; signals | Native per-window `GtkApplicationWindow` | GLib loop; workers marshal via `g_idle_add` | GSettings schema | System GTK (or bundled) |
| Qt 6 Widgets | Retained `QWidget` | QObject tree, signals/slots | Native `QMainWindow` per document | UI thread; queued signals | `QSettings` | Qt libraries |
| Qt Quick / QML | Declarative QML + C++ | QML properties bound to C++ models | Native windows and popups | UI thread; `QThread`/QtConcurrent | `QSettings` | Qt libraries + QML |
| Kirigami | QML, convergent | QML models, C++ backends | Native | Same as Qt | `KConfig` | KDE Frameworks + Qt |
| Iced | Elm-style `Message`/`update`/`view` | Single application state | Possible, less mature | `Task`/subscription model | Manual or crate | Rust binary |
| egui | Immediate mode | Application struct redrawn each frame | Multi-viewport feature | Repaint-driven; never block `update` | Manual | Rust binary |
| Slint | Declarative DSL | Property graph plus callbacks | Multiple windows via adapters | UI thread; callbacks stay short | Manual | Rust/C++ binary |
| Tauri 2 | Web UI + Rust commands | Frontend store plus Rust state | Webview windows | Async Rust; events to frontend | Plugin store or Rust | System webview |
| Electron | Web UI + Node main | Renderer state plus main process | `BrowserWindow` per window | Main process async; IPC | `electron-store` or manual | Chromium + Node |
| Flutter | Widget tree, own renderer | `State`/provider/riverpod | Limited on desktop | Isolates; platform channels | `shared_preferences` or manual | Flutter engine |
| Avalonia | XAML + MVVM | View models, bindings | Native windows | UI thread; `Task` + dispatcher | Manual or package | .NET runtime |
| WinUI 3 | XAML + Windows App SDK | View models, `x:Bind` | `AppWindow` per window | UI thread; `DispatcherQueue` | `ApplicationData` | Windows App SDK |
| WPF | XAML + MVVM | View models, dependency properties | Native windows | UI thread; `Dispatcher` | Manual or config | .NET runtime |
| WinForms | Designer + code | Form controls, events | Native forms | UI thread; `Invoke` | `ApplicationSettingsBase` | .NET runtime |
| .NET MAUI | XAML | View models, bindings | Desktop multi-window | UI thread; `MainThread` | `Preferences` | .NET runtime |

Three readings matter:

- **Retained toolkits** (GTK, Qt Widgets) let widgets own transient state but
  make it easy to lose the single source of truth. Keep durable state in
  application objects and bind views to them.
- **Declarative toolkits** (QML, Slint, XAML, Flutter) make state flow explicit
  but encourage logic in the view file. Keep validation and use cases out.
- **Webview shells** (Tauri, Electron) give the best UI reuse and the worst
  capability boundary. The renderer is untrusted; privileged work goes through
  a validated command in the native process.

## A layered structure that survives a toolkit change

```text
hello/
├── crates/
│   ├── domain/            entities, value objects, invariants (no OS, no UI)
│   ├── application/       use cases, commands, queries, undo, ports
│   ├── platform/          one adapter per OS capability
│   ├── ui-gtk/            GTK presentation, window registry, view models
│   └── ui-cli/            headless smoke and automation surface
├── assets/                icons, UI files, translations
├── packaging/             flatpak, deb, rpm, appimage, msi, msix
└── tests/                 domain, application, UI smoke, packaging checks
```

The dependency rule points inward: `domain` knows nothing; `application`
depends on `domain` and declares ports; `platform` and `ui-*` depend on
`application`. A toolkit migration replaces `ui-gtk` and leaves the rest intact.
The UI calls use cases, not stores directly, so a headless test can exercise
open/save/undo without a display and a second UI cannot duplicate business rules.

## Multi-window architecture

Windows are objects with identity, ownership and lifecycle. Treat them as a
registry, not as calls scattered through event handlers.

| Window kind | Owner | Lifetime | Restore on start | Example |
| --- | --- | --- | --- | --- |
| Primary | Application | Until quit | Yes | Main window |
| Document | Application | Until closed | Optional, per preference | Editor window or tab |
| Tool | Primary window | With owner | No | Inspector, palette |
| Modal | Parent window | Until answered | No | Save confirmation |
| Transient | Parent window | With parent | No | Preferences on some toolkits |
| Background | Application | Until quit | N/A | Tray-only helper |

```rust
#[derive(Clone, Copy, PartialEq, Eq, Hash, Debug)]
pub struct WindowId(pub u64);

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum WindowKind { Primary, Document, Tool, Modal }

pub struct WindowRecord {
    pub id: WindowId,
    pub kind: WindowKind,
    pub document: Option<DocumentId>,
    pub dirty: bool,
    pub geometry: Option<Geometry>,
}
```

Rules that prevent most defects:

- **One owner per document.** Two windows editing one document need a shared
  model with change notification, or one window must be read-only.
- **Modal means modal to a parent.** A dialog without a parent can appear behind
  the window or on another workspace.
- **Closing is a decision.** A dirty document asks save/discard/cancel; a
  background window hides instead of quitting only if the user chose that.
- **Restore clamps geometry.** A window saved on a disconnected monitor must
  reopen on a visible display; intersect the saved rectangle with current work
  areas.
- **The last window is not always the app.** Decide whether closing it keeps the
  process alive, and document the behaviour.
- **Window IDs are not document IDs.** One document can have two views; one view
  can switch documents.

IPC is a capability: a local socket or D-Bus name on Linux, a named pipe or COM
object on Windows, with a versioned, validated message schema. Bind to the user
session, cap message size, and never expose a generic command executor.

## State, commands and undo

Keep one authoritative state per document plus small session state for windows
and preferences. Views derive from it; they do not own it.

```text
user gesture
   -> command (validated, named, undoable)
   -> application service
   -> domain mutation + persistence intent
   -> state revision increment
   -> views recompute / rebind
```

A command carries a label, an `apply`, an inverse `undo`, and optionally a
`merge` for coalescing repeated edits.

The command pattern earns its keep only when it provides undo/redo, macro
recording, a command palette and a testable unit of behaviour. If only one is
needed, a function plus a snapshot may be cheaper. Snapshot undo suits small
documents; inverse commands are compact but must be correct for every operation.

Document lifecycle is a state machine, not a boolean:

```text
  New --open/success--> Clean <----------+
                        |  |             |
                   edit |  | save        | save success
                        v  |             |
                      Dirty +--> Saving--+
                        |          |
                        | fail     +--> SaveFailed --retry--> Saving
                        v
                   ClosePrompt --discard--> Closed
```

```rust
pub enum DocumentState {
    Clean,
    Dirty,
    Saving { progress: u8 },
    SaveFailed { message: String },
    ReadOnly,
    Closed,
}
```

Every failing transition needs a recovery. "Saving" that can only reach "Clean"
silently loses the failure path; "Dirty" cleared before the write completes
loses data on a crash. The UI thread owns `AppState`; workers receive immutable
snapshots or commands and return messages. A lock around UI state looks simpler
until a worker holds it while the UI thread waits.

## Settings and configuration

Settings are a public interface: users, support staff and migration scripts
depend on them. Treat them like a schema.

| Concern | Good practice |
| --- | --- |
| Storage | Native store (GSettings, `QSettings`, `ApplicationData`) or one documented file under the config directory |
| Schema | Explicit key names, types, defaults and allowed ranges |
| Versioning | `schema_version` plus forward migrations; never silently reinterpret old data |
| Scope | App-wide, per-user, per-project, per-document — choose and document |
| Precedence | Command line > environment > project > user > default; make it visible |
| Secrets | OS keyring or secret service; never in the settings file |
| Reset | Per-key and full reset, with confirmation and a backup |

```toml
# config.toml: one versioned file, not a dumping ground
schema_version = 3
theme = "system"
recent_files = ["/home/user/notes/plan.md"]
autosave_seconds = 30

[editor]
font_size = 14
wrap = true
```

Migration is code, not a convention. Read the stored version, apply each step in
order, write the new version last, and back up the old file. A v1 `dark_mode`
boolean becomes a v2 `theme` enum; a v3 change might split a window section into
per-window records. Two failures need explicit handling: a file written by a
newer version must not be truncated by an older build (detect and run read-only
or refuse clearly), and a corrupted file must be moved aside, not overwritten.

Never store secrets in settings. Use the OS keyring or secret service, and fail
closed if it is unavailable rather than silently writing plaintext. Command-line
overrides are useful for automation but must be documented and visible in the
settings UI, or users will report "the setting does not stick".

## Background work and lifecycle

| Work type | Example | Cancellation | Progress | Survives quit |
| --- | --- | --- | --- | --- |
| User-blocking | Save, export, open | Yes, with rollback | Determinate if possible | No; finish or prompt |
| Deferred | Index, thumbnail, sync | Yes | Coarse | Resume from journal |
| Periodic | Update check, telemetry | Stop on suspend | None | Next run |
| Maintenance | Vacuum, cache prune | Yes | None | Safe to interrupt |

```rust
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;

#[derive(Clone)]
pub struct Cancellation(Arc<AtomicBool>);

impl Cancellation {
    pub fn new() -> Self { Self(Arc::new(AtomicBool::new(false))) }
    pub fn cancel(&self) { self.0.store(true, Ordering::Relaxed); }
    pub fn is_cancelled(&self) -> bool { self.0.load(Ordering::Relaxed) }
}
```

A worker reports progress as a message, not by touching a progress bar:
`Progress { job, done, total }`, `Finished { job, result }`,
`Failed { job, message }`, `Cancelled { job }`. Marshal these onto the UI thread
with the toolkit's idle/dispatcher mechanism.

Shutdown is a protocol: stop accepting jobs, cancel deferred work, wait briefly
for user-blocking work, flush settings and the journal, then exit. If the wait
exceeds a threshold, name the work in a dialog; do not silently kill it. On
startup, recover the journal and mark incomplete operations.

## Desktop capabilities as ports

Every OS capability is optional somewhere. Model it as a port with a fallback,
not as an unconditional call.

| Capability | Port | Required fallback | Platform difference |
| --- | --- | --- | --- |
| Notification | `Notifier` | In-window status message | D-Bus/portal vs toast vs Notification Center |
| Tray | `Tray` | Menu entry and window action | SNI absent on GNOME; Shell_NotifyIcon on Windows |
| File dialog | `FileDialog` | Text path entry with validation | Portal, KIO, Common Item Dialog |
| Recent files | `RecentFiles` | In-app list | GtkRecentManager, jump lists, `NSDocumentController` |
| File association | `FileOpener` | Open-with instructions | `.desktop` MIME vs registry vs LaunchServices |
| Drag and drop | `DropTarget` | Paste path or file picker | URI list, file descriptors, OLE |
| Clipboard | `Clipboard` | Explicit export/import | Selection ownership, formats |
| Global shortcut | `GlobalShortcut` | In-app shortcut plus documentation | Portal consent vs RegisterHotKey |
| Autostart | `Autostart` | Documented manual step | XDG autostart vs Run key vs LaunchAgent |
| Single instance | `InstanceLock` | Warn about concurrent edits | D-Bus name vs mutex vs lock file |
| Update | `Updater` | Package manager or download page | In-app vs Store vs deb/rpm |

The UI asks the port whether the capability exists and hides or disables the
affordance. A dead tray icon or a notification that never appears is worse than
a missing feature, because the user cannot tell whether the app or the desktop
is broken.

## Accessibility, HiDPI and localisation

Accessibility is a property of the semantic tree, not of colours. Native widgets
provide roles, names, states and actions through the toolkit bridge; custom-drawn
widgets provide nothing until you implement them.

- Give every control an accessible name; icon-only buttons get a label and a
  tooltip.
- Keep focus order equal to visual order, and keep focus visible.
- Custom canvases expose child elements or a parallel accessible list.
- Tables and trees expose row/column counts, headers and selection.
- Announce asynchronous status through a live region, not by moving focus.
- Test keyboard-only and with the platform screen reader.

| Concern | Rule |
| --- | --- |
| Units | Lay out in logical units; scale at the boundary |
| Icons | SVG or multi-density assets; never upscale a small bitmap |
| Scale changes | React at runtime; a monitor change is not a restart |
| Colour | Semantic tokens from the system palette; test light, dark, high contrast |
| Fonts | System UI font or a bundled font with broad script coverage |
| Strings | Externalise from the first commit; no concatenated sentences |
| Plurals | Use platform plural rules, not `count == 1` |
| Layout | Allow 30–40% expansion; support RTL mirroring |
| Data | Format dates, numbers and currency with the user's locale |

Hard-coded pixel sizes and English string concatenation are the decisions that
make later localisation a rewrite.

## Updates, sandboxing and packaging

| Distribution | Update mechanism | Signing | Rollback |
| --- | --- | --- | --- |
| Distribution package (deb/rpm/pacman) | Package manager | Repository signature | Package manager/downgrade |
| Flatpak | Flatpak repository or Flathub | OSTree commit signing | `flatpak update --commit` |
| Snap | Snap Store channels | Store signing | `snap revert` |
| AppImage | App updater or external tool | App-level signature | Keep previous AppImage |
| MSIX/Store | Store or App Installer | Publisher signature | Store-managed |
| MSI/EXE | In-app updater or manual | Authenticode | Previous installer |

An updater needs a signed manifest, a version check that cannot be silently
downgraded, an atomic apply with a rollback copy, and a channel policy. Replacing
loaded binaries is platform-specific; prefer "download, verify, apply on quit".

Sandboxes change data locations and syscall access. Flatpak uses portals and
`--filesystem` permissions; Snap uses interfaces; MSIX/AppContainer virtualises
filesystem and registry; macOS uses entitlement-scoped containers. Design for
the sandbox first: user-selected files through a picker, app data in the app data
directory, cache in cache, secrets in the keyring. An app that writes next to its
binary works unpackaged and fails everywhere else.

Packaging is not a final step. Bundling the toolkit means predictable behaviour
and your own security updates; depending on the system toolkit means a smaller
download and version skew. Decide early whether the app may require a newer
glibc, a specific WebKitGTK, Vulkan, or a Windows App SDK runtime.

## When a local web UI is the right choice

A local web UI (small HTTP server plus webview or browser) is reasonable when
the team already ships a web frontend, the UI is content-heavy, the app is
single-user and local-only, and the native integration surface is small.

It is a poor choice for low-latency drawing, large local data sets, deep OS
integration, a tiny installer, or a strong sandbox without a network listener.

If you build one, the security architecture is non-negotiable: bind `127.0.0.1`
(never `0.0.0.0`), generate a random per-launch token required on every request,
check `Origin`/`Host` and reject DNS rebinding, serve only known assets and APIs,
keep privileged operations in the native process, and close the listener when the
window closes. A webview-only shell (Tauri, Electron) avoids the listener and is
usually the better default.

The highest-value test in this structure is a headless smoke test: construct the
application with a fake platform, open a document, perform a command, save, undo
and quit. It catches state-machine and shutdown bugs without a display and runs
in CI.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| UI freezes during save | Blocking I/O on the UI thread | Move to worker; return progress messages |
| Second launch duplicates the app | No instance lock or D-Bus name | Acquire before creating windows; forward the command line |
| Data lost on crash | Dirty state cleared before durable write | Write temp, fsync, rename, then clear dirty |
| Window reopens off-screen | Saved geometry not clamped | Intersect with current monitor work areas |
| Dialog appears behind the app | No parent window | Set the transient parent |
| Settings reset after upgrade | Stored in the install directory | Use the per-user config directory |
| Newer config truncated | No schema version check | Detect higher version; refuse read-write |
| Tray icon missing | No host on the desktop | Hide the feature; keep a window path |
| Localised text clipped | Fixed-width layout | Allow expansion; test pseudolocales |
| Notification action ignored | Backend lacks actions | Provide an in-app action |
| App fails only in Flatpak | Sandbox blocks path or bus name | Use portals; add the narrowest permission |
| Update installs but won't start | Runtime dependency not bundled | Test the installed artifact, not the build tree |
| Accessibility tree is one canvas | Custom widget has no semantics | Implement accessible children or a parallel list |

## Verification

A desktop app is verified at the level of behaviour, not the build:

```bash
cargo test --workspace                       # domain + application
weston --backend=headless-backend.so --socket=phase4-smoke --idle-time=0 &
XDG_RUNTIME_DIR=/run/user/$(id -u) WAYLAND_DISPLAY=phase4-smoke \
  GDK_BACKEND=wayland ./target/debug/hello --smoke
xprop WM_CLASS                               # identity under X11/XWayland
busctl --user list | grep hello              # single-instance name
```

| Area | What to observe |
| --- | --- |
| Multi-window | Two documents open independently; closing one leaves the other |
| State | Edit, undo, redo, save, reopen — content and dirty state match |
| Settings | Change, restart, migrate from the previous schema, reset |
| Background | Cancel a job; UI stays responsive; no zombie work after quit |
| Capability fallback | Run with no notification service or tray host; app stays usable |
| Packaging | Install the artifact, launch, uninstall; user data survives |
| Accessibility | Complete the primary task keyboard-only, then with a screen reader |
| HiDPI | 100%, 150%, 200%; no clipping or blur |
| Update | Install N, update to N+1, roll back, verify data intact |

A build that starts on the development machine is one row of this table. The rest
require the target desktop, the packaged artifact, or both.

## Sources

- GTK 4 and libadwaita: <https://docs.gtk.org/gtk4/>; Qt 6: <https://doc.qt.io/qt-6/>
- Windows app design: <https://learn.microsoft.com/windows/apps/design/>
- Tauri: <https://tauri.app/>; Electron: <https://www.electronjs.org/docs/latest/>
- Avalonia: <https://docs.avaloniaui.net/>; Iced: <https://iced.rs/>; Slint: <https://slint.dev/docs>

Version-sensitive APIs (GTK dialog classes, Qt platform plugins, Windows App
SDK deployment) were not re-verified on every target; check the documentation
for the version the project resolves.

## Related

- `references/platforms/linux/advanced-linux-integration.md` — Wayland, D-Bus, portals, audio and accessibility mechanics.
- `references/platforms/linux/desktop-frameworks.md` — toolkit comparison and setup.
- `references/platforms/cross-platform/strategy-and-abstraction.md` — sharing a core across Linux, Windows and macOS.
- `references/engineering/design/ui-ux.md` — layout, states, theming and platform conventions.
