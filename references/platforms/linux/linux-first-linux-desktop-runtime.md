---
title: "Linux desktop and service runtime: systemd, Wayland, X11, KDE and GNOME"
topic: "platforms/linux/linux-first-linux-desktop-runtime"
scope: "Session and service lifecycles, Wayland/X11 differences, KDE and GNOME integration, portals, and evidence that separates unit validation from a running desktop service"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://systemd.io/
  - https://wayland.freedesktop.org/
  - https://www.freedesktop.org/wiki/Software/systemd/
  - https://docs.kde.org/
  - https://docs.gtk.org/
related:
  - references/platforms/linux/desktop-integration.md
  - references/platforms/linux/desktop-frameworks.md
  - references/platforms/linux/linux-first-linux-native-testing.md
  - labs/linux-platform-contract/README.md
---

# The Linux desktop and service runtime

Linux application behaviour depends on more than a toolkit version. A process
may be launched by a systemd user unit, a desktop entry, a D-Bus activation or a
terminal. It may inherit a Wayland socket, an XWayland display, both, or
neither. Its lifecycle may be tied to a graphical session or survive logout.
The desktop portal may mediate file access, or the app may be unconfined and
open the path directly.

This page describes the runtime seams and how to observe them. It does not
repeat toolkit selection or the full desktop-entry format; those live in
`references/platforms/linux/desktop-frameworks.md` and
`references/platforms/linux/desktop-integration.md`.

## Contents

- [Two session models in one desktop](#two-session-models-in-one-desktop)
- [systemd units: verify is not start](#systemd-units-verify-is-not-start)
- [D-Bus as a lifecycle and IPC contract](#d-bus-as-a-lifecycle-and-ipc-contract)
- [Portals: the sandbox-safe path](#portals-the-sandbox-safe-path)
- [KDE and GNOME integration](#kde-and-gnome-integration)
- [Wayland and X11 smoke tests](#wayland-and-x11-smoke-tests)
- [Session lifecycle](#session-lifecycle)
- [Workflow](#workflow)
- [Failure modes](#failure-modes)
- [Validation](#validation)
- [Sources and related pages](#sources-and-related-pages)

## Two session models in one desktop

On KDE Plasma 6 with a Wayland session, the observable environment often looks
like this:

```text
XDG_SESSION_TYPE=wayland
XDG_CURRENT_DESKTOP=KDE
WAYLAND_DISPLAY=wayland-1
DISPLAY=:0                 # XWayland, not necessarily a bare X server
XDG_RUNTIME_DIR=/run/user/1000
DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus
```

A toolkit can select Wayland, X11 or a headless backend. The same application
may behave differently in each:

| Capability | Wayland | X11 / XWayland |
| --- | --- | --- |
| Global input capture | Not generally allowed; use a portal | `XGrabKey` possible, subject to policy |
| Window position | Compositor-controlled | Client can request coordinates |
| Clipboard | `wl_data_device`; primary selection varies | `PRIMARY`, `CLIPBOARD` selections |
| Screen capture | Portal / PipeWire consent | XShm or compositor-specific capture |
| DPI scaling | Per-surface, compositor policy | Xft/GTK/Qt scaling, server DPI |
| Activation | `xdg-activation` protocol | `_NET_ACTIVE_WINDOW` |
| Tray | StatusNotifier/DBusMenu | XEmbed legacy path |

Use the environment only as a hint. Query the backend at runtime: GDK exposes
`GDK_BACKEND`, Qt has `QGuiApplication::platformName()`, and a native client
can inspect whether `wl_display_connect` or `XOpenDisplay` succeeds. Then
record what actually connected.

## systemd units: verify is not start

A systemd unit has a syntax and a dependency graph that can be checked without
starting it:

```bash
systemd-analyze verify --user ./systemd/platform-contract.service
systemctl --user cat platform-contract.service
systemctl --user status platform-contract.service
journalctl --user -u platform-contract.service -b
```

`systemd-analyze verify` checks that the unit parses, that directives are known
and that referenced units and executables are discoverable. It does not prove
that the service can bind its socket, read its configuration, talk to the
session bus or survive a restart. Start it and inspect the result if the service
is the claim.

A hardened user service can use:

```ini
[Service]
Type=dbus
BusName=org.freebuff.PlatformContract
ExecStart=/usr/bin/platform-contract-dbus
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=read-only
PrivateTmp=yes
RestrictAddressFamilies=AF_UNIX
MemoryDenyWriteExecute=yes
CapabilityBoundingSet=
SystemCallArchitectures=native
```

These directives are not decoration. `ProtectHome=read-only` will break an app
that writes to `$HOME`; `PrivateTmp=yes` gives it a different `/tmp`;
`RestrictAddressFamilies=AF_UNIX` denies IP sockets; `MemoryDenyWriteExecute`
breaks JITs and some language runtimes. Choose hardening from the service's
actual needs, then test the service, not only the unit file.

### User versus system units

| Unit scope | Location | Use |
| --- | --- | --- |
| User | `~/.config/systemd/user/` | Per-user daemon, session integration, no root |
| System | `/etc/systemd/system/` | Machine-wide service, boot before login |
| Transient | `systemd-run --user` | Test a command under the user manager |

A user unit is usually the right default for a desktop application daemon. It
can access the user's session bus and runtime directory without elevation. A
system unit needs an explicit user, hardening and a plan for secrets and device
access. Do not install a system unit just to avoid learning the user manager.

## D-Bus as a lifecycle and IPC contract

D-Bus is both an IPC mechanism and an activation mechanism. A service can be
started on first method call if a `.service` file names it and the bus can
activate it. The bus name is the stable contract; the executable path is an
implementation detail.

Check a session service without writing a client:

```bash
busctl --user list | grep org.freedesktop.portal.Desktop
busctl --user introspect org.freedesktop.Notifications \
  /org/freedesktop/Notifications org.freedesktop.Notifications
busctl --user call org.freedesktop.Notifications \
  /org/freedesktop/Notifications org.freedesktop.Notifications GetCapabilities
```

For an owned service, use a private bus in tests so a developer's session does
not interfere:

```bash
dbus-run-session -- bash -c '
  ./build/platform-contract-dbus &
  busctl --user call org.freebuff.PlatformContract \
    /org/freebuff/PlatformContract \
    org.freebuff.PlatformContract Ping
'
```

The lab's service returns `s "Pong"` and `s "linux"` on a private session bus.
That is integration evidence for D-Bus marshalling, name ownership and method
dispatch. It is not evidence that a desktop environment will activate the
service or that a sandbox will allow the name.

## Portals: the sandbox-safe path

`xdg-desktop-portal` provides mediated APIs for files, notifications, screen
capture, shortcuts and opening URIs. The portal backend is desktop-specific:
KDE and GNOME implement different pieces and may prompt differently.

Use a portal when the application is sandboxed or when the operation inherently
needs user consent. Do not use a portal as a generic replacement for a direct
file path in an unconfined CLI; it adds asynchronous UI and a different failure
model. Test both the portal-present and portal-absent paths if the application
supports both.

On this host the portal name was present:

```text
org.freedesktop.portal.Desktop   xdg-desktop-por
org.freedesktop.Notifications    plasmashell
org.kde.plasmashell              plasmashell
```

That is a KDE session observation. It does not prove GNOME portal behaviour.

## KDE and GNOME integration

Both desktops consume freedesktop specifications, but their defaults differ.

| Surface | KDE Plasma 6 | GNOME |
| --- | --- | --- |
| Settings | KConfig (`kreadconfig6`, `kwriteconfig6`) | GSettings/dconf |
| Notifications | Plasma notification service | GNOME Shell notification daemon |
| Tray | StatusNotifierItem | AppIndicator extension or Shell integration |
| Shortcuts | KGlobalAccel / portal | Mutter / portal |
| File chooser | KDE portal backend | GTK portal backend |
| Theming | Breeze, Qt/KDE integration | Adwaita, GTK/libadwaita |

A desktop entry is the common launch contract. Validate it and the AppStream
metadata rather than assuming a menu entry will appear:

```bash
desktop-file-validate myapp.desktop
appstreamcli validate --no-net myapp.metainfo.xml
update-desktop-database ~/.local/share/applications
```

The Phase 7 host has KDE, not GNOME. KDE session and portal names were observed;
GNOME was only documented. Do not turn that into "tested on both desktops".

## Wayland and X11 smoke tests

A Wayland client can connect and enumerate globals without opening a window:

```bash
XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1 ./wayland-probe
```

A headless compositor gives a reproducible path in CI or on a machine without a
desktop:

```bash
runtime=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
weston --backend=headless-backend.so --socket=contract-test --idle-time=0 &
wpid=$!
sleep 1
XDG_RUNTIME_DIR="$runtime" WAYLAND_DISPLAY=contract-test ./wayland-probe
kill "$wpid"
```

Headless Weston uses a software renderer. It proves protocol connection,
registry enumeration and a toolkit's ability to create a surface. It does not
prove a GPU path, a monitor's fractional scaling, a compositor-specific
protocol or a human-visible window.

For X11, check whether `DISPLAY` reaches a bare server or XWayland:

```bash
xdpyinfo -display :0 | head
xrandr --display :0
```

On KDE Wayland, `DISPLAY=:0` is commonly XWayland. An X11 client that works
there has exercised the X11 protocol through XWayland, not a bare Xorg server.
If X11 is a supported target, test a real Xorg session or an X server such as
Xvfb; do not relabel XWayland.

## Session lifecycle

A desktop app may need to:

- start once per user session and exit at logout;
- survive logout for background work;
- restart after a crash without spawning duplicates;
- activate on D-Bus or a desktop file;
- avoid holding a session bus connection across suspend.

Use `PartOf=graphical-session.target`, `WantedBy=graphical-session.target`,
`Restart=on-failure` and a single-instance lock or bus name. Test logout,
restart and duplicate launch if those are requirements. A unit that only
starts manually does not prove session integration.

## Workflow

1. Identify the session (`XDG_SESSION_TYPE`, `WAYLAND_DISPLAY`, `DISPLAY`,
   `DBUS_SESSION_BUS_ADDRESS`) and record whether XWayland is present.
2. Validate the user unit with `systemctl --user daemon-reload` and
   `systemd-analyze --user verify`; this is static verification, not a start.
3. Run a transient unit with `systemd-run --user` and inspect its journal and
   properties before testing the installed unit.
4. Start a private session bus with `dbus-run-session` and call the service by
   its owned bus name and object path.
5. Exercise Wayland with `wayland-info`, a headless Weston compositor, and an
   X11 connection through XWayland; label each path separately.
6. Check portal names and KDE/GNOME integration only in the session that
   actually provides them; do not infer GNOME from shared specifications.
7. Stop and remove test units, then record the unexecuted desktop, portal and
   activation paths.

## Failure modes

| Symptom | Cause | Check |
| --- | --- | --- |
| `cannot open display` | No Wayland/X socket or wrong env | `echo $WAYLAND_DISPLAY $DISPLAY`; try `wayland-info` and `xdpyinfo` |
| GTK/Qt app uses X11 unexpectedly | Toolkit backend selection, portal or plugin | Set `GDK_BACKEND`/`QT_QPA_PLATFORM`; print the backend in the app |
| Service starts then exits | `Type` mismatch, bus name taken, config path | `systemctl --user status`; journal; run `ExecStart` by hand |
| `systemd-analyze verify` passes, start fails | Missing runtime file, permission, executable path | Inspect `status` and journal, not the unit text only |
| Portal call hangs | No portal backend or user prompt hidden | Check `busctl --user list`; run with a visible session |
| Notification works in terminal, not Flatpak | Sandbox lacks portal/notification permission | Check Flatpak `finish-args` and portal logs |
| X11 global shortcut fails on Wayland | Protocol forbids it | Use the GlobalShortcuts portal or desktop-specific API |
| Headless test passes but GUI is blank | Software renderer, missing font, portal or surface commit | Capture a real screenshot on a real session; inspect renderer |

## Validation

For the Phase 7 host:

```bash
cd labs/linux-platform-contract
make all
./build/wayland-probe          # KDE Wayland session
./build/x11-probe              # XWayland display :0
python3 tests/verify_units.py build/platform-contract-dbus
dbus-run-session -- bash -c './build/platform-contract-dbus & ...'
systemd-run --user --wait --pipe ./build/platform-contract selftest /tmp/pc
```

Observed: Wayland reported a connected compositor with 69 globals; headless
Weston reported 21; X11 reported X.Org protocol 11; the D-Bus service returned
`Pong` and `linux`; `systemd-analyze verify` passed; and a transient user
service ran the selftest successfully.

Not observed: GNOME, a bare Xorg session, a real GPU presentation, portal
dialogs, session logout/relogin, or a Flatpak sandbox.

## Sources and related pages

- systemd: https://systemd.io/
- Wayland: https://wayland.freedesktop.org/
- freedesktop specifications: https://www.freedesktop.org/wiki/Specifications/
- KDE documentation: https://docs.kde.org/
- GTK documentation: https://docs.gtk.org/
- `references/platforms/linux/desktop-integration.md`
- `references/platforms/linux/desktop-frameworks.md`
- `references/platforms/linux/linux-first-linux-native-testing.md`
- `labs/linux-platform-contract/README.md`
