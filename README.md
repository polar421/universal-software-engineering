# Universal Software Engineering

A knowledge base for AI coding agents that must write, review and ship software
on real machines. `SKILL.md` is the entry point: operating rules, the work loop,
routing tables, cross-cutting rules, and the verification and reporting
contracts.

**Account skill:** upload `remote-edition/SKILL.md`, not the root `SKILL.md`.
The root file is the local edition for project installs.

## Browse by language

The language catalog lists all 153 languages with one canonical page each. Folders
exist only for the six languages with dedicated reference pages. Multi-language
pages stay at one canonical location in `languages/families/`; there are no
generated per-language landing pages.

| Language | Canonical page | Language | Canonical page |
| --- | --- | --- | --- |
| Python | [python](references/languages/python/python.md) | Rust | [rust](references/languages/rust/rust.md) |
| C | [c](references/languages/c/c.md) | C++ | [cpp](references/languages/cpp/cpp.md) |
| C# | [csharp-dotnet](references/languages/csharp/csharp-dotnet.md) | Go | [go](references/languages/go/go.md) |
| Java | [java-kotlin](references/languages/families/java-kotlin.md) | Kotlin | [java-kotlin](references/languages/families/java-kotlin.md) |
| JavaScript | [javascript-typescript](references/languages/families/javascript-typescript.md) | TypeScript | [javascript-typescript](references/languages/families/javascript-typescript.md) |
| PHP | [php-ruby](references/languages/families/php-ruby.md) | Ruby | [php-ruby](references/languages/families/php-ruby.md) |
| Swift | [swift-objective-c](references/languages/families/swift-objective-c.md) | Objective-C | [swift-objective-c](references/languages/families/swift-objective-c.md) |

[All 153 languages](indexes/languages.md).

## Browse by framework

The index lists 130 unique framework and library entries. Framework guidance
lives inside the language or application page that owns it; no framework has a
separate folder or a generated summary page.

[Framework and library index](indexes/frameworks.md).

## Browse by library ecosystem

Libraries are documented inside their language or platform page. The .NET and JVM
collections have dedicated folders; other ecosystems are catalogued in the index.

[.NET](references/libraries/dotnet/dotnet.md) ·
[JVM](references/libraries/jvm/jvm.md) ·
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
[CLI](references/application-types/cli/cli-applications.md) ·
[Media and system tools](references/application-types/media/media-and-system-applications.md) ·
[Application catalog](references/application-types/catalog/application-catalog.md)

[Application-type catalog](references/application-types/README.md) ·
[Application-type index](indexes/application-types.md).

## Browse by engineering topic

[Method](references/engineering/method/engineering-workflow.md) ·
[Repository engineering](references/engineering/repository/index.md) ·
[Autonomous execution](references/engineering/autonomy/index.md) ·
[Project lifecycle](references/engineering/project-lifecycle/index.md) ·
[Architecture](references/engineering/architecture/advanced-architecture.md) ·
[Design](references/engineering/design/ui-ux.md) ·
[Production](references/engineering/production/index.md) ·
[Security](references/engineering/security/quality-security.md) ·
[Testing](references/engineering/testing/testing.md) ·
[Debugging](references/engineering/debugging/debugging.md) ·
[Performance](references/engineering/performance/performance.md) ·
[Databases](references/engineering/databases/databases.md) ·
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

- [INDEX.md](INDEX.md) — every one of the 205 corpus pages, by category and folder.
- [DASHBOARD.md](DASHBOARD.md) — counts and coverage states.
- [MIGRATION.md](MIGRATION.md) — complete old-path-to-new-path map.
- [manifest.yaml](manifest.yaml) — paths, counts and metadata.

## Repository contents

```text
SKILL.md       local edition; paths are relative to this repository
INDEX.md       complete page catalog
DASHBOARD.md   technology coverage dashboard
MIGRATION.md   old-to-new migration map
manifest.yaml  machine-readable inventory
references/    205 corpus pages + 7 navigation pages
├── languages/         6 dedicated folders, families, catalog
├── libraries/         2 platform collections and a catalog
├── platforms/         7 platform folders
├── application-types/ 9 application categories
└── engineering/       19 engineering disciplines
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
switched to the published technology-first layout. Its active pin, layout and
size are recorded in `remote-edition/pin.json`; all 184 paths are checked
against that pin.

The account copy is not changed by this repository. Upload this file again to
replace the copy in your account. The repository cannot verify the account copy.
See `remote-edition/README.md` for upload and later pin changes.

## Licence

Provided for use with Freebuff. Third-party documentation remains under its own
licence.
