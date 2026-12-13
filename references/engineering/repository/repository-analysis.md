---
title: "Repository analysis at engineering scale: from unfamiliar tree to change-ready map"
topic: "engineering/repository/repository-analysis"
scope: "A time-boxed reconnaissance procedure that produces a baseline, risk map, test map and implementation point before an unfamiliar repository is edited"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://git-scm.com/docs
  - https://docs.github.com/en/actions
  - https://google.github.io/eng-practices/review/
  - https://12factor.net/
  - https://cmake.org/documentation/
  - https://www.postgresql.org/docs/current/ddl.html
related:
  - references/engineering/method/repository-analysis.md
  - references/engineering/method/engineering-workflow.md
  - references/engineering/method/evidence-and-reporting.md
  - references/engineering/architecture/advanced-architecture.md
  - references/engineering/tooling/build-systems.md
  - templates/project-analysis.md
---

# Repository analysis at engineering scale

`method/repository-analysis.md` supplies the first-pass map: where the manifests
are, how to find entry points, how to read history. This page is the procedure
for when that map must support a real change in a repository you do not own. The
difference is evidence. A first pass tells you what the project appears to be. A
change-ready analysis tells you what is true on this machine, what is already
broken, what will break if you touch the area, and how you will know afterwards.

The output is not a document for its own sake. It is a decision aid: a short
repository brief, a baseline record, a risk map, a test map, and a named
implementation point. If the analysis does not end with those four artifacts,
it was reading, not reconnaissance.

## Contents

- [When to use this page](#when-to-use-this-page)
- [When not to use it](#when-not-to-use-it)
- [1. Frame the analysis before reading code](#1-frame-the-analysis-before-reading-code)
- [2. Identity, tree state and ownership](#2-identity-tree-state-and-ownership)
- [3. Establish build truth](#3-establish-build-truth)
- [4. Baseline before editing](#4-baseline-before-editing)
- [5. Entry points and runtime topology](#5-entry-points-and-runtime-topology)
- [6. Dependency and module graph](#6-dependency-and-module-graph)
- [7. Data flow and state ownership](#7-data-flow-and-state-ownership)
- [8. Test map](#8-test-map)
- [9. Risk map](#9-risk-map)
- [10. Generated, vendored and boundary code](#10-generated-vendored-and-boundary-code)
- [11. Find the implementation point](#11-find-the-implementation-point)
- [12. Monorepos and multi-project repositories](#12-monorepos-and-multi-project-repositories)
- [13. Legacy repositories](#13-legacy-repositories)
- [14. The repository brief](#14-the-repository-brief)
- [15. Failure cases](#15-failure-cases)
- [16. Validation checklist](#16-validation-checklist)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- You are about to modify an unfamiliar repository, or one whose last change is
  years old.
- A bug's location is unknown, or the reported symptom crosses modules.
- You are estimating a migration, upgrade, port or removal.
- You must review someone else's change and need to know its blast radius.
- A repository has multiple build systems, workspaces, generated sources or
  vendored dependencies.

## When not to use it

- A one-line typo in a file you already understand; read the file and the test.
- A question that can be answered from one authoritative schema or API document.
- Pure greenfield work with no existing behaviour to preserve.
- A repository so small that the brief would be longer than the code. The
  checklist collapses to: baseline, entry point, test command, diff review.

For the overall task sequence, use `method/engineering-workflow.md`. This page
replaces its reconnaissance step with a deeper, repeatable procedure, not with a
different workflow.

## 1. Frame the analysis before reading code

Write the question first. "Understand the repo" has no stopping condition.
Convert it into one of these:

| Level | Question | Time box | Output |
| --- | --- | --- | --- |
| Orientation | What is this, can I build it, who owns it? | 30-60 min | Identity and commands |
| Change-ready | Where does this change belong, what could it break, what proves it? | 2-6 h | Brief, baseline, risk map, test map, implementation point |
| Migration-ready | What depends on this subsystem, what is the compatibility surface, what is the rollback? | 1-3 days | Change-ready plus dependency inventory, parity plan, cutover map |
| Due diligence | Is this safe to acquire, operate or depend on? | Days | Licence, security, maintenance and bus-factor evidence |

State the level and time box. Time-boxing forces a usable artifact before the
analysis becomes an archaeology project. Good framing questions are about
behaviour and blast radius: what must not change, which command proves health,
which file a maintainer would open first, what is generated or vendored, what is
already failing, and what would make you stop and ask the owner. "What does every
file do?", "can we rewrite this?" and "is the code good?" invite opinions without
evidence.

Keep an evidence ledger. Every material statement gets a source, using the claim
labels in `references/engineering/method/evidence-and-reporting.md`.

| Claim | Evidence | Confidence |
| --- | --- | --- |
| Build uses Node 24, not the README's Node 18 | `.nvmrc`, CI `node-version`, lockfile | Observed |
| `POST /orders` is the only write path | Route table plus search for the table name | Inferred; trace callers |
| Tests pass on this host | `npm test` exit 0, 214 tests | Observed |
| The legacy column is still read | ORM field found in one adapter | Inferred; check production config |

Anything not observed is a hypothesis to test before editing, not a fact for the
plan.
## 2. Identity, tree state and ownership

Start with facts that invalidate every later step if wrong.

```bash
pwd
git rev-parse --show-toplevel
git status --short --branch
git rev-parse HEAD
git remote -v
git log -1 --format='%H%n%an <%ae>%n%ad%n%s'
git submodule status
```

Record the commit, working-tree state (modified, untracked, ignored, submodule),
branch/upstream, ownership signals (`CODEOWNERS`, maintainers, recent authors),
licence, and repository shape. A brief without a commit is not reproducible.
Ownership is not authority to change production, but it names who can answer
questions.

```bash
git ls-files | wc -l
git ls-files | sed 's/.*\.//' | sort | uniq -c | sort -rn | head -15
du -sh ./* 2>/dev/null | sort -h | tail -15
```

File count is not complexity: a 20-file codebase with a generated parser and no
tests can be harder than a 500-file service with clear boundaries.

| Tree state | Action |
| --- | --- |
| Clean | Proceed; record commit. |
| Only ignored build output | Record it; verify a clean build. |
| Unrelated tracked modifications | Do not stash/revert without asking; work in a separate worktree or branch and preserve the diff. |
| Untracked source files | Ask whether they belong; never delete them. |
| Submodule/LFS changes | Resolve as environment state before baseline. |

If the user's changes are present, your job is to preserve them. `git stash` is a
mutation of their workspace, not a neutral observation.

## 3. Establish build truth

Manifests describe intent; CI and lockfiles describe what runs. When they differ,
CI plus a clean build wins.

```bash
find . -maxdepth 3 \( -name 'package.json' -o -name 'pyproject.toml' \
  -o -name 'Cargo.toml' -o -name 'go.mod' -o -name 'pom.xml' \
  -o -name 'build.gradle*' -o -name '*.csproj' -o -name 'CMakeLists.txt' \
  -o -name 'Makefile' -o -name 'justfile' -o -name 'meson.build' \) -print
ls .github/workflows .gitlab-ci.yml Jenkinsfile azure-pipelines.yml 2>/dev/null
```

From CI, read the frozen install, build and test commands, services, environment,
generated-code steps and version pins. From the manifest and lockfile, read
direct versus resolved versions: `^4.2.0` may resolve `4.2.9`, whose behaviour you
must preserve.

Remove only ignored, reproducible output, then follow the CI install path:

```bash
git clean -ndX          # preview ignored files before deleting anything
rm -rf node_modules dist build target .venv
npm ci && npm run build
```

Never run `git clean -fdx` on someone else's tree; it deletes ignored local
configuration, databases and credentials along with build output.

| Evidence | Stronger than | Why |
| --- | --- | --- |
| CI workflow at this commit | README prose | It is the gated command |
| Lockfile | Manifest range | Resolved versions determine behaviour |
| Clean build here | Cached build | Proves missing steps are present |
| Devcontainer/container | "Works on my machine" | Captures system dependencies |
| Generator command | Committed generated file | The committed file may be stale |

If a clean build fails for environmental reasons, record the missing toolchain.
Distinguish "repository broken" from "host incomplete": both block runtime
evidence, but only the first is a code defect.

## 4. Baseline before editing

A baseline is the set of checks you will compare against after the change. It is
not optional. Without it, every pre-existing failure becomes indistinguishable
from a regression.

Run the narrowest useful set first, then widen:

```bash
# Examples; use the repository's own commands.
npm run lint
npm test -- --runInBand
npm run build

python -m pytest -q
python -m compileall -q src

cargo fmt --check
cargo clippy --all-targets -- -D warnings
cargo test --all

go vet ./...
go test ./...
```

Record for each check: command, exit status, number of tests, duration, and the
first failure if any. Save raw output in the task notes or a log file, not in
the repository.

### When the baseline is already red

| Baseline state | Decision |
| --- | --- |
| All green | Proceed. Re-run the same set after the change. |
| One known failing test unrelated to the task | Record it; do not fix it silently. Prove your change does not add failures. |
| Many failures caused by missing services or credentials | Mark runtime verification unavailable; use unit/static evidence; state the limitation. |
| Build fails at the current commit | Stop and report. A change cannot be validated on a broken build; fixing the build is separate work unless the task asks for it. |
| Flaky tests | Run the flaky subset several times, record the failure rate, and never cite one green run as proof. |
| Tests pass only with generated files from a previous build | Recreate them; the build is not reproducible until this is fixed. |

"The suite was already failing" is a finding, not a licence to ignore failures.
Capture the failure signature and compare it after your change.

## 5. Entry points and runtime topology

An entry point is where control enters the system, not necessarily `main`.

| Kind | Signals | Trace |
| --- | --- | --- |
| HTTP/RPC | Framework bootstrap, routes, OpenAPI/protobuf | Request -> middleware -> handler -> service -> data |
| CLI | `bin`, console scripts, argument parser | Args -> command -> service -> output/exit code |
| Worker | Queue consumer, scheduler, daemon entry | Message -> handler -> retries -> side effects |
| Desktop UI | App delegate, activity, window bootstrap | Event -> view model -> command -> state |
| Library | Exports, package entry | Public call -> internal module -> result |
| Build/plugin | Manifest scripts, plugin registration | Hook -> generated output or side effect |

```bash
grep -rn "\[project.scripts\]\|__main__\|FastAPI(\|Flask(" --include='*.py' --include='*.toml' . | head -30
node -e 'const p=require("./package.json"); console.log(p.main,p.bin,p.exports)'
grep -rnE "app\.(get|post|put|patch|delete)|router\.(get|post|put|patch|delete)" --include='*.ts' --include='*.js' src | head -40
grep -rn "fn main" --include='*.rs' . | head
```

For each entry point note the trigger, auth boundary, configuration and defaults,
data written and transaction boundary, error path, and the end-to-end test. A
repository with no identifiable entry point is usually a library, a monorepo of
packages, or a build that generates its entry point; resolve which before
assuming the application is broken.

## 6. Dependency and module graph

The dependency list is inventory. The graph is the risk.

```bash
cargo tree -e normal,build | head -100
npm ls --all --depth=3
python -m pipdeptree 2>/dev/null || python -m pip list --format=freeze
go mod graph | head -80
dotnet list package --include-transitive
./gradlew dependencies --configuration runtimeClasspath
```

For each direct dependency ask: is it imported by first-party code or only in the
manifest; is it maintained for this runtime; does it compile native code or need a
system library; what licence obligation does it bring; does the standard library
already cover it?

For the internal graph, search imports and references rather than trusting
directory names:

```bash
grep -rhoE '^(from|import) [a-zA-Z0-9_.]+' --include='*.py' src | sort | uniq -c | sort -rn | head -40
grep -rhoE "from ['\"]\.[^'\"]+" --include='*.ts' src | sed -E "s/.*from ['\"]//" | sort | uniq -c | sort -rn | head -40
grep -rn --exclude-dir=.git --exclude-dir=node_modules "OrdersTable\|createOrder" . | head -40
```

A cycle is a design signal, not automatically a bug. A shared `utils`/`common`
module with high fan-in is a coupling hub; changes there need broader tests. A
module with high fan-out is fragile and breaks first during refactoring. Generated
clients and schema files are boundary evidence: read the schema, not the output.

## 7. Data flow and state ownership

Find the source of truth before changing behaviour.

| State | Where | Writer | Readers | Risk |
| --- | --- | --- | --- | --- |
| Primary DB | `migrations/`, ORM models | Service A | Service A, reporting | Schema, backfill |
| Cache | Redis, in-process map | Service A | Service A | Key format, invalidation |
| Queue | Topic/stream, job table | API | Worker | Payload schema, retries |
| Files | Upload dir, object store | API/worker | Download, export | Format, retention |
| Client state | localStorage, preferences | UI | UI, sync | Upgrade migration |

Trace one write end to end: `POST /orders` -> auth middleware (user id) -> handler
(validation) -> service (business rules) -> repository (transaction, insert order
and outbox) -> commit -> 201. Trace one read the same way. If the paths disagree
about the schema, that is the change surface.

Before editing a schema-backed change, answer: is the migration additive or
destructive; can the old application run during rollout; is the backfill resumable;
what is the rollback (down migration, restore, forward fix); which reports,
exports or external consumers read the old shape? `references/engineering/databases/advanced-databases.md`
covers engine mechanics; `references/engineering/repository/schema-migrations.md` covers the
release sequence.

## 8. Test map

A test map answers "what will tell me I broke this?", not "how many tests exist?".

```bash
find . -type f \( -name '*test*' -o -name '*spec*' \) -not -path '*/node_modules/*' | head -80
grep -rn "test" .github/workflows package.json Makefile pyproject.toml 2>/dev/null | head -40
```

Record the framework and how to run one file, one test and a subset; which tests
exercise the entry point versus pure functions; fixtures, factories, golden files
and databases; skipped/quarantined/network tests; runtime (a 40-minute suite
changes the loop); and flakiness (run timing-sensitive subsets twice).

Line coverage is not contract coverage. For the area you will touch, find at least
one test at the boundary:

| Boundary | Evidence |
| --- | --- |
| HTTP API | Request/response test with status and body schema |
| CLI | Exit code, stdout/stderr, file effects |
| Database | Migration, constraint and transaction-rollback tests |
| Queue | Publish/consume, retry and duplicate delivery |
| Desktop UI | Window-tree test or scripted interaction |
| Library | Public API test with a compatibility fixture |

If no boundary test exists, add a characterisation test before changing
behaviour. `references/engineering/testing/testing.md` covers test design;
`references/engineering/repository/testing-architecture.md` covers the portfolio and
regression harness.

## 9. Risk map

Rank the areas the change may touch. A simple, explicit score is more useful
than a vague "high risk" label.

```text
risk = impact (1-5) x likelihood of defect (1-5) x blast radius (1-5)
```

| Factor | 1 | 3 | 5 |
| --- | --- | --- | --- |
| Impact | Cosmetic/internal | User-visible degradation | Data loss, security, outage |
| Likelihood | Pure function, covered | Shared state, weak tests | Concurrency, migrations, auth, generated code |
| Blast radius | One module | One service/package | Shared library, all tenants, schema |

Use the product, not the sum, to sort. A score of 75 is not "more precise" than
"high"; it is a prompt for a conversation.

| Area | Score | Why | Mitigation |
| --- | --- | --- | --- |
| `auth/session.ts` | 125 | Security boundary, many callers, weak tests | Contract tests, review by owner, staged rollout |
| `orders/repository.ts` | 45 | Money path, DB constraints | Migration test, transaction test, backup |
| `ui/theme.ts` | 9 | Cosmetic, isolated | Visual check only |

Every high-risk area needs a named check and a rollback. If you cannot name
either, the analysis is not finished.

## 10. Generated, vendored and boundary code

Editing the wrong copy is a classic expensive mistake.

| Kind | Signals | Rule |
| --- | --- | --- |
| Generated | Header comment, `*_generated.*`, `dist/`, `build/`, `target/` | Edit source/schema and regenerate |
| Vendored | `vendor/`, `third_party/`, internal licence | Patch only per convention; record it |
| Lockfiles | `package-lock.json`, `Cargo.lock`, `poetry.lock` | Change via package manager |
| Migrations | Timestamped SQL, Alembic/EF/Flyway | Append; never edit applied history |
| Minified assets | `.min.js`, source maps | Edit source and rebuild |
| Fixtures | Large JSON/CSV/golden files | Review the diff deliberately |

```bash
grep -rl "Code generated .* DO NOT EDIT\|@generated\|auto-generated" . 2>/dev/null | head -30
find . -maxdepth 2 -type d \( -name generated -o -name gen -o -name vendor -o -name third_party -o -name dist -o -name build \) -print
```

If generated output has drifted from its source, regenerate and check whether the
drift is part of the task. Do not hand-edit output while the generator keeps
producing the old result.

## 11. Find the implementation point

The implementation point is the smallest layer where the requested behaviour can
change correctly, not necessarily where the symptom appears.

1. **Reproduce or locate the symptom**: URL, command, UI action, log line, stack
   frame, failing test.
2. **Find the boundary**: route, CLI command, event handler, exported function.
3. **Follow the data**: which value is wrong, where is it created, transformed and
   stored?
4. **Find the owner of the rule**: validation, authorization, pricing, state
   transition. The correct point is where the rule belongs, not where the wrong
   value is printed.
5. **Check all callers**: a shared fix affects everyone; a handler fix may leave
   the same bug elsewhere.
6. **Check configuration and flags**: the same code may behave differently per
   tenant, environment or rollout cohort.
7. **Name the regression test**: if you cannot describe the failing case at the
   boundary, you have not found the point.

### Worked example: cross-tenant invoice read

Symptom: `GET /api/invoices/:id` returns another tenant's invoice when the id is
changed. The UI hides the link, but the API returns the row. Hiding the link more
thoroughly is not a fix.

```text
GET /api/invoices/:id
  -> auth middleware (session -> user_id)
  -> invoice controller (parse id -> InvoiceService.get(id))
  -> repository (SELECT * FROM invoices WHERE id = ?)
  -> serializer (row -> JSON)
```

The missing rule is tenant ownership. The correct point is the service or
repository boundary, not the serializer or UI. Scope the query by the
authenticated principal and return not-found for another tenant's row to avoid
leaking existence.

```ts
// Wrong: the caller must remember the check.
const invoice = await repo.findById(id);
if (invoice.tenantId !== user.tenantId) throw new Error("forbidden");

// Better: the scoped repository removes the unsafe read.
const invoice = await repo.findByIdForTenant(id, user.tenantId);
if (!invoice) throw new NotFoundError();
```

Then check every other read path (`list`, `export`, `search`, admin endpoints),
background/reporting queries that bypass the scope, whether tenant id comes from
the session or a client header, and whether tests cover two tenants with the same
invoice id. Add the two-tenant regression test at the API boundary.

```bash
grep -rn "invoices" --include='*.ts' src | head -40
grep -rn "FROM invoices\|invoices\." --include='*.sql' --include='*.ts' . | head -40
grep -rn "InvoiceService\.get\|\.getInvoice(" --include='*.ts' . | head -40
```

Negative evidence counts too: "no other handler calls `InvoiceService.get`
directly" increases confidence, provided generated clients and dynamic dispatch
were covered.

## 12. Monorepos and multi-project repositories

Find the workspace graph before running anything:

```bash
cat pnpm-workspace.yaml 2>/dev/null || node -e 'console.log(require("./package.json").workspaces)'
grep -n "\[workspace\]" -A20 Cargo.toml
find . -name go.mod -not -path '*/vendor/*'
cat settings.gradle settings.gradle.kts 2>/dev/null
ls WORKSPACE MODULE.bazel 2>/dev/null
```

For each affected project record its build/test command, dependency versions,
whether it consumes shared packages from the workspace or a registry, path-filtered
CI jobs, and whether a task cache (Nx, Turborepo, Bazel) can mask a missing
dependency. Run the affected project first; run shared-package dependents when
shared code changes. A root "test everything" command may take an hour and still
skip a platform job.

## 13. Legacy repositories

Legacy means valuable behaviour with structure that resists change, not merely
age. Adjust the procedure: build characterisation tests before editing when none
exist; derive build commands from CI, scripts and runtime errors; inventory imports
before removing "dead" dependencies; find copy-pasted variants; sample and version
undocumented data formats; identify config seams; and mark unknowns when the
original authors are unavailable. The implementation point often needs a seam
before it needs a fix: wrap, characterise, then change behaviour behind it.
`references/engineering/architecture/advanced-modernization.md` covers the mechanics;
`references/engineering/repository/legacy-modernization.md` covers delivery.

## 14. The repository brief

Keep the output short enough that someone can read it before a change. A full
template is in `templates/project-analysis.md`; the minimum brief is:

```text
Repo: billing-service @ 4f2c1ab (clean tree)
Purpose: tenant billing, HTTP API + worker
Stack: Python 3.13, FastAPI, PostgreSQL 16, Alembic, Redis
Build: uv sync --frozen; make build
Test:  pytest -q (214 passed, 11s); integration needs DATABASE_URL
Entry: app/main.py -> app/api/routes.py -> services -> repositories
Data: migrations/ (append-only), invoices table, outbox table
Risk: auth/session.py (security, high fan-in); invoice query lacks tenant scope
Test gap: no two-tenant API test; unit tests mock the repository
Implementation point: services/invoice_service.py + repositories/invoice_repo.py
Baseline: build pass, unit pass, integration not run (no PostgreSQL)
Rollback: revert commit; no schema change in this task
Unknowns: whether reporting reads invoices directly; owner must confirm
```

A brief that fits on one screen is more likely to be used than a 20-page report.
Attach the evidence ledger and raw baseline output separately.

## 15. Failure cases

| Symptom | Underlying cause | Prevention |
| --- | --- | --- |
| Fix works locally, fails in CI | Baseline used a cached or different toolchain | Reproduce the CI command and version pins |
| Bug returns in another endpoint | Only the reported path was traced | Search every caller and data path |
| Generated file change disappears | Edited generated output | Find the source/generator and change that |
| Migration works on empty DB, fails on real data | No production-shaped fixture | Seed realistic rows, constraints and nulls |
| "All tests pass" but feature is broken | Tests mock the changed boundary | Add a boundary/integration test |
| Unrelated diffs in the change | Pre-existing dirty tree or formatter | Record tree state; separate mechanical changes |
| Analysis takes days and changes nothing | No time box or decision to make | Frame one question; produce the brief; stop |
| Wrong tenant/account data exposed | Authorization checked in UI or after fetch | Enforce scope in the data-access boundary |
| Monorepo change breaks another app | Shared package blast radius missed | Build the workspace graph and run dependents |
| Legacy behaviour changes silently | No characterisation tests | Pin current outputs before refactoring |

## 16. Validation checklist

Before declaring the repository understood:

- [ ] Commit, branch and working-tree state are recorded.
- [ ] The build/test commands come from CI or a clean run, not only the README.
- [ ] A baseline was run and its failures are recorded.
- [ ] The entry point for the task is named and traced to the data layer.
- [ ] The dependency and module graph covers the affected area and its callers.
- [ ] Generated, vendored and migration boundaries are identified.
- [ ] The implementation point is named, with the reason it is the correct layer.
- [ ] At least one boundary test exists or will be added before behaviour changes.
- [ ] High-risk areas have a named check and rollback.
- [ ] Unknowns are listed with the command or person that would settle them.
- [ ] The brief predicts the files the change will touch; a search confirms it.
- [ ] No file has been modified during analysis except task notes outside the repo.

## Sources

- Git documentation: https://git-scm.com/docs
- GitHub Actions documentation: https://docs.github.com/en/actions
- Google Engineering Practices, code review: https://google.github.io/eng-practices/review/
- The Twelve-Factor App: https://12factor.net/
- CMake documentation: https://cmake.org/documentation/
- PostgreSQL DDL and locking documentation: https://www.postgresql.org/docs/current/ddl.html
- Martin Fowler, Strangler Fig Application: https://martinfowler.com/bliki/StranglerFigApplication.html

## Related

- `references/engineering/method/repository-analysis.md` — the first-pass map and command
  inventory this page operationalises.
- `references/engineering/method/engineering-workflow.md` — the task-level sequence around
  reconnaissance.
- `references/engineering/method/evidence-and-reporting.md` — evidence grades and claim
  labels used in the brief.
- `references/engineering/architecture/advanced-architecture.md` — deciding the target structure once the
  current one is understood.
- `references/engineering/tooling/build-systems.md` — build-system specifics.
- `templates/project-analysis.md` — the fill-in repository brief.
