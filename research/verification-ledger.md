---
title: "Verification ledger: what was executed, where, and what it proved"
topic: "research/verification-ledger"
scope: "Dated per-case record of executable evaluation evidence, host limitations and the reference corrections that followed"
status: verified
last_verified: 2026-12-07
confidence: high
sources:
  - https://go.dev/doc/devel/release
  - https://static.rust-lang.org/dist/channel-rust-1.100.1.toml
related:
  - research/version-ledger.md
  - evaluations/harness/README.md
  - labs/README.md
  - labs/results.json
  - reports/phase-5-capability-matrix.md
  - DASHBOARD.md
---

# Verification ledger

Phases 2 and 3 built 25 small applications and ran them on one host. This page
records what each case actually executed, what it did **not** execute, and which
corpus pages the evidence affects. A case is not a proof that a page is correct;
it is evidence for the specific mechanisms the case exercises.

## Host

| Property | Value |
| --- | --- |
| OS | CachyOS (Arch family), Linux x86-64 |
| Session | KDE Plasma, Wayland |
| Rust | 1.100.0 (distro package), edition 2024 |
| GCC / Clang | 16.2.1 / 23.1.5 |
| CMake / Ninja | 4.5.1 / 1.13.2 |
| .NET SDK | 10.0.114 |
| JDK | 21.0.13.1 |
| Node / npm | 24.21.0 / 11.19.0 |
| Python | 3.14.10 |
| Nim / Lua / Bash | 2.4.2 / 5.5.1 / 5.3.20 |
| GTK / libadwaita / Qt | 4.24.2 / 1.10.0 / 6.12.1 |
| SQLite | 3.54.1 |
| Wine / MinGW | 11.23 / GCC 16.2.0 |
| SDL2 / WebKitGTK | 2.32.74 / 2.54.3 |
| Flatpak | 1.18.6 (no builder or SDK) |

The Go toolchain was downloaded to `/tmp/use-eval-go` because no system Go was
installed. No case installed system packages or used root.

## Case evidence

Latest clean-state run: 2026-12-05, 25 cases, 20 verified, 5 partial, 0 failed,
121 executed steps. The partial cases are `linux-packaging`, `windows-desktop`,
`cross-platform-gui`, `android-manifest` and `browser-extension`.
Machine-readable results are in `evaluations/results.json`; per-case
transcripts are in `evaluations/harness/logs/`.

| Case | Executed | Result | Pages informed |
| --- | --- | --- | --- |
| `rust-cli` | Cargo workspace, clap, JSON output, exit codes, unit/integration tests, clippy `-D warnings` | verified | `languages/rust.md`, `quality/testing.md` |
| `rust-gui` | gtk4-rs window and widget tree, GTK 4.24.2, headless Wayland, clippy | verified | `languages/rust-gui.md`, `linux/desktop-frameworks.md` |
| `c-cli` | C17 `getline`, dynamic array, ASan/UBSan, `-fanalyzer`, leak found and fixed | verified | `languages/c.md`, `tooling/compilers-and-linking.md` |
| `cpp-cmake` | C++23 concepts, `std::expected`, CMake 4.5, CTest, install prefix | verified | `languages/cpp.md`, `tooling/build-systems.md` |
| `python-package` | pyproject, src layout, console script, venv, pytest, exit codes | verified | `languages/python.md` |
| `csharp-dotnet` | .NET 10 async CLI, System.Text.Json, xUnit, warnings as errors | verified | `languages/csharp-dotnet.md` |
| `java-cli` | Java 21 records, sealed types, pattern switch, virtual threads, jar | verified | `languages/java-kotlin.md` |
| `go-cli` | Go 1.27.4, context cancellation, `-race`, gofmt/vet, Windows PE cross-build | verified | `languages/go.md`, `cross-platform/build-and-test-matrix.md` |
| `typescript-cli` | TypeScript 7.0.2 strict flags, type-level assertions, `node:test` | verified | `languages/javascript-typescript.md` |
| `web-app` | Live Node HTTP server, CSP/security headers, 404/405/403, traversal, html-validate | verified | `web/frontend.md`, `design/accessibility-i18n.md` |
| `sqlite-backend` | WAL, foreign keys, parameterised injection test, rollback, `EXPLAIN QUERY PLAN` | verified | `data/databases.md` |
| `linux-desktop` | PyGObject GTK4 on headless Wayland, GtkBuilder, .desktop, AppStream, staged install | verified | `linux/desktop-integration.md`, `linux/desktop-frameworks.md` |
| `linux-packaging` | Real `makepkg` and `dpkg-deb` builds, namcap, payload inspection, Flatpak manifest structure | partial | `linux/packaging.md` |
| `windows-desktop` | MinGW PE console + GUI, manifest/resource, subsystem check, both run under Wine | partial | `windows/application-frameworks.md`, `windows/packaging-distribution.md` |
| `cross-platform-gui` | Slint shared UI + platform path abstraction, tests, headless Wayland run | partial | `cross-platform/strategy-and-abstraction.md`, `languages/rust-gui.md` |
| `rest-api` | Axum 0.8 routes with `{id}`, validation, JSON errors, tower oneshot, live curl | verified | `backend/apis-and-networking.md`, `web/backend.md` |
| `plugin-arch` | Versioned C ABI, dlopen isolation, stale ABI rejection, C and Rust plugins | verified | `method/architecture-selection.md`, `languages/rust-async-and-ffi.md` |
| `android-manifest` | XML checks for export, backup exclusion, cleartext denial (no SDK) | partial | `mobile/mobile.md`, `quality/security.md` |
| `game-loop` | Fixed timestep, collisions, deterministic replay, SDL2 dummy-driver rendering | verified | `games/game-development.md` |
| `nim-cli` | Nim 2.4.2 typecheck, release build, unit tests, JSON, error exit codes | verified | `languages/systems-niche.md`, `application-types/cli-applications.md` |
| `bash-cli` | Bash 5.3 strict mode, config precedence, JSON, completion registration, exit codes | verified | `application-types/cli-applications.md`, `languages/scripting.md` |
| `lua-cli` | Lua 5.5 `luac -p`, file/stdin counting, JSON, error exit codes | verified | `languages/scripting.md`, `application-types/cli-applications.md` |
| `python-c-extension` | CPython 3.14 C API, gcc build, overflow/type/value error paths | verified | `languages/interoperability.md`, `languages/python.md` |
| `dotnet-languages` | F# and VB.NET SDK projects, warnings-as-errors, build and run on .NET 10 Linux | verified | `ecosystems/dotnet.md`, `languages/csharp-dotnet.md` |
| `browser-extension` | Static Manifest V3 structure, permissions, local-code and CSP policy | partial | `application-types/browser-extensions-and-plugins.md` |

## Findings that changed the corpus

1. **gtk4-rs MSRV.** `gtk4` 0.11.5 resolves `glib`/`gio` 0.22 and declares Rust
   1.92. A project with `rust-version = "1.85"` still builds on a newer compiler
   but no longer matches its declared minimum. `languages/rust-gui.md` now says
   so.
2. **GTK argument parsing.** `gtk::Application::run()` parses `argv`; a custom
   `--smoke` flag fails with `Unknown option --smoke`. The page now documents
   `run_with_args`.
3. **`Display::name()`.** gtk4-rs 0.11 returns `GString`, not `Option<GString>`.
   The evaluation code was corrected; this is an API-shape change that a
   copy-from-memory example would miss.
4. **AppStream console applications.** A `console-application` component needs
   `<provides><binary>…</binary></provides>`, and a first description paragraph
   that is long enough. `linux/packaging.md` gained a console example.
5. **Validator exit codes.** `appstreamcli validate` returned 3 for warnings, not
   0. CI notes now explain that warnings must be fixed or explicitly tolerated.
6. **Go patch level.** The 2026-12-04 ledger recorded 1.27.1; 1.27.2, 1.27.3 and
   1.27.4 (2026-11-10) exist. The ledger records the correction and the release
   dates.
7. **Flatpak runtime.** Flathub lists GNOME runtimes 49, 50 and 51, so the page's
   `'49'` pin is valid but not the newest. A real Flatpak build remains blocked
   by the missing builder and SDK.
8. **CPython extension module initializer.** A positional `PyModuleDef` without
   the trailing `m_slots`/`m_traverse`/`m_clear`/`m_free` fields triggers
   `-Wmissing-field-initializers` under `-Werror`. The tested extension now
   initializes all fields explicitly.
9. **Bash completion test.** `complete -p` prints the registered function, not
   the completion word list; a test must source the script and check the
   function registration, then test behaviour separately.

## Phase 4 lab evidence (2026-12-05)

`scripts/run-labs.mjs` ran the Phase 4 application labs on the same host:
**19 labs, 12 verified, 7 partial, 0 failed, 0 blocked, 74 passing steps**. The
full table, commands and per-lab limitations are in `labs/README.md`; the
machine-readable record is `labs/results.json` and each transcript is
`labs/logs/<id>.log`.

| Area | Labs | Result | Observed |
| --- | --- | --- | --- |
| Desktop | rust-linux-desktop, gtk4-c, qt6-desktop, python-desktop, dotnet-desktop | 4 verified, 1 partial | GTK4, Qt 6, PyGObject and Avalonia builds; tests; offscreen/dummy smoke; SQLite and settings; dotnet Windows cross-build unrun |
| Cross-platform | cross-platform-rust | partial | 15 tests and a GTK4 smoke; Windows adapter never compiled |
| Web and API | fullstack-web, rest-api-postgres | 1 verified, 1 partial | HTTP sessions, CSRF, SSE, shutdown; PGlite plans plus a claimed PostgreSQL 17 Docker run |
| Data | database-app | verified | checksummed migrations, FTS5, backup/restore, integrity, query plans |
| Multi-language | python-rust-pyo3, rust-ts-sidecar | 2 verified | PyO3 parity and a measured 4.14 ms vs 29.17 ms; NDJSON protocol and strict TS client |
| Architecture and system | plugin-host, system-monitor | 2 verified | C ABI version/permission rejection under ASan; `/proc` sampling and signals |
| Media and graphics | media-pipeline, game-sdl2, gpu-render | 2 verified, 1 partial | FFmpeg/GStreamer outputs probed; fixed-step replay and save checks; 51 EGL/GLES assertions on a surfaceless context |
| Mobile, Windows, extension | mobile-android, windows-win32, browser-extension | 3 partial | 169 static Android checks; MinGW build and Wine self-test; 24 MV3 policy tests |

Findings that changed the corpus while building the labs:

1. **Android local version was not a server base.** `NoteRepository.save`
   incremented `version` locally, so a stale edit could claim a server version it
   had never seen and evade the conditional push. The field now stays at the
   last server version, and the static gate rejects the old pattern.
2. **Android note and outbox writes were not atomic.** The repository claimed a
   single transaction but issued two sequential writes. `AppContainer` now
   supplies Room's `withTransaction`.
3. **Android catalog drift.** `debugImplementation(libs.androidx.compose.ui.tooling)`
   referenced an alias the version catalog did not declare; the gate caught it.
4. **Android tests bound the wrong constructor parameter.** `now` was declared
   after the transaction runner, so the six `NoteRepository(...) { now }` test
   calls supplied the transaction lambda instead of the clock; the transaction
   block never ran and the assertions would fail. `now` is now last, and the gate
   asserts the parameter order, the trailing-lambda call sites and the
   cross-package `toEntity` import.
5. **GPU fallback unexercised.** The surfaceless EGL path succeeded on the
   NVIDIA driver, so the pbuffer fallback is implemented but untested; the pixel
   digest is driver-specific and the tests assert structural tolerances.

## Phase 5 repository-engineering labs

Latest full-suite run: 2026-12-05, 31 labs, 22 verified, 9 partial, 0 failed or
blocked, 104 passing steps on the host above. The Phase 4 subset is unchanged:
19 labs, 12 verified, 7 partial, 74 steps. The twelve new labs are:

| Lab | Executed | Result | Pages informed |
| --- | --- | --- | --- |
| `repo-archaeology` | Python AST import graph, Tarjan cycles, entry points, dead modules, risk scores over a 17-file fixture, 29 assertions | verified | `engineering/repository-analysis.md` |
| `bug-bisect-trace` | Eight-revision bisect, JSONL request tracing across three modules, 33 assertions | verified | `engineering/repository-analysis.md`, `advanced/debugging.md` |
| `legacy-modernization` | 300-invoice and 6-case HTTP parity, legacy/modern adapters, cutover and rollback, 15 tests / 1,736 assertions | verified | `engineering/legacy-modernization.md` |
| `mutation-regression` | 25 AST mutants, strong/weak suites, score gate, 24 tests | verified | `engineering/testing-architecture.md` |
| `schema-migration` | Expand/contract, checksummed phases, resumable backfill, integrity and rollback on SQLite, 22 tests | verified | `engineering/schema-migrations.md` |
| `job-system` | SQLite lease recovery, retries, dead-letter, idempotent effects, 21 tests | verified | `engineering/service-architecture.md` |
| `api-evolution` | v1/v2 compatibility, cursors, idempotency, ETag, problem+json and deprecation headers, 19 tests | verified | `engineering/api-evolution.md` |
| `dependency-audit` | Transitive advisory paths, fixed-version false positive, licence gate, SBOM, upgrade plan, 15 tests | verified | `engineering/dependency-engineering.md` |
| `performance-memory` | Median-of-five benchmark (output parity, regression budget), tracemalloc leak attribution, bounded cache | verified | `engineering/performance-engineering.md` |
| `concurrency-deadlock` | Barrier-controlled deadlock with thread-stack evidence, lock-order fix, lost-update race | verified | `engineering/concurrency-memory.md` |
| `ci-release` | Local fail-fast matrix, cache, reproducible artifact, blue/green and failed-canary rollback | partial | `engineering/ci-cd-release.md` |
| `observability` | JSON logs/redaction, counters/histograms, traceparent propagation, health and SLO math | partial | `engineering/observability-reliability.md` |

The two partials name their boundaries: `ci-release` uses a local runner and a
simulated deployment, not a hosted CI provider, registry or real traffic;
`observability` is an in-process pipeline, not a collector, exporter, trace
store or alerting stack. No Phase 5 lab has a native compile step, so the
`compiled` evidence column is zero rather than inferred from Python bytecode.

## Phase 16: project lifecycle

| Lab | What actually ran | Result | Reference |
| --- | --- | --- | --- |
| `project-requirements-and-planning` | Specification validation, decomposition, dependency order, critical path, milestones, risks and plan diff | verified | `project-lifecycle/project-planning.md` |
| `repository-and-issue-management` | Real temporary Git init, branch, merge, conflict, resolution and tag; triage, blockers, assignment and review | verified | `project-lifecycle/repository-and-issues.md` |
| `long-running-project-execution` | SQLite task state, evidence-gated completion, checkpoint tamper/truncation, `SIGKILL`, fresh-process resume | verified | `project-lifecycle/autonomous-execution.md` |
| `local-cicd-engineering` | Two local pipelines, compile/test/analyse/security, cache, retries, approval, two-build reproducibility | verified | `project-lifecycle/cicd-engineering.md` |
| `release-and-artifact-management` | SemVer, deterministic archive, OpenSSL signature, SBOM, install, upgrade, rejected upgrade and rollback | verified | `project-lifecycle/release-engineering.md` |
| `linux-deployment-and-rollback` | Blue/green, canary, rolling replicas, SQLite migration restore, config rollback and restart | verified | `project-lifecycle/deployment-and-operations.md` |
| `observability-and-operations` | Logs, metrics, traces, SLI/SLO, error budget, killed service, alerts, incident and dashboard | verified | `project-lifecycle/observability-and-operations.md` |
| `maintenance-and-dependency-lifecycle` | Pinned inventory, advisory evidence, licences, abandonment, failed and successful upgrade | verified | `project-lifecycle/maintenance-and-dependencies.md` |

The execution lab's evidence contains the killed worker's negative return code and the
second process's final state. The release and deployment labs record the failed
upgrade, rollback, migration restore and configuration rollback. The integrated
`project-operations-center` passes 44 HTTP/API checks, installs from a reproducible
package and restores a backup. The browser UI was manually inspected in Chromium;
it was not tested across browsers, viewports or assistive technologies.

Hosted CI, production deployment, native Windows/macOS/Android execution, a live
advisory feed, independently trusted signing and model-generated plans were not
executed. They appear as unavailable or documented tasks in the Phase 16 capability
matrix, never as verified rows.

## What the evidence does not cover

- Windows code was cross-compiled and run under Wine, not on Windows. MSVC,
  WinUI, Windows SDK headers, Authenticode and installer behaviour are unproven.
- The Android lab validates source, manifest, schemas and policy only; there is
  no SDK, Gradle build, emulator or device, and its eight JVM tests and
  instrumented migration test were never run.
- No browser loaded the Manifest V3 extension; its 24 tests exercise a validator,
  not the service-worker lifecycle or a real permission prompt.
- The GPU lab rendered a single 256x256 surfaceless frame on an NVIDIA driver;
  there was no window, swapchain, vsync, profiler or second GPU vendor.
- Apple, IBM i, z/OS, SAP, Salesforce, MUMPS, OpenEdge, PowerBuilder and CFML
  were not available; their new references are researched only.
- CUDA/HIP/SYCL kernels were not executed on GPU hardware; shader sources were
  not compiled or rendered.
- The browser extension was statically validated, not loaded in Chromium or
  Firefox; service-worker lifecycle and native messaging are unproven.
- The Flatpak manifest was checked structurally; no SDK build or sandbox run.
- The web case checks headers and server behaviour, not browser rendering, CSP
  enforcement or assistive technology.
- GUI cases ran under headless Weston; no human visual review, GPU path or
  screen-reader test.
- macOS, iOS, BSD and embedded targets were not available.
- The routing check verifies the table and page content, not an agent's actual
  file selection.

## How to add a case

1. Create `evaluations/harness/cases/<number>-<id>/` with real source and a
   `case.json`.
2. Add each command as a step with an observable expectation; include a failing
   path (bad input, missing file, rejected ABI) where one exists.
3. Run `node scripts/run-evals.mjs --filter=<id>` and read the log.
4. Fix the code or the reference, not the assertion. If the environment cannot
   run part of the task, set `partial: true` and write the limitation.
5. Add the result to this ledger and regenerate `DASHBOARD.md`.
