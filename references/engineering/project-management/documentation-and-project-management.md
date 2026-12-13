---
title: "Documentation and project management: understanding the repository, planning the change"
topic: "engineering/project-management/documentation-and-project-management"
scope: "Reading unfamiliar codebases, building plans and task breakdowns, commit and changelog conventions, ADRs and documentation formats"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://keepachangelog.com/en/1.1.0/
  - https://www.conventionalcommits.org/en/v1.0.0/
  - https://semver.org/
  - https://adr.github.io/
  - https://www.sphinx-doc.org/en/master/
  - https://www.mkdocs.org/
  - https://dotnet.github.io/docfx/
related:
  - references/engineering/method/repository-analysis.md
  - references/engineering/method/engineering-workflow.md
  - references/engineering/deployment/ci-cd-and-release.md
  - references/engineering/method/architecture-selection.md
---

# Documentation and project management

Most engineering failures that look technical are actually comprehension
failures: nobody knew which module owned the behaviour, which test covered it,
which decision constrained the design, or which version was deployed. Good
documentation is not prose added after the work; it is the artefact that lets
the next person (or the next session) make a correct change without rediscovering
the system.

## When to use this page

- Starting work in a repository you have not seen before.
- Writing an implementation plan or breaking a feature into tasks.
- Choosing commit, changelog and versioning conventions.
- Recording an architecture decision that will outlive the current task.
- Selecting a documentation toolchain for a library or service.
- Bringing stale docs back in line with the code.

The workflow itself: `references/engineering/method/engineering-workflow.md`. Deeper
repository archaeology: `references/engineering/method/repository-analysis.md`.

## Contents

- [Read the repository before writing anything](#read-the-repository-before-writing-anything)
- [Map the system](#map-the-system)
- [Write the plan](#write-the-plan)
- [Commits, changelogs and versions](#commits-changelogs-and-versions)
- [Architecture decision records](#architecture-decision-records)
- [Documentation formats](#documentation-formats)
- [Documentation as code](#documentation-as-code)
- [Issue triage and estimation](#issue-triage-and-estimation)
- [Keeping docs true](#keeping-docs-true)
- [Verification](#verification)

## Read the repository before writing anything

Read in this order. Stop as soon as you can answer "where does this behaviour
live and how is it checked?" — you do not need to read every file.

1. `README` and any `CONTRIBUTING`, `ARCHITECTURE`, `docs/` index. Note claims
   that are obviously stale; they tell you the maintenance culture.
2. Build and dependency manifests: `Cargo.toml`, `package.json` + lockfile,
   `pyproject.toml`, `go.mod`, `*.csproj`, `pom.xml`, `build.gradle`,
   `CMakeLists.txt`, `meson.build`, `Makefile`, `flake.nix`. These define the
   real toolchain.
3. CI configuration. It is the most reliable statement of how the project is
   actually built and tested, because it must work.
4. Entry points: `main`, `lib.rs`, `index.ts`, `manage.py`, `Program.cs`,
   `cmd/*/main.go`, `src-tauri/main.rs`, the executable target in CMake.
5. The directory that owns the feature named in the request, plus its tests.
6. Recent history for that path: `git log --oneline -20 -- path/`. Commit
   messages explain constraints that the code cannot.

```bash
# Establish the shape quickly
find . -maxdepth 2 -name 'README*' -o -name 'Cargo.toml' -o -name 'package.json'
git log -5 --stat
git shortlog -sn --no-merges | head -15
```

If the repository has generated code, vendored dependencies or a monorepo, find
the generator and the boundaries before editing generated files. Editing
generated output is a change that disappears on the next build.

## Map the system

Produce a dependency and flow map before designing. It does not need to be
pretty; it needs to be correct enough to predict the blast radius of a change.

| Question | Evidence to collect |
| --- | --- |
| What are the deployable units? | Build targets, Dockerfiles, package manifests |
| What calls this module? | `rg "module_name"`, import graph, route table |
| What does this module depend on? | Imports, injected interfaces, network calls |
| Where is state stored? | Database schema, files, caches, environment |
| What is the public surface? | Exported API, CLI flags, HTTP routes, events |
| What checks cover it? | Test names, fixtures, CI jobs |
| What is generated? | `build.rs`, codegen configs, `dist/`, migrations |
| What is deprecated but still used? | Comments, warnings, adapter layers |

For a service, trace one request end to end: route → handler → domain →
repository → database, plus middleware, auth and error mapping. For a desktop
app, trace one user action: event handler → state change → view update → OS
integration call. This single trace exposes more architecture than a directory
listing.

## Write the plan

A plan is a sequence of verifiable changes, not a wish list. Use this shape:

```markdown
# Implementation plan: <feature>

## Goal
<One paragraph. What changes for the user or the system.>

## Non-goals
<What this change deliberately does not do.>

## Current behaviour
<Observed, with file references and the command that showed it.>

## Approach
<The chosen design in 3-6 sentences. Why it fits the existing architecture.>

## Alternatives rejected
<Option and the concrete reason it lost.>

## Tasks
1. [ ] <change> — verify: <command or observation>
2. [ ] <change> — verify: <command or observation>

## Risks
<What could break, how it would be detected, how to revert.>

## Rollout
<Flags, migration order, compatibility window.>
```

Task rules:

- Each task is independently testable and small enough to review.
- Each task names its verification. "Add tests" is not verification; "add a
  test that fails on the old code path" is.
- Order tasks so the build stays green: add the new path, switch callers, then
  remove the old path.
- Put risky or irreversible steps late, behind a flag, or in a separate change.

## Commits, changelogs and versions

### Commit messages

Conventional Commits is a useful default because it enables tooling without
preventing prose:

```text
feat(parser): accept trailing commas in array literals

The parser rejected `[1, 2,]` even though the formatter emits it. Accept the
trailing comma and add a regression test for nested arrays.

Refs: #482
```

`type(scope): summary` with `feat`, `fix`, `docs`, `refactor`, `perf`, `test`,
`build`, `ci`, `chore`. The body explains **why**, not what the diff already
shows. Breaking changes use `!` and a `BREAKING CHANGE:` footer.

### Changelog

Keep a Changelog's structure works because users scan by category:

```markdown
## [2.4.0] - 2026-12-04

### Added
- Trailing commas in array literals (#482).

### Changed
- The default parser is now strict about duplicate keys; opt out with
  `--lenient`.

### Fixed
- Crash when a project file contained a BOM (#491).

### Deprecated
- `--legacy-parser` will be removed in 3.0.
```

Write entries for users. "Refactor parser internals" is not a changelog entry
unless it changes behaviour or performance users can observe.

### Versioning

SemVer (`MAJOR.MINOR.PATCH`) is a contract for libraries and a communication
tool for applications. State what counts as breaking in `CONTRIBUTING` or the
README. In `0.y.z`, define the minor version as the compatibility boundary. Do
not publish a "patch" that changes behaviour.

## Architecture decision records

An ADR records a decision that is expensive to reverse and surprising without
context. Keep it short and immutable; supersede rather than rewrite.

```markdown
# ADR 0007: Use SQLite for local project state

- Status: accepted
- Date: 2026-12-04
- Deciders: desktop team
- Supersedes: ADR 0003

## Context
The app needs durable local state for projects, settings and an undo history.
Expected size is under 200 MB. Multiple processes may read concurrently.

## Decision
Use a single SQLite database per user profile, in WAL mode, accessed through a
narrow repository layer.

## Consequences
- Positive: transactional, proven, zero server, easy backup (one file).
- Negative: schema migrations must be written and tested; WAL does not work on
  network filesystems.
- Neutral: we accept SQL as a second language in the codebase.

## Alternatives considered
- JSON files: no transactions, corruption risk on crash.
- Embedded key-value store: no ad-hoc queries, more custom code.
- Server database: unacceptable install burden for a desktop app.
```

Store ADRs in `docs/adr/` with a numeric prefix. Link them from the code they
constrain, so a future reader finds the reason before "fixing" the decision.

## Documentation formats

| Format | Best for | Toolchain | Watch out |
| --- | --- | --- | --- |
| Markdown | READMEs, guides, most project docs | Any; MkDocs, Docusaurus, mdBook | Tables and nested lists vary by renderer |
| reStructuredText | Python projects, mature manuals | Sphinx | Syntax is stricter; indentation matters |
| AsciiDoc | Long technical books, multi-format output | Asciidoctor | Smaller ecosystem than Markdown |
| Rustdoc | Rust API docs and doctests | `cargo doc` | Examples compile; broken links are warnings |
| Javadoc | Java/Kotlin API docs | `javadoc`, Dokka for Kotlin | HTML output is dated unless themed |
| Doxygen | C/C++ API docs, call graphs | `doxygen` | Configuration is fiddly; generated docs age |
| Sphinx | Cross-referenced manuals, Python | `sphinx-build` | Extensions add build complexity |
| MkDocs | Fast documentation sites | `mkdocs build` | Material theme is popular but not neutral |
| DocFX | .NET API + conceptual docs | `docfx` | Best when the project is already .NET |

Choose one primary system per project. Multiple generators producing overlapping
docs is how two contradictory answers appear on the same intranet.

### API documentation rules

- Document parameters, return values, errors and side effects, not just names.
- Every example must run. Doctests are the cheapest way to enforce that.
- State authentication, rate limits, idempotency and pagination for HTTP APIs.
- Publish an OpenAPI document generated from the code or the route definitions,
  and validate it in CI.
- Deprecations include the replacement and the removal version.

## Documentation as code

```text
docs/
├── index.md
├── guide/            task-oriented, for users
├── reference/        complete and precise, for lookup
├── explanation/      why the design is this way
└── adr/              decisions with dates
```

The four-part structure (tutorials, how-to, reference, explanation) prevents the
most common failure: a single "docs" page that is too shallow for experts and
too dense for newcomers.

Treat docs like code: review changes, build them in CI, check links, and fail the
build on broken references. A docs build that is allowed to fail will fail
permanently.

## Issue triage and estimation

- **Triage**: reproduce, classify (bug/feature/question/security), identify the
  owning area, set severity by user impact, and close duplicates with a pointer.
- **Bug report minimum**: version, platform, exact steps, expected vs actual,
  logs without secrets, and whether it reproduces on a clean profile.
- **Estimation**: estimate by uncertainty, not optimism. If the work needs an
  unknown API or an unrun environment, the first task is a spike with a
  timebox, not a guess in the plan.
- **Definition of done**: code, tests, docs/changelog where user-visible, and a
  verification result. "Merged" is not done if the release process has not
  produced a working artifact.

## Keeping docs true

1. Put docs next to the code they describe, and link from code comments to the
   doc that explains the invariant.
2. Delete or rewrite docs that contradict the code; a wrong doc is worse than a
   missing one.
3. Add a changelog entry in the same PR as the behaviour change.
4. Review docs on a schedule for version-sensitive pages, and mark the review
   date in frontmatter.
5. When a doc is generated (API reference, CLI help), never edit the generated
   copy by hand.

## Verification

```bash
# Links and build
python -m sphinx -W -b html docs docs/_build   # -W fails on warnings
mkdocs build --strict
mdbook build

# Prose and spelling, if configured
vale docs/
codespell docs/

# API contract
npx --yes @redocly/cli lint openapi.yaml
```

A documentation change is verified when the site builds with warnings as errors,
links resolve, code samples run or are marked untested, and the commands in it
match the project's current toolchain.

## Related

- `references/engineering/method/repository-analysis.md` — a deeper reading method.
- `references/engineering/method/architecture-selection.md` — what ADRs should record.
- `references/engineering/deployment/ci-cd-and-release.md` — changelog automation and release notes.
- `references/engineering/method/evidence-and-reporting.md` — claim labelling and citations.

## Sources

- <https://keepachangelog.com/en/1.1.0/>
- <https://www.conventionalcommits.org/en/v1.0.0/>
- <https://semver.org/>
- <https://adr.github.io/>
- <https://www.sphinx-doc.org/en/master/>
- <https://www.mkdocs.org/>
- <https://dotnet.github.io/docfx/>

