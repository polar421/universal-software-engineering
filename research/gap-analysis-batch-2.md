---
title: "Gap analysis for batch 2: application and language coverage"
topic: "research/gap-analysis-batch-2"
scope: "Audit of both pillars before batch 2, the 40 selected pages, overlap boundaries and remaining gaps"
status: researched
last_verified: 2026-12-13
confidence: high
sources: []
related:
  - RESEARCH_COVERAGE_MAP.md
  - DASHBOARD.md
  - research/authoring-guide.md
  - research/source-policy.md
---

# Gap analysis for batch 2

This audit starts from the 249-page corpus that batch 1 produced. It covers the
two pillars separately: application engineering and programming-language
documentation. The batch is deliberately smaller than the 40–50 page target only
if a page would repeat an existing canonical page. Here it reaches 40 pages
without a catch-all folder or a second summary of the same mechanism.

The audit read the 249 corpus pages, the language, framework and application
indexes, the category landing pages and the existing architecture, desktop, web,
mobile, game, performance, testing and packaging pages. It did not treat an
index flag as proof of a dedicated page.

## Baseline

| Area | Pages | Folders | Existing depth |
| --- | ---: | ---: | --- |
| Languages | 52 | 24 | 22 dedicated languages, advanced runtime pages for C, C++, C#, Java/Kotlin, Go, JavaScript/TypeScript, Python, Rust, Elixir and Erlang |
| Frameworks | 10 | 10 | React, Vue, Svelte, Next.js, FastAPI, Django, Axum, Spring Boot, Tauri and Flutter |
| Libraries | 10 | 6 ecosystems | Tokio, Serde, SQLx, Pydantic, SQLAlchemy, React Query, Three.js, OpenCV, .NET and JVM collections |
| Platforms | 42 | 7 | Linux, Windows, macOS, BSD/ChromeOS, embedded/cloud, WSL/containers, cross-platform |
| Application types | 28 | 15 | Desktop, web, mobile, games, media, CLI, plugins, Discord, mods, developer tools, database apps, automation, GraphQL |
| Engineering | 107 | 23 | Architecture, requirements, repository work, delivery, security, data, networking, testing, debugging, performance and operations |
| **Corpus** | **249** | **45** | Plus 8 navigation pages and 257 Markdown files |

## Pillar 1: application engineering

The application pillar is not thin. The existing corpus already owns:

- Requirements and acceptance criteria in
  `engineering/autonomy/requirements-and-planning.md`.
- Architecture selection, patterns and migrations in
  `engineering/method/architecture-selection.md` and
  `engineering/architecture/advanced-architecture.md`.
- Desktop application lifecycle, windows, state, settings and packaging in
  `application-types/desktop/advanced-desktop.md`.
- Full-stack web rendering, auth, caching, background work and deployment in
  `application-types/web/advanced-web.md`.
- Mobile lifecycle, offline data, permissions, notifications and release in
  `application-types/mobile/advanced-mobile.md`.
- Game loop, physics, content, multiplayer, engines and packaging in
  `application-types/games/game-development.md`.
- UI/UX, design systems, accessibility and platform conventions in
  `engineering/design/ui-ux.md` and `engineering/design/accessibility-i18n.md`.
- Data, migrations, backups and distributed databases in the database pages.
- Reliability, security, performance, testing and packaging across the
  engineering, production and platform pages.

Adding one page for every heading in the request would duplicate those pages.
The batch therefore adds only eight application pages where the corpus has no
canonical owner or has only a narrow section:

| Gap | Current state | Batch page |
| --- | --- | --- |
| Communication products | No page owns chat, email, presence, delivery state, voice/video or moderation | `application-types/communication/communication-applications.md` |
| Synchronization products | Offline sync is a section, not a product guide for file sync, backup and restore | `application-types/synchronization/synchronization-tools.md` |
| Embedded applications | Platform and language pages cover firmware building, not the application lifecycle | `application-types/embedded/embedded-applications.md` |
| Real-time web | Web page compares WebSocket/SSE but does not own presence, fan-out and resume | `application-types/web/real-time-web-applications.md` |
| Cross-application lifecycle | Desktop and mobile pages own their platforms; no page compares startup, suspend, update and recovery | `engineering/architecture/application-lifecycle.md` |
| Configuration and secrets | Desktop settings, web env and deployment config exist separately; no cross-application schema and rotation guide | `engineering/design/application-configuration-and-secrets.md` |
| State management | UI, server and mobile pages mention state; no page owns the ownership and persistence decision | `engineering/design/application-state-management.md` |
| Caching | Web and performance pages cover parts; no page owns cache layers, keys and invalidation across app types | `engineering/performance/application-caching.md` |

These pages must link to the existing owner for platform mechanics. They own the
cross-cutting decision, not a second desktop, web or mobile guide.

## Pillar 2: programming languages

The language pillar has two different gaps: missing languages and missing
implementation depth.

### Missing dedicated languages

The live index has 153 languages, but eight important languages still point to
family pages. Six are priority gaps and two are named in the current brief:

- Haskell
- OCaml
- F#
- R
- Nim
- Crystal
- PowerShell
- Assembly

Each gets a directly named folder under `references/languages/`. No folder named
`other-languages` is created. The family pages keep comparison material and gain
a canonical pointer, not a duplicate tutorial.

### Missing implementation depth

The existing advanced pages cover C, C++, C#, Java/Kotlin, Go, JavaScript,
TypeScript, Python, Rust, Elixir and Erlang. They do not cover the runtime or
compiler boundary for eight languages with dedicated pages:

| Language | Missing depth | Batch page |
| --- | --- | --- |
| Swift | SIL, ARC, witness tables, ABI stability and native interop | `languages/swift/swift-runtime-and-abi.md` |
| Kotlin | FIR/IR, lowering, inline/value classes and compiler plugins | `languages/kotlin/kotlin-compiler-and-ir.md` |
| Ruby | YARV, MRI GC, GVL, fibers and C extensions | `languages/ruby/ruby-vm-and-gc.md` |
| PHP | Zend engine, request lifecycle, OPcache/JIT and extensions | `languages/php/php-engine-and-opcache.md` |
| Dart | Kernel, JIT/AOT, isolates, GC, FFI and tree shaking | `languages/dart/dart-vm-and-compiler.md` |
| Lua | Bytecode, values, GC, coroutines, C API and LuaJIT | `languages/lua/lua-vm-and-gc.md` |
| Scala | Typer, givens, erasure, TASTy, macros and incremental builds | `languages/scala/scala-compiler-and-tasty.md` |
| Julia | Inference, dispatch, LLVM, specialization, precompilation and GC | `languages/julia/julia-compiler-and-runtime.md` |

## Frameworks and libraries: bridges

Eight framework pages fill the largest grouped gaps:

- Angular
- NestJS
- ASP.NET Core
- Laravel
- Electron
- Qt 6
- Godot 4
- Unity

Eight library pages fill the most common application-facing library gaps:

- NumPy
- Pandas
- OpenSSL
- SDL2
- Zod
- HTTPX
- reqwest
- Entity Framework Core

These pages are bridges. They explain architecture, lifecycle, failure modes and
integration, and link to the owning language and application pages. They do not
repeat language syntax or application-category guidance.

## Batch composition

| Set | Pages | Pillar role |
| --- | ---: | --- |
| Language pages | 16 | 8 missing languages + 8 implementation-depth pages |
| Application and engineering pages | 8 | 3 missing application types + 5 cross-cutting gaps |
| Framework pages | 8 | Application bridges |
| Library pages | 8 | Language/application bridges |
| **Total** | **40** | Balanced across language and application work |

The 16 language pages and the 8 application pages are the two equal pillars.
The 16 framework and library pages are bridges. This satisfies the balance rule
without inventing duplicate application pages.

## Overlap boundaries

| Existing page | New page | Split |
| --- | --- | --- |
| `application-types/desktop/advanced-desktop.md` | `engineering/architecture/application-lifecycle.md` | Desktop owns toolkit and window mechanics; new page compares lifecycle across desktop, mobile, web and services |
| `application-types/web/advanced-web.md` | `application-types/web/real-time-web-applications.md` | Existing page owns the request path and protocol comparison; new page owns presence, fan-out, resume and live operations |
| `application-types/mobile/advanced-mobile.md` | `engineering/design/application-state-management.md` | Mobile owns platform state holders; new page owns state categories and persistence policy |
| `engineering/performance/advanced-performance.md` | `engineering/performance/application-caching.md` | Performance owns profiling and cache hardware effects; new page owns application cache layers and invalidation |
| `engineering/production/deployment-and-operations.md` | `engineering/design/application-configuration-and-secrets.md` | Deployment owns runtime config; new page owns schema, precedence, reload and secret rotation |
| `languages/families/functional.md` | Haskell, OCaml, F# | Family page keeps comparison; new pages own toolchains and language practice |
| `languages/families/data-scientific.md` | R | Family page keeps comparison; new page owns R workflow |
| `languages/families/systems-niche.md` | Nim, Crystal, Assembly | Family page keeps comparison; new pages own each toolchain |
| `languages/families/scripting.md` | PowerShell | Family page keeps shell comparison; new page owns .NET automation |
| `languages/swift/swift.md` | `swift-runtime-and-abi.md` | Language page owns syntax and app basics; new page owns SIL, ARC and ABI |
| `languages/families/advanced-java-kotlin.md` | `kotlin-compiler-and-ir.md` | JVM page owns JVM internals; new page owns Kotlin compilation |
| `languages/ruby/ruby.md` | `ruby-vm-and-gc.md` | Language page owns Rails and objects; new page owns MRI internals |
| `languages/php/php.md` | `php-engine-and-opcache.md` | Language page owns request and framework practice; new page owns Zend/OPcache |
| `languages/dart/dart.md` | `dart-vm-and-compiler.md` | Language page owns app basics; new page owns runtime and compilation |
| `languages/lua/lua.md` | `lua-vm-and-gc.md` | Language page owns C API and embedding; new page owns VM and collector |
| `languages/scala/scala.md` | `scala-compiler-and-tasty.md` | Language page owns type system and practice; new page owns compiler pipeline |
| `languages/julia/julia.md` | `julia-compiler-and-runtime.md` | Language page owns dispatch and arrays; new page owns inference and LLVM |
| Framework and application indexes | Eight framework pages | Index rows move from grouped to dedicated; existing comparison pages stay |
| Language and library indexes | Eight library pages | Index rows move from grouped to dedicated; existing language pages stay |

## What is deliberately not added

These requested subjects already have a substantial canonical page, so a second
page would duplicate it:

- Requirements engineering, ADRs, monoliths, modular monoliths, microservices,
  event-driven architecture, layered/clean/hexagonal architecture, DDD,
  dependency injection and plugin architecture: architecture pages.
- Desktop, web, mobile, game, CLI, API, database, multimedia, automation and
  browser-extension application mechanics: application-type pages.
- UI architecture, design systems, layout, theming, accessibility, localisation
  and keyboard navigation: `engineering/design/ui-ux.md` and accessibility page.
- Databases, transactions, migrations, backups, import/export and data integrity:
  database pages.
- Error handling, logging, crash recovery, auth, input validation and threat
  modelling: security, production and reliability pages.
- Profiling, memory, startup, rendering, async, network and database performance:
  `engineering/performance/advanced-performance.md`.
- Unit, integration, E2E, API, database, performance and security testing:
  `engineering/testing/testing.md` and `engineering/repository/testing-architecture.md`.
- Installers, updates, signing, release channels and rollback:
  `engineering/deployment/packaging-and-updates.md` and platform packaging pages.

A future batch can add deeper provider-specific or platform-specific pages only
when it can name a different decision surface.

## Selected pages

### Language pages (16)

| Page | Scope |
| --- | --- |
| `references/languages/haskell/haskell.md` | GHC, laziness, type classes, monads, STM/async, Cabal/Stack, FFI and services |
| `references/languages/ocaml/ocaml.md` | Modules/functors, variants, effects, opam/dune, C FFI, web services and testing |
| `references/languages/fsharp/fsharp.md` | Functional-first .NET, records/DUs, async, type providers, ASP.NET Core and testing |
| `references/languages/r/r.md` | Vectors, data frames, S3, factors, CRAN/renv, Rcpp, Shiny, performance and tests |
| `references/languages/nim/nim.md` | ARC/ORC memory, macros, C interop, nimble, cross-compilation and services |
| `references/languages/crystal/crystal.md` | Type inference, fibers, channels, C bindings, shards, web apps and packaging |
| `references/languages/powershell/powershell.md` | Objects, pipeline, cmdlets, modules, remoting, DSC, security and Pester |
| `references/languages/assembly/assembly.md` | x86-64/ARM64, registers, calling conventions, assembler/linker, SIMD and debugging |
| `references/languages/swift/swift-runtime-and-abi.md` | SIL, ARC, witness tables, ABI stability, C++ interop and concurrency runtime |
| `references/languages/kotlin/kotlin-compiler-and-ir.md` | FIR/IR, lowering, inline/value classes, KMP and compiler plugins |
| `references/languages/ruby/ruby-vm-and-gc.md` | YARV, MRI object model, GC/compaction, GVL, fibers and C extensions |
| `references/languages/php/php-engine-and-opcache.md` | Zend engine, request lifecycle, OPcache/JIT, FPM, extensions and memory |
| `references/languages/dart/dart-vm-and-compiler.md` | Kernel, JIT/AOT, isolates, GC, FFI, tree shaking and snapshots |
| `references/languages/lua/lua-vm-and-gc.md` | Bytecode, values, GC, coroutines, C API/stack, LuaJIT and embedding |
| `references/languages/scala/scala-compiler-and-tasty.md` | Typer, givens, erasure, TASTy, macros, incremental builds and backends |
| `references/languages/julia/julia-compiler-and-runtime.md` | Inference, dispatch, LLVM, specialization, precompilation, GC and profiling |

### Application and engineering pages (8)

| Page | Scope |
| --- | --- |
| `references/application-types/communication/communication-applications.md` | Chat, email, presence, delivery state, voice/video, moderation and federation |
| `references/application-types/synchronization/synchronization-tools.md` | File sync, backup, change detection, chunks, resume, conflicts and encryption |
| `references/application-types/embedded/embedded-applications.md` | HAL, RTOS/bare metal, boot, OTA, power, watchdog, debugging and device security |
| `references/application-types/web/real-time-web-applications.md` | WebSocket/SSE, presence, fan-out, backpressure, resume, auth and scaling |
| `references/engineering/architecture/application-lifecycle.md` | Startup, shutdown, suspend, process death, update, migration and recovery |
| `references/engineering/design/application-configuration-and-secrets.md` | Precedence, schema, environments, reload, flags, keyrings and rotation |
| `references/engineering/design/application-state-management.md` | UI/domain/server/local state, ownership, persistence, undo and sync |
| `references/engineering/performance/application-caching.md` | Browser, CDN, application and local caches; keys, TTL, invalidation and stampede |

### Framework pages (8)

| Page | Scope |
| --- | --- |
| `references/frameworks/angular/angular.md` | Standalone components, signals, DI, router, forms, SSR and testing |
| `references/frameworks/nestjs/nestjs.md` | Modules, providers, scopes, guards, interceptors, microservices and testing |
| `references/frameworks/aspnet-core/aspnet-core.md` | Host, middleware, DI, minimal APIs, MVC, EF Core, auth and publish |
| `references/frameworks/laravel/laravel.md` | Container, lifecycle, Eloquent, migrations, queues, events, auth and Octane |
| `references/frameworks/electron/electron.md` | Main/renderer, IPC, preload, sandbox, packaging, updates and testing |
| `references/frameworks/qt/qt.md` | QObject, signals/slots, model/view, QML, threads, deployment and licensing |
| `references/frameworks/godot/godot.md` | Scene tree, signals, resources, GDScript/C#, physics, multiplayer and export |
| `references/frameworks/unity/unity.md` | Components, ScriptableObjects, Addressables, Jobs/Burst, netcode and builds |

### Library pages (8)

| Page | Scope |
| --- | --- |
| `references/libraries/python/numpy.md` | ndarray, strides, broadcasting, views, dtypes, ufuncs, memory and performance |
| `references/libraries/python/pandas.md` | Series/DataFrame, alignment, missing data, groupby, merge, copy-on-write and performance |
| `references/libraries/cpp/openssl.md` | libssl/libcrypto, contexts, certificates, error queue, providers and testing |
| `references/libraries/cpp/sdl2.md` | Subsystems, windows, renderer, events, audio, gamepad, threads and packaging |
| `references/libraries/javascript/zod.md` | Schemas, parsing, inference, refinements, errors, performance and versioning |
| `references/libraries/python/httpx.md` | Sync/async clients, transports, pools, timeouts, streaming, auth and tests |
| `references/libraries/rust/reqwest.md` | Client reuse, TLS, redirects, timeouts, streaming, proxies, wasm and tests |
| `references/libraries/dotnet/entity-framework-core.md` | DbContext, tracking, LINQ, migrations, transactions, concurrency and tests |

## Validation and evidence

Every page is `researched`, not `verified`. No example is compiled, run or
benchmarked. Source URLs are checked after writing. The batch check covers
frontmatter, topic/path equality, duplicate titles and bodies, internal links,
`related` targets, code-fence balance, Contents on long pages, index and
manifest equality, language/framework/library index targets, `SKILL.md` paths
and the 50,000-byte limit, and the remote-edition local dry run.

## Remaining gaps after batch 2

- No executed examples or benchmarks for the new pages.
- No native Windows, macOS, mobile, GPU or embedded run.
- Scalability and provider-specific cloud guidance remains incomplete.
- Solid, Astro, Nuxt, GTK, Remix and other frameworks remain grouped.
- Provider clients, media libraries and game-engine internals remain grouped.
- The account edition stays at the pre-batch pin until a commit is approved and
  pushed.
