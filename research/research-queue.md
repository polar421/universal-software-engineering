---
title: "Research queue: open questions and missing evidence"
topic: "research/research-queue"
scope: "Prioritised list of claims to verify, pages to deepen and examples to execute"
status: verified
last_verified: 2026-12-05
confidence: high
sources: []
related:
  - research/version-ledger.md
  - research/research-procedure.md
---

# Research queue

Open items are specific and checkable. "Improve the Rust page" is not a queue
item; "compile the Tokio shutdown example against the current stable release and
record the output" is.

## Priority 1 — correctness risk

| # | Item | Affected page | Evidence that closes it | Owner |
| --- | --- | --- | --- | --- |
| 2 | Verify Windows App SDK / WinUI 3 support matrix and MSIX requirements | `windows/application-frameworks.md`, `windows/packaging-distribution.md` | Microsoft Learn pages for the current release; build a sample MSIX | |
| 5a | Build and sign an MSI and an MSIX, then install on real Windows | `windows/packaging-distribution.md` | WiX/MSIX build logs and install transcript | |
| 5b | Build a Windows Rust binary with rustup targets and run it on Windows | `languages/rust.md`, `cross-platform/build-and-test-matrix.md` | MSVC/GNU target build plus a Windows run | |
| 5c | Build and install the Flatpak against a real SDK | `linux/packaging.md` | `flatpak-builder` log and a sandboxed launch | |
| 5d | Compile the Android project with the SDK and install on a device or emulator | `mobile/mobile.md` | Gradle build and `adb install` transcript | |
| 5e | Render the web case in a real browser with CSP enforced | `web/frontend.md`, `design/accessibility-i18n.md` | Browser console plus a CSP-violation test | |
| 5f | Load the Manifest V3 case in Chromium and Firefox, exercise service worker, storage and native messaging | `application-types/browser-extensions-and-plugins.md` | Browser load logs and a signed package | |
| 5g | Run a CUDA/HIP/SYCL kernel on real vendor hardware and compare against CPU | `languages/gpu-and-accelerator.md` | Profiler trace and numerical parity report | |
| 5h | Build the Android sample with the SDK/NDK and run the Rust JNI path on a device | `mobile/android.md`, `languages/interoperability.md` | Gradle/CMake build and `adb` transcript | |
| 5i | Validate an enterprise example on IBM i, z/OS, SAP, Salesforce or IRIS | `languages/enterprise-maintenance.md` | Compiler/runtime transcript from the actual platform | |

## Priority 2 — depth and platform coverage

| # | Item | Affected page | Evidence |
| --- | --- | --- | --- |
| 6 | Add a tested Wayland global-shortcuts example using the portal | `linux/desktop-integration.md` | Working sample on Plasma 6 and GNOME | |
| 7 | Verify Electron/Tauri packaging outputs and signing steps per OS | `cross-platform/build-and-test-matrix.md` | Build artifacts on each target | |
| 8 | Execute the PostgreSQL plan and migration examples against a real server | `data/databases.md` | `EXPLAIN` output, migration timing | |
| 9 | Test the outbox relay and idempotency examples under duplicate delivery | `backend/distributed-systems.md` | Two-consumer test transcript | |
| 10 | Verify current Flutter/React Native release and store requirements | `mobile/mobile.md` | Official docs; a release build | |
| 11 | Verify JDK LTS lines, Spring Boot support and Gradle compatibility | `languages/java-kotlin.md` | `java -version`, Gradle output | |
| 12 | Verify Godot version and C#/.NET support status | `games/game-development.md` | Official release notes | |
| 23 | Compile and run the JVM Gradle/Maven examples on a current JDK and build one native image | `ecosystems/jvm.md` | Gradle/Maven logs, `native-image` run | |
| 24 | Compile the C/Rust, PyO3 and JNI interop examples on Linux and Windows | `languages/interoperability.md` | Two-platform build and call transcript | |
| 25 | Verify .NET Native AOT and a Windows-only WPF/WinUI build | `ecosystems/dotnet.md` | Publish output and Windows run | |
| 26 | Build and sign the iOS sample on macOS with a real provisioning profile | `mobile/apple.md` | Xcode archive and TestFlight upload | |

## Priority 3 — coverage gaps

| # | Item | Target | Note |
| --- | --- | --- | --- |
| 13 | Dedicated Elixir/Phoenix page (BEAM language section now exists in `languages/functional.md`) | `web/backend.md` is a summary | Justified if questions recur |
| 14 | Dedicated page for Kotlin Multiplatform | `mobile/mobile.md` section | Needs toolchain verification |
| 15 | Dedicated page for WebGPU compute | `games/graphics-apis.md` section | Browser support changes quickly |
| 16 | More languages in the catalog (Ada 2022, Hylo, Vale, Jai) | `languages/language-catalog.md` | Keep as summaries until stable |
| 17 | Windows service and installer troubleshooting detail | `windows/*` | Real installer logs would help |
| 18 | macOS notarisation end-to-end transcript | `operating-systems/macos-bsd-chromeos.md` | Requires Apple credentials |

## Priority 4 — maintenance

| # | Item | Action |
| --- | --- | --- |
| 19 | Add `last_verified` review dates to every `researched` page | Quarterly pass |
| 20 | Wire `scripts/check-links.mjs` into CI | Script exists; add a scheduled job and alert on 404/transport regressions |
| 21 | Convert repeated failure-mode tables into a shared taxonomy | Avoid duplication across quality pages |

## Closed

| Item | Closed on | Result |
| --- | --- | --- |
| Initial corpus structure and validators | 2026-12-04 | 64 references, 9 templates, 5 indexes; `validate.mjs` passes |
| Phase 3 language/ecosystem audit and expansion | 2026-12-05 | 79 references and 150+ language index rows; JVM, .NET, interop, frontier systems, enterprise legacy, GPU and runtime pages added |
| Application-development knowledge base | 2026-12-05 | 28 application categories, CLI/extension/media references, Android/Apple deep dives, engine catalog |
| Metadata-rich indexes | 2026-12-05 | Language and framework indexes now include app types, platforms, runtime/build, docs, status and check date |
| GTK4/libadwaita versions and example API (#1) | 2026-12-05 | GTK 4.24.2, libadwaita 1.10.0, gtk4-rs 0.11.5; Rust GTK window ran under headless Wayland; MSRV 1.92 and argument-parsing trap recorded |
| C, C++ and Rust examples on Linux (#3) | 2026-12-05 | C built under ASan/UBSan and `-fanalyzer`; C++23 built with CMake/CTest; Rust CLI, GTK, REST and plugin cases passed. Windows Rust still open (5b) |
| Flatpak runtime branch (#4) | 2026-12-05 | Flathub lists GNOME runtimes 49, 50 and 51; the pinned `'49'` exists. A real Flatpak build is still blocked (5c) |
| URL audit (#5) | 2026-12-05 | Reproducible checker added; results in `evaluations/links.json` |
| Link checking in CI (#20) | 2026-12-05 | `scripts/check-links.mjs` exists; CI wiring remains |
| Executable fixtures for copied commands (#22) | 2026-12-05 | 25 executable cases under `evaluations/harness/cases/` |
| Version ledger seeded with Rust, Tauri, .NET, Qt, Node, Python, Go | 2026-12-04 | See `research/version-ledger.md` |
| Erlang/Elixir, VB.NET and Dart coverage added | 2026-12-04 | Functional, .NET and mobile pages |
| Research expansion batch 1 | 2026-12-13 | 44 new pages: 16 languages, 10 frameworks, 8 libraries, 6 application types and 4 advanced subjects. Source URLs checked; no examples executed. See `research/expansion-batch-1.md` |
| Research expansion batch 2 | 2026-12-13 | 40 new pages: 16 languages, 8 application/engineering, 8 frameworks and 8 libraries. Corpus now 289 pages; 251 unique source URLs checked, one 403; no examples executed. See `research/expansion-batch-2.md` |
| Service discovery section added | 2026-12-04 | `backend/distributed-systems.md` |

## How to work an item

1. Read the page and the primary source.
2. Reproduce, build or measure where possible.
3. Update the page; change `last_verified` only if you re-read it.
4. Record the evidence in the item and move it to Closed.
5. If it cannot be closed, state the blocker and keep it open.
