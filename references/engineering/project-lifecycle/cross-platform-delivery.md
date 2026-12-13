---
title: "Cross-platform project delivery"
topic: "engineering/project-lifecycle/cross-platform-delivery"
scope: "Managing Linux, Windows, macOS, Android and web targets with an explicit matrix separating native execution, cross-compilation, static analysis, documentation-only coverage and unverified behaviour"
status: verified
last_verified: 2026-12-07
confidence: high
sources: []
related:
  - references/engineering/project-lifecycle/index.md
  - references/engineering/project-lifecycle/cicd-engineering.md
  - references/engineering/project-lifecycle/deployment-and-operations.md
  - evaluations/phase-16/tasks.json
---

# Cross-platform project delivery

A cross-platform project is not one project with five build commands. Each
target has its own runtime, packaging, signing, update and failure model. The
first discipline is to label what was actually verified.

## The five evidence classes

Phase 16 uses a strict vocabulary:

| Class | Meaning | Example |
| --- | --- | --- |
| native execution | built and run on the target host | Linux binary executed here |
| cross-compilation | produced for another target, not run there | MinGW PE binary |
| static analysis | inspected without executing the target | Android manifest check |
| documentation-only | described, never built or run | macOS signing notes |
| unverified | no evidence | iOS delivery |

These classes are not interchangeable. A cross-compiled binary that was never
executed is not "Windows verified". A manifest check is not an Android runtime
test. A README about notarisation is not a notarised build.

## The Phase 16 matrix

`evaluations/phase-16/workbench/platforms.py` produces the matrix:

| Target | Build | Execute | Status |
| --- | --- | --- | --- |
| Linux | gcc | yes, this host | native-verified |
| Windows | MinGW cross-compile | no | cross-compiled |
| macOS | none | no | documentation-only |
| Android | none | no emulator | static-analysis |
| Web | Node script | yes, in Node | native-verified (not browser) |

`T16-074` checks the Linux binary and its hash; `T16-075` checks the PE header
and that the binary was not executed; `T16-076` checks the Android findings,
the macOS documentation status and the Node run, including that browser
execution is not claimed.

## Linux

Linux is the only native target in this environment. The fixture compiles a C
program with `gcc -std=c11 -Wall -Wextra -Werror -O2`, runs it, and checks the
output and binary hash. This proves the toolchain and the program on this host.

For a distributable Linux application you also need:

- a packaging format (deb, rpm, Flatpak, AppImage, tarball);
- a desktop entry, icons and metadata;
- dependency declarations for the target distributions;
- a filesystem layout (`/usr/bin`, `/usr/lib`, `/etc`, XDG paths);
- a service unit if it is a daemon;
- an uninstall and upgrade path;
- tests on each supported distribution, not just the build host.

None of those are exercised by the Phase 16 matrix.

## Windows

MinGW cross-compilation produces a PE executable:

```bash
x86_64-w64-mingw32-gcc -std=c11 -Wall -Wextra -O2 hello.c -o hello.exe
```

The workbench verifies the `MZ` header and records that the binary was not run
(`T16-075`). Windows behaviour, path semantics, registry, services, installer
and code signing all remain unverified (`D16-001`).

If you need a trustworthy Windows claim, run on Windows or a Windows runner:
build with MSVC or MinGW, run the tests, package with an installer, sign the
binary, and test install, upgrade and uninstall. Wine is not Windows; it is a
compatibility layer with its own bugs.

## macOS

macOS requires Xcode, the macOS SDK, code signing identities and notarisation.
The environment has clang but not the Apple SDK. The matrix records
`documentation-only` and executes nothing (`D16-002`).

A real macOS release needs:

- a signed `.app` or installer with a Developer ID;
- hardened runtime and entitlements;
- notarisation and stapling;
- Gatekeeper testing on a clean machine;
- Apple Silicon and Intel builds or a universal binary;
- a privacy manifest for required-reason APIs.

## Android

The workbench parses a fixture `AndroidManifest.xml` and reports:

- exported activities (`android:exported="true"`);
- cleartext traffic enabled;
- findings with identifiers and severity.

`T16-076` checks the static analysis. No SDK, emulator or device is available
(`D16-003`), so runtime behaviour, permissions at runtime, background limits and
Play signing are unverified.

A real Android delivery needs:

- a signed AAB with a Play or enterprise signing key;
- target SDK and API-level compatibility;
- instrumented tests on an emulator and at least one device;
- network security config and cleartext policy;
- privacy policy and data-safety declaration;
- staged rollout and crash monitoring.

## Web

The fixture runs a JavaScript file in Node and verifies the JSON output
(`T16-076`). That proves the script executes in a Node runtime. It does not
prove browser behaviour: DOM, CSS, accessibility, storage, service workers,
cross-origin policy or mobile browsers need a browser test.

The integrated application in Phase 16 was inspected in the local Chromium
preview, but the suite does not run a browser test (`D16-020`). Cross-browser
and accessibility conformance are not claimed (`D16-021`).

## Managing the matrix

Keep the matrix in machine-readable form and generate the human table from it.
Every row needs a status, the command that produced it, the environment, the
artifact hash where applicable and the limitation. Review it at each release.

Rules:

- never promote a class in prose; promote it by running the missing check;
- a target with no evidence is `unverified`, even if the code looks portable;
- keep platform-specific code behind a small, tested boundary;
- test path separators, line endings, locale, time zone, case sensitivity and
  filesystem permissions;
- treat packaging and signing as first-class engineering, not release-week
  chores.

## Cross-compilation hazards

- `char` signedness, `long` width and struct packing differ.
- Paths use `\` and drive letters on Windows; case-insensitive filesystems hide
  collisions.
- Newlines differ; text protocols must normalise.
- Dynamic library loading and RPATH differ.
- Time zones and locale collation differ.
- Signal and process semantics differ.
- Endianness matters on some targets.

A cross-compiled binary that links successfully can still fail at startup on
the target. Only execution there closes the gap.

## CI strategy

A realistic matrix uses native runners:

| Target | Runner | What runs |
| --- | --- | --- |
| Linux | Linux container or VM | build, unit, integration, package |
| Windows | Windows runner | build, unit, installer, sign |
| macOS | macOS runner | build, unit, notarise, staple |
| Android | Linux + SDK/emulator | build, instrumented tests, sign |
| Web | Linux + browsers | build, unit, browser E2E, accessibility |

Hosted runners were not available for Phase 16 (`D16-005`). The matrix is the
contract for what a CI system must supply, not a claim that it supplied it.

## Limitations

- No Windows, macOS or Android execution (`D16-001`, `D16-002`, `D16-003`).
- No iOS delivery (`D16-004`).
- No browser-based test in the suite (`D16-020`).
- No packaging, installer or signing for any target.
- Cross-compilation covers one small C program only.
