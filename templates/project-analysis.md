---
title: "Template: project analysis"
topic: "templates/project-analysis"
scope: "A repository map to fill in before changing an unfamiliar codebase"
status: verified
last_verified: 2026-12-04
confidence: high
sources: []
related:
  - references/engineering/method/repository-analysis.md
---

# Project analysis

Copy this file into the task notes and fill it in before editing. Delete sections
that do not apply; do not leave invented answers. If something is unknown, write
"unknown" and name the command that would settle it.

## 1. Identity

| Field | Value |
| --- | --- |
| Repository / path | |
| Product or purpose | |
| Licence | |
| Owner / maintainers | |
| Default branch | |
| Current commit | |
| Working tree state | clean / modified (list) |

## 2. Stack

| Field | Value | Evidence |
| --- | --- | --- |
| Languages and versions | | lockfile / toolchain file |
| Frameworks | | manifest |
| Runtime / SDK | | `.nvmrc`, `global.json`, `rust-toolchain.toml` |
| Build system | | CI config / build file |
| Package manager | | lockfile |
| Database(s) | | config / migrations |
| External services | | config / env example |
| Target platforms | | CI matrix / packaging |

## 3. Commands that matter

```text
Install:     <command>
Build:       <command>
Test:        <command>          # subset: <command>
Lint/format: <command>
Run:         <command>
Package:     <command>
```

Evidence: the README, `Makefile`/`justfile`, CI workflow, or package scripts.
State which one you used; do not trust documentation alone.

## 4. Entry points and flow

| Entry point | File | Why it matters |
| --- | --- | --- |
| CLI / server | | |
| UI / app shell | | |
| Background worker | | |
| Scheduled job | | |
| Library exports | | |

Trace the path for the area being changed:

```text
<entry> -> <middleware/module> -> <handler/service> -> <data access> -> <result>
```

## 5. Repository map

```text
<root>/
├── <dir>/        <responsibility>
├── <dir>/        <responsibility>
├── <dir>/        generated / vendored (do not edit)
└── <file>        <purpose>
```

## 6. Data and state

| Store | What lives there | Schema / migration location | Owner |
| --- | --- | --- | --- |
| | | | |

Note caches, queues, local storage and file formats. Record any backward
compatibility requirement.

## 7. Conventions observed

- Error handling: <pattern>
- Logging: <pattern>
- Naming/layout: <pattern>
- Testing style: <pattern>
- Formatting/lint: <tool and config>
- API versioning: <pattern>
- Commit style: <pattern>

## 8. Dependencies and risks

| Dependency / area | Risk | Why |
| --- | --- | --- |
| | unmaintained / native / licence / platform | |
| | | |

## 9. Test baseline

| Check | Command | Result before changes |
| --- | --- | --- |
| Build | | pass / fail / not run |
| Unit | | |
| Integration | | |
| Lint | | |

Known failing tests must be recorded before editing, so they are not attributed
to your change.

## 10. Open questions

| Question | Why it matters | How to settle it |
| --- | --- | --- |
| | | |

## 11. Files expected to change

| File | Reason |
| --- | --- |
| | |

## 12. Rollback

How to return the tree and environment to the analysed state:
`git stash`/branch, build artifacts to remove, database snapshot to restore.
