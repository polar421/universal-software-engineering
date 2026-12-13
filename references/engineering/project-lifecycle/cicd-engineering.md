---
title: "Local CI/CD engineering"
topic: "engineering/project-lifecycle/cicd-engineering"
scope: "Pipeline stages, real local runners, build and test automation, static and security checks, caching, parallel jobs, retries, approval gates, failure reporting and reproducibility"
status: verified
last_verified: 2026-12-07
confidence: high
sources: []
related:
  - references/engineering/project-lifecycle/index.md
  - references/engineering/project-lifecycle/release-engineering.md
  - references/engineering/project-lifecycle/deployment-and-operations.md
  - labs/local-cicd-engineering/README.md
  - evaluations/phase-16/tasks.json
---

# Local CI/CD engineering

Continuous integration is a feedback loop: change, build, test, inspect, and
either accept or reject. Continuous delivery adds a deployable artifact and a
controlled path to an environment. The workbench implements both with real
local processes and records exactly what ran. It never calls itself a hosted CI
service.

## The runner is part of the claim

Phase 16 uses `evaluations/phase-16/workbench/cicd.py` as its runner. It starts
child processes with `subprocess.run`, captures stdout/stderr and exit status,
applies timeouts, retries, a content-addressed cache and a stage graph. Every
record names the runner as `local workbench.cicd runner (no hosted CI)`
(`T16-029`, `T16-037`).

This matters because "CI passed" is meaningless without naming where it ran.
A local run proves the commands work on this host with these tools. It does not
prove a hosted runner has the same image, secret store, network or permissions.
GitHub Actions, GitLab CI and Buildkite are documented integrations, not
executed ones (`D16-005`).

## Stages and jobs

A pipeline is a list of stages; a stage contains jobs. Jobs in a parallel stage
run concurrently with a thread pool; jobs in a serial stage run in order and
stop at the first failure. The C pipeline has three stages and nine jobs:

| Stage | Jobs | What it proves |
| --- | --- | --- |
| build (parallel) | compile library, app, tests | sources compile with warnings as errors |
| link | link app, link tests | objects resolve and produce executables |
| verify | unit tests, smoke run, static analysis, security scan | behaviour and safety |

A second pipeline, `staging-promote`, packages a Python service, starts it for
a smoke probe, waits at an approval gate, then records promotion. It is a
different workflow: artifact preparation and human approval rather than a
compile matrix (`T-037`).

## Build automation

The C build uses explicit flags:

```bash
gcc -std=c11 -Wall -Wextra -Werror -O2 \
  -fstack-protector-strong -D_FORTIFY_SOURCE=2 \
  -Wl,-z,relro -Wl,-z,now \
  src/calc.c src/main.c -o build/app
```

Those flags are evidence, not decoration. `-Werror` turns a warning into a
failure; `-fstack-protector-strong` and `-D_FORTIFY_SOURCE=2` add hardening;
`relro` and `now` request full RELRO and immediate binding. The security scan
also rejects banned functions (`strcpy`, `strcat`, `gets`, `sprintf`, `system`)
in the fixture source and checks that the ELF stack is not executable.

Builds should be reproducible. The workbench builds the same source twice in
fresh directories and compares the application hash (`T16-036`). The C fixture
is deterministic because it uses fixed flags and no timestamps. A real project
must pin the compiler version, libc, environment and paths; otherwise
reproducibility is an accident.

## Test automation

Tests are programs with exit codes, not prose. The unit test binary compiles
against the same library as the application, runs, and asserts:

```c
assert(add(2, 3) == 5);
assert(add(-2, 3) == 1);
assert(add(0, 0) == 0);
```

A smoke run then executes the application binary and checks it exits zero
(`T16-029`). The workbench does not parse test names from stdout; it trusts the
process status and keeps the output. A test framework that reports failures but
exits zero is a broken gate, not a passing suite.

## Static analysis and security checks

Static analysis is a separate job:

```bash
clang --analyze -std=c11 -Isrc src/calc.c -o /dev/null
```

The security scan is a shell predicate over the source and the produced ELF. It
is intentionally simple and inspectable. In a real pipeline, replace it with a
pinned scanner and a policy file, and keep the raw report as an artifact.

A security job that always passes is worse than no job. The workbench proves
the scan can fail: the deliberately broken source in `pipeline_failure` fails
its unit tests, and the scan exists as an executable predicate whose failure is
recorded (`T16-030`, `T16-035`).

## Artifacts and hashes

An artifact is a file the pipeline produces and later stages consume. The
workbench hashes `build/app`, `build/test_calc` and a checksum file, and stores
the hashes in the pipeline record (`T16-031`). Downstream release tooling should
consume the hash, not the filename.

Artifacts must be written outside the source tree or ignored by version
control. The lab workspace is temporary; a real project needs retention,
access control and a retention policy for sensitive build outputs.

## Caching

The cache is content-addressed: the key is SHA-256 of the command plus the
hashes of declared input files. On a hit, the step is skipped and its recorded
result is reused. The second C run records seven cache hits (`T16-032`).

Cache rules:

- include the command, tool version and inputs in the key;
- never cache a step with side effects on shared state;
- never cache security scan results without a policy version;
- make the cache disposable; correctness cannot depend on it.

## Parallelism and retries

Parallel jobs reduce wall-clock time but complicate logs and resource limits.
The workbench runs build jobs concurrently and records each result separately
(`T16-033`). A real runner needs per-job resource limits and deterministic log
ordering.

Retries are for transient failures, not for flaky assertions. The flaky
pipeline fails twice and succeeds on the third attempt, with `attempts: 3`
recorded (`T16-034`). A retry policy without a bound hides systemic failure; a
retry policy that reruns tests after a real assertion failure teaches the team
to ignore red builds.

## Approval gates

An approval gate is a stage that does nothing until a named approver grants it.
The workbench records `required`, `granted` and `approver`; an ungranted gate
fails the pipeline at that stage (`T16-037`). Approval is a record, not
authentication. In a real system, bind it to an identity provider and an
immutable audit log.

## Failure reporting

A useful failure report contains the pipeline, stage, job, exit code and the
captured stderr. The workbench returns exactly that and marks whether it is
actionable (`T16-035`). Reports should link to the log, not paste megabytes of
output into a chat.

## Two pipelines, one honest label

The phase requires two distinct pipelines and at least one real local runner.
It has:

1. a compile/test/analyse C pipeline that produces artifacts and a
   reproducibility check;
2. a package/smoke/approve/promote pipeline that models deployment preparation.

Both ran locally. No hosted CI ran. The capability matrix marks hosted CI as
`unavailable`, with the reason and the documented integration path.

## Limitations

- Local runner only; no hosted image, secret store, network policy or runner
  fleet (`D16-005`).
- The C fixture is small; build times are not representative.
- Static analysis and the security scan are demonstrative predicates.
- Cache and retries are single-host; no distributed cache.
- Approval is a local record, not federated identity.
- No artifact repository, retention policy or access control.
