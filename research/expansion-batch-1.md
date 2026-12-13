---
title: "Research expansion batch 1: results and validation"
topic: "research/expansion-batch-1"
scope: "What the 44-page first batch added, what was checked, source results and remaining limitations"
status: verified
last_verified: 2026-12-13
confidence: high
sources: []
related:
  - RESEARCH_COVERAGE_MAP.md
  - DASHBOARD.md
  - research/authoring-guide.md
  - research/source-policy.md
---

# Research expansion batch 1

This is the result record for the first controlled expansion batch. The
pre-batch audit and selection rationale are in
[RESEARCH_COVERAGE_MAP.md](../RESEARCH_COVERAGE_MAP.md). The corpus now has 249
pages; this batch added 44 and made no unsupported execution claim.

## What was added

| Area | Pages | Files |
| --- | ---: | --- |
| Languages | 16 | Java, Kotlin, Swift, JavaScript, TypeScript, PHP, Ruby, Dart, Lua, Elixir, Erlang, Scala, Zig, Julia, SQL, Bash |
| Frameworks | 10 | React, Vue, Svelte, Next.js, FastAPI, Django, Axum, Spring Boot, Tauri, Flutter |
| Libraries | 8 | Tokio, Serde, SQLx, Pydantic, SQLAlchemy, TanStack Query, Three.js, OpenCV |
| Applications | 6 | Discord, game mods, developer tools, database applications, automation, GraphQL |
| Advanced engineering | 4 | Algorithms and data structures, reverse engineering, cryptography, cloud architecture |

The exact paths are listed in the batch table of the coverage map. Each new
page has `status: researched`, a purpose, model, failure modes, verification,
sources and related links. Most use the common working-knowledge, testing,
security and performance headings; seven library and application pages use
task-specific H2 names. No page is marked `verified`.

### Language pages

`references/languages/java/java.md`,
`references/languages/kotlin/kotlin.md`,
`references/languages/swift/swift.md`,
`references/languages/javascript/javascript.md`,
`references/languages/typescript/typescript.md`,
`references/languages/php/php.md`,
`references/languages/ruby/ruby.md`,
`references/languages/dart/dart.md`,
`references/languages/lua/lua.md`,
`references/languages/elixir/elixir.md`,
`references/languages/erlang/erlang.md`,
`references/languages/scala/scala.md`,
`references/languages/zig/zig.md`,
`references/languages/julia/julia.md`,
`references/languages/sql/sql.md` and
`references/languages/bash/bash.md`.

### Framework pages

`references/frameworks/react/react.md`,
`references/frameworks/vue/vue.md`,
`references/frameworks/svelte/svelte.md`,
`references/frameworks/nextjs/nextjs.md`,
`references/frameworks/fastapi/fastapi.md`,
`references/frameworks/django/django.md`,
`references/frameworks/axum/axum.md`,
`references/frameworks/spring-boot/spring-boot.md`,
`references/frameworks/tauri/tauri.md` and
`references/frameworks/flutter/flutter.md`.

### Library pages

`references/libraries/rust/tokio.md`,
`references/libraries/rust/serde.md`,
`references/libraries/rust/sqlx.md`,
`references/libraries/python/pydantic.md`,
`references/libraries/python/sqlalchemy.md`,
`references/libraries/javascript/react-query.md`,
`references/libraries/javascript/threejs.md` and
`references/libraries/cpp/opencv.md`.

### Application pages

`references/application-types/discord/discord-clients-and-plugins.md`,
`references/application-types/game-mods/game-mods.md`,
`references/application-types/developer-tools/developer-tools.md`,
`references/application-types/database-applications/database-applications.md`,
`references/application-types/automation/automation-tools.md` and
`references/application-types/graphql/graphql-services.md`.

### Advanced engineering pages

`references/engineering/algorithms/algorithms-and-data-structures.md`,
`references/engineering/reverse-engineering/reverse-engineering.md`,
`references/engineering/cryptography/cryptography-engineering.md` and
`references/engineering/cloud/cloud-architecture.md`.

## Inventory result

| Measure | Before | After |
| --- | ---: | ---: |
| Corpus pages | 205 | 249 |
| Navigation pages | 7 | 8 |
| Reference Markdown files | 212 | 257 |
| Language folders | 8 (6 language folders + catalog + families) | 24 (22 language folders + catalog + families) |
| Languages with a dedicated folder | 6 | 22 |
| Framework folders/pages | 0/0 | 10/10 |
| Library folders/pages | 2/2 | 6/10 |
| Application-type folders/pages | 9/22 | 15/28 |
| Engineering folders/pages | 19/103 | 23/107 |
| Framework/library index entries | 129 parsed | 136 |
| Corpus words | 526,767 | 611,570 |

The language index had 151 parsed rows in this batch. Batch 2 rechecked the live
index and found 153 unique rows; the current dashboard uses that total. No
language was added to preserve an old number. The framework index grew by seven rows: Tokio, Serde, Pydantic, TanStack
Query, Three.js, plus the split SQLx and SQLAlchemy rows.

## Checks run

| Check | Result |
| --- | --- |
| Frontmatter parses for all reference pages | Pass |
| New-page `topic` equals path | Pass, 44/44 |
| New pages have the common heading set | 37/44; seven library/application pages use task-specific H2 names |
| New pages have Sources and Related sections | Pass, 44/44 |
| Duplicate body hashes | Pass, 0 |
| Duplicate titles and topics | Pass, 0 |
| Relative Markdown links in the tree | Pass after removing 88 stale `related` entries that pointed at private `labs/`, `evaluations/`, `reports/` or `applications/` paths |
| New-page `related` targets | Pass, all exist |
| New pages over 300 lines have a Contents block | Pass, 12/12 |
| Code fences balanced | Pass |
| Manifest path set equals the tree | Pass, 257 unique paths |
| Manifest category page counts | Pass |
| `INDEX.md` contains every corpus path | Pass, 249/249 |
| Language/framework/application index targets | Pass |
| `SKILL.md` referenced paths | Pass, 222 paths |
| `SKILL.md` byte limit | Pass, 42,147 bytes < 50,000 |
| Remote edition pin verification | Pass, 184 paths at the existing `5bf1046` pin |
| Local remote-edition dry run | Pass, 43,108 bytes and 222 paths; 0 missing |
| Remote edition regenerated with batch pages | Not done; it needs a published commit |

Existing corpus pages received only three changes: removal of dead frontmatter
links, SQL/Bash ownership notes in the two family pages, and removal of SQL/Bash
mechanics duplicated by the new canonical pages. Their `last_verified` dates
were not changed, because the technical content was not re-reviewed.

## Source URL check

The 44 pages cite 218 unique URLs. A parallel HTTP check produced:

| Result | URLs | Notes |
| --- | ---: | --- |
| HTTP 200 | 208 | Canonical documentation reachable |
| HTTP 403 to `curl` | 7 | Three OpenCV pages, the Discord Developer Policy, MySQL, the GNU Bash manual and the GNU Coreutils manual; all were readable through the page reader |
| Transport failure to `curl` | 3 | Erlang documentation pages; readable through the page reader |
| HTTP 404 or fabricated URL | 0 | None found |

A reachable URL is not proof that every statement on the page is current. The
pages avoid pinned versions, patch numbers, benchmark values and release dates.
The reader must resolve the installed version.

## What was not done

- No new code example was compiled, run, installed or benchmarked.
- No framework or library was tested against a live application.
- No Windows, macOS, mobile, GPU, cloud or production environment was used.
- No security review of a real system was performed.
- No version was pinned; the version ledger was not extended with unverified
  rows.
- At the time of batch 1, the account copy of the skill was not rebuilt.
  `remote-edition/SKILL.md` remained at the pre-batch pin, so it did not
  contain the 44 new pages.
- The 88 stale `related` entries were removed rather than restored; their
  evidence lives in the private source repository and is not part of the public
  payload.

## Next batch

Batch 2 ran after this batch passed its checks. It added the five deferred
priority languages (Haskell, OCaml, R, PowerShell, Assembly), plus F#, Nim,
Crystal, eight runtime/compiler pages, eight application and engineering pages,
and eight framework pages. See [research/expansion-batch-2.md](expansion-batch-2.md).
The examples still were not executed, so no new page is marked verified.
