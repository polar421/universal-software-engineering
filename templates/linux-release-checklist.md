---
title: "Template: Linux release checklist"
topic: "templates/linux-release-checklist"
scope: "A checklist for native build, ABI, desktop, service, sandbox, packaging and cross-target evidence before a Linux-first release"
status: verified
last_verified: 2026-12-05
confidence: high
sources: []
related:
  - references/platforms/linux/linux-first-linux-native-testing.md
  - references/platforms/linux/linux-first-linux-packaging.md
  - references/platforms/linux/linux-first-linux-desktop-runtime.md
---

# Linux release checklist

Mark each item `done`, `not applicable` or `not tested`. A release with
unmarked items is not ready; an item marked "done" needs a command or run ID.

## Target statement

- [ ] Distributions and versions named (CachyOS/Arch, Debian, Ubuntu, Fedora).
- [ ] Architectures named (x86_64, aarch64, …).
- [ ] Session types named (Wayland, X11, headless).
- [ ] Package formats named (DEB, RPM, Arch, Flatpak, AppImage).
- [ ] Windows/macOS targets named with evidence class.
- [ ] Explicitly unexecuted surfaces listed.

## Build and ABI

- [ ] Clean build from a fresh checkout.
- [ ] Warnings treated as errors for the project's languages.
- [ ] `file` confirms format and architecture.
- [ ] `readelf -h/-l/-d` confirms ELF class, PIE, RELRO, BIND_NOW.
- [ ] `readelf --dyn-syms` records the maximum GLIBC symbol version.
- [ ] No unintended RPATH/RUNPATH.
- [ ] Shared library SONAMEs and dependencies checked.
- [ ] Oldest supported distribution or baseline tested.
- [ ] Static/musl decisions documented, including NSS/locale limits.

## Linux runtime

- [ ] Native host smoke test passed.
- [ ] Filesystem case, permission, symlink, xattr, UTF-8 and rename checks.
- [ ] Unix socket mode and peer credentials tested.
- [ ] D-Bus method/name contract tested on a private bus.
- [ ] systemd unit parses (`systemd-analyze verify`).
- [ ] Unit starts and stops; journal inspected.
- [ ] Socket activation tested if used.
- [ ] Wayland path tested (real session or headless Weston).
- [ ] X11/XWayland path tested; bare Xorg status stated.
- [ ] KDE/GNOME status stated; portal paths tested.
- [ ] GNOME not claimed if only KDE was observed.
- [ ] Sandbox allowed and denied operations tested.
- [ ] Network namespace reachability compared with host.

## Distribution userspaces

- [ ] Arch container payload run.
- [ ] Debian container payload run.
- [ ] Ubuntu container payload run.
- [ ] Fedora container payload run.
- [ ] Installed-system tests or an explicit "not tested".
- [ ] SELinux/AppArmor status stated.
- [ ] Distro systemd behaviour tested or not claimed.

## Packaging

- [ ] Staged payload is identical across formats.
- [ ] DEB built, metadata inspected, payload extracted and run.
- [ ] RPM built, file list and dependencies inspected, payload run.
- [ ] Arch package built, file list inspected, payload run.
- [ ] AppImage built and run on a clean system, or recipe status stated.
- [ ] Flatpak built, installed and sandbox tested, or status stated.
- [ ] Package installation/upgrade/removal tested in disposable environments.
- [ ] Signatures and repository metadata verified.
- [ ] Clean-machine test or explicit "not tested".

## GPU and hardware

- [ ] Renderer and driver recorded (`glxinfo`, `vulkaninfo`).
- [ ] Hardware path distinguished from llvmpipe/lavapipe.
- [ ] Wayland buffer/modifier path tested if applicable.
- [ ] Hardware decode tested or not claimed.
- [ ] udev/hotplug tested if applicable.
- [ ] Benchmark has workload, warm-up, percentiles and baseline.

## Cross-target evidence

- [ ] Windows PE cross-built; `file`/`llvm-objdump` inspected.
- [ ] Wine run labelled compatibility layer, not Windows.
- [ ] Windows hosted runner run or `hostedTested: false`.
- [ ] MSVC/MinGW toolchain and runtime differences stated.
- [ ] macOS arm64/x86_64 Mach-O inspected.
- [ ] macOS native run or `nativelyExecuted: false`.
- [ ] Signing/notarization only claimed with real macOS evidence.
- [ ] Workflow YAML not counted as a hosted run.

## Final report

- [ ] Evidence-class table complete.
- [ ] Exact commands and observed output attached.
- [ ] Failed/skipped checks listed, not hidden.
- [ ] Known limitations match the recorded data.
- [ ] Reviewer and commit recorded.
