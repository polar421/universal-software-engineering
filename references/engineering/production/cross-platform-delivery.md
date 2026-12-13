---
title: "Cross-platform delivery: evidence, not assumptions"
topic: "engineering/production/cross-platform-delivery"
scope: "Ship and support Linux, Windows and macOS software by distinguishing host, target and runner, recording native execution evidence, and refusing to turn cross-compilation or a container into a platform claim"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://doc.rust-lang.org/rustc/platform-support.html
  - https://go.dev/doc/install/source
  - https://cmake.org/cmake/help/latest/manual/cmake-toolchains.7.html
  - https://github.com/actions/runner-images
  - https://learn.microsoft.com/windows/win32/seccrypto/cryptography-tools
  - https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
  - https://learn.microsoft.com/windows/win32/services/services
  - https://specifications.freedesktop.org/basedir-spec/latest/
related:
  - references/platforms/cross-platform/build-and-test-matrix.md
  - references/platforms/cross-platform/strategy-and-abstraction.md
  - references/platforms/windows/packaging-distribution.md
  - references/platforms/linux/packaging.md
  - references/engineering/production/deployment-strategies.md
  - references/engineering/deployment/packaging-and-updates.md
---

# Cross-platform delivery

Cross-platform support is a claim about behaviour on a target operating system.
It is not a compiler flag, a CI YAML matrix or a container that happens to run on
a Linux host. A binary can cross-compile cleanly and fail at startup because it
expects a different C library, a path separator, a code page or a service
manager. The only honest evidence is an artifact executed on the target platform,
with the environment and result recorded.

This page owns the **delivery evidence contract** for Linux, Windows and macOS.
Build-system mechanics are in `references/platforms/cross-platform/build-and-test-matrix.md`;
platform APIs and packaging are in the Linux, Windows and macOS pages. Use this
page when deciding what "supported" means and what must be tested before saying
it.

## Contents

- [When to use this page](#when-to-use-this-page)
- [When not to use this page](#when-not-to-use-this-page)
- [Workflow](#workflow)
- [1. Write the support contract first](#1-write-the-support-contract-first)
- [2. Host, target and runner](#2-host-target-and-runner)
- [3. Cross-compilation is not execution](#3-cross-compilation-is-not-execution)
- [4. Containers are Linux process evidence](#4-containers-are-linux-process-evidence)
- [5. Paths, filesystems and line endings](#5-paths-filesystems-and-line-endings)
- [6. Encoding, locale and time](#6-encoding-locale-and-time)
- [7. Processes, signals and services](#7-processes-signals-and-services)
- [8. Packaging, signing and updates](#8-packaging-signing-and-updates)
- [9. The CI matrix](#9-the-ci-matrix)
- [10. Minimum versions and support windows](#10-minimum-versions-and-support-windows)
- [11. Recording platform evidence](#11-recording-platform-evidence)
- [12. Honest support claims](#12-honest-support-claims)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A release claims Linux, Windows and macOS support from one build machine.
- A cross-compiled binary starts on the build host but not on the target.
- Packaging, signing, notarization or installer behaviour must be verified.
- A CI matrix passes but the product has never been opened by a user on that OS.
- A support policy needs minimum versions and an end-of-support statement.
- A release note says "works on Windows" and someone asks for evidence.
- A container image is being presented as portable across operating systems.

## When not to use this page

- A single-platform internal tool with one known runtime. Record the environment
  and move on; a three-OS matrix is unnecessary.
- A pure server-side web service whose clients are browsers. Browser testing is
  a different matrix from native OS support.
- A build-system question with no delivery claim. Use the compiler and packaging
  pages.
- An unsupported platform experiment. Label it experimental and do not put it in
  the support contract.

## Workflow

1. **Define the supported matrix.** Operating systems, versions, architectures,
   package formats, minimum hardware and required runtime libraries.
2. **Build per target.** Produce a named artifact for each target; record
   compiler, SDK, target triple and dependency versions.
3. **Test on each target.** Run the artifact on a native runner or a real device.
   Unit tests on the build host do not count as target execution.
4. **Exercise platform integration.** Files, paths, permissions, services,
   notifications, installers, signing and updates.
5. **Package and sign.** Produce the platform's expected format and verify the
   signature on a clean target.
6. **Record evidence.** Artifact digest, runner image/version, commands, result
   and known unexecuted surfaces.
7. **Publish the support statement.** Say what was tested, what is best effort
   and what is unsupported.
8. **Re-run when the platform changes.** OS updates, runner image updates, SDK
   changes and certificate expiry can invalidate a prior pass.

## 1. Write the support contract first

"Cross-platform" is too broad to test. Define rows:

| Dimension | Example |
| --- | --- |
| OS family and version | Ubuntu 24.04, Windows 11 23H2, macOS 14.5 |
| Architecture | x86_64, arm64 |
| Package | `.deb`, `.rpm`, AppImage, MSIX, `.dmg` |
| Runtime | bundled, system Python, .NET runtime, JRE |
| Display/session | Wayland, X11, Windows desktop, headless |
| Minimum hardware | RAM, GPU, disk |
| Integration | tray, notifications, file associations, service |
| Support level | tested, best effort, unsupported |

A support matrix with one row per combination is honest but expensive. Collapse
only when the code paths are genuinely shared and the risk is understood. "Linux"
is not one platform: glibc vs musl, Wayland vs X11, systemd vs other init and
different package policies produce different failures.

## 2. Host, target and runner

Three machines or environments matter:

```text
host (compiler)  ->  target artifact  ->  runner (execution)
x86_64 Linux         Windows x86_64       Windows VM/device
x86_64 Linux         macOS arm64          macOS runner
arm64 macOS          Linux arm64          Linux container/VM
```

- **Host:** where compilation happens. It determines available headers, linkers
  and SDKs, not runtime behaviour.
- **Target:** the OS/architecture/ABI named by the artifact. A target triple is
  a contract; `x86_64-unknown-linux-gnu` and `x86_64-unknown-linux-musl` are not
  interchangeable.
- **Runner:** where the artifact executes. It must match the support row, not
  merely share a CPU architecture.

A macOS binary cannot be built or signed correctly on Linux without Apple
tooling and entitlements. A Windows GUI application can sometimes be built with
MinGW on Linux, but that does not test Windows services, registry, DPI,
Authenticode or the Windows runtime.

## 3. Cross-compilation is not execution

Cross-compilation is useful for producing artifacts and catching compile-time
portability errors. It cannot prove:

- the dynamic loader finds the right libraries;
- the app starts under the target's session manager;
- file paths, permissions and case sensitivity behave;
- a service/daemon installs and restarts;
- code signing and notarization pass;
- high-DPI, fonts, audio or GPU behaviour;
- the installer upgrades an existing version.

Cross-compilation evidence should be labelled **compiled for target, not
executed**. If the only run was under Wine or a compatibility layer, label that
separately; Wine is not Windows and cannot prove native integration.

`file`, `otool`, `dumpbin`, `ldd` and `signtool` inspect artifacts. They do not
replace a target run.

## 4. Containers are Linux process evidence

A Linux container shares the host kernel. It is excellent evidence for a Linux
userspace process and its dependencies, and it is the right default for a server
workload. It is not evidence for:

- Windows or macOS native behaviour;
- kernel modules, eBPF, GPU drivers or host device access;
- desktop integration, systemd services, D-Bus or a real display session;
- a different libc or kernel version than the host (unless the container
  actually provides it);
- installation and upgrade through the platform package manager.

A container image that runs on the build host proves the image's entry point and
Linux userspace, not "cross-platform support". Multi-arch image builds also need
execution on each architecture or emulation, clearly labelled.

## 5. Paths, filesystems and line endings

Path assumptions are the most common portability defect.

| Concern | Linux/macOS | Windows |
| --- | --- | --- |
| Separator | `/` | `\` (accepts `/` in many APIs) |
| Root | `/` | drive letters, UNC paths |
| Config location | XDG (`$XDG_CONFIG_HOME`), `~/.config` | `%APPDATA%`, `%LOCALAPPDATA%` |
| Cache | `$XDG_CACHE_HOME` | `%LOCALAPPDATA%` |
| Temp | `/tmp`, `TMPDIR` | `%TEMP%` |
| Case sensitivity | usually sensitive (macOS default insensitive) | insensitive, preserving |
| Reserved names | few | `CON`, `PRN`, `AUX`, `NUL`, trailing dot/space |
| Long paths | usually fine | depends on API/manifest/policy |
| Executable bit | meaningful | not used |
| Symlinks | common | privileges/developer mode may be required |

Use platform path APIs, not string concatenation. Do not assume a home directory
is `$HOME` on Windows. Do not assume `/` is writable. Normalize and validate
user-supplied paths, and test paths with spaces, Unicode and very long names.

Line endings: choose a repository policy (`.gitattributes`), generate text in
the platform convention where required, and never let CRLF leak into shell
scripts, configs or hashes that expect LF. Binary files must be marked binary.

## 6. Encoding, locale and time

- Use UTF-8 internally and at API boundaries; declare it explicitly.
- Do not rely on the process's default code page on Windows.
- Sort and compare with a defined collation; database and filesystem ordering
  may differ.
- Format numbers, dates and currency with locale-aware libraries, but store
  timestamps in UTC and transmit an offset or zone.
- Test non-ASCII usernames, paths and environment values.
- Handle time zones and daylight-saving transitions explicitly; do not assume
  local time is monotonic.
- Be careful with case folding and Unicode normalization across macOS, Windows
  and Linux filesystems.

A locale-dependent `toLowerCase()` or date parser can pass in one environment
and fail in another. Tests should set the locale deliberately rather than rely
on the developer's machine.

## 7. Processes, signals and services

| Concern | Linux/macOS | Windows |
| --- | --- | --- |
| Graceful stop | `SIGTERM` | console control event, service stop |
| Interrupt | `SIGINT` | Ctrl+C / console event |
| Reload | `SIGHUP` (not universal) | service control / IPC |
| Child process groups | process groups, sessions | job objects |
| Service manager | systemd, launchd | Service Control Manager |
| Daemonize | fork/setsid or supervisor | service host, no fork |
| File locking | advisory `flock`/`fcntl` | mandatory byte-range locks |
| Permissions | mode bits, ACLs | ACLs, integrity levels |

Do not ship a Unix daemon that assumes `fork()` on Windows. Do not assume a
Windows service can show UI or read the user's environment. Define shutdown
timeouts and idempotent cleanup; a service manager may terminate a process that
does not stop in time.

## 8. Packaging, signing and updates

Each platform has a native contract:

- **Linux:** `.deb`/`.rpm` metadata and dependencies, AppImage/Flatpak sandbox
  permissions, desktop entries, icons, MIME types, systemd units and package
  signing. Test install, upgrade and uninstall on a clean image.
- **Windows:** MSI/MSIX/EXE installer, per-user vs per-machine install, upgrade
  and rollback, Authenticode signing with a trusted timestamp, SmartScreen
  reputation, registry/service cleanup. Verify the signature with `signtool` on
  a clean machine.
- **macOS:** `.app` bundle structure, `Info.plist`, hardened runtime,
  entitlements, code signing with a Developer ID, notarization and stapling,
  Gatekeeper on a clean machine, universal binaries if claimed. Test the
  notarized artifact, not only the local unsigned build.

An update mechanism needs a signed manifest, version monotonicity, rollback and
a recovery path for a failed update. A downloaded binary without signature
verification is a remote-code-execution path. Test update from the previous
supported version, not only a fresh install.

## 9. The CI matrix

A CI matrix is a set of claims. Each row should map to a support-matrix row.

```yaml
# Illustrative shape, not a claim that these runners ran.
strategy:
  matrix:
    include:
      - os: ubuntu-24.04
        artifact: linux-x86_64
        package: deb
      - os: windows-2022
        artifact: windows-x86_64
        package: msix
      - os: macos-14
        artifact: macos-arm64
        package: dmg
```

Rules:

- Use native runners for native claims. Emulation must be labelled.
- Pin runner images or record their versions; `latest` changes under you.
- Build once per target, test the built artifact, promote the same digest.
- Run at least a smoke test and one platform-integration test per row.
- Keep a headless job for logic and a headed/device job for UI claims.
- Do not let one platform's failure block feedback from the others; report the
  matrix honestly.
- Cache carefully; a cache keyed only by OS can hide a toolchain change.

A matrix that builds but never runs the artifact is a build matrix, not a test
matrix.

## 10. Minimum versions and support windows

State the minimum and maximum tested versions, and the support policy:

- minimum OS version and why (API, runtime, security update);
- supported architectures;
- required system libraries or runtime;
- vendor support dates for the OS, runtime and database;
- upgrade path from the previous major version;
- end-of-support behaviour (warn, read-only, refuse to start, best effort).

A minimum version should be tested, not guessed. A maximum "tested" version is
not a guarantee for future OS releases; schedule revalidation. Record the exact
runner image and OS build, because "Windows 11" spans multiple builds.

## 11. Recording platform evidence

Use a machine-readable record per release:

```json
{
  "artifact": "app-1.4.0-windows-x86_64.msix",
  "sha256": "<digest>",
  "target": "windows-x86_64",
  "host": "ubuntu-24.04",
  "runner": "windows-2022 image 2026.11.15",
  "execution": "native",
  "commands": ["app.exe --self-test", "installer smoke"],
  "result": "pass",
  "unexecuted": ["high-DPI multi-monitor", "enterprise MSI transform"]
}
```

The record must distinguish:

- **native execution:** artifact ran on the target OS;
- **emulated/compatibility execution:** Wine, Rosetta, emulation; label it;
- **cross-compiled only:** built for target, never executed;
- **container execution:** Linux userspace on a Linux kernel;
- **static inspection:** signature, file type, dependency listing.

A support claim should cite the evidence row. If the row is missing, the claim is
aspirational.

## 12. Honest support claims

Use precise language:

| Evidence | Say |
| --- | --- |
| Native smoke + integration on Windows 11 23H2 | "Tested on Windows 11 23H2 x86_64" |
| Cross-compiled Windows binary, never run | "Windows build produced; not executed" |
| Linux container only | "Linux container image tested on kernel X" |
| macOS build on Linux | "macOS build not verified; requires Apple tooling" |
| Wine run | "Runs under Wine; native Windows untested" |
| No target run | "Unsupported/experimental" |

Never turn a build matrix into a support matrix. Never say "works on macOS"
because a CI job compiled an object file. Users experience the packaged,
installed, launched application on their OS, not the compiler's exit code.

## Failure cases

| Symptom | Likely cause | First check | Corrective action |
| --- | --- | --- | --- |
| Binary starts on build host, fails on target | wrong libc/ABI or missing runtime | `ldd`/`dumpbin`, target error | build against target ABI; bundle runtime |
| Installer works fresh, upgrade fails | old files/registry/service not migrated | upgrade log, previous version | test upgrade path; add migration/rollback |
| Paths break on Windows | hard-coded `/`, `$HOME`, case assumptions | path construction and logs | platform path APIs; test spaces/Unicode |
| macOS app blocked by Gatekeeper | unsigned/not notarized | `codesign`, `spctl` | sign, notarize, staple, test clean machine |
| Windows warns on download | unsigned or no reputation | Authenticode signature | sign with trusted timestamp; publish hash |
| Service does not stop | signal/console-event mismatch | service manager log | handle platform stop; enforce timeout |
| Text/garbled output | code page or locale | encoding of input/output | UTF-8, explicit locale; test non-ASCII |
| CI green, UI broken | build-only matrix or headless runners | artifact run evidence | native headed/device test |
| Container called cross-platform | shared Linux kernel | host OS and kernel | label as Linux userspace; test real targets |

## Validation checklist

- [ ] The support matrix names OS versions, architectures, packages and levels.
- [ ] Each supported row has an artifact digest and a native execution record.
- [ ] Cross-compiled artifacts are labelled unexecuted, not supported.
- [ ] Containers are described as Linux userspace, not multi-OS proof.
- [ ] Paths, Unicode, spaces, case and line endings are tested on each OS.
- [ ] Locale, encoding and time-zone behaviour is explicit.
- [ ] Signals/services/shutdown are tested under each platform's manager.
- [ ] Installers are tested for fresh install, upgrade and uninstall.
- [ ] Signatures/notarization are verified on a clean target.
- [ ] Update manifests are signed and rollback is tested.
- [ ] CI runner images and OS builds are recorded, not floating `latest`.
- [ ] Minimum versions are tested; EOL dates are tracked.
- [ ] Evidence distinguishes native, emulated, cross-compiled and container.
- [ ] Release notes cite the tested matrix and name unsupported surfaces.

## Sources

- Rust platform support and target triples: <https://doc.rust-lang.org/rustc/platform-support.html>
- Go cross-compilation: <https://go.dev/doc/install/source>
- CMake cross-compiling toolchains: <https://cmake.org/cmake/help/latest/manual/cmake-toolchains.7.html>
- GitHub-hosted runner images and included software: <https://github.com/actions/runner-images>
- Microsoft cryptography tools, including `signtool`: <https://learn.microsoft.com/windows/win32/seccrypto/cryptography-tools>
- Apple notarization: <https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution>
- Windows services: <https://learn.microsoft.com/windows/win32/services/services>
- XDG Base Directory specification: <https://specifications.freedesktop.org/basedir-spec/latest/>

## Related

- `references/platforms/cross-platform/build-and-test-matrix.md` for compiler and CI
  mechanics.
- `references/platforms/cross-platform/strategy-and-abstraction.md` for platform
  abstraction design.
- `references/platforms/windows/packaging-distribution.md` for Windows installers and
  signing.
- `references/platforms/linux/packaging.md` for Linux package formats.
- `references/engineering/production/deployment-strategies.md` for rollout and rollback.
- `references/engineering/deployment/packaging-and-updates.md` for update architecture.
