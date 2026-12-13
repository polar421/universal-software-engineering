---
title: "Swift and Objective-C: Apple platforms, SwiftPM and interop"
topic: "languages/families/swift-objective-c"
scope: "Swift toolchain, language model, Apple UI frameworks, Objective-C interop and app distribution"
status: researched
last_verified: 2026-12-04
confidence: medium
sources:
  - https://www.swift.org/documentation/
  - https://developer.apple.com/documentation/swift
  - https://developer.apple.com/documentation/xcode/
  - https://www.swift.org/documentation/package-manager/
  - https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
related:
  - references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md
  - references/application-types/mobile/mobile.md
  - references/platforms/cross-platform/strategy-and-abstraction.md
  - references/languages/cpp/cpp.md
---

# Swift and Objective-C

Swift is Apple's primary application language, and since the open-source
toolchain it also runs on Linux, Windows and embedded targets with a growing
server ecosystem. Objective-C remains in production because decades of macOS and
iOS frameworks, libraries and applications are written in it, and because
Swift's interoperability with C and Objective-C is a design feature rather than
an afterthought. The practical questions are how to structure a Swift package,
when SwiftUI is sufficient, how to call Objective-C safely, and how to sign and
distribute the result.

## Contents

- When to use this page
- The model
- Toolchain and package structure
- Swift that changes design
- SwiftUI, UIKit and AppKit
- Objective-C interop
- Cross-platform Swift
- Testing and debugging
- Packaging and distribution
- Failure modes
- Verification
- Sources
- Related

## When to use this page

- Building a macOS, iOS, iPadOS, watchOS or visionOS app, or a Swift package.
- Choosing between SwiftUI and UIKit/AppKit for a screen or a whole app.
- Calling an Objective-C or C library from Swift, or exposing Swift to
  Objective-C.
- Running Swift on Linux for a service or CLI, and hitting Foundation or
  Dispatch differences.
- Signing, notarising and distributing a macOS app outside the App Store.
- For the operating system itself read
  `references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md`; for cross-platform
  mobile choices read `references/application-types/mobile/mobile.md`.

## The model

Swift is statically typed, compiled with LLVM, and uses automatic reference
counting (ARC) rather than a tracing garbage collector. Value types (`struct`,
`enum`) copy; reference types (`class`, closures capturing references) share and
are reference-counted. That distinction explains most Swift performance and
lifetime behaviour.

Optionals are a first-class enum: `T?` is either `.some(T)` or `.none`. The
compiler forces you to unwrap before use, which eliminates the null-pointer class
of bug in pure Swift, but not in imported Objective-C APIs unless they are
annotated for nullability.

Protocols plus extensions provide polymorphism without inheritance. Swift's
protocols can have associated types and default implementations, which makes
them closer to type classes than to Java interfaces in expressive power, and
also makes generic code and existential (`any P`) code behave differently.

Concurrency uses `async`/`await` over structured tasks, with actors providing
mutual exclusion for mutable state. `Sendable` marks values that can cross
concurrency domains safely; the compiler checks it under strict concurrency.
This is a compile-time model, not a runtime lock: an actor method that awaits
can interleave with other actor methods at suspension points.

## Toolchain and package structure

On macOS, install Xcode from the App Store or the developer downloads page, then
select it and accept the licence:

```bash
xcode-select --install          # command line tools only
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
xcodebuild -version
swift --version
```

On Linux, install the open-source toolchain from swift.org or the distribution:

```bash
# Ubuntu / Debian (toolchain from swift.org recommended for current releases)
sudo apt install swiftlang

# Arch / CachyOS (AUR or the distribution package, depending on availability)
sudo pacman -S swift

swift --version
```

Windows support exists but lags macOS and Linux; treat it as experimental for
production and verify Foundation coverage for the APIs you need.

A Swift package is defined by `Package.swift`:

```text
Package.swift
Sources/
  AcmeCore/
    Money.swift
  AcmeCLI/
    main.swift
Tests/
  AcmeCoreTests/
    MoneyTests.swift
```

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Acme",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "AcmeCore", targets: ["AcmeCore"]),
        .executable(name: "acme", targets: ["AcmeCLI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.5.0"),
    ],
    targets: [
        .target(name: "AcmeCore"),
        .executableTarget(
            name: "AcmeCLI",
            dependencies: [
                "AcmeCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(name: "AcmeCoreTests", dependencies: ["AcmeCore"]),
    ]
)
```

Use `swift package init --type executable` or `--type library` to generate a
manifest with a tools version that matches the installed toolchain, rather than
copying a version from a tutorial. The tools version is a compatibility
declaration: a manifest requiring a newer tools version fails on an older
toolchain with an explicit error.

Common commands:

```bash
swift build
swift build -c release
swift test
swift run acme --help
swift package resolve
swift package show-dependencies
swift package archive-source
```

For an Xcode project, `xcodebuild` is the reproducible interface:

```bash
xcodebuild -scheme Acme -configuration Release -destination 'platform=macOS' build
xcodebuild -scheme Acme -destination 'platform=iOS Simulator,name=iPhone 16' test
xcodebuild -showBuildSettings | grep -E 'PRODUCT_BUNDLE_IDENTIFIER|CODE_SIGN'
```

Commit the `.xcodeproj`/`.xcworkspace` or the `Package.swift`, not both as
competing sources of truth. If an app uses SwiftPM dependencies, Xcode resolves
them into the workspace; in CI, resolve and cache them deliberately.

## Swift that changes design

**Optionals and early exit.** Prefer `guard let` to nested `if let`; it keeps the
success path unindented and makes the failure path explicit.

```swift
guard let url = URL(string: raw), url.scheme == "https" else {
    throw ValidationError.invalidURL(raw)
}
```

**Value semantics.** `struct` is the default for models and messages. Use
`class` when identity matters, when the object must be shared and mutated, or
when Objective-C interop requires it. A `struct` containing a `class` reference
is not deeply immutable.

**Enums with associated values** model states better than a set of booleans:

```swift
enum LoadState<Value> {
    case idle
    case loading
    case loaded(Value)
    case failed(Error)
}
```

**Actors** protect mutable state:

```swift
actor Counter {
    private var value = 0
    func increment() -> Int { value += 1; return value }
}
```

Calling `await counter.increment()` serialises access. Do not hold an actor
across a long-running synchronous operation; it blocks every other caller. Split
work into short actor-isolated mutations and nonisolated computation.

**ARC and retain cycles.** Closures capturing `self` strongly create cycles when
stored on `self`. Use `[weak self]` when the closure outlives the object, and
`unowned` only when the lifetime relationship guarantees the reference. A
leaked view controller or a never-deallocated view model is usually a closure
capture, a delegate held strongly, or a timer retaining its target.

## SwiftUI, UIKit and AppKit

| Framework | Platforms | Model | Use when |
| --- | --- | --- | --- |
| SwiftUI | All Apple platforms | Declarative, state-driven | New apps, settings, forms, lists, prototypes |
| UIKit | iOS/tvOS | Imperative, view controllers | Complex navigation, mature third-party UI, precise control |
| AppKit | macOS | Imperative, responder chain | Document apps, menu-heavy desktop tools, mature macOS behaviour |
| SwiftUI + UIViewRepresentable | iOS/macOS | Hybrid | A single missing control inside an otherwise SwiftUI screen |

SwiftUI's state model is the source of most bugs: `@State` owns value state,
`@Binding` shares it, `@Observable` (Observation framework) tracks reference
models, and `@StateObject`/`@ObservedObject` are the older Combine-based
equivalents. Updating state during view rendering causes "Modifying state during
view update" warnings and undefined behaviour; move the mutation to `.task`,
`.onChange` or an event handler.

For macOS document apps, `DocumentGroup` and `FileDocument`/`ReferenceFileDocument`
handle open/save/autosave. Do not build a document model on ad-hoc `@State` and
manual file dialogs; the platform behaviours (versions, autosave, iCloud) are
hard to reproduce by hand.

## Objective-C interop

Swift imports Objective-C headers through a bridging header (app targets) or a
module map (frameworks). Imported APIs appear as Swift types, but their
nullability depends on annotations:

- `nonnull`/`nullable`/`null_unspecified` and `NS_ASSUME_NONNULL_BEGIN` control
  whether Swift sees `String` or `String?`.
- `NS_SWIFT_NAME`, `NS_SWIFT_UNAVAILABLE` and `NS_REFINED_FOR_SWIFT` adjust the
  imported API.
- `@objc` exposes Swift declarations to Objective-C; it is required for
  selectors, KVO and target-action.
- Objective-C protocols become Swift protocols; optional requirements become
  `@objc optional` methods and must be called with optional chaining.

```objc
NS_ASSUME_NONNULL_BEGIN
@interface ACMEParser : NSObject
- (nullable instancetype)initWithData:(NSData *)data error:(NSError **)error;
- (NSArray<NSString *> *)tokens;
@end
NS_ASSUME_NONNULL_END
```

Without the nullability annotations, Swift treats the initialiser as
`init!` and the array as `[Any]!`, moving failures from compile time to runtime.

**When to keep Objective-C:** maintaining an existing ObjC codebase, integrating
a C++ library that already has an ObjC++ wrapper, or using a framework that has
no Swift interface. Do not rewrite working ObjC for style; migrate at module
boundaries with tests around the behaviour. Objective-C++ (`.mm`) is the bridge
for C++ libraries, and it is often easier to wrap C++ once in ObjC++ than to
expose C++ directly to Swift.

## Cross-platform Swift

Swift on Linux provides Foundation, Dispatch, SwiftNIO-friendly networking and
SwiftPM. It does not provide AppKit, UIKit, SwiftUI, CoreData, Combine (the
open-source Combine-compatible APIs are limited) or most Apple frameworks.

```swift
#if os(Linux)
import Glibc
#elseif os(Windows)
import WinSDK
#else
import Darwin
#endif

func hostName() -> String {
    #if os(Windows)
    return ProcessInfo.processInfo.environment["COMPUTERNAME"] ?? "windows"
    #else
    return ProcessInfo.processInfo.hostName
    #endif
}
```

Test each branch on its own platform. A `#if os(Linux)` path that compiles but
has never run is not support. For server work, Vapor and Hummingbird are mature
Swift frameworks, and SwiftNIO is the event-loop foundation; the deployment
story is a Linux binary plus a container, not an app bundle.

## Testing and debugging

`swift test` runs XCTest by default. swift-testing (`@Test`, `#expect`) is the
newer macro-based framework and is included with recent toolchains; both can
coexist. UI tests require Xcode and a simulator or device.

```bash
swift test --filter MoneyTests
xcodebuild test -scheme Acme -destination 'platform=iOS Simulator,name=iPhone 16'
```

LLDB is the debugger for both Swift and Objective-C:

```bash
lldb .build/debug/acme
(lldb) breakpoint set --name main
(lldb) run
(lldb) bt
```

On Apple platforms, Instruments profiles time, allocations, leaks, energy and
GPU usage. The memory graph debugger in Xcode finds retain cycles faster than
reading code. AddressSanitizer and ThreadSanitizer are available through
`swift build --sanitize=address` and `--sanitize=thread`.

Crash reports need symbols: keep the `.dSYM` bundle for every release, and upload
it to the crash reporter. A symbol-less crash log tells you the stack addresses
and nothing actionable.

## Packaging and distribution

**macOS app bundle.** A `.app` is a directory with `Contents/MacOS/<binary>`,
`Contents/Info.plist`, `Contents/Resources/` and `Contents/_CodeSignature/`.
Code signing covers nested code first, then the bundle:

```bash
codesign --force --deep --options runtime \
  --sign "Developer ID Application: Acme (TEAMID)" Acme.app
codesign --verify --deep --strict --verbose=2 Acme.app
spctl --assess --type execute --verbose Acme.app
```

`--deep` is convenient but not a substitute for signing each nested framework
and helper explicitly; Apple's guidance is to sign inside-out. The hardened
runtime is required for notarisation. Notarisation uploads the signed archive to
Apple, waits for the result, and staples the ticket:

```bash
ditto -c -k --keepParent Acme.app Acme.zip
xcrun notarytool submit Acme.zip --keychain-profile acme-notary --wait
xcrun stapler staple Acme.app
```

Without notarisation, Gatekeeper blocks the app on other machines with a
misleading "damaged" message. Ad-hoc signing (`codesign -s -`) is for local
testing only and does not survive download quarantine.

**iOS.** Distribution goes through an archive, an App Store Connect upload, and
TestFlight or App Store review. Provisioning profiles, bundle identifiers,
entitlements and privacy usage descriptions must match the target. A missing
`NSCameraUsageDescription` is an immediate crash on first camera access, not a
review rejection.

**Swift packages.** A library ships as source via a Git tag; a binary target
ships as an XCFramework. `swift build -c release` produces an executable for
CLI distribution, but macOS CLI tools still need signing and notarisation if
distributed to other machines.

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | Swift toolchain and Foundation; no AppKit/UIKit; Linux-specific packages via SwiftPM. |
| Windows | Experimental Swift toolchain; unsuitable for shipping unless tested there. |
| Cross-compilation | Apple targets require macOS and the Xcode SDK; cross-building from Linux is not supported. |
| Packaging | SwiftPM executables, Xcode archive, notarisation, App Store or TestFlight. |
| Security | Keychain, App Transport Security, code signing and entitlements, secure storage. |
| Debugging | LLDB, Instruments, crash symbolication with dSYMs. |

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| App "is damaged" on another Mac | Not signed/notarised, or quarantined | Developer ID sign, notarise, staple |
| `dyld: Library not loaded` | Framework not embedded or rpath wrong | Embed and sign the framework; check `@rpath` |
| Retain cycle / memory growth | Closure captures `self` strongly, delegate strong | `[weak self]`, `weak var delegate` |
| SwiftUI state warning | State mutated during body evaluation | Move mutation to `.task`/`.onChange` |
| `Sendable` warnings become errors | Strict concurrency enabled | Make types value-like, isolate to an actor, or mark carefully |
| Objective-C optional returns nil unexpectedly | Nullability not annotated | Add `NS_ASSUME_NONNULL` and `nullable` where true |
| Linux build fails on Foundation API | API is Apple-only or has different availability | Guard with `#if canImport(...)`; use a cross-platform library |
| Crash log has no symbols | Missing dSYM | Archive dSYMs with the release and upload them |

## Verification

```bash
swift build -c release
swift test
.build/release/acme --help
codesign --verify --deep --strict --verbose=2 Acme.app
spctl --assess --type execute --verbose Acme.app
```

For an app, install the signed artifact on a machine that has never seen the
development build, launch it from Finder (not the terminal), and exercise the
first-run permission prompts. For iOS, run on a physical device, not only the
simulator: keychain, camera, background modes and performance differ.

## Sources

- Swift documentation: <https://www.swift.org/documentation/>
- Swift Package Manager: <https://www.swift.org/documentation/package-manager/>
- Apple Swift documentation: <https://developer.apple.com/documentation/swift>
- Xcode documentation: <https://developer.apple.com/documentation/xcode/>
- Notarising macOS software: <https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution>

Version note: Swift tools versions, platform availability and notarisation
requirements change with Xcode releases. Check `swift --version`,
`xcodebuild -version` and the current Apple notarisation documentation before
pinning a CI image.

## Related

- `references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md` — macOS bundle layout,
  launchd, permissions and BSD toolchains.
- `references/application-types/mobile/mobile.md` — iOS project structure, signing and store
  submission alongside Android and cross-platform options.
- `references/languages/cpp/cpp.md` — wrapping C++ for Swift through Objective-C++.
- `references/platforms/cross-platform/strategy-and-abstraction.md` — sharing logic across
  Apple and non-Apple platforms without pretending the UI is portable.
