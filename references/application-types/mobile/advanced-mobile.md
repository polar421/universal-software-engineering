---
title: "Advanced mobile engineering: architecture, offline data and native boundaries"
topic: "application-types/mobile/advanced-mobile"
scope: "How to architect Android and iOS applications around platform lifecycle, offline sync, native modules and store release constraints"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://developer.android.com/topic/architecture
  - https://developer.android.com/topic/libraries/architecture/workmanager
  - https://developer.apple.com/documentation/backgroundtasks
  - https://developer.android.com/privacy-and-security/keystore
  - https://developer.apple.com/documentation/security/keychain-services
  - https://kotlinlang.org/docs/multiplatform.html
  - https://docs.flutter.dev/platform-integration/platform-channels
  - https://reactnative.dev/docs/getting-started
related:
  - references/languages/families/advanced-multi-language.md
  - references/application-types/desktop/advanced-desktop.md
  - references/application-types/mobile/mobile.md
  - references/engineering/security/quality-security.md
---

# Advanced mobile engineering

A mobile app is a guest process on a device that can suspend it, kill it,
throttle its network, deny a permission or reject its release. The architecture
that survives is the one that treats those as normal operating conditions rather
than error paths.

**Coverage level 3 (advanced engineering).** This page covers application
architecture and production behaviour. It does **not** replace
`references/application-types/mobile/mobile.md` for setting up a project or choosing a stack, and
no mobile code in this page was executed on the build host: there is no Android
SDK, Xcode, emulator or device installed here (2026-12-05). Treat commands as
procedures to run on a machine that has the toolchain.

## When to use this page

- Designing a new Android, iOS or cross-platform app with more than one screen
  and real data.
- Adding offline support, background sync, push or a native module.
- Deciding what belongs in shared code and what must stay platform-specific.
- Investigating process-death bugs, sync duplicates, jank, battery drain or a
  native crash that only appears in release builds.
- Preparing a release with signing, staged rollout and crash symbolication.

Read `references/application-types/mobile/mobile.md` first for toolchain setup and the stack
comparison. Read `references/languages/families/advanced-multi-language.md` when the app embeds a
Rust, C++ or C# core.

## Contents

1. Platform constraints that shape the architecture
2. Layers and dependency direction
3. UI architecture and state
4. Navigation and deep links
5. Lifecycle and process death
6. Background execution
7. Notifications and push
8. Offline-first data and sync
9. Networking on unreliable devices
10. Permissions and privacy
11. Secure storage and session handling
12. Native modules and language boundaries
13. Cross-platform architecture consequences
14. Reference architecture: Android with shared KMP domain
15. Reference architecture: Flutter with a native service layer
16. Reference architecture: iOS with a shared Rust core
17. Performance and battery
18. Testing
19. Release engineering
20. Failure modes
21. Verification
22. Sources
23. Related

## 1. Platform constraints that shape the architecture

| Constraint | Android | iOS | Architectural consequence |
| --- | --- | --- | --- |
| Process lifetime | OS may kill any backgrounded process | OS terminates apps under memory pressure | Persist state continuously; startup reconstructs |
| UI recreation | Activity/Compose tree recreated on configuration change | Scene and view hierarchy can be recreated | State belongs in a surviving holder, not the view |
| Background execution | WorkManager quotas, Doze, foreground-service rules | System-scheduled tasks with limited runtime | Never make background timing a correctness requirement |
| Network | Metered, captive portals, IPv6-only, flaky handover | Similar, plus aggressive connection reuse | Timeouts, retries with idempotency, offline cache |
| Storage | Scoped storage, app sandbox | App container, data protection classes | Store under app-owned directories; handle backup/restore |
| Permissions | Runtime permissions, revocable | Runtime prompts, Settings revocation | Every permission needs a denied path |
| Distribution | Play policy, target API requirements, signing | App Review, privacy declarations, signing | Release work is part of the feature |
| Updates | User- or store-driven, staged rollout | Store-driven, phased release | Server-side compatibility and forced-update policy |

The important inversion: on a server you control the process; on mobile the OS
controls it. Design for reconstruction, not continuity.

## 2. Layers and dependency direction

```text
UI (Compose / SwiftUI / Flutter widgets)
  │  events down, state up
Presentation (view models, reducers, navigation state)
  │
Domain (models, use cases, validation, policy)
  │
Data (repositories, local database, network client, sync engine)
  │
Platform services (Keystore/Keychain, WorkManager/BGTaskScheduler,
                   notifications, files, sensors, permissions)
```

Rules that prevent the usual tangle:

- The domain layer must not import the UI framework or the HTTP client.
- Repositories expose domain types, not database rows or JSON payloads.
- Platform services sit behind an interface owned by the domain/data layer;
  each platform supplies an implementation.
- Dependency injection is explicit at the app boundary. Service locators are
  acceptable only if they are replaceable in tests.
- One source of truth per entity: the local database. The network updates it;
  the UI observes it. Do not let the UI read the network directly and the
  database separately.

## 3. UI architecture and state

Use unidirectional data flow: the UI renders immutable state and sends events;
a holder reduces events into new state and performs effects.

| Concern | Android/Compose | iOS/SwiftUI |
| --- | --- | --- |
| Local view state | `remember` / `rememberSaveable` | `@State` |
| Shared observable model | `ViewModel` + `StateFlow` | `@Observable` model or `ObservableObject` |
| Lifecycle-aware collection | `collectAsStateWithLifecycle` | `.task`, `onChange`, scene phase |
| One-off effects | `LaunchedEffect`, channel/SharedFlow | `.task`, explicit async actions |
| Persisted form state | `SavedStateHandle` | Scene storage / explicit persistence |

Rules:

- State must be renderable, not a bag of booleans. `Loading`, `Content`,
  `Empty`, `Error` as a sealed hierarchy removes impossible combinations.
- Do not launch work directly from a composable or a view body. A recomposition
  or view update must not trigger a network call.
- Model errors as data. Snackbars and alerts are presentations of state, not the
  error handling mechanism.
- Keep effects idempotent: a retry after process death must not double-charge,
  double-post or duplicate a draft.

```kotlin
sealed interface InboxState {
    data object Loading : InboxState
    data class Ready(val items: List<Message>, val stale: Boolean) : InboxState
    data class Failed(val message: String, val retryable: Boolean) : InboxState
}
```

```swift
@Observable
final class InboxModel {
    enum State { case loading, ready([Message], stale: Bool), failed(String) }
    private(set) var state: State = .loading

    func load() async {
        state = .loading
        do { state = .ready(try await service.messages(), stale: false) }
        catch { state = .failed(error.localizedDescription) }
    }
}
```

Both snippets are illustrative and were not compiled here.

## 4. Navigation and deep links

- Keep navigation state in one place. Compose `NavHost` and SwiftUI
  `NavigationStack` both support a route value stack; use it instead of
  imperative screen swapping.
- A deep link must synthesize a complete back stack. Opening
  `app://orders/42` from a cold start should let the user press Back to a
  sensible parent, not exit the app.
- Validate every deep-link parameter. Treat it as untrusted input: it can be
  triggered by another app, a browser or a notification payload.
- Restore navigation after process death from a saved route, not from a
  transient in-memory stack.
- Do not put secrets or large objects in route strings. Pass identifiers and
  reload.

## 5. Lifecycle and process death

Android's `ViewModel` survives configuration changes but not process death.
iOS has no equivalent guarantee at all. Persist the minimum state needed to
reconstruct the screen, and make reconstruction cheap.

| Event | What survives | What to do |
| --- | --- | --- |
| Rotation / resize | View model, database | No special handling; avoid re-fetching |
| Background then return | Process may survive or be killed | Re-read from database; refresh if stale |
| Process death | Saved instance state / scene storage only | Restore route and form draft, reload data |
| OS update / reboot | Persistent storage | Run migrations; never assume a warm cache |

Android `SavedStateHandle` and `onSaveInstanceState` are for small values.
Large bitmaps or lists belong in the database or a file; a large bundle causes
`TransactionTooLargeException`.

Test process death deliberately: enable "Don't keep activities" in developer
options, or kill the process with `adb shell am kill <package>` while the app is
backgrounded, then restore it.

## 6. Background execution

| Need | Android | iOS |
| --- | --- | --- |
| Deferrable sync | WorkManager with constraints and backoff | `BGAppRefreshTask` |
| Long processing while backgrounded | WorkManager / foreground service with notification | `BGProcessingTask`, system-scheduled |
| Large download/upload | WorkManager or DownloadManager | Background `URLSession` |
| User-visible ongoing work | Foreground service with a typed notification | Limited background modes only |
| Exact-time reminder | AlarmManager exact alarms, where policy allows | Local notification scheduling |
| Push-triggered refresh | FCM data message | Silent APNs push, throttled |

Rules:

- Background work is opportunistic. A sync that must happen at a specific time
  is a server-side scheduler plus a push, not a mobile timer.
- Every background task must be idempotent, checkpointed and safe to kill
  mid-run.
- Android foreground services need a declared type, a visible notification and
  a legitimate user-visible purpose. Using one to avoid background limits
  invites removal from the store.
- iOS background tasks get a limited window and can be terminated. Save partial
  progress and resume; do not hold a transaction open across suspension.
- Battery optimisations are aggressive. Ask the user to exempt the app only if
  the core function genuinely requires it, and explain why.

## 7. Notifications and push

- Request notification permission in context, after the user has seen why it
  matters. A cold-start prompt is usually denied.
- Android uses channels: create them deliberately, with importance matching the
  content. A channel's importance cannot be raised by the app later.
- APNs and FCM are delivery hints, not guaranteed message queues. The server
  must store the authoritative event; the push only wakes the client to fetch.
- Make handlers idempotent: the same push can arrive twice or out of order.
- Keep payloads small and free of secrets; they transit third-party services and
  appear on lock screens.
- Deduplicate by event id and collapse related notifications.
- Deep links from notifications must work from cold start and from a locked
  state, and must not bypass authentication.

## 8. Offline-first data and sync

Offline-first is a data architecture, not a cache flag. The local database is
the read model; writes go through it and are synchronised later.

```text
UI ──read──> local database <──apply── sync engine <──pull── server
                    │
                    └──write──> outbox ──push──> server
```

Minimum tables:

| Table | Purpose |
| --- | --- |
| `entity` | Current local state, with `updated_at`, `version`, `deleted_at` |
| `outbox` | Pending mutations: id, entity, op, payload, idempotency key, attempts |
| `sync_state` | Pull cursor, last success, device id |
| `conflict` | Mutations the server rejected, awaiting resolution |

Write path: one local transaction writes the entity and the outbox row. The UI
sees the optimistic result immediately; the sync engine pushes later.

Push path: send each mutation with an idempotency key. The server enforces
uniqueness so a retry after a lost response cannot apply twice. Batch where the
protocol allows it, but keep per-item results so one bad item does not fail the
batch silently.

Pull path: use a monotonic server cursor, not a client timestamp. Apply a page
in one transaction, then advance the cursor in the same transaction. Handle
tombstones so a deletion on one device is not resurrected by an older upsert
from another.

| Conflict strategy | Use for | Risk |
| --- | --- | --- |
| Server-authoritative version | Money, inventory, permissions | Lost local edits unless surfaced |
| Last-write-wins by server time | Low-value preferences | Clock and ordering ambiguity |
| Field-level merge | Profiles, settings | Merge rules must be explicit |
| CRDT | Collaborative text, counters, sets | Complexity, metadata growth |
| Manual resolution | Documents, drafts | UI and storage cost |

Never use last-write-wins for a value that must reconcile (balances, stock,
seats). Use a conditional write with an expected version and return the current
server state on conflict.

Sync engine requirements:

- Exponential backoff with jitter; a cap; a visible "sync failed" state.
- Network and battery constraints; do not spin on a captive portal.
- A maximum offline window; tombstones retained longer than it.
- Per-entity ordering where the domain requires it; global ordering only where
  the server provides it.
- A tested behaviour for duplicate delivery, partial batch failure, clock skew,
  app kill mid-push and server rollback.

## 9. Networking on unreliable devices

- Set connect, read and total timeouts. Mobile networks stall silently.
- Retry only idempotent operations, or attach an idempotency key.
- Use conditional requests (`ETag`, `If-None-Match`) and HTTP caching for reads.
- Prefer one batched request over a screen full of parallel calls; radio wakeups
  cost battery.
- Handle IPv6-only networks and captive portals. A failed DNS lookup is not the
  same as an offline device.
- Do not pin certificates without a rotation and recovery plan. Pinning breaks
  when the certificate changes and cannot be fixed remotely if the app refuses
  to connect.
- Treat TLS errors as fatal. Do not add a "continue anyway" path for convenience.

## 10. Permissions and privacy

- Request at the moment of use, with a short rationale that names the benefit.
- Handle three outcomes: granted, denied, denied permanently. The last needs a
  path to system settings and a degraded-but-usable experience.
- Prefer scoped APIs: the photo picker over broad media access, approximate
  location until precise is needed, limited contacts selection.
- Ask for the minimum. A permission you do not need is a review risk and a
  breach surface.
- Audit third-party SDKs: they inherit your permissions and often collect more
  than the feature requires.
- Provide account deletion in-app if the app creates accounts; stores require
  it.

## 11. Secure storage and session handling

| Platform | Mechanism | Rules |
| --- | --- | --- |
| Android | Keystore-backed keys, encrypted files/preferences | Keys non-exportable; use AES-GCM; require user auth for high-value keys where appropriate |
| iOS | Keychain with an accessibility class | `AfterFirstUnlockThisDeviceOnly` for background tokens; do not sync to iCloud unless required |
| Both | Short-lived access token + rotating refresh token | Refresh single-flight; revoke on logout; clear on remote wipe signal |

- Never ship a client secret. Anything in the binary is extractable.
- Do not log tokens, authorization headers or personal data.
- Bind tokens to the device where the platform supports it, but treat
  device-attestation results as risk signals, not absolute trust.
- On logout, clear the database, caches, image stores and keychain entries that
  belong to the session.
- Biometric unlock gates access to a key; it is not authentication of the user
  to your server by itself.

## 12. Native modules and language boundaries

| Boundary | Mechanism | Main hazard |
| --- | --- | --- |
| Kotlin ↔ C/C++ | JNI / NDK | Thread-attached `JNIEnv`, local-reference leaks, ABI splits |
| Swift ↔ C/C++ | Clang importer / C++ interop | Ownership and exception bridging |
| Flutter ↔ native | MethodChannel / EventChannel / FFI | Main-thread calls, serialization cost, error mapping |
| React Native ↔ native | TurboModules / JSI | Lifecycle, threading, upgrade churn |
| Shared core ↔ both | UniFFI, C ABI, PyO3-style bindings | Panic/exception crossing, object lifetime |
| .NET MAUI ↔ native | Handlers, P/Invoke | Marshalling and platform thread affinity |

JNI rules that prevent most crashes:

- A `JNIEnv*` is valid only on its attached thread. Attach native threads and
  detach them before exit.
- Local references are freed when the native frame returns; do not store them.
  Convert to global references for objects that outlive the call.
- Check and clear exceptions before calling further JNI functions.
- Register natives or use name mangling consistently; a renamed package breaks
  the latter silently.
- Keep the boundary coarse: one call that processes a buffer beats 10,000 calls
  per element.
- Catch panics/exceptions at the boundary. Undefined behaviour across an FFI
  boundary is not recoverable.

For a full treatment of ABIs, ownership and build coordination, read
`references/languages/families/advanced-multi-language.md`.

## 13. Cross-platform architecture consequences

| Stack | Shares | Native module cost | Startup | Binary size | Architectural consequence |
| --- | --- | --- | --- | --- | --- |
| Native Android + iOS | Nothing | Native | Lowest | Smallest | Two implementations; platform-perfect behaviour |
| Kotlin Multiplatform | Domain/data logic; UI native | Medium, via expect/actual | Low | Moderate | Keep UI platform-native; share only pure logic |
| Flutter | UI and logic | Plugin per platform | Engine init | Larger | Custom-rendered UI; platform fidelity is a design choice |
| React Native | UI and logic via native components | Native module or JSI | JS runtime + bundle | Moderate | JS thread and native thread must be designed together |
| .NET MAUI | UI and logic | Handler per control | .NET runtime | Larger | Best when the team and backend are .NET |
| Capacitor / PWA | Web UI | Plugin bridge | WebView | Small | Accept a performance and native-feel ceiling |

Architecture rules:

- Share pure domain logic, not lifecycle, navigation or platform services.
- Define one interface per platform capability and implement it per platform.
  Do not scatter `if (Platform.isAndroid)` through the domain.
- Keep the shared module free of UI framework types. A composable or a SwiftUI
  view in shared code is a lock-in.
- Measure startup and binary size on a low-end device before committing. A
  cross-platform choice that doubles cold start is a product decision, not a
  tooling detail.

## 14. Reference architecture: Android with shared KMP domain

```text
repo/
├── shared/
│   ├── domain/          pure Kotlin models, use cases, validation
│   ├── data/            repositories, SQLDelight, Ktor client
│   ├── sync/            outbox, cursor, conflict policy
│   └── platform/        expect declarations
├── androidApp/
│   ├── app/             Compose UI, navigation, DI wiring
│   └── platform/        actual: Keystore, WorkManager, FCM
├── iosApp/
│   ├── App/             SwiftUI, navigation
│   └── Platform/        actual: Keychain, BGTaskScheduler, APNs
└── gradle/libs.versions.toml
```

```kotlin
// shared/domain
interface MessageStore {
    suspend fun recent(limit: Int): List<Message>
    suspend fun enqueue(message: Message)
}

expect class SecureStore {
    fun put(key: String, value: ByteArray)
    fun get(key: String): ByteArray?
}
```

- Android supplies `SecureStore` with Keystore-backed encryption; iOS supplies
  Keychain. The shared layer only sees bytes.
- `MessageStore` is implemented once over SQLDelight in shared code, so both
  platforms share the schema and queries.
- The Android UI collects a `StateFlow` from a view model; the iOS UI observes a
  wrapper that exposes the same flow as an async sequence.
- WorkManager and BGTaskScheduler live in platform code because their scheduling
  models differ; both call the same `SyncEngine.pushPending()`.
- Keep the Kotlin/Native memory model in mind: do not share mutable state across
  threads without a defined confinement or atomic strategy.

Verification for this architecture: run shared domain tests on JVM and on the
native target; run one end-to-end sync test against a fake server; verify the
iOS framework links in a release archive; verify process death restores the
route.

## 15. Reference architecture: Flutter with a native service layer

```text
app/
├── lib/
│   ├── domain/          models and use cases (Dart)
│   ├── data/            repositories, local DB, sync
│   ├── ui/              widgets, navigation, state
│   └── platform/        channel clients behind interfaces
├── android/             Kotlin host and platform handlers
├── ios/                 Swift host and platform handlers
└── test/                unit, widget, golden
```

Channel contract, written down before implementation:

| Method | Arguments | Result | Errors |
| --- | --- | --- | --- |
| `secure.read` | key | bytes or null | `UNAVAILABLE`, `DENIED` |
| `secure.write` | key, bytes | null | `UNAVAILABLE`, `DENIED` |
| `notifications.token` | none | string | `DENIED`, `NETWORK` |
| `background.schedule` | task id, earliest | null | `UNSUPPORTED` |

```dart
abstract interface class SecureStore {
  Future<Uint8List?> read(String key);
  Future<void> write(String key, Uint8List value);
}

final class ChannelSecureStore implements SecureStore {
  static const _channel = MethodChannel('app/platform');
  @override
  Future<Uint8List?> read(String key) async {
    try {
      return await _channel.invokeMethod<Uint8List>('secure.read', {'key': key});
    } on PlatformException catch (error) {
      throw SecureStoreFailure(error.code);
    }
  }
  @override
  Future<void> write(String key, Uint8List value) =>
      _channel.invokeMethod<void>('secure.write', {'key': key, 'value': value});
}
```

- Channel calls arrive on the platform main thread. Move disk, crypto and
  network work to a background executor and return via the result callback.
- Use `EventChannel` for streams (sensor, connectivity) and `Pigeon`-style code
  generation for large APIs; hand-written string method names rot silently.
- Map native errors to a small, typed Dart error set. Do not leak
  `PlatformException` into the domain.
- Do not put business rules in the native handler; it is a capability adapter.

## 16. Reference architecture: iOS with a shared Rust core

```text
core/                 Rust crate: domain, storage, sync
  src/lib.rs          UniFFI exports, no panics across FFI
  Cargo.toml          staticlib + cdylib
bindings/             generated Swift (and Kotlin if Android shares the core)
iosApp/               SwiftUI, Keychain, BGTaskScheduler
tools/                build script producing an XCFramework
```

- Expose coarse operations (`sync_once`, `list_recent`), not per-field getters.
- Map Rust errors to typed Swift errors; catch panics at the FFI boundary and
  convert them to an error, never unwind into Swift.
- UniFFI objects are reference-counted; document which calls are blocking and
  which are safe from a background queue.
- Build one XCFramework per release with the same Rust profile used for tests;
  a debug core shipped in release hides timing and size problems.
- Keep the database schema owned by one side. If Swift and Rust both migrate it,
  version conflicts are inevitable.

## 17. Performance and battery

Measure on a low-end physical device, not only a flagship or emulator.

| Metric | Android | iOS | Flutter/RN |
| --- | --- | --- | --- |
| Cold start | `TimeToInitialDisplay` / Macrobenchmark | `XCTApplicationLaunchMetric` | `--trace-startup`, native launch logs |
| Jank | Choreographer/FrameMetrics, Perfetto | Instruments Animation/Time Profiler | DevTools frame chart |
| Memory | Studio Profiler, LeakCanary | Instruments Allocations/Leaks | DevTools memory |
| Network | Network Inspector, bandwidth tests | Instruments Network | DevTools network |
| Battery | Battery Historian, energy profiler | Energy Log | platform tools |

Rules:

- Startup: defer non-critical initialisation, avoid disk I/O on the main thread,
  precompute indexes, use baseline profiles where the platform supports them.
- Jank: keep frame work under the display budget; at 120 Hz that budget is about
  8 ms, and allocation in the frame loop is a common cause.
- Images: decode at display size, cache with a bounded policy, never keep
  full-resolution bitmaps in a list.
- Memory: release observers, cancel coroutines/tasks on disappearance, close
  database cursors and file handles.
- Network: batch, compress, cache, and prefer push over polling.
- Battery: minimise wakeups, use coarse location until fine is needed, and stop
  foreground work when the user is not looking.

## 18. Testing

| Layer | Android | iOS | Cross-platform |
| --- | --- | --- | --- |
| Unit | JUnit/Kotlin test | XCTest | Dart test, Jest |
| UI | Compose UI test | XCUITest | Widget/golden tests |
| Integration | Instrumented test | XCUITest on device | Integration test with fake server |
| Sync | Fake server, duplicate delivery | Same | Same shared engine |
| Failure | Process death, airplane mode, low memory | Network Link Conditioner, memory warning | Platform channel error injection |

Minimum release test set:

1. Cold start with no network, then network returns.
2. Process death on every screen that holds a draft.
3. Sync with duplicate delivery and a mid-batch failure.
4. Permission denial and permanent denial on each permission.
5. Upgrade from the previous released schema.
6. Low-memory and background-kill behaviour.
7. Accessibility: TalkBack and VoiceOver on the primary flow.
8. Localisation: longest string, RTL, and a locale with different plural rules.

## 19. Release engineering

- Version code/build number must increase monotonically. Never reuse one.
- Signing keys live outside the repository; enable Play App Signing and store
  the upload key with a documented recovery owner.
- Build an Android App Bundle for Play; keep ABI splits and obfuscation mapping
  files archived per release.
- iOS archives need the correct provisioning profile and entitlements; export
  with an options plist checked into the repo, minus secrets.
- Upload native symbols and mapping files before rollout so crashes are
  symbolicated.
- Stage the rollout. Watch crash-free sessions, ANR rate and startup time before
  expanding.
- Keep a server-side minimum-supported-version policy so a broken release can be
  superseded without waiting for every user to update.
- Declare data collection accurately (privacy manifest / data safety form) and
  provide account deletion where required.
- Verify current store policy before submission: target API level, permission
  declarations and billing rules change on the store's schedule, not yours.

## 20. Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Blank screen after returning from background | Process was killed; state only in memory | Persist route and data; restore from database |
| Duplicate items after sync retry | No idempotency key or unique constraint | Add per-mutation key; enforce server-side |
| Background sync never runs | Doze/quota or task not scheduled | Use WorkManager/BGTaskScheduler; add foreground path for critical work |
| iOS task killed mid-upload | Background window expired | Checkpoint; use background URLSession for large transfers |
| Notification never appears | Permission denied or channel misconfigured | Just-in-time request; verify channel importance |
| Crash only in release | Obfuscation, ABI mismatch, missing symbol | Keep mapping; package all ABIs; test release build on device |
| Login loop | Concurrent refresh requests invalidate each other | Single-flight refresh; persist rotated token atomically |
| Deep link exits the app on Back | No synthetic back stack | Build the parent stack when handling the link |
| Battery drain when idle | Polling, wake locks, high-accuracy location | Push, WorkManager constraints, coarse location |
| Store rejection | Missing privacy string, account deletion or permission justification | Pre-submission policy checklist |

## 21. Verification

With the Android SDK installed:

```bash
./gradlew :app:assembleDebug
./gradlew :app:lintDebug
./gradlew :app:testDebugUnitTest
./gradlew :app:connectedDebugAndroidTest   # requires a device or emulator
adb shell am kill com.example.app           # exercise process death
```

With Xcode installed (macOS):

```bash
xcodebuild -scheme App -configuration Release -destination 'generic/platform=iOS' archive
xcodebuild -exportArchive -archivePath App.xcarchive -exportPath build \
  -exportOptionsPlist ExportOptions.plist
xcrun simctl list devices
```

Cross-platform:

```bash
flutter test
flutter build appbundle --release
npx react-native run-android
dotnet build -f net10.0-android
```

**Not executed on this host.** No Android SDK, Gradle, Xcode, Flutter, React
Native or device is present in the build environment. This page is `researched`
for that reason. The static manifest policy checks in
`evaluations/harness/cases/18-android/` are the only mobile-adjacent evidence in
the corpus, and they do not compile or run an app.

## 22. Sources

- Android app architecture: https://developer.android.com/topic/architecture
- WorkManager: https://developer.android.com/topic/libraries/architecture/workmanager
- Background tasks on Apple platforms: https://developer.apple.com/documentation/backgroundtasks
- Android Keystore: https://developer.android.com/privacy-and-security/keystore
- Keychain services: https://developer.apple.com/documentation/security/keychain-services
- Kotlin Multiplatform: https://kotlinlang.org/docs/multiplatform.html
- Flutter platform channels: https://docs.flutter.dev/platform-integration/platform-channels
- React Native: https://reactnative.dev/docs/getting-started

Version-sensitive claims (background quotas, store policy, API levels) are
deliberately stated as mechanisms rather than fixed numbers; confirm the current
values in the linked documentation before relying on them.

## 23. Related

- `references/application-types/mobile/mobile.md` for stack selection, toolchains and store setup.
- `references/languages/families/advanced-multi-language.md` for FFI ownership and build coordination.
- `references/application-types/desktop/advanced-desktop.md` when the same product also ships a desktop app.
- `references/engineering/security/quality-security.md` for threat modelling and secret handling.
