---
title: "Large-repository engineering: inspect less, know why"
topic: "engineering/autonomy/large-repositories"
scope: "How to search efficiently, build symbol and dependency maps, select context, analyse change impact, split parallel work and integrate independent changes safely"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://github.com/BurntSushi/ripgrep/blob/master/GUIDE.md
  - https://sourcegraph.com/docs/code-search
  - https://google.github.io/eng-practices/review/developer/small-cls.html
  - https://www.sqlite.org/lang_with.html
related:
  - references/engineering/autonomy/index.md
  - references/engineering/autonomy/repository-intelligence.md
  - references/engineering/autonomy/implementation.md
  - references/engineering/performance/performance.md
  - references/engineering/method/engineering-workflow.md
---

# Large-repository engineering

A repository larger than the model's context is not a reason to read less
carefully. It is a reason to read *selectively* and to record the map that makes
selectivity safe. The goal is the minimum source that is sufficient to change the
right thing without breaking its neighbours.

The goawk snapshot used in `labs/autonomous-repo-archaeology` is 1,139 files and
40 Go files — small by industry standards, but large enough that reading every
file would waste context and invite false patterns. The analyser reads manifests,
parses imports, maps packages and tests, and emits a report plus structured JSON.
That is the same shape a larger repository needs, with more indexing.

On Linux the practical toolkit is `rg` for text and symbol search, `find`/`fd`
for bounded path discovery, `ctags` or a language server for definitions, and
`ldd`/`nm` for binary boundaries. Each narrows the read set; none replaces
reading the code that will change.

## Search before reading

Use the narrowest search that finds the symbol, string or structure:

```fish
# exact identifier, word boundaries, no vendor noise
rg -n -w 'reserve' --glob '!vendor/**' --glob '!node_modules/**'

# call sites, excluding tests if you want production impact
rg -n 'reserve\(' --glob '!**/*_test.go'

# definitions in a language with a parser
rg -n '^(func|class|def|fn|public) .*reserve' .
```

Search results are candidates, not conclusions. A name can be shadowed, generated,
re-exported or dead. Confirm with the definition and at least one caller.

## Build a symbol index

For each language, prefer compiler-aware tooling:

| Ecosystem | Index / navigation |
| --- | --- |
| Go | `go list`, `gopls`, `go doc`, `go/types` |
| Rust | `rust-analyzer`, `cargo metadata`, `cargo tree` |
| Python | `jedi`, `pyright`, `ast`, `modulefinder` |
| TypeScript | `tsc --noEmit`, language server, `madge` |
| Java | `javac`, `jdeps`, IDE index |
| C/C++ | `clangd`, `compile_commands.json`, `ctags` |
| .NET | Roslyn, `dotnet list reference` |

A text index is a fallback. A compiler-aware index distinguishes overloads,
interfaces and generated code that grep cannot.

## Dependency graphs

Build three graphs and keep them separate:

1. **Build graph** — targets, generated files, compile order.
2. **Import graph** — compile-time module dependencies.
3. **Call graph** — runtime or static call relationships.

They answer different questions. An import cycle is a design constraint; a call
cycle may be recursion or event-driven flow. A build edge to generated code is not
a source dependency.

For large graphs, store nodes and edges in JSON or SQLite with a stable ID.
Compute fan-in/fan-out, strongly connected components and shortest paths from an
entry point. Do not draw a hairball and call it architecture.

## Call graphs and execution flows

Start from an entry point and follow the data:

- HTTP route -> handler -> service -> repository -> SQL;
- CLI command -> parser -> domain -> output;
- queue consumer -> decoder -> handler -> side effect;
- scheduled job -> query -> batch -> write.

Record the path with file and line. A call graph that omits dynamic dispatch is
incomplete; label inferred edges. For dynamic languages, a runtime trace or
targeted instrumentation may be stronger evidence than static analysis.

## Context selection

Select context by change impact, not by file proximity:

1. The symbol's definition and its direct callers.
2. The tests that exercise it.
3. The types and schemas at its boundary.
4. The configuration that changes its behaviour.
5. The build and packaging that includes it.

Stop when the next file would not change the edit or the verification. Write down
what you did not inspect. "I read the whole repository" is rarely true and never
necessary.

## Change impact analysis

For a proposed edit, compute:

- direct callers and implementers;
- tests that mention the symbol or its route;
- public API exports and generated clients;
- schema and migration dependencies;
- configuration keys and defaults;
- build targets that include the file;
- documentation that describes the behaviour.

Classify each as must-change, may-break, or unaffected, with evidence. Use
`git grep`/`rg` counts and test selection to bound the search.

## Test selection

Running the whole suite is safe but slow; running nothing is fast but unsafe.
Select:

- tests for the changed module;
- tests for its direct callers;
- contract tests at the public boundary;
- migration tests if schema changed;
- a smoke test of the packaged artefact;
- the full suite before merge when the change is broad or risky.

Record which tests were skipped and why. A targeted run is evidence for the
targeted scope, not for the whole repository.

## Incremental compilation

Use the build system's incremental support rather than deleting caches:

- `cargo build` with a shared target directory;
- `go build` with the module cache;
- `tsc --incremental`;
- CMake/Ninja with a configured build directory;
- Gradle/Maven with a daemon and cache.

A clean build is for release verification, not every edit. If incremental and
clean builds disagree, the cache or dependency graph is suspect; investigate
before trusting either.

## Large refactors

A large refactor is a sequence of small, reversible changes:

1. Characterise current behaviour with tests.
2. Introduce the new structure alongside the old.
3. Move one responsibility at a time, keeping tests green.
4. Switch callers in batches.
5. Delete the old path only when unused.
6. Verify with differential tests and architecture checks.

Do not combine a rename, a behaviour change and a formatting pass. Each makes the
others unreviewable.

## Parallel work and merge conflicts

Parallel agents are useful when their write sets are disjoint:

- assign one owner per file or module;
- define shared interfaces before parallel work starts;
- keep generated files owned by one process;
- merge in dependency order, not completion order;
- run integration tests after each merge;
- avoid long-lived branches that drift.

A conflict is cheapest before it exists. Partition by module boundary, not by
task convenience.

## Safe integration

Before integrating an independent change:

- rebase or merge the current base;
- run the focused tests in the combined tree;
- run the contract tests at the boundary;
- check generated files and lockfiles;
- review the combined diff, not just each branch;
- verify the packaged artefact if the release includes it.

A branch that passes alone can fail when combined because of a semantic conflict:
two changes that are textually clean but disagree about a shared invariant.

## What the goawk analysis demonstrates

- A file inventory with explicit exclusions.
- Module identity and Go version from `go.mod`.
- Package and import graph, with self-imports ignored.
- Entry points classified by role.
- Test inventory and CI detection.
- Build commands recorded but not executed because the toolchain is absent.
- Four explicit assumptions, including the missing Go toolchain.

It does not demonstrate semantic indexing at million-file scale, distributed
builds or cross-repository dependency resolution. Those are scale gaps, not
claims.

## Failure modes

| Symptom | Cause | Correction |
| --- | --- | --- |
| Reads everything, misses the relevant file | No search strategy | Start from symbols and entry points |
| Changes a function with unknown callers | No reference search | Grep and test selection before edit |
| Parallel branches conflict | Overlapping write sets | Partition by module; define interfaces first |
| Build is slow | Clean build every time | Use incremental builds; clean only for release |
| Import graph is wrong | Regex parsing, string literals | Use a parser or compiler-aware tool |
| Context is stale | Files changed after reading | Re-read the diff and the affected files before editing |

## Validation

The large-repository work is verified when:

- every changed symbol has a caller and test search recorded;
- the import/build graph is generated from source, not guessed;
- the focused tests pass in the combined tree;
- skipped tests and uninspected areas are named;
- the final report states the repository size and the limits of the index.

Run the archaeology lab and inspect `artifacts/analysis.json`:

```fish
cd labs/autonomous-repo-archaeology
make verify
```

## Sources and related pages

- ripgrep guide: <https://github.com/BurntSushi/ripgrep/blob/master/GUIDE.md>
- Sourcegraph code search: <https://sourcegraph.com/docs/code-search>
- Google small CLs: <https://google.github.io/eng-practices/review/developer/small-cls.html>
- SQLite query planner: <https://www.sqlite.org/lang_with.html>
- Repository intelligence: [repository-intelligence.md](repository-intelligence.md)
- Implementation: [implementation.md](implementation.md)
- Performance: [../quality/performance.md](../performance/performance.md)
