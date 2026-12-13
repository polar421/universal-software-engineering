---
title: "Security incident response and recovery: evidence, containment, restoration and postmortem"
topic: "engineering/security/incident-response-and-recovery"
scope: "Detecting a controlled compromise, preserving evidence, containing a process, restoring a verified backup, rotating credentials, proving integrity and preventing recurrence"
status: researched
last_verified: 2026-12-07
confidence: high
sources:
  - https://www.cisa.gov/incident-response-planning
  - https://csrc.nist.gov/pubs/sp/800/61/r3/final
  - https://www.nist.gov/cyberframework
  - https://man7.org/linux/man-pages/
related:
  - references/engineering/production/alerting-incident-response.md
  - references/engineering/security/infrastructure-and-supply-chain-security.md
  - references/engineering/security/privacy-engineering.md
  - labs/security-incident-and-recovery/README.md
---

# Security incident response and recovery

An incident is a confirmed or suspected event that threatens confidentiality,
integrity or availability. Response is not a single heroic action; it is a
sequence of decisions made under uncertainty with imperfect evidence. The goal
is to reduce harm, preserve what can be learned, restore a known-good state and
prevent recurrence.

This page uses a controlled local exercise. No host process, service or data
outside the fixture directory is touched. Real incidents require authorization,
legal/communications involvement and a scope far beyond a coding lab.

## 1. Prepare before the incident

Preparation determines whether the response is possible:

- Know the assets, owners, data classifications and dependencies.
- Keep an inventory of credentials, keys, certificates, service accounts and
  where they are used.
- Have an out-of-band communication channel that does not depend on the
  compromised service.
- Define severity levels, call trees, decision authority and notification
  obligations.
- Test backups by restoring them, not just by checking that a backup job exited
  zero.
- Keep runbooks for containment (disable a user, revoke a token, isolate a
  host, block an egress destination) and for recovery.
- Enable enough logging to reconstruct actions, with retention and access
  control; protect the log pipeline from the compromised application identity.
- Have a forensic capture procedure and a place to put evidence without
  overwriting it.
- Practice with a tabletop or a synthetic exercise.

A runbook that has never been executed is a hypothesis.

## 2. Detection

Useful signals:

- repeated authentication failures followed by a success (credential stuffing
  or brute force);
- a successful login from an unusual network/device without a step-up;
- privilege escalation, new admin account, token created outside the normal
  flow;
- bulk export, unusual data volume or access to many objects;
- integrity mismatch, unexpected binary/package, signature failure;
- secret scanning alert, unexpected outbound connection, WAF/IDS alert;
- user report or third-party notification.

Detection rules need an owner, a threshold, a false-positive review and a
runbook. A rule that fires constantly is ignored; a rule that never fires may be
misconfigured. Record the exact rule and data source so the alert can be
reproduced.

In the local exercise, the detector looks for six failed logins from
`203.0.113.9`, two successful suspicious actions from the same address, and an
unauthorized `attacker@example.test` admin account. It classifies the event
`high`. This is a fixed synthetic rule set, not a SIEM or a claim of detection
coverage.

## 3. Triage and severity

Ask:

- What is confirmed vs suspected?
- Which assets/data/tenants are affected?
- Is the attacker still active?
- Is the integrity of logs, backups or build artifacts in doubt?
- What is the legal/contractual notification clock?
- What is the safest next action, and what could destroy evidence?

Do not let a severity label become a way to avoid action. Record the rationale
and the decision authority. If a high-severity finding is accepted rather than
fixed, document the risk, owner, compensating control and expiry.

## 4. Evidence preservation

Preserve before destructive containment when it is safe to do so. Capture:

- volatile state first where relevant (process list, network connections,
  memory if authorized and trained);
- disk/database files, configuration, logs, package inventory and hashes;
- cloud/audit logs and identity events, exported to a separate store;
- the compromised account/token identifiers (not the secrets in plaintext);
- chain-of-custody metadata: who collected what, when, from where, using which
  tool, with what hash.

Make the snapshot read-only and hash every file. Keep the manifest separate and
hash it. A copy made with `cp` while the service is writing can be inconsistent;
use a filesystem snapshot, a database backup API or a coordinated freeze when
possible.

The local exercise copies the service directory, hashes every file, writes a
manifest and changes files to `0444`/directories to `0555`. The test verifies the
manifest against the snapshot. This is local evidence handling, not a forensic
chain of custody or a write-once external store.

## 5. Containment

Containment options, from least to most disruptive:

- revoke a session/token, disable an account, rotate a credential;
- block a specific network destination or source;
- isolate the service from the network or database;
- stop the process;
- snapshot and shut down the host;
- rebuild from a known-good image.

The choice depends on whether you need to observe the attacker, preserve
volatile evidence, keep a business function alive or prevent immediate harm.
Document the decision and its side effects. Isolating a host can destroy
ephemeral evidence; stopping a process can lose in-memory state.

The local containment terminates only the synthetic heartbeat process, waits for
it, kills on timeout, and moves the database plus WAL/SHM sidecars into a
quarantine directory with mode `0400`. It does not touch any other process.

## 6. Eradication and credential rotation

Removing the initial foothold is not enough. Find and remove:

- unauthorized accounts, tokens, SSH keys, OAuth grants, webhooks and scheduled
  jobs;
- persistence in services, cron/systemd, containers, CI, package hooks and
  startup scripts;
- tampered dependencies/artifacts and build credentials;
- data exfiltration paths and stored copies.

Rotate every credential the attacker could have accessed, not just the one used.
Invalidate sessions and refresh tokens. Rotate signing keys if their custody is
in doubt, and re-sign artifacts. Update downstream consumers. Verify the old
credential no longer works and the new one does.

The local rotation changes the admin token hash, deletes all sessions, writes the
new synthetic token to a `0600` file and asserts old-invalid/new-valid. It does
not rotate a real identity-provider account or a production signing key.

## 7. Recovery from a verified backup

Recovery is a data-integrity operation:

1. Select a backup created before the compromise and known to be clean.
2. Verify the backup's HMAC/signature before decryption.
3. Decrypt to a private temporary path.
4. Verify the plaintext hash and, more importantly, business invariants (row
   counts, ownership, referential integrity, expected totals).
5. Remove stale WAL/SHM or journal sidecars before replacing the database.
6. Restore with restrictive permissions and a controlled cutover.
7. Reconcile data created after the backup if the business requires it; do not
   silently lose legitimate writes.
8. Re-run migrations and application health checks.
9. Monitor for the attacker's return and for integrity drift.

A backup that restores bytes but contains the attacker account is not clean. A
backup that restores a stale state without telling the business is a different
incident.

The local exercise checkpoints the clean database before encrypting, removes
WAL/SHM before restore, verifies the hash, restores, removes sidecars again and
asserts the attacker account is gone and the three business records remain. This
exercise exposed a real stale-WAL bug during development; the fix is part of the
evidence.

## 8. Verification and monitoring

After recovery, verify:

- authentication/authorization behavior, including revocation;
- data integrity and business invariants;
- backup/restore and audit logging;
- dependency/artifact integrity;
- security headers/config and network exposure;
- that the compromised credential cannot be used;
- that alerts fire for the original pattern.

Increase monitoring for a defined period. Look for re-entry, new persistence and
lateral movement. Keep the incident channel open until the exit criteria are
met.

## 9. Communication

Coordinate with legal, privacy, communications, customer support and, where
required, regulators/law enforcement. Do not speculate publicly about scope or
cause. Give customers actionable facts and a timeline for updates. Preserve
privilege where appropriate. A status page is not a substitute for a notification
obligation.

## 10. Post-incident review

A blameless postmortem answers:

- What happened, in a timeline with sources?
- What was the impact (data, customers, duration, money)?
- What detection and response worked, and what delayed them?
- What was the root cause and which contributing factors allowed it?
- Which controls failed or were absent?
- What will be fixed, by whom, by when, and how will it be verified?
- What residual risk remains and who accepted it?

Avoid "human error" as a root cause. Ask why the system allowed the error to
become an incident: missing MFA, over-broad token, no anomaly alert, backup
stale, no deletion cascade, unclear ownership.

The local postmortem names a synthetic stolen admin token accepted without device
binding, and corrective actions: rotate, invalidate sessions, require MFA,
restrict admin export and alert on repeated failures. The regression gate reruns
detection, containment, recovery, integrity and rotation checks.

## 11. Regression prevention

For each corrective action, add a test that would fail if the action regressed:

- token revocation/expiry test;
- backup restore with attacker account removal;
- sidecar/WAL cleanup;
- audit event for rotation;
- detection threshold for repeated failures;
- permission test for the abused endpoint;
- dependency/artifact verification.

Keep the test in the normal suite and link it to the incident/audit id. A
postmortem action that lives only in a ticket will drift.

## 12. What Phase 15 demonstrates

Run:

```bash
python3 evaluations/phase-15/verify/run_suite.py --group=security-incident-and-recovery
```

Six checks detect the synthetic compromise, preserve and verify hashed evidence,
stop the heartbeat process and quarantine the database, restore the encrypted
clean backup, rotate the admin credential, and produce a timeline/postmortem with
a passing regression gate. The exercise runs entirely under a temporary
directory with synthetic data. It is not a real forensic investigation, a
production disaster-recovery test, a legal notification exercise or proof that a
similar compromise would be detected in another system.
