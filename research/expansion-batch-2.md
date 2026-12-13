---
title: "Research expansion batch 2: results and validation"
topic: "research/expansion-batch-2"
scope: "What the 40-page balanced batch added, what was checked, source results and remaining limitations"
status: verified
last_verified: 2026-12-13
confidence: high
sources: []
related:
  - research/gap-analysis-batch-2.md
  - RESEARCH_COVERAGE_MAP.md
  - DASHBOARD.md
  - research/expansion-batch-1.md
---

# Research expansion batch 2

This is the result record for the second controlled expansion. The pre-batch
audit and selection rationale are in
[research/gap-analysis-batch-2.md](gap-analysis-batch-2.md). The batch adds 40 pages: 16 language pages and 24 application, framework and
library bridge pages.

| Area | Pages | Words | Source entries |
| --- | ---: | ---: | ---: |
| Languages | 16 | 38,451 | 98 |
| Application and engineering | 8 | 21,200 | 39 |
| Frameworks | 8 | 17,061 | 61 |
| Libraries | 8 | 18,009 | 55 |
| **Total** | **40** | **94,721** | **253** |

Every page is `status: researched`, dated 2026-12-13. No example was compiled,
run or benchmarked, and no page is marked `verified`.

## What was added

### Languages (16)

Eight dedicated language pages:

`references/languages/haskell/haskell.md`,
`references/languages/ocaml/ocaml.md`,
`references/languages/fsharp/fsharp.md`,
`references/languages/r/r.md`,
`references/languages/nim/nim.md`,
`references/languages/crystal/crystal.md`,
`references/languages/powershell/powershell.md` and
`references/languages/assembly/assembly.md`.

Eight runtime and compiler depth pages:

`references/languages/swift/swift-runtime-and-abi.md`,
`references/languages/kotlin/kotlin-compiler-and-ir.md`,
`references/languages/ruby/ruby-vm-and-gc.md`,
`references/languages/php/php-engine-and-opcache.md`,
`references/languages/dart/dart-vm-and-compiler.md`,
`references/languages/lua/lua-vm-and-gc.md`,
`references/languages/scala/scala-compiler-and-tasty.md` and
`references/languages/julia/julia-compiler-and-runtime.md`.

The eight promoted languages now own their mechanism, toolchain, testing,
security, performance and application guidance. The matching sections in
`languages/families/functional.md`, `data-scientific.md`, `systems-niche.md` and
`scripting.md` were reduced to short canonical pointers. This prevents two
owners for the same language.

### Application and engineering (8)

- `references/application-types/communication/communication-applications.md`
- `references/application-types/synchronization/synchronization-tools.md`
- `references/application-types/embedded/embedded-applications.md`
- `references/application-types/web/real-time-web-applications.md`
- `references/engineering/architecture/application-lifecycle.md`
- `references/engineering/design/application-configuration-and-secrets.md`
- `references/engineering/design/application-state-management.md`
- `references/engineering/performance/application-caching.md`

These cover product shapes that had no canonical owner: chat and calling,
file synchronization, firmware applications, persistent web connections,
startup and shutdown, configuration precedence, state ownership and cache
invalidation.

### Frameworks (8)

`references/frameworks/angular/angular.md`,
`references/frameworks/nestjs/nestjs.md`,
`references/frameworks/aspnet-core/aspnet-core.md`,
`references/frameworks/laravel/laravel.md`,
`references/frameworks/electron/electron.md`,
`references/frameworks/qt/qt.md`,
`references/frameworks/godot/godot.md` and
`references/frameworks/unity/unity.md`.

These are implementation bridges, not replacements for the language or
application pages. Each owns project structure, lifecycle, state, testing,
security, performance, packaging and upgrade constraints for its framework.

### Libraries (8)

`references/libraries/python/numpy.md`,
`references/libraries/python/pandas.md`,
`references/libraries/cpp/openssl.md`,
`references/libraries/cpp/sdl2.md`,
`references/libraries/javascript/zod.md`,
`references/libraries/python/httpx.md`,
`references/libraries/rust/reqwest.md` and
`references/libraries/dotnet/entity-framework-core.md`.

Each explains when to use the library, integration boundaries, failure modes
and operational constraints. None replaces the language page's installation,
syntax or standard-library material.

## Validation

### Page structure

All 40 selected pages passed an inline Python check with **0 errors** for:

- frontmatter presence and required keys;
- topic/path equality;
- required level-two headings;
- `Contents` on pages longer than 300 lines;
- balanced code fences;
- relative internal links and `related` targets;
- duplicate page titles and duplicate page bodies.

The 40 pages total 94,721 body words. The shortest is 2,009 words and the
longest is 2,986. The eight dedicated language pages range from 2,165 to 2,441
words; the longest 2,986-word page is a runtime/compiler depth page.

### Sources

The 40 pages contain **253 source entries** and **251 unique URLs**. A
concurrent HTTP check on 2026-12-13 returned:

| Result | Unique URLs |
| --- | ---: |
| HTTP 200 | 250 |
| HTTP 403 | 1 |
| Transport failure | 0 |

The 403 is the Intel Software Developer's Manual index at
`https://www.intel.com/content/www/us/en/developer/articles/technical/intel-sdm.html`.
The automated client was refused; this record does not claim the page was read
through that request. Every other unique source returned HTTP 200.

### Repository consistency

The final checks covered:

- all 289 corpus pages and 8 navigation pages;
- `INDEX.md` and `manifest.yaml` path equality;
- category counts and folder names;
- language, framework and application index targets;
- `related` targets across the corpus;
- `SKILL.md` path existence and the 50,000-byte limit;
- the remote edition rebuilt against a published commit.

The local `SKILL.md` is 45,105 bytes and references 262 paths. The remote edition
was rebuilt at commit `25aaf89ec8f4f2bb63cb87349814d7dbe4177c7b`; the builder
verified all 262 referenced paths against its GitHub tree and recorded the file
size in `remote-edition/pin.json`. The account edition needs a manual upload, so
the live account copy is last known to use the pre-batch tree.

### What was not checked

- No example was compiled, executed or benchmarked.
- No native Windows, macOS, mobile, GPU or embedded run was performed.
- The live account edition was not re-uploaded; this repository cannot verify it.
- The 403 source was not independently read through a second client.
- Framework and library APIs remain version-sensitive; the installed version
  is authoritative.

## Counts after registration

| Area | Before batch 2 | After batch 2 |
| --- | ---: | ---: |
| Corpus pages | 249 | 289 |
| Navigation pages | 8 | 8 |
| Markdown files | 257 | 297 |
| Words in corpus | 611,570 | 689,243 |
| Dedicated languages | 22 | 30 |
| Language pages | 52 | 68 |
| Framework pages | 10 | 18 |
| Library pages | 10 | 18 |
| Application folders | 15 | 18 |
| Application pages | 28 | 32 |
| Engineering pages | 107 | 111 |
| Corpus status: verified | 64 | 64 |
| Corpus status: researched | 185 | 225 |

The word total falls relative to a simple addition because the eight family
sections were trimmed when their canonical pages were created. The removed
text was replaced by pointers, not lost coverage.

## Remaining gaps

- No executed examples or benchmarks for the new pages.
- No native platform, device or GPU run.
- Solid, Astro, Nuxt, Remix, Hono, Actix Web, GTK, Unreal and Bevy remain
  grouped.
- Most provider clients, media libraries and game-engine internals remain
  grouped in their owning pages.
- The account edition needs a manual upload of the rebuilt file.
