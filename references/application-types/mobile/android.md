---
title: "Android application development: SDK, Gradle, Compose, native code and release"
topic: "application-types/mobile/android"
scope: "How to set up, structure, build, test, package and ship Android applications with Kotlin, Java, native code and cross-platform toolkits"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://developer.android.com/guide
  - https://developer.android.com/build
  - https://developer.android.com/ndk/guides
  - https://developer.android.com/training/data-storage
  - https://developer.android.com/google/play/requirements/target-sdk
  - https://developer.android.com/jetpack/compose
related:
  - references/application-types/mobile/mobile.md
  - references/languages/families/java-kotlin.md
  - references/platforms/cross-platform/build-and-test-matrix.md
---

# Android application development

Android is a Linux-based, multi-process system with a managed runtime, an app
sandbox enforced outside the process, and a Gradle build that produces an Android
App Bundle. Lifecycle, background limits, storage scope, native ABI packaging and
Play policy cause more failures than the widget API.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The Android model](#the-android-model)
- [Toolchain and SDK setup](#toolchain-and-sdk-setup)
- [Project structure](#project-structure)
- [Kotlin, Compose and Views](#kotlin-compose-and-views)
- [Lifecycle and state](#lifecycle-and-state)
- [Permissions](#permissions)
- [Background work](#background-work)
- [Storage and data](#storage-and-data)
- [Networking](#networking)
- [Native code and Rust](#native-code-and-rust)
- [Testing and debugging](#testing-and-debugging)
- [Cross-platform options](#cross-platform-options)
- [Signing, bundles and publishing](#signing-bundles-and-publishing)
- [Failure modes](#failure-modes)

## When to use this page

- Starting a native Android app in Kotlin or Java.
- Adding C, C++ or Rust through the NDK.
- Choosing native Android, Flutter, React Native, Kotlin Multiplatform, .NET MAUI
  or Capacitor.
- Diagnosing lifecycle, permission, storage or background behaviour.
- Building and signing an AAB for testing or Play.

Use `references/languages/families/java-kotlin.md` for language semantics,
`references/application-types/mobile/mobile.md` for the cross-platform comparison and
`references/platforms/cross-platform/build-and-test-matrix.md` for CI release matrices.

## The Android model

An app is a signed APK or AAB containing DEX code, resources, a manifest and
native libraries. The package manager assigns a Linux UID and a private data
directory; SELinux and the sandbox prevent reading another app's files.

| Layer | Consequence |
| --- | --- |
| Linux kernel and HAL | Use framework APIs, not raw hardware nodes |
| ART | Executes DEX with AOT and profile-guided compilation |
| Binder | Cross-process calls; `bindService`, AIDL and many system APIs cross it |
| Components | `Activity`, `Service`, `BroadcastReceiver`, `ContentProvider` have lifecycle rules |
| SDK levels | `compileSdk` compiles, `minSdk` is the oldest device, `targetSdk` opts into behaviour changes |
| Sandbox | Private storage, scoped shared storage, runtime permissions, exported-component rules |

`targetSdk` is a behavioural switch. Each release changes background limits,
storage, notifications or intent exposure for apps targeting it. Raising it
without testing is a product change, not a build upgrade.

## Toolchain and SDK setup

Android Studio bundles the IDE, SDK manager, emulator and JDK. A command-line
host needs the SDK explicitly:

```bash
sudo pacman -S android-tools jdk21-openjdk   # Arch example
export ANDROID_HOME="$HOME/Android/Sdk"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"

sdkmanager --list
sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0"
sdkmanager --licenses
avdmanager create avd -n api36 -k "system-images;android-36;google_apis;x86_64"
emulator -avd api36 & adb devices
```

The API level is an installed platform; choose it from `sdkmanager --list` and test hardware on a device.

## Project structure

The app module holds `build.gradle.kts`, `src/main`, `src/test` for JVM tests and
`src/androidTest` for instrumented tests; `gradle/libs.versions.toml` holds
shared versions. Keep plugin and dependency versions in `gradle/libs.versions.toml`, generated
by the Android Studio template and updated deliberately:

```kotlin
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "com.example.app"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.example.app"
        minSdk = 24
        targetSdk = 36
        versionCode = 1
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    buildFeatures { compose = true }
    buildTypes {
        release {
            isMinifyEnabled = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

dependencies {
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.compose.material3)
}
```

The catalog supplies aliases. Test the release variant with R8 keep rules.

`AndroidManifest.xml` declares permissions and components. Components other
apps can start must state `android:exported` on modern target levels:

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <application android:allowBackup="false"
                 android:usesCleartextTraffic="false"
                 android:theme="@style/Theme.App">
        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
```

## Kotlin, Compose and Views

Kotlin is the default for new apps. Jetpack Compose is the declarative UI
toolkit; the View system remains valid for existing apps and widgets that Compose
does not wrap well.

A Compose screen calls `setContent` from `ComponentActivity.onCreate` and
composes a `MaterialTheme` around `Surface`; hoist state out of leaf composables so it survives recomposition and is testable.
A Java/Views screen uses an XML layout, View Binding, an `Activity` or `Fragment`,
and a `ViewModel`. Do not mix Compose and Views without a reason; each interop
boundary has its own lifecycle and theme behaviour.

## Lifecycle and state

Android can destroy an activity while the app is in the background. State that
must survive belongs in a `ViewModel` and, for process death, in
`SavedStateHandle` or persistent storage. Collect flows with
`collectAsStateWithLifecycle()`; plain `collectAsState()` keeps collecting while
the composable is not visible.

Do not hold a `Context` in a singleton, put long work in an activity, or assume
`onDestroy` runs on every process exit. Configuration changes recreate
activities; persist before the process can be killed.

## Permissions

Permissions are install-time normal, runtime dangerous, or special access
(overlay, exact alarm, accessibility, all-files). Request the smallest set and
treat denial as a normal state.

Use `rememberLauncherForActivityResult` with
`ActivityResultContracts.RequestPermission`; launch from a `LaunchedEffect` only
after checking whether the permission is already granted. On Android 13+ notifications need a runtime permission; older versions do not
have it. Guard by API level or use an AndroidX compatibility API. Do not request
`MANAGE_EXTERNAL_STORAGE` to avoid scoped storage; use MediaStore, the Storage
Access Framework or app-private files.

## Background work

| Need | Mechanism | Constraint |
| --- | --- | --- |
| Deferrable, guaranteed work | WorkManager | Subject to Doze and quotas |
| User-visible long task | Foreground service | Notification and declared service type |
| Short work while visible | Lifecycle-bound coroutine | Cancelled with the scope |
| Exact user alarm | `AlarmManager` exact alarm | Special permission and limits |
| Server push | FCM | Notification permission required |
| Large transfer | WorkManager or background URL session equivalent | Network and battery constraints |

Workers can retry, so make them idempotent. Catch retryable failures, return
`Result.retry()` with backoff, and cap attempts. Do not use a foreground service for work the user did not initiate; Android
requires a declared foreground-service type and Play reviews the justification.

## Storage and data

| Data | Storage |
| --- | --- |
| Preferences and flags | DataStore (preferred) or SharedPreferences |
| Structured local data | Room over SQLite |
| User-selected documents | Storage Access Framework |
| Shared media | MediaStore with scoped storage |
| App-private files | `filesDir`, `cacheDir`, `noBackupFilesDir` |
| Secrets | Android Keystore-backed encryption |

Room checks queries at compile time and requires migrations. A schema change
without a migration fails when the database opens. Test an upgrade from the
previous released schema; destructive migration is for caches, not user data. A
file path is not a durable permission token: persist the content URI with
`takePersistableUriPermission` when the user grants access.

## Networking

Use HTTPS and keep cleartext disabled. OkHttp, Retrofit, Ktor Client and platform
HTTP APIs are viable; hide the HTTP layer behind an interface for tests. Never
disable certificate validation for a development server. Certificate pinning
adds rotation risk: pin a backup key and ship a rotation plan. A `suspend`
function does not make a blocking JDBC or socket call non-blocking; choose an
asynchronous client or a background dispatcher.

## Native code and Rust

The NDK compiles C/C++ into `.so` files packaged in the app. Use CMake for new
code, declare it in Gradle, and load it explicitly with `System.loadLibrary`.
Keep the Kotlin declaration and C symbol in sync, or generate the header with
`javac -h`. Handle local-reference limits and clear pending Java exceptions
before calling JNI again.

For Rust, `cargo-ndk` cross-compiles the targets and copies libraries into
`jniLibs`:

```bash
rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
cargo install cargo-ndk
cargo ndk -t arm64-v8a -t armeabi-v7a -t x86_64 \
  -o app/src/main/jniLibs build --release
```

`UniFFI` generates Kotlin bindings from a Rust interface and is usually better
than hand-written JNI for a nontrivial API. Verify every packaged ABI; a missing
`arm64-v8a` library crashes only on devices that need it. Check Play's current
16 KB page-size requirement for native libraries before release.

## Testing and debugging

| Level | Tool | Runs on |
| --- | --- | --- |
| Pure logic | JUnit, kotlin.test | JVM |
| Compose UI | `createComposeRule` | Emulator/device |
| Views UI | Espresso | Emulator/device |
| End-to-end | UIAutomator, Appium, Maestro | Device |
| Performance | Macrobenchmark, Perfetto, Studio profiler | Device |

Run `./gradlew :app:testDebugUnitTest` for JVM tests and
`:app:connectedDebugAndroidTest` with a device or emulator. Filter logcat by pid and read the first exception. StrictMode exposes
main-thread disk and network access; LeakCanary finds retained activities.
Baseline Profiles must be generated and shipped with the release.

## Cross-platform options

| Option | UI | Shared code | Best fit | Cost |
| --- | --- | --- | --- | --- |
| Native Kotlin/Compose | Native | Kotlin/JVM, optional KMP | Deep platform integration | Separate iOS UI |
| Flutter | Custom-rendered | Dart | Consistent UI across platforms | Dart ecosystem, platform channels |
| React Native | Native components | JS/TS | Web-team skills | Native module/bridge complexity |
| Kotlin Multiplatform | Native or Compose MP | Kotlin | Shared domain/data, native UI | iOS tooling and skills |
| .NET MAUI | Native controls | C#/XAML | Existing .NET enterprise team | Smaller mobile ecosystem |
| Capacitor | WebView | Web app | Reusing a web product | WebView performance, plugin limits |

Choose by the hardest constraint to change: UI fidelity, team language, native
API depth or release cadence. Cross-platform toolkits do not remove Android
permission, background or signing rules.

## Signing, bundles and publishing

Debug builds are signed with a debug key and must not be uploaded. Create a
release key once and store it outside the repository:

Create it with `keytool -genkeypair -keystore "$HOME/keys/release.jks" -alias
release -keyalg RSA -keysize 4096 -validity 10000`. Pass the keystore path and passwords through environment variables or a CI
secret store. Never commit `keystore.properties`, `.jks` files or passwords.
Losing the upload key can require a Play key reset; sharing it compromises every
update.

```bash
./gradlew :app:bundleRelease :app:assembleRelease
bundletool build-apks --bundle=app/build/outputs/bundle/release/app-release.aab \
  --output=app.apks --mode=universal
bundletool install-apks --apks=app.apks
apksigner verify --print-certs app/build/outputs/apk/release/app-release.apk
```

An AAB is the Play upload format; local installation uses generated APKs or
`adb install`. Test the release build with R8 and the production key.
Before publishing, verify Play's current target-API, data-safety, privacy and
permission requirements.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Crash on rotation | Activity-held state or retained instance | ViewModel/SavedStateHandle |
| Background sync stops | Raw thread/coroutine instead of WorkManager | Deferrable work with constraints and retry |
| Notification missing | No runtime permission or channel | Request permission; create channel |
| User file not found | Persisting a path instead of URI permission | SAF plus persistable URI permission |
| Release crashes, debug works | R8 removed reflection/JNI/serialization members | Add keep rules; test release |
| Native library missing | ABI not packaged or wrong directory | Build and verify every supported ABI |
| App killed in background | Invalid foreground-service type or background start | Correct type and user-initiated flow |

## Verification

A change is verified when debug and release build, relevant unit and instrumented
tests pass, and the affected flow runs on an emulator or device. For native code,
inspect the APK/AAB and run on each ABI. For release work, install the signed
artifact and test an upgrade from the previous version.

This page was authored and link-checked on a Linux host without the Android SDK,
Gradle, an emulator or a device. No Android build or runtime result is claimed
here; run the commands above in an Android-capable environment and record it.

## Sources

- Android Developers, *Develop a scalable, modularized, testable Android app*:
  <https://developer.android.com/guide>
- Android Developers, *Configure your build*:
  <https://developer.android.com/build>
- Android Developers, *Get started with the NDK*:
  <https://developer.android.com/ndk/guides>
- Android Developers, *Data and file storage overview*:
  <https://developer.android.com/training/data-storage>
- Android Developers, *Target API level requirements*:
  <https://developer.android.com/google/play/requirements/target-sdk>
- Android Developers, *Jetpack Compose*:
  <https://developer.android.com/jetpack/compose>

## Related

- `references/application-types/mobile/mobile.md` for the cross-platform mobile comparison.
- `references/languages/families/java-kotlin.md` for Kotlin and JVM details.
- `references/platforms/cross-platform/build-and-test-matrix.md` for Android in CI.
