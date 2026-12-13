---
title: "Advanced engineering: the Phase 4 knowledge layer"
topic: "engineering/advanced/index"
scope: "How to use the advanced references, what coverage levels mean, and which page owns which production concern"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://skill-creator.app/
related:
  - reports/phase-4-capability-matrix.md
  - reports/phase-4-advanced-audit.md
  - evaluations/phase-4/suite.md
  - SKILL.md
---

# Advanced engineering layer

Phase 3 answers "which technology, and how do I get a project working?".
This layer answers "how does it behave in production, how do I prove it, and
what breaks first?". It is deliberately narrower and deeper: fewer topics, more
mechanism, measurement and failure diagnosis.

Read the Phase 3 page first when the task is setup, selection or a first build.
Read an advanced page when the task involves load, concurrency, memory,
interoperability, architecture, security boundaries, packaging or a defect that
survives a rebuild.

## Coverage levels

| Level | Name | The page can support | Typical artefact |
| --- | --- | --- | --- |
| 1 | Catalog | Naming, ecosystem, platforms, compiler/runtime, official docs | Index row |
| 2 | Practical | Project layout, dependencies, build, test, debug, package | Working sample |
| 3 | Advanced | Concurrency, performance, memory, security, interop, production operation | Mechanism + procedure |
| 4 | Specialist | Runtime/compiler internals, codegen, advanced optimisation, low-level integration | Internals model + measurement |

Every advanced page states the level it supports. The authoritative per-language
record, including what changed in Phase 4, is
`reports/phase-4-capability-matrix.md`. A language at Level 3 does not mean every
subtopic is covered; the matrix names the strongest page and the remaining gap.

## How to read this layer

1. Start from the task, not the language.
2. Read the owning page's "When to use this page" and "Failure modes".
3. Prefer the decision table over the prose when choosing a design.
4. Run the verification section before claiming the design works.
5. If the page and the checked-out code disagree, the code wins; record the
   discrepancy instead of forcing the page's model onto the project.

Do not apply a pattern because it appears here. Each architecture and technique
page includes "when not to use it"; that section is as important as the
mechanics.

## Route by task

| Task | Page | Read next when |
| --- | --- | --- |
| Advanced Rust: lifetimes, traits, async internals, unsafe, FFI, plugins | `references/languages/rust/advanced-rust.md` | The task crosses into C++ ABI or a mixed-language build |
| C/C++ memory model, allocators, coroutines, ABI, sanitizers at scale | `references/languages/cpp/advanced-c-cpp.md` | The boundary is Rust or .NET |
| CLR, GC, JIT, Native AOT, source generators, P/Invoke, ASP.NET Core internals | `references/languages/csharp/advanced-dotnet.md` | The UI is WPF/WinUI/Avalonia |
| CPython internals, GIL/free-threading, asyncio, Cython/PyO3, profiling | `references/languages/python/advanced-python.md` | The extension is written in Rust or C++ |
| JVM bytecode, JIT, GC tuning, virtual threads, GraalVM, JavaFX/Android | `references/languages/families/advanced-java-kotlin.md` | The app is Android-first |
| V8, event loop, workers, shared memory, advanced TypeScript, frontend/backend architecture | `references/languages/families/advanced-javascript-typescript.md` | The frontend is React/Next-specific |
| Go scheduler, GC, escape analysis, pprof, backpressure, service patterns | `references/languages/go/advanced-go.md` | The service is distributed |
| Swift, Zig, Nim, Dart, Haskell, Elixir/Erlang, PHP, Ruby, Julia at depth | `references/languages/families/advanced-other-languages.md` | A specific runtime page is needed |
| Choose and implement an application architecture | `references/engineering/architecture/advanced-architecture.md` | The change is a migration |
| Combine languages: C ABI, PyO3, UniFFI, JNI, P/Invoke, WASM, sidecars | `references/languages/families/advanced-multi-language.md` | The boundary is a plugin |
| Multi-window desktop architecture, state, settings, tray, portals, packaging | `references/application-types/desktop/advanced-desktop.md` | The target is one OS |
| Linux desktop integration: Wayland, X11, D-Bus, portals, KDE/GNOME, audio, GPU | `references/platforms/linux/advanced-linux-integration.md` | Packaging is the next step |
| Windows integration: Win32, COM, shell, registry, services, named pipes, MSIX | `references/platforms/windows/advanced-windows-integration.md` | The app also ships on Linux |
| Full-stack web: rendering, hydration, contracts, auth, queues, caching, observability | `references/application-types/web/advanced-web.md` | The stack is mobile |
| Mobile architecture: lifecycle, navigation, offline, native modules, release | `references/application-types/mobile/advanced-mobile.md` | The shared logic is Kotlin Multiplatform |
| Database architecture: planners, isolation, replication, CDC, vector/time-series | `references/engineering/databases/advanced-databases.md` | The workload is analytical |
| Networking and distributed systems: HTTP/2/3, QUIC, resilience, consensus | `references/engineering/networking/advanced-networking.md` | The failure is in the database |
| GPU pipelines, shaders, compute, frame pacing, profiling | `references/application-types/games/advanced-graphics.md` | The workload is video |
| FFmpeg/GStreamer, containers, codecs, hardware acceleration, real-time media | `references/application-types/media/advanced-multimedia.md` | The app is a player or editor |
| Plugin architectures across native, WASM and script hosts | `references/application-types/plugins/advanced-plugins.md` | The host is a browser or IDE |
| Threat modelling through secure architecture, supply chain, updates | `references/engineering/security/advanced-security.md` | The defect is a memory-safety bug |
| CPU/GPU/heap profiling, startup, binary size, regression detection | `references/engineering/performance/advanced-performance.md` | The bug is a hang or crash |
| Systematic debugging of races, deadlocks, UB, ABI and dependency failures | `references/engineering/debugging/advanced-debugging.md` | The fix needs a release pipeline |
| Workspaces, monorepos, reproducible builds, cross toolchains, signing, rollback | `references/engineering/deployment/advanced-build-release.md` | The code is legacy |
| Legacy maintenance, framework upgrades, language and data migration | `references/engineering/architecture/advanced-modernization.md` | The target architecture is unsettled |

## Page inventory

| Page | Owns | Level |
| --- | --- | --- |
| `advanced/rust.md` | Rust production engineering and runtime-boundary work | 4 |
| `advanced/c-cpp.md` | C and C++ memory, ABI, build and sanitizer engineering | 4 |
| `advanced/dotnet.md` | .NET runtime, hosting, interop and deployment | 4 |
| `advanced/python.md` | CPython, concurrency, native extensions and performance | 4 |
| `advanced/java-kotlin.md` | JVM/Kotlin runtime and application engineering | 4 |
| `advanced/javascript-typescript.md` | JS runtime, TypeScript design and full-stack architecture | 4 |
| `advanced/go.md` | Go runtime, services and production diagnostics | 4 |
| `advanced/other-languages.md` | Swift, Zig, Nim, Dart, Haskell, BEAM, PHP, Ruby, Julia | 3 |
| `advanced/architecture.md` | Pattern mechanics, selection, migration, testing | 3 |
| `advanced/multi-language.md` | Cross-language ownership, ABIs, builds, debugging | 4 |
| `advanced/desktop.md` | Desktop application architecture across toolkits | 3 |
| `advanced/linux-integration.md` | Wayland/X11, D-Bus, portals, KDE/GNOME, audio, GPU | 4 |
| `advanced/windows-integration.md` | Win32, COM, shell, services, security boundaries | 4 |
| `advanced/web.md` | Full-stack rendering, contracts, auth, data flow, operations | 4 |
| `advanced/mobile.md` | Mobile architecture, offline, native modules, release | 3 |
| `advanced/databases.md` | Storage engines, planning, isolation, distribution | 4 |
| `advanced/networking.md` | Protocol behaviour, resilience, distribution | 4 |
| `advanced/graphics.md` | GPU pipelines, synchronisation, profiling | 4 |
| `advanced/multimedia.md` | Media pipelines and real-time processing | 3 |
| `advanced/plugins.md` | Extension ABI, lifecycle, permissions, sandboxing | 4 |
| `advanced/security.md` | Secure architecture, supply chain, signing, updates | 4 |
| `advanced/performance.md` | Measurement and optimisation methodology | 4 |
| `advanced/debugging.md` | Complex defect investigation and root cause | 4 |
| `advanced/build-release.md` | Reproducible builds, cross toolchains, release systems | 4 |
| `advanced/modernization.md` | Safe change in existing systems | 3 |

## Ownership boundaries

These pages do not repeat Phase 3. They link to it:

- Toolchain installation and first project: `references/languages/*`.
- Platform facts and packaging formats: `references/platforms/*`,
  `references/platforms/linux/packaging.md`, `references/platforms/windows/packaging-distribution.md`.
- API and database basics: `references/backend/*`, `references/data/*`.
- Test strategy and evidence rules: `references/engineering/testing/testing.md`,
  `references/engineering/method/evidence-and-reporting.md`.

The advanced page owns the production consequence: what changes at scale, which
invariant fails, how to observe it and what to do about it.

## Evidence policy

Advanced material is dangerous when it reads like certainty. Each page therefore:

- distinguishes documented mechanism from measured behaviour on this host;
- names the command that verifies a version-sensitive claim;
- marks platform-specific claims that were not executed;
- links to a lab when a complete implementation exists.

The labs under `labs/` are the executable part of this layer. A lab is evidence
only for the steps recorded in its `lab.json` and result file; a page that cites
a lab must not claim more than the lab's recorded limitations allow.

## What this layer refuses to do

- Recommend a complex architecture without a stated constraint that requires it.
- Present a benchmark number without workload, baseline, environment and variance.
- Treat a successful compile or cross-build as a successful run.
- Hide a platform gap behind "should work".
- Replace the project's existing patterns during an unrelated change.
