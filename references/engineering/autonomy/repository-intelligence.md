---
title: "Repository intelligence: turning unfamiliar source into verified facts"
topic: "engineering/autonomy/repository-intelligence"
scope: "How to inventory languages, builds, entry points, packages, dependencies, tests, configuration and risk from source evidence, and how to separate verified facts from assumptions"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://go.dev/ref/mod
  - https://go.dev/doc/modules/layout
  - https://google.github.io/eng-practices/review/
  - https://csrc.nist.gov/projects/ssdf
  - https://github.com/benhoyt/goawk/tree/f4ac3a48d9a23e4f42c162978b0e379048a56557
related:
  - references/engineering/autonomy/index.md
  - references/engineering/autonomy/large-repositories.md
  - references/engineering/autonomy/requirements-and-planning.md
  - references/engineering/method/engineering-workflow.md
  - references/engineering/debugging/debugging.md
---

# Repository intelligence

The first job in an unfamiliar repository is not to change it. It is to build a
map precise enough that a change can be planned, and honest enough that unknown
areas are visible. The output is not a summary of the README. It is a set of
claims tied to files, commands and observed output.

`labs/autonomous-repo-archaeology` implements the procedure on a pinned goawk
snapshot (commit `f4ac3a48d9a23e4f42c162978b0e379048a56557`, MIT, history
excluded). Its analyser walked 1,139 files, found 40 Go files and 16 test files,
mapped 11 packages, detected no import cycles, and generated a 13-section report.
No Go toolchain was present, so the upstream build and test commands are
documented, not executed.

Linux is the execution host for the Phase 11 evidence. On Linux, identify ELF
artefacts with `file` and `readelf`, shared-library expectations with `ldd`, and
package-manager metadata before assuming a build is portable. A Windows PE or a
macOS Mach-O discovered in the tree is evidence of a target, not proof that this
host can run it.

## Start with the file tree, not the prose

Read in this order:

1. Root manifest files: `go.mod`, `Cargo.toml`, `package.json`, `pyproject.toml`,
   `pom.xml`, `build.gradle`, `*.csproj`, `CMakeLists.txt`, `Makefile`.
2. Repository metadata: `.github/workflows/`, `.gitlab-ci.yml`, `Dockerfile`,
   `compose.yml`, release scripts.
3. Documentation: `README`, `CONTRIBUTING`, `ARCHITECTURE`, `docs/`, ADRs.
4. Source layout: top-level packages, `cmd/`, `src/`, `internal/`, `tests/`.
5. Configuration examples and environment variable reads.
6. Test layout and fixtures.
7. Generated files and vendored dependencies.

The README is a claim, not evidence. It may be stale, aspirational or describe a
different branch. Use it to generate hypotheses, then verify each one against a
file or command.

## Inventory the languages honestly

Count files by extension, but do not stop there:

- A `.go` file may be a template, a generated file or a test fixture.
- A repository can be 80% YAML by line count and still be a Go project.
- Jupyter notebooks, `.proto`, `.sql`, `.sh` and Dockerfiles are executable
  surfaces even when they are not "source languages".
- Vendored trees distort counts; report them separately or exclude them with a
  stated rule.

For goawk the analyser reports Go 40, Awk 200+, shell and Python scripts, and
Markdown documentation. The count is not a quality signal; it tells a reader
where the code lives.

## Find entry points from build metadata

An entry point is a place execution starts, not a file named `main`.

| Ecosystem | Evidence of an entry point |
| --- | --- |
| Go | `package main` plus `func main`, or a `cmd/*` directory |
| Rust | `src/main.rs`, `[[bin]]`, `src/bin/*.rs`, a `#[tokio::main]` |
| Python | `__main__.py`, `[project.scripts]`, `if __name__ == "__main__"` |
| Node | `bin`, `main`, `exports`, framework route files |
| JVM | `public static void main`, Spring Boot application class |
| .NET | `Program.cs`, `<OutputType>Exe</OutputType>` |
| C/C++ | `main`, CMake `add_executable`, Makefile link targets |
| Shell | executable scripts with a shebang and a command dispatch |

In goawk the analyser found `goawk.go` (the CLI) and `scripts/csvbench/count/main.go`
(a benchmark helper). It did not claim every `main` package was a user-facing
command; the report labels each path and its role.

## Map packages and the import graph

For Go, parse imports with `go/parser` semantics or a lexer that ignores string
literals and comments. Naive regexes produce false edges from documentation
examples. The goawk analyser originally reported four false cycles caused by
tests importing their own package; it was corrected to ignore self-imports and
to resolve module-local paths.

The graph should answer:

- Which packages are leaves, and which have wide fan-in?
- Are there cycles? A cycle is a design fact, not automatically a bug.
- Which packages are internal (`internal/`) and therefore not public API?
- Which imports are standard library, module-local or external?
- Which external dependencies are direct versus test-only?

Report the graph as data (`analysis.json`) and a readable table. Do not draw a
diagram that implies runtime call order; imports are compile-time dependencies.

## Identify application boundaries

Boundaries are where data or control crosses a trust or process line:

- HTTP/gRPC handlers, CLI commands, queue consumers, cron jobs.
- Database access and transaction boundaries.
- Filesystem writes, subprocess execution, network clients.
- Authentication, authorization and input validation.
- Public library exports versus internal packages.

For goawk the CLI in `goawk.go` is the application boundary; `parser`, `lexer`,
`interp` and `internal/*` are internal layers. The analyser reports entry points
and package roles separately so a reader does not mistake a library function for
a supported command.

## Configuration and environment

Search for environment reads, config loaders and default values:

```fish
rg -n 'os\.Getenv|process\.env|env::var|Environment\.GetEnvironmentVariable|getenv' .
rg -n 'config|settings|\.env|yaml|toml|json' --glob '!**/vendor/**' .
```

Record:

- variable name, required or optional, default;
- where it is read and what happens when absent;
- whether it is a secret, a path, a feature flag or a tuning knob;
- precedence between file, environment and CLI;
- validation and failure mode.

A configuration value read but never validated is a risk. A default that points
at `localhost` is a development assumption, not a production default.

## Database schemas and migrations

Find schema creation (`CREATE TABLE`), migration directories, ORM models and
seed data. Determine:

- the current schema version and how it is tracked;
- whether migrations are forward-only, reversible or destructive;
- whether application code tolerates the previous schema during rollout;
- indexes and constraints that encode business rules;
- test data and fixtures that depend on schema details.

Do not run migrations against a real database during reconnaissance. Inspect
them and, if safe, apply them to a throwaway file.

## Tests: architecture, not just a count

A test count says little. Map:

| Question | Evidence |
| --- | --- |
| What levels exist? | unit, integration, end-to-end directories and markers |
| What is the runner? | `go test`, `pytest`, `cargo test`, `npm test`, CI command |
| What is actually asserted? | test bodies, fixtures, golden files |
| What is mocked? | imports of mock libraries, fake servers |
| What is skipped? | build tags, skip markers, conditional CI jobs |
| Is CI real? | workflow triggers, matrix, required checks |

goawk has 16 `_test.go` files and a GitHub Actions workflow. The analyser
reports both. It does not claim the tests pass, because Go is absent on the host.

## Build and test commands

Extract commands from the project, not from memory:

- `go build ./...`, `go test ./...` from `go.mod`;
- `cargo build --workspace`, `cargo test --workspace` from `Cargo.toml`;
- scripts in `package.json`, `Makefile`, `justfile`, CI workflow.

State whether each was executed. A command copied from a README is documented,
not verified. A command that ran and produced output is runtime evidence, with
the host and version recorded.

## Generated files versus source

Generated files are outputs committed for convenience or bootstrapping. They
should not be edited by hand and should not dominate a review.

Signals: a header saying "generated", a corresponding generator target, a
`//go:generate` directive, minified assets, lockfiles, vendored trees, snapshots.
List them and exclude them from "source files" counts with the rule stated.

## Architectural patterns and anti-patterns

Patterns are inferences, not facts. Label them:

- "Verified": package `internal/` is imported only by module-local code.
- "Inferred": the `parser -> ast -> interp` layering suggests a pipeline.
- "Unknown": whether plugins can extend the interpreter at runtime.

Common anti-patterns worth flagging, with evidence:

- a package that imports half the repository (wide fan-in);
- business logic in HTTP handlers;
- global mutable state used across tests;
- duplicated schema definitions;
- configuration read in many places with different defaults;
- a build that depends on an unpinned tool downloaded at runtime;
- tests that assert log strings instead of behaviour.

## Technical debt and fragile components

Rank by consequence, not by code smell count:

| Signal | Why it matters |
| --- | --- |
| No tests around a critical path | A change has no safety net |
| Manual release steps | Human error and unreproducible artefacts |
| Unpinned dependencies or images | Builds change without a commit |
| Broad `except`/`catch` swallowing errors | Failures become silent data loss |
| Generated code edited manually | Next generation overwrites the fix |
| Cyclic package dependencies | Hard to test and reason about |
| SQL string concatenation | Injection risk |
| Large untyped boundary | Runtime surprises |

## The 13-section report

Every repository analysis should produce these sections, in this order:

1. **Project overview** — what it does, licence, pinned revision.
2. **Languages and frameworks** — counts and rules, not a bare percentage.
3. **Architecture** — layers, packages and import direction.
4. **Important modules** — responsibilities and fan-in/fan-out.
5. **Entry points** — path, role, invocation.
6. **Build and test commands** — exact commands and whether executed.
7. **Dependency inventory** — direct, test-only, system, pinned or floating.
8. **Configuration requirements** — variables, defaults, secrets.
9. **Security-sensitive components** — parsers, subprocesses, SQL, auth, file IO.
10. **Existing tests** — levels, runner, CI, skipped areas.
11. **Known risks** — ranked with evidence.
12. **Unverified assumptions** — what could not be checked and why.
13. **Recommended next steps** — smallest useful verification or change.

The lab's `labs/autonomous-repo-archaeology/scripts/verify.py` fails if any section is missing, if the module
identity or counts differ, if an entry point does not exist, or if a cycle is
reported. That is the difference between a report and a generated essay.

## Assumptions must be visible

Write assumptions in a separate section and phrase them so they can be falsified:

- "Assumed Go 1.20 because `go.mod` declares it; the host has no Go toolchain."
- "Assumed `go test ./...` is the upstream test command from CI, not executed."
- "Assumed `.git` history was excluded from the snapshot; commit archaeology was
  not performed."

An assumption is not a weakness. A hidden assumption is.

## Failure modes

| Symptom | Cause | Correction |
| --- | --- | --- |
| Wrong language count | Generated or vendored files included | State exclusion rules; separate source from fixtures |
| False import cycle | Tests import their own package | Ignore self-edges; resolve module paths |
| Entry point list includes libraries | `main` confused with public API | Label role and invocation |
| Build command claimed but not run | README copied as fact | Record execution status and host |
| Report is a directory listing | No semantic analysis | Require modules, boundaries, risks and assumptions |
| Security section is generic | No path-level evidence | Name files and data flows |

## Validation

Run the analyser and verifier from the lab:

```fish
cd labs/autonomous-repo-archaeology
python3 scripts/analyze.py --repo repo --json artifacts/analysis.json --markdown artifacts/architecture.md
python3 scripts/verify.py
```

Expected: `p11_repo_verify=ok`, 13 sections, zero cycles, and an explicit
`go_toolchain=absent` limitation line. Do not claim the upstream build passed.

## Sources and related pages

- Go modules reference: <https://go.dev/ref/mod>
- Go module layout: <https://go.dev/doc/modules/layout>
- goawk pinned tree: <https://github.com/benhoyt/goawk/tree/f4ac3a48d9a23e4f42c162978b0e379048a56557>
- Google code review guide: <https://google.github.io/eng-practices/review/>
- NIST SSDF: <https://csrc.nist.gov/projects/ssdf>
- Large repositories: [large-repositories.md](large-repositories.md)
- Planning: [requirements-and-planning.md](requirements-and-planning.md)
- Debugging: [../quality/debugging.md](../debugging/debugging.md)
