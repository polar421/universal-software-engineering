---
title: "Linux-first cross-platform engineering"
topic: "platforms/linux/linux-first-index"
scope: "Linux as the primary build and verification host, with Windows and macOS compatibility engineering that never pretends a cross-build or compatibility layer is a native run"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.kernel.org/doc/html/latest/
  - https://systemd.io/
  - https://wayland.freedesktop.org/
  - https://learn.microsoft.com/windows/win32/
  - https://developer.apple.com/documentation/
related:
  - references/platforms/linux/desktop-frameworks.md
  - references/platforms/linux/desktop-integration.md
  - references/platforms/linux/packaging.md
  - references/platforms/windows/application-frameworks.md
  - references/platforms/windows/packaging-distribution.md
  - references/platforms/cross-platform/build-and-test-matrix.md
  - labs/linux-platform-contract/README.md
  - labs/linux-native-packaging/README.md
  - labs/cross-platform-compat/README.md
---

# Linux-first cross-platform engineering

This layer starts from a deliberate constraint: the only required local
development operating system is **Linux**, specifically CachyOS on KDE Plasma
with a Wayland session. Windows and macOS are engineering targets, not machines
the developer must own, dual-boot, virtualise, or operate.

That constraint changes what "supported" means. Linux behaviour can be executed
and observed here. Windows can be cross-compiled and, where a compatibility
layer is available, exercised under Wine. macOS can be cross-compiled for pure
Go and statically inspected. Neither target can be called natively tested from
this host. The corpus keeps those claims separate instead of flattening them
into a green checkmark.

## What this layer is for

Use this layer when the work is one of these:

- a Linux desktop or service application that must behave correctly across
  Arch/CachyOS, Debian/Ubuntu and Fedora;
- a cross-platform codebase whose primary CI and local loop will be Linux;
- a Windows or macOS port that must be designed, built or reviewed without
  acquiring those operating systems;
- a release decision where a packaged artifact, a cross-build, a Wine run and a
  native run are being confused with one another;
- an investigation into whether a failure is caused by the kernel, libc, a
  desktop portal, a filesystem, a sandbox, a GPU driver or the application.

Do not use this layer as a claim that all distributions, desktops, GPUs or
architectures have been certified. It records exactly what was exercised and
what was only read or inspected.

## The five evidence classes

The request that produced this layer uses five words that are easy to blur.
They are defined here once and used consistently in the lab matrix.

| Class | Meaning | What it proves | What it does not prove |
| --- | --- | --- | --- |
| Documented | A mechanism, command or limitation is described against a primary source | The design is intelligible and the relevant API exists | Any implementation or environment was exercised |
| Statically validated | Files, manifests, ELF/PE/Mach-O headers, CI YAML or configuration were parsed and checked | The artifact has the expected shape | The artifact runs or installs |
| Cross-compiled | A compiler emitted a binary for a different target platform or architecture | The source and toolchain can produce that container | The target loader, kernel, frameworks or signatures accept it |
| Hosted-tested | A CI provider or hosted runner executed the target platform | The exact hosted job passed | A local machine, every OS version or a signed release was tested |
| Natively executed | A process ran on the target operating system and kernel | That process exercised that target | Other versions, distributions, hardware or packaging paths |

Two further labels are used only where needed:

- **compatibility-layer tested**: a Windows PE ran under Wine. It is useful
  evidence about API shape and path handling, but it is not Windows.
- **containerised-distro tested**: a Linux binary ran in a container userspace
  for another distribution. The kernel is still the host kernel; systemd,
  display servers, package installation and hardware are not thereby tested.

The Phase 7 matrix also retains `packaged`, `unitTested`, `integrationTested`
and `independentlyAudited` so a lab cannot hide a missing unit test behind a
successful package build.

## Host baseline

The evidence in this layer was produced on:

| Item | Observed value |
| --- | --- |
| Distribution | CachyOS, `ID_LIKE=arch`, rolling |
| Kernel | Linux 7.3.6-3-cachyos x86_64 |
| libc | glibc 2.44 |
| Session | Wayland, KDE Plasma 6 |
| Display compatibility | XWayland display `:0`, X.Org protocol 11 |
| systemd | 262 |
| Compilers | GCC, Clang, Rust, MinGW-w64, Go in a pinned container |
| Packaging tools | `dpkg-deb`, `rpmbuild`, `makepkg`, Flatpak CLI |
| Container runtime | Docker 29.10.1, Linux/amd64 |
| GPU presentation | Not exercised; headless Weston uses a software path |

Versions are evidence boundaries, not recommendations. An Arch rolling host is
not Debian stable, and a binary built against glibc 2.44 is not automatically
usable on an older enterprise distribution. The ABI page explains how to set
and inspect a lower baseline.

## Route by task

| Task | Start with | Then |
| --- | --- | --- |
| Build and test Linux code on CachyOS/Arch | [linux-native-testing.md](linux-first-linux-native-testing.md) | [linux-abi-libraries.md](linux-first-linux-abi-libraries.md) |
| Check Debian, Ubuntu or Fedora compatibility | [linux-native-testing.md](linux-first-linux-native-testing.md) | [linux-packaging.md](linux-first-linux-packaging.md) |
| Integrate a systemd service, Wayland app or KDE/GNOME feature | [linux-desktop-runtime.md](linux-first-linux-desktop-runtime.md) | `references/platforms/linux/desktop-integration.md` |
| Harden files, permissions or a sandbox | [linux-filesystem-security.md](linux-first-linux-filesystem-security.md) | [linux-debugging-profiling.md](linux-first-linux-debugging-profiling.md) |
| Choose and test AppImage, Flatpak, RPM, DEB or Arch packages | [linux-packaging.md](linux-first-linux-packaging.md) | [linux-abi-libraries.md](linux-first-linux-abi-libraries.md) |
| Diagnose a GPU, Vulkan, OpenGL or headless rendering problem | [linux-hardware-gpu.md](linux-first-linux-hardware-gpu.md) | [linux-debugging-profiling.md](linux-first-linux-debugging-profiling.md) |
| Design Unix-socket, D-Bus, pipe or shared-memory IPC | [linux-networking-ipc.md](linux-first-linux-networking-ipc.md) | `references/platforms/linux/desktop-integration.md` |
| Profile a native Linux process or read a core dump | [linux-debugging-profiling.md](linux-first-linux-debugging-profiling.md) | `references/engineering/performance/advanced-performance.md` |
| Port or maintain a Windows build without Windows hardware | [windows-compatibility.md](../windows/windows-compatibility.md) | [windows-cross-build.md](../windows/windows-cross-build.md) |
| Port or inspect a macOS build without a Mac | [macos-compatibility.md](../macos/macos-compatibility.md) | [macos-cross-inspection.md](../macos/macos-cross-inspection.md) |
| Review release evidence and CI claims | [../method/evidence-and-reporting.md](../../engineering/method/evidence-and-reporting.md) | evaluation suite (kept in the source repository, not published here) |

## What the executable labs cover

The reference pages are knowledge. The labs are the evidence.

| Lab | Linux native | Containerised distro | Cross-compiled | Compatibility layer | Packaged | Hosted |
| --- | --- | --- | --- | --- | --- | --- |
| `linux-platform-contract` | yes | Arch, Debian, Ubuntu, Fedora | no | no | no | no |
| `linux-native-packaging` | yes | no | no | no | DEB, RPM, Arch | no |
| `cross-platform-compat` | yes | no | Windows, macOS arm64/x86_64 | Windows under Wine | no | no |

The packaging lab validates AppImage and Flatpak recipes but did not build
either final artifact: `appimagetool` and `flatpak-builder` were absent. The
compatibility lab did not run a Windows kernel or a macOS process. It did not
use a hosted runner. Those are recorded absences, not implied successes.

## The Linux-first workflow

A repeatable sequence that keeps the evidence honest:

1. **State the target matrix.** Name exact distributions, desktop sessions,
   architectures and package formats. "Linux" is not a target; "CachyOS
   x86_64, glibc 2.44, Wayland/KDE 6, DEB + Arch" is.
2. **Build natively first.** On the Linux host, compile with warnings as errors
   and run unit and integration tests. Do not start by cross-compiling a target
   whose portable core has never run.
3. **Inspect the binary contract.** Use `file`, `readelf`, `ldd`, `objdump` or
   `llvm-objdump` to confirm format, architecture, PIE, RELRO, immediate binding,
   RPATH and the maximum GLIBC symbol version. A successful link is not an ABI
   compatibility check.
4. **Exercise the platform seams.** Filesystem case and permissions, Unix
   sockets, D-Bus, systemd unit verification, Wayland/X11 connection, sandbox
   namespaces and profiling each have a distinct failure mode. Test each at its
   own layer.
5. **Run distribution userspaces.** A static or carefully baselined binary in
   Debian, Ubuntu and Fedora containers is useful evidence about libc and path
   assumptions. It is not evidence that the package installs, the service
   starts under that distro's systemd, or the desktop session works.
6. **Package the payload.** Build what the host can build. Validate the rest as
   configuration and say so. Extract the package and run the payload; do not
   equate `dpkg-deb --build` with installation.
7. **Cross-compile the foreign targets.** Build PE and Mach-O artifacts when
   the toolchain permits. Inspect their headers and provenance. If a
   compatibility layer is available, run the Windows probe and label it Wine,
   not Windows.
8. **Configure hosted runners without claiming a run.** A CI YAML is a plan.
   Record the exact job names and runner labels. Only a job log turns a hosted
   configuration into hosted evidence.
9. **Publish the evidence table.** For each capability, give the class, the
   command, the observed result, the environment and the next unexecuted check.

## Failure modes this layer is designed to prevent

| Symptom | Usual cause | Correct response |
| --- | --- | --- |
| "Works on Linux" after one Arch run | Distribution, libc and desktop differences ignored | Run the distro matrix and label container versus host |
| A .exe is called Windows-tested | Cross-compilation confused with execution | Label it cross-compiled; use a Windows runner or Wine separately |
| A Mach-O is called macOS-tested | Header inspection confused with native execution | Label it cross-compiled/static; do not claim dyld or Gatekeeper |
| A Flatpak manifest is called a Flatpak app | YAML parsing confused with a built, installed sandbox | Say "manifest validated"; build and install on a Flatpak host |
| A systemd unit is called a running service | `systemd-analyze verify` confused with a started unit | Record verification and runtime separately; inspect `systemctl status` |
| A headless Weston smoke is called GPU-tested | Software renderer confused with a hardware path | Report the renderer and EGL/Vulkan device; test real hardware separately |
| A package is called installable | Extraction confused with package-manager installation | Install in a disposable environment and verify upgrade/removal |
| Hosted CI is called verified | Workflow YAML authored but never run | Keep `hostedTested: false` until a run log exists |

## Platform boundaries

Linux, Windows and macOS are not three skins over one kernel. They differ in
loaders, path rules, service managers, display protocols, permission models,
filesystem semantics and signing chains. The portable part of an application is
usually smaller than the first design suggests. The platform seam should be
explicit, narrow and tested on each side that can be executed.

For architecture selection, read
`references/platforms/cross-platform/strategy-and-abstraction.md`. For the host/target
matrix and command-level cross builds, read
`references/platforms/cross-platform/build-and-test-matrix.md`. For desktop toolkit
choices, use `references/platforms/linux/desktop-frameworks.md`. This layer adds the
Linux-first operating procedures and the evidence discipline those pages do not
own.

## Validation of this page

```bash
node scripts/check-phase7.mjs
```

The checker verifies that every page, lab contract, recorded result, task,
evidence dimension, audit and routing term is present and internally
consistent. It fails closed: a missing `hostedTested` column, a package recipe
called a built package, or a macOS claim unsupported by a native run is a
failure, not a warning.

## Sources and related pages

- Linux kernel documentation: https://www.kernel.org/doc/html/latest/
- systemd documentation: https://systemd.io/
- Wayland protocol and compositor documentation: https://wayland.freedesktop.org/
- freedesktop.org specifications: https://www.freedesktop.org/wiki/Specifications/
- Microsoft Win32 documentation: https://learn.microsoft.com/windows/win32/
- Apple developer documentation: https://developer.apple.com/documentation/
- GitHub-hosted runner labels: https://docs.github.com/actions/using-github-hosted-runners/about-github-hosted-runners
- `references/platforms/cross-platform/build-and-test-matrix.md`
- `references/platforms/linux/packaging.md`
- `references/platforms/windows/packaging-distribution.md`
- the phase-7 evaluation suite (source repository only)
