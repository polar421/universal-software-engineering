---
title: "Existing-repository engineering and complete application delivery"
topic: "engineering/repository/real-world-repository-and-application-engineering"
scope: "How to enter a pinned existing repository, define and verify a substantial change, and build complete desktop, web, backend and mobile applications with honest evidence"
status: verified
last_verified: 2026-12-07
confidence: high
sources:
  - https://github.com/benhoyt/goawk
  - https://github.com/pallets/click
  - https://github.com/expressjs/express
  - https://github.com/jhy/jsoup
  - https://docs.gtk.org/gtk4/
  - https://nodejs.org/api/sqlite.html
related:
  - references/engineering/repository/change-workflow.md
  - references/engineering/repository/repository-analysis.md
  - references/engineering/repository/testing-architecture.md
  - references/engineering/performance/performance.md
  - references/engineering/debugging/debugging.md
---

# Existing-repository engineering and complete application delivery

Authored exercises prove toolchain familiarity. They do not prove that a change
can be made inside software someone else designed, with its own build system,
test suite, conventions and failure modes. This page is the method used by the
Phase 13 evidence: real pinned repositories, substantial changes, and complete
applications whose runtime was exercised.

## Two different claims

Keep these separate in every report:

| Claim | Minimum evidence |
| --- | --- |
| "I understand this repository" | Entry points, build system, module map, test command, baseline result |
| "I changed this repository" | Patch against a pinned commit, changed files, build and tests on the patched tree |
| "The change is correct" | Failing-before or measured-before evidence, regression test, full relevant suite |
| "The application works" | The actual binary/server/UI ran, with a request, process or widget observation |
| "The app is packaged" | An installable artifact was built, installed into a prefix, upgraded and removed |

A green read of the code is not a change. A compiled library is not a running
application. A static Android project is not an APK.

## Entering a pinned repository

1. Record the remote URL, the full commit SHA and the tag or version. A branch
   name is not a pin.
2. Keep a pristine checkout. Never edit it. Make the change in a work copy and
   export a unified diff against the pin.
3. Run the project's own build and test commands before changing anything. Save
   the command, exit status, test count and environment. If the upstream suite
   already fails, record that exact failure and whether it is unchanged.
4. Map the change surface: modules, entry points, data model, error style,
   formatting and test layout. Follow them rather than importing a preferred
   architecture.
5. Determine whether the change needs a migration, feature flag, compatibility
   path or deprecation window.
6. Write acceptance criteria that another process can evaluate without reading
   the implementation.

## Choosing a substantial task

One task per repository, and eight task shapes in a suite, prevents a suite from
being eight copies of "add a getter":

- **Feature** — new user-visible behaviour through the real parser, compiler or
  API, with documentation and tests.
- **Bug fix** — reproduce a wrong result first; the fix must make the
  reproduction pass and keep the suite green.
- **Backward-compatible API change** — additive public surface with defaults and
  an unchanged existing signature.
- **Persistence change** — schema, migration, integrity and reopening the data.
- **Concurrency correction** — force the interleaving, then prove the corrected
  invariant under repetition and a race detector.
- **Performance improvement** — fixed workload, repeated baseline, profile,
  patch, repeated after-measurement, byte/result parity and a regression test.
- **Test-architecture improvement** — add the missing oracle, differential,
  property, sanitizer or coverage target and wire it into the project's runner.
- **Cross-module refactor** — move responsibility without changing behaviour;
  the existing suite and public surface are the parity gate.

A task that only edits documentation, formatting or a version string is not one
of these. Neither is an unchanged upstream build.

## Baselines that can fail

A baseline is not a narrative. It is a command and an observed result.

```text
bug:          command -> wrong value / exception, exit non-zero
concurrency:  stress command -> lost update, duplicate, panic, count mismatch
performance:  workload + N runs -> median and environment
refactor:     suite -> exact test count before; public API/consumer compile
test arch:    existing runner -> count before; new oracle would fail a mutant
```

If the baseline cannot fail, the "fix" cannot be distinguished from a no-op.
When an upstream suite already has an unrelated failure, keep it visible: a
filtered comparison is acceptable only when the filter and the pre-existing
failure are stated.

## The implementation and review loop

1. Apply the smallest coherent change. Keep unrelated refactors out.
2. Add tests in the project's own style at the lowest layer that can catch the
   regression, then one integration path.
3. Build and run the entire relevant suite; do not weaken assertions to pass.
4. Re-run the baseline reproduction and show it now succeeds.
5. Inspect the diff for accidental scope: generated files, lockfile churn,
   debug prints, ignored errors, disabled tests.
6. Export the patch and its SHA-256; record changed files.
7. Apply the patch to a second fresh export and repeat the verification. This
   catches patches that depend on an unrecorded work-copy edit.

## Complete applications

A complete application is more than a CRUD handler or a UI mock. Choose the
smallest coherent product and carry every discipline through it.

### Desktop

Real toolkit widgets, persistent storage, configuration, validation, lifecycle,
error states, automated logic tests and a real-widget test if the toolkit
supports one. Package an artifact, install it into a staging prefix, upgrade it
without losing data, roll it back, and remove it. A headless compositor test is
evidence of widget behaviour, not of human usability.

### Full-stack web

Frontend, backend, database and migrations, server-side validation, sessions or
another access-control mechanism, CSRF and origin policy, error envelopes,
request logging, health, graceful shutdown and a production build. Test with
real HTTP against a real server and database; state clearly that a browser UI
was not driven if it was not.

### Backend service

Multiple endpoints, durable storage, background processing with leases or
acknowledgements, retries and dead letters, idempotency, configuration
precedence, structured logs, health/readiness, metrics, timeouts and graceful
shutdown. Integration tests use a real database file and real sockets. Ship a
reproducible artifact with a service unit and install/uninstall path.

### Mobile

A reproducible Gradle project with pinned SDK/plugin versions, manifest,
resources, UI and persistence, plus real unit tests where possible. Without an
SDK, emulator or device, compile and test the pure-JVM domain layer and run a
static gate; do not call that an APK, a render or a device run.

## Performance work

Every optimisation needs a workload, a baseline, repeated samples, a profile or
query plan, an after-measurement and a parity check. Report medians and the
environment. Do not turn a single timing into a percentage. Do not claim an RSS
win when RSS did not move. Separate optimisation from characterisation:
startup, latency and build timings can be measured without pretending they were
improved.

## Debugging scenarios

For each defect, preserve the failing baseline, the evidence, the root cause,
the correction, the regression and the final verification. Six useful classes:

1. cross-module data flow;
2. persistence/state lifetime;
3. concurrency interleaving;
4. network/origin/protocol boundary;
5. UI state and selection;
6. build/dependency reproducibility.

A scenario that reverts a known fix to recreate a defect is a regression replay;
label it as such. A scenario that forces a real upstream defect is stronger.

## Evidence and limitations

Record the host, kernel, tool versions, pin, command, exit status, test count and
artifact hashes. Keep pristine and work trees separate. Persist raw logs; do not
transcribe a number that no command produced. Name the checks that could not run
and why. Mobile without a device, a browser UI without a browser, a distributed
claim without a second machine and a clean-context claim without a separate
agent are limitations, not passes.

## Review checklist

- [ ] Full commit pin and clean pristine tree recorded
- [ ] Baseline command and result preserved before the change
- [ ] Patch applies to a second fresh export
- [ ] Changed files match the patch headers
- [ ] Project build and relevant suites pass on the patched tree
- [ ] Regression test fails on the old behaviour and passes on the new
- [ ] Public API/migration/rollback considered where applicable
- [ ] Application runtime observed, not inferred from compilation
- [ ] Packaging installed, upgraded and removed if claimed
- [ ] Tool versions, host and workload recorded
- [ ] Limitations name every unexecuted surface

## Workflow

Use this loop for a repository task that will be claimed as evidence:

1. **Pin.** Resolve the remote and the full commit. Record the tag or version,
   the clone command and the toolchain. Do not use a moving branch.
2. **Verify the tree.** `git status --porcelain` must be empty. Keep this tree
   read-only. Make the change in a separate work copy.
3. **Baseline.** Run the project's build and test command before touching code.
   Save stdout, stderr, exit status and counts. If a test already fails, capture
   the exact failure and decide whether the relevant comparison must be filtered.
4. **Map.** Read the entry points, build files, module boundaries, data model,
   error style and test layout. Write down the files the change should touch.
5. **Design.** Name the smallest coherent change, the compatibility path and the
   verification that can fail. Reject alternatives that only look cleaner.
6. **Implement.** Add the feature or fix in the project's own style. Keep the
   diff attributable to the request.
7. **Test.** Add a unit test at the lowest layer, then the integration path that
   crosses the real boundary. Do not weaken existing assertions.
8. **Export.** Create the patch against the pin. Record changed files and hashes.
9. **Re-apply.** Export the pin to a new temporary tree, apply the patch there,
   build and run the tests again. This is the evidence a checker should trust.
10. **Report.** State commands, versions, counts, failures and limitations.

For an application, add the outer loop: build the production artifact, start
it, exercise a real request or widget path, stop it gracefully, package it,
install it into a staging prefix, upgrade it, roll it back and remove it.

## Worked task shapes

### Feature

```text
baseline:  command that reports the missing function/option
change:    lexer/parser + runtime + docs + tests
verify:    targeted semantic tests + full suite + independent probe
```

A feature is not complete when it parses. It is complete when the documented
semantics are observable through the public interface and at least one negative
or edge case is tested.

### Difficult bug fix

```text
reproduce: a small input that gives the wrong value or exception
root cause: the exact branch, ownership or normalization mistake
fix:       the smallest correction at the right layer
regress:   the reproduction as a permanent test
verify:    affected suite + full suite + independent probe
```

If the reproduction passes before the fix, either the bug is elsewhere or the
"fix" is unnecessary. Both are useful findings; neither is a completed bug fix.

### Backward-compatible API change

Add rather than replace. Keep existing signatures and defaults. Test old call
sites unchanged, new call sites explicitly, invalid combinations, and the
documentation example. An API change that requires every consumer to edit is a
breaking change, not an additive one.

### Persistence change

Write the migration first, then the feature. Test an existing populated database,
the new schema, reopening the file, a failed migration, and a backup/restore or
rollback path where the project supports one. A fresh empty database is not a
migration test.

### Concurrency correction

Force the interleaving with a barrier, stress loop or repeated process start.
Record the failure count. Correct the ownership or synchronization primitive.
Re-run under the race detector where the language has one and repeat enough
iterations that a lucky pass is not mistaken for a fix. A sleep is not a fix.

### Performance improvement

Define the workload and machine. Run the baseline at least five times and record
the distribution. Profile or inspect the query plan. Change one hot path. Run
the same workload at least five times, compare medians, and verify byte or value
parity. Report a negative result if the change does not help.

### Test-architecture improvement

Identify the missing oracle: property, differential, fuzz, sanitizer, mutation or
coverage. Wire it into the project's real runner so CI would run it. Prove the
oracle can fail by injecting or reverting a defect. A test file nobody invokes is
not a test-architecture improvement.

### Cross-module refactor

Move responsibility, not behaviour. Keep the public surface stable. Run the
existing suite unchanged, compile the examples/benches, and inspect the diff for
scope creep. A refactor that changes output must carry a separate behavioural
justification and tests.

## Failure cases

| Failure | What it looks like | Correct response |
| --- | --- | --- |
| Moving pin | Branch or `latest` instead of a commit | Resolve and record a full SHA |
| Dirty pristine tree | Uncommitted edits in the "upstream" copy | Export the pin again; never edit it |
| Work-copy-only patch | Verification depends on an unrecorded edit | Re-apply to a second export |
| Hidden pre-existing failure | Full suite is red before the change | Record it; compare a stated subset |
| Weakened assertion | Test edited to accept the new wrong output | Restore the assertion, fix the cause |
| Unrelated scope | Reformatting, dependency bumps, renames | Remove them or justify separately |
| Single timing | One run called a speedup | Repeat, report median and environment |
| Mock-only integration | Database/network replaced by stubs | Use the real local service where practical |
| Static-app overclaim | Source project called an APK | Say no SDK, no APK, name what ran |
| Browserless UI claim | HTTP 200 called a rendered UI | Say HTTP-tested, browser unverified |
| Fake independence | Same-context subagent called clean | Record `clean_context_executed=no` |
| Stale evidence | Report quotes an older run | Regenerate matrix and reports after reruns |

## Validation

A reviewer should be able to run these checks without reading the narrative:

```bash
# repository records: pin, patch, baseline and acceptance
python3 evaluations/phase-13/verify/verify_repositories.py

# one task from a fresh export
bash evaluations/phase-13/repositories/<task>/verify.sh

# the intended application runtime
bash evaluations/phase-13/applications/<app>/run-tests.sh

# the generated evidence and fail-closed gate
node scripts/build-phase13.mjs
node scripts/check-phase13.mjs
```

Passing the gate means the recorded evidence is internally consistent and the
listed steps ran. It does not mean every unexecuted surface was tested. Read the
limitations next to each claim.

## Review questions

- Is the commit a full SHA, and is the pristine tree clean?
- Did the baseline fail or measure before the change?
- Does the patch apply to a second export, and do the changed files match?
- Did the project's own build and suite run after the change?
- Is there a regression test that would fail on the old behaviour?
- Was the application's real runtime observed, or only compiled?
- If packaged, was it installed, upgraded and removed?
- Are the unexecuted platforms and integrations named explicitly?
- Does the performance number include repeats, workload and environment?
- Is independence local-process only, or genuinely external?

## Operational handover

A repository patch is not a release. Record the compatibility impact, migration
order, feature flag, rollback path and owner. For a service, include the
configuration keys, health endpoints, shutdown behaviour, metrics and artifact
hash. For a desktop app, include the package version, install prefix and data
location. For a mobile project, state whether signing, store metadata and device
testing were performed. A handover that hides these is incomplete even if the
tests are green.

## Anti-patterns

- Treating an unchanged upstream build as an implementation.
- Counting a greenfield exercise as an existing-repository change.
- Calling a fixture validation an independent agent solve.
- Reporting a documentation count as capability evidence.
- Measuring a single run and calling it an improvement.
- Replacing a real database with an in-memory mock and calling it integration.
- Packaging a binary without installing it and calling it delivered.
- Claiming a mobile app without an APK or device.
- Hiding a pre-existing failure to make a suite look green.
- Rewriting the historical evidence so a later phase appears cleaner.

## Sources

- https://github.com/benhoyt/inih
- https://github.com/benhoyt/goawk
- https://github.com/gammazero/workerpool
- https://github.com/pallets/click
- https://github.com/simonw/sqlite-utils
- https://github.com/expressjs/express
- https://github.com/jhy/jsoup
- https://github.com/serilog/serilog
- https://github.com/mgeisler/textwrap
- https://docs.gtk.org/gtk4/
- https://nodejs.org/api/sqlite.html
- https://www.sqlite.org/optoverview.html
