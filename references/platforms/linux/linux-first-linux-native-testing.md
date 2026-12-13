---
title: "Linux-native testing on CachyOS, Arch, Debian, Ubuntu and Fedora"
topic: "platforms/linux/linux-first-linux-native-testing"
scope: "Build and runtime compatibility across rolling Arch/CachyOS and stable Debian/Ubuntu/Fedora, including host-versus-container evidence and reproducible test matrices"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://wiki.archlinux.org/title/System_maintenance
  - https://www.debian.org/doc/debian-policy/
  - https://docs.ubuntu.com/
  - https://docs.fedoraproject.org/
  - https://man7.org/linux/man-pages/man7/namespaces.7.html
related:
  - references/platforms/linux/linux-first-index.md
  - references/platforms/linux/linux-first-linux-abi-libraries.md
  - references/platforms/linux/linux-first-linux-packaging.md
  - references/platforms/linux/distributions.md
  - labs/linux-platform-contract/README.md
---

# Linux-native testing across distributions

A native test is not a synonym for "it ran on my machine". On Linux the
distribution controls the kernel version, libc, compiler defaults, systemd,
desktop session, packaging database and security policy. A program can pass on
CachyOS and fail on Debian because it used a symbol newer than Debian's glibc,
depended on a config path Fedora does not create, or assumed a case-insensitive
filesystem that is not guaranteed.

The purpose of this page is to make the test matrix explicit and to separate
what ran on the host from what ran in a container. The executable evidence is
in `labs/linux-platform-contract` and the packaging evidence is in
`labs/linux-native-packaging`.

## The distributions that matter here

| Family | Representative | Release model | What it catches |
| --- | --- | --- | --- |
| Arch | Arch Linux, CachyOS, EndeavourOS | Rolling | New compilers, newest libc, systemd and desktop APIs; early breakage |
| Debian | Debian 13 "trixie" | Stable, long-lived | Older glibc and libraries, strict policy, minimal default install |
| Ubuntu | Ubuntu 26.04 LTS | Stable with HWE kernels | Debian-derived library set, different defaults, LTS expectations |
| Fedora | Fedora 43 | Fast-moving stable | Newer system libraries without Arch's rolling cadence, SELinux defaults |

CachyOS is Arch-based, but it is not identical to Arch: its kernel is tuned,
its repositories add packages, and its desktop defaults differ. The host used
for this evidence is CachyOS with KDE Plasma 6. Treat "Arch-compatible" as a
hypothesis that must be checked, not as a transitive proof.

## Host versus container evidence

There are three different things people call "testing on another distro":

1. **Host-native**: the process runs on that distribution's installed system,
   with its kernel, init, libc, display server, packages and policy.
2. **Containerised userspace**: the process runs in another distribution's
   root filesystem, but on the host kernel. This is real Linux execution and a
   valid libc/path/ABI test. It is not evidence about that distribution's
   systemd, desktop, package installation, GPU stack or SELinux policy.
3. **Cross-distro packaging**: a package was built for a distribution but not
   installed or started there. It validates payload and metadata, not the
   distribution's integration.

The Phase 7 Linux lab deliberately uses class 2 for Debian, Ubuntu and Fedora,
and class 1 for the CachyOS host. The capability matrix labels them
`containerizedDistroTested` and `nativeLinuxExecuted` separately. Do not merge
them into a single "Linux tested" flag.

## Start with a target statement

Write the matrix before running commands:

```text
host:      CachyOS x86_64, kernel 7.3.6-cachyos, glibc 2.44, KDE/Wayland
runtime:   Arch (container), Debian 13 (container), Ubuntu 26.04 (container),
           Fedora 43 (container)
display:   headless Weston; KDE Wayland host; XWayland X11 connection
package:   DEB, RPM, Arch; AppImage/Flatpak recipes only
arch:      x86_64
not tested: aarch64, musl, GNOME, bare X11 server, SELinux enforcing, real GPU
```

This statement is more useful than a badge because it tells the next engineer
where the first surprise will be.

## Build natively first

On the primary host, compile with warnings as errors and run the tests at the
lowest layer that can expose the defect:

```bash
make clean
make all
make test
file build/platform-contract
readelf -h build/platform-contract
readelf -l build/platform-contract | grep -E 'GNU_RELRO|GNU_STACK'
readelf -d build/platform-contract | grep -E 'BIND_NOW|RPATH|RUNPATH'
```

Use `-Wl,-z,relro,-z,now,-z,noexecstack` for a conventional hardened ELF. Add
`-fPIE -pie` unless the target requires a non-PIE executable. These flags do not
make a program secure; they remove preventable classes of memory corruption and
make the loader behaviour inspectable.

For a C or C++ project, keep a `make test` or CTest target that runs without a
display. GUI tests need a compositor; a headless Weston is the smallest way to
exercise the Wayland path without a human session. That is still not a GPU
test; record the renderer.

## Reproduce stable distributions with containers

A minimal container is enough to test filesystem and libc assumptions:

```bash
docker run --rm -v "$PWD/build/platform-contract-static:/probe:ro" \
  debian:13-slim /probe selftest /tmp/contract
docker run --rm -v "$PWD/build/platform-contract-static:/probe:ro" \
  ubuntu:26.04 /probe selftest /tmp/contract
docker run --rm -v "$PWD/build/platform-contract-static:/probe:ro" \
  fedora:43 /probe selftest /tmp/contract
docker run --rm -v "$PWD/build/platform-contract-static:/probe:ro" \
  archlinux:latest /probe selftest /tmp/contract
```

Rules that make this meaningful:

- pin the image tag or digest; `latest` is useful for exploration, not for a
  release record;
- mount the binary read-only and write only to a disposable path;
- run the distribution's own `/bin/sh`, not the host's tools through a bind
  mount;
- record the image digest and the output, not just exit code zero;
- do not install packages during the test unless installation is the thing
  under test;
- clean up containers and temporary directories.

A static binary removes the glibc dependency and tests path, file, socket and
permission behaviour. That is a weaker compatibility claim for a dynamically
linked application. Test a dynamic build separately, or build with an older
baseline as described in [linux-abi-libraries.md](linux-first-linux-abi-libraries.md).

## Test the seams, not only the happy path

A portable program's failures cluster at boundaries:

| Boundary | Native check | Container check |
| --- | --- | --- |
| File names | UTF-8, non-ASCII, spaces, newline, long path | Same root filesystem, same kernel |
| Case | `Case` and `case` are distinct on ext4/btrfs | Do not assume overlayfs behaves like the host |
| Permissions | 0600 file, 0700 directory, umask, ACL | Container root changes effective access |
| Symlinks | `O_NOFOLLOW`, `ELOOP`, relative and absolute targets | Bind mounts may expose host paths |
| xattrs | `user.*` support, SELinux labels | A container may have different policy |
| Atomic replace | `rename` within one filesystem, `fsync` directory | Overlay semantics differ from a volume |
| Sockets | Unix path length, `SO_PEERCRED`, mode 0600 | Host/container socket namespace |
| Locale | `LANG=C.UTF-8`, numeric and date parsing | Image may not include locales |
| Resources | `RLIMIT_NOFILE`, memory, CPU quota | cgroup limits differ from host |

The lab's selftest checks case distinction, symlink refusal, permissions,
UTF-8, xattrs, `memfd_create` and atomic rename. It also checks a Unix socket's
0600 mode and peer UID. These are not abstract portability claims; they are
observed values from the run.

## Distribution-specific traps

### Arch and CachyOS

- A rolling update can change the ABI or a default before a stable release.
  Record the kernel and glibc versions with every run.
- `makepkg` refuses some operations as root and depends on `base-devel`. It is a
  packaging tool, not a hermetic build sandbox.
- The CachyOS kernel is not the upstream Arch kernel. Treat scheduler, module
  and performance differences as environmental variables.
- Wayland is the default session on many KDE installs, but XWayland remains
  available. Test both paths if the app uses X11 APIs.

### Debian

- Stable's glibc and libraries are older than Arch's. The binary's maximum
  versioned symbol is often the limiting factor, not the compiler that built it.
- Debian policy constrains file locations, maintainer scripts and dependencies.
  A `.deb` that merely unpacks is not policy-compliant.
- A minimal container has no systemd, no D-Bus session and often no locales.
  That is a feature for isolating the payload test, and a limitation for any
  integration claim.

### Ubuntu

- LTS releases prioritize stability, but HWE kernels and snaps can change the
  runtime underneath an application.
- Snap confinement is a different sandbox from Flatpak and from raw
  namespaces. A Snap-specific failure does not prove the binary is broken.
- Ubuntu's AppArmor defaults can deny paths or operations that work on Arch.

### Fedora

- SELinux is commonly enforcing. A process that works unconfined can fail on a
  file label or a denied transition.
- Fedora moves faster than Debian/Ubuntu but does not track Arch's rolling
  cadence. It is a useful middle point for library versions.
- `rpmbuild` on a non-RPM host is possible, but it is not a substitute for
  installing the result on Fedora and checking scriptlets and dependencies.

## Test order

1. Unit tests with no display, no network and a temporary HOME.
2. Integration tests with a temporary Unix socket, private D-Bus session or
   loopback port.
3. Host-native smoke test on CachyOS.
4. Distro-container payload test with a pinned image.
5. Package build and extraction.
6. Package installation in a disposable environment, if available.
7. Desktop session test under Wayland and X11/XWayland.
8. GPU or hardware path on real hardware.
9. Hosted runner, only if the job actually runs.

The order matters because a failure at step 1 should not be investigated as a
distribution problem. A test that requires a display before it tests basic file
handling is a debugging liability.

## Workflow

1. Write a target statement: architecture, libc, distro families, desktop and
   kernel features the product claims.
2. Build once on the native host and run the contract tests there; capture the
   compiler, glibc and kernel versions.
3. For each stable distribution, run the same payload in a container userspace
   and record it as containerised, not installed.
4. When an installed system is available, repeat the test in a disposable VM
   and exercise its package manager, systemd, SELinux/AppArmor and desktop.
5. Compare the observations by distro and stop at the first unsupported
   assertion rather than averaging the results.
6. Record the unexecuted combinations and the exact commands in the lab log.

## Failure modes

| Observation | Likely cause | What to do |
| --- | --- | --- |
| `GLIBC_2.xx not found` on Debian | Built against a newer symbol | Rebuild against the oldest supported baseline or ship a compatible runtime |
| Works in container, fails on host | Host has a different config, D-Bus, SELinux or session | Reproduce outside the container; compare environment, not guesses |
| Works on host, fails in container | Missing locale, user, socket, mount or permission | Run the same binary with `strace` on a host where it is available; inspect the image |
| Case test passes on host, fails on overlayfs | Filesystem semantics differ | Test the actual deployment filesystem; do not assume |
| `systemd-analyze verify` passes but service fails | Unit is syntactically valid but runtime dependencies or paths are wrong | Start it, inspect `systemctl --user status` and the journal |
| `ldd` says "not a dynamic executable" | Static build or wrong file | Use `file` first; `ldd` is not a format detector |
| Test suite passes because it skipped | Missing dependency or display | Fail closed on required tests; report skips separately |

## Validation

The reference claims on this page are backed by the Phase 7 Linux lab:

```bash
cd labs/linux-platform-contract
make all static
make test
for image in archlinux:latest debian:13-slim ubuntu:26.04 fedora:43; do
  docker run --rm -v "$PWD/build/platform-contract-static:/probe:ro" \
    "$image" /probe selftest /tmp/contract
done
```

Observed on the evidence host: all four userspaces printed
`selftest=ok ... case=distinct ... xattr=ok utf8=ok memfd=ok`. The host run
reported `fs=btrfs` or the host's current filesystem; the container runs
reported `fs=overlayfs`. That difference is expected and is why the filesystem
type is printed rather than assumed.

The lab does **not** prove systemd, package installation, SELinux, GNOME, a GPU
or an aarch64 run in those containers. Those require separate evidence.

## Sources and related pages

- Arch Linux system maintenance: https://wiki.archlinux.org/title/System_maintenance
- Debian Policy Manual: https://www.debian.org/doc/debian-policy/
- Ubuntu documentation: https://docs.ubuntu.com/
- Fedora documentation: https://docs.fedoraproject.org/
- Linux namespaces: https://man7.org/linux/man-pages/man7/namespaces.7.html
- `references/platforms/linux/distributions.md`
- `references/platforms/linux/linux-first-linux-abi-libraries.md`
- `references/platforms/linux/linux-first-linux-packaging.md`
- `labs/linux-platform-contract/README.md`
