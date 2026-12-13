---
title: "Mobile application development: Android, iOS and cross-platform"
topic: "application-types/mobile/mobile"
scope: "How to build, test, sign and ship mobile apps natively and with cross-platform toolkits"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://developer.android.com/docs
  - https://developer.apple.com/documentation/
  - https://docs.flutter.dev/
  - https://reactnative.dev/docs/getting-started
  - https://learn.microsoft.com/dotnet/maui/
related:
  - references/languages/families/java-kotlin.md
  - references/languages/families/swift-objective-c.md
  - references/engineering/design/ui-ux.md
  - references/engineering/testing/testing.md
---

# Mobile application development

Mobile is not a smaller desktop. The OS owns the process lifecycle, the network
is unreliable, the user's attention is measured in seconds, and the store is a
gatekeeper with review rules and signing requirements. Most failures come from
fighting those facts rather than designing around them.

## When to use this page

- Starting an Android, iOS or cross-platform mobile app.
- Choosing between native, Flutter, React Native, MAUI, KMP or a PWA.
- Adding permissions, background work, push, deep links or offline storage.
- Preparing a build for TestFlight, Play internal testing or store review.
- Debugging lifecycle, crash or performance problems on a device.

Language details: `languages/java-kotlin.md` and
`languages/swift-objective-c.md`. Visual design: `design/ui-ux.md`.

## Contents

1. Platform models
2. Choosing a stack
3. Android native
4. iOS native
5. Flutter
6. React Native
7. .NET MAUI and Kotlin Multiplatform
8. Capacitor and mobile web
9. Lifecycle and background execution
10. Permissions and privacy
11. Data, sync and offline
12. Push, deep links and notifications
13. Build, sign and release
14. Failure modes
15. Verification

## 1. Platform models

| Concern | Android | iOS |
| --- | --- | --- |
| Language | Kotlin (Java legacy) | Swift (Objective-C legacy) |
| UI | Jetpack Compose, Views/XML | SwiftUI, UIKit |
| Process lifecycle | OS can kill processes; components recreate | App states; jetsam kills under memory pressure |
| Background | WorkManager, foreground services, strict limits | BGTaskScheduler, limited execution windows |
| Storage | Files, Room/SQLite, DataStore | Files, SwiftData/Core Data, SQLite |
| Distribution | Google Play, sideloading, enterprise | App Store, TestFlight, enterprise |
| Signing | Keystore, upload key, Play App Signing | Certificates, provisioning profiles, notarisation-adjacent review |
| Permissions | Runtime permissions, manifest declarations | Info.plist usage strings, runtime prompts |

Both platforms punish apps that assume they stay alive. Persist state
continuously, treat startup as a reconstruction, and never rely on a background
timer for correctness.

## 2. Choosing a stack

| Stack | UI fidelity | Code sharing | Best for | Costs |
| --- | --- | --- | --- | --- |
| Native Android + iOS | Highest | None | Platform-specific features, large teams | Two codebases, two skill sets |
| Kotlin Multiplatform | Native UI, shared logic | Business logic | Sharing domain/data, native UI per platform | Tooling maturity, iOS integration |
| Flutter | High, custom-rendered | UI + logic | One UI across mobile/desktop/web | Non-native widgets, platform feel, plugin gaps |
| React Native | Native components | UI + logic | JS/TS teams, fast iteration | Native module work, upgrade churn |
| .NET MAUI | Native controls | UI + logic | .NET shops, enterprise LOB | Smaller ecosystem, platform quirks |
| Capacitor / PWA | Web UI | Web code | Content apps, internal tools | Performance ceiling, limited native feel |
| Unity/Godot | Custom | Game runtime | Games | Not for conventional apps |

Choose native when the product depends on platform APIs, performance or
platform-perfect interaction. Choose cross-platform when the UI is conventional
and the team's leverage matters more than the last 10% of platform fidelity.

## 3. Android native

Project shape (Gradle, Kotlin DSL):

```text
app/
├── src/main/
│   ├── AndroidManifest.xml
│   ├── kotlin/com/example/app/
│   │   ├── MainActivity.kt
│   │   ├── ui/            Compose screens and theme
│   │   ├── data/          repositories, Room, network
│   │   └── domain/        use cases/models
│   └── res/               strings, drawables, themes
├── src/test/              JVM unit tests
├── src/androidTest/       instrumented tests
└── build.gradle.kts
```

```kotlin
@Composable
fun Greeting(name: String, modifier: Modifier = Modifier) {
    Text(text = "Hello, $name", modifier = modifier)
}
```

Practices:

- Use `minSdk`/`targetSdk` deliberately; test on the oldest supported API and
  the current one.
- Compose state: hoist state, use `rememberSaveable` for configuration changes,
  collect flows with `collectAsStateWithLifecycle`.
- Room for structured data; DataStore for preferences; avoid `SharedPreferences`
  for anything concurrent.
- WorkManager for deferrable background work; foreground service only with a
  visible notification and a legitimate use.
- Strict mode in debug to catch disk/network on the main thread.
- Baseline profiles and startup tracing for performance.
- Signing: generate an upload keystore, store it outside the repo, enable Play
  App Signing, and never commit `keystore.properties`.

Emulator and device:

```bash
adb devices
adb install -r app-debug.apk
adb logcat --pid=$(adb shell pidof -s com.example.app)
adb shell am start -n com.example.app/.MainActivity
```

## 4. iOS native

```text
MyApp/
├── MyApp.xcodeproj
├── MyApp/
│   ├── MyAppApp.swift
│   ├── ContentView.swift
│   ├── Models/
│   ├── Services/
│   └── Assets.xcassets
└── MyAppTests/
```

- SwiftUI for new UI; UIKit when you need precise control or an existing
  integration. Interop is normal, not failure.
- Use `@State`, `@Binding`, `@Observable`/`@StateObject` deliberately; avoid
  putting navigation and business logic in views.
- Info.plist usage descriptions are mandatory for camera, location, contacts,
  tracking and other protected resources. Missing or vague strings cause review
  rejection.
- Background work is opportunistic; do not promise exact execution times.
- Keychain for secrets, not `UserDefaults`.
- Test on a physical device for camera, Bluetooth, performance and memory
  behaviour.

Build and sign from the command line:

```bash
xcodebuild -scheme MyApp -configuration Release -destination 'generic/platform=iOS' archive
xcodebuild -exportArchive -archivePath MyApp.xcarchive -exportPath build \
  -exportOptionsPlist ExportOptions.plist
```

Provisioning is the usual failure: bundle id, team, certificate, profile and
entitlements must agree. `xcodebuild -showBuildSettings` and the Xcode account
settings are faster to inspect than guessing.

## 5. Flutter

```text
lib/
├── main.dart
├── app.dart
├── features/
│   ├── home/home_page.dart
│   └── settings/settings_page.dart
├── core/            theme, router, api client
└── models/
test/
integration_test/
pubspec.yaml
```

- Widgets are immutable descriptions; state lives in `State`, `ChangeNotifier`,
  Riverpod/Bloc or another chosen approach. Pick one and be consistent.
- Platform channels for native APIs that have no package; keep the channel
  surface small and typed.
- Check plugin support for each target (Android, iOS, Linux, Windows, macOS,
  web); "Flutter supports it" does not mean every plugin does.
- Build modes: debug (JIT), profile (JIT with tracing), release (AOT). Benchmark
  in profile/release, never debug.
- **Dart specifics that affect design.** Dart 3 has sound null safety, records,
  patterns and sealed classes; use them instead of stringly-typed maps. `Future`
  and `Stream` are the async primitives, and `await` inside a widget build method
  is a bug, not a shortcut. CPU-heavy work belongs in an `Isolate`: isolates do
  not share memory and communicate by messages, so passing a large object copies
  it. `dart analyze`, `dart format` and `dart test` work on pure-Dart packages;
  Flutter tests run with `flutter test`. Keep platform-specific code behind a
  typed interface so the UI layer stays testable on the host.
- Fonts, images and assets declared in `pubspec.yaml`; watch app size.
- Semantics widgets for accessibility; test with TalkBack and VoiceOver.

```bash
flutter pub get
flutter test
flutter run -d linux
flutter build apk --release
flutter build appbundle --release
```

## 6. React Native

- Metro bundles JS; native code lives in `android/` and `ios/`.
- Prefer libraries with a New Architecture-compatible implementation; check
  maintenance before adopting.
- Navigation: React Navigation or the framework's router; deep linking must be
  configured in native manifests as well as JS.
- Native modules require Android (Kotlin/Java) and iOS (Swift/Obj-C) work; budget
  for it.
- Hermes is the default engine; measure startup and bundle size.
- Upgrades are periodic and non-trivial; pin versions and test on device.

```bash
npx react-native run-android
npx react-native run-ios
npx react-native start --reset-cache
```

## 7. .NET MAUI and Kotlin Multiplatform

**.NET MAUI**: single C#/XAML project with platform folders (`Platforms/Android`,
`Platforms/iOS`, `Platforms/Windows`, `Platforms/MacCatalyst`). Good for
enterprise LOB apps in .NET shops. Expect to write platform handlers for
controls that do not map cleanly; verify each target separately.

**Kotlin Multiplatform**: share domain, data and networking in Kotlin, keep
native UI (Compose on Android, SwiftUI on iOS). KMP is a strong middle ground
when UI must feel native but business logic is duplicated today. The iOS
integration uses a generated framework; build and debugging are more complex
than a single-platform project.

## 8. Capacitor and mobile web

Capacitor wraps a web app in a native shell and exposes plugins for camera,
filesystem, push and biometrics. It is a good fit for content apps, internal
tools and teams with web skills.

Limits: web rendering performance, scroll/gesture feel, memory ceilings, and
plugin coverage. A PWA avoids the store but cannot use many native APIs and has
weaker install/retention behaviour on iOS. Do not promise native performance
from a web view.

## 9. Lifecycle and background execution

- Persist user input as it changes; do not wait for a lifecycle callback that
  may never arrive.
- Rebuild state from storage on launch; pass minimal data through saved state.
- Android: `ViewModel` survives configuration changes, not process death;
  `SavedStateHandle` covers the latter.
- iOS: use scene lifecycle; background tasks get limited time and can be
  terminated.
- Long-running uploads/downloads need resumable protocols and OS-level
  background transfer APIs.
- Test low-memory conditions and process death with developer options.

## 10. Permissions and privacy

- Request permission at the moment of use, with a rationale, not at launch.
- Handle denial and "don't ask again" with a path that still works.
- Declare only what you use: Android manifest permissions, iOS usage strings,
  and store privacy declarations.
- Location: prefer coarse/foreground; background location requires strong
  justification and store review scrutiny.
- Notifications require opt-in on iOS and Android 13+.
- Do not fingerprint devices or collect identifiers without disclosure and a
  lawful basis. Store privacy policy and data-deletion paths are requirements.

## 11. Data, sync and offline

- Local database: Room (Android), SwiftData/Core Data (iOS), SQLite/Drift
  (Flutter), WatermelonDB/Realm (React Native). Choose based on query needs.
- Design for offline: queue mutations, show pending state, reconcile on
  reconnect, and resolve conflicts explicitly (last-write-wins is a decision,
  not a default).
- Never store tokens in plain files; use Keystore/Keychain.
- Migrations must run on existing installs; test upgrade from the previous
  released schema, not only a fresh install.
- Sync must be idempotent; mobile networks retry.

## 12. Push, deep links and notifications

- Push requires APNs (iOS) and FCM (Android), plus server-side credentials.
  Tokens expire; refresh and prune.
- Deep links: Android intent filters / app links, iOS universal links. Verify
  with `adb shell am start -a android.intent.action.VIEW -d <url>` and on a
  device for iOS.
- Handle cold start, background and foreground cases for every link.
- Notification permission is not guaranteed; critical flows need an in-app
  fallback.
- Do not put secrets or sensitive content in notification payloads.

## 13. Build, sign and release

Android:

```bash
./gradlew assembleRelease
./gradlew bundleRelease
jarsigner -verify -verbose -certs app-release.apk
```

- Keep the upload keystore and passwords out of version control.
- Increment `versionCode` for every upload; `versionName` is user-visible.
- Test the release build (minification/R8) — reflection and serialization often
  break only there.
- Use Play internal testing before production; staged rollout with a halt plan.

iOS:

- Set version and build number; archive; validate; upload to App Store Connect.
- Test with TestFlight on real devices.
- Review guidelines: account deletion, privacy manifest, tracking permission,
  in-app purchase rules, and guideline 4.2 (minimum functionality).
- Keep a rollback plan: you can remove a build from sale, but you cannot
  downgrade users.

## 14. Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Works in debug, crashes in release | R8/ProGuard stripping, AOT differences | Test release builds; add keep rules; symbolicate |
| State lost on rotation/return | State held only in memory | ViewModel/SavedState/State restoration + persistence |
| Background job never runs | OS throttling, missing capability | Use the platform scheduler; test on device, not simulator alone |
| Push arrives but no navigation | Link handled only in foreground | Handle cold start and background cases |
| Permission prompt never appears | Already denied or missing declaration | Check settings state and manifest/Info.plist |
| iOS review rejection | Missing usage strings, account deletion, privacy manifest | Read the cited guideline and fix the specific issue |
| App size grows each release | Unused assets, duplicate native libs, debug symbols | Analyse the artifact, strip symbols, remove assets |
| Emulator fine, device slow | Thermal throttling, memory pressure, GPU differences | Profile on mid-tier hardware |

## 15. Verification

- Install the release artifact on a physical device, not only a simulator.
- Kill and relaunch; confirm state restoration and session continuity.
- Toggle airplane mode during a mutation; confirm offline behaviour and retry.
- Deny every permission; confirm the app remains usable.
- Check startup time, memory and frame timing in the platform profiler.
- Run accessibility checks (TalkBack/VoiceOver, large text, contrast).
- Verify deep links from a cold start.
- Test upgrade from the previous store version with real data.
- Confirm logs contain no tokens or personal data.

## Sources

- Android Developers, https://developer.android.com/docs
- Apple Developer Documentation, https://developer.apple.com/documentation/
- Flutter documentation, https://docs.flutter.dev/
- React Native documentation, https://reactnative.dev/docs/getting-started
- .NET MAUI documentation, https://learn.microsoft.com/dotnet/maui/

## Related

- `references/languages/families/java-kotlin.md` for Kotlin, Compose and Gradle.
- `references/languages/families/swift-objective-c.md` for Swift and Apple tooling.
- `references/engineering/design/ui-ux.md` for platform design conventions.
- `references/engineering/testing/testing.md` for device and UI test strategy.
