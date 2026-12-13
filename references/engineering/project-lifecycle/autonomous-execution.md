---
title: "Long-running autonomous project execution"
topic: "engineering/project-lifecycle/autonomous-execution"
scope: "Durable project state, dependency-aware task execution, evidence-gated completion, checkpoints, process termination, recovery, interrupted writes and replanning"
status: verified
last_verified: 2026-12-07
confidence: high
sources: []
related:
  - references/engineering/project-lifecycle/index.md
  - references/engineering/project-lifecycle/project-planning.md
  - references/engineering/project-lifecycle/ai-project-execution.md
  - labs/long-running-project-execution/README.md
  - evaluations/phase-16/tasks.json
---

# Long-running autonomous project execution

A long-running project outlives the process that started it. The hard problem
is not running a task; it is knowing, after a crash, which work is genuinely
finished, which work was in flight, and what must happen next without repeating
a side effect or accepting an unverified claim. Phase 16 implements that engine
in `evaluations/phase-16/workbench/execution.py`.

## State model

The engine uses one SQLite database per project plus a JSON checkpoint file.

| Table | Purpose |
| --- | --- |
| `projects` | identity, objective, constraints, phase, timestamps |
| `tasks` | title, status, attempts, interrupted count, evidence path, last error |
| `dependencies` | task → dependency edges |
| `decisions` | append-only decision and rationale |
| `evidence` | command, exit code, verification, path, digest, environment |
| `runs` | one row per task attempt with the owning pid and heartbeat |
| `events` | append-only project events |

Task status is one of `pending`, `running`, `complete` or `failed`. Nothing else
can set `complete`: only a child process that exits zero **and** passes the
verification predicate, committed in the same transaction as its evidence row.
`T16-018` checks the evidence fields, `T16-019` recomputes the evidence digest,
and `T16-020` proves that a non-zero exit or a failed predicate stays failed.

## Dependency-aware selection

`next_task` returns the first pending task whose dependencies are all complete.
An explicit `execute_task` call checks the same condition and raises
`DEPENDENCY_NOT_MET` otherwise (`T16-017`). The order is deterministic: database
insertion order, which follows the plan. Parallelism is a scheduling decision
made by the operator or a future worker pool, not silently invented by the
engine.

## Decisions and evidence

A task completion is an assertion backed by a record. The evidence document
contains:

- the exact command and working directory;
- environment (Python version, platform, pid, extra variables);
- exit code, duration, timeout flag;
- stdout and stderr with SHA-256 digests;
- the verification note and boolean result;
- timestamps.

The database stores the same core fields plus the evidence file digest. A
report can therefore be checked without trusting the report: recompute the
file hash and compare it with the row. The project engine does not accept a
free-text `done` from a model (`T16-070`).

## Checkpoints

A checkpoint is a self-contained JSON document written through a temporary file
and renamed into place. It records:

```json
{
  "project": "field-inventory",
  "objective": "deliver the increment",
  "phase": "implementation",
  "task": "T-impl-F2",
  "completed": ["T-design", "T-impl-F1"],
  "remaining": ["T-test-F1", "T-impl-F2"],
  "dependencies": {"T-impl-F2": ["T-design"]},
  "decisions": [{"decision": "use server sequence numbers", "rationale": "clock skew"}],
  "files_changed": ["/.../artifacts/T-design.txt"],
  "tests_executed": ["T-design#1"],
  "evidence": [{"task": "T-design", "digest": "...", "verified": true}],
  "known_failures": [],
  "outstanding_risks": [],
  "next_action": "execute T-impl-F2",
  "timestamp": "2026-12-07T00:00:00Z",
  "state_hash": "..."
}
```

`state_hash` is SHA-256 over the canonical JSON of every other field. The
previous file is retained as `checkpoint.prev.json`. Loading recomputes the hash
and refuses a mismatch (`CHECKPOINT_TAMPERED`), invalid JSON
(`CHECKPOINT_CORRUPT`), or a missing hash (`CHECKPOINT_UNSIGNED`). `T16-022`,
`T16-023` and `T16-024` exercise those paths. This is integrity, not
authentication: anyone who can rewrite the file and the hash can forge a
checkpoint. Use an HMAC with a key the process cannot read, or a signed
checkpoint, when the threat includes the operator.

## Real process termination

The recovery test does not call a resume function in the same process. It
starts a worker as a child process, waits until two tasks have completed, sends
`SIGKILL`, and observes the exit status. A second, fresh process then loads the
checkpoint, reconciles the state and continues. `T16-026` and `T16-027` check
that:

- the worker really died (`returncode < 0`);
- only the tasks that completed before the kill are complete;
- every task ends with exactly one evidence record;
- the final state has no pending tasks;
- the checkpoint verifies against its own hash.

A separate test kills a worker while a task is running and proves that the
interrupted task returns to `pending` rather than being counted as done. Stale
`running` rows whose pid is gone are marked `interrupted`, the task's
`interrupted` counter increments, and the task is eligible for a fresh attempt
(`T16-025`).

Do not infer liveness from a database row. A live pid is necessary but not
sufficient: the process may be wedged. Production systems add a heartbeat
deadline and an external supervisor. The workbench records heartbeats but uses
pid existence for the local test.

## Interrupted writes and corruption

`atomic_write` writes a sibling temporary file, fsyncs it, and renames it over
the target. A crash before the rename leaves the previous file intact; a crash
after it leaves a complete new file. A reader can still encounter a truncated
file if something else wrote it, so the loader treats invalid JSON as
corruption and the operator falls back to `checkpoint.prev.json`. `T16-024`
removes the current file's tail and proves the previous checkpoint is intact.

The same discipline applies to evidence: each evidence file is written
atomically and its digest is recorded only after the write completes. If the
process dies between the file write and the database commit, recovery sees a
`running` task, not a completed one; the orphan evidence file is harmless and a
later attempt writes a new one.

## Recovery procedure

On a fresh start:

1. Open the database and load the checkpoint.
2. Verify the checkpoint hash and that its project matches.
3. Find `runs` rows still marked `running`; for each, check the pid.
4. For dead pids, mark the run `interrupted`, return the task to `pending`,
   increment the interrupted counter, and append an event.
5. Recompute the next action from the task graph.
6. Execute only work that is not complete; never repeat completed tasks.
7. Write a new checkpoint after every transition.

`recover()` implements steps 3–4 and is idempotent. `resume()` adds checkpoint
verification and continues. `T16-021` proves that calling execution twice for a
completed task returns `skipped` with a reason, rather than running it again.

## Replanning when requirements change

A change request produces a new plan. Completed tasks stay complete; new tasks
are scheduled; removed tasks stay in the history unless an operator explicitly
archives them. The plan diff records added and removed tasks and whether the
critical path changed. This is deliberately conservative: deleting verified
evidence because a requirement moved is worse than carrying a completed task
that is no longer on the critical path.

## Failure handling

A failed task keeps its error, attempt count and evidence. It does not block
unrelated tasks forever: the operator can retry, change the command, record a
decision to skip, or replan. Automatic infinite retries are forbidden: the
attempt counter and the run record make repeated failure visible. A task that
times out gets exit code 124 and a timeout flag, which is distinct from a
command that returned 124 itself.

## Operational limits

- Single host, single writer, SQLite; no distributed lock or queue (`D16-024`).
- No multi-writer conflict test (`D16-025`).
- Checkpoint integrity is a hash, not a signature.
- Evidence captures the command and result, not the full filesystem diff.
- No wall-clock budgeting or cost budget; the caller sets timeouts.
- Recovery is tested with SIGKILL, not with power loss or filesystem failure.
