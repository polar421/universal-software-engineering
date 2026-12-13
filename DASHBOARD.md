---
title: "Technology and research coverage dashboard"
topic: "dashboard"
scope: "Counts, batch results, source checks and remaining gaps for the 289-page corpus"
status: verified
last_verified: 2026-12-13
confidence: high
sources: []
related:
  - INDEX.md
  - manifest.yaml
  - RESEARCH_COVERAGE_MAP.md
  - research/expansion-batch-1.md
  - research/expansion-batch-2.md
  - research/gap-analysis-batch-2.md
---

# Technology and research coverage dashboard

Counts come from the tree and the manifest. **Documented** means a dedicated
corpus page; **partially documented** means a substantial section inside a
grouped page; **referenced** means a catalog row. None of these labels means the
technology was tested for your project.

## Corpus

| Area | Count | Entry point |
| --- | ---: | --- |
| Corpus pages | 289 | [Complete index](INDEX.md) |
| Navigation pages | 8 | [References](references/README.md) |
| Reference Markdown files | 297 | [`manifest.yaml`](manifest.yaml) |
| Words in corpus pages | 689,243 | Counted from `references/` |
| Unique source URLs in corpus | 1,283 | Counted from frontmatter `sources` |
| Languages catalogued | 153 | [Language index](indexes/languages.md) |
| Languages with a dedicated folder | 30 | [Language index](indexes/languages.md) |
| Framework pages | 18 | [Frameworks](references/frameworks/README.md) |
| Library pages | 18 | [Libraries](references/libraries/README.md) |
| Framework/library entries | 141 | [Framework and library index](indexes/frameworks.md) |
| Platform folders | 7 | [Platforms](references/platforms/README.md) |
| Application-type folders | 18 | [Application types](references/application-types/README.md) |
| Engineering folders | 23 | [Engineering](references/engineering/README.md) |
| Development tool entries | 119 | [Tool index](indexes/tools.md) |

Status of the 289 corpus pages:

| Status | Pages | Meaning |
| --- | ---: | --- |
| verified | 64 | Structure, links and executable examples checked in an earlier build |
| researched | 225 | Written against linked documentation; examples not executed end to end |
| needs-review | 0 | None at this build |
| draft | 0 | None at this build |

## Batch 1 — 2026-12-13

| Result | Count |
| --- | ---: |
| New corpus pages | 44 |
| New language pages | 16 |
| New framework pages | 10 |
| New library pages | 8 |
| New application-type pages | 6 |
| New advanced-engineering pages | 4 |
| New words in page bodies | 83,304 |
| New pages marked `researched` | 44 |
| New pages marked `verified` | 0 |
| New examples executed | 0 |
| Unique source URLs cited by new pages | 218 |

The batch selection and overlap boundaries are in
[RESEARCH_COVERAGE_MAP.md](RESEARCH_COVERAGE_MAP.md). The validation record is
in [research/expansion-batch-1.md](research/expansion-batch-1.md).

## Batch 2 — 2026-12-13

| Result | Count |
| --- | ---: |
| New corpus pages | 40 |
| New language pages | 16 |
| New framework pages | 8 |
| New library pages | 8 |
| New application-type pages | 4 |
| New advanced-engineering pages | 4 |
| New words in page bodies | 94,721 |
| New pages marked `researched` | 40 |
| New pages marked `verified` | 0 |
| New examples executed | 0 |
| Source entries on new pages | 253 |
| Unique source URLs cited by new pages | 251 |
| Unique source URLs returning HTTP 200 | 250 |
| Unique source URLs returning HTTP 403 | 1 (Intel SDM index) |
| Transport failures | 0 |

The gap analysis, all 40 paths and the overlap boundaries are in
[research/gap-analysis-batch-2.md](research/gap-analysis-batch-2.md). The
validation record is in
[research/expansion-batch-2.md](research/expansion-batch-2.md).

## Languages

| State | Count | Meaning |
| --- | ---: | --- |
| Index row: dedicated folder | 30 | A page under `languages/<name>/` |
| Index row: family page | 112 | A substantial section in a multi-language page |
| Index row: catalog-only | 11 | No separate language page |
| **Index total** | **153** | Unique rows in the live index |
| Wider catalog entries | 214 | Language, dialect and DSL entries in `language-catalog.md` |
| Catalog rows labelled catalog summary | 103 | One-line orientations inside the wider catalog |

The live index parses to 153 unique rows. Batch 1's audit recorded 151; this
dashboard uses the live row count and does not invent a language to close the
difference. The wider catalog has 214 entries, and the 32 directories under
`languages/` are 30 languages plus `catalog/` and `families/`. These are
registry, catalog and directory counts, not competing language totals. The
index's 11 catalog-only rows are normalized languages without a page; the
catalog's 103 summary rows also include DSLs, shader languages and dialects.

Thirty languages have dedicated coverage: Python, Rust, C, C++, C#, Go, Java,
Kotlin, Swift, JavaScript, TypeScript, PHP, Ruby, Dart, Lua, Elixir, Erlang,
Scala, Zig, Julia, SQL, Bash, Haskell, OCaml, F#, R, Nim, Crystal, PowerShell
and Assembly. Batch 2 added the last eight and removed their duplicate family
sections, leaving one canonical owner per language.

## Frameworks and libraries

| Collection | Count | Detail |
| --- | ---: | --- |
| Framework implementation pages | 18 | React, Vue, Svelte, Next.js, Angular, NestJS, FastAPI, Django, Axum, Spring Boot, ASP.NET Core, Laravel, Tauri, Electron, Qt, Flutter, Godot, Unity |
| Framework/library index entries | 141 | Every row in [the index](indexes/frameworks.md) |
| Library ecosystem folders | 6 | Rust, Python, JavaScript/TypeScript, C++, .NET, JVM |
| Library implementation pages | 18 | Tokio, Serde, SQLx, reqwest, Pydantic, SQLAlchemy, NumPy, Pandas, HTTPX, React Query, Three.js, Zod, OpenCV, OpenSSL, SDL2, .NET, EF Core, JVM |

Most of the 141 framework/library entries remain grouped inside a language,
application, platform or comparison page. A grouped row is documentation, not
test evidence.

## Applications and engineering

| Area | Folders | Pages | Latest additions (batch 2) |
| --- | ---: | ---: | --- |
| Application types | 18 | 32 | Communication, synchronization, embedded, real-time web |
| Engineering disciplines | 23 | 111 | Application lifecycle, configuration/secrets, state, caching |

Application categories now cover desktop, web, backend, mobile, games, mods,
plugins, Discord bots and plugins, developer tools, CLI, database applications,
automation, media, system utilities, embedded, communication, synchronization,
real-time web, GraphQL and API services. Engineering now includes method,
architecture, application lifecycle, algorithms, cloud, cryptography, reverse
engineering, production, security, configuration, state, data, networking,
testing, debugging, performance, caching, operations, AI, tooling, project
lifecycle and maintenance.

## Evidence and source state

| Claim | State |
| --- | --- |
| New pages have checked internal links and frontmatter | Yes — batch validation |
| New pages have HTTP-checked source URLs | Batch 2: 253 entries, 251 unique; 250 returned 200, 1 returned 403 (Intel SDM index), 0 transport failures |
| New pages were compiled or executed | No |
| New pages claim benchmark, latency or memory numbers | No |
| New pages claim production testing | No |
| Existing verified pages prove this batch | No — verified status is page-specific and historical |
| Account skill contains the new pages | No — remote edition remains pinned to the pre-batch tree until a published commit exists |

## Platforms and tools

| Platform | Canonical page | Coverage |
| --- | --- | --- |
| Linux | [Linux](references/platforms/linux/linux.md) | Documented |
| Windows | [Windows](references/platforms/windows/windows.md) | Documented |
| macOS | [macOS compatibility](references/platforms/macos/macos-compatibility.md) | Partial |
| Android | [Android](references/application-types/mobile/android.md) | Documented |
| iOS / iPadOS | [Apple platforms](references/application-types/mobile/apple.md) | Partial |
| BSD / ChromeOS | [macOS, BSD and ChromeOS](references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md) | Partial |
| Embedded / cloud | [Embedded and cloud](references/platforms/embedded-cloud/embedded-and-cloud.md) | Partial |
| Cross-platform | [Strategy](references/platforms/cross-platform/strategy-and-abstraction.md) | Documented |

## Remote edition

| Property | Value |
| --- | --- |
| Active pin | `5bf104612637df6c35dc6d1203ec80eae71bd63e` |
| Layout | `technology-first` |
| Remote paths | 184 (account pin) |
| Remote corpus | 205 pages; the 84 expansion pages are not in the account copy |
| Account copy | Not updated by this repository |
| Local remote-edition dry run | 46,066 bytes, 262 paths, 0 missing; not written |
| Rebuild trigger | After an approved commit is pushed to `origin/main` |

## Missing or partial

| Area | Gap | State |
| --- | --- | --- |
| Priority languages | All named priority languages now have dedicated folders | Covered; grouped languages remain partial |
| Frameworks | Solid, Astro, Nuxt, Remix, Hono, Actix Web, GTK, Unreal and Bevy remain grouped | Partial |
| Libraries | Most ecosystem libraries remain grouped in language or application pages | Partial |
| Algorithms | One survey page added; no per-algorithm implementations | Partial |
| Cryptography | Primitive and key-lifecycle guidance added; no cryptographic review claimed | Partial |
| Reverse engineering | Legal and static/dynamic method added; no tool execution claimed | Partial |
| Cloud | Architecture governance added; no provider deployment tested | Partial |
| Tested examples | 0 new examples executed in this batch | Missing |
| Native Windows/macOS/mobile runs | Not executed in this batch | Missing |
| Account skill | Not rebuilt because no batch commit has been published | Blocked on publication |

## Validation

The batch check covers frontmatter parsing, topic/path equality, duplicate
bodies and titles, relative links, `related` targets, code-fence balance,
source URLs, manifest/page counts, index targets and the `SKILL.md` size limit.
See [research/expansion-batch-1.md](research/expansion-batch-1.md) and
[research/expansion-batch-2.md](research/expansion-batch-2.md) for commands and
results. A passing documentation check is not an execution test.
