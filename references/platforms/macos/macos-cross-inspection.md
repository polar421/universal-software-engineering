---
title: "macOS cross-builds, Mach-O inspection and hosted CI"
topic: "platforms/macos/macos-cross-inspection"
scope: "What can be cross-built from Linux, how to inspect Mach-O and bundles, universal binaries, explicit macOS runner jobs and the boundary between inspection and a native run"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://go.dev/doc/install/source
  - https://doc.rust-lang.org/rustc/platform-support.html
  - https://developer.apple.com/documentation/xcode/
  - https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
  - https://docs.github.com/actions/using-github-hosted-runners/about-github-hosted-runners
related:
  - references/platforms/macos/macos-compatibility.md
  - references/platforms/cross-platform/build-and-test-matrix.md
  - references/platforms/linux/linux-first-index.md
  - labs/cross-platform-compat/README.md
---

# macOS cross-builds, inspection and hosted CI

A Linux host can produce some macOS binaries and inspect their containers. It
cannot load them with dyld, run AppKit, access the Keychain, verify a signature
with Apple's trust services, or complete notarization. The useful Linux-first
workflow therefore has a sharp split:

- **cross-build and inspect** on Linux;
- **native build, test and sign** on macOS or a hosted macOS runner.

This page covers the first part and the CI configuration for the second. It does
not upgrade a Mach-O header into a macOS run.

## What can be cross-built from Linux

| Source | Toolchain on Linux | Produces | Limit |
| --- | --- | --- | --- |
| Pure Go | `GOOS=darwin GOARCH=arm64/amd64` | Mach-O executable | No dyld/framework run |
| Rust (pure) | target plus a linker; osxcross or SDK for some crates | Mach-O | C dependencies and frameworks need an SDK |
| C/C++ | osxcross or a legally obtained SDK | Mach-O | SDK licensing, linker, frameworks |
| Swift | Swift toolchain with macOS SDK | Mach-O | Not a Linux-native standard workflow |
| .NET | `dotnet publish -r osx-arm64` | Managed apphost | Native AOT and Mac-specific workloads need macOS |
| Electron/Tauri | Node/Rust cross-build plus packaging | `.app`/DMG | Signing/notarization on macOS |
| Python | PyInstaller/Nuitka cannot cross-compile to macOS reliably | — | Build on macOS |

The Phase 7 lab uses pure Go. It has no cgo, no framework, no AppKit and no
Objective-C. That is why cross-compilation is possible and why the resulting
evidence is narrow.

## Go cross-build

```bash
CGO_ENABLED=0 GOOS=darwin GOARCH=arm64 \
  go build -trimpath -ldflags "-s -w" -o build/compatprobe-darwin-arm64 .
CGO_ENABLED=0 GOOS=darwin GOARCH=amd64 \
  go build -trimpath -ldflags "-s -w" -o build/compatprobe-darwin-amd64 .
```

Why this works: the Go standard library has a Darwin port and the build is
pure Go; no macOS C library or SDK is needed. Why it is limited: the program
cannot use cgo, AppKit, Foundation or any framework, and the resulting binary
still has to be loaded by dyld on macOS.

The Go linker records a minimum macOS version (`minos 11.0` in the observed
binary). If the product needs a newer deployment target, confirm how the
toolchain sets it; do not assume the `Info.plist` minimum changes the Mach-O
load command.

## Rust and C/C++

Rust's `aarch64-apple-darwin` and `x86_64-apple-darwin` targets need a linker
and the macOS SDK for most real applications. `osxcross` packages a toolchain
around an SDK, but SDK licensing and versioning are the developer's
responsibility. A pure-Rust binary with no C dependencies may link with a
suitable cross linker, but frameworks and native crates usually require more.

For C/C++, a Mach-O without an SDK may compile a tiny freestanding program, but
system headers, frameworks and `libSystem` linkage need an SDK/sysroot. Do not
claim a macOS build because a `.o` file was produced.

## Inspecting Mach-O

```bash
file build/compatprobe-darwin-arm64
llvm-objdump --macho --private-headers build/compatprobe-darwin-arm64
llvm-objdump --macho --dylibs-used build/compatprobe-darwin-arm64
```

Look for:

- `MH_MAGIC_64` and the expected CPU type (`ARM64` or `X86_64`);
- `LC_BUILD_VERSION` with platform `macos`, `minos` and `sdk`;
- `LC_MAIN` entry point;
- `LC_LOAD_DYLIB` dependencies;
- `LC_RPATH` search paths;
- `LC_CODE_SIGNATURE` (a signature may be ad-hoc or absent in a cross-build);
- `PIE`/`DYLDLINK` flags.

Observed:

```text
Mach-O 64-bit arm64 executable, flags:<|DYLDLINK|PIE>
cmd LC_BUILD_VERSION
platform macos
minos 11.0
sdk 11.0
```

This proves container and architecture, not loadability. `llvm-objdump` is a
static inspection tool; it does not execute dyld.

## Universal binaries

A universal binary is a fat Mach-O containing slices:

```bash
lipo -create app-arm64 app-x86_64 -output app-universal
lipo -info app-universal
lipo -thin arm64 app-universal -output app-arm64
```

`lipo` runs on macOS. Linux tools can inspect a fat header but cannot create a
properly signed universal app with Apple's toolchain. Build and test each slice
first; a universal wrapper does not fix an architecture-specific bug.

## Bundles and frameworks

A macOS app bundle has a strict layout and signing order:

```text
MyApp.app/Contents/
├── Info.plist
├── MacOS/MyApp
├── Frameworks/Foo.framework/
└── Resources/
```

Nested frameworks, dylibs and helpers must be signed before the outer app.
`codesign --deep` is a convenience, not a substitute for understanding the
bundle. A missing `Info.plist` key, an unsigned nested binary or a wrong
`@rpath` produces launch failures that a Linux build log cannot reveal.

For a command-line tool, a bundle is optional. For a GUI app, LaunchServices,
Dock integration, document types and menu behavior normally require one.

## Signing and notarization pipeline

The macOS-only pipeline:

```bash
codesign --force --options runtime \
  --entitlements packaging/macos/entitlements.plist \
  --sign "$SIGNING_IDENTITY" MyApp.app
codesign --verify --deep --strict --verbose=2 MyApp.app
xcrun notarytool submit MyApp.zip --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple MyApp.app
spctl --assess --type execute --verbose=2 MyApp.app
```

Requirements:

- a Developer ID certificate in the login keychain;
- a notarytool keychain profile or App Store Connect API key;
- hardened runtime;
- minimal entitlements;
- all nested code signed;
- a zip/DMG/pkg in a format notarytool accepts.

The Phase 7 lab has `Info.plist`, `entitlements.plist`, a bundle assembly script
and a signing script. It parses the plists and shell syntax on Linux, and it
does not run `codesign`, `notarytool`, `stapler` or `spctl`.

## Hosted macOS CI

A workflow that will produce native evidence when run:

```yaml
macos-arm64:
  runs-on: macos-15
  steps:
    - uses: actions/checkout@v4
    - uses: actions/setup-go@v5
      with:
        go-version: "1.24.x"
    - run: uname -m
    - run: go test ./...
    - run: CGO_ENABLED=0 go build -o compatprobe .
    - run: ./compatprobe -selftest

macos-intel:
  runs-on: macos-15-intel
  steps:
    - uses: actions/checkout@v4
    - uses: actions/setup-go@v5
      with:
        go-version: "1.24.x"
    - run: uname -m
    - run: go test ./...
    - run: CGO_ENABLED=0 go build -o compatprobe .
    - run: ./compatprobe -selftest
```

Record the actual runner image, `uname -m`, `sw_vers`, the toolchain version and
the job URL. `macos-latest` may change architecture or OS version; explicit
labels reduce ambiguity. A hosted runner is native macOS execution, but it is
not the developer's Mac, not every macOS version and not a signed/notarized
release unless those steps ran.

Hosted runners cannot validate a Developer ID signature without the
certificate and notarization credentials. Keep signing in a protected release
job, not a pull-request job.

## Automated inspection from Linux

The Phase 7 compatibility lab automates:

1. `file` reports Mach-O 64-bit for arm64 and x86_64;
2. `llvm-objdump --macho --private-headers` finds `LC_BUILD_VERSION` and
   `platform macos`;
3. `Info.plist` and `entitlements.plist` parse;
4. the CI workflow names explicit runners and includes `uname -m`;
5. shell and PowerShell scripts parse;
6. the Windows PE and Linux ELF are inspected separately.

It does not automate a macOS run. The lab's status is partial, and its README
states that macOS was cross-compiled and inspected only.

## Workflow

1. Choose a cross-toolchain that can emit Mach-O for the required architecture;
   record the linker and SDK assumptions.
2. Build each architecture separately and keep the unstripped artifacts for
   inspection.
3. Inspect with `llvm-objdump --macho --private-headers`, `file` and a symbol
   check; confirm platform, minos, CPU type and load commands.
4. If producing a universal binary, combine slices with `llvm-lipo` and verify
   both architectures remain present.
5. Validate `Info.plist`, bundle layout and signing/notarization scripts as
   static inputs; do not call them executed macOS evidence.
6. Author the macOS CI jobs and mark them configuration-only until a hosted
   runner or Mac actually runs them.

## Failure modes

| Symptom | Cause | Check |
| --- | --- | --- |
| Cross-build works, app fails on macOS | Missing framework/rpath or invalid signature | macOS console; `otool -L`; `codesign --verify` |
| `lipo` cannot create universal binary | Wrong input format or missing slice | `file`, `lipo -info` inputs |
| Mach-O has wrong minimum OS | Toolchain default or deployment target | `LC_BUILD_VERSION`; build flags |
| Notarization rejects a nested binary | Unsigned framework/helper | Sign inside-out; `notarytool log` |
| Gatekeeper blocks a downloaded app | No notarization ticket/quarantine | `spctl`, `stapler`, System Settings |
| CI job runs on the wrong architecture | Label drift | Print `uname -m`; use explicit labels |
| Linux test passes, macOS fails on paths | Case-insensitive APFS/Unicode | Test archive names on macOS |
| `codesign` fails with entitlements | Invalid entitlement or hardened runtime conflict | Inspect plist and signing log |

## Validation

```bash
cd labs/cross-platform-compat
make macos
file build/compatprobe-darwin-arm64 build/compatprobe-darwin-amd64
llvm-objdump --macho --private-headers build/compatprobe-darwin-arm64 |
  grep -E 'MH_MAGIC|LC_BUILD_VERSION|platform|minos'
python3 tests/verify_artifacts.py
```

Expected: two Mach-O files, valid load commands and plist/CI checks. The
expected **not** observed: dyld loading, AppKit/Foundation execution, Keychain,
codesign verification, notarization, Gatekeeper, Apple Silicon runtime. Those
require macOS.

## Sources and related pages

- Go cross compilation: https://go.dev/doc/install/source
- Rust platform support: https://doc.rust-lang.org/rustc/platform-support.html
- Xcode documentation: https://developer.apple.com/documentation/xcode/
- Notarization: https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
- GitHub-hosted runners: https://docs.github.com/actions/using-github-hosted-runners/about-github-hosted-runners
- `references/platforms/macos/macos-compatibility.md`
- `references/platforms/cross-platform/build-and-test-matrix.md`
- `labs/cross-platform-compat/README.md`
