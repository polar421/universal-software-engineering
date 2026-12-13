---
title: "Engineering workflow: intake to verified delivery"
topic: "engineering/method/engineering-workflow"
scope: "The end-to-end procedure for substantial engineering work, including permissions, verification, release, upgrade, recovery and reporting"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://12factor.net/
  - https://www.atlassian.com/incident-management
related:
  - references/engineering/method/repository-analysis.md
  - references/engineering/method/evidence-and-reporting.md
  - references/engineering/testing/testing.md
  - references/engineering/project-lifecycle/release-engineering.md
  - references/engineering/deployment/packaging-and-updates.md
---

# Engineering workflow

This is the procedure behind the short loop in `SKILL.md`. It exists because
the expensive failures in software work are rarely syntax errors. They are
misunderstood requirements, changes in the wrong layer, tests that never
exercised the defect, and reports that claimed more than was verified.

## When to use this page

- Any task larger than a one-line, obvious fix.
- Work in an unfamiliar repository or on a platform you have not touched.
- Changes that cross module, service, schema or platform boundaries.
- A request that is ambiguous, risky, or likely to expand in scope.
- Preparing a handover, review or release report.

For a typo or a self-contained one-function change, use steps 2, 4, 6 and 8.
For reading the codebase first, see `method/repository-analysis.md`.

## Contents

1. Intake
2. Reconnaissance
3. Design
4. Planning
5. Implementation
6. Verification
7. Review
8. Reporting
9. Permission and risk tiers
10. Working with the user
11. A worked example
12. Failure modes
13. Release, upgrade and recovery

## 1. Intake

Write down, before touching the repository:

- **Goal**: the observable outcome the user wants.
- **Non-goals**: what is explicitly out of scope.
- **Targets**: operating systems, architectures, runtimes, browsers, devices.
- **Constraints**: language, framework, dependencies, performance, licence,
  deadlines, API compatibility, data that must be preserved.
- **Definition of done**: the check that will prove it. "Settings persist across
  restart" is testable; "settings work" is not.

If the request is ambiguous in a way that changes the implementation, ask one
focused question. If it is merely underspecified, choose the smallest reasonable
interpretation, state the assumption, and proceed. Do not stall on reversible
details.

**Exit criterion:** you can explain the task back without adding requirements.

## 2. Reconnaissance

Inspect before changing. The full checklist is in
`method/repository-analysis.md`; the minimum is:

| Area | What to find |
| --- | --- |
| Language/runtime | Versions pinned by lockfiles, toolchain files, CI |
| Build | Build system, targets, profiles, generated sources |
| Dependencies | Direct and notable transitive, licence, platform-specific |
| Entry points | main, server bootstrap, CLI dispatch, app delegate, activity |
| Tests | Framework, location, how to run a subset, current status |
| Conventions | Formatting, error style, naming, module layout |
| Data | Schema, migrations, persistence, fixtures |
| Delivery | CI workflows, packaging, release scripts |
| Docs | README, ADRs, contribution guide, known issues |

Also record the current state of the working tree. If it already contains
unrelated changes, do not mix them into your diff.

**Exit criterion:** you can name the files the change will touch and the exact
commands that will check it.

## 3. Design

Describe the approach in a few sentences:

```text
Approach:
- Add a platform-neutral SettingsStore trait in domain/.
- Implement it with GSettings on Linux and the registry on Windows.
- Inject it at the app boundary; no widget reads config directly.
Alternatives rejected:
- Reading environment variables everywhere: untestable, no persistence.
- A new dependency: unnecessary for two key/value lookups.
Risk:
- Existing settings keys must keep their names or users lose preferences.
```

Consider at least two options, including "do nothing" or "use the existing
mechanism". The smallest change that satisfies the requirement is usually the
right one, but not when it leaves the root cause in place.

Questions the design must answer:

- Which layer owns the new behaviour?
- What is the data flow and the failure path?
- How is it tested at the level where it can fail?
- What happens on upgrade, rollback and concurrent use?
- Does it change a public API, file format or database schema?

**Exit criterion:** the approach fits the existing architecture, or the
deviation is explicit and justified.

## 4. Planning

Turn the design into ordered tasks, each independently verifiable:

```text
1. Add SettingsStore interface and in-memory implementation.  Check: unit tests.
2. Add Linux GSettings backend.                              Check: backend test + manual read/write.
3. Add Windows registry backend.                             Check: Windows VM test.
4. Wire the app boundary; remove direct config reads.        Check: existing tests + launch.
5. Migrate legacy keys.                                      Check: upgrade test from old data.
6. Update docs and changelog.                                Check: links render.
```

Rules:

- Put risky or unknown work early; a spike that fails changes the plan.
- Separate refactoring from behaviour change; land them in different commits.
- Keep each task small enough that a failure is local.
- Name the verification for each task, not only for the whole.

**Exit criterion:** each task has a check, and the order respects dependencies.

## 5. Implementation

- Read the surrounding code and match its style, even if you would write it
  differently in a new project.
- Change one concern at a time. Do not reformat untouched code.
- Handle errors at the level that can do something about them; do not swallow
  them to make the happy path compile.
- Preserve existing behaviour unless the request changes it. If you must change
  it, make the change visible and testable.
- Do not add a dependency for something the standard library or existing code
  already does. If you do add one, justify it and check licence/platform fit.
- Do not leave debug prints, commented-out code, or temporary files in the diff.
- Keep commits or change sets reviewable. A 2,000-line diff with no narrative is
  not reviewable.

**Exit criterion:** every changed line traces to the request or to a defect the
change exposed.

## 6. Verification

Verification is a ladder. Climb as high as the change requires:

| Level | Evidence | Proves |
| --- | --- | --- |
| Compile/build | Exit status 0 | Syntax and types are coherent |
| Static analysis | Linter/typechecker clean | Known defect classes absent |
| Unit tests | Targeted tests pass | Logic under test behaves |
| Integration tests | Components together pass | Contracts and wiring hold |
| Runtime | The actual feature observed working | The user-visible behaviour exists |
| Platform | Same check on each target OS/device | Portability is real |
| Regression | Existing suite plus the old bug's reproduction | Nothing nearby broke |
| Performance | Before/after measurement | The claim about speed is true |

Rules:

- Run the narrowest check that can fail for the change first; widen only as
  needed.
- A test that passes before the fix and after the fix did not test the fix.
- Do not weaken assertions, skip tests or add suppressions to get green.
- If a check cannot run, record it as unavailable and say what would be needed.
- Capture the command, result and environment in the report.

**Exit criterion:** the failure mode is demonstrably gone, and the evidence
matches the claim you intend to make.

## 7. Review

Review your own diff before declaring done:

- [ ] Only intended files changed; no generated or vendored files unless required.
- [ ] No secrets, tokens, personal data or internal URLs.
- [ ] Error paths handled; no swallowed exceptions.
- [ ] Inputs validated at the boundary.
- [ ] Resource cleanup (files, sockets, transactions, subscriptions).
- [ ] Concurrency: shared state protected, cancellation respected.
- [ ] Tests cover the new behaviour and the old failure.
- [ ] Docs/changelog updated where behaviour or usage changed.
- [ ] Commit message or report explains why, not only what.
- [ ] The change works on every platform it claims.

If a reviewer would ask "what about X?", answer it in the diff or the report.

## 8. Reporting

Use `templates/completion-report.md`. The report is part of the work, not
paperwork:

```text
Goal and scope:
Initial state inspected:
Changes (files, behaviour, why):
Design decisions and alternatives rejected:
Checks run (command -> result -> environment):
Runtime evidence (observed, not inferred):
Known limitations and unverified areas:
Follow-ups / rollback notes:
```

Report what happened, in the order it happened, with the real results. If a
command failed and was fixed, say so. If a platform was not tested, say which
one and why. Do not describe a plan as an accomplishment.

## 9. Permission and risk tiers

| Tier | Examples | Default |
| --- | --- | --- |
| 0 Read-only | Read files, search, inspect logs, read-only DB queries | Proceed |
| 1 Local reversible | Edit source, add tests, create a branch/worktree | Proceed within task |
| 2 Local execution | Build, test, lint, run bounded programs | Proceed |
| 3 Environment change | Install packages, change services/config, run dev migrations | Explain scope first |
| 4 External/consequential | Push shared branch, publish, deploy, delete data, change account security | Explicit authorization |

Authorization is per action. Permission to run tests is not permission to
deploy. Permission to fix a bug is not permission to upgrade the framework.
When in doubt, do the reversible part and ask about the irreversible part.

Destructive operations deserve a pause: `rm -rf`, `DROP TABLE`, force-push,
history rewrite, credential rotation, production migration. Take a backup,
prefer a dry run, and know the rollback before starting.

## 10. Working with the user

- Ask only when the answer changes the work and cannot be discovered. One good
  question beats five preference questions.
- State material assumptions as you make them: "assuming the existing JSON
  format must remain readable".
- Surface blockers early with the specific missing input or permission.
- Do not silently expand scope. If you notice an unrelated bug, report it and
  leave it unless it blocks the task.
- When the user asks for a specific output path, format or command, honour it
  exactly and check the result against that requirement.

## 11. A worked example

Request: "CSV export crashes when a note contains a newline."

1. **Intake**: goal is a CSV that opens correctly in Excel/LibreOffice with
   embedded newlines; non-goal is changing the export format.
2. **Recon**: exporter lives in `src/export/csv.ts`, tests in
   `src/export/csv.test.ts`, uses manual string concatenation, no quoting.
3. **Design**: escape per RFC 4180 — wrap fields containing `"`, comma, CR or LF
   in quotes and double embedded quotes. Alternative rejected: replacing
   newlines with spaces, which loses data.
4. **Plan**: add a failing test with newline/comma/quote fields; implement
   escaping; run the suite; check the downloaded file in a spreadsheet.
5. **Implement**: one helper plus tests; no other changes.
6. **Verify**: new test fails before, passes after; full suite passes; open the
   exported file and confirm the note is one cell with the line break.
7. **Review**: diff contains one helper and tests; no secrets; no unrelated
   formatting.
8. **Report**: state the RFC, the test evidence, and that Excel was checked
   manually while LibreOffice was not.

This is the shape for almost every task, regardless of language.

## 12. Failure modes

| Failure | Consequence | Prevention |
| --- | --- | --- |
| Editing before reading | Wrong layer, duplicated logic | Recon checklist |
| Solving the symptom | Bug returns in another form | Find the reproduction and the root cause |
| Silent framework swap | Large unreviewed risk | Propose migrations explicitly |
| Test written after and mirroring the code | Test cannot fail | Write the failing case first or mutate the code to check |
| Green build reported as working feature | User discovers it broken | Runtime observation |
| Scope creep during a fix | Unreviewable diff | Plan and review against the request |
| Ignoring platform differences | Works on dev, fails on target | Build/test matrix |
| Swallowed error | Data loss hidden | Error handling review |

## 13. Release, upgrade and recovery

A release claim has five separate parts. Test them separately. A build is not
an install, an install is not an upgrade, and an upgrade is not a rollback.

### Release verification

- Build from a clean checkout with the command in the project documentation.
- Record the artifact name, size and SHA-256.
- Install the artifact into a clean directory or machine, not the build tree.
- Run the installed artifact: its version, a health check, or one real user path.
- Read the installed bytes back and compare them with the recorded hash.
- Put the exact commands and their output in the release report.

A release is verified when the installed artifact runs. A green build only
proves that the compiler accepted the source.

### Installation

- Install the way the target user will: package manager, installer or archive.
- Check the install path, file permissions, service unit or desktop entry.
- Check that a second install is refused or replaces the old copy safely.
- Check that uninstall removes the program and leaves user data in place.
- Keep the program, configuration and user data in separate paths, so an
  upgrade does not overwrite data and a rollback does not delete it.

### Upgrade compatibility

- Upgrade from the previous release's data and configuration, not from a fresh
  database. A fresh install proves nothing about an existing user.
- Apply migrations in order. Make each step idempotent where the platform allows
  it, and stop on the first failure rather than continuing with partial state.
- Keep the old data readable for the rollback window, or state clearly that the
  upgrade is one-way.
- Test the downgrade policy. It is supported, unsupported, or blocked with a
  clear message; all three are acceptable, silence is not.
- For an API, file format or protocol, test one old client or one old file. The
  new code reading its own output proves nothing about compatibility.

### Rollback

- Keep the previous artifact. If a migration ran, also keep a backup taken
  immediately before it.
- Write the rollback steps before the release, and run them at least once.
- Know the point of no return. If a schema change cannot be reversed, say so in
  the release notes.
- After a rollback, start the old version and read its data. A rollback that
  leaves the service unable to start is a second incident.
- Do not leave two versions writing to the same data directory.

### Backup and recovery

- Back up data, configuration and secrets separately. Secrets need their own
  access control and rotation policy; they do not belong in the data backup.
- Take a consistent backup: stop writes, take a snapshot, or use the storage
  engine's online backup command. Copying open files is not a backup.
- Verify the backup by restoring it into a clean location and reading it back.
- Record a recovery point objective and a recovery time objective, or state that
  they are unknown.
- Test restore on a schedule. An untested backup is a hypothesis.

| Claim | Minimum evidence |
| --- | --- |
| Release verified | Installed artifact runs; installed hash matches the recorded hash |
| Install works | Clean install, start, then uninstall with user data preserved |
| Upgrade works | Previous release data migrated; new version starts and reads it |
| Downgrade policy | Old version starts after rollback, or the block is explicit |
| Backup usable | Restore into a clean location, then read the restored data |
| Recovery time known | Measured restore duration on this machine and data size |

Do not claim any of these from a build log. If a step was not run, name it and
say what would be needed.

## Sources

- The Twelve-Factor App, https://12factor.net/
- Atlassian incident management (for rollback and post-incident practice),
  https://www.atlassian.com/incident-management

## Related

- `references/engineering/method/repository-analysis.md` for the recon procedure.
- `references/engineering/method/architecture-selection.md` for design decisions.
- `references/engineering/testing/testing.md` for test strategy.
- `templates/completion-report.md` for the report format.
