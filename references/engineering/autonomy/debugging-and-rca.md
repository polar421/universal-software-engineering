---
title: "Debugging and root-cause analysis: from symptom to verified correction"
topic: "engineering/autonomy/debugging-and-rca"
scope: "How to reproduce a defect, collect evidence, isolate a cause, distinguish it from the symptom, fix it and prove the fix with a regression test"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://docs.python.org/3/library/threading.html
  - https://man7.org/linux/man-pages/man1/gdb.1.html
  - https://www.kernel.org/doc/html/latest/trace/ftrace.html
  - https://sre.google/sre-book/postmortem-culture/
related:
  - references/engineering/autonomy/index.md
  - references/engineering/autonomy/testing-engineering.md
  - references/engineering/debugging/debugging.md
  - references/engineering/testing/testing.md
  - references/platforms/linux/production-reliability-recovery.md
---

# Debugging and root-cause analysis

Debugging is the disciplined reduction of uncertainty. The symptom is what the
user sees; the cause is the mechanism that produces it. A fix that removes the
symptom without naming the mechanism is a guess with better marketing.

`labs/autonomous-root-cause` demonstrates the full loop on a deliberate
duplicate-claim race. Under a forced interleaving, two workers read the same
queue cursor, both claim the same task, and the cursor advances once. The run
returned six claims for three tasks, duplicated all three, and left the cursor at
three. The fix wraps the read-and-increment in a mutex and adds an idempotency
guard. Four regression tests pass on the fixed queue.

## The eight-part debugging record

Every debugging exercise should record:

1. **Original failure** — the observed wrong behaviour, with input and frequency.
2. **Reproduction procedure** — exact commands, environment, seed or timing.
3. **Relevant evidence** — logs, traces, stack traces, queries, counters.
4. **Root cause** — the mechanism, stated so it predicts the failure.
5. **Proposed correction** — the change that addresses the mechanism.
6. **Actual correction** — what was changed, including deviations.
7. **Regression test** — a test that fails before and passes after.
8. **Verification result** — command, output, environment.

The lab writes these to `artifacts/debug-record.json`. A report missing any field
is incomplete, even if the fix works.

## Reproduce before theorising

A reproduction is a controlled experiment:

- smallest input that shows the defect;
- same environment class as the report (version, OS, configuration);
- deterministic where possible (seed, clock, scheduling);
- observed once with evidence, then repeated to check stability;
- preserved as a script or test, not a shell history entry.

For concurrency defects, determinism needs a seam. The buggy queue exposes an
`after_read` hook so the test can place a barrier between read and write. That is
a test seam, not production behaviour. It lets the failure occur every run
instead of one in a thousand.

```python
barrier = threading.Barrier(2)
def after_read():
    barrier.wait(timeout=2)
queue.after_read = after_read
```

A reproduction that only fails on a loaded machine is still valuable, but label
it as probabilistic and record the observed rate.

## Read the evidence in order

| Layer | What it tells you | What it hides |
| --- | --- | --- |
| User report | Impact and conditions | Mechanism |
| Application log | Local decision points | Cross-process ordering |
| Structured error | Type, code, context | Earlier corruption |
| Stack trace | Call path at failure | Async or deferred causes |
| Trace | Cross-service timing and parent/child | Internal state |
| Metrics | Rate, saturation, latency | Individual request detail |
| Database/query log | Data and lock behaviour | Application intent |
| System trace (strace/perf/ftrace) | Syscalls, scheduling, IO | Business meaning |

Start at the closest layer to the failure and move outward only when the evidence
stops explaining it. Reading every dashboard first produces correlation stories.

## Symptoms versus causes

Ask: "If I change this, does the failure disappear for the right reason?"

- Symptom: duplicate tasks returned.
- Proximate cause: two threads read the same cursor.
- Root cause: the read-modify-write is not atomic.
- Contributing factor: the queue has no idempotency guard.
- Fix: mutex around the cursor plus a claimed-index set.
- Regression test: forced interleaving and a 200-task, 8-worker drain.

A retry loop, a longer sleep or a broader lock may hide the symptom while leaving
the invariant broken. State the invariant explicitly: "each task is claimed at
most once and every task is claimed exactly once."

## Concurrency debugging

- Identify shared mutable state and every access path.
- Ask whether read-modify-write is atomic at the language and storage level.
- Check lock ordering for deadlock, and lock scope for serialisation.
- Distinguish a data race from a race condition: unsynchronised access versus
  timing-dependent wrong behaviour.
- Use a deterministic barrier or scheduler hook to force the interleaving.
- Test under repetition and with more workers than cores.
- In Python, the GIL prevents some bytecode interleavings but not all logical
  races; do not use it as a correctness argument.
- In multi-process systems, a thread lock is not enough; use a database
  constraint, atomic file operation or distributed lock with a fencing token.

## Memory and resource problems

- Measure before changing: RSS, heap, file descriptors, connections, threads.
- Look for monotonic growth under a steady workload, not a single high sample.
- Check ownership: who closes the file, socket, transaction or cursor?
- Use context managers or `defer`/RAII rather than manual cleanup on every path.
- For leaks, capture a baseline, run a bounded loop, force GC where applicable,
  and compare retained objects or native allocations.
- For exhaustion, reproduce at a small limit and verify recovery, not only the
  error.

## Build and dependency failures

1. Read the first error, not the last.
2. Reproduce with the project's documented command and clean environment.
3. Check tool and runtime versions, lockfile, features and target triple.
4. Isolate whether the failure is configuration, compilation, linkage or test.
5. Try the smallest target that fails; do not rebuild the world.
6. If a dependency changed, compare the lockfile and the resolved graph.
7. Record the fix and add a check that would catch the same drift.

Never "fix" a build by deleting the lockfile without understanding which version
was intended.

## API and database failures

- Capture the request, response status, headers and body.
- Check serialisation at both ends; a 200 with the wrong shape is still a bug.
- For SQL, log the statement and bound parameters, not an interpolated string.
- Check transaction isolation, lock waits, constraint violations and connection
  pool exhaustion.
- Reproduce with the same engine version; SQLite is not PostgreSQL.
- For migrations, test old data and a rollback or forward-fix path.

## UI and rendering failures

- Distinguish data, state, layout and paint failures.
- Capture console errors, network responses, DOM state and a screenshot.
- Check the smallest viewport and the default font/scale.
- For rendering, verify the frame reached the compositor, not only that a draw
  call was issued.
- A screenshot is evidence of appearance, not of interaction; say which you
  checked.

## Regression analysis and bisecting

When a previously working behaviour breaks:

1. Find the last known good and first known bad revision.
2. Confirm the behaviour at both ends with the same command.
3. Bisect with a scripted check, not manual guessing.
4. Inspect the offending commit and its surrounding assumptions.
5. Add a regression test at the level where the break occurred.

```fish
git bisect start
git bisect bad HEAD
git bisect good <known-good>
git bisect run python3 -m unittest tests.test_regression
git bisect reset
```

A bisect result is a commit, not a cause. Read the diff and explain the mechanism.

## Verifying the fix

A fix is verified when:

- the reproduction now fails to reproduce for the stated reason;
- the regression test failed before the fix and passes after;
- the surrounding suite passes;
- the fix does not merely serialise everything or disable the feature;
- the evidence record includes the command and the environment;
- residual risk is named (for example, multi-process untested).

Run the buggy reproduction first, then the fixed tests:

```fish
cd labs/autonomous-root-cause
python3 scripts/reproduce.py
make test
make verify
```

The reproduction should print duplicates and exit zero because the defect was
observed. The verifier fails if the race does not trigger, because a silent
reproduction is a broken harness.

## Failure modes

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| Cannot reproduce | Missing environment or timing | Capture version/config; add deterministic seam |
| Fix works but no one knows why | No mechanism stated | Write the causal chain and predict the test |
| Test passes before fix | Test does not exercise the defect | Run it against the old code and watch it fail |
| Race disappears under debugger | Timing changed by observation | Use barriers or stress loops, not print debugging |
| Deadlock after fix | Lock scope or ordering wrong | Narrow the lock; define ordering; add timeout test |
| Memory "leak" is cache | Unbounded cache, not a leak | Bound the cache and measure again |
| Regression test asserts internals | Coupled to implementation | Assert the observable invariant |

## Validation

The Phase 11 record is complete when `artifacts/debug-record.json` has all eight
fields, the buggy reproduction exits zero with observed duplicates, the fixed
suite passes, and the limitations state that only in-process threads were tested.
It does not claim multi-process or GIL-free behaviour.

## Sources and related pages

- Python threading: <https://docs.python.org/3/library/threading.html>
- GDB manual: <https://man7.org/linux/man-pages/man1/gdb.1.html>
- ftrace: <https://www.kernel.org/doc/html/latest/trace/ftrace.html>
- Google SRE postmortem culture: <https://sre.google/sre-book/postmortem-culture/>
- General debugging: [../quality/debugging.md](../debugging/debugging.md)
- Testing: [testing-engineering.md](testing-engineering.md)
- Recovery: [../linux-production/reliability-recovery.md](../../platforms/linux/production-reliability-recovery.md)
