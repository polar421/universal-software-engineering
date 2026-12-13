---
title: "Template: cross-platform audit"
topic: "templates/cross-platform-audit"
scope: "A structured audit of portability, build, runtime and packaging across target platforms"
status: verified
last_verified: 2026-12-04
confidence: high
sources: []
related:
  - references/platforms/cross-platform/strategy-and-abstraction.md
  - references/platforms/cross-platform/build-and-test-matrix.md
---

# Cross-platform audit

Use this before claiming an application supports a platform, and when porting an
application to a new one. "It compiles" is not support; support means the feature
runs and was tested there.

## Targets

| Platform | Version / architecture | Tier | Status |
| --- | --- | --- | --- |
| Linux | <distro/version, x86_64> | primary / secondary / best effort | |
| Linux | <aarch64> | | |
| Windows | <10/11, x64/arm64> | | |
| macOS | <version, Intel/Apple Silicon> | | |
| Other | | | |

Tier definitions:

- **Primary**: fully tested, packaged, supported.
- **Secondary**: builds and runs; some features may be limited and documented.
- **Best effort**: community builds, no guarantee.

## 1. Platform assumptions inventory

| Assumption | Linux | Windows | macOS | Risk |
| --- | --- | --- | --- | --- |
| Path separator / case sensitivity | | | | |
| Home/config directory | XDG | `%APPDATA%`/`%LOCALAPPDATA%` | `~/Library` | |
| Line endings | LF | CRLF | LF | |
| File locking | flock/fcntl | LockFileEx | flock | |
| Permissions/ACLs | POSIX/ACL | ACL/tokens | POSIX/ACL | |
| Process spawn/quotes | exec args | CreateProcess rules | posix_spawn | |
| Signals | POSIX | limited | POSIX | |
| Shell | sh/bash/fish | cmd/PowerShell | zsh/sh | |
| Fonts/DPI | fontconfig | DirectWrite/DPI | CoreText/Retina | |
| Display | Wayland/X11 | Win32/DWM | Cocoa | |
| Audio | PipeWire/PulseAudio/ALSA | WASAPI | CoreAudio | |
| Credentials | Secret Service | Credential Manager/DPAPI | Keychain | |
| Notifications | portal/notification daemon | Toast | UserNotifications | |
| Threads/async | pthreads | Win32 threads | pthreads | |
| Endianness/word size | | | | |

## 2. Code seams

| Concern | Abstraction exists? | Location | Leaks found |
| --- | --- | --- | --- |
| Filesystem/paths | | | |
| Process execution | | | |
| Environment/config | | | |
| Permissions/secrets | | | |
| Networking | | | |
| UI/theme/DPI | | | |
| Notifications/tray | | | |
| Updates | | | |

Search for raw platform calls outside the seam:

```bash
grep -rnE '/proc/|/sys/|/dev/|XDG_|HOME|\\\\.*[A-Za-z]:|APPDATA|HKEY_|winreg|libc::|windows::|std::os::windows' src/
```

## 3. Dependencies

| Dependency | Native? | Linux | Windows | macOS | Alternative |
| --- | --- | --- | --- | --- | --- |
| | | | | | |

- [ ] No dependency requires an unavailable system library on a target.
- [ ] Optional dependencies degrade gracefully.
- [ ] Licences permit distribution on every target.
- [ ] Architecture-specific binaries (x64/arm64) available or built.

## 4. Build matrix

| Target | Toolchain | Command | Clean build | Warnings | Notes |
| --- | --- | --- | --- | --- | --- |
| Linux x86_64 | | | | | |
| Linux aarch64 | | | | | |
| Windows x64 (MSVC) | | | | | |
| Windows x64 (MinGW) | | | | | |
| macOS | | | | | |

- [ ] Builds from a clean checkout on each target or in a matching container/VM.
- [ ] Reproducible artifacts where claimed.
- [ ] CI covers every primary target.
- [ ] Cross-compiled artifacts are run on the target, not only built.

## 5. Runtime checks per target

| Check | Linux | Windows | macOS |
| --- | --- | --- | --- |
| Fresh install | | | |
| Launch / first-run | | | |
| File open/save | | | |
| Settings persist | | | |
| Notifications | | | |
| Tray/menu integration | | | |
| High-DPI / scaling | | | |
| Keyboard shortcuts | | | |
| Accessibility | | | |
| Uninstall clean | | | |
| Upgrade from previous | | | |

## 6. Packaging and signing

| Target | Format(s) | Signed | Store/channel | Update path |
| --- | --- | --- | --- | --- |
| Linux | Flatpak/AppImage/deb/RPM | | | |
| Windows | MSI/MSIX/EXE | | | |
| macOS | DMG/PKG | | | |

- [ ] Package installs without network access where promised.
- [ ] Uninstall removes services, autostart entries and data as documented.
- [ ] Signatures verified on the final artifact.

## 7. Findings

| # | Severity | Area | Finding | Evidence | Fix |
| --- | --- | --- | --- | --- | --- |
| 1 | blocker/major/minor | | | | |

## 8. Verdict

| Platform | Claimed support | Actual support | Action |
| --- | --- | --- | --- |
| | | verified / partial / unverified | |

Do not advertise a tier that the table above does not support. Unverified
platforms must be labelled as such in the README.
