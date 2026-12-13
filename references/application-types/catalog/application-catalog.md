---
title: "Application catalog: choosing the shape of the software before the stack"
topic: "application-types/catalog/application-catalog"
scope: "How each major application category differs in runtime surface, lifecycle, architecture, platform APIs, packaging and testing, with a decision matrix into the deep references"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://developer.android.com/guide
  - https://developer.apple.com/documentation/
  - https://learn.microsoft.com/windows/apps/
  - https://docs.gtk.org/
  - https://doc.qt.io/
  - https://developer.mozilla.org/en-US/docs/Web
  - https://www.rfc-editor.org/rfc/rfc6455
  - https://www.w3.org/TR/webrtc/
related:
  - references/platforms/linux/desktop-frameworks.md
  - references/platforms/windows/application-frameworks.md
  - references/application-types/mobile/mobile.md
---

# Application catalog

An application category is not a language or a framework. It is a combination of
runtime surface, lifecycle, trust boundary, distribution channel and failure
cost. A web dashboard, a CLI installer and a video editor can all be written in
Rust; they still need different architectures, packaging and tests.

Use this page to choose the shape first, then follow the linked deep reference
for toolkit and API details. The catalogue deliberately does not repeat those
pages.

## Contents

- When to use this page
- Six properties that decide the shape
- Decision matrix
- Native desktop, mobile and web
- CLI, services and games
- Extensions, data and developer tools
- Communication, synchronization and real-time applications
- Media, embedded and AI applications
- Project shape, testing and failure modes
- Verification and sources

## When to use this page

- The request names a product ("a note-taking app", "a device monitor") but not
  a platform or stack.
- Deciding between desktop, web, mobile, CLI or a service for the same feature.
- Estimating the work that is not code: signing, updates, sandboxing, sync.
- Reviewing whether a proposed framework fits the application's lifecycle.
- Explaining why a technically possible stack is a poor product choice.

Read `references/engineering/method/architecture-selection.md` for boundaries and
`references/platforms/cross-platform/strategy-and-abstraction.md` for shared-logic design.

## The six properties that decide the shape

| Property | Why it changes the design |
| --- | --- |
| Runtime surface | Browser tab, native window, terminal, daemon, background service or device firmware |
| Lifecycle | User-launched, always-on service, event-triggered function or OS-managed background task |
| Trust boundary | Untrusted documents, network peers, plugins, privileged helpers or extension stores |
| State ownership | Local files, embedded database, server database, sync replica or ephemeral memory |
| Distribution | Store, package repository, installer, container image, static host or app bundle |
| Failure cost | A lost frame, a dropped transaction, a bricked device or a security breach |

The same code can be correct in one row and wrong in another. A desktop editor
can tolerate an unresponsive second; a real-time audio host cannot.

## Decision matrix

Default stacks are starting points, not endorsements. Deep references carry the
trade-offs and platform gaps.

| Application type | Usual runtime | Reasonable default | Deep reference |
| --- | --- | --- | --- |
| GNOME-style Linux desktop | Native window, Wayland/X11 | GTK4 + libadwaita (C, Rust, Python, Vala) | `references/platforms/linux/desktop-frameworks.md` |
| KDE-style Linux desktop | Native window | Qt 6 Widgets or Qt Quick/Kirigami | `references/platforms/linux/desktop-frameworks.md` |
| Cross-platform desktop | Native window | Qt, Flutter, Tauri, Avalonia or Electron | `references/platforms/cross-platform/strategy-and-abstraction.md` |
| Windows-first desktop | Native window | WPF/WinUI 3 for .NET shops; Win32/Qt for native | `references/platforms/windows/application-frameworks.md` |
| Android app | Managed app process | Kotlin + Jetpack Compose; Java Views for legacy | `references/application-types/mobile/android.md` |
| Apple app | Managed app process | SwiftUI; UIKit/AppKit where required | `references/application-types/mobile/apple.md` |
| Cross-platform mobile | Managed app process | Flutter, React Native or Kotlin Multiplatform | `references/application-types/mobile/mobile.md` |
| Single-page web app | Browser tab | React/Vue/Svelte plus a typed API | `references/application-types/web/frontend.md` |
| Server-rendered web app | Server + browser | Next.js/Nuxt/Remix/Astro or Rails/Django/Laravel | `references/application-types/web/frameworks.md` |
| Static site | CDN + browser | Astro, Eleventy, Hugo or plain HTML | `references/application-types/web/frontend.md` |
| PWA | Browser + service worker | Web app with offline cache and install metadata | `references/application-types/web/frontend.md` |
| WebAssembly app | Browser or WASI runtime | Rust/C++/Zig compiled to WASM | `references/languages/families/html-css-wasm.md` |
| CLI tool | Terminal | Rust, Go or Python for reach; C/C++ for tiny deps | `references/application-types/cli/cli-applications.md` |
| REST/GraphQL/gRPC service | Server process | The team's existing language and framework | `references/application-types/web/backend.md` |
| Serverless function | Event-triggered | Small handler with managed storage and queues | `references/platforms/embedded-cloud/embedded-and-cloud.md` |
| Game | Real-time loop | Godot/Unity/Unreal, or Bevy/SDL/raylib for custom | `references/application-types/games/game-development.md` |
| Browser extension | Browser process + content scripts | WebExtensions Manifest V3 | `references/application-types/plugins/browser-extensions-and-plugins.md` |
| IDE/editor extension | Host editor process | VS Code extension API or JetBrains plugin SDK | `references/application-types/plugins/browser-extensions-and-plugins.md` |
| Database tool | Desktop or web client | Native shell plus a typed driver; never string-built SQL | `references/engineering/databases/databases.md` |
| Productivity app | Desktop/mobile/web | Local-first store plus optional sync | `references/engineering/design/ui-ux.md` |
| Media player/editor | Native window + GPU/audio | GStreamer/FFmpeg or platform media stack | `references/application-types/media/media-and-system-applications.md` |
| File manager | Native window + OS APIs | Toolkit plus GIO/GVfs or Win32 shell APIs | `references/application-types/media/media-and-system-applications.md` |
| System monitor | Daemon + UI | `/proc`, cgroups, eBPF; UI polls a compact model | `references/application-types/media/media-and-system-applications.md` |
| Security tool | Privileged helper + UI/CLI | Least privilege, explicit policy, audit trail | `references/engineering/security/quality-security.md` |
| Emulator/virtualization | Native + kernel interfaces | KVM/QEMU/libvirt, Hyper-V or platform hypervisor | `references/application-types/media/media-and-system-applications.md` |
| Networking tool | CLI/daemon/UI | OS sockets plus a testable protocol core | `references/application-types/backend-services/apis-and-networking.md` |
| Embedded/IoT device | Firmware/RTOS/Linux | C/C++/Rust plus a constrained runtime | `references/languages/families/embedded-hardware.md` |
| AI-powered app | Any surface + model runtime | Separate model service or on-device runtime | `references/engineering/ai/ml-and-inference.md` |

## Native desktop applications

The hard parts are window-system integration, accessibility, packaging and
updates, not drawing a button. A native app owns a process, may own files and
must behave when the display server, theme, locale or DPI changes.

Choose native widgets when platform fidelity and assistive technology matter.
Choose a webview shell when the team's strength is web UI and the product can
accept a larger runtime and a less native feel. Choose a custom-rendered toolkit
when consistent visuals and animation dominate over native controls.

Architecture that survives: a UI-independent application core, a narrow platform
adapter (files, notifications, dialogs, clipboard, secrets), and a presentation
layer that can be replaced. Keep document state serialisable and undoable; keep
OS handles out of the domain model.

Desktop delivery includes a signed bundle or installer, desktop entry or Start
menu entry, icons, file associations, an update channel and a clean uninstall.
Test on a machine without the development toolchain. For Linux specifics read
`references/platforms/linux/desktop-frameworks.md` and
`references/platforms/linux/desktop-integration.md`; for Windows read
`references/platforms/windows/application-frameworks.md` and
`references/platforms/windows/packaging-distribution.md`.

## Mobile applications

Mobile adds OS-managed lifecycle, constrained background execution, permission
prompts, store review, device fragmentation and battery/network limits. The
default architecture is a UI layer over a testable domain core, with a repository
boundary around storage and network.

Treat offline, sync conflict resolution and migration as product features, not
edge cases. A local database without a migration path becomes a data-loss bug on
the first schema change. Test permission denial, low memory, rotation, process
death and upgrade-in-place, not only the happy path.

Android and Apple differ in signing, provisioning, background models and store
rules. Read `references/application-types/mobile/android.md`,
`references/application-types/mobile/apple.md` and `references/application-types/mobile/mobile.md` before choosing a
cross-platform toolkit.

## Web application shapes

"Web app" covers six materially different products:

| Shape | Rendering | Main risk |
| --- | --- | --- |
| SPA | Client-side | Large bundles, weak first paint, auth token handling |
| SSR | Server per request | Cache correctness, hydration mismatch, server cost |
| SSG | Build time | Stale content, rebuild latency |
| PWA | Browser plus service worker | Cache invalidation and offline data conflicts |
| WASM app | Browser/WASI runtime | Binary size, DOM boundary, debugging |
| Browser extension | Browser extension APIs | Permissions, store policy, remote-code bans |

For all of them, define the API contract and error model before the UI. Serve
security headers, validate on the server and keep secrets out of client bundles.
Read `references/application-types/web/frontend.md`, `references/application-types/web/backend.md` and
`references/application-types/web/frameworks.md`.

### Real-time web

A real-time web application holds a persistent connection for presence, chat,
collaboration, live data or notifications. Choose the transport by direction and
reliability: WebSocket for bidirectional messages, server-sent events for one-way
updates, WebRTC for media and peer data, and ordinary HTTP for state that can be
polled or cached.

Treat connection state as application state, not an implementation detail.
Reconnect with jitter, resume from a cursor, deduplicate messages, enforce
backpressure and authorize every subscription. The browser is not the source of
truth for presence or ordering. Read
`references/application-types/web/real-time-web-applications.md` for the
fan-out, presence, delivery and testing model.

## Command-line applications

A CLI is an API with a terminal attached. Its contract includes exit codes,
stdout/stderr separation, stable flags, machine-readable output, configuration
precedence and behaviour when stdin is not a TTY.

Build the command parser around a typed options struct, keep business logic out
of handlers, and test the binary through its real process boundary. Ship shell
completion and a man page or `--help` that matches the implementation. Read
`references/application-types/cli/cli-applications.md`.

## Server, cloud and serverless applications

Services add concurrency, persistence, deployment and operations. Choose a
monolith until independent scaling, team ownership or failure isolation forces
a split. Keep request handlers thin, transactions explicit and observability
built in from the first endpoint.

Serverless shifts the constraint to cold starts, execution limits, event
semantics and managed-service coupling. Design idempotent handlers and assume
retries. Read `references/application-types/web/backend.md`,
`references/application-types/backend-services/apis-and-networking.md`,
`references/application-types/backend-services/distributed-systems.md` and
`references/platforms/embedded-cloud/embedded-and-cloud.md`.

## Games

Games are real-time systems: a frame budget, deterministic update order, asset
pipelines, input latency and platform certification. The engine choice is mostly
about content workflow and target platforms, not raw language speed.

Start with an engine unless the game mechanic depends on a custom renderer or
simulation. Separate simulation from rendering early, because replay, tests and
networking all depend on it. Read `references/application-types/games/game-development.md`,
`references/application-types/games/graphics-apis.md` and
`references/application-types/media/media-and-system-applications.md` for audio and
video pipeline concerns.

## Extensions and plugins

Extensions run inside someone else's process, release cycle and security model.
The host owns the UI and permissions; the extension owns only what the manifest
or plugin contract grants. Treat every extension as untrusted code.

Browser extensions, editor extensions, IDE plugins, native-messaging hosts and
in-process plugin ABIs have different packaging but the same rules: minimal
permissions, explicit versioning, no silent remote code, clean uninstall and a
test matrix against supported host versions. Read
`references/application-types/plugins/browser-extensions-and-plugins.md` and
`references/engineering/security/quality-security.md`.

## Data, productivity and developer tools

Database clients, note apps, task managers and IDEs share a need for reliable
local state, fast search, undo and import/export. A local-first design keeps the
primary copy on the device and syncs changes as a separate, observable process.

Use an embedded database with migrations rather than ad-hoc JSON for structured
data. Make export a first-class format, because it is the user's exit path and
the migration tool you will need later. For editor and language-tool work read
`references/engineering/tooling/editors-and-toolchains.md`; for storage read
`references/engineering/databases/databases.md`.

## Communication and synchronization applications

Communication products combine message delivery, presence, identity, history,
moderation and often calling. The hard parts are not the chat bubble: they are
ordering, offline delivery, multi-device state, abuse controls, notification
fan-out and retention. A federated or end-to-end-encrypted design changes the
threat model and the amount of server-side metadata you can keep.

Synchronization tools make a local copy usable while disconnected and reconcile
it later. Define the consistency model before the protocol: last-writer-wins is
simple but loses concurrent edits; CRDTs converge without a coordinator but need
garbage collection and careful schema design. Sync is a separate observable
subsystem with its own logs, retries, conflict records and recovery path.

Read `references/application-types/communication/communication-applications.md`
and `references/application-types/synchronization/synchronization-tools.md`.

## Media, system and infrastructure applications

Media apps care about clocks, codecs, colour and real-time audio. System tools
care about privileged access, stable sampling and not becoming the outage they
are diagnosing. Emulators and hypervisors care about isolation, device models
and snapshots. These are covered together in
`references/application-types/media/media-and-system-applications.md`.

## Embedded and IoT applications

Embedded products add hardware uncertainty, limited memory, real-time deadlines,
power budgets and field updates. The application and the firmware may be the
same binary. Define the hardware abstraction boundary and the update/rollback
story before writing product logic.

Test on the target board, not only a host simulator. A successful cross-compile
proves the toolchain works, not that timing, peripherals or power behaviour are
correct. Read `references/application-types/embedded/embedded-applications.md`,
`references/languages/families/embedded-hardware.md` and
`references/platforms/embedded-cloud/embedded-and-cloud.md`.

## AI-powered applications

An AI feature is a distributed system with a probabilistic component. The model
is only one part: retrieval, prompt construction, tool calls, evaluation,
latency, cost, privacy and fallback behaviour determine whether the product is
usable.

Keep model calls behind a service boundary, log inputs and outputs under a
privacy policy, evaluate against a fixed dataset, and always provide a
non-model path for critical actions. Read `references/engineering/ai/ml-and-inference.md`
and `references/engineering/security/quality-security.md`.

## Project shape by category

| Category | Repository starting point |
| --- | --- |
| Desktop | `src/` core, `src/platform/`, `ui/`, `packaging/`, `tests/` |
| Mobile | app module, shared/domain module, platform modules, store metadata |
| Web | `app/` or `src/`, server routes, shared schema, migrations, e2e tests |
| CLI | `src/` library plus thin `main`, `tests/cli`, completions, man page |
| Service | handlers, domain, storage adapter, migrations, ops config, contract tests |
| Game | simulation, rendering, content pipeline, platform layer, tools |
| Extension | manifest, background, content/UI, shared messaging schema, icons |
| Embedded | board support, drivers, application, bootloader/update, host tests |

## Testing by application type

| Type | Minimum meaningful checks |
| --- | --- |
| Desktop | Core tests, UI smoke on each target, packaging install/launch/uninstall |
| Mobile | Unit/UI tests, permission and lifecycle tests, signed release on device |
| Web | Contract tests, accessibility checks, real-browser e2e, CSP/header test |
| CLI | Exit codes, stdout/stderr, stdin/TTY, completion, install from artifact |
| Service | Unit plus integration against real storage, load and failure injection |
| Game | Deterministic simulation tests, frame-time budget, controller/display matrix |
| Extension | Host-version matrix, permission denial, store-package validation |
| Embedded | Host unit tests, target hardware tests, power/timing, update rollback |

A build is not a test of the application category. The category-specific runtime
and packaging checks are the ones that catch product failures.

## Failure modes

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| Demo works, installed app fails | Missing runtime, path or permission assumption | Test the packaged artifact on a clean machine |
| UI freezes under load | Work on the UI thread | Move I/O and CPU work behind an async boundary |
| Mobile app loses data after update | No schema migration or process-death handling | Version storage and test upgrade paths |
| Web app leaks secrets | Server secret placed in client bundle | Keep secrets server-side and rotate exposed ones |
| CLI breaks scripts | Human output changed or exit code reused | Version machine output; keep exit codes stable |
| Plugin compromises host | Unrestricted in-process extension | Sandbox, version the ABI and validate inputs |
| Monitor causes the incident | Unbounded polling or logging | Sample with limits and back off |
| AI feature regresses silently | No evaluation set | Version prompts/models and gate on evaluations |

## Verification

This page is a selection guide, not an executed test report. Verify a chosen
stack by building the smallest vertical slice of the actual application type,
packaging it, and running the category checks above on the target OS. Documentation
and framework selection do not prove that the product installs, renders, plays
audio, syncs or survives an upgrade.

## Sources

- Android application architecture and platform guides:
  <https://developer.android.com/guide>
- Apple platform documentation: <https://developer.apple.com/documentation/>
- Windows application development: <https://learn.microsoft.com/windows/apps/>
- GTK documentation: <https://docs.gtk.org/>
- Qt documentation: <https://doc.qt.io/>
- MDN web platform documentation:
  <https://developer.mozilla.org/en-US/docs/Web>

## Related

- `references/platforms/linux/desktop-frameworks.md` for Linux toolkit selection.
- `references/platforms/windows/application-frameworks.md` for Windows UI stacks.
- `references/application-types/mobile/mobile.md` for cross-platform mobile trade-offs.
