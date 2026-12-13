---
title: "Apple application development: Xcode, SwiftUI, UIKit, signing and distribution"
topic: "application-types/mobile/apple"
scope: "How to structure, build, test, sign and ship iOS and macOS applications with Swift, SwiftUI, UIKit, Objective-C and cross-platform toolkits"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://developer.apple.com/documentation/swiftui
  - https://developer.apple.com/documentation/uikit
  - https://developer.apple.com/documentation/security/keychain-services
  - https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases
  - https://developer.apple.com/documentation/xctest
  - https://developer.apple.com/documentation/xcode/adding-package-dependencies-to-your-app
related:
  - references/application-types/mobile/mobile.md
  - references/languages/families/swift-objective-c.md
  - references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md
---

# Apple application development

Apple development is constrained by the platform as much as by Swift: Xcode and
the SDK are macOS-only, apps are sandboxed and code-signed, iOS background work
is deliberately limited, and distribution runs through App Store Connect or
notarized direct distribution. SwiftUI is the default UI for new apps; UIKit and
AppKit remain necessary for older code and platform-specific behaviour.

This page covers the native path and the cross-platform alternatives. It does not
duplicate the Swift language reference or the macOS filesystem and packaging
material.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The Apple model](#the-apple-model)
- [Tools, project layout and commands](#tools-project-layout-and-commands)
- [SwiftUI and UIKit](#swiftui-and-uikit)
- [Lifecycle and state](#lifecycle-and-state)
- [Entitlements, sandbox and privacy](#entitlements-sandbox-and-privacy)
- [Data and Keychain](#data-and-keychain)
- [Networking](#networking)
- [Background execution](#background-execution)
- [Testing and debugging](#testing-and-debugging)
- [Signing, provisioning and distribution](#signing-provisioning-and-distribution)
- [Objective-C interoperability](#objective-c-interoperability)
- [Cross-platform alternatives](#cross-platform-alternatives)
- [Failure modes](#failure-modes)

## When to use this page

- Starting an iOS, iPadOS, macOS, watchOS or visionOS app in Swift.
- Choosing SwiftUI, UIKit/AppKit or a cross-platform toolkit.
- Diagnosing signing, provisioning, entitlement or background-execution failures.
- Preparing TestFlight or App Store distribution.

Read `references/languages/families/swift-objective-c.md` for language semantics and
`references/application-types/mobile/mobile.md` for the comparison with Android. Read
`references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md` for macOS bundle and
filesystem details that are not UI-specific.

## The Apple model

| Layer | Consequence |
| --- | --- |
| Xcode and SDK | Building, signing, simulators and archives require macOS |
| Swift/Objective-C runtime | Both languages share the Objective-C runtime and can call each other |
| UIKit/AppKit | Long-lived native view and event frameworks; SwiftUI can host them |
| SwiftUI | Declarative views shared across Apple platforms with platform adaptation |
| App sandbox | iOS apps are sandboxed; macOS sandboxing depends on entitlements and distribution |
| Code signing | Identity, team, entitlements and provisioning must agree or install fails |
| App Store review | Privacy, payments, background use, encryption and content rules apply |

SwiftUI and UIKit are not mutually exclusive. A SwiftUI app can wrap a
`UIViewController` with `UIViewControllerRepresentable`, and a UIKit app can host
SwiftUI with `UIHostingController`. Choose per screen, not as an identity.

## Tools, project layout and commands

Install Xcode from the Mac App Store or Apple Developer downloads, then select
the command-line tools:

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
xcodebuild -version
xcrun simctl list devices available
```

A typical app repository separates the app target, tests and shared packages:

A repository holds the `.xcodeproj`, app target, tests and local Swift packages.

Swift Package Manager (SwiftPM) is the default dependency manager for Swift
packages. Xcode can consume local and remote packages; a standalone package
builds without an Xcode project:

```bash
swift test
```

Build and test an app target from the command line:

```bash
xcodebuild -project MyApp.xcodeproj -scheme MyApp \
  -destination 'platform=iOS Simulator,name=iPhone 16' test
```

Device names and runtimes change with Xcode versions; use `-showdestinations`
rather than copying a simulator name from an old tutorial. Archives for
distribution are produced with `xcodebuild archive` and exported with an
`ExportOptions.plist` that names the distribution method.

## SwiftUI and UIKit

A minimal SwiftUI app declares a scene and a root view:

```swift
@main
struct MyApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @State private var count = 0
    var body: some View {
        Button("Count: \(count)") { count += 1 }
    }
}
```

State ownership matters. `@State` owns local value state, `@StateObject` or
`@Observable` owns a reference model, and `@Environment` reads shared values.
Do not create a model inside `body`; the view is recreated frequently.

UIKit remains appropriate for complex collection layouts, precise navigation
control, older deployment targets and APIs without SwiftUI equivalents. A
`UIViewController` owns a view hierarchy and receives lifecycle callbacks such as
`viewDidLoad`, `viewWillAppear` and `viewDidDisappear`. In SwiftUI, use
`task`, `onAppear` and `scenePhase` instead of assuming a view controller
lifecycle.

| Concern | SwiftUI | UIKit/AppKit |
| --- | --- | --- |
| UI declaration | Value-type views and modifiers | Imperative views and constraints |
| State | `@State`, `@Observable`, environment | Properties and controller-owned models |
| Navigation | `NavigationStack`, sheets | Navigation controllers, coordinators |
| Lists | `List`, lazy stacks | Table/collection views |
| Platform reach | iOS, macOS, watchOS, tvOS, visionOS | Per-platform frameworks |
| Mature integrations | Growing; some APIs need representables | Broadest and oldest |

## Lifecycle and state

iOS can suspend or terminate an app at any time. Persist user work when it
changes, not only in `applicationWillTerminate`, which is not guaranteed to run.
SwiftUI exposes scene phase:

SwiftUI exposes `@Environment(\.scenePhase)`; persist drafts when the phase
changes to `.background`. Long-running work belongs in a task that is cancelled when no longer needed, a
background URL session, or a scheduled background task. Do not assume a timer,
socket or thread keeps running when the app leaves the foreground.

## Entitlements, sandbox and privacy

Entitlements are signed capabilities: push notifications, iCloud, App Groups,
Keychain sharing, associated domains, background modes, camera and microphone
usage descriptions. A capability added in Xcode must also exist in the
provisioning profile and the App ID; a mismatch produces a signing or runtime
failure, not a helpful API error.

iOS apps are always sandboxed. macOS apps can run sandboxed (required for the Mac
App Store) or outside it; direct distribution still needs Developer ID signing,
the hardened runtime and notarization. Do not disable the sandbox or hardened
runtime to make a plugin load. Redesign the integration or use a supported
extension point.

`Info.plist` usage strings are required before protected APIs can be called:

`NSCameraUsageDescription`, `NSPhotoLibraryAddUsageDescription` and similar
keys need a specific, truthful reason; a missing string terminates the app when
the API is called.

App Transport Security blocks arbitrary cleartext HTTP. Add narrow exceptions
only for a specific domain that cannot use TLS, and document why. Privacy
manifests declare collected data and required-reason APIs; App Store review can
reject an app with missing or inaccurate declarations.

## Data and Keychain

| Data | API |
| --- | --- |
| Small preferences | `UserDefaults` |
| Passwords and tokens | Keychain Services |
| Structured local data | SwiftData or Core Data |
| Files | Application Support, Documents, Caches |
| Shared app data | App Group container |
| Secrets shared with a server | Do not embed them in the app |

Use Keychain for credentials, not `UserDefaults`. Store items with an
accessibility class appropriate to the threat model, for example
`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` for background access that
must not migrate to another device. `SecItemAdd`, `SecItemCopyMatching`,
`SecItemUpdate` and `SecItemDelete` form the CRUD surface; handle
`errSecItemNotFound` and `errSecDuplicateItem` explicitly.

SwiftData and Core Data are persistence frameworks, not a substitute for a
migration plan. Version the model, test an upgrade from the shipped store, and
keep large binary data outside the database when the store is synced.

## Networking

`URLSession` is the platform HTTP client. Prefer the async API and validate both
the response status and the decoded payload:

Call `URLSession.shared.data(from:)`, check the `HTTPURLResponse` status, and
decode with `JSONDecoder`. Use `URLSessionConfiguration.background` for large transfers that should survive
suspension, with a delegate for completion. Do not disable ATS or certificate
validation for a development server. Certificate pinning is possible but creates
a rotation failure mode; if used, pin a backup key and ship a rotation plan.

## Background execution

iOS does not allow arbitrary background daemons. Supported mechanisms include
background URL sessions, background push, `BGTaskScheduler` for deferrable
maintenance, audio/location/Bluetooth modes with a genuine user-visible purpose,
and VoIP push only through the supported push APIs. The system decides when
deferrable work runs; it is not a cron replacement.

Request a task identifier in `Info.plist`, register it before launch completes,
and reschedule after each run. A background task that overruns its budget is
terminated. Test on a device with the app backgrounded; the simulator does not
reproduce the scheduler's real behaviour.

## Testing and debugging

| Level | Framework | Notes |
| --- | --- | --- |
| Unit and integration | XCTest | Fast, runs in simulator or on macOS |
| UI | XCUITest | Drives the app through accessibility identifiers |
| Performance | XCTest metrics, Instruments | Measure on a representative device |
| Snapshot | Third-party or custom | Pin rendering configuration |

```bash
xcodebuild test -project MyApp.xcodeproj -scheme MyApp \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

Use `@testable import MyApp` for internal test access; do not weaken production
access control. UI tests need stable accessibility identifiers, not localized
labels.

Instruments (Time Profiler, Allocations, Leaks, Energy Log) is the native
profiler. `os_log` and the Console app replace print debugging for device logs;
`xcrun simctl spawn booted log stream` can stream simulator logs.

## Signing, provisioning and distribution

Signing requires an Apple Developer team, a certificate, an App ID, a
provisioning profile and matching entitlements. Xcode's automatic signing manages
the common path; a CI system needs the certificate and profile installed in a
temporary keychain, or a cloud signing service.

```bash
security find-identity -v -p codesigning
codesign --verify --deep --strict --verbose=2 MyApp.app
```

For macOS direct distribution, sign with a Developer ID identity, enable the
hardened runtime, notarize, and staple the ticket:

Submit with `xcrun notarytool submit MyApp.zip --keychain-profile "$PROFILE"
--wait`, then `xcrun stapler staple MyApp.app` and verify with `spctl --assess`.
TestFlight is the beta channel for App Store Connect builds. Internal testers can
install quickly; external testers require Beta App Review. App Store submission
adds privacy answers, export-compliance encryption questions, screenshots,
age rating and review guidelines. A build that installs through Xcode is not
evidence that the archive, export and upload path works.

## Objective-C interoperability

Swift and Objective-C share a runtime. Expose Swift to Objective-C with `@objc`
and `NSObject` subclasses; import Objective-C headers through a bridging header
in an app target or an umbrella header in a framework. Selectors, nullability
annotations and lightweight generics affect the Swift API surface.

```swift
@objc final class LegacyBridge: NSObject {
    @objc func refresh() { /* called from Objective-C */ }
}
```

Do not expose Swift structs, generic types or non-`@objc` enums directly. Wrap
them in an Objective-C-compatible class or a C function boundary. For C and C++
libraries, use a module map or a bridging header; for Rust, generate a C ABI or
Swift bindings with UniFFI rather than trying to call Rust symbols directly.

## Cross-platform alternatives

| Option | UI | Shared code | Fit | Cost |
| --- | --- | --- | --- | --- |
| Native SwiftUI/UIKit | Native Apple | Swift | Best platform fidelity and API access | Separate Android implementation |
| Flutter | Custom-rendered | Dart | Consistent UI across mobile/desktop | Dart ecosystem, platform channels |
| React Native | Native components | JS/TS | Web-team skills | Native module and toolchain complexity |
| .NET MAUI | Native controls | C#/XAML | Existing .NET team | Smaller Apple ecosystem |
| Kotlin Multiplatform | Native or Compose MP | Kotlin | Shared domain/data, native UI | Swift/Apple tooling still required |

Cross-platform tools still require a Mac for iOS builds and signing. They do not
remove App Store review, privacy manifests, background limits or platform API
differences.

## Platform limitations

- Building, signing and submitting iOS apps requires macOS and Xcode; a Linux
  host can edit Swift source but cannot produce a signed iOS app.
- iOS distribution is controlled by Apple; broad sideloading is not general.
- Background execution is opportunistic, not guaranteed.
- macOS notarization is separate from iOS App Store review; both need signing.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| App installs in simulator, fails on device | Missing certificate/profile, entitlement mismatch, wrong architecture | Check signing settings and device logs |
| App crashes at launch after adding a capability | Entitlement not in profile or App ID | Regenerate profile; verify entitlements |
| Background task never runs | Identifier not registered, no permitted mode, or budget exhausted | Register early, test on device, reschedule |
| Notarization rejected | Unsigned nested code, hardened runtime disabled, missing timestamp | Sign inside-out, enable runtime, resubmit |

## Verification

A change is verified when the app builds for a real device destination, unit and
UI tests pass, the affected flow runs on a device or simulator, and the signed
archive installs through the intended distribution path. Signing and background
behaviour must be checked on a device; the simulator cannot prove either.

This page was authored and link-checked on a Linux host with no macOS, Xcode,
simulator or Apple developer account. No Apple build, signing, notarization or
App Store result is claimed. The commands are a procedure to run on macOS, not
evidence that they were executed here.

## Sources

- Apple Developer Documentation, *SwiftUI*:
  <https://developer.apple.com/documentation/swiftui>
- Apple Developer Documentation, *UIKit*:
  <https://developer.apple.com/documentation/uikit>
- Apple Developer Documentation, *Keychain Services*:
  <https://developer.apple.com/documentation/security/keychain-services>
- Apple Developer Documentation, *Distributing your app for beta testing and releases*:
  <https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases>
- Apple Developer Documentation, *XCTest*:
  <https://developer.apple.com/documentation/xctest>

## Related

- `references/application-types/mobile/mobile.md` for the cross-platform mobile comparison.
- `references/languages/families/swift-objective-c.md` for Swift and Objective-C language details.
- `references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md` for macOS bundle and sandbox behaviour.
