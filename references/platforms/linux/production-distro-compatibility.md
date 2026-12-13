---
title: "Linux distribution compatibility: CachyOS, Arch, Debian, Ubuntu and Fedora"
topic: "platforms/linux/production-distro-compatibility"
scope: "A practical compatibility matrix for package dependencies, glibc and ABI, filesystem behaviour, systemd, permissions, desktop integration and runtime diagnostics across five Linux distributions"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.debian.org/doc/debian-policy/
  - https://www.ubuntu.com/about/release-cycle
  - https://docs.fedoraproject.org/en-US/packaging-guidelines/
  - https://wiki.archlinux.org/title/System_maintenance
  - https://wiki.archlinux.org/title/Arch_build_system
  - https://man7.org/linux/man-pages/man7/elf.7.html
  - https://www.gnu.org/software/libc/manual/
  - https://systemd.io/
related:
  - references/platforms/linux/linux-first-linux-native-testing.md
  - references/platforms/linux/linux-first-linux-abi-libraries.md
  - references/platforms/linux/production-packaging-lifecycle.md
  - references/platforms/linux/distributions.md
  - labs/linux-package-lifecycle/README.md
---

# Linux distribution compatibility

“Works on Linux” is not a compatibility statement. A binary built on CachyOS
can fail on Debian because it needs a newer GLIBC symbol, an application built
against one Mesa version can behave differently on another, a package can
install on Fedora but not start under SELinux, and a desktop file can be valid
yet invisible because the icon theme differs. Compatibility work separates the
things that actually vary:

- the kernel and its interfaces;
- the C library and symbol versions;
- shared-library SONAMEs and ABI;
- package metadata and dependency resolution;
- filesystem semantics and mount options;
- init/service supervision;
- security policy;
- display protocol and desktop portal implementation;
- the desktop's icon, theme and menu conventions.

Test the layer that can fail. A successful compile on one distribution is
evidence for that toolchain, not for a package on another.

## Workflow

1. Write the support matrix first: distributions, versions, architectures,
   display sessions, package formats and whether each cell is native, VM,
   container or only documented.
2. Establish a baseline binary with a reproducible build. Record compiler,
   linker, libc, architecture and build flags.
3. Inspect the ELF: interpreter, SONAME dependencies, RPATH/RUNPATH, symbol
   versions, PIE, RELRO, BIND_NOW and stack flags.
4. Run the same binary in each target userspace. In containers, mount or copy
   the artifact; do not rebuild inside each container unless the build is part
   of the test.
5. Run the package-manager lifecycle in the distribution that owns the format.
   Verify dependencies are resolved rather than bypassed.
6. Exercise one filesystem-sensitive path, one service/unit check and one
   desktop integration check where the environment supports them.
7. Record the kernel and init system used by each run. A container shares the
   host kernel; a booted VM does not.
8. Repeat the failing cell after a fix, not the whole matrix. Preserve the old
   output as historical evidence.

## Matrix

| Target | Native evidence | Container evidence | What the container does not prove |
| --- | --- | --- | --- |
| CachyOS | host build, execution, KDE Wayland, packages | not applicable | — |
| Arch Linux | `makepkg`, pacman, rolling dependencies | Arch userspace on host kernel | booted init, distro kernel, full policy |
| Debian | DEB build and package metadata | `debian:13-slim` install/run | systemd units, SELinux/AppArmor, desktop |
| Ubuntu | ABI and package expectations | Ubuntu userspace on host kernel | Ubuntu kernel, snaps, cloud-init, policy |
| Fedora | RPM build and package metadata | `fedora:43` install/run | SELinux enforcing, firewalld, systemd |

The table is a test plan, not a claim that every cell ran. The Phase 8 lab runs
CachyOS natively, Arch/Debian/Fedora package lifecycles in containers, and
records Ubuntu as a supported target whose separate booted-system run was not
available. Never turn a shared userspace into a claim about the distribution's
kernel, init or security policy.

## glibc and symbol versions

A binary linked against glibc 2.39 cannot run on a system with glibc 2.36 if it
references a symbol introduced in 2.39. Check the maximum required version:

```bash
readelf --version-info ./app | grep -o 'GLIBC_[0-9.]*' | sort -Vu | tail -5
objdump -T ./app | grep GLIBC_
```

A portable release build should target the oldest glibc the project supports,
not the newest machine in the build farm. Build in the oldest supported
container, or use a manylinux-style baseline, and test the resulting artifact on
the newer targets. Do not “fix” a symbol error by shipping a private glibc:
that creates a second libc in the process and is a source of subtle crashes.

Musl is a different ABI target. A static musl binary can be portable across
distributions, but it also changes DNS resolution, locale behaviour and some
thread/stack assumptions. Test it as a separate artifact, not as a drop-in
replacement for a glibc build.

## Shared libraries and loading

Use `ldd` only on trusted binaries; it can execute the loader. Prefer:

```bash
readelf -d ./app | grep -E 'NEEDED|RPATH|RUNPATH'
objdump -p ./app | grep NEEDED
```

A missing SONAME produces a launch failure that a build test cannot catch.
Check the installed path, not the build tree. `LD_LIBRARY_PATH` can mask a
packaging defect; remove it for the verification run. RPATH pointing at the
build directory is a release defect. A Flatpak or AppImage may legitimately
bundle libraries, but then its runtime and library search path must be tested
inside the sandbox or mounted image.

ABI compatibility is stronger than “same SONAME”. A function can change
behaviour, a struct layout can change without a SONAME bump, or a C++ library
can expose an unstable ABI. For a C library, inspect symbols and document the
ABI policy. For C++, pin the standard library and compiler ABI or expose a C
boundary.

## Package dependencies

Package managers solve different problems:

- `dpkg` installs a local file and reports unmet dependencies; `apt` resolves
  them from repositories.
- `rpm` installs a local file; `dnf` resolves dependencies and repository
  policy.
- `pacman` installs a package and resolves dependencies from configured repos.

Test the real resolver when the package has dependencies. A lab that uses
`--nodeps` or `--force` proves file placement, not a clean installation. If a
dependency is unavailable in a minimal container, install it from that
distribution's repository inside the disposable container, or record the
package as `static-only`.

Dependency names are distribution-specific. `libgtk-4-1` on Debian is not the
same package name as `gtk4` on Arch. Keep a mapping in the recipe and test it;
do not guess from a library filename.

## Filesystem differences

The same program can behave differently because of:

- case sensitivity and Unicode normalization;
- overlayfs versus ext4/btrfs/xfs;
- mount options such as `noexec`, `nosuid` and `nodev`;
- symlink and hardlink policy;
- extended attributes and ACL support;
- `/tmp` cleanup and `PrivateTmp=`;
- `XDG_RUNTIME_DIR` availability and permissions;
- container `/proc` and cgroup visibility.

Test a case-collision pair only on a filesystem where it is meaningful. Test
atomic rename in the same directory, not across filesystems. Do not assume that
`rename()` is atomic across a bind mount. If the application writes secrets,
check the resulting mode and owner, not just that the file exists.

## systemd and service supervision

A unit file is configuration until systemd loads it. Validate the unit, then run
it in a booted system or a transient user service:

```bash
systemd-analyze verify ./app.service
systemd-run --user --unit=app-smoke --wait ./app --selftest
systemctl --user status app-smoke.service
```

Test `Type=`, `ExecStart=`, `Restart=`, `User=`, `WorkingDirectory=`,
`EnvironmentFile=`, sandboxing directives and dependency ordering. A container
often has no systemd PID 1, so a unit test there is not a service test. A
transient user service is a real systemd execution but not an installed unit or
a boot-time dependency graph.

## Permissions and security policy

Check file modes in the package payload and at runtime. Test with a non-root
user, not only as root. On Fedora, SELinux may deny a service that works in a
container; on Ubuntu, AppArmor may confine it. Do not disable enforcement to
make a test pass. Read the denial (`ausearch`, `journalctl`, `dmesg`) and fix
the label or policy, or record the policy as untested.

Containers can hide these failures because they often run with a different
security context. A container pass is not a policy pass.

## Desktop and display compatibility

A Linux desktop application can be correct yet fail to appear because:

- the session is Wayland and the app only supports X11;
- XWayland is present but the app assumes a bare Xorg server;
- the desktop file's `Exec=` path is wrong after installation;
- the icon name does not resolve in the active theme;
- a portal interface is absent or the app calls a backend directly;
- the app requires a compositor feature the session does not provide.

Test at least one Wayland compositor and one X11/XWayland path when the product
claims both. Record which one ran. A headless Weston compositor is a real
Wayland protocol test but not KDE or GNOME integration. A KDE portal query
proves the interface exists, not that a dialog was displayed.

## Runtime diagnostics

When a target fails, collect evidence before changing the build:

```bash
file ./app
readelf -l ./app | grep interpreter
readelf -d ./app | grep -E 'NEEDED|RPATH|RUNPATH'
ldd ./app
strace -f -o /tmp/app.strace ./app --selftest   # if available
journalctl --user -u app.service -n 100 --no-pager
```

`strace`/`ltrace` may be absent; use the dynamic loader debug output
(`LD_DEBUG=libs`) or the distribution's package logs instead. Read the first
failure, not the last line of a cascading error. A missing library often causes
a later “cannot initialize” message that hides the root cause.

## Failure modes

| Failure | Evidence to collect | Usual fix |
| --- | --- | --- |
| `version GLIBC_2.xx not found` | `readelf --version-info`, build image | build against older baseline |
| `cannot open shared object` | `readelf -d`, `LD_DEBUG=libs` | correct package dependency or bundle |
| package installs with `--force` only | dependency solver output | fix metadata or repository |
| service works interactively, fails at boot | unit, journal, environment | absolute paths, user, ordering |
| desktop entry valid but hidden | desktop cache, `Exec`, `TryExec` | install path and cache refresh |
| works in container, denied on Fedora | audit log, SELinux context | label or policy |
| app starts on X11, blank on Wayland | session type, protocol logs | Wayland support or XWayland declaration |
| settings vanish across upgrade | config path, package conffile policy | preserve user state |

## Validation

A compatibility report should contain one row per target with:

```text
target=debian-13 layer=container kernel=host package=deb result=install+launch
target=fedora-43 layer=container kernel=host package=rpm result=install+launch
target=arch layer=container kernel=host package=pacman result=install+launch
target=cachyos layer=native session=wayland result=build+run
target=ubuntu layer=documented result=not-run reason=no-disposable-vm
```

The row must say `container`, `native`, `VM` or `documented`. Do not use a
single green check to mean all five. A matrix with an explicit `not-run` is
more trustworthy than one with five inferred passes.

## Sources and related pages

- Debian Policy and Ubuntu release documentation for package and support
  contracts.
- Fedora Packaging Guidelines for RPM dependency and policy expectations.
- Arch Wiki for rolling-release maintenance and package build behaviour.
- glibc manual and ELF specification for symbol versions and loading.
- systemd documentation for unit verification and service supervision.
- Related: `references/platforms/linux/linux-first-linux-native-testing.md`,
  `references/platforms/linux/linux-first-linux-abi-libraries.md`,
  `references/platforms/linux/production-packaging-lifecycle.md`,
  `references/platforms/linux/distributions.md`.
- Executed evidence: `labs/linux-package-lifecycle/README.md`.
