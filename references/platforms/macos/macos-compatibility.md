---
title: "macOS compatibility engineering without a Mac"
topic: "platforms/macos/macos-compatibility"
scope: "Darwin/XNU, Apple Silicon and Intel, Mach-O, frameworks, APFS behavior, bundle layout, hardened runtime, signing and notarization concepts"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://developer.apple.com/documentation/
  - https://developer.apple.com/documentation/macos-release-notes
  - https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
  - https://developer.apple.com/documentation/bundleresources/information-property-list
  - https://opensource.apple.com/
related:
  - references/platforms/macos/macos-cross-inspection.md
  - references/platforms/cross-platform/build-and-test-matrix.md
  - references/platforms/linux/linux-first-index.md
  - labs/cross-platform-compat/README.md
---

# macOS compatibility engineering without a Mac

macOS is a Unix-derived operating system with a Mach-based kernel, its own
binary format, frameworks, filesystem conventions, bundle layout and signing
chain. A Linux developer can design and cross-compile a pure-Go macOS binary,
but cannot verify dyld loading, AppKit/Foundation behaviour, Gatekeeper,
notarization or Apple Silicon execution without macOS or a hosted macOS runner.

This page covers the platform model and the porting decisions. Header-level
inspection and CI configuration are in
[macos-cross-inspection.md](macos-cross-inspection.md).

## Architecture

macOS runs on two instruction sets:

| Architecture | Marketing | Mach-O CPU type | Notes |
| --- | --- | --- | --- |
| `arm64` | Apple Silicon (M-series) | `CPU_TYPE_ARM64` | Unified memory, different page size, Rosetta 2 for x86_64 |
| `x86_64` | Intel | `CPU_TYPE_X86_64` | Older Macs; Rosetta translation direction differs |

A universal binary contains both slices. `lipo -info` reports the slices;
`lipo -create` merges them. A universal binary is not automatically a universal
success: each slice must have compatible deployment targets, dependencies and
signatures.

Apple Silicon and Intel differ in more than CPU:

- page size (16 KiB commonly on Apple Silicon versus 4 KiB on Intel);
- memory model and cache behavior;
- GPU architecture and Metal feature set;
- Rosetta 2 translation and its limits (no kernel extensions, some JIT and
  virtualization constraints);
- code signing and hardened-runtime requirements;
- simulator/runner architecture in CI.

A test on an Intel Mac is not an Apple Silicon test. A cross-built arm64 Mach-O
is not an Apple Silicon run.

## Darwin and the API surface

macOS's kernel is XNU (Mach + BSD). User-space APIs are organized into:

- **libSystem** (libc, libdispatch, libxpc, many POSIX interfaces);
- **Foundation** and **AppKit** for Objective-C/Swift applications;
- **Core Foundation**, Core Graphics, Core Video, Metal, Network, Security;
- **SwiftUI** for modern UI;
- **Darwin** POSIX APIs, with macOS-specific semantics.

POSIX is present but not identical to Linux. Signals, `fork`, `kqueue`,
`launchd`, `mach ports`, `os_unfair_lock`, `dispatch` and code signing all have
macOS-specific behavior. A Linux program that uses `epoll`, `inotify`,
`systemd`, `/proc` or `memfd_create` needs a macOS equivalent or a portable
library.

Common portability seams:

| Linux | macOS equivalent / difference |
| --- | --- |
| `epoll` | `kqueue` |
| `inotify` | FSEvents or `kqueue` |
| systemd | `launchd` |
| `/proc` | `sysctl`, `libproc`, `ps` APIs |
| `memfd_create` | `shm_open`/`mkstemp`/`os.CreateTemp` |
| D-Bus | XPC, distributed notifications, launchd |
| X11/Wayland | AppKit/Metal; XQuartz is optional |
| `SO_PEERCRED` | `LOCAL_PEERCRED`/`getpeereid` |
| `LD_LIBRARY_PATH` | `DYLD_LIBRARY_PATH`/`DYLD_INSERT_LIBRARIES` (restricted) |

## Mach-O

Mach-O is the executable format:

```text
Mach-O header
  LC_SEGMENT_64 (__TEXT, __DATA, __LINKEDIT)
  LC_LOAD_DYLIB / LC_LOAD_WEAK_DYLIB
  LC_RPATH
  LC_BUILD_VERSION (platform, minos, sdk)
  LC_MAIN
  LC_CODE_SIGNATURE
```

Inspect a cross-built file:

```bash
file build/compatprobe-darwin-arm64
llvm-objdump --macho --private-headers build/compatprobe-darwin-arm64 |
  grep -E 'MH_MAGIC|LC_BUILD_VERSION|platform|minos|sdk|LC_LOAD_DYLIB'
```

The Phase 7 lab's Go cross-build reports `Mach-O 64-bit arm64 executable` and
the header contains `LC_BUILD_VERSION`, `platform macos`, `minos 11.0`. The
bundle's `Info.plist` declares a minimum of 13.0. These are static facts; no
dyld loaded the binary.

Mach-O dependencies use install names such as
`@rpath/Foo.framework/Versions/A/Foo`, `@loader_path/...` or absolute paths.
Frameworks and dylibs need an embedding and signing plan. A missing rpath or an
unsigned nested framework fails at launch or notarization.

## Application bundles

A `.app` is a directory, not a single file:

```text
CompatProbe.app/
└── Contents/
    ├── Info.plist
    ├── MacOS/compatprobe
    ├── Resources/
    └── Frameworks/        # optional embedded frameworks
```

The `Info.plist` declares the bundle identifier, executable, version, minimum
OS and document types. The executable must be signed; nested code must be
signed in the correct order. A command-line tool can ship as a bare Mach-O or
inside a bundle, but a GUI app normally needs a bundle for LaunchServices,
Dock, menus and document handling.

## Filesystem behavior

macOS's default APFS volume is case-insensitive but case-preserving. The system
volume is read-only and cryptographically sealed; user data lives on a
separate data volume. Key consequences:

- `Case` and `case` usually refer to the same file, but preserve the original
  spelling;
- a case-sensitive APFS volume can be created, so do not assume one behavior
  universally;
- `/tmp` is a symlink to `/private/tmp`; `$TMPDIR` is per-user;
- extended attributes and resource forks carry metadata; copying with ordinary
  tools can lose them;
- file names are Unicode-normalized differently from Linux (HFS+ historically
  used a decomposed form; APFS behavior is more nuanced);
- executable quarantine is tracked in extended attributes;
- `/usr` is system-owned; install user tools under `/usr/local` or a bundle;
- Full Disk Access/Transparency, Consent and Control (TCC) can block paths that
  POSIX permissions allow.

Case-insensitive path handling is a common source of bugs when a Linux-tested
archive contains `README` and `readme`. Test archives and installers on a
case-insensitive volume or normalize names.

## Signing and notarization

Distribution outside the App Store generally requires:

1. a Developer ID certificate;
2. code signing with the hardened runtime and necessary entitlements;
3. notarization by Apple's service;
4. stapling the notarization ticket;
5. Gatekeeper assessment on the target Mac.

Conceptual commands:

```bash
codesign --force --options runtime \
  --entitlements entitlements.plist \
  --sign "Developer ID Application: ..." MyApp.app
codesign --verify --deep --strict --verbose=2 MyApp.app
xcrun notarytool submit MyApp.zip --keychain-profile profile --wait
xcrun stapler staple MyApp.app
spctl --assess --type execute --verbose=2 MyApp.app
```

Signing is not encryption. It binds code to an identity and detects
modification. Notarization is a malware scan and ticket service, not a guarantee
that the app is bug-free. Hardened runtime restricts dangerous operations
unless entitled; do not add entitlements casually to make a test pass.

A Linux host cannot complete this chain. It lacks the Apple certificate, the
`codesign`/`notarytool` tools and the Gatekeeper service. The Phase 7 lab checks
plists and scripts only; it does not claim a signature or a notarization ticket.

## CI and architecture coverage

Use explicit macOS runner labels:

- `macos-15` for Apple Silicon (verify with `uname -m`);
- `macos-15-intel` for Intel;
- record the actual `uname -m` and macOS version from the job.

Build and test on both architectures if both are supported. A universal binary
can be assembled with `lipo`, but the slices should be built and tested
separately first. Cross-compiling a pure-Go arm64 binary from Linux is useful
for inspection and packaging review; it is not a substitute for a macOS run.

## Workflow

1. State the deployment target: macOS version, arm64 or x86_64 (or universal),
   and whether Apple Silicon and Intel are both supported.
2. Cross-build the Mach-O for each architecture and inspect the CPU type,
   `LC_BUILD_VERSION`, minimum OS and linked frameworks.
3. Assemble the `.app` bundle with the expected `Contents/MacOS`, `Resources`,
   `Info.plist` and framework layout; validate plist syntax from Linux.
4. Treat codesign, hardened runtime, notarization and stapling as macOS-only
   steps; configuration and scripts are static evidence.
5. On a macOS runner or machine, verify dyld loading, Gatekeeper, notarization
   and the Intel/Apple Silicon runtime separately.
6. Record every static check and explicitly mark native macOS execution as not
   performed when no Mac or hosted runner ran.

## Failure modes

| Symptom | Cause | Check |
| --- | --- | --- |
| `bad CPU type in executable` | Wrong architecture or missing Rosetta | `file`, `lipo -info`, `uname -m` |
| `dyld: Library not loaded` | Missing framework/rpath/signing | `otool -L`, `LC_RPATH`, bundle layout |
| App killed at launch | Invalid signature, hardened runtime or quarantine | Console logs, `codesign --verify`, `spctl` |
| Notarization rejected | Unsigned nested code, forbidden entitlement, malware scan | `notarytool log`; sign nested code first |
| File works on Linux, not macOS | Case-insensitive FS or Unicode normalization | Test a case-colliding archive on macOS |
| Permission denied despite `chmod` | TCC/Full Disk Access or sandbox | System Settings privacy; console denial logs |
| `fork`/`epoll`/`inotify` unavailable | Linux-specific API | Use `posix_spawn`, `kqueue`, FSEvents |
| Intel build works, arm64 crashes | Architecture-specific bug or dependency | Run on Apple Silicon; inspect slices |

## Validation

```bash
cd labs/cross-platform-compat
make macos
file build/compatprobe-darwin-arm64 build/compatprobe-darwin-amd64
llvm-objdump --macho --private-headers build/compatprobe-darwin-arm64 |
  grep -E 'MH_MAGIC|LC_BUILD_VERSION|platform|minos'
python3 tests/verify_artifacts.py
```

Observed: two Mach-O 64-bit executables (arm64 and x86_64), each with
`LC_BUILD_VERSION` for macOS, and plist/CI/signing configuration that parses.
No macOS process, dyld load, framework, signature, notarization or Gatekeeper
assessment was performed. The evidence class is cross-compiled plus static
inspection, not macOS-tested.

## Sources and related pages

- Apple developer documentation: https://developer.apple.com/documentation/
- Notarizing macOS software: https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
- Information Property List: https://developer.apple.com/documentation/bundleresources/information-property-list
- Apple open source: https://opensource.apple.com/
- `references/platforms/macos/macos-cross-inspection.md`
- `references/platforms/cross-platform/build-and-test-matrix.md`
- `labs/cross-platform-compat/README.md`
