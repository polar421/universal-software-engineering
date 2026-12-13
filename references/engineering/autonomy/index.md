---
title: "Autonomous software engineering: map, evidence contract and routing"
topic: "engineering/autonomy/index"
scope: "How the Phase 11 pages fit together, what the six labs actually executed, and how to read autonomous capability without inflating documentation into proof"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://www.anthropic.com/engineering/building-effective-agents
  - https://martinfowler.com/articles/exploring-gen-ai.html
  - https://google.github.io/eng-practices/review/reviewer/
  - https://csrc.nist.gov/projects/ssdf
related:
  - references/engineering/autonomy/repository-intelligence.md
  - references/engineering/autonomy/requirements-and-planning.md
  - references/engineering/autonomy/implementation.md
  - references/engineering/autonomy/debugging-and-rca.md
  - references/engineering/autonomy/testing-engineering.md
  - references/engineering/autonomy/review-and-self-correction.md
  - references/engineering/autonomy/large-repositories.md
  - references/engineering/autonomy/delivery-and-release.md
  - references/engineering/method/engineering-workflow.md
---

# Autonomous software engineering

Autonomy is not a model writing more code without a human. In this skill it
means a closed engineering loop: inspect an unfamiliar repository, state what is
known and unknown, turn a request into acceptance criteria, change the smallest
coherent set of files, test the change, diagnose failures from evidence, review
the result independently of the implementation, and deliver it with reproducible
artefacts. Every step leaves a record that a different agent can audit.

The Phase 11 labs are deliberately small enough to finish and real enough to
fail. They use Python because the host has a working CPython 3.14 and no Go
toolchain; that is an environment fact, not a claim that Python is the only
language this method covers. The language matrix in
[implementation.md](implementation.md) separates what was executed from what is
documented only.

## The loop

```text
request
  -> repository evidence (files, symbols, builds, tests, config, history)
  -> requirements and acceptance criteria
  -> impact analysis and plan
  -> smallest coherent change
  -> tests at the level where the risk lives
  -> failure diagnosis and correction
  -> separate review pass
  -> reproducible delivery and release record
```

Each arrow is a place where an agent can be confidently wrong. The pages in
this directory put a check at each one.

## Pages

| Page | Question it answers | Lab evidence |
| --- | --- | --- |
| [repository-intelligence.md](repository-intelligence.md) | What is this repository, and which statements about it are verified? | `autonomous-repo-archaeology` |
| [requirements-and-planning.md](requirements-and-planning.md) | What exactly is being asked, and how will completion be judged? | `autonomous-feature-implementation` |
| [implementation.md](implementation.md) | How is a multi-file change made without breaking existing behaviour? | `autonomous-feature-implementation` |
| [debugging-and-rca.md](debugging-and-rca.md) | Why did it fail, and how is the cause distinguished from the symptom? | `autonomous-root-cause` |
| [testing-engineering.md](testing-engineering.md) | Which test proves which claim, and which claims remain untested? | all six labs |
| [review-and-self-correction.md](review-and-self-correction.md) | How does the agent find its own defects before delivery? | `autonomous-code-review` |
| [large-repositories.md](large-repositories.md) | How is the minimum source inspected without losing correctness? | `autonomous-repo-archaeology` |
| [delivery-and-release.md](delivery-and-release.md) | How is a verified build packaged, installed and rolled back? | `autonomous-app-delivery` |

The six lab contracts are `labs/autonomous-*/lab.json`; their READMEs are the
case studies. A reference page tells you the method. A lab record tells you what
one run produced. Neither substitutes for the other.

## Evidence ladder

Phase 11 uses six evidence classes. A capability is credited only at the highest
class it has actually reached, and each class is independent:

| Class | Meaning | Example in Phase 11 |
| --- | --- | --- |
| Documented | A page states the method and its limits | this page |
| Static analysis | A program inspects source, schema or AST | repository analyser, architecture checker, review scanner |
| Unit test | Isolated assertions against a module | store migration, queue regression, pricing rules |
| Integration test | Real components together | HTTP API + SQLite, web UI + ledger service |
| Runtime execution | A built or packaged process ran and produced output | zipapp CLI, patched feature tests |
| Independent audit | A separate reviewer examined the evidence | three Phase 11 audits |

A page cannot earn unit-test credit. A unit test cannot earn integration credit.
An integration test cannot earn runtime credit for a packaged artefact. This
sounds pedantic until a report says "fully tested" because a mock returned 200.

## What the labs executed

| Lab | Real work | Strongest evidence | Honest limit |
| --- | --- | --- | --- |
| `autonomous-repo-archaeology` | Analysed a pinned goawk snapshot: module, packages, imports, entry points, tests, CI | Static analysis over 1,139 files, 40 Go files, 16 test files, zero import cycles | No Go toolchain, so upstream build and tests were not run |
| `autonomous-feature-implementation` | Added tags, pagination, ETags, optimistic concurrency and audit history to a v1 notes API | Patch applied to a clean baseline, 10 tests, schema migration | Single process, SQLite, no auth or UI |
| `autonomous-root-cause` | Reproduced a duplicate-claim race deterministically, fixed it, added regression tests | Forced interleaving, before/after evidence, 4 tests | In-process threads only; no multi-process or GIL-free runtime |
| `autonomous-refactoring` | Split a pricing monolith into five modules while preserving output | 6 golden tests on both implementations, 1,000 differential cases, AST boundary check | No external consumers; Python only |
| `autonomous-code-review` | Found nine seeded defects across security, correctness, resources, errors and performance | Independent static scan plus 10 failing target tests, 10 passing fixed tests | Seeded fixture, no human reviewer |
| `autonomous-app-delivery` | Built a SQLite expense tracker with CLI, HTTP API, web UI and packaged zipapp | 15 tests, reproducible SHA-256, install/upgrade/uninstall checks | No browser end-to-end run, no signed package |

## Reading a capability claim

Ask four questions of every Phase 11 claim:

1. **Which artefact?** A path, commit, file or artefact hash. "The repository"
   is not evidence.
2. **Which command?** The exact command and working directory, not a paraphrase.
3. **Which output?** A recorded line or file produced by that command, not a
   number copied from an earlier run.
4. **What did it not prove?** Every lab names its boundaries. A claim without a
   boundary is usually larger than its evidence.

The three audits test those questions from different angles: engineering
correctness, evidence integrity, and whether the labs demonstrate autonomous
work rather than scripted demonstration.

## Failure modes

| Symptom | What it usually means | Correction |
| --- | --- | --- |
| "Analysed the whole repository" | A file counter ran; no semantic map | Require module, entry, test and build findings with paths |
| Plan lists files but no acceptance criteria | Implementation started before the requirement was pinned | Write pass/fail criteria first |
| Tests pass on the first run | The test may not exercise the change | Break the code deliberately and watch the test fail |
| Review approves because tests pass | Tests and review share the author's blind spot | Run a separate scanner or test process |
| "Production-ready" after a local demo | Packaging, upgrade and failure paths were skipped | Require install, upgrade, rollback and limits |
| Capability matrix all green | Documentation was counted as execution | Split evidence classes and audit the split |

## Validation

The Phase 11 record is accepted only when:

- all six lab contracts exist and every step has recorded output;
- at least 50 evaluation tasks exist and at least 25 executed;
- the capability matrix distinguishes all six evidence classes;
- three audits are complete and critical/high findings are fixed or explicitly
  accepted;
- the Phase 11 checker passes and the Phase 4–10 checks still pass;
- the final report names what was not run.

Run `node scripts/check-phase11.mjs` from the skill root. It is intentionally
stricter than the prose: it compares recorded output with `lab.json`
expectations and rejects a matrix that credits execution without a passing step.

## Limitations

- The labs are single-host, Linux-only, and mostly Python. They demonstrate the
  method, not a language or platform matrix.
- The goawk repository is pinned, but its history is excluded and its upstream
  test suite was not executed because Go is absent.
- The review lab's "independence" is procedural: a separate scanner and test
  process. No second human or model reviewed it during the lab.
- The app's UI is verified over HTTP, not through a browser automation run.
- No production traffic, multi-user auth, cloud service or paid runner was used.

## Phase 12: validation beyond these fixtures

Phase 11 established the method and its local limits. Phase 12 asks the harder
question: does the capability survive an unfamiliar repository, a different
language and a task whose answer is withheld? Start with
[validation-and-generalization.md](validation-and-generalization.md). It defines
the clean-context protocol, the blind task contract, the difference between a
fixture pass and an independent solve, and the evidence boundary for the six
languages and three pinned repositories. The Phase 12 lab results and reports
are under `reports/phase-12-*.md` and `evaluations/phase-12/`.

## Sources and related pages

- Anthropic, *Building effective agents*: <https://www.anthropic.com/engineering/building-effective-agents>
- Martin Fowler, *Exploring Generative AI*: <https://martinfowler.com/articles/exploring-gen-ai.html>
- Google, *Code Review Developer Guide*: <https://google.github.io/eng-practices/review/reviewer/>
- NIST, *Secure Software Development Framework*: <https://csrc.nist.gov/projects/ssdf>
- Engineering workflow: [../method/engineering-workflow.md](../method/engineering-workflow.md)
- Repository intelligence: [repository-intelligence.md](repository-intelligence.md)
- Delivery: [delivery-and-release.md](delivery-and-release.md)
