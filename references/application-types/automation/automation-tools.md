---
title: "Automation tools: schedules, workflows and recovery"
topic: "application-types/automation/automation-tools"
scope: "How to design scheduled and event-driven automation with explicit run state, idempotency, secrets, observability and recoverable failure"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html
  - https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html
  - https://docs.ansible.com/ansible/latest/playbook_guide/playbooks_intro.html
  - https://docs.github.com/en/actions/using-workflows/about-workflows
  - https://man7.org/linux/man-pages/man5/crontab.5.html
  - https://kubernetes.io/docs/concepts/workloads/controllers/cron-jobs/
related:
  - references/languages/families/scripting.md
  - references/engineering/operations/reliability-engineering.md
  - references/engineering/deployment/ci-cd-and-release.md
---

# Automation tools

Automation is software that acts without a person watching. That changes the design: every run needs an identity, a durable record, a timeout, a retry policy and a way to tell whether the side effect happened. A script that works when run by hand is not yet an automation tool.

This page covers schedulers, workflow engines and operational automation: backups, reports, synchronization, remediation, provisioning and data movement. It does not repeat shell syntax or CI pipeline syntax; those belong to the scripting and CI/CD pages.

## When to use this page

- You are building a scheduler, a job runner, a workflow engine or an internal operations tool.
- You need to move a cron job or shell script into something observable and recoverable.
- A job has external side effects: payments, email, file moves, deployments or database writes.
- You need to decide between a host timer, a cluster job, a workflow engine and a CI schedule.
- Do not use this page for general CI pipeline design; read `references/engineering/deployment/ci-cd-and-release.md`.

## The model

Separate the **control plane** from the **data plane**:

| Layer | Question | Typical components |
| --- | --- | --- |
| Trigger | When or why does a run start? | Timer, webhook, queue, manual action |
| Admission | May this run start now? | Concurrency limit, lock, quota, maintenance window |
| Run record | What happened, and can it be replayed? | Durable ID, inputs, state, timestamps, owner |
| Steps | What work is performed? | Commands, API calls, queries, file operations |
| Checkpoint | What is safe to skip on retry? | Cursor, version, idempotency key, committed offset |
| Verification | Did the intended effect occur? | Read-back, counts, checksum, health signal |
| Recovery | How is a failed run completed or abandoned? | Retry, compensating action, dead letter, manual replay |

The central rule is **at-least-once delivery plus idempotent effects**. Most schedulers can start the same job twice: a timer fires while the previous run is still going, a queue redelivers, a worker dies after doing the work but before acknowledging it, or an operator presses Run again. Design for duplicate execution instead of assuming exactly-once.

A run is not successful because the process exited zero. Success means the observable postcondition holds. For a backup, that means a restore was tested. For a sync, it means the destination reached the expected version. For an email, it means the provider accepted the message with a durable identifier.

## Working knowledge

### Choose the trigger by failure model

| Option | Good fit | Important limit |
| --- | --- | --- |
| systemd timer | Host-local maintenance, boot-aware scheduling | Tied to one machine; needs persistent timers and logging |
| cron | Simple POSIX-style schedules on a traditional host | Sparse environment, weak observability, no native retry |
| Kubernetes CronJob | Cluster-native batch work | Missed schedules, concurrency policy and job cleanup need explicit settings |
| Queue worker | Event-driven or bursty work | Requires a broker, consumer lifecycle and dead-letter handling |
| Workflow engine | Multi-step work with waits, approvals and compensation | More infrastructure and a new programming model |
| CI schedule | Build, test and maintenance tasks near the repository | Not a general production scheduler; verify provider guarantees and permissions |

Do not use a CI schedule as the only clock for a business-critical process without checking what happens when the repository is inactive, the schedule is delayed, or the workflow is disabled. CI is optimized for build pipelines, not for durable run state.

### Write a job contract

Every job should have a record like this before implementation:

```yaml
id: nightly-invoice-export
owner: finance-platform
trigger: "timer 02:15 UTC"
timeout: 30m
concurrency: forbid
inputs:
  business_date: required
idempotency_key: "invoice-export:${business_date}"
retry:
  max_attempts: 3
  backoff: exponential-with-jitter
success: "export object exists and row count matches source"
```

The contract makes the hard questions visible: What is the business date when a run starts late? What happens on a daylight-saving change? Can two runs overlap? Is a partial export visible to consumers? Who is paged?

### systemd timer example

A host-local job should have a service and a timer. The service contains the work; the timer only schedules it.

```ini
# /etc/systemd/system/invoice-export.service
[Unit]
Description=Export invoices for the previous business day
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
User=invoice-export
Group=invoice-export
WorkingDirectory=/opt/invoice-export
ExecStart=/opt/invoice-export/bin/export --date yesterday
TimeoutStartSec=30min
Nice=10
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=/var/lib/invoice-export
```

```ini
# /etc/systemd/system/invoice-export.timer
[Unit]
Description=Run the invoice export every night

[Timer]
OnCalendar=*-*-* 02:15:00 UTC
Persistent=true
RandomizedDelaySec=120

[Install]
WantedBy=timers.target
```

`Persistent=true` lets systemd run a missed timer after boot. Verify the distribution's systemd version supports every directive used; do not copy a hardened unit into an older host without checking. `RandomizedDelaySec` reduces the thundering-herd effect when many hosts share a schedule.

### Idempotency and checkpoints

Choose one of these patterns and write it down:

- **Natural key upsert.** The destination has a unique business key, and a duplicate write produces the same final row.
- **Idempotency key.** The external API accepts a key and returns the original result for a replay.
- **Checkpoint.** The job records a cursor only after the corresponding output is durable; a retry resumes after the checkpoint.
- **Staged publish.** Write to a temporary location, verify, then atomically rename or publish a manifest.
- **Compensating action.** If a later step fails, explicitly undo or mark the earlier step rather than pretending the whole run was atomic.

Do not mix a checkpoint with an unverified side effect. Advancing a cursor before the output is committed loses work; advancing it after an unacknowledged external call can duplicate work. The right order depends on which failure is cheaper and which operation can be made idempotent.

### Secrets and permissions

- Run each job as a dedicated identity with only the permissions it needs.
- Inject secrets at run time from a secret manager or the platform's credential mechanism; do not bake them into the image, repository or unit file.
- Prefer short-lived workload identity over long-lived access keys.
- Do not print secrets in command lines, logs, error messages or generated reports. A process argument is visible to other local users on many systems.
- Restrict who can edit the job definition. Editing a schedule is equivalent to scheduling code execution.
- Sign or verify the artifacts a job runs when the supply chain crosses a trust boundary.

### Observability

A run should emit, at minimum: run ID, job ID, scheduled time, start time, end time, outcome, attempt number, input version, output counts and a link to logs. Record the scheduler's decision when a run is skipped due to a lock or maintenance window.

Useful signals:

- last successful completion time and age;
- runs started, succeeded, failed and skipped;
- duration percentiles, not only the average;
- queue lag or schedule drift;
- retry count and dead-letter depth;
- external side-effect counts compared with the expected input count.

Alert on **absence** as well as errors. A job that never starts produces no error log. A heartbeat or a maximum-age alert catches that case.

### Recovery

Retries are safe only for transient failures. Classify errors before retrying: authentication and validation failures usually need a human; timeouts may have succeeded; rate limits need backoff; a permanent 4xx should not be retried forever.

Use exponential backoff with jitter, a maximum attempt count and a dead-letter state that preserves the input and the failure reason. A manual replay must use the same idempotency key as the original run. If a run may have partially completed, the replay must reconcile the destination before writing again.

Compensating actions are not a substitute for transactions across services. They are business-level repairs, and they can fail too. Record their outcome.

## Testing and debugging

Test with a fake clock and a controlled scheduler. Do not wait for a real timer to test schedule logic.

- Unit-test the schedule calculation, including time zones, daylight-saving transitions, month ends and missed runs.
- Test duplicate delivery: run the same job twice with the same key and verify one effective side effect.
- Test crash points: after the external call but before the checkpoint, after the checkpoint but before publish, and during cleanup.
- Test timeout and cancellation; verify the job releases locks and records an outcome.
- Test permission denial and expired credentials.
- Test a poison input that always fails, and confirm it reaches a dead letter instead of blocking the queue.
- Run a restore or read-back check for backup and sync jobs.

For debugging, start from the run record, not the application log. Reconstruct the timeline: scheduled, admitted, started, each step, external request ID, checkpoint, publish, verification and cleanup. Compare the recorded input with the artifact that was actually processed. Redact secrets before sharing logs.

## Security

Automation concentrates privilege. A compromised job can repeat its privileged action at scale.

- Treat job parameters, webhook payloads, repository content and queue messages as untrusted input. Validate them before using them in commands, paths or queries.
- Avoid shell interpolation. Pass argument arrays and use the platform's escaping rules.
- Run in a sandbox or container with a read-only filesystem where possible.
- Limit network egress to the destinations the job needs.
- Protect the scheduler's API and UI with strong authentication and audit logs.
- Keep an immutable record of who changed a schedule, a secret or an artifact.
- Do not let a failed run dump environment variables, tokens or customer data into a public issue or chat channel.

## Performance

Measure scheduler latency separately from job duration. A job can be fast and still late because admission is blocked.

- Bound concurrency per job and per destination. More workers can make a rate limit or database lock worse.
- Batch small operations, but cap batch size so a retry does not repeat hours of work.
- Use streaming for large inputs and outputs; do not load a full export into memory.
- Randomize start times for fleet-wide schedules.
- Set a timeout shorter than the next expected run, or make overlap impossible with a lock.
- Measure p50 and p95 duration, queue wait and schedule drift on representative data.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Job runs twice and charges twice | Duplicate delivery without idempotency | Add a business key or idempotency key; reconcile before retry |
| Job silently stops running | Disabled timer, expired credential, or scheduler not deployed | Alert on maximum age and heartbeat; include scheduler health in checks |
| Run hangs forever | No timeout or child process not killed | Set a job timeout; terminate the process group; record cancellation |
| Retry storm after an outage | Immediate retries across all workers | Exponential backoff with jitter, concurrency cap and a retry budget |
| Partial data is visible | Publish before verification | Stage and atomically publish; keep the previous version until success |
| Secrets appear in logs | Command line, debug output or exception dump | Redact at source; rotate; restrict access to logs |
| One bad input blocks all work | Shared queue with no dead letter | Isolate poison runs; record and skip after the attempt limit |
| Job succeeds but the outcome is wrong | Exit code used as the only success signal | Add a read-back or postcondition check |

## Verification

This page is documentation-only. No timer, workflow, job or script was executed for this batch. To verify an implementation:

1. Resolve the scheduler, runtime and target-service versions from the deployed environment; do not treat this page as a version compatibility statement.
2. Run the job twice with the same input and prove the side effect is idempotent.
3. Kill the process at each checkpoint and prove recovery does not lose or duplicate work.
4. Disable the scheduler and confirm the missed-run alert fires.
5. Restore from the job's backup or read back the destination after a sync.
6. Measure schedule drift, duration and queue wait under realistic load.
7. State which checks ran on which host or platform; a local timer does not prove a cluster CronJob behaves the same way.

## Sources

- systemd timer documentation: <https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html>
- systemd service documentation: <https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html>
- Ansible playbook guide: <https://docs.ansible.com/ansible/latest/playbook_guide/playbooks_intro.html>
- GitHub Actions workflows: <https://docs.github.com/en/actions/using-workflows/about-workflows>
- crontab manual: <https://man7.org/linux/man-pages/man5/crontab.5.html>
- Kubernetes CronJob documentation: <https://kubernetes.io/docs/concepts/workloads/controllers/cron-jobs/>

These are mechanism references, not a claim that any scheduler provides exactly-once execution.

## Related

- [Scripting languages](../../languages/families/scripting.md): shell, PowerShell and Lua mechanics for the code inside a job.
- [Reliability engineering](../../engineering/operations/reliability-engineering.md): failure injection, recovery contracts and capacity.
- [CI/CD and release](../../engineering/deployment/ci-cd-and-release.md): build pipelines, artifact promotion and release automation.