---
title: "Starting a new application from an empty directory"
topic: "engineering/method/new-project-workflow"
scope: "The end-to-end procedure for a new project: requirements, architecture, stack choice, scaffold, dependencies, first tests, packaging and the release gate"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://12factor.net/
  - https://semver.org/
related:
  - references/engineering/method/engineering-workflow.md
  - references/engineering/method/architecture-selection.md
  - references/engineering/method/evidence-and-reporting.md
  - references/engineering/project-lifecycle/project-planning.md
  - references/engineering/testing/testing.md
  - references/engineering/deployment/packaging-and-updates.md
---

# Starting a new application

Use this page when the repository is empty or nearly empty and the request is
"build me an application". For a change inside an existing repository, use
`references/engineering/method/engineering-workflow.md` and
`references/engineering/method/repository-analysis.md` instead.

A new project fails in a different way from an old one. Nothing constrains the
choices, so the work drifts: a stack is chosen before the requirement is
understood, the scaffold grows without a first vertical slice, and the first
release is attempted before any artifact is installed. The order below exists
to prevent that drift.

## 1. Intake before technology

Write these down before naming a language or framework:

| Field | Question | Bad answer | Good answer |
| --- | --- | --- | --- |
| Outcome | What can the user do after this that they cannot do now? | "A modern app" | "Import a CSV and see the three totals it implies" |
| Users and scale | Who runs it, how many at once, on what machine? | "Everyone" | "One analyst, one desktop, 50k rows" |
| Platforms | Which operating systems must run the first release? | "All of them" | "Linux x86-64 first; Windows is a later target" |
| Constraints | Existing language, licence, offline use, deadline, hardware | "No constraints" | "Must stay offline; 8 GB RAM laptop; 6 weeks" |
| Data | What is stored, who owns it, how is it backed up? | "A database" | "Local SQLite file; user can export JSON" |
| Done | Which command or observation proves success? | "It works" | "`app --import sample.csv` prints 3 totals and exits 0" |

If the user cannot answer a field, choose a default, say that you chose it,
and record the assumption in the plan. Do not silently invent a requirement.

Use `templates/acceptance-criteria.md` for the outcome and its checks.

## 2. Architecture before the stack

Decide the shape first:

- **One process or two?** A desktop app with a local database is one process.
  A web UI with a server is two, plus the database.
- **Where does state live?** Memory, a local file, a local database, a server,
  or a service you do not own. State placement decides most of the risk.
- **What is the trust boundary?** User input, files, network payloads, model
  output. Everything crossing it needs validation.
- **What must be replaceable?** Keep the domain logic free of UI and transport
  code when the UI or protocol is likely to change.
- **What is deliberately not built?** Authentication, sync and multi-user
  support are common accidental additions. List them as non-goals.

Write one page with the decision and the rejected alternative. Use
`templates/architecture-decision-record.md` when the choice will outlive the
current task.

## 3. Choose the stack from constraints

Apply the project's constraints in this order:

1. The team's existing language and skill, unless it cannot meet a hard
   requirement.
2. The platform that must run natively. A cross-platform toolkit proves a
   cross-build, not a native run.
3. The distribution channel. An app store, a system package, a static binary
   and a container each impose different rules.
4. The runtime available on the target. Do not require a 400 MB runtime for a
   small tool if the target does not have it.
5. The library ecosystem for the hard part of the job. A graphics, parsing or
   database problem is decided by the library, not by syntax preference.

Reject a stack when it fails a hard constraint, not when it is unfamiliar.
State the constraint that decides the choice. "Popular" is not a constraint.

The quick comparison in `SKILL.md` and the full comparison in
`references/platforms/cross-platform/strategy-and-abstraction.md` are starting points, not
answers. Check the resolved version and its support window in the target
environment before committing.

## 4. Scaffold the smallest runnable thing

Create only what the first vertical slice needs:

- The project manifest and lockfile, committed together.
- One entry point that starts and prints a version.
- One test runner invocation that runs zero or one tests and exits 0.
- A README with the exact build, test and run commands.
- A `.gitignore` for build output, local databases, secrets and caches.
- A formatter and linter only if the project will keep them configured.

Do not add a plugin system, an event bus, a dependency-injection container or
a microservice split before the first slice works. Those are decisions that
need evidence from the code, and an empty repository has none.

Verify the scaffold itself before adding a feature:

```bash
<build command>      # exits 0
<test command>       # exits 0, even with no tests
<run command>        # starts and exits, or serves and answers
```

A scaffold that cannot run is not a starting point. Fix it before writing the
first feature.

## 5. Build one vertical slice

A vertical slice crosses every layer once: input, validation, domain logic,
persistence, output and one test at each boundary that matters. It is the
cheapest way to discover that the architecture is wrong.

For the slice:

1. Write the acceptance check from `templates/acceptance-criteria.md`.
2. Write a test that fails because the feature is absent.
3. Implement the smallest path that makes it pass.
4. Run the test, then run the application the way a user would.
5. Record the command and the observed output.

Only after the slice passes add the second feature, the settings screen or the
second platform. The architecture is easier to change while there is one
caller.

## 6. Dependencies

- Add a dependency for a hard problem, not for a helper function you can write
  in twenty lines.
- Read the licence before adding it.
- Check the resolved version, its release date and its support status.
- Prefer the library the ecosystem already ships with when both solve the job.
- Pin the version in the lockfile. Record why the dependency exists in the
  commit message or an ADR.
- Run the audit command your ecosystem provides, and say which command ran.

A dependency you cannot build offline is a delivery constraint. Decide that
before the release week.

## 7. Tests at the start

The first test suite has three jobs: prove the slice, protect the contract and
run in seconds.

| Level | What it proves | Minimum for a new project |
| --- | --- | --- |
| Unit | A rule, calculation or parser | One test per public rule |
| Integration | The real boundary: database, HTTP, file, process | One test that crosses it |
| End to end | A user path through the built artifact | One path, or an explicit gap |
| Static | Types, lint, schema | The project's own command |

Do not mock the boundary you are trying to prove. A store test with a fake
database is a unit test, not a persistence test. See
`references/engineering/testing/testing.md`.

## 8. Packaging from the first week

Build the artifact early, even if it is ugly:

- **Desktop**: one installable package for the first target, or a portable
  archive with a documented run command.
- **Web**: one command that starts the server with production settings, plus a
  health endpoint.
- **CLI**: one binary or one entry point, with `--version` and `--help`.
- **Library**: one built distribution that installs into a clean environment.

Install the artifact into a clean directory or environment and run it. A build
that succeeds but has never been installed is not a deliverable. Follow
`references/engineering/deployment/packaging-and-updates.md` for the channel you chose.

## 9. The release gate

Before calling the first version done:

- [ ] The acceptance checks pass on the target platform.
- [ ] A clean checkout builds with the documented command.
- [ ] The artifact installs, starts and is removed cleanly.
- [ ] The README states build, test, run and install commands that actually run.
- [ ] No secret, local path or machine-specific value is committed.
- [ ] The version is recorded in one place and matches the artifact.
- [ ] Known limitations name the platforms and paths that were not executed.
- [ ] The changelog or release notes say what the user can now do.

Tag or publish only when the user asks for that action.

## 10. Common failures

| Failure | Cause | Correction |
| --- | --- | --- |
| Stack chosen in the first minute | Requirement not written down | Return to intake; state the deciding constraint |
| Scaffold with ten empty modules | Architecture built before a slice | Delete unused modules; build one path end to end |
| "Works on my machine" | No clean-environment install | Install the artifact in a fresh directory |
| Tests pass, feature absent | Tests cover helpers, not the contract | Add one integration check at the real boundary |
| Cross-platform claim from one build | Cross-compilation treated as a run | Label the other platforms unexecuted |
| Release blocked by signing or CI | Optional infrastructure treated as a prerequisite | Ship locally; record the optional gap |

## 11. What to record

End the first release with the completion report in
`templates/completion-report.md`: goal, inspected state, changes, decisions,
checks with commands and results, runtime evidence, limitations and follow-ups.
That report is the handover document. The next session reads it instead of
guessing.
