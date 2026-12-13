---
title: "Linux desktop integration: the contract behind a native application"
topic: "platforms/linux/desktop-integration"
scope: "Desktop entries, icons, MIME types, notifications, tray, D-Bus, portals, shortcuts, clipboard, drag and drop, settings and single-instance behaviour on Linux desktops"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://specifications.freedesktop.org/desktop-entry-spec/latest/
  - https://specifications.freedesktop.org/mime-apps-spec/latest/
  - https://specifications.freedesktop.org/notification-spec/latest/
  - https://flatpak.github.io/xdg-desktop-portal/docs/
  - https://www.freedesktop.org/wiki/Software/dbus/
  - https://develop.kde.org/docs/
related:
  - references/platforms/linux/desktop-frameworks.md
  - references/platforms/linux/packaging.md
  - references/platforms/linux/desktop.md
  - references/engineering/design/accessibility-i18n.md
---

# Linux desktop integration

A Linux application is integrated through files and bus interfaces, not through
a single registration API. The launcher reads a `.desktop` file, the file
manager asks shared-mime-info, notifications go over the session bus, sandboxed
applications reach the outside world through portals, and the compositor owns
input and screen capture. Getting these wrong produces the familiar symptoms:
a generic icon, a second copy of the app, a notification that never appears, or
a Flatpak that cannot open a file.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The integration model](#the-integration-model)
- [Desktop entries](#desktop-entries)
- [Icons](#icons)
- [MIME types and default applications](#mime-types-and-default-applications)
- [Notifications](#notifications)
- [Tray icons](#tray-icons)
- [D-Bus services and activation](#d-bus-services-and-activation)
- [Portals](#portals)
- [Global shortcuts](#global-shortcuts)
- [Clipboard, drag and drop, file dialogs](#clipboard-drag-and-drop-file-dialogs)
- [Screen capture](#screen-capture)
- [Settings and state](#settings-and-state)
- [Single instance](#single-instance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources and related pages](#sources-and-related-pages)

## When to use this page

- The application launches from a terminal but not from the application menu.
- The taskbar shows a generic icon or the wrong name.
- You need a file association, a URL scheme handler, or "Open with".
- Notifications, tray icons or global shortcuts do not work, especially under
  Wayland or inside Flatpak.
- You are adding a second window, a background mode or autostart.
- You need to know which D-Bus name or portal an app must request.

Read `references/platforms/linux/desktop-frameworks.md` for toolkit choice, and
`references/platforms/linux/packaging.md` for where these files belong inside a package.
Desktop-environment-specific behaviour (Plasma, GNOME, XFCE) is in
`references/platforms/linux/desktop.md`.

## The integration model

```text
launcher / file manager
   | reads                        | asks
   v                              v
$XDG_DATA_DIRS/applications/*.desktop     shared-mime-info database
   | Exec=                        | Default Applications
   v                              v
application process  <--- session D-Bus --->  notification daemon
   |                                              status notifier host
   | sandboxed?                                   portal backend
   v                                              (KDE/GNOME/GTK)
xdg-desktop-portal  --------------------------------^
```

Four rules follow:

1. **Discovery is by directory, not by installer.** Files in
   `/usr/share/applications` and `~/.local/share/applications` are scanned by
   the launcher. Copying a binary to `/usr/bin` registers nothing.
2. **Identity is a string shared by four places.** The application ID / bus
   name / `.desktop` basename / icon name must agree. Most "wrong icon" and
   "duplicate app" bugs are one of those four drifting.
3. **The session bus is the integration surface.** Notifications, settings,
   portals, tray and single-instance all use it. A missing bus name is a
   missing feature.
4. **Sandboxes change the path, not the API.** Inside Flatpak or Snap, direct
   filesystem and bus access is filtered; the portal is the supported route.
   Code that works unpackaged may fail packaged for this reason alone.

## Desktop entries

A desktop entry is an INI file named `<application-id>.desktop`. The basename
should match the application ID so that the shell can associate windows,
notifications and the bus name.

```ini
[Desktop Entry]
Type=Application
Version=1.5
Name=Hello
GenericName=Greeting Demo
Comment=Show a greeting
Exec=hello %U
TryExec=hello
Icon=org.example.Hello
Terminal=false
Categories=Utility;GTK;
Keywords=hello;greeting;demo;
MimeType=application/x-hello;x-scheme-handler/hello;
StartupNotify=true
StartupWMClass=org.example.Hello
DBusActivatable=true
Actions=NewWindow;

[Desktop Action NewWindow]
Name=New Window
Exec=hello --new-window
```

Key fields and their failure modes:

| Key | Meaning | What goes wrong |
| --- | --- | --- |
| `Type` | `Application`, `Link` or `Directory` | Wrong type means the entry is ignored |
| `Exec` | Command line with field codes | Quoting errors; `%U` vs `%F` mismatch |
| `TryExec` | Binary used to decide whether to show the entry | Absolute path in a Flatpak breaks the host entry |
| `Icon` | Icon name or absolute path | Name must exist in the icon theme |
| `Terminal` | Run inside a terminal | `true` for CLI tools, `false` for GUI apps |
| `Categories` | Menu classification | Missing `;` at the end; non-standard category |
| `MimeType` | Types this app can open | Not enough alone; defaults are separate |
| `StartupWMClass` | Window class to associate | Mismatch creates a second launcher icon |
| `DBusActivatable` | Start via D-Bus instead of `Exec` | Requires a matching `.service` file |
| `OnlyShowIn` / `NotShowIn` | Desktop restriction | Hides the app on the desktop you are testing |
| `NoDisplay` | Hide from menus | Useful for helper entries, confusing when accidental |

Field codes: `%f` one file, `%F` a list of files, `%u` one URL, `%U` a list of
URLs, `%i` expands to `--icon <icon>`, `%c` the translated name, `%k` the
desktop file path. Quote paths that may contain spaces; the spec's escaping is
not shell escaping, so prefer `%f`/`%U` over embedding arguments yourself.

Validate and install:

```bash
desktop-file-validate org.example.Hello.desktop
install -Dm644 org.example.Hello.desktop \
  ~/.local/share/applications/org.example.Hello.desktop
update-desktop-database ~/.local/share/applications

# Confirm the launcher sees it
gio info ~/.local/share/applications/org.example.Hello.desktop
gtk-launch org.example.Hello
gio launch ~/.local/share/applications/org.example.Hello.desktop
```

System-wide installation belongs in `/usr/share/applications` via the package
manager, not in a post-install script that writes into `$HOME`.

## Icons

Install icons into the hicolor theme so every desktop finds them:

```text
/usr/share/icons/hicolor/
├── scalable/apps/org.example.Hello.svg
├── 16x16/apps/org.example.Hello.png
├── 32x32/apps/org.example.Hello.png
├── 48x48/apps/org.example.Hello.png
├── 128x128/apps/org.example.Hello.png
└── 256x256/apps/org.example.Hello.png
```

```bash
gtk-update-icon-cache -f -t /usr/share/icons/hicolor
# user-local
gtk-update-icon-cache -f -t ~/.local/share/icons/hicolor
```

The name in `Icon=` is the filename without extension. Use a reverse-DNS name
to avoid collisions with distribution packages. Provide an SVG for scaling and
PNG sizes for shells that do not render SVG. A missing cache update is why a
newly installed icon appears only after logout.

For symbolic icons (monochrome, recoloured by the theme), use the
`-symbolic` suffix and a single-colour SVG. Do not use symbolic icons for the
application icon itself.

## MIME types and default applications

Registering a file type takes two files: a shared-mime-info definition and the
`MimeType=` line in the desktop entry.

```xml
<?xml version="1.0" encoding="UTF-8"?>
<mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">
  <mime-type type="application/x-hello">
    <comment>Hello document</comment>
    <glob pattern="*.hello"/>
    <magic priority="50">
      <match value="HELLO" type="string" offset="0"/>
    </magic>
  </mime-type>
</mime-info>
```

```bash
xdg-mime install --mode user hello.xml
update-mime-database ~/.local/share/mime

xdg-mime query filetype sample.hello       # application/x-hello
xdg-mime default org.example.Hello.desktop application/x-hello
xdg-mime query default application/x-hello # org.example.Hello.desktop
```

Globs are case-sensitive unless you add a second pattern. Magic rules are more
reliable than extensions for files that travel between systems. A MIME type
that is declared but has no `MimeType=` entry in any desktop file will show
"no application found".

URL schemes use `x-scheme-handler/<scheme>` as the MIME type and usually no
shared-mime-info file:

```ini
MimeType=x-scheme-handler/hello;
```

```bash
xdg-mime default org.example.Hello.desktop x-scheme-handler/hello
xdg-open "hello://open?id=42"
```

## Notifications

The notification service is `org.freedesktop.Notifications` on the session bus,
object `/org/freedesktop/Notifications`. The `Notify` signature is
`susssasa{sv}i`: app name, replaces ID, app icon, summary, body, actions, hints,
expire timeout. It returns an ID used by `CloseNotification`.

```bash
gdbus call --session \
  --dest org.freedesktop.Notifications \
  --object-path /org/freedesktop/Notifications \
  --method org.freedesktop.Notifications.Notify \
  "hello" 0 "" "Build finished" "All tests passed" \
  '@as []' '@a{sv} {}' 5000
```

Useful hints: `urgency` (0 low, 1 normal, 2 critical), `category`,
`desktop-entry` (the desktop file basename, so the notification shows your
icon), `image-path`, and `resident`. Actions are pairs of identifier and label,
for example `["default", "Open", "dismiss", "Dismiss"]`; the daemon emits
`ActionInvoked` with the identifier. `default` is activated by clicking the
body.

The API is asynchronous and the daemon may not exist (minimal WMs, some test
environments). Always handle `org.freedesktop.DBus.Error.ServiceUnknown` by
falling back to a log line or an in-window message. Inside a sandbox, use the
`org.freedesktop.portal.Notification` portal instead of the raw service.

Do not put secrets or full file paths in notification bodies; they are shown on
lock screens and stored by notification history services.

## Tray icons

The modern protocol is StatusNotifierItem (SNI), with menus over
`com.canonical.dbusmenu`; the older XEmbed tray is X11-only. The host is
`org.kde.StatusNotifierWatcher` on the session bus, and not every desktop runs
one:

- Plasma provides a StatusNotifier host.
- GNOME does not show SNI icons without an extension.
- XFCE has a panel plugin with partial support.
- Sway and other wlroots compositors need a separate bar with SNI support.

```bash
# Is a host registered?
gdbus call --session --dest org.kde.StatusNotifierWatcher \
  --object-path /StatusNotifierWatcher \
  --method org.freedesktop.DBus.Properties.Get \
  org.kde.StatusNotifierWatcher IsStatusNotifierHostRegistered
```

Toolkit wrappers: `libayatana-appindicator` (GTK), `QSystemTrayIcon` (Qt),
`ksni` (Rust), `pystray` (Python). Treat the tray as an optional convenience:
the application must remain usable when no host exists. For background
operation, combine a tray icon with a real notification and a documented way to
bring the window back.

## D-Bus services and activation

D-Bus has a session bus (per user) and a system bus (machine-wide). Applications
normally own a name on the session bus:

```text
Bus name:      org.example.Hello
Object path:   /org/example/Hello
Interface:     org.example.Hello.Control
Methods:       Show(), Quit(), OpenUri(s uri)
Properties:    Version (read), Running (read)
Signals:       WindowShown()
```

Inspect any service without writing code:

```bash
busctl --user list | grep example
gdbus introspect --session --dest org.example.Hello \
  --object-path /org/example/Hello
busctl --user call org.example.Hello /org/example/Hello \
  org.example.Hello.Control Show
```

Activation lets the bus start the app on first call. Ship a service file:

```ini
# /usr/share/dbus-1/services/org.example.Hello.service
[D-BUS Service]
Name=org.example.Hello
Exec=/usr/bin/hello --gapplication-service
```

For GApplication, the `--gapplication-service` flag keeps the process alive and
routes calls to the existing instance. Qt and other toolkits have equivalents;
the service file's `Exec` must match what the binary accepts.

System-bus services are a security boundary. A method that changes system state
must check the caller with polkit (or a documented policy) rather than trusting
the bus name. Never expose a "run this command" method; pass structured
arguments and validate them.

## Portals

`xdg-desktop-portal` is the mediated API for sandboxed and unprivileged apps.
The frontend is desktop-independent; a backend (`xdg-desktop-portal-kde`,
`-gnome`, `-gtk`, `-wlr`) implements it. Inside Flatpak, portals are the only
supported route for files outside the sandbox, notifications, screen capture and
global shortcuts.

| Portal interface | Use for | Notes |
| --- | --- | --- |
| `org.freedesktop.portal.FileChooser` | Open/save dialogs | Returns a document handle or fd, not a raw path |
| `org.freedesktop.portal.OpenURI` | Open a URL or file with the default app | Replaces `xdg-open` inside a sandbox |
| `org.freedesktop.portal.Notification` | Notifications | Works without the raw notification service |
| `org.freedesktop.portal.GlobalShortcuts` | System-wide shortcuts | User consents per shortcut |
| `org.freedesktop.portal.ScreenCast` | Screen/window capture | PipeWire stream, compositor-mediated |
| `org.freedesktop.portal.Screenshot` | One-shot screenshot | May show an interactive picker |
| `org.freedesktop.portal.Background` | Autostart/background | Subject to user settings |
| `org.freedesktop.portal.Settings` | Read desktop settings | Colours, font, contrast |
| `org.freedesktop.portal.Inhibit` | Block suspend/logout | Requires a reason |
| `org.freedesktop.portal.Secret` | Retrieve an app secret | Backed by the keyring |

Inspect what the running desktop actually provides:

```bash
gdbus introspect --session --dest org.freedesktop.portal.Desktop \
  --object-path /org/freedesktop/portal/desktop | head -60
```

The portal API is asynchronous: you create a request, get an object path, and
wait for a `Response` signal. Most toolkits wrap this (`GtkFileDialog` uses the
portal when `GTK_USE_PORTAL=1` or when sandboxed; Qt does the same through its
platform theme). Use the toolkit wrapper when one exists; use the raw portal
only when it does not.

Flatpak permissions are part of the contract:

```bash
flatpak permission-show org.example.Hello
flatpak permission-set notifications org.example.Hello notifications yes
flatpak run --log-session-bus org.example.Hello
```

`--filesystem=home` is almost always the wrong fix. Prefer the file chooser and
document handles, or a narrowly scoped `--filesystem=xdg-documents`.

## Global shortcuts

On X11, a toolkit can grab a key combination (`XGrabKey`). On Wayland that is
forbidden: the compositor owns input. Options are:

- `org.freedesktop.portal.GlobalShortcuts`, where the desktop asks the user to
  approve each binding and returns an identifier.
- A desktop-specific API such as KDE's `KGlobalAccel`, which is appropriate for
  Plasma-only applications.
- A compositor configuration entry that launches a command, for users who
  prefer to wire shortcuts themselves.

Never implement a global hotkey by polling the keyboard or reading
`/dev/input`; it fails under Wayland, requires elevated permissions, and looks
like malware to security tooling.

## Clipboard, drag and drop, file dialogs

Clipboard:

- `CLIPBOARD` is the explicit copy/paste selection; `PRIMARY` is the X11
  select-to-paste buffer. Wayland has both concepts, but PRIMARY support varies.
- Offer multiple MIME types (`text/plain;charset=utf-8`, `text/html`,
  `image/png`, `text/uri-list`).
- Clipboard contents are owned by the source process. When it exits, the
  selection may disappear unless a clipboard manager persists it.
- Debug with `wl-paste --list-types` and `wl-copy` on Wayland, or
  `xclip -selection clipboard -o` on X11.

Drag and drop: files are transferred as `text/uri-list` (CRLF-separated
`file://` URIs), text as `text/plain`, images as `image/png`. On Wayland the
drag is mediated by the compositor; the target receives a file descriptor, not
a path, when the source is sandboxed. Validate and canonicalise every dropped
URI before opening it.

File dialogs: use the toolkit dialog or the FileChooser portal. Do not parse
`GTK_FILE_CHOOSER`-style environment variables as a public interface. Set the
parent window so the dialog is modal to the right window. Remember that the
returned location may be a document portal path in `/run/user/<uid>/doc/`; do
not persist it across reboots.

## Screen capture

On Wayland, capturing the screen requires the compositor's permission through
`org.freedesktop.portal.ScreenCast`. The flow is: create a session, select
sources, start, then receive a PipeWire node ID and connect to it. The portal
may show a picker every time or remember a choice, depending on the backend.

On X11, `XShmGetImage` or the compositor's capture API works, subject to the
screen's access controls. Tools differ by session: `grim` for wlroots,
`spectacle` for Plasma, GNOME's built-in screenshot UI, `flameshot` with portal
support. An application that calls `XGetImage` unconditionally will fail or
capture black frames under Wayland.

## Settings and state

Follow the XDG base directory specification instead of writing next to the
binary:

| Variable | Default | Use |
| --- | --- | --- |
| `XDG_CONFIG_HOME` | `~/.config` | User configuration |
| `XDG_DATA_HOME` | `~/.local/share` | User data, icons, desktop files |
| `XDG_STATE_HOME` | `~/.local/state` | Logs, history, window state |
| `XDG_CACHE_HOME` | `~/.cache` | Regenerable cache |
| `XDG_RUNTIME_DIR` | `/run/user/<uid>` | Sockets, ephemeral files, 0700 |

GSettings with a compiled schema is the GNOME-native route and works on other
desktops too. KConfig (`~/.config/<app>rc`, `KConfigGroup`) is the KDE-native
route. Both support defaults, migration and `dconf`/`kwriteconfig` inspection.
Never store settings in a file inside the installation prefix; it is read-only
for normal users and wiped on upgrade.

Secrets belong in the Secret Service API (GNOME Keyring, KWallet) or the
`org.freedesktop.portal.Secret` portal, not in a plain JSON file. If the
platform keyring is unavailable, fail closed rather than silently writing
plaintext.

## Single instance

Users expect a second launch to raise the existing window, not start a second
copy that fights over the same files.

- **GApplication/GTK**: register an application ID; the second process forwards
  its command line to the first (`G_APPLICATION_HANDLES_COMMAND_LINE`) and
  exits. `DBusActivatable=true` extends this to launcher starts.
- **Qt**: `QLockFile` in `QStandardPaths::RuntimeLocation`, or a D-Bus service
  with `QDBusConnection::sessionBus().registerService`. `QtSingleApplication`
  is not part of Qt 6; do not copy Qt 5 snippets.
- **Rust**: `single-instance` crate, or a D-Bus name plus `zbus`.
- **Electron**: `app.requestSingleInstanceLock()` and the
  `second-instance` event.

The lock must live in the runtime directory, not in `/tmp` with a predictable
name, or another user can block the application.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| App not in the menu | Desktop file not in an XDG data dir, or `NoDisplay=true` | Install to `~/.local/share/applications`, run `update-desktop-database` |
| Menu entry does nothing | `Exec` path wrong, or `TryExec` hides it | Run the exact `Exec` line in a terminal; check `desktop-file-validate` |
| Generic icon in taskbar | `StartupWMClass` or app ID mismatch | Match the window class and `.desktop` basename |
| Two icons for one app | Different `StartupWMClass` per window, or a separate process | Set one application ID; use single-instance forwarding |
| File type has no application | MIME database not updated, or no `MimeType=` | `update-mime-database`, re-check `xdg-mime query filetype` |
| Notification never appears | No daemon, or sandbox blocks the bus name | Fall back; use the Notification portal inside Flatpak |
| Tray icon missing | No StatusNotifier host (common on GNOME) | Make the feature optional, or ship a GNOME extension |
| Global shortcut ignored | X11 grab attempted on Wayland | Use GlobalShortcuts portal or KGlobalAccel |
| Dialog cannot see files | Sandbox without filesystem permission | Use the FileChooser portal, request the narrowest path |
| App starts twice from the launcher | `DBusActivatable` without a service file, or no lock | Add the `.service` file or a runtime lock |
| Settings lost on upgrade | Written inside the install prefix | Move to `XDG_CONFIG_HOME` |
| Clipboard empty after copy | Source process exited | Use a clipboard manager or keep the owner alive |

## Verification

```bash
# Desktop entry syntax and visibility
desktop-file-validate org.example.Hello.desktop
update-desktop-database ~/.local/share/applications
gtk-launch org.example.Hello

# Identity consistency
gdbus call --session --dest org.freedesktop.DBus \
  --object-path /org/freedesktop/DBus \
  --method org.freedesktop.DBus.GetNameOwner org.example.Hello

# MIME association
xdg-mime query filetype sample.hello
xdg-mime query default application/x-hello

# Notification path
gdbus call --session --dest org.freedesktop.Notifications \
  --object-path /org/freedesktop/Notifications \
  --method org.freedesktop.Notifications.GetCapabilities

# Portal availability
gdbus introspect --session --dest org.freedesktop.portal.Desktop \
  --object-path /org/freedesktop/portal/desktop | grep -E "interface|FileChooser"

# Sandbox denials
flatpak run --log-session-bus org.example.Hello 2>&1 | grep -i denied
```

Success is observable: the launcher entry appears without a logout, `gio launch`
opens the app, the taskbar shows the intended icon, `xdg-open` routes the file
type to your app, a notification appears and its action fires, and the same
behaviour holds in the packaged build. Test under both Plasma and GNOME if both
are supported; tray and shortcut behaviour differ by design, not by accident.

## Sources and related pages

Primary specifications: Desktop Entry Specification, MIME Applications
Specification, Notification Specification, shared-mime-info, D-Bus
specification, and the xdg-desktop-portal documentation. Toolkit wrappers and
desktop-specific behaviour change between releases; confirm flags against the
documentation for the desktop version in use.

Next: `references/platforms/linux/packaging.md` to install these files correctly,
`references/platforms/linux/desktop.md` for Plasma/GNOME specifics, and
`references/engineering/design/accessibility-i18n.md` for the accessibility contract these
interfaces participate in.

## Related

- `references/platforms/linux/desktop-frameworks.md` — Linux desktop frameworks: choosing and using a GUI toolkit
- `references/platforms/linux/desktop.md` — Linux desktop environments and integration
- `references/platforms/linux/packaging.md` — Linux packaging: from build output to installable software

