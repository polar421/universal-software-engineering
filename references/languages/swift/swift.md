---
title: "Swift: ownership, concurrency and Apple platform delivery"
topic: "languages/swift/swift"
scope: "Swift ARC and optionals, structured concurrency, SwiftPM, Apple packaging and C interop"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.swift.org/documentation/
  - https://www.swift.org/documentation/concurrency/
  - https://www.swift.org/documentation/package-manager/
  - https://developer.apple.com/documentation/swift
  - https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
related:
  - references/languages/families/swift-objective-c.md
  - references/application-types/mobile/apple.md
  - references/platforms/macos/macos-compatibility.md
---

# Swift

Swift is Apple's primary application language and an open-source language with Linux, Windows and embedded toolchains.
It combines value types, protocol-based polymorphism, automatic reference counting and structured concurrency. Those
features are pleasant in small programs and decisive in large ones: ARC creates deterministic lifetimes but also retain
cycles; structured concurrency makes cancellation visible but does not make shared mutable state safe; protocol
extensions enable reuse but can make dispatch surprising. This page covers those boundaries and the path from a package
to a signed app. Apple UI framework basics and Objective-C history are in
`references/languages/families/swift-objective-c.md`.

## When to use this page

- Diagnosing a leak, a retain cycle or an object that outlives its owner.
- Moving callback-based code to `async`/`await`, task groups or actors.
- Deciding whether a module belongs in a Swift package, an Xcode target, or a
  binary framework.
- Calling a C library from Swift, or exposing Swift to Objective-C.
- Packaging and notarising a macOS app outside the App Store.
- For SwiftUI/UIKit screen structure and App Store submission, read
  `references/application-types/mobile/apple.md`.

## The model

Swift has two broad categories of type. **Value types** (`struct`, `enum`, tuples) are copied on assignment; **reference
types** (`class`, closures that capture references) share identity and are reference-counted. A struct that contains a
class reference is not deeply value-semantic: copying the struct copies the reference, not the object.

ARC inserts retain and release operations at compile time. It is deterministic, not a tracing collector: an object is
deallocated when its last strong reference goes away. That is an advantage for resource lifetimes and a hazard for
cycles. A closure stored on an object that captures that object strongly creates a cycle unless the capture is `weak` or
`unowned`.

Optionals are an enum with `.some` and `.none`. The compiler requires an explicit unwrap, but imported C and Objective-C
APIs may be unannotated, so nullability can still escape. Treat every imported pointer and object as potentially null
until the header says otherwise.

Structured concurrency is built on tasks. A task has a parent, a priority and a cancellation state. `async let` creates
child tasks that are awaited before the scope exits; a task group creates a dynamic number of children and cancels the
group if a child throws. An `actor` serialises access to its isolated state, but only at suspension boundaries: an actor
method that awaits can interleave with another call. `Sendable` marks values that may cross isolation domains.

## Working knowledge

### Package layout

A Swift package uses `Package.swift`, `Sources/<Target>/` and `Tests/<Target>Tests/`. An Xcode app target can depend on
a local package; avoid a second copy of the same source.

```bash
swift package init --type library
swift build
swift test
swift package resolve
```

Use the generated tools version and commit `Package.resolved` for applications. A manifest requiring a newer toolchain
fails explicitly on an older one.

### ARC and ownership

```swift
final class Session {
    let id: String
    var onClose: (() -> Void)?

    init(id: String) { self.id = id }

    func configure() {
        onClose = { [weak self] in
            guard let self else { return }
            print("closed \(self.id)")
        }
    }
}
```

The capture list is the fix: without `[weak self]`, the closure stored by `Session` retains `Session`, and `Session`
retains the closure. The cycle keeps both alive.

- Use `weak` when the referenced object may disappear and the reference is
  optional.
- Use `unowned` only when the referenced object is guaranteed to outlive the
  reference; a wrong `unowned` crashes.
- Use a capture list to make ownership explicit, not as a blanket fix.
- Closures passed to long-lived APIs (notifications, timers, delegates) are
  common cycle sites.
- `deinit` is not guaranteed to run at process termination; do not rely on it
  for durable cleanup.

### Optionals and errors

Optionals are `.some` or `.none`; `guard let` keeps the success path flat. Do not use `try?` when the failure matters,
and do not use `try!` outside a test or a proven invariant. A `Result` is for a failure that must be stored or passed
across an API that cannot throw. Imported C and Objective-C APIs may be unannotated, so validate their pointers before
use.

### Structured concurrency

```swift
func loadDashboard(id: String) async throws -> Dashboard {
    async let profile = api.profile(id)
    async let orders = api.orders(id)
    return try await Dashboard(profile: profile, orders: orders)
}
```

`async let` starts both children and awaits them when the values are used. If one throws, the scope cancels the other
and waits for it to finish. A task group is for a dynamic number of children:

```swift
func loadAll(_ ids: [String]) async throws -> [Profile] {
    try await withThrowingTaskGroup(of: Profile.self) { group in
        for id in ids { group.addTask { try await api.profile(id) } }
        var result: [Profile] = []
        for try await profile in group { result.append(profile) }
        return result
    }
}
```

Rules:

- Do not use `Task.detached` to escape structure unless you can explain the
  lifetime and cancellation policy.
- `Task {}` inherits priority and task-local values but does not make the caller
  wait. Store the handle if the work must be cancelled.
- Cancellation is cooperative. Check `Task.isCancelled` or call
  `try Task.checkCancellation()` in long loops.
- Actor isolation protects one actor's state. It does not protect a global
  singleton, a file, a database or a C pointer.
- `@MainActor` is for UI state, not for all application state.
- Do not send a non-`Sendable` reference across isolation domains. If the
  compiler permits it under a compatibility mode, fix the type rather than
  disabling the diagnostic.

### C and Objective-C interop

Create a module map or system-library target so Swift can import the headers; Xcode can use a bridging header. Keep the
imported surface small and know who owns each pointer. Swift's ARC does not manage C memory.


For callbacks use a `@convention(c)` function and a `void *` context; do not capture Swift state directly in a C callback.
For Objective-C, annotate nullability (`nullable`, `nonnull`) and use `NS_SWIFT_NAME`; do not expose a class as `@objc`
without a runtime dispatch or framework boundary reason.

### SwiftPM, Xcode and packaging

SwiftPM is the default for libraries and command-line tools. Xcode projects are still common for app targets, asset
catalogs, entitlements and UI. Avoid two competing sources of truth: let the app target depend on a local package, and
keep the package's tests independent of the app.

```bash
swift build -c release
swift test
xcodebuild -scheme Acme -configuration Release -destination 'platform=macOS' build
xcodebuild -showBuildSettings | grep -E 'PRODUCT_BUNDLE_IDENTIFIER|CODE_SIGN|DEVELOPMENT_TEAM'
```

A macOS app distributed outside the App Store must be signed with a Developer ID certificate, use the hardened runtime,
and be notarised. Notarisation checks the submitted archive and produces a ticket; stapling attaches it to the app for
offline verification. A successful local build is not evidence that Gatekeeper accepts the distributed app. Test on a
clean machine.

For iOS, the archive, provisioning profile, entitlements and App Store Connect upload are separate from the Swift
package build. A simulator build does not prove device signing, entitlements or store review behaviour.

## Testing and debugging

- Use the project's existing framework (Swift Testing or XCTest); do not mix both without a reason.
- Test value semantics and ownership: mutate a copy; release a weak reference and assert it becomes nil.
- Test cancellation and timeouts with a suspending task, and assert cleanup ran.
- `swift test --parallel` is safe only when tests do not share global state.
- UI tests prove rendering and permissions; unit tests do not.

```bash
swift test --filter OrderTests
xcodebuild test -scheme Acme -destination 'platform=iOS Simulator,name=<device>'
```

## Security

- Store secrets in the Keychain, not in `UserDefaults`, source files or logs.
- Validate every value that crosses a C boundary; imported pointers can be null
  or point to memory with a different lifetime.
- Do not disable App Transport Security or certificate validation to make a
  development build work. Fix the trust chain or use a debug-only exception.
- Treat deep links, pasteboard data, files and XPC messages as untrusted input.
- Use the platform's crypto APIs; do not implement a custom protocol in Swift.
- For macOS, enable the hardened runtime and the minimum entitlements. An
  entitlement is a capability, not a convenience flag.
- Do not ship a debug build with a debugging port or verbose logging enabled.

## Performance

Swift performance is dominated by allocation, reference counting, generic specialisation and actor hops. Use value types
for small models, avoid unnecessary copying of large arrays, and measure with a release build. A `Array` copy is not
always a deep copy (copy-on-write), but mutating a shared array can trigger a full copy. Protocol existentials (`any P`)
can allocate and dispatch dynamically; generics or `some P` may specialise better. Actor calls cross isolation and can
suspend; do not put a hot loop behind an actor if the work does not need isolation.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Memory grows after a screen closes | Closure, delegate or timer retains the owner | Add a capture list; clear the stored closure; use `weak` |
| `unowned` reference crashes | Object died before the reference was used | Use `weak` and handle absence, or fix the lifetime |
| Task never finishes | Child awaits an operation that ignores cancellation | Add cancellation checks and a timeout; inspect the task tree |
| Data race warning under strict concurrency | Non-`Sendable` reference crosses an isolation boundary | Make the type value-semantic, isolate it, or redesign the boundary |
| App rejected by Gatekeeper | Missing signature, hardened runtime or notarisation ticket | Sign with Developer ID, notarise, staple, test on a clean Mac |
| C callback crashes | Swift object captured or freed incorrectly | Use a C context pointer with an explicit lifetime |
| Package resolves differently in CI | `Package.resolved` missing or registry state changed | Commit the resolved file; pin versions deliberately |

## Verification

This page is documentation-only. No Swift code was compiled, run or signed for this batch. To verify a real project, run
`swift build -c release` and `swift test` for the package, then archive the app with `xcodebuild`, inspect the signature
and entitlements, and install the signed artifact on a clean target machine. For notarisation, submit the actual archive
and verify the stapled ticket with `codesign`/`spctl` on a machine that did not build it. A Linux Swift build is not
evidence that an Apple app runs or signs.

## Sources

- Swift documentation: <https://www.swift.org/documentation/>
- Swift concurrency: <https://www.swift.org/documentation/concurrency/>
- Swift Package Manager: <https://www.swift.org/documentation/package-manager/>
- Apple Swift documentation: <https://developer.apple.com/documentation/swift>
- Apple notarisation documentation: <https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution>

## Related

- `references/languages/families/swift-objective-c.md` — SwiftUI/UIKit/AppKit
  basics, Objective-C history and the shared Apple toolchain.
- `references/application-types/mobile/apple.md` — iOS app structure, signing,
  TestFlight and App Store delivery.
- `references/platforms/macos/macos-compatibility.md` — Mach-O, bundles,
  hardened runtime and macOS compatibility engineering.
