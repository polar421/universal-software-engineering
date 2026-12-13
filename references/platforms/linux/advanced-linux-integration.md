---
title: "Linux integration engineering: Wayland, D-Bus, portals, audio and GPU"
topic: "platforms/linux/advanced-linux-integration"
scope: "How Linux desktop applications actually integrate with the session: toolkit mechanics, Wayland and X11 protocols, D-Bus, portals, tray, notifications, shortcuts, PipeWire, GPU buffers, accessibility and sandbox permissions"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://wayland.freedesktop.org/docs/html/
  - https://flatpak.github.io/xdg-desktop-portal/docs/
  - https://docs.gtk.org/gtk4/
  - https://doc.qt.io/qt-6/
  - https://develop.kde.org/docs/
  - https://pipewire.org/
  - https://www.freedesktop.org/wiki/Software/dbus/
  - https://wayland.app/protocols/
related:
  - references/application-types/desktop/advanced-desktop.md
  - references/platforms/linux/desktop-integration.md
  - references/platforms/linux/desktop-frameworks.md
  - references/platforms/linux/desktop.md
---

# Linux integration engineering

On Linux, an application does not integrate by calling one registration API. It
negotiates with a compositor over Wayland or X11, owns a name on the session bus,
asks a portal for privileges it does not have, and shares audio and GPU buffers
through services it does not control. The pieces are specified separately,
versioned separately and implemented differently by each desktop.

This page covers the mechanics behind the symptoms: a tray icon that never
appears, a shortcut that only works on X11, a file dialog that returns a path
that expires, a Flatpak that cannot see the user's files, or a window that is
blurry on one monitor. Desktop entry files and MIME registration are in
`references/platforms/linux/desktop-integration.md`; application structure is in
`references/application-types/desktop/advanced-desktop.md`.

**Coverage: level 4 — specialist mastery.**

## Contents

- [When to use this page](#when-to-use-this-page)
- [The stack you are integrating with](#the-stack-you-are-integrating-with)
- [Identity before integration](#identity-before-integration)
- [GTK 4 and Qt 6 mechanics](#gtk-4-and-qt-6-mechanics)
- [Wayland: globals, surfaces and protocol rules](#wayland-globals-surfaces-and-protocol-rules)
- [X11 and XWayland compatibility](#x11-and-xwayland-compatibility)
- [D-Bus: names, objects and activation](#d-bus-names-objects-and-activation)
- [Portals: the mediated privilege API](#portals-the-mediated-privilege-api)
- [Tray, notifications and global shortcuts](#tray-notifications-and-global-shortcuts)
- [Audio, GPU and accessibility](#audio-gpu-and-accessibility)
- [HiDPI, scaling and theming](#hidpi-scaling-and-theming)
- [KDE Plasma and GNOME specifics](#kde-plasma-and-gnome-specifics)
- [Sandboxing and Flatpak permissions](#sandboxing-and-flatpak-permissions)
- [Packaging handoff](#packaging-handoff)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A native feature works on X11 but not Wayland, or on one desktop only.
- Integrating a tray icon, notification, global shortcut, file dialog or screen
  capture that must survive Flatpak.
- Two instances start, or a D-Bus name is missing after activation.
- Rendering is wrong on fractional scaling or mixed DPI; audio is silent in a
  sandbox; or a custom widget is invisible to Orca.

## The stack you are integrating with

`application -> toolkit -> Wayland/X11 -> compositor -> KMS/DRM`, alongside the
session services: `D-Bus`, `PipeWire/WirePlumber`, `xdg-desktop-portal` and
`AT-SPI`.

Four rules explain most behaviour: the compositor owns placement, focus, input
routing and capture; the session bus is the service registry; portals are how
privileges are requested; and every layer can be absent, so the app detects
capability and degrades explicitly.

## Identity before integration

Four identifiers must agree or the shell cannot connect the process, its
windows, notifications and launcher entry:

| Identifier | Where it appears | Example |
| --- | --- | --- |
| Application ID | GApplication, portal requests, desktop file basename | `org.example.Hello` |
| Bus name | Session bus | `org.example.Hello` |
| Desktop file | `~/.local/share/applications/org.example.Hello.desktop` | same |
| Icon name | `Icon=` and hicolor theme | same |

GTK registers the application ID automatically. Qt needs
`QGuiApplication::setDesktopFileName("org.example.Hello")` and a matching desktop
file; without it, Plasma and GNOME may show a generic icon or group the window
separately. Electron and Tauri need the same value in packaging metadata. Check
with `xprop WM_CLASS` and with the `GetNameOwner` method on
`org.freedesktop.DBus`.

## GTK 4 and Qt 6 mechanics

`GtkApplication` owns the main loop, bus name, actions, menus and window list;
`GtkApplicationWindow` associates a window with it, and `AdwApplicationWindow`
adds libadwaita's header bar and adaptive behaviour.

```c
#include <gtk/gtk.h>

static void on_open(GObject *source, GAsyncResult *result, gpointer user_data) {
  GError *error = NULL;
  GFile *file = gtk_file_dialog_open_finish(GTK_FILE_DIALOG(source), result, &error);
  if (file == NULL) { g_clear_error(&error); return; }
  gchar *path = g_file_get_path(file);
  g_print("opened %s\n", path);
  g_free(path);
  g_object_unref(file);
}

static void on_activate(GtkApplication *app, gpointer user_data) {
  GtkWidget *window = gtk_application_window_new(app);
  GtkFileDialog *dialog = gtk_file_dialog_new();
  gtk_file_dialog_set_title(dialog, "Open a document");
  gtk_file_dialog_open(dialog, GTK_WINDOW(window), NULL, on_open, window);
  gtk_window_present(GTK_WINDOW(window));
}
```

The application is created with `gtk_application_new("org.example.Hello", ...)`,
which registers the bus name and single-instance behaviour. `GtkFileDialog` is
GTK 4.10+; older releases use `GtkFileChooserNative`. When sandboxed or when
`GTK_USE_PORTAL=1` is set, GTK routes the dialog through the FileChooser portal,
and the returned path may be a document-portal path under `/run/user/<uid>/doc/`.
GSettings is the native store: compile the schema at build time and bind
properties; libadwaita follows the system colour scheme and accent colour.

Qt 6 sets the desktop file name before creating windows, owns its bus name before
showing UI, and uses `QSettings` for typed preferences:

```cpp
QApplication app(argc, argv);
QApplication::setApplicationName("Hello");
QGuiApplication::setDesktopFileName("org.example.Hello");
QSettings settings;
settings.setValue("window/width", 960);
if (!QDBusConnection::sessionBus().registerService("org.example.Hello")) return 1;
return app.exec();
```

`QSystemTrayIcon::isSystemTrayAvailable()` is the capability check; false on GNOME
without the AppIndicator extension is normal. KDE Frameworks add `KConfig`,
`KNotification`, `KStatusNotifierItem`, `KGlobalAccel` and KIO. Kirigami uses
`Kirigami.ApplicationWindow` and `Kirigami.Page`, still with CMake and Qt 6; the
`KF6` module names differ from `KF5`.

## Wayland: globals, surfaces and protocol rules

A client connects to the compositor socket, enumerates advertised globals, binds
the interfaces it understands and creates surfaces. There is no root window and
no server-side drawing. A toplevel proposes a size, receives `configure` with the
accepted size and state, acknowledges before committing, and must handle
maximised, fullscreen, activated, tiled and suspended states.

| Protocol | What it gives an app | What it does not give |
| --- | --- | --- |
| `xdg-shell` | Toplevels, popups, move/resize requests, states | Absolute placement, global focus |
| `xdg-decoration` | Negotiation of client/server decorations | A guarantee CSD is accepted |
| `xdg-activation` | Activation tokens to raise/focus legitimately | Permission to steal focus |
| `xdg-output` | Output geometry and logical size | Per-output scaling policy |
| `fractional-scale-v1` (`wp_fractional_scale_manager_v1`) | Non-integer scale factors | Automatic support in old toolkits |
| `viewporter` | Buffer scaling and cropping | Free rescaling without quality cost |
| `idle-inhibit` | Block idle/screen lock while active | Permanent inhibition |
| `text-input-v3` | Input method editor events | A guarantee every IME works |
| `relative-pointer` + `pointer-constraints` | Relative motion and pointer lock | Unrestricted capture outside the surface |
| `linux-dmabuf` | Zero-copy GPU buffers | A specific format/driver combination |
| `presentation-time` | Frame presentation timestamps | Tearing control by itself |
| `layer-shell` | Panels, overlays, wallpapers | Use by ordinary application windows |
| `wlr-screencopy` | Capture on wlroots compositors | Portability to GNOME/KWin |

Rules that follow: do not position toplevels (placement, tiling and workspaces
are compositor policy); do not grab input globally (`wl_seat` delivers events
only while a surface has focus); do not capture with display APIs (use the
ScreenCast portal); handle scale changes at runtime; damage only changed regions
and use frame callbacks; and if the compositor closes the socket, reconnect only
by restarting the GUI layer. `wayland-info` lists the globals actually available;
a missing protocol means the fallback path, not that the desktop is broken.

## X11 and XWayland compatibility

XWayland is a rootless X server that lets X11 clients run inside a Wayland
session. It appears as a Wayland client to the compositor and as an X server to
the application. Most legacy apps work; the exceptions matter:

| Area | X11 behaviour | Under XWayland |
| --- | --- | --- |
| Window placement | Client can request position | Compositor decides; hints may be ignored |
| Global shortcuts | `XGrabKey` works | Grabs see only XWayland focus, not native Wayland apps |
| Screen capture | `XGetImage` captures the root | Captures X windows, not native Wayland surfaces |
| Clipboard | X selections | Bridged both ways, with timing differences |
| Scaling | Integer or app-driven | XWayland scale plus toolkit scale; mixed DPI is fragile |
| Window hints | `_NET_WM_*` | Partially honoured; some states are translated |
| Input methods | XIM | Usually bridged, but IME behaviour differs |

XWayland is a compatibility layer, not evidence of Wayland support. A build that
only ran under XWayland has not exercised `xdg-shell`, fractional scaling,
activation tokens or portal-based capture. If the product claims Wayland
support, run it with `GDK_BACKEND=wayland` or `QT_QPA_PLATFORM=wayland`.

## D-Bus: names, objects and activation

D-Bus has a session bus (per login) and a system bus (machine-wide). An
application exposes objects at paths, implements interfaces, and owns a
well-known name. Clients call methods, read properties and subscribe to signals.

```bash
busctl --user list | grep example
gdbus introspect --session --dest org.example.Hello --object-path /org/example/Hello
busctl --user call org.example.Hello /org/example/Hello org.example.Hello.Control Show
gdbus monitor --session --dest org.example.Hello
```

Name ownership is a race, not a boolean. `RequestName` returns `PrimaryOwner`,
`InQueue`, `Exists` or `AlreadyOwner`; use `DBUS_NAME_FLAG_DO_NOT_QUEUE` when a
second instance should fail fast. Watch `NameLost`; if the name is lost, stop
accepting requests and exit or re-register deliberately. Activation maps a name
to a command (`Exec=/usr/bin/hello --gapplication-service`); without the service
flag the bus starts a process that exits after the first call. Service file,
executable path and application ID must agree. System-bus methods are a security
boundary: check the caller through polkit or an explicit policy, validate every
argument, and never accept a command string. Return structured, documented
errors such as `org.example.Hello.Error.Busy`, not a generic failure.

## Portals: the mediated privilege API

`xdg-desktop-portal` is a frontend on the session bus; a desktop-specific backend
(`xdg-desktop-portal-kde`, `-gnome`, `-gtk`, `-wlr`) implements the interfaces.
Sandboxed apps must use portals; unsandboxed apps use them to respect policy.

Most methods send a `handle_token`, return a Request object path, then emit
`Response(u response, a{sv} results)` where `0` is success, `1` cancellation and
`2` another error. The client reads the results and closes the request.

```bash
gdbus call --session --dest org.freedesktop.portal.Desktop \
  --object-path /org/freedesktop/portal/desktop \
  --method org.freedesktop.portal.Settings.Read \
  org.freedesktop.appearance color-scheme    # 0 unset, 1 dark, 2 light
```

| Portal | Purpose | Typical fallback |
| --- | --- | --- |
| `FileChooser` | Open/save dialogs, document handles | None in a sandbox |
| `OpenURI` | Open a URL/file in the default app | `xdg-open` when unsandboxed |
| `Notification` | Notifications from a sandbox | `GNotification` or raw service |
| `GlobalShortcuts` | User-approved system-wide shortcuts | In-app shortcut |
| `ScreenCast` | Screen/window capture via PipeWire | X11 capture only |
| `Screenshot` | One-shot screenshot | Compositor tool |
| `Inhibit` | Block suspend/logout with a reason | None; respect the refusal |
| `Background` | Background execution/autostart | Desktop autostart file |
| `Settings` | Colour scheme, fonts, contrast | Toolkit settings |
| `Secret` | Application secret | OS keyring directly |
| `Account`, `Location`, `Camera` | Identity, location, camera | Feature unavailable |

FileChooser results contain `uris`. A path under `/run/user/<uid>/doc/` is a
document-portal handle, valid for the life of the grant, not a stable filename;
save through the portal again rather than persisting it. If a call fails with
`ServiceUnknown` or `UnknownMethod`, the backend is missing or too old:
`systemctl --user status xdg-desktop-portal`.

## Tray, notifications and global shortcuts

**Tray.** StatusNotifierItem (SNI) is the modern protocol, with menus over
`com.canonical.dbusmenu`. The app exports `org.kde.StatusNotifierItem` at
`/StatusNotifierItem` and registers with `org.kde.StatusNotifierWatcher`. Plasma
has a native host; GNOME requires the AppIndicator extension; XFCE, Cinnamon and
MATE support SNI through panel plugins; Sway/Hyprland need an SNI-capable bar.

```bash
busctl --user get-property org.kde.StatusNotifierWatcher \
  /StatusNotifierWatcher org.kde.StatusNotifierWatcher \
  IsStatusNotifierHostRegistered
```

Treat the tray as optional: the app must remain usable through its window and
notifications, and "close to tray" must be an explicit preference with a way to
quit. A hidden process with no icon and no window is a support incident.

**Notifications.** `org.freedesktop.Notifications` at
`/org/freedesktop/Notifications` takes app name, replaces ID, app icon, summary,
body, actions, hints and timeout. Hints that matter: `desktop-entry`, `urgency`,
`category`, `image-path` and `resident`; actions are identifier/label pairs and
the daemon emits `ActionInvoked`. Inside Flatpak use `GNotification` or the
Notification portal; do not assume the raw service is reachable. Never put
secrets, full paths or personal data in a notification: it may appear on a lock
screen or in history.

**Global shortcuts.** X11 allows `XGrabKey`; Wayland does not. Use
`org.freedesktop.portal.GlobalShortcuts` (user-approved bindings) or
`KGlobalAccel` on Plasma. Never poll `/dev/input` or install an `evdev` grab: it
requires elevated permissions, fails under Wayland, and looks like malware.

## Audio, GPU and accessibility

**Audio.** PipeWire is the server; WirePlumber chooses defaults and routes
streams. PulseAudio clients talk to `pipewire-pulse`, JACK clients to the
PipeWire JACK layer, ALSA-only apps to the compatibility layer.

```bash
wpctl status
pw-top -b -n 1          # one batch sample: quantum, rate, xruns
```

Use GStreamer/libav/SDL for playback and capture, PipeWire native or JACK for
low-latency pro audio, and a toolkit/libcanberra for notification sounds.
Latency is negotiated: buffer size, quantum, sample rate and scheduling priority
all contribute; xruns mean a missed deadline, and raising the quantum trades
latency for stability. Flatpak audio needs `--socket=pulseaudio`.

**GPU.** The kernel DRM/KMS driver, a userspace API (OpenGL/EGL or Vulkan), and
the compositor form the stack. A windowed app renders into a GPU buffer, exports
it as a DMA-BUF, and hands it to the compositor through `linux-dmabuf`. EGL glues
the window system to GLES/OpenGL (`wl_egl_window` on Wayland, an X window on
X11); Vulkan uses `VK_KHR_wayland_surface` or `VK_KHR_xcb_surface`. Format
modifiers and fences must be negotiated; explicit sync (`linux-drm-syncobj-v1`)
is increasingly required for tearing-free presentation. Frame pacing uses
`wl_surface.frame` callbacks or presentation-time. Software fallback (llvmpipe)
is common in VMs: detect the renderer and degrade, never show a black window.
Flatpak needs `--device=dri`.

**Accessibility.** AT-SPI2 exposes the toolkit's accessibility tree over a
dedicated D-Bus bus; Orca and Accerciser connect there. Native GTK and Qt widgets
publish roles, names, states and actions; a custom canvas publishes one opaque
object unless the developer implements children. Give every interactive object a
name and role, expose selection/checked/expanded/busy states, implement
keyboard-invokable actions, announce status through a live region rather than
moving focus, and keep the tree stable across redraws.

```bash
gdbus call --session --dest org.a11y.Bus \
  --object-path /org/a11y/bus --method org.a11y.Bus.GetAddress
```

## HiDPI, scaling and theming

Wayland scaling is compositor-driven. `fractional-scale-v1` tells the client a
preferred scale; the client renders at that scale (or a multiple) and uses
`viewporter` to map the buffer. Integer-only clients are blurry at 125% or 150%.

```bash
echo "$XDG_SESSION_TYPE"
gsettings get org.gnome.desktop.interface text-scaling-factor
gsettings get org.gnome.desktop.interface color-scheme
wayland-info | grep -A2 fractional
```

Toolkit overrides are diagnostic, not a fix:

| Variable | Effect | Caution |
| --- | --- | --- |
| `GDK_SCALE` | Integer GTK scale | Fights compositor scaling on Wayland |
| `GDK_DPI_SCALE` | Text-only GTK scale | Can clip fixed layouts |
| `QT_SCALE_FACTOR` | Qt scale override | Breaks per-monitor behaviour |
| `QT_QPA_PLATFORM` | Select Wayland/X11/offscreen | Diagnose, do not ship |
| `GTK_THEME` | GTK theme override | Debug only; libadwaita ignores third-party themes |

Theming is negotiated. On Plasma, Qt apps get Breeze and the system palette; GTK
apps get a GTK theme, often Breeze or Adwaita. On GNOME, libadwaita apps follow
the system accent and light/dark preference, while Qt apps need `qt6ct` or a
platform theme. Read the colour scheme through the Settings portal for a portable
signal. Use semantic colours, test light/dark/high-contrast, and never encode
meaning in hue alone.

## KDE Plasma and GNOME specifics

**Plasma.** KWin is the compositor; focus-stealing prevention means a background
process cannot raise a window without an activation token. KConfig stores
settings in `~/.config/*rc`; `kwriteconfig6` plus a service reload is the
scriptable path. KIO provides trash, remote URLs and network-transparent file
access; `KGlobalAccel` handles shortcuts.

```bash
kwriteconfig6 --file kwinrc --group Windows --key FocusPolicy ClickToFocus
qdbus6 org.kde.KWin /KWin reconfigure
```

**GNOME.** Mutter is the compositor; extensions run inside the shell process, so
a broken extension can break the session. libadwaita apps do not honour arbitrary
GTK themes. There is no legacy tray; AppIndicator is an extension. GSettings is
the settings API; test with extensions disabled before blaming the app.

## Sandboxing and Flatpak permissions

Flatpak's manifest `finish-args` declare the sandbox:

```yaml
finish-args:
  - --share=ipc
  - --socket=wayland
  - --socket=pulseaudio
  - --device=dri
  - --filesystem=xdg-documents:ro
```

Prefer, in order: the file chooser and document portal; a narrow XDG directory;
a specific path; broad home access last. `--filesystem=host` is almost always a
design failure. For tray and desktop services, add only the bus names actually
used, and test with the permission removed.

```bash
flatpak permission-show org.example.Hello
flatpak override --user --show org.example.Hello
flatpak run --log-session-bus org.example.Hello 2>&1 | grep -i denied
```

Snap uses interfaces (`home`, `removable-media`, `network`, `audio-playback`)
with the same least-privilege logic; `snap connections <name>` shows what is
connected. AppImage has no sandbox by default and inherits the session access.

## Packaging handoff

Integration files are part of the package, not the build directory:

| File | Destination | Purpose |
| --- | --- | --- |
| Executable | `/usr/bin/<name>` | Launch target |
| Desktop entry | `/usr/share/applications/<id>.desktop` | Launcher, associations |
| AppStream metadata | `/usr/share/metainfo/<id>.metainfo.xml` | Software centre listing |
| Icons | `/usr/share/icons/hicolor/<size>/apps/<id>.png` | Shell and taskbar |
| D-Bus service | `/usr/share/dbus-1/services/<id>.service` | Activation |
| GSettings schema | `/usr/share/glib-2.0/schemas/<id>.gschema.xml` | Settings, compiled at install |
| systemd user unit | `/usr/lib/systemd/user/<name>.service` | Background service |
| Portal permissions | manifest `finish-args` or permission store | Sandbox capabilities |

After install, run `glib-compile-schemas`, `update-desktop-database`,
`gtk-update-icon-cache` and `appstreamcli validate` as appropriate. A package
without the schema or icon launches with missing settings or a generic icon.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| File dialog never appears in Flatpak | Portal backend missing or permission denied | Install `xdg-desktop-portal-*`; inspect `flatpak permission-show` |
| Tray icon invisible on GNOME | No SNI host without an extension | Use AppIndicator or a window/notification path |
| Global shortcut does nothing on Wayland | X11 grab or no portal consent | Use GlobalShortcuts portal or KGlobalAccel |
| Two instances start | D-Bus name not owned before window creation | Request the name first; forward the command line |
| D-Bus activation starts and exits | Service `Exec` lacks the service flag | Add `--gapplication-service` or equivalent |
| Notification missing | No daemon, sandbox blocks the bus, actions unsupported | Fall back; use GNotification or the portal |
| Saved path stops working | Persisted a document-portal path | Re-open through the portal; store a handle if supported |
| Window never appears | `xdg_surface` configure not acknowledged | Commit after configure; handle state changes |
| Blurry at 150% | Toolkit lacks fractional-scale support | Update toolkit; enable `fractional-scale-v1` |
| Screen capture is black | `XGetImage` on Wayland, or no consent | Use ScreenCast portal and PipeWire |
| Audio silent in Flatpak | PulseAudio socket not allowed | Add `--socket=pulseaudio`; verify with `wpctl status` |
| GPU rendering fails in sandbox | DRM device not exposed | Add `--device=dri`; degrade to software |
| IME cannot compose text | Toolkit not using `text-input-v3` | Update toolkit; test with a CJK IME |
| Screen reader sees one canvas | Custom widget has no accessibility tree | Implement accessible children/actions |
| Text unreadable in dark mode | Hard-coded colours | Use semantic tokens and the Settings portal |
| Plasma setting change ignored | Service did not reload | `qdbus6 org.kde.KWin /KWin reconfigure` |

## Verification

```bash
# Session and compositor
echo "$XDG_CURRENT_DESKTOP $XDG_SESSION_TYPE"
loginctl show-session "$XDG_SESSION_ID" -p Type
wayland-info | head -50

# Toolkit protocol selection
GDK_BACKEND=wayland ./hello
QT_QPA_PLATFORM=wayland QT_DEBUG_PLUGINS=1 ./hello 2>&1 | grep -i platform

# D-Bus identity and activation
busctl --user list | grep example
gdbus introspect --session --dest org.example.Hello --object-path /org/example/Hello

# Portals
gdbus introspect --session --dest org.freedesktop.portal.Desktop \
  --object-path /org/freedesktop/portal/desktop | grep interface
systemctl --user --no-pager status xdg-desktop-portal

# Tray host
busctl --user get-property org.kde.StatusNotifierWatcher \
  /StatusNotifierWatcher org.kde.StatusNotifierWatcher \
  IsStatusNotifierHostRegistered

# Audio, GPU and accessibility
wpctl status
wayland-info | grep -E 'dmabuf|fractional|presentation'
gdbus call --session --dest org.a11y.Bus \
  --object-path /org/a11y/bus --method org.a11y.Bus.GetAddress

# Sandbox
flatpak permission-show org.example.Hello
flatpak run --log-session-bus org.example.Hello 2>&1 | grep -i denied
```

Observable success means the behaviour, not the build: the window appears with
the right identity and scale, the portal dialog returns a usable file, the tray
icon appears where a host exists, the shortcut fires while another window has
focus, audio plays through the default sink, the GPU path is hardware or a
deliberate fallback, and Orca can complete the primary task. A successful compile
proves none of this.

## Sources

- Wayland: <https://wayland.freedesktop.org/docs/html/>; protocol support: <https://wayland.app/protocols/>
- Portals: <https://flatpak.github.io/xdg-desktop-portal/docs/>
- GTK 4 and Qt 6: <https://docs.gtk.org/gtk4/>; KDE: <https://develop.kde.org/docs/>; PipeWire: <https://pipewire.org/>
- D-Bus: <https://www.freedesktop.org/wiki/Software/dbus/>

Version-sensitive details (portal interface availability, backend behaviour,
toolkit protocol support) were not executed on every desktop; check the
documentation and the running session before relying on them.

## Related

- `references/application-types/desktop/advanced-desktop.md` — application architecture, windows, state and updates.
- `references/platforms/linux/desktop-integration.md` — desktop entries, icons, MIME types and the D-Bus calls behind them.
- `references/platforms/linux/desktop-frameworks.md` — choosing GTK, Qt, Kirigami or a cross-platform toolkit.
- `references/platforms/linux/desktop.md` — Plasma, GNOME, XFCE and Cinnamon behaviour.
