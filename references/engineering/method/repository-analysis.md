---
title: "Repository analysis: understanding a codebase before changing it"
topic: "engineering/method/repository-analysis"
scope: "A repeatable method for mapping an unfamiliar repository, its build, entry points, data flow and history"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://git-scm.com/docs
  - https://docs.github.com/en/actions
  - https://cmake.org/documentation/
related:
  - references/engineering/method/engineering-workflow.md
  - references/engineering/tooling/build-systems.md
  - references/languages/catalog/language-catalog.md
---

# Repository analysis

An unfamiliar repository is a system with history, conventions and hidden
couplings. The goal of analysis is not to read everything; it is to build a map
accurate enough to change one part without breaking another.

## When to use this page

- Opening a repository for the first time.
- Inheriting a service, library, monorepo or legacy application.
- Planning a migration, upgrade or port.
- Investigating a bug whose location is unknown.
- Reviewing a change and needing to know what else depends on it.

For the overall task procedure see `method/engineering-workflow.md`. For build
systems specifically see `tooling/build-systems.md`.

## Contents

1. The first fifteen minutes
2. Build and dependency map
3. Entry points by ecosystem
4. Recovering the architecture
5. Data and state
6. Generated, vendored and dead code
7. Git archaeology
8. Monorepos
9. Legacy code tactics
10. Recording what you learned
11. Failure modes
12. Verification

## 1. The first fifteen minutes

Start broad and cheap. Do not open the largest source file first.

```bash
pwd
ls -la
find . -maxdepth 2 -name 'README*' -o -name 'CONTRIBUTING*' -o -name 'AGENTS.md' -o -name 'CLAUDE.md'
git status --short
git log --oneline -20
git branch -a --sort=-committerdate | head
```

Then find the manifests that identify the stack:

```bash
find . -maxdepth 3 \( \
  -name 'package.json' -o -name 'pnpm-lock.yaml' -o -name 'Cargo.toml' \
  -o -name 'go.mod' -o -name 'pyproject.toml' -o -name 'requirements*.txt' \
  -o -name 'pom.xml' -o -name 'build.gradle*' -o -name '*.csproj' \
  -o -name 'CMakeLists.txt' -o -name 'meson.build' -o -name 'Makefile' \
  -o -name 'flake.nix' -o -name 'composer.json' -o -name 'Gemfile' \
  -o -name 'mix.exs' -o -name 'Package.swift' \) -print
```

Also inspect:

- `.github/workflows/`, `.gitlab-ci.yml`, `Jenkinsfile`, `azure-pipelines.yml`
  — CI reveals the real build commands, supported versions and test matrix.
- `.tool-versions`, `.nvmrc`, `rust-toolchain.toml`, `global.json`, `.python-version`
  — pinned toolchains.
- `docker-compose.yml`, `Dockerfile`, `devcontainer.json` — services and
  dependencies needed to run locally.
- `LICENSE` — what you may do with the code.
- `docs/`, `adr/`, `CHANGELOG.md` — design intent and history.

Write down: language(s), build tool, test command, run command, database,
external services, target platforms, current branch state.

## 2. Build and dependency map

Identify the graph, not just the list:

```bash
# Rust
cargo metadata --no-deps --format-version 1
cargo tree -e features | head -80

# Node
npm ls --depth=0
npx depcheck

# Python
python -m pip list --format=freeze
python -m pipdeptree

# Go
go list -m all
go mod graph | head

# .NET
dotnet list package --include-transitive

# Java/Kotlin
./gradlew dependencies --configuration runtimeClasspath
```

For each significant dependency, ask:

- Is it used directly, or only transitively?
- Is it maintained for the versions/targets in use?
- Does it bring native code, a runtime, or a licence obligation?
- Is there a platform-specific variant?
- Could the standard library replace it?

Native dependencies are the usual cross-platform blocker. Look for `build.rs`,
`binding.gyp`, `*-sys` crates, CMake `find_package`, `pkg-config`, DLLs, `.so`
files and vendored source.

## 3. Entry points by ecosystem

| Ecosystem | Entry point signals |
| --- | --- |
| Rust | `src/main.rs`, `src/bin/*.rs`, `[lib]`, workspace members |
| C/C++ | `main`, CMake targets, `add_executable`, exported symbols |
| Go | `package main`, `cmd/*/main.go`, `func main` |
| Python | `__main__.py`, console scripts in `pyproject.toml`, WSGI/ASGI app object |
| Node | `package.json` `main`/`exports`/`bin`, framework route directories |
| .NET | `Program.cs`, `Main`, `*.csproj` `OutputType`, ASP.NET `Program` |
| Java/Kotlin | `public static void main`, Spring `@SpringBootApplication`, Android manifest |
| Swift | `@main`, `AppDelegate`, `main.swift`, `Package.swift` executable |
| PHP | `public/index.php`, framework bootstrap, Composer `bin` |
| Ruby | `config.ru`, `bin/rails`, gem executables |

Follow the call chain from the entry point to the area of interest. Do not read
every file in between; read the interfaces and the data passed.

## 4. Recovering the architecture

Look for boundaries before patterns:

- **Module/package layout**: directories named by domain or by technical layer.
- **Imports**: who depends on whom. Cycles are a smell; a shared "utils" module
  that everything imports is a coupling hub.
- **Public API**: exported symbols, route tables, OpenAPI/protobuf schemas.
- **Contracts**: interfaces, traits, abstract classes, message schemas.
- **Configuration**: what varies by environment and where it enters.
- **Cross-cutting concerns**: logging, auth, transactions, error mapping.

Useful commands:

```bash
# TypeScript/JavaScript import graph (rough)
grep -rhoE 'from ["'\''][^"'\'']+' src | sort | uniq -c | sort -rn | head -30

# Rust module tree
cargo modules generate tree 2>/dev/null || find src -name '*.rs' | sort

# Python import frequency
grep -rhoE '^(from|import) [a-zA-Z0-9_.]+' --include='*.py' . | sort | uniq -c | sort -rn | head

# Routes (framework-dependent)
grep -rnE '\.(get|post|put|patch|delete)\(' --include='*.ts' --include='*.js' src | head -40
```

Draw a diagram with three to seven boxes. If it needs twenty, you are documenting
files, not architecture.

## 5. Data and state

Find the source of truth before changing behaviour:

- Database schema and migrations (`migrations/`, `db/`, EF migrations,
  Alembic, Rails `db/schema.rb`, Prisma schema).
- ORM models and their relations.
- Caches and queues: Redis keys, job payloads, topic names.
- File formats written or read, including version fields.
- Client-side storage: localStorage, IndexedDB, preferences, registry.
- In-memory state that survives requests or process lifetime.

Ask: what happens to existing data if this change ships? Is a migration needed?
Is it reversible? What reads the old format?

## 6. Generated, vendored and dead code

- Generated: `*.pb.go`, `*_generated.*`, `dist/`, `build/`, `target/`,
  `node_modules/`, `vendor/`, minified assets. Read the source, not the output.
- Vendored: third-party source committed into the tree. Do not edit it unless
  the project's convention says to; record the patch separately.
- Dead code: unused modules, feature-flagged paths, legacy migrations. Do not
  delete on sight; check references and history first.
- Build artifacts in the working tree can mask a broken build. Verify from a
  clean checkout or after removing ignored artifacts.

## 7. Git archaeology

History answers "why" better than comments do.

```bash
git log --oneline --graph --decorate -30
git log -S 'functionName' --oneline -- path/    # when a string appeared/disappeared
git log -L 40,80:path/file.ts                  # line history
git blame -w -C -L 40,80 path/file.ts          # who/when/which commit
git show <commit> --stat
git bisect start && git bisect bad && git bisect good <tag>
```

Rules:

- Blame identifies a commit, not a culprit. Read the commit message and the
  surrounding change.
- A deleted feature may have been removed for a reason recorded in an issue or
  changelog; look before restoring it.
- `git log -S` is the fastest way to find when a constant, flag or API name
  changed.
- Do not rewrite history to "clean up" without explicit authorization.

## 8. Monorepos

- Find the workspace definition: `pnpm-workspace.yaml`, Cargo workspace,
  Gradle settings, Bazel `WORKSPACE`/`MODULE.bazel`, Nx/Turborepo config.
- Identify shared packages and their consumers; changes to shared code have a
  large blast radius.
- Respect project boundaries: do not import another app's internals.
- Run the affected project's checks, not the whole repo, unless the change
  touches shared code.
- Watch for duplicated configuration and version skew across packages.

## 9. Legacy code tactics

When there are no tests and the code is tangled:

1. Characterise the current behaviour with a few end-to-end tests or golden
   outputs before changing it.
2. Introduce a seam (interface, wrapper, dependency injection) around the part
   you need to change.
3. Make the smallest behaviour-preserving refactor, verify, then change
   behaviour.
4. Avoid a full rewrite unless the user explicitly chooses one; strangler
   patterns migrate incrementally.
5. Record undocumented behaviour you had to preserve; it is now a requirement.

## 10. Recording what you learned

Produce a short repository map and keep it with the task notes:

```text
Repo: billing-service
Stack: Go 1.27, PostgreSQL 17, chi router, sqlc, Docker
Build: make build (go build ./cmd/api), make test (go test ./...)
Entry: cmd/api/main.go -> internal/http/router.go -> internal/handlers
Data: migrations/ (goose), sqlc queries in internal/db/query
Jobs: internal/worker (asynq), Redis
Platforms: linux/amd64 container; no Windows target
Conventions: errors wrapped with %w, table tests, no ORM
Risks: global logger in handlers, no request timeout on /export
```

This map is the difference between a change that fits and one that fights the
codebase.

## 11. Failure modes

| Failure | Consequence | Fix |
| --- | --- | --- |
| Reading only the file named in the ticket | Missed callers and shared state | Import/reference search |
| Trusting README build steps | Stale commands, wrong toolchain | Read CI and lockfiles |
| Editing generated code | Change lost on regeneration | Find the source and generator |
| Ignoring migrations | Data loss or failed deploy | Check schema and upgrade path |
| Assuming one platform | Build breaks on the other target | Check CI matrix and platform code |
| Treating vendored code as first-party | Unmaintainable patch | Isolate or upstream the change |
| No baseline test run | Cannot distinguish your breakage | Run the suite before editing |

## 12. Verification

- The project builds from a clean checkout using the documented commands.
- The test suite runs and its baseline failures are known.
- The entry point starts with the documented configuration.
- Your repository map predicts the files affected by a sample change; verify
  with a search.
- `git status` shows only intended changes before you finish.

## Sources

- Git documentation, https://git-scm.com/docs
- GitHub Actions documentation, https://docs.github.com/en/actions
- CMake documentation, https://cmake.org/documentation/

## Related

- `references/engineering/method/engineering-workflow.md` for the task procedure.
- `references/engineering/tooling/build-systems.md` for build-system specifics.
- `references/engineering/method/architecture-selection.md` for design after analysis.
