---
title: "Linux desktop integration: GTK4, Qt6, KDE, GNOME, D-Bus, portals and Wayland"
topic: "platforms/linux/production-desktop-integration"
scope: "Build and verify a complete Linux desktop application across GTK4 or Qt6, KDE Plasma and GNOME conventions, D-Bus, Wayland/XWayland, portals, notifications, clipboard, shortcuts, tray, desktop entries and icons"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.gtk.org/gtk4/
  - https://doc.qt.io/qt-6/
  - https://docs.flathub.org/docs/for-app-authors/desktop-file/
  - https://specifications.freedesktop.org/desktop-entry-spec/latest/
  - https://specifications.freedesktop.org/menu-spec/latest/
  - https://specifications.freedesktop.org/icon-theme-spec/latest/
  - https://flatpak.github.io/xdg-desktop-portal/
  - https://wayland.freedesktop.org/
  - https://www.freedesktop.org/wiki/Software/dbus/
  - https://develop.kde.org/docs/
related:
  - references/platforms/linux/desktop-frameworks.md
  - references/platforms/linux/desktop-integration.md
  - references/platforms/linux/linux-first-linux-desktop-runtime.md
  - references/platforms/linux/production-packaging-lifecycle.md
  - labs/linux-desktop-integration/README.md
---

# Linux desktop integration

A desktop application is a process plus a contract with the session. The
contract covers the window, the application identity, the desktop entry, icons,
settings, notifications, file access, clipboard, shortcuts and, on some
desktops, a tray item. A GTK4 or Qt6 window that appears in a test harness can
still be invisible in a real menu, fail to receive a portal dialog, or write
settings to a path the sandbox cannot see.

This page covers the integration surface and its evidence. Toolkit internals
belong in `references/platforms/linux/desktop-frameworks.md`; format-specific packaging is
in `references/platforms/linux/production-packaging-lifecycle.md`.

## Contents

- [Workflow](#workflow)
- [GTK4](#gtk4)
- [Qt6](#qt6)
- [Application identity and D-Bus](#application-identity-and-d-bus)
- [GSettings and configuration](#gsettings-and-configuration)
- [Notifications](#notifications)
- [Clipboard](#clipboard)
- [Portals](#portals)
- [File pickers and file access](#file-pickers-and-file-access)
- [Global shortcuts](#global-shortcuts)
- [Window management](#window-management)
- [Desktop entries and icons](#desktop-entries-and-icons)
- [System tray](#system-tray)
- [Failure modes](#failure-modes)
- [Validation](#validation)
- [Sources and related pages](#sources-and-related-pages)

## Workflow

1. Choose the toolkit by the target desktop contract, not by visual preference
   alone. GTK4/libadwaita fits GNOME; Qt6/Kirigami fits KDE; both can run on the
   other desktop with different integration quality.
2. Give the application a stable reverse-DNS identity, for example
   `org.example.Quill`. Use it consistently for the GApplication ID, D-Bus name,
   desktop file, icon, AppStream ID and Flatpak ID.
3. Install a desktop entry, an icon in a standard theme directory and AppStream
   metadata. Validate each file before launching anything.
4. Make the window map under a real or headless compositor. Record the
   compositor and session type; a mapped window is not a GPU presentation test.
5. Exercise the main function through the UI or a smoke mode, not only through a
   unit test of the model.
6. Test settings persistence, file access, clipboard, notification submission
   and one D-Bus method.
7. Query the session's portal interfaces. Invoke a dialog only when a human or
   a functioning test portal can answer it; a query is not a dialog.
8. Test the same binary on a second display path (Wayland and XWayland, or KDE
   and GNOME) where the product claims support. Record what was unavailable.

## GTK4

A minimal GTK4 application should use `GtkApplication`, a `.ui` file built with
`gtk4-builder-tool`, and a GSettings schema compiled with
`glib-compile-schemas`:

```c
GtkApplication *app = gtk_application_new("org.example.DesktopLab",
                                          G_APPLICATION_DEFAULT_FLAGS);
g_signal_connect(app, "activate", G_CALLBACK(on_activate), NULL);
return g_application_run(G_APPLICATION(app), argc, argv);
```

Build with warnings as errors and link through `pkg-config`:

```bash
cc -std=c17 -Wall -Wextra -Werror \
  $(pkg-config --cflags gtk4) main.c \
  $(pkg-config --libs gtk4) -o desktop-lab
```

GTK4 has no native system-tray API. A tray claim needs a separate
StatusNotifierItem implementation or a toolkit extension, and must be tested in
a desktop that actually hosts SNI. Do not imply that a GTK4 window automatically
creates a tray icon.

## Qt6

A Qt6 Widgets or Qt Quick application has the same session contract but a
different packaging surface:

```bash
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build
QT_QPA_PLATFORM=offscreen ./build/app --smoke
```

On Wayland, Qt may use the Wayland platform plugin or XWayland. Record
`QT_QPA_PLATFORM` and the session. A `offscreen` smoke verifies object
construction and rendering commands, not a compositor window. KDE integration
also includes KGlobalAccel, KNotification, KIO and Kirigami conventions; a Qt
app that merely uses the Breeze style is not fully integrated.

## Application identity and D-Bus

Use one identity everywhere:

```text
GApplication ID: org.example.DesktopLab
D-Bus name:      org.example.DesktopLab
Object path:     /org/example/DesktopLab
Desktop file:    org.example.DesktopLab.desktop
Icon:            org.example.DesktopLab
Flatpak ID:      org.example.DesktopLab
```

Export a small method for automation:

```c
static const gchar introspection_xml[] =
  "<node>"
  "  <interface name='org.example.DesktopLab.Control'>"
  "    <method name='Ping'><arg type='s' direction='out'/></method>"
  "    <method name='State'><arg type='s' direction='out'/></method>"
  "  </interface>"
  "</node>";
```

Test it from another process:

```bash
gdbus call --session \
  --dest org.example.DesktopLab \
  --object-path /org/example/DesktopLab \
  --method org.example.DesktopLab.Control.Ping
```

The test must reach the real service, not a mock with the same name. Run the
application in a private `dbus-run-session` if the host session would conflict.
Owning a name is not the same as D-Bus activation: test a `.service` file and
`Type=dbus` only if the application is meant to start on demand.

## GSettings and configuration

GSettings is a schema-backed settings store, not a generic JSON file. Compile
the schema and set `GSETTINGS_SCHEMA_DIR` for an uninstalled run:

```bash
glib-compile-schemas data/
GSETTINGS_SCHEMA_DIR="$PWD/build/schemas" \
  gsettings get org.example.DesktopLab accent
```

The memory backend (`GSETTINGS_BACKEND=memory`) is useful for an isolated smoke
test but does not prove persistence. Test persistence with the real backend or
with the application's SQLite/state file. Do not write settings into the
installation directory; use `$XDG_CONFIG_HOME` or GSettings.

## Notifications

`GNotification` submits a notification to the session's notification service or
portal. Submission is not display. To verify more than “no crash”, run a mock
service that owns `org.freedesktop.Notifications`, or inspect the real service
with `dbus-monitor`. If the headless session has no notification daemon, record
`notification=submitted` and `displayed=not-observed`.

Avoid notification spam in tests. Use a unique tag/replaces ID and withdraw the
notification after the check. Notifications carrying sensitive content should
be configurable or suppressed on the lock screen.

## Clipboard

GTK4 clipboard access is asynchronous for reads:

```c
GdkClipboard *clipboard = gdk_display_get_clipboard(display);
gdk_clipboard_set_text(clipboard, "desktop-lab");
gdk_clipboard_read_text_async(clipboard, NULL, on_text_read, loop);
```

Test the round trip inside one process first; then test a cross-application
paste only if a second toolkit/client is available. A same-process clipboard
test proves the API path, not interoperability with KDE's clipboard manager or
a sandboxed Flatpak. Clipboard content can contain secrets; do not log it.

## Portals

Portals are the supported boundary for sandboxed applications and a useful
abstraction outside sandboxes. Query the interfaces before invoking them:

```bash
busctl --user introspect org.freedesktop.portal.Desktop \
  /org/freedesktop/portal/desktop
```

Relevant interfaces include `FileChooser`, `Notification`, `GlobalShortcuts`,
`Clipboard`, `Settings`, `OpenURI`, `Screenshot` and `Inhibit`. Interface
presence proves the portal service is installed and reachable; it does not
prove that a dialog opens, a shortcut is registered or a notification is shown.
Those require a request/response test with a human or a test portal backend.

Prefer portals to direct backend calls for files, notifications, screenshots
and global shortcuts. A Flatpak that uses `--filesystem=home` to avoid the file
portal is trading security for convenience; document the reason and test the
permission.

## File pickers and file access

A native file picker is a portal request on Wayland and a toolkit dialog on
some X11 sessions. Test:

- cancel returns a clean cancellation, not a crash;
- a selected file is readable through the returned descriptor/path;
- the app does not retain a path that the sandbox cannot access;
- recent-file state is stored in the app's own data directory;
- no broad home-directory permission is requested if a portal suffices.

In a headless lab, the file picker is usually unexecuted. Say so. A portal
interface query is not a file-picker test.

## Global shortcuts

Global shortcuts cross the application/session boundary and are often
portal-mediated. Test a real registration and a real key event if the session
supports it; otherwise record `portal-present`, `binding-not-registered`. Do not
claim a shortcut works because a `.desktop` file contains an `X-GNOME-Key`
entry. KDE's KGlobalAccel and GNOME's settings daemon have different backends;
test the desktop you claim.

## Window management

Verify that the window maps, has the expected title and size, responds to
close, and handles focus and scaling. A headless Weston run proves the Wayland
protocol path and a mapped surface. It does not prove KDE's window rules, GNOME
Shell's overview, multi-monitor placement or HiDPI scaling.

Useful checks:

```bash
wayland-info | head -40
wmctrl -l
xwininfo -root -tree
```

`wmctrl` and `xwininfo` address X11/XWayland, not native Wayland windows. A
native Wayland window may be invisible to them by design.

## Desktop entries and icons

A desktop entry must have `Type=Application`, `Name`, `Exec`, `Icon`,
`Categories` and, for modern desktops, a valid `StartupWMClass` or app ID where
appropriate:

```ini
[Desktop Entry]
Type=Application
Name=Desktop Lab
Comment=GTK4 integration lab
Exec=desktop-lab %U
Icon=org.example.DesktopLab
Terminal=false
Categories=Utility;
StartupNotify=true
```

Validate it:

```bash
desktop-file-validate data/org.example.DesktopLab.desktop
```

Install the icon under `hicolor/scalable/apps` (or a size-specific directory)
with the same name as `Icon=`. Run `update-desktop-database` and
`gtk-update-icon-cache` in a package's post-install step, and test the result.
A desktop file can be valid yet not appear if the `Exec` binary is missing, the
icon name does not resolve, or the menu cache is stale.

## System tray

StatusNotifierItem (SNI) is the modern cross-desktop tray protocol; legacy
XEmbed is a different mechanism. GTK4 does not provide a native tray widget.
Implementing SNI requires exporting a D-Bus object, registering with
`org.kde.StatusNotifierWatcher` (or the desktop's equivalent), and supplying an
icon and menu. Test it on a desktop that actually hosts the watcher. An app that
only creates a window must not claim tray support.

## Failure modes

| Symptom | Check | Likely cause |
| --- | --- | --- |
| No window | session type, compositor, stderr | no display, wrong backend, crash |
| Window maps headless but not on KDE | Wayland/XWayland, app ID | protocol or shell integration |
| Settings lost | `GSETTINGS_SCHEMA_DIR`, config path | memory backend, unwritable path |
| D-Bus method not found | `gdbus introspect`, name owner | service not exported or wrong path |
| Notification silent | portal/service logs | no daemon, wrong app ID, permission |
| Clipboard empty | async callback, selection owner | read before set, wrong display |
| File chooser never opens | portal query, sandbox permissions | no portal backend or denied access |
| Tray missing | SNI watcher, D-Bus name | no implementation, unsupported desktop |
| Icon missing in menu | icon name/theme, cache | mismatched name or stale cache |

## Validation

A desktop lab should report each surface separately:

```text
window=mapped compositor=weston
settings=read:teal write:amber
state=before:0 after:1
clipboard=read
dbus=owned method=Ping
notification=submitted displayed=not-observed
portal=FileChooser,Notification,GlobalShortcuts,Clipboard,Settings
desktop_entry=valid icon=present
tray=not-implemented file_picker=not-invoked shortcut=not-registered
```

The final line is the important one. It prevents a strong GTK4 smoke test from
being read as complete KDE, GNOME, tray and portal coverage.

## Sources and related pages

- GTK4 and Qt6 documentation for application, window, settings and clipboard
  APIs.
- freedesktop.org Desktop Entry, Menu and Icon Theme specifications.
- xdg-desktop-portal documentation for the portal interfaces and sandbox model.
- Wayland documentation for surfaces and compositors.
- D-Bus specification for names, object paths and method calls.
- Related: `references/platforms/linux/desktop-frameworks.md`,
  `references/platforms/linux/desktop-integration.md`,
  `references/platforms/linux/linux-first-linux-desktop-runtime.md`,
  `references/platforms/linux/production-packaging-lifecycle.md`.
- Executed evidence: `labs/linux-desktop-integration/README.md`.
