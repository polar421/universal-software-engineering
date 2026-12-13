---
title: "The repository change workflow: baseline to clean commit"
topic: "engineering/repository/change-workflow"
scope: "A 12-step procedure for changing an existing repository safely, from baseline and branch isolation through targeted tests, diff review, commit hygiene and handover"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://git-scm.com/docs
  - https://git-scm.com/docs/git-worktree
  - https://docs.github.com/en/get-started/using-github/github-flow
  - https://www.conventionalcommits.org/en/v1.0.0/
  - https://keepachangelog.com/en/1.1.0/
  - https://google.github.io/eng-practices/review/developer/
  - https://semver.org/
related:
  - references/engineering/method/engineering-workflow.md
  - references/engineering/method/repository-analysis.md
  - references/engineering/method/evidence-and-reporting.md
  - references/engineering/testing/testing.md
  - references/engineering/repository/repository-analysis.md
  - templates/implementation-plan.md
  - templates/code-review.md
---

# The repository change workflow

`method/engineering-workflow.md` describes the shape of engineering work:
intake, recon, design, plan, implement, verify, review, report. This page is the
repository-level mechanics of that shape. It covers the parts that decide whether
a change is reviewable and reversible: isolating the workspace, keeping refactors
separate from behaviour changes, proving the baseline, reading a diff you wrote,
catching generated churn, and leaving a commit a stranger can understand.

The workflow assumes you are changing an existing repository, not creating one.
It applies to a one-day bug fix as a compressed version, and to a multi-week
migration as a repeated loop. It does not replace the project's own contribution
guide; where they conflict, the project's guide wins unless it is unsafe.

## Contents

- [When to use this page](#when-to-use-this-page)
- [When not to use it](#when-not-to-use-it)
- [The principles behind the steps](#the-principles-behind-the-steps)
- [Step 1: Record the baseline](#step-1-record-the-baseline)
- [Step 2: Isolate the workspace](#step-2-isolate-the-workspace)
- [Step 3: Locate the implementation point](#step-3-locate-the-implementation-point)
- [Step 4: Write the technical plan](#step-4-write-the-technical-plan)
- [Step 5: Implement incrementally](#step-5-implement-incrementally)
- [Step 6: Run targeted tests](#step-6-run-targeted-tests)
- [Step 7: Run the full regression suite](#step-7-run-the-full-regression-suite)
- [Step 8: Review the diff you wrote](#step-8-review-the-diff-you-wrote)
- [Step 9: Detect unintended changes](#step-9-detect-unintended-changes)
- [Step 10: Record the decision](#step-10-record-the-decision)
- [Step 11: Produce clean commits](#step-11-produce-clean-commits)
- [Step 12: Hand over](#step-12-hand-over)
- [When the baseline is already red: a worked decision](#when-the-baseline-is-already-red-a-worked-decision)
- [Rollback ladder](#rollback-ladder)
- [Worked example: a schema-backed API change in two commits](#worked-example-a-schema-backed-api-change-in-two-commits)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Any change to a repository you do not exclusively own.
- A change that touches more than one module, a schema, an API or a build.
- A bug whose fix could plausibly break a neighbouring behaviour.
- Work that will be reviewed, handed over, or released without you.
- A repository with a dirty tree, generated files, or an already-red baseline.

## When not to use it

- A throwaway spike in a scratch directory that will not be committed. Still run
  the baseline if you intend to draw conclusions from it.
- A single typo with no behaviour change and a clean tree. Read the diff and run
  the nearest test; skip the ceremony.
- Emergency incident mitigation where restoring service outranks a clean history.
  Stabilise first, then reconstruct a reviewable change; do not pretend the hotfix
  followed this process.

## The principles behind the steps

1. **Baseline before belief.** You cannot distinguish your breakage from the
   repository's without a before-state.
2. **One concern per commit.** A rename, a refactor and a behaviour change in one
   diff cannot be reviewed or reverted independently.
3. **Evidence at the boundary.** A unit test that mocks the changed layer does
   not prove the user-visible behaviour.
4. **The diff is the change.** Untracked files, generated output and formatter
   churn are part of what you are shipping, whether you intended them or not.
5. **Reversibility is a feature.** Every step should have a way back that does
   not require reconstructing the old state from memory.
6. **The commit is for the next reader.** It explains why the change exists and
   what was verified, not merely which files moved.

## Step 1: Record the baseline

Run the checks before editing. Capture command, exit status, counts, duration and
the first failure in a task log outside the repository.

```bash
mkdir -p ../task-notes
{ git rev-parse HEAD; git status --short --branch; date -u +%FT%TZ; } | tee ../task-notes/baseline.txt
npm ci && npm run lint && npm test -- --runInBand && npm run build \
  2>&1 | tee -a ../task-notes/baseline.txt
```

Use the repository's commands, taken from CI or the manifest. For a large suite,
run the relevant subset first, then the full suite once. Record what you did not
run and why. "Tests pass" without command and environment is not reproducible.

| Baseline condition | Action |
| --- | --- |
| Unrelated pre-existing failure | Record the signature; do not fix it here; compare after. |
| Build/affected tests blocked | Stop and report, or agree that fixing the baseline is the first task. |
| Missing service/credential | Mark that evidence level unavailable; use unit/static checks. |
| Flaky test | Repeat it, record the rate; one green run is not proof. |
| Caused by user's uncommitted changes | Preserve them; analyse against them; ask before touching. |

Never make a red baseline green by deleting, skipping or weakening tests. If a
test is genuinely obsolete, that is a separate, explained change.

## Step 2: Isolate the workspace

Do not work on a shared branch or disturb the user's checkout. Prefer a worktree
when the tree is dirty or the task will take more than a short session.

```bash
git fetch origin
git switch -c fix/invoice-tenant-scope origin/main
# Or, leaving the original checkout untouched:
git worktree add ../billing-fix -b fix/invoice-tenant-scope origin/main
```

Inspect what would move first: `git status --short`, `git stash list`,
`git branch --show-current`. Never discard untracked or modified files you did not
create, and never `git clean -fdx` in a shared checkout; it removes ignored local
config, databases and credentials. Initialise submodules and record their commits.
If the task depends on the user's uncommitted state, work with it and keep it out
of your commits.

## Step 3: Locate the implementation point

Use `references/engineering/repository/repository-analysis.md` for the full procedure. The minimum for
a change is:

```bash
# Where does the symptom enter?
grep -rn "the route, command or symbol" --include='*.py' --include='*.ts' src

# Who calls the function you are about to change?
grep -rn "function_name\|ClassName" --include='*.py' --include='*.ts' . | head -40

# Which tests exercise the boundary?
grep -rn "endpoint\|command\|tenant" --include='*test*' --include='*spec*' tests | head -40
```

Write one sentence: "The behaviour is owned by `<file/function>`; the change is
correct there because `<reason>`; callers are `<list>`." If the sentence needs
"and also", you may have more than one implementation point or an unresolved
design question.

Do not start editing until you can name the regression test you will add.

## Step 4: Write the technical plan

A plan is not a task list in your head. Use
`templates/implementation-plan.md` and keep it proportional: three lines for a
small fix, a page for a migration.

```text
Goal: reject cross-tenant invoice reads at the data-access layer.
Non-goal: changing the admin reporting query.
Steps:
  1. Add failing two-tenant API test. Check: fails with 200, expected 404.
  2. Scope repository reads by tenant. Check: new test passes; unit suite passes.
  3. Audit other invoice read paths. Check: search + tests for list/export.
Risk: reporting may read the table directly; rollback is a revert (no schema).
```

Every step needs a check. A plan whose only check is "run all tests at the end"
defers discovery to the most expensive moment.

Order the work:

1. Risky unknowns first, as a spike or a failing test.
2. Behaviour-preserving refactor before the behaviour change.
3. Schema expansion before code that needs it; contraction after old readers are
   gone.
4. Documentation and changelog with the behaviour change, not weeks later.

## Step 5: Implement incrementally

Each increment should leave the tree buildable where practical and be committed
separately when conventions allow.

| Change | Commit | Evidence |
| --- | --- | --- |
| Rename, extract, move | `refactor:` | Existing tests pass unchanged |
| Add a failing regression test | `test:` or first fix commit | Fails for the expected reason |
| Fix the defect | `fix:` | New test and existing suite pass |
| Add a feature | `feat:` | New boundary test plus suite |
| Expand a schema | `migration:` | Up/restore test |
| Reformat only | `style:` | `git diff -w` is empty |

For a defect, make the failing test visible before the fix. If it passes against
the old code, it does not reproduce the defect. For a feature, a contract test
that fails because the route does not exist is still connected evidence.

Keep the diff reviewable: one concern at a time; no reformatting of untouched
code; no debug prints, commented-out code or temporary files; no unrelated
dependency upgrade. Record unrelated defects and leave them unless they block the
task.

## Step 6: Run targeted tests

Run the narrowest test that can fail for the change, then the surrounding module.

```bash
# Python
python -m pytest tests/test_invoice_api.py -q
python -m pytest tests/test_invoice_api.py::test_cross_tenant_read -q

# Node
npm test -- --runTestsByPath src/invoice/invoice.test.ts
npm test -- -t "cross-tenant"

# Rust
cargo test invoice::tenant -- --nocapture

# Go
go test ./internal/invoice/... -run TestCrossTenant -v
```

The targeted test must fail before the fix and pass after it. If you cannot make
it fail, mutate the production code temporarily (for example, remove the tenant
predicate) and confirm the test catches it. Then restore the code.

Also run the tests of every direct caller, not only the changed module. A shared
helper used by billing and reporting needs both suites.

## Step 7: Run the full regression suite

After the targeted checks pass, run the same full set you baselined. Compare
counts and failure signatures, not only exit status.

```bash
npm run lint && npm test -- --runInBand && npm run build
```

Record:

- Total tests and pass/fail/skip counts versus baseline.
- New warnings or deprecations introduced by the change.
- Any test that had to be updated, and why the update is legitimate.
- Checks that could not run (missing service, platform, credential).

A regression suite that is green because tests were skipped is not green. Inspect
the skip count and the test runner's summary.

## Step 8: Review the diff you wrote

Review in layers: shape, content, hazards.

```bash
git status --short && git diff --stat && git diff --name-status
git diff --check                 # whitespace errors, conflict markers
git diff                         # unstaged
git diff --cached                # staged
git diff HEAD                    # everything to be committed
git diff -w --stat               # whitespace-only changes
```

Ask, in order:

1. **Scope:** does every file trace to the request or an exposed defect? Name the
   reason for each.
2. **Shape:** is the change in the right layer? A UI fix for an API authorization
   bug hides the symptom.
3. **Correctness:** error paths, boundaries, null/empty, concurrency, cleanup,
   transaction scope, compatibility.
4. **Tests:** does the test fail without the fix, and assert behaviour rather than
   mirror the implementation?
5. **Hazards:** secrets, personal data, debug output, unsafe deserialization,
   shell/path injection, authorization gaps.
6. **Noise:** generated files, lockfile churn, formatting, mode changes, vendored
   code, unrelated renames.

Read the diff, not the editor: the final file can look right while the diff shows
a deleted guard, changed default or lost error branch. Read `-` lines as carefully
as `+` lines. Use `templates/code-review.md` for the full checklist.

## Step 9: Detect unintended changes

| Kind | Detection | Action |
| --- | --- | --- |
| Generated output | `dist/`, `generated/`, `*.pb.go` in the diff | Regenerate from source; commit only per convention |
| Lockfile churn | Lockfile changed without a manifest change | Restore or explain the dependency change |
| Vendored code | Diff under `vendor/`, `third_party/` | Revert unless deliberately patching; record it |
| Formatting | Large whitespace-only diff | `git diff -w`; move formatting to its own commit |
| File mode | `old mode 100644 new mode 100755` | Restore unless intentional |
| Secrets | `.env`, keys, tokens, connection strings | Remove; rotate if exposed; do not rewrite shared history casually |
| Debug artefacts | `print`, `console.log`, `.only`, breakpoints, temp files | Remove before commit |
| Untracked files | `??` in `git status` | Add intentionally or ignore; never commit by accident |

```bash
git diff -w --stat
git ls-files --others --exclude-standard
git diff -U0 | grep -nE '^\+.*(console\.log|print\(|debugger|\.only\()' || true
```

If a generated file is tracked, the repository's convention decides whether it
belongs in the commit. Change the generator, not the output.

## Step 10: Record the decision

Not every change needs an ADR. Record a decision when it is costly to reverse or
when a future maintainer would otherwise ask "why not the obvious approach?".

Use `templates/architecture-decision-record.md` for:

- A new public API, schema or storage engine.
- A dependency added or replaced.
- A compatibility break or deprecation.
- A workaround for an upstream defect, with the removal condition.
- A security or data-retention trade-off.

A lightweight decision note in the commit message is enough for smaller choices:

```text
Decision: scope invoice reads in the repository, not the controller.
Why: every read path must enforce tenant isolation; a controller check is easy
to omit and does not cover export/reporting.
Rejected: middleware rewrite (too broad for this fix).
Removal condition: none; this is the intended boundary.
```

Link the decision from the commit or PR. An ADR that says only "we decided X"
without context, alternatives and consequences is a note, not a decision record.

## Step 11: Produce clean commits

Stage deliberately:

```bash
git add -p path/to/file          # choose hunks
git add tests/test_invoice.py
git diff --cached --check && git diff --cached --stat
git restore --staged path/to/file  # unstage
```

Do not use `git add .` with generated output, local config or untracked
experiments. Review `git status` before staging.

```text
fix(invoice): scope reads to the authenticated tenant

Cross-tenant ids returned another tenant's row because the repository looked up
by primary key only. The API hid the link but did not enforce scope.

- Add findByIdForTenant and use it on all invoice read paths.
- Add a two-tenant regression test for read, list and export.
- Keep the admin reporting query unchanged; it is scoped separately.

Verified: pytest tests/test_invoice_api.py (18 passed); full suite 214 passed.
No schema change; rollback is a revert of this commit.
Refs: SEC-412
```

A useful message states what changed, why the old behaviour was wrong, what was
verified and what was not, and any compatibility/rollback note. Avoid "update
files" or claiming checks you did not run.

Amend only unpushed local commits. Do not rebase or force-push a shared branch
without explicit authorization. If a hook fails, fix the cause; do not bypass it
with `--no-verify` unless the user accepts the risk and you record why.

## Step 12: Hand over

The handover is part of the change, not an afterthought.

Include:

- The commit range and a one-paragraph summary.
- Baseline versus final check results, including counts.
- Runtime evidence observed, with the command and environment.
- What was not run and why (platform, service, credential).
- Rollback steps and any data/schema considerations.
- Follow-ups deliberately left out of scope.
- The decision record or ADR link, if any.

Use `templates/completion-report.md` when the work is substantial. For a small
change, the PR description can carry the same information in a few lines.

## When the baseline is already red: a worked decision

Baseline: `pytest -q` gives 212 passed, 2 failed in `test_reporting.py`, both
`ConnectionRefused` because no PostgreSQL is running. The task is an invoice
authorization fix in the API layer.

1. Record the two failures and their signatures.
2. Determine that the reporting tests need a service this host does not have.
3. Run the API tests plus the unit suite, which do not need PostgreSQL.
4. Mark integration/database evidence unavailable in the handover.
5. After the change, run the same checks; confirm the same two failures and no
   new ones.
6. Do not claim "all tests pass"; claim "214 API/unit tests pass; 2 reporting
   integration tests could not run without PostgreSQL, same as baseline."

This is honest and still useful. A red baseline does not prevent safe work; it
prevents unqualified claims.

## Rollback ladder

Choose the least destructive rung that restores the desired state.

| Rung | Command | Use when |
| --- | --- | --- |
| Discard unstaged edit | `git restore path` | The change is not wanted; no commit exists |
| Unstage | `git restore --staged path` | The commit is not formed yet |
| Revert a commit | `git revert <sha>` | The commit is pushed/shared; preserves history |
| Reset local branch | `git reset --soft HEAD~1` | Unpushed commit; keep changes staged |
| Restore a file from a commit | `git checkout <sha> -- path` | A single file regressed; verify the rest |
| Restore database | backup/restore procedure | Migration changed data; code revert alone is insufficient |
| Roll back deployment | previous artifact/flag | Runtime regression; no rebuild required |

Do not use `git reset --hard` or force-push as a first response. They destroy
work and are hard to undo. If a schema migration has run, a code revert may not
be sufficient; use the migration's tested rollback or a forward fix.

## Worked example: a schema-backed API change in two commits

Task: add `POST /invoices/:id/void`, idempotent, with an audit timestamp, no break
for old clients, and reporting must keep working.

**Commit 1 — expand the schema and data layer.**

```sql
ALTER TABLE invoices ADD COLUMN voided_at TIMESTAMPTZ NULL;
CREATE INDEX CONCURRENTLY idx_invoices_voided_at ON invoices (voided_at)
  WHERE voided_at IS NOT NULL;
```

`CREATE INDEX CONCURRENTLY` cannot run inside a transaction; use a
non-transactional migration step or a normal index on a small table.

The repository reads/writes the new nullable field; old code ignores it. Tests:
migration applies to seeded data; old rows read as not voided; restore test passes.

```bash
git add migrations/0042_invoice_voided_at.sql src/invoice/repository.ts tests/migration.test.ts
git commit -m "migration(invoice): add nullable voided_at with partial index"
```

**Commit 2 — add the endpoint and contract.**

```ts
app.post("/invoices/:id/void", async (req, res) => {
  const key = req.header("Idempotency-Key");
  if (!key) return problem(res, 400, "idempotency_key_required");
  const result = await invoiceService.voidOnce({
    invoiceId: req.params.id, tenantId: req.user.tenantId,
    idempotencyKey: key, now: clock.now(),
  });
  if (result.kind === "not_found") return problem(res, 404, "not_found");
  return res.status(200).json(toInvoiceResponse(result.invoice));
});
```

Tests: void succeeds; same key returns the same body and timestamp; another tenant
gets 404; repeated void is idempotent; old responses still parse; reporting still
sees the row. Full suite and migration test pass.

```bash
git add src/invoice tests/invoice.void.test.ts
git commit -m "feat(invoice): add idempotent void endpoint"
```

Two commits because schema and behaviour can ship and roll back independently,
and the reviewer can see old readers remain compatible before the endpoint appears.

## Failure cases

| Symptom | Cause | Prevention |
| --- | --- | --- |
| Change includes unrelated files | Dirty tree or `git add .` | Record tree state; stage hunks deliberately |
| Fix cannot be reverted without breaking the build | Refactor and behaviour mixed | Separate commits; keep each buildable |
| New test passes before the fix | Test does not exercise the defect | Run it against the old code; mutate to confirm |
| All tests pass, feature fails | Boundary mocked or route not exercised | Add a contract/integration test at the entry point |
| Generated files churn every build | Generated output tracked without a stable generator | Regenerate from source; pin generator version |
| Review misses a deleted guard | Reviewer read the final file, not the diff | Review `git diff`, especially removed lines |
| Baseline failure blamed on the change | No baseline record | Capture the exact signatures before editing |
| Commit message says "fixed bug" | No why, no evidence, no rollback | Use the structured message |
| Force-push loses a reviewer's context | History rewritten on a shared branch | Revert or append; force-push only with explicit approval |
| Migration deployed, code rollback fails | Schema and code coupled | Expand/contract; keep old readers compatible |

## Validation checklist

Before handing over:

- [ ] Baseline command, environment and failure signatures are recorded.
- [ ] The working tree contains only intended changes; untracked files are
  deliberate.
- [ ] The implementation point is named, and all callers/read paths were checked.
- [ ] The regression test fails without the fix (or the reason it cannot is
  recorded).
- [ ] Targeted tests, then the full baselined suite, pass with comparable counts.
- [ ] `git diff --check` is clean; no conflict markers or whitespace errors.
- [ ] `git diff --stat`, `--name-status` and the full diff were reviewed.
- [ ] Generated, vendored, lockfile and formatting churn are absent or explained.
- [ ] No secrets, personal data, debug output or temporary files are staged.
- [ ] Refactor and behaviour change are in separate commits where practical.
- [ ] Commit message states why, what was verified and how to roll back.
- [ ] Handover names unexecuted checks and platforms.
- [ ] A schema or data change has a tested rollback/restore, not only a code
  revert.

## Sources

- Git documentation: https://git-scm.com/docs
- Git worktree documentation: https://git-scm.com/docs/git-worktree
- GitHub flow: https://docs.github.com/en/get-started/using-github/github-flow
- Conventional Commits: https://www.conventionalcommits.org/en/v1.0.0/
- Keep a Changelog: https://keepachangelog.com/en/1.1.0/
- Google Engineering Practices, developer guide: https://google.github.io/eng-practices/review/developer/
- Semantic Versioning: https://semver.org/

## Related

- `references/engineering/method/engineering-workflow.md` — the task-level sequence this page
  makes concrete.
- `references/engineering/repository/repository-analysis.md` — finding the implementation point and
  establishing the baseline in depth.
- `references/engineering/testing/testing.md` — choosing and writing the tests used here.
- `templates/implementation-plan.md` — per-step plan with checks and rollback.
- `templates/code-review.md` — the full review checklist.
- `templates/completion-report.md` — the handover format.
