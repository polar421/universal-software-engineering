---
title: "Application types"
topic: "application-types"
scope: "Browse application categories, runtime surfaces, packaging and deep references"
status: verified
last_verified: 2026-12-13
confidence: high
sources: []
related:
  - INDEX.md
---

# Application types

The application shape decides the runtime, lifecycle, permissions and packaging
before the language. Every folder below contains real corpus pages; the complete
lookup table is [indexes/application-types.md](../../indexes/application-types.md).
The category has 18 folders and 32 pages.

| Application type | Pages | Entry point | What it covers |
| --- | --- | --- | --- |
| Backend services | 2 | [apis-and-networking](backend-services/apis-and-networking.md) | APIs, protocols, distributed systems and service architecture. |
| Application catalog | 1 | [application-catalog](catalog/application-catalog.md) | Choose the application shape before the stack. |
| CLI applications | 1 | [cli-applications](cli/cli-applications.md) | Command-line parsing, exit codes, configuration, completion and distribution. |
| Desktop applications | 1 | [advanced-desktop](desktop/advanced-desktop.md) | Native and cross-platform desktop architecture and integration. |
| Games and graphics | 4 | [advanced-graphics](games/advanced-graphics.md) | Game loops, engines, graphics APIs and GPU debugging. |
| Media and system applications | 2 | [advanced-multimedia](media/advanced-multimedia.md) | Audio/video pipelines, editors, file managers, monitors, security tools and emulators. |
| Mobile applications | 4 | [advanced-mobile](mobile/advanced-mobile.md) | Android, Apple, cross-platform frameworks and mobile release constraints. |
| Communication applications | 1 | [communication-applications](communication/communication-applications.md) | Chat, presence, calling, federation, moderation and message delivery. |
| Synchronization tools | 1 | [synchronization-tools](synchronization/synchronization-tools.md) | Local-first state, conflict resolution, transports, daemons and recovery. |
| Embedded applications | 1 | [embedded-applications](embedded/embedded-applications.md) | MCU and RTOS application structure, timing, memory, OTA and field diagnostics. |
| Plugins and extensions | 2 | [advanced-plugins](plugins/advanced-plugins.md) | Browser extensions, IDE plugins and in-application plugin systems. |
| Web applications | 6 | [advanced-web](web/advanced-web.md) | Frontend, backend, real-time delivery, frameworks and component languages. |
| Discord clients and plugins | 1 | [discord-clients-and-plugins](discord/discord-clients-and-plugins.md) | Bots, gateway apps, OAuth2, command modules and policy boundaries. |
| Game mods | 1 | [game-mods](game-mods/game-mods.md) | Loaders, content pipelines, scripting sandboxes and versioning. |
| Developer tools | 1 | [developer-tools](developer-tools/developer-tools.md) | Language servers, debug adapters, editor extensions and CLIs. |
| Database applications | 1 | [database-applications](database-applications/database-applications.md) | Schema browsers, query editors, transactions and connection security. |
| Automation tools | 1 | [automation-tools](automation/automation-tools.md) | Schedules, workflows, idempotency, secrets and recovery. |
| GraphQL services | 1 | [graphql-services](graphql/graphql-services.md) | Schemas, resolvers, authorization, complexity limits and federation. |

## Choosing a type

1. Match the user-visible product, not the implementation language.
2. Read the deep page for runtime and packaging constraints.
3. Use the [framework and library index](../../indexes/frameworks.md) for toolkits and
   [language index](../../indexes/languages.md) for toolchains.
4. Treat platform support as a test matrix, not a marketing claim.

## Related catalogs

- [Application-type index](../../indexes/application-types.md)
- [Framework and library index](../../indexes/frameworks.md)
- [Platforms](../platforms/README.md)
- [Engineering topics](../engineering/README.md)
