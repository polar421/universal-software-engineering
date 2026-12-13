---
title: "Evidence, research and technical writing"
topic: "engineering/method/evidence-and-reporting"
scope: "How to grade claims, verify versions and write documentation and reports that stay true"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://www.rfc-editor.org/
  - https://keepachangelog.com/
  - https://semver.org/
  - https://www.sphinx-doc.org/
  - https://www.mkdocs.org/
  - https://dotnet.github.io/docfx/
related:
  - references/engineering/method/engineering-workflow.md
  - research/source-policy.md
  - research/version-ledger.md
---

# Evidence, research and technical writing

Engineering advice is only as good as the evidence behind it. This page defines
how to grade a claim, how to research a version-sensitive question, and how to
write documentation that a future maintainer can trust.

## When to use this page

- A decision depends on a version, flag, API or platform guarantee.
- You need to cite a source or state uncertainty.
- Writing a completion report, ADR, runbook or README.
- Reviewing documentation for accuracy or staleness.
- Adding a technology to this corpus.

For the corpus's own source hierarchy see `research/source-policy.md`. For
verified version numbers see `research/version-ledger.md`.

## Contents

1. Evidence grades
2. Claim labels
3. Research procedure
4. Version checking
5. Documentation formats
6. Writing a README
7. ADRs, changelogs and versioning
8. Completion reports
9. Honesty rules
10. Failure modes

## 1. Evidence grades

| Grade | Meaning | Safe use |
| --- | --- | --- |
| Specification | RFC, standard, language definition | Cite the section; reliable for semantics |
| Implementation | Checked-out code, resolved dependency, observed run | Authoritative for that revision |
| Official guidance | Maintainer docs for a named version | Safe for that version; check applicability |
| Compatibility evidence | Tested across versions/platforms | State the matrix |
| Operational practice | What experienced teams commonly do | Useful, not universal |
| Opinion | A reasoned preference | Label as a choice |
| Hypothesis | Untested idea | Design an experiment |
| Unknown | Not established | Say so; name what would settle it |

The grade is not about how confident you feel. It is about what would happen if
someone checked.

## 2. Claim labels

Use these words deliberately in reports and docs:

- **Observed**: "Running `pytest -q` on Python 3.15.2 returned 42 passed."
- **Documented**: "The Rust Reference states that `Drop` runs at end of scope."
- **Standard**: "RFC 9110 defines 429 as Too Many Requests."
- **Inferred**: "Because the pool is bounded at 10, the 11th concurrent request
  waits; I did not load-test this."
- **Convention**: "Most projects keep migrations in `migrations/`."
- **Unknown**: "I could not determine whether the Windows build uses the static
  CRT."

A report that labels its inferences is more useful than one that sounds certain
everywhere.

## 3. Research procedure

1. **Read the project first.** Lockfiles and toolchain files tell you which
   documentation applies.
2. **Find the primary document.** Language reference, official manual, release
   notes, support policy. Not a tutorial or a search snippet.
3. **Check the version selector.** "Latest" may describe a version the project
   does not run.
4. **Locate the exact statement.** Record the section or heading.
5. **Reproduce if cheap.** `--version`, `--help`, a five-line program, an
   inspection of installed headers.
6. **Record date and re-check command** if the claim is version-sensitive.
7. **Write the durable mechanism**, with the version-specific detail clearly
   qualified.

If a source is unreachable, say so. Do not fill the gap from memory and present
it as documentation.

## 4. Version checking

| Ecosystem | Command |
| --- | --- |
| Rust | `rustc --version && cargo --version && rustup show` |
| Node | `node -v && npm -v` (or `pnpm -v`, `bun -v`) |
| Python | `python3 -VV && python3 -m pip --version` |
| Go | `go version && go env GOOS GOARCH` |
| .NET | `dotnet --info` |
| Java | `java -version && javac -version` |
| Kotlin | `kotlinc -version` |
| Swift | `swift --version` |
| C/C++ | `cc --version && c++ --version && cmake --version` |
| Qt | `qmake6 -v` or `qtpaths6 --qt-version` |
| GTK | `pkg-config --modversion gtk4` |
| PostgreSQL | `psql --version` |
| Docker | `docker version --format '{{.Server.Version}}'` |

Also read the files that pin versions: `Cargo.lock`, `package-lock.json`,
`pnpm-lock.yaml`, `go.sum`, `poetry.lock`, `uv.lock`, `packages.lock.json`,
`gradle.lockfile`, `rust-toolchain.toml`, `.nvmrc`, `global.json`,
`.python-version`, container digests.

If the installed version differs from the documentation, the installed version
wins for "what will this project do". The documentation still wins for "what is
the intended behaviour", and the gap is a finding.

## 5. Documentation formats

| Format | Best for | Tooling |
| --- | --- | --- |
| Markdown | READMEs, guides, ADRs, most repos | GitHub/GitLab render, MkDocs, mdBook |
| reStructuredText | Python projects, complex cross-references | Sphinx |
| AsciiDoc | Books, specs, long manuals | Asciidoctor, Antora |
| Rustdoc | Rust API docs with doctests | `cargo doc` |
| Javadoc/KDoc | JVM API docs | `javadoc`, Dokka |
| Doxygen | C/C++ API docs and call graphs | `doxygen` |
| DocFX | .NET API and conceptual docs | `docfx` |
| OpenAPI | HTTP API contracts | Swagger UI, Redoc, generators |
| Protobuf/gRPC IDL | Service contracts | `protoc`, Buf |

Rules that apply to all of them:

- Documentation lives next to the code it describes and is reviewed with it.
- Generated API docs are not a substitute for a task-oriented guide.
- Examples are tested or explicitly marked untested.
- Links are checked in CI; stale links are defects.
- Version-specific docs are versioned with the software.

## 6. Writing a README

A README answers, in order:

1. What is this, in one paragraph?
2. Who is it for and what problem does it solve?
3. How do I install it? (exact commands, prerequisites)
4. How do I run the smallest useful example?
5. How do I configure it? (link to full reference)
6. How do I test/build it?
7. Where are the docs, licence, contributing guide and support?
8. What are the known limitations?

Keep the quick start copy-pasteable. Test it in a clean environment. Do not put
a 40-line architecture essay before the install command.

## 7. ADRs, changelogs and versioning

**ADR**: context, decision, consequences, alternatives. One decision per record.
Number them and keep them immutable; supersede rather than rewrite.

**Changelog** (`CHANGELOG.md`, Keep a Changelog shape):

```markdown
## [1.4.0] - 2026-12-04
### Added
- CSV export includes UTF-8 BOM for spreadsheet compatibility.
### Fixed
- Newlines in notes no longer break exported rows (#412).
### Changed
- Minimum supported Rust version is now 1.85.
```

**Semantic versioning**: MAJOR for incompatible changes, MINOR for compatible
features, PATCH for compatible fixes. Pre-1.0 projects may treat MINOR as
breaking, but must say so. Version the API, not only the package.

## 8. Completion reports

The report is the durable record of the work. It should let a reviewer answer:
what changed, why, what was checked, what was not, and how to undo it.

See `templates/completion-report.md`. The minimum:

```text
Goal and scope:
Initial state inspected:
Changes (files, behaviour, why):
Checks run (command -> result -> environment):
Runtime evidence (observed, not inferred):
Known limitations and unverified areas:
Follow-ups / rollback notes:
```

Distinguish **passed**, **failed**, **skipped**, **unavailable**, **not run**.
Do not write "tested" without naming the test and the environment.

## 9. Honesty rules

- Never invent API names, flags, version numbers, error codes, benchmark results
  or quotations.
- Never describe a search snippet as if the document was read.
- Never claim a platform is supported because it compiles.
- Never claim a test passed when it was skipped or mocked past the real system.
- Never remove a failing check to make a report look green.
- When you do not know, say "unknown" and name the experiment that would settle
  it. That is more useful than a confident guess.

## 10. Failure modes

| Failure | Consequence | Fix |
| --- | --- | --- |
| Documentation copied from an old version | Users run removed APIs | Version selector and date |
| Example never executed | Broken copy-paste | Test examples in CI |
| Changelog written from commit subjects | Users cannot judge impact | Curate by user-visible effect |
| ADR rewritten after the fact | History lost | Supersede with a new ADR |
| Report lists intentions | Reviewer cannot verify | Report commands and results |
| Link rot | Docs unusable | Link checker in CI |

## Sources

- RFC Editor, https://www.rfc-editor.org/
- Keep a Changelog, https://keepachangelog.com/
- Semantic Versioning, https://semver.org/
- Sphinx, https://www.sphinx-doc.org/
- MkDocs, https://www.mkdocs.org/
- DocFX, https://dotnet.github.io/docfx/

## Related

- `research/source-policy.md` for the corpus source hierarchy.
- `research/version-ledger.md` for dated version checks.
- `references/engineering/method/engineering-workflow.md` for the report workflow.
- `templates/completion-report.md` for the report template.
