---
title: "Research coverage map and batch 1 plan (historical)"
topic: "research/coverage-map"
scope: "Historical audit of the pre-batch 205-page corpus and the 44-page batch 1; batch 2 is recorded separately"
status: researched
last_verified: 2026-12-13
confidence: high
sources: []
related:
  - INDEX.md
  - DASHBOARD.md
  - manifest.yaml
  - research/authoring-guide.md
  - research/gap-analysis-batch-2.md
  - research/expansion-batch-2.md
---

# Research coverage map and batch 1 plan

> **Historical record.** Batch 1 added 44 pages. Batch 2 started from the
> resulting 249-page tree and added 40 more. Read
> [research/gap-analysis-batch-2.md](research/gap-analysis-batch-2.md) for the
> later gap analysis and
> [research/expansion-batch-2.md](research/expansion-batch-2.md) for its
> results.

This map records what the public corpus contained before batch 1, where the
coverage was thin, and which 44 pages this batch adds. It is an audit, not a
claim that any technology was tested. The tree inspected is the fresh clone of
`git@github.com:polar421/universal-software-engineering.git` at commit
`2b535e4cfd052471ca7996580d9d91cc2262b5f6` on branch `main`.

## Method

1. Read `README.md`, `SKILL.md`, `INDEX.md`, `DASHBOARD.md`, `manifest.yaml`,
   the indexes, the authoring guide, the source policy, and the research
   procedure.
2. Walked every Markdown file under `references/`. For each corpus page,
   recorded the frontmatter title, topic, scope, status, verification date,
   word count, and every level-two heading.
3. Compared the page subjects with the language, framework, application-type,
   technology, and tool indexes.
4. Checked exact duplicate bodies by SHA-256 and duplicate titles.
5. Separated **dedicated** pages from **grouped** coverage. A `D` flag in the
   existing indexes means a dedicated page *or a dedicated section in a grouped
   page*; it does not prove that a technology folder exists.
6. Selected only gaps that add a different decision or implementation surface,
   not a second summary of an existing page.

## Baseline

| Area | Corpus pages | Folders | Words | What exists |
| --- | ---: | ---: | ---: | --- |
| Languages | 36 | 8 | 111,861 | Six dedicated language folders; one family page per language group; catalog and advanced runtime pages |
| Frameworks | 0 | 0 | 0 | 129 index entries, all mapped to language, web, desktop, mobile, or game pages |
| Libraries | 2 | 2 | 6,030 | .NET and JVM platform collections only |
| Platforms | 42 | 7 | 91,444 | Linux, Windows, macOS, BSD/ChromeOS, embedded/cloud, WSL/containers, cross-platform |
| Application types | 22 | 9 | 65,000+ | Backend, web, mobile, desktop, games, media, plugins, CLI, catalog |
| Engineering | 103 | 19 | 220,000+ | Method, architecture, production, security, data, networking, testing, debugging, AI, operations |
| **Corpus total** | **205** | **45** | **526,767** | Plus 7 navigation pages |

The language index parsed to **151 rows** at audit time, not the 153 stated in
the then-current `README.md` and `DASHBOARD.md`; the framework index parsed to
**129 rows**, not 130. Batch 1 did not invent two languages to close a count.
Batch 2 later rechecked the live index and found 153 unique rows; the current
counts use that live total.

There are no exact duplicate page bodies and no duplicate frontmatter titles.
The overlaps that remain are conceptual, and the batch boundaries below keep
them from becoming duplicate documents.

## Priority language coverage

The brief names 27 priority languages. Six currently have a dedicated folder:
Python, Rust, C, C++, C#, and Go. The other 21 share a family page.

| Language | Current canonical page | Batch 1 | Remaining gap |
| --- | --- | --- | --- |
| Python | `languages/python/python.md` | Existing | None |
| Rust | `languages/rust/rust.md` | Existing | None |
| C | `languages/c/c.md` | Existing | None |
| C++ | `languages/cpp/cpp.md` | Existing | None |
| C# | `languages/csharp/csharp-dotnet.md` | Existing | None |
| Go | `languages/go/go.md` | Existing | None |
| Java | `languages/families/java-kotlin.md` | Dedicated page | None after batch |
| Kotlin | `languages/families/java-kotlin.md` | Dedicated page | Multiplatform depth later |
| Swift | `languages/families/swift-objective-c.md` | Dedicated page | None after batch |
| JavaScript | `languages/families/javascript-typescript.md` | Dedicated page | None after batch |
| TypeScript | `languages/families/javascript-typescript.md` | Dedicated page | None after batch |
| PHP | `languages/families/php-ruby.md` | Dedicated page | None after batch |
| Ruby | `languages/families/php-ruby.md` | Dedicated page | None after batch |
| Dart | `languages/families/advanced-other-languages.md` | Dedicated page | None after batch |
| Lua | `languages/families/scripting.md` | Dedicated page | None after batch |
| Elixir | `languages/families/functional.md` | Dedicated page | None after batch |
| Erlang | `languages/families/functional.md` | Dedicated page | None after batch |
| Scala | `languages/families/jvm-scala-groovy.md` | Dedicated page | None after batch |
| Zig | `languages/families/systems-niche.md` | Dedicated page | None after batch |
| Julia | `languages/families/data-scientific.md` | Dedicated page | None after batch |
| Haskell | `languages/families/functional.md` | Deferred | Dedicated page and GHC toolchain |
| OCaml | `languages/families/functional.md` | Deferred | Dedicated page and opam/dune workflow |
| R | `languages/families/data-scientific.md` | Deferred | Dedicated page and CRAN/renv workflow |
| Bash | `languages/families/scripting.md` | Dedicated page | None after batch |
| PowerShell | `languages/families/scripting.md` | Deferred | Dedicated page and Windows automation |
| SQL | `languages/families/query-languages.md` | Dedicated page | None after batch |
| Assembly | `languages/families/systems-niche.md` | Deferred | Dedicated page and per-ISA toolchains |

Batch 1 raises the number of languages with a dedicated folder from 6 to 22.
The five deferred languages already had substantial grouped coverage. Batch 2
created their dedicated pages and also promoted F#, Nim and Crystal.

## Framework coverage

The framework index has 129 rows and no framework page or folder. The `D` flags
mean the framework has a section in a comparison or application page. That is
useful for selection, but it does not answer project-structure, lifecycle,
testing, or packaging questions at implementation depth.

| Framework | Existing owner | Batch 1 page | Why this one |
| --- | --- | --- | --- |
| React | `application-types/web/frameworks.md` | `frameworks/react/react.md` | Largest component ecosystem; hooks, rendering, and server boundaries need a dedicated decision surface |
| Vue | `application-types/web/frameworks.md` | `frameworks/vue/vue.md` | Reactivity and SFC model differ enough to need their own mechanics |
| Svelte | `application-types/web/frameworks.md` | `frameworks/svelte/svelte.md` | Compiler-first model and SvelteKit routing |
| Next.js | `application-types/web/frameworks.md` | `frameworks/nextjs/nextjs.md` | Server/client, caching, and deployment boundaries |
| FastAPI | `application-types/web/backend.md` | `frameworks/fastapi/fastapi.md` | Typed ASGI API path with Pydantic and dependency injection |
| Django | `application-types/web/backend.md` | `frameworks/django/django.md` | Batteries-included ORM, migrations, auth, and admin |
| Axum | `application-types/web/backend.md` | `frameworks/axum/axum.md` | Tower extractors and Tokio service composition |
| Spring Boot | `libraries/jvm/jvm.md` | `frameworks/spring-boot/spring-boot.md` | Enterprise JVM auto-configuration and operational surface |
| Tauri | `languages/rust/rust-gui.md` | `frameworks/tauri/tauri.md` | Rust core, webview, capabilities, and update path |
| Flutter | `application-types/mobile/mobile.md` | `frameworks/flutter/flutter.md` | One widget runtime across mobile and desktop |

Angular, Solid, Astro, Nuxt, NestJS, Hono, Actix Web, ASP.NET Core, Laravel,
Electron, Qt, GTK, Godot, Unity, Unreal, Bevy, and the remaining entries stay
in their existing comparison pages for this batch. They are not deleted or
demoted.

## Library coverage

Only .NET and JVM have library collection pages. Tokio, Serde, SQLx, Pydantic,
SQLAlchemy, React Query, Three.js, and OpenCV have no dedicated page; three of
them are not even index rows.

| Library | Ecosystem | Existing coverage | Batch 1 page |
| --- | --- | --- | --- |
| Tokio | Rust | Sections in `rust-async-and-ffi.md` | `libraries/rust/tokio.md` |
| Serde | Rust | Scattered serialization guidance | `libraries/rust/serde.md` |
| SQLx | Rust | One grouped row in the framework index | `libraries/rust/sqlx.md` |
| Pydantic | Python | FastAPI and backend sections | `libraries/python/pydantic.md` |
| SQLAlchemy | Python | One grouped row in the framework index | `libraries/python/sqlalchemy.md` |
| TanStack Query / React Query | JavaScript/TypeScript | No row | `libraries/javascript/react-query.md` |
| Three.js | JavaScript/TypeScript | No row | `libraries/javascript/threejs.md` |
| OpenCV | C++ with Python bindings | Grouped media section | `libraries/cpp/opencv.md` |

The new pages explain selection, architecture, failure modes, and production
concerns. They do not repeat the language page's installation or syntax guide.

## Application coverage

The 22 application pages cover broad shapes well. Six specific product
categories named in the brief have no canonical page.

| Category | Current state | Batch 1 page |
| --- | --- | --- |
| Discord clients and plugins | Only plugin and API sections | `application-types/discord/discord-clients-and-plugins.md` |
| Game mods | Scattered engine and plugin mentions | `application-types/game-mods/game-mods.md` |
| Developer tools | CLI, editor, and plugin sections | `application-types/developer-tools/developer-tools.md` |
| Database applications | Database engineering, not an application guide | `application-types/database-applications/database-applications.md` |
| Automation tools | Scripting language page, not a product architecture | `application-types/automation/automation-tools.md` |
| GraphQL services | One protocol section in the API page | `application-types/graphql/graphql-services.md` |

## Advanced engineering gaps

The 103 engineering pages are strong on production delivery, Linux, security,
databases, networking, and reliability. Four subjects named in the brief are
missing or only implied:

| Subject | Current state | Batch 1 page |
| --- | --- | --- |
| Algorithms and data structures | No page; language pages mention collections | `engineering/algorithms/algorithms-and-data-structures.md` |
| Reverse engineering | Debugging pages cover diagnosis, not binary analysis | `engineering/reverse-engineering/reverse-engineering.md` |
| Cryptography engineering | TLS/PKI and security pages cover operations, not primitive selection and misuse | `engineering/cryptography/cryptography-engineering.md` |
| Cloud architecture | Embedded/cloud page covers runtime shapes, not architecture governance | `engineering/cloud/cloud-architecture.md` |

## Overlap boundaries

These are the pages most likely to be duplicated. Each new page must link to
the existing owner and must not restate its material.

| Existing page | New page | Split |
| --- | --- | --- |
| `application-types/web/frameworks.md` | React, Vue, Svelte, Next.js | Existing page owns selection and comparison; new pages own implementation, lifecycle, testing, and deployment |
| `application-types/web/backend.md` | FastAPI, Django, Axum, Spring Boot | Existing page owns backend concerns; new pages own framework mechanics |
| `languages/families/java-kotlin.md` | Java, Kotlin | Family page owns JVM comparison; new pages own language model and project practice |
| `languages/families/javascript-typescript.md` | JavaScript, TypeScript | Family page owns runtime and toolchain comparison; new pages own language-level design |
| `languages/families/php-ruby.md` | PHP, Ruby | Family page owns the shared web deployment story; new pages own each language |
| `languages/families/advanced-other-languages.md` | Dart, Julia, Zig | Existing page owns cross-language runtime comparison; new pages own each toolchain |
| `languages/rust/rust-async-and-ffi.md` | Tokio, Serde, SQLx | Existing page owns async/FFI mechanisms; library pages own API selection and integration |
| `engineering/security/*` | Cryptography engineering | Security pages own threat modelling and operations; new page owns primitive and key-lifecycle decisions |
| `engineering/debugging/*` | Reverse engineering | Debugging owns source-level diagnosis; new page owns binary inspection and legal boundaries |
| `engineering/databases/*` | Database applications | Database pages own engines and data modelling; new page owns the desktop/client product |
| `application-types/backend-services/apis-and-networking.md` | GraphQL services | API page owns protocol comparison; new page owns schema and resolver engineering |

## Batch 1: 44 pages

All pages use the authoring guide frontmatter and the required structure. They
are written as `researched`, not `verified`: no example is executed in this
batch, and no benchmark is claimed. Sources are official documentation opened
during research; source URLs are checked after writing.

### Languages (16)

| Page | Scope |
| --- | --- |
| `references/languages/java/java.md` | Java toolchain, type model, generics, exceptions, virtual threads, JVM deployment, testing, and interop |
| `references/languages/kotlin/kotlin.md` | Kotlin nullability, coroutines and Flow, multiplatform boundaries, Gradle, Android/server use, and testing |
| `references/languages/swift/swift.md` | Swift ownership and ARC, optionals, structured concurrency, SwiftPM, Apple packaging, and C interop |
| `references/languages/javascript/javascript.md` | JavaScript event loop, modules, prototypes, async control flow, runtime targets, supply chain, and testing |
| `references/languages/typescript/typescript.md` | TypeScript structural typing, narrowing, generics, strict configuration, emit boundaries, and declaration files |
| `references/languages/php/php.md` | PHP request lifecycle, Composer, PSR standards, PHP-FPM, Laravel/Symfony, security, and deployment |
| `references/languages/ruby/ruby.md` | Ruby object model, Bundler, Rails, concurrency, native extensions, packaging, and deployment |
| `references/languages/dart/dart.md` | Dart sound null safety, isolates, async, pub, AOT/JIT, Flutter integration, and testing |
| `references/languages/lua/lua.md` | Lua tables and metatables, C API embedding, LuaJIT, sandboxing, and game/tool integration |
| `references/languages/elixir/elixir.md` | Elixir/BEAM processes, supervision, OTP, Mix, Phoenix, releases, and observability |
| `references/languages/erlang/erlang.md` | Erlang processes, OTP behaviours, distribution, rebar3, releases, and upgrade limits |
| `references/languages/scala/scala.md` | Scala type system, givens, collections, sbt, JVM interop, Scala.js/Native, and testing |
| `references/languages/sql/sql.md` | SQL types and NULL, constraints, joins and windows, isolation, migrations, dialect boundaries, testing and plan reading |
| `references/languages/bash/bash.md` | Bash expansion and quoting, arrays, exit status, pipelines, traps, strict-mode limits, portability, testing and security |
| `references/languages/zig/zig.md` | Zig comptime, allocators, error unions, build.zig, C interop, cross-compilation, and testing |
| `references/languages/julia/julia.md` | Julia dispatch, type stability, arrays, Project.toml, JIT, profiling, and deployment |

### Frameworks (10)

| Page | Scope |
| --- | --- |
| `references/frameworks/react/react.md` | React component model, reconciliation, hooks, state ownership, data fetching, server boundaries, testing, and performance |
| `references/frameworks/vue/vue.md` | Vue reactivity, SFCs, Composition API, Pinia, routing, SSR, build, and testing |
| `references/frameworks/svelte/svelte.md` | Svelte compilation, runes, SvelteKit load/routing, SSR, packaging, and testing |
| `references/frameworks/nextjs/nextjs.md` | Next.js App Router, server/client split, caching, rendering, deployment, and security |
| `references/frameworks/fastapi/fastapi.md` | FastAPI ASGI lifecycle, dependency injection, Pydantic contracts, auth, testing, and deployment |
| `references/frameworks/django/django.md` | Django ORM, migrations, views, auth, admin, async boundaries, security, and deployment |
| `references/frameworks/axum/axum.md` | Axum extractors, Tower layers, state, errors, Tokio integration, testing, and observability |
| `references/frameworks/spring-boot/spring-boot.md` | Spring Boot dependency injection, auto-configuration, MVC/WebFlux, data, security, Actuator, and native images |
| `references/frameworks/tauri/tauri.md` | Tauri Rust core, webview boundary, IPC capabilities, build, signing, updater, and security |
| `references/frameworks/flutter/flutter.md` | Flutter widget tree, state, isolates, platform channels, desktop/mobile builds, and testing |

### Libraries (8)

| Page | Scope |
| --- | --- |
| `references/libraries/rust/tokio.md` | Tokio runtime, tasks, channels, cancellation, blocking work, tracing, shutdown, and testing |
| `references/libraries/rust/serde.md` | Serde data model, derive, formats, attributes, zero-copy, errors, and schema evolution |
| `references/libraries/rust/sqlx.md` | SQLx compile-time queries, pools, transactions, migrations, async boundaries, and offline builds |
| `references/libraries/python/pydantic.md` | Pydantic models, validation, settings, serialization, performance, and version boundaries |
| `references/libraries/python/sqlalchemy.md` | SQLAlchemy Core and ORM, sessions, identity map, transactions, async, migrations, and N+1 |
| `references/libraries/javascript/react-query.md` | TanStack Query server-state cache, keys, invalidation, mutations, optimistic updates, and SSR |
| `references/libraries/javascript/threejs.md` | Three.js scene graph, renderer, materials, assets, animation, performance, and resource disposal |
| `references/libraries/cpp/opencv.md` | OpenCV Mat model, colour, transforms, video, DNN, threading, builds, and deployment |

### Applications (6)

| Page | Scope |
| --- | --- |
| `references/application-types/discord/discord-clients-and-plugins.md` | Discord bot/client/plugin boundaries, gateway, OAuth2, rate limits, commands, sandboxing, and policy limits |
| `references/application-types/game-mods/game-mods.md` | Mod loaders, content pipelines, scripting sandboxes, versioning, distribution, and anti-cheat boundaries |
| `references/application-types/developer-tools/developer-tools.md` | CLI, language server, debug adapter, editor extension, indexing, sandboxing, and release |
| `references/application-types/database-applications/database-applications.md` | Schema browsers, query editors, connection security, streaming results, transactions, and packaging |
| `references/application-types/automation/automation-tools.md` | Schedulers, workflow engines, idempotency, secrets, observability, and failure recovery |
| `references/application-types/graphql/graphql-services.md` | Schema design, resolvers, DataLoader, authorization, complexity limits, federation, caching, and testing |

### Advanced engineering (4)

| Page | Scope |
| --- | --- |
| `references/engineering/algorithms/algorithms-and-data-structures.md` | Complexity, memory layout, collections, trees, graphs, scheduling, probabilistic structures, and measurement |
| `references/engineering/reverse-engineering/reverse-engineering.md` | Legal boundaries, ELF/PE/Mach-O inspection, disassembly, debugging, symbol recovery, and reporting |
| `references/engineering/cryptography/cryptography-engineering.md` | Primitive selection, AEAD, KDFs, randomness, key lifecycle, TLS, signatures, misuse, and PQC migration |
| `references/engineering/cloud/cloud-architecture.md` | Workloads, managed services, identity, network, resilience, cost, IaC, observability, and portability |

## Discovery and metadata changes

- Add `references/frameworks/README.md` as the framework category landing page.
- Change each selected language index row to the new dedicated page.
- Add the new libraries to `indexes/frameworks.md` and point the selected rows
  at their dedicated pages.
- Add the six application folders to `indexes/application-types.md` and the
  application-type catalog.
- Add four engineering folders to the engineering catalog.
- Rebuild `INDEX.md` and `manifest.yaml` from frontmatter.
- Update `README.md`, `references/README.md`, `DASHBOARD.md`, and the category
  landing pages.
- Add compact route rows to `SKILL.md`; keep it under 50,000 bytes.
- Rebuild `remote-edition/SKILL.md` only after the local corpus is final and a
  new commit exists. The remote pin must not point at an unpublished tree.

## Validation plan

1. Parse every frontmatter block; check required keys, `topic` path equality,
   ISO dates, source URLs, and status.
2. Check every relative Markdown link and image target.
3. Check each new page's source URLs over HTTPS; record non-200 responses
   instead of hiding them.
4. Hash page bodies and titles for duplicates.
5. Compare `manifest.yaml` paths and counts with the tree and `INDEX.md`.
6. Check language, framework, application-type, and engineering index targets.
7. Check every backticked path in `SKILL.md`; enforce the 50,000-byte limit.
8. Run `remote-edition/rebuild.mjs --verify` after the pin update, or record
   that it cannot pass before publication.

## Limits

- No new example is compiled or run, so every new page is `researched`.
- No benchmark, latency, memory, or throughput number is claimed.
- Framework and library APIs are version-sensitive. Pages describe mechanisms
  and tell the reader to resolve the installed version; they do not pin a
  patch release without a ledger entry.
- This batch adds documentation coverage, not tested capability.
- The 151-versus-153 and 129-versus-130 count discrepancies are recorded here;
  no language or framework rows were invented.

## Next batch

Batch 2 ran after batch 1 passed its checks. It covered the eight remaining
priority languages, eight runtime/compiler depth pages, eight application and
engineering pages, and the Angular, NestJS, ASP.NET Core, Laravel, Electron, Qt,
Godot and Unity framework bridges. Later candidates are recorded in
[research/expansion-batch-2.md](research/expansion-batch-2.md).
