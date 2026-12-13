# Universal Software Engineering

A knowledge base for AI coding agents that must write, review and ship software
on real machines. Two balanced research expansions added 84 substantive pages
on 2026-12-13; see [the coverage map](RESEARCH_COVERAGE_MAP.md),
[batch 1](research/expansion-batch-1.md), [batch 2](research/expansion-batch-2.md)
and [the dashboard](DASHBOARD.md). `SKILL.md` is the entry point: operating rules,
the work loop, routing tables, cross-cutting rules, and the verification and
reporting contracts.

**Account skill:** upload `remote-edition/SKILL.md`, not the root `SKILL.md`.
The root file is the local edition for project installs. The expansions added 84
pages to the local edition, and the remote file is rebuilt at the published
commit. The account edition is last known to use the pre-batch 205-page pin
until you upload the rebuilt file. Do not upload the old file as if it contained
the batch.

## Browse by language

The language index normalizes 153 language rows to one canonical page each.
Thirty languages now have a dedicated folder. The 32 directories under
`references/languages/` are those 30 languages plus `catalog/` and `families/`;
the wider catalog has 214 language, dialect and DSL entries. Multi-language
comparison pages stay at one canonical location in `languages/families/`.

| Language | Canonical page | Language | Canonical page |
| --- | --- | --- | --- |
| Python | [python](references/languages/python/python.md) | Rust | [rust](references/languages/rust/rust.md) |
| C | [c](references/languages/c/c.md) | C++ | [cpp](references/languages/cpp/cpp.md) |
| C# | [csharp-dotnet](references/languages/csharp/csharp-dotnet.md) | Go | [go](references/languages/go/go.md) |
| Java | [java](references/languages/java/java.md) | Kotlin | [kotlin](references/languages/kotlin/kotlin.md) |
| JavaScript | [javascript](references/languages/javascript/javascript.md) | TypeScript | [typescript](references/languages/typescript/typescript.md) |
| PHP | [php](references/languages/php/php.md) | Ruby | [ruby](references/languages/ruby/ruby.md) |
| Swift | [swift](references/languages/swift/swift.md) | Dart | [dart](references/languages/dart/dart.md) |
| Lua | [lua](references/languages/lua/lua.md) | Elixir | [elixir](references/languages/elixir/elixir.md) |
| Erlang | [erlang](references/languages/erlang/erlang.md) | Scala | [scala](references/languages/scala/scala.md) |
| Zig | [zig](references/languages/zig/zig.md) | Julia | [julia](references/languages/julia/julia.md) |
| SQL | [sql](references/languages/sql/sql.md) | Bash | [bash](references/languages/bash/bash.md) |
| Haskell | [haskell](references/languages/haskell/haskell.md) | OCaml | [ocaml](references/languages/ocaml/ocaml.md) |
| F# | [fsharp](references/languages/fsharp/fsharp.md) | R | [r](references/languages/r/r.md) |
| Nim | [nim](references/languages/nim/nim.md) | Crystal | [crystal](references/languages/crystal/crystal.md) |
| PowerShell | [powershell](references/languages/powershell/powershell.md) | Assembly | [assembly](references/languages/assembly/assembly.md) |

[All 153 languages](indexes/languages.md). Every priority language now has its
own folder; other catalogued languages remain grouped.

## Browse by framework

Eighteen frameworks now have implementation folders and pages. The wider index
lists 141 framework and library entries; the rest stay in the language,
application or platform page that owns them.

[React](references/frameworks/react/react.md) ·
[Vue](references/frameworks/vue/vue.md) ·
[Svelte](references/frameworks/svelte/svelte.md) ·
[Next.js](references/frameworks/nextjs/nextjs.md) ·
[Angular](references/frameworks/angular/angular.md) ·
[NestJS](references/frameworks/nestjs/nestjs.md) ·
[FastAPI](references/frameworks/fastapi/fastapi.md) ·
[Django](references/frameworks/django/django.md) ·
[Axum](references/frameworks/axum/axum.md) ·
[Spring Boot](references/frameworks/spring-boot/spring-boot.md) ·
[ASP.NET Core](references/frameworks/aspnet-core/aspnet-core.md) ·
[Laravel](references/frameworks/laravel/laravel.md) ·
[Tauri](references/frameworks/tauri/tauri.md) ·
[Electron](references/frameworks/electron/electron.md) ·
[Qt](references/frameworks/qt/qt.md) ·
[Flutter](references/frameworks/flutter/flutter.md) ·
[Godot](references/frameworks/godot/godot.md) ·
[Unity](references/frameworks/unity/unity.md) ·
[Framework entry point](references/frameworks/README.md) ·
[Framework and library index](indexes/frameworks.md).

## Browse by library ecosystem

Libraries are documented inside their ecosystem page. Six ecosystem collections
hold 18 pages; other libraries are catalogued in the index.

[Rust](references/libraries/rust/tokio.md) ·
[Python](references/libraries/python/pydantic.md) ·
[JavaScript](references/libraries/javascript/react-query.md) ·
[C++](references/libraries/cpp/opencv.md) ·
[.NET](references/libraries/dotnet/dotnet.md) ·
[JVM](references/libraries/jvm/jvm.md) ·
[NumPy](references/libraries/python/numpy.md) ·
[OpenSSL](references/libraries/cpp/openssl.md) ·
[Zod](references/libraries/javascript/zod.md) ·
[HTTPX](references/libraries/python/httpx.md) ·
[reqwest](references/libraries/rust/reqwest.md) ·
[Library catalog](references/libraries/README.md) ·
[Framework and library index](indexes/frameworks.md).

## Browse by platform

[Linux](references/platforms/linux/linux.md) ·
[Windows](references/platforms/windows/windows.md) ·
[macOS](references/platforms/macos/macos-compatibility.md) ·
[Mobile](references/application-types/mobile/mobile.md) ·
[Cross-platform](references/platforms/cross-platform/strategy-and-abstraction.md) ·
[Embedded and cloud](references/platforms/embedded-cloud/embedded-and-cloud.md) ·
[WSL and containers](references/platforms/wsl-containers/wsl-and-containers.md)

[Platform catalog](references/platforms/README.md) ·
[Operating system index](indexes/operating-systems.md).

## Browse by application type

[Backend services](references/application-types/backend-services/apis-and-networking.md) ·
[Web](references/application-types/web/frontend.md) ·
[Mobile](references/application-types/mobile/mobile.md) ·
[Desktop](references/application-types/desktop/advanced-desktop.md) ·
[Games](references/application-types/games/game-development.md) ·
[Plugins and extensions](references/application-types/plugins/browser-extensions-and-plugins.md) ·
[Discord clients and plugins](references/application-types/discord/discord-clients-and-plugins.md) ·
[Game mods](references/application-types/game-mods/game-mods.md) ·
[Developer tools](references/application-types/developer-tools/developer-tools.md) ·
[CLI](references/application-types/cli/cli-applications.md) ·
[Media and system tools](references/application-types/media/media-and-system-applications.md) ·
[Database applications](references/application-types/database-applications/database-applications.md) ·
[Automation tools](references/application-types/automation/automation-tools.md) ·
[GraphQL services](references/application-types/graphql/graphql-services.md) ·
[Communication apps](references/application-types/communication/communication-applications.md) ·
[Synchronization tools](references/application-types/synchronization/synchronization-tools.md) ·
[Embedded apps](references/application-types/embedded/embedded-applications.md) ·
[Real-time web](references/application-types/web/real-time-web-applications.md) ·
[Application catalog](references/application-types/catalog/application-catalog.md)

[Application-type catalog](references/application-types/README.md) ·
[Application-type index](indexes/application-types.md).

## Browse by engineering topic

[Method](references/engineering/method/engineering-workflow.md) ·
[Repository engineering](references/engineering/repository/index.md) ·
[Autonomous execution](references/engineering/autonomy/index.md) ·
[Project lifecycle](references/engineering/project-lifecycle/index.md) ·
[Architecture](references/engineering/architecture/advanced-architecture.md) ·
[Application lifecycle](references/engineering/architecture/application-lifecycle.md) ·
[Design](references/engineering/design/ui-ux.md) ·
[Configuration and secrets](references/engineering/design/application-configuration-and-secrets.md) ·
[State management](references/engineering/design/application-state-management.md) ·
[Production](references/engineering/production/index.md) ·
[Security](references/engineering/security/quality-security.md) ·
[Testing](references/engineering/testing/testing.md) ·
[Debugging](references/engineering/debugging/debugging.md) ·
[Performance](references/engineering/performance/performance.md) ·
[Caching](references/engineering/performance/application-caching.md) ·
[Databases](references/engineering/databases/databases.md) ·
[Algorithms](references/engineering/algorithms/algorithms-and-data-structures.md) ·
[Cryptography](references/engineering/cryptography/cryptography-engineering.md) ·
[Reverse engineering](references/engineering/reverse-engineering/reverse-engineering.md) ·
[Cloud architecture](references/engineering/cloud/cloud-architecture.md) ·
[Networking](references/engineering/networking/advanced-networking.md) ·
[Deployment](references/engineering/deployment/ci-cd-and-release.md) ·
[Operations](references/engineering/operations/observability-and-incidents.md) ·
[Tooling](references/engineering/tooling/build-systems.md) ·
[AI](references/engineering/ai/ml-and-inference.md)

[Engineering catalog](references/engineering/README.md) ·
[Tool index](indexes/tools.md).

## Browse by development tool

Build systems, compilers, debuggers, test runners, packaging tools, CI systems
and editors are indexed by task:

- [Tool index](indexes/tools.md)
- [Build systems](references/engineering/tooling/build-systems.md)
- [Compilers and linking](references/engineering/tooling/compilers-and-linking.md)
- [Editors and toolchains](references/engineering/tooling/editors-and-toolchains.md)
- [Technology index](indexes/technologies.md)

## Complete catalog

- [INDEX.md](INDEX.md) — every one of the 289 corpus pages, by category and folder.
- [DASHBOARD.md](DASHBOARD.md) — counts, batch results and coverage states.
- [Research coverage map](RESEARCH_COVERAGE_MAP.md) — gap analysis, overlaps and batch selection.
- [MIGRATION.md](MIGRATION.md) — complete old-path-to-new-path map.
- [manifest.yaml](manifest.yaml) — paths, counts and metadata for all 297 Markdown files.

## Repository contents

```text
SKILL.md       local edition; paths are relative to this repository
INDEX.md       complete page catalog
DASHBOARD.md   technology coverage dashboard
MIGRATION.md   old-to-new migration map
manifest.yaml  machine-readable inventory
references/    289 corpus pages + 8 navigation pages
├── languages/         30 dedicated language folders + families, catalog
├── frameworks/        18 framework implementation guides
├── libraries/         6 ecosystem collections and 18 pages
├── platforms/         7 platform folders
├── application-types/ 18 application categories
└── engineering/       23 engineering disciplines
indexes/       lookup tables for languages, frameworks, systems and tools
templates/     34 output formats for plans, reviews, tests and releases
research/      authoring policy, source policy and verification ledgers
remote-edition/ one-file account edition + verified pin builder
```

The `labs/`, `evaluations/`, `reports/` and `scripts/` paths named inside older
corpus pages are history from the source repository. The published dashboard is
`DASHBOARD.md` above.

## Use with Freebuff

```bash
git clone https://github.com/polar421/universal-software-engineering.git
cd universal-software-engineering
mkdir -p /path/to/project/.agents/skills/universal-software-engineering
cp -r SKILL.md references indexes templates research \
  /path/to/project/.agents/skills/universal-software-engineering/
```

Freebuff Desktop and the CLI read `.agents/skills` in the project. Restart the
app and start a new chat.

## Use with Codex

Codex reads the same `.agents/skills` folder, in the working folder and its
parents up to the repository root, and `~/.agents/skills` for every project.
The Freebuff install above also works in Codex; do not make a second copy.

Start Codex in the project root. Run `/skills` to confirm the skill appears,
then type `$universal-software-engineering` to select it. Codex can also choose
it when the request matches the description. If it does not appear, restart
Codex.

For every project, copy the folder to `~/.agents/skills/`:

```bash
SKILL=/path/to/universal-software-engineering
mkdir -p ~/.agents/skills/universal-software-engineering
cp -r "$SKILL"/SKILL.md "$SKILL"/references "$SKILL"/indexes \
  "$SKILL"/templates "$SKILL"/research \
  ~/.agents/skills/universal-software-engineering/
```

Codex documentation: <https://developers.openai.com/codex/skills>

## Use with Claude Code

Claude Code reads `.claude/skills` in the project and `~/.claude/skills` for
every project. It does not read `.agents/skills`, so make a second copy in its
own folder:

```bash
SKILL=/path/to/universal-software-engineering
mkdir -p /path/to/project/.claude/skills/universal-software-engineering
cp -r "$SKILL"/SKILL.md "$SKILL"/references "$SKILL"/indexes \
  "$SKILL"/templates "$SKILL"/research \
  /path/to/project/.claude/skills/universal-software-engineering/
```

For every project, use `~/.claude/skills/universal-software-engineering/` as
the destination. Start Claude Code in the project, then run
`/universal-software-engineering`, or describe the task and let it select the
skill. Run `/skills` to confirm it appears. Use the full folder, not the
one-file account edition, so the reference pages are on disk.

Claude Code documentation: <https://code.claude.com/docs/en/skills>

## Use in every chat

Upload `remote-edition/SKILL.md` in **Settings -> Skills -> Upload**. It is one
file, under 50 KB, inside the 100-file and 2.5 MB limits. The repository copy is
rebuilt at the published technology-first commit. Its pin, layout, size and path
count are recorded in `remote-edition/pin.json` and checked against GitHub.
The account copy is last known to use the older pin until you upload the rebuilt
file.

The account copy is not changed by this repository. Upload this file again to
replace the copy in your account. The repository cannot verify the account copy.
See `remote-edition/README.md` for upload and later pin changes.

## Licence

Provided for use with Freebuff. Third-party documentation remains under its own
licence.
