---
title: "Linux systems for developers"
topic: "platforms/linux/linux"
scope: "How the Linux system model works and which commands diagnose permissions, services, display, audio, libraries and resources"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://docs.kernel.org/
  - https://man7.org/linux/man-pages/
  - https://refspecs.linuxfoundation.org/FHS_3.0/fhs/index.html
  - https://www.freedesktop.org/software/systemd/man/latest/
  - https://wayland.freedesktop.org/
related:
  - references/platforms/linux/distributions.md
  - references/platforms/linux/desktop.md
  - references/platforms/linux/desktop-integration.md
---

# Linux systems for developers

Linux is not one platform. The kernel is shared, but the init system, display
server, audio server, package manager, security module and desktop toolkit vary
by distribution and by session. Most "it works on Linux" failures come from
assuming one of those layers behaves like another.

This page explains the system model that application and build work depends on,
then gives the commands that answer real questions: why a service cannot bind a
port, which library a binary actually loads, why a process was killed, or why an
application starts under X11 when the session is Wayland.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The system model](#the-system-model)
- [Permissions and privilege](#permissions-and-privilege)
- [Processes, namespaces and resource limits](#processes-namespaces-and-resource-limits)
- [Init and services](#init-and-services)
- [IPC, D-Bus and portals](#ipc-d-bus-and-portals)
- [Display: Wayland and X11](#display-wayland-and-x11)
- [Graphics, audio and input](#graphics-audio-and-input)
- [Shared libraries and loading](#shared-libraries-and-loading)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A program behaves differently on two Linux machines and you need to find the
  layer that differs.
- A service fails to start, cannot reach a device, or cannot bind a port.
- You need to package or sandbox an application and must know which paths,
  sockets and permissions it actually uses.
- A build links against the wrong library version or fails to find a `.so`.
- Read `linux-distributions.md` instead when the question is which package name
  or toolchain a distribution uses.
- Read `linux-desktop.md` instead when the question is KDE, GNOME, Wayland
  protocol behaviour or theming.

## The system model

A running Linux system is layers, each with its own failure modes:

```text
application (GTK/Qt/CLI)  ->  toolkit, libc, language runtime
        |                                   |
   display server / portals            shared libraries (ld.so)
        |                                   |
   D-Bus, PipeWire, udev, logind       kernel syscalls
        |                                   |
        +----------- systemd (PID 1) -------+
                          |
                 kernel: scheduler, VFS, net, DRM, cgroups
```

The kernel exposes mechanisms; the distribution chooses policy: which init
runs, which security module is active, which audio server owns the devices,
which display server the session starts. Diagnose from the bottom up. A GUI bug
that only appears under one compositor is usually a protocol or environment
difference, not a toolkit bug.

### Kernel, libc, userspace

The kernel interface is stable in the sense that old syscalls keep working; it
is not portable to other Unixes. Userspace talks to it through libc (glibc on
most distributions, musl on Alpine, bionic on Android). libc differences matter:
glibc's name service switch, locale handling and symbol versioning do not exist
in musl. A binary built on glibc is not generally portable to Alpine, and a
binary built against a newer glibc refuses to start on an older one with
`version 'GLIBC_2.xx' not found`.

The filesystem hierarchy is standardised by FHS, with the modern twist that most
distributions merge `/bin` and `/sbin` into `/usr`:

| Path | Contents | Belongs to |
| --- | --- | --- |
| `/usr/bin`, `/usr/sbin` | Executables | Packages; `/usr/local` for locally built |
| `/usr/lib` | Shared libraries, internal executables | Packages |
| `/etc` | Host configuration | Administrator, packages ship defaults |
| `/var` | Mutable state: databases, caches, logs, spool | Services |
| `/run` | Runtime state, tmpfs, cleared on boot | Services |
| `/tmp` | Temporary files, often cleared on boot | Any user |
| `/home/<user>` | User data and per-user config (`~/.config`, `~/.local`) | User |
| `/opt` | Self-contained third-party trees | Vendor |
| `/srv` | Data served by this host | Administrator |
| `/proc`, `/sys` | Kernel and process views | Kernel |
| `/dev` | Device nodes, managed by devtmpfs/udev | Kernel + udev |

Never write application state into `/usr` or the installation prefix. A
read-only `/usr` is normal on immutable distributions, and Flatpak applications
see a different root entirely.

## Permissions and privilege

Traditional Unix permissions are three triples: owner, group, other, each with
read, write and execute. Directories use execute as "may traverse". Numeric
modes are octal: `644` is `rw-r--r--`, `755` is `rwxr-xr-x`, `600` is owner-only.

```bash
id                              # uid, gid, supplementary groups
umask                           # 022 -> new files 644, new dirs 755
chmod 750 deploy.sh
chown app:app /var/lib/app
```

Three special bits change behaviour:

| Bit | On a file | On a directory |
| --- | --- | --- |
| setuid | Runs with the file owner's uid | Ignored on Linux |
| setgid | Runs with the file group's gid | New entries inherit the directory's group |
| sticky | Ignored | Only the owner may delete or rename entries (`/tmp`) |

`setuid` shell scripts are ignored by the kernel for good reason; use a small
compiled helper or a service. Modern privilege separation prefers capabilities
over setuid root:

```bash
getcap /usr/bin/ping
sudo setcap cap_net_bind_service=+ep ./server
getcap ./server
```

Capabilities attach to the binary, so replacing it drops them. They also
survive copies only if the filesystem preserves extended attributes; `cp -a`
does, a naive archive may not. A process can drop capabilities but cannot regain
them once dropped.

ACLs add per-user and per-group entries without changing the owner triple:

```bash
setfacl -m u:alice:rw /srv/app/config.yml
getfacl /srv/app/config.yml
setfacl -d -m u:alice:rw /srv/app     # default ACL for new files
```

Mandatory access control sits beside this: SELinux on Fedora, RHEL and recent
openSUSE; AppArmor on Ubuntu, Debian and SUSE. A denial looks like `Permission
denied` even when the mode bits allow the operation. Check the audit log
(`ausearch -m avc -ts recent` for SELinux, `journalctl -k | grep -i apparmor`
or `dmesg | grep -i denied` for AppArmor) before changing modes.

## Processes, namespaces and resource limits

A process has a pid, a user, a set of open file descriptors, a working
directory, an environment and a cgroup. `ps` and `/proc/<pid>` show all of it:

```bash
ps -eo pid,ppid,user,%cpu,%mem,stat,cmd --sort=-%cpu | head
ls -l /proc/$$/fd
tr '\0' '\n' < /proc/$$/environ | sort
cat /proc/$$/limits
```

Namespaces are what containers are made of: mount, pid, network, user, uts,
ipc, cgroup and time. A process sees only its namespaces.

```bash
lsns                                  # namespaces on the host
unshare --user --map-root-user --mount --pid --fork bash
nsenter -t 1234 -n ss -ltnp           # enter a process's network namespace
```

cgroup v2 is a single hierarchy at `/sys/fs/cgroup`. systemd places every
service and user session in a cgroup, which is the cleanest way to limit a
workload without writing cgroup files by hand:

```bash
systemd-run --user --scope -p MemoryMax=2G -p CPUQuota=50% ./build-and-test
systemd-cgtop
```

`MemoryMax` is a hard limit: exceeding it triggers the cgroup OOM killer, not a
malloc failure. `MemoryHigh` throttles first and is usually the better first
step. For a service, put the same settings in the unit file under `[Service]`.

## Init and services

systemd is PID 1 on Arch, CachyOS, Debian, Ubuntu, Fedora, openSUSE, NixOS and
most others. Alpine uses OpenRC, Gentoo supports either, Void uses runit. The
commands below assume systemd; the concepts (a supervised process, a restart
policy, a journal) map to the others.

A minimal service that is safe by default:

```ini
# /etc/systemd/system/example-api.service
[Unit]
Description=Example API
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=/usr/local/bin/example-api --config /etc/example/config.toml
User=example
Group=example
WorkingDirectory=/var/lib/example
Environment=RUST_LOG=info
Restart=on-failure
RestartSec=2
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
ReadWritePaths=/var/lib/example
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
```

`Type=notify` is better when the program calls `sd_notify` after it is ready;
using it without that call leaves the unit "activating" until timeout.
`ProtectSystem=strict` makes `/usr` and `/etc` read-only, so every writable path
must be listed in `ReadWritePaths` — this is where most `226/NAMESPACE` failures
come from.

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now example-api.service
systemctl status example-api.service
journalctl -u example-api.service -f
systemd-analyze verify /etc/systemd/system/example-api.service
```

User services run without root and are the right place for desktop helpers:

```bash
systemctl --user enable --now my-agent.service
loginctl enable-linger "$USER"     # keep user services after logout
systemctl --user status my-agent
```

Timers replace cron for supervised jobs: a `.timer` unit with `OnCalendar=` or
`OnUnitActiveSec=` activates a matching `.service`. `systemd-analyze calendar
"Mon *-*-* 03:00:00"` checks an expression before installing it.

## IPC, D-Bus and portals

D-Bus is the desktop's message bus. The **system bus** carries privileged
services (logind, NetworkManager, UPower); the **session bus** carries
per-user desktop services. A method call names a bus name, object path,
interface and method.

```bash
busctl --user list
busctl introspect org.freedesktop.Notifications /org/freedesktop/Notifications
dbus-monitor --session "type='signal',interface='org.freedesktop.portal.*'"
gdbus call --session --dest org.freedesktop.DBus \
  --object-path /org/freedesktop/DBus \
  --method org.freedesktop.DBus.ListNames
```

Activation is lazy: starting a client can start the service that owns its bus
name. A missing `.service` file in `/usr/share/dbus-1/services/` produces
"could not connect" or a timeout rather than a clear "not installed".

Portals are the sandbox-safe front door to desktop capabilities. A Flatpak or
Snap application cannot open arbitrary files or capture the screen directly; it
calls `org.freedesktop.portal.Desktop`, and a backend implementation
(`xdg-desktop-portal-gtk`, `-kde`, `-wlr`) shows the picker or performs the
capture.

| Portal | Used for |
| --- | --- |
| `FileChooser` | Open/save dialogs without filesystem access |
| `OpenURI` | Open a URL or file with the user's handler |
| `Screenshot`, `ScreenCast` | Screenshots and PipeWire screen capture |
| `GlobalShortcuts` | Shortcuts on Wayland, where grabs are forbidden |
| `Notification` | Desktop notifications from sandboxed apps |
| `Secret` | Keyring access through the secret service |
| `Settings` | Theme, colour scheme, font settings |
| `Background` | Run in the background with user consent |
| `Inhibit` | Prevent suspend or logout |

```bash
systemctl --user status xdg-desktop-portal xdg-desktop-portal-gtk
gdbus introspect --session --dest org.freedesktop.portal.Desktop \
  --object-path /org/freedesktop/portal/desktop
flatpak permission-show org.example.App
```

If a file dialog never appears inside a sandbox, the portal backend is missing
or the app is using a toolkit path that bypasses the portal. Test outside the
sandbox first; a dialog that works unsandboxed and fails sandboxed is a portal
problem, not a widget problem.

## Display: Wayland and X11

An X11 session has one X server owning the screen; clients draw through it and
any client can read any other client's input and windows unless a security
extension says otherwise. Wayland has a compositor owning the screen; clients
render into buffers and receive input only for their own surfaces. The
compositor is the display server, the window manager and the input router.

```bash
echo "$XDG_SESSION_TYPE"                    # wayland or x11
loginctl show-session "$XDG_SESSION_ID" -p Type -p Remote
wayland-info                                # globals a Wayland client can see
```

Consequences that change application design:

| Area | X11 | Wayland |
| --- | --- | --- |
| Global input capture | Possible (with grabs) | Forbidden; use the GlobalShortcuts portal |
| Screen capture | XSHM/XComposite | PipeWire through the ScreenCast portal |
| Window position | Client can request absolute position | Compositor decides; no absolute placement |
| Clipboard | X selection, readable by many clients | Compositor-mediated, focus-bound |
| Fractional scaling | Toolkit-level scaling | `fractional-scale-v1`; toolkit support varies |
| Client-side decorations | Optional | Negotiated via `xdg-decoration`; compositor may insist |
| Activation/focus | Client can raise itself | Needs an activation token (`xdg-activation`) |

Toolkit selection matters. Qt and GTK both support Wayland, but an application
may still start through XWayland if the platform plugin cannot initialise:

```bash
QT_QPA_PLATFORM=wayland ./app
GDK_BACKEND=wayland ./app
QT_QPA_PLATFORM=xcb ./app          # explicit XWayland fallback
```

Do not force one backend in production without testing both. XWayland remains
necessary for older applications and for features the compositor does not
implement.

## Graphics, audio and input

The graphics stack is kernel DRM/KMS plus userspace drivers. Rendering nodes are
`/dev/dri/renderD128` and friends; access is granted through the `render` group
(often also `video`). A container that needs GPU access must be given the device
and the group, not just `--privileged`.

```bash
lspci -k | grep -A 3 -E 'VGA|3D|Display'
ls -l /dev/dri/
vulkaninfo --summary
glxinfo -B                       # X11 or XWayland only
drm_info                         # kernel modesetting state
nvidia-smi                       # proprietary NVIDIA only
vainfo                           # VA-API encode/decode support
```

Mesa provides open-source OpenGL and Vulkan drivers for Intel, AMD and, through
NVK, newer NVIDIA hardware. The proprietary NVIDIA driver has its own OpenGL,
Vulkan and EGL implementations and behaves differently under Wayland and in
containers. When a GPU application fails on one machine, identify the driver
before changing application code.

Audio is PipeWire on current Fedora, Ubuntu, Arch, openSUSE and most others;
PulseAudio remains on older installations; ALSA is the kernel interface beneath
both. PipeWire's PulseAudio compatibility means `pactl` and most applications
keep working.

```bash
wpctl status
wpctl set-volume @DEFAULT_AUDIO_SINK@ 40%
pactl info
aplay -l
systemctl --user status pipewire pipewire-pulse wireplumber
```

Audio devices are per-user resources. A system service that tries to play sound
usually fails because it has no session; run a user service or hand the stream
to a session agent. JACK clients run through `pipewire-jack` on PipeWire
systems.

Input devices are kernel evdev nodes under `/dev/input/`, but Wayland clients do
not read them directly — the compositor does, using libinput, and forwards
events. Only privileged tools inspect the devices:

```bash
sudo libinput list-devices
sudo evtest /dev/input/event5
udevadm monitor --udev --property
```

This is why a global hotkey library that works on X11 silently does nothing on
Wayland: there is no protocol for it outside the portal.

## Shared libraries and loading

An ELF binary records the libraries it needs by soname (`libssl.so.3`), not by
path. The dynamic loader searches `DT_RPATH`, `LD_LIBRARY_PATH` (ignored for
setuid binaries), `DT_RUNPATH`, `/etc/ld.so.cache` and the default directories.

```bash
readelf -d ./app | grep -E 'NEEDED|RPATH|RUNPATH'
objdump -p ./app | grep NEEDED
ldconfig -p | grep libssl
LD_DEBUG=libs ./app 2>&1 | head -40
```

`ldd` executes the loader on the binary; do not run it on untrusted files. Use
`readelf -d` or `objdump -p` for inspection. For a self-contained application,
set a relative runpath so the loader finds libraries next to the executable:

```bash
patchelf --set-rpath '$ORIGIN/../lib' ./bin/app
```

Static linking removes the loader problem but not all libc coupling: glibc's
NSS and locale modules load dynamically, so a fully static glibc binary can warn
or fail at runtime. musl static builds are more predictable for small tools, at
the cost of musl's different behaviour under threads, DNS and locale. LGPL
libraries (Qt, for one) have relinking obligations that make static linking a
licensing question as well as a technical one.

## Failure modes

| Symptom | Likely cause | Diagnosis and fix |
| --- | --- | --- |
| `error while loading shared libraries: libfoo.so.1` | Runtime package missing, or library outside the loader path | `readelf -d`; install the runtime package; `ldconfig`; avoid `LD_LIBRARY_PATH` in production |
| `version 'GLIBC_2.39' not found` | Built on a newer glibc than the target | Build in the oldest supported environment or container; check `objdump -T` symbol versions |
| `Permission denied` despite `755` | SELinux/AppArmor, `noexec` mount, or missing capability | `ls -l`, `findmnt -no OPTIONS /`, audit log, `getcap` |
| Service exits with `203/EXEC` | Wrong `ExecStart` path or bad shebang | Use an absolute path; run the command manually as the service user |
| Service exits with `226/NAMESPACE` | Sandbox directive hides a path it needs | Add `ReadWritePaths`, relax `ProtectHome`/`ProtectSystem` minimally |
| Cannot bind port 80 | Unprivileged port | Grant `cap_net_bind_service`, use a reverse proxy, or a socket unit |
| Process killed under load | cgroup memory limit / host OOM | `dmesg -T` and look for OOM kills; raise `MemoryMax`; find the leak |
| `Too many open files` | `RLIMIT_NOFILE` too low | `ulimit -n`, `LimitNOFILE=` in the unit |
| App starts as X11 on a Wayland session | Toolkit backend fallback | Check `XDG_SESSION_TYPE`; set `QT_QPA_PLATFORM`/`GDK_BACKEND`; check for missing Wayland plugins |
| No audio from a daemon | No user session / wrong bus | Run as `systemctl --user`; check `wpctl status` as that user |
| `Text file busy` when rebuilding | Writing over a running executable | Build to a temp path and `rename(2)` over it, or stop the process |
| Dev server misses file changes | inotify watch limit | `sysctl fs.inotify.max_user_watches`; raise it in `/etc/sysctl.d/` |
| Tray icon missing in GNOME | GNOME has no legacy tray | Use StatusNotifierItem and the AppIndicator extension (see `linux-desktop.md`) |

## Verification

After changing a service, library path or sandbox profile, verify from the same
context that failed:

```bash
systemctl daemon-reload && systemctl restart example-api
systemctl status example-api --no-pager
journalctl -u example-api -n 50 --no-pager
ss -ltnp | grep example-api
ps -o pid,user,group,cmd -C example-api
readelf -d "$(command -v example-api)" | grep -E 'RPATH|RUNPATH'
```

A unit that is `active (running)` but not listening is a different failure from
one that restarts in a loop. Check both the process state and the observable
behaviour (port, socket, log line) before calling the change verified.

## Sources

- Linux kernel documentation: <https://docs.kernel.org/> (cgroup v2, DRM, input).
- Linux man-pages: <https://man7.org/linux/man-pages/> (`capabilities(7)`,
  `namespaces(7)`, `cgroups(7)`, `ld.so(8)`).
- Filesystem Hierarchy Standard 3.0:
  <https://refspecs.linuxfoundation.org/FHS_3.0/fhs/index.html>.
- systemd manual: <https://www.freedesktop.org/software/systemd/man/latest/>.
- Wayland: <https://wayland.freedesktop.org/> and
  <https://wayland.app/protocols/> for protocol status.
- PipeWire: <https://pipewire.org/>; libinput:
  <https://wayland.freedesktop.org/libinput/doc/latest/>.

## Related

- `references/platforms/linux/distributions.md` — package names,
  toolchains and release models per distribution family.
- `references/platforms/linux/desktop.md` — Plasma, GNOME, portals and
  Wayland integration behaviour.
- `references/platforms/linux/desktop-integration.md` — the desktop files, D-Bus calls and
  portal interfaces an application must implement.
- `references/engineering/debugging/debugging.md` — systematic diagnosis when the command
  output does not explain the failure.
