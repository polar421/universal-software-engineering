---
title: "Linux release operations: readiness, provenance, signing and maintenance"
topic: "platforms/linux/production-release-operations"
scope: "Ship and maintain Linux software with a production-readiness review, versioning, artifact provenance, signing, staged rollout, observability, incident response, backup drills and a maintenance contract"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://slsa.dev/
  - https://www.sigstore.dev/
  - https://reproducible-builds.org/
  - https://semver.org/
  - https://sre.google/sre-book/embracing-risk/
  - https://sre.google/workbook/incident-response/
  - https://www.postgresql.org/docs/current/continuous-archiving.html
  - https://systemd.io/
related:
  - references/engineering/production/build-artifacts-provenance.md
  - references/engineering/production/alerting-incident-response.md
  - references/engineering/production/enterprise-maintenance.md
  - references/platforms/linux/production-ci-cd-linux.md
  - references/platforms/linux/production-deployment-infrastructure.md
  - references/platforms/linux/production-packaging-lifecycle.md
---

# Linux release operations

Shipping is a sequence of promises: the artifact is what you think it is, it
installs on the supported systems, it starts, it serves, it can be observed, and
it can be removed or replaced. Release operations is the discipline of keeping
those promises after the build machine is gone.

This page ties together the Phase 8 layers. Packaging is in
`packaging-lifecycle.md`, CI in `ci-cd-linux.md`, deployment in
`deployment-infrastructure.md`, recovery in `reliability-recovery.md`, and
performance in `performance-profiling.md`.

## Workflow

1. Run the production-readiness review before the first release and after any
   material architecture change.
2. Freeze a release candidate: source revision, dependency lockfiles, build
   toolchain, package recipes, container base digest and CI configuration.
3. Build once, test the artifact, and promote the same digest through staging to
   production. Do not rebuild for production.
4. Generate checksums, an SBOM, provenance and signatures. Verify them from a
   clean client.
5. Install/upgrade through the supported path on each claimed target. Test the
   downgrade/rollback path as well.
6. Deploy with a bounded canary or blue/green switch. Observe errors, latency and
   saturation against a defined success window.
7. Keep the previous artifact and configuration available until the new release
   has survived the window.
8. Write the release note with exact versions, changes, migration notes, known
   limitations and rollback instructions.
9. Run a post-release backup/restore and incident drill on a schedule.

## Production-readiness review

A release is not ready because the tests pass. Review:

| Area | Question | Evidence |
| --- | --- | --- |
| Build | Can a clean machine reproduce the artifact? | pinned toolchain, lockfiles, digest |
| Package | Does install/upgrade/remove work on each target? | lifecycle log per format |
| Runtime | Does the installed binary start and serve? | health + functional probe |
| Config | Are defaults safe and secrets external? | config review, secret scan |
| Data | Is a backup restorable? | restored copy, not just a dump |
| Migration | Can old code run against the new schema? | expand/contract test |
| Observability | Can you see errors, latency and saturation? | dashboard/log/alert test |
| Security | Are dependencies and artifacts verified? | SBOM, scan, signature |
| Capacity | What happens at 2× load? | measured or explicit unknown |
| Rollback | Has it been executed? | artifact + traffic switch test |
| Support | Who is paged and how? | runbook and ownership |

An “unknown” is acceptable if it is named. A false “yes” is not.

## Versioning and compatibility

Use semantic versioning for public APIs and a separate package version where the
distribution requires it. Document:

- supported distributions and versions;
- supported architectures;
- minimum kernel/glibc/runtime;
- configuration and data-format compatibility;
- deprecation windows;
- security update policy.

A package version can include a distro revision (`1.2.3-1`) and an epoch. Do not
assume that `1.2.3` sorts after `1.2.3~rc1` in every package manager; test
version comparison with the actual tool. A library's SONAME is an ABI promise,
not a marketing version.

## Provenance and signing

Provenance answers “who built this, from what source, with what inputs?” A
checksum alone detects accidental corruption; a signature binds the artifact to
a key. Use a build system that records the source revision and dependency
digests, then sign the release artifact and its metadata with a key held in a
controlled signer. Verify from a clean client:

```bash
sha256sum -c app-1.2.3.tar.gz.sha256
gpg --verify app-1.2.3.tar.gz.sig app-1.2.3.tar.gz
```

For containers, sign the image digest and verify the digest at deploy time, not
the mutable tag. For packages, sign the package and repository metadata
according to the format. Keep private keys off CI workers where possible; use a
short-lived identity or a dedicated signing service. Never put a production key
in a lab or commit it.

## Staged rollout

Choose the smallest blast radius that can answer the question:

- internal/staging first;
- one host or one region;
- a small canary percentage;
- a feature flag for behavior, separate from binary deployment.

Define the success window and abort conditions before starting. A canary that
runs for one request is a smoke test. Watch error rate, latency, saturation and a
business metric. If the new version is healthy but slower, that is still a
regression; do not promote on availability alone.

## Observability

At minimum, expose:

- request count, error rate and latency percentiles;
- process/service health and restart count;
- CPU, memory, disk, file descriptors and network;
- dependency health and queue/backlog metrics;
- build/deploy version and instance identity;
- logs with request IDs, without secrets.

Dashboards are not alerts. Define alerts for user-visible symptoms and for
leading indicators such as backup failure, certificate expiry, disk fill and
queue growth. Test the alert path. A dashboard that only the release engineer
can read is not operational.

## Incident response

An incident runbook should state:

1. how to confirm impact and scope;
2. how to stop the bleeding (rollback, feature flag, traffic shift, scale);
3. how to preserve evidence (logs, metrics, core dumps, snapshots);
4. who communicates and where;
5. how to restore data and verify integrity;
6. how to close the incident and schedule the review.

Do not delete logs or volumes during an incident. Do not “fix” by disabling a
security control. A rollback that restores availability but leaves corrupted
data is not recovery.

## Backup and restore drills

A backup schedule is not a recovery plan. Test:

- full restore into a clean environment;
- point-in-time recovery to a known target;
- restore of a single object/table where the tool supports it;
- restore time against the recovery time objective;
- checksum/integrity verification;
- access to the backup when the primary is unavailable.

Record the restore duration and the data loss window. A backup stored only on
the same host as the database is not a backup against host loss.

## Maintenance

Long-lived Linux software accumulates:

- distribution upgrades and library ABI changes;
- kernel/driver changes;
- TLS certificate and CA rotations;
- dependency vulnerabilities;
- package signing key rotation;
- deprecations in desktop portals and init systems.

Keep a maintenance calendar for certificates, keys, base images, runtimes and
support windows. Re-run the compatibility matrix after a distribution release.
Retire unsupported versions explicitly; do not let an old package silently
become the de facto support contract.

## Release checklist

```text
source_revision=<sha>
artifact=<name/version/digest>
sbom=<path>
signature=<verified>
packages=deb,rpm,arch,appimage,flatpak
install=ok upgrade=ok downgrade=ok remove=ok
health=ok functional_probe=ok
canary=observed rollback=tested
backup_restore=tested
known_limitations=<list>
```

If a line is not true, leave it out and state the gap. A release note with a
short honest limitations section is more useful than a perfect-looking checklist
that no one executed.

## Failure modes

| Failure | Consequence | Prevention |
| --- | --- | --- |
| Rebuild for production | artifact differs from tested one | promote digest, not source |
| Tag-only deploy | mutable tag points at new image | deploy by digest |
| Unsigned artifact | tampering/corruption undetected | sign and verify |
| Missing rollback | outage extended | keep previous artifact and test switch |
| Shallow health check | bad release promoted | functional probe + error rate |
| Backup never restored | recovery fails when needed | scheduled restore drill |
| Certificate expiry | outage | expiry alert and rotation |
| Secret in artifact | credential leak | secret scan, external config |
| Unsupported distro drift | install failures | compatibility matrix maintenance |

## Validation

A release report should include exact command output for:

- artifact checksum and signature verification;
- package install/upgrade/remove on each target;
- deployed version and health probe;
- canary counts and rollback version;
- backup restore and recovery target;
- known limitations and unexecuted targets.

The Phase 8 final report uses this structure. It does not turn a local Compose
rollback into a multi-region claim, or a signed test repository into a
production PKI claim.

## Sources and related pages

- SLSA and Sigstore for provenance and signing concepts.
- Reproducible Builds for deterministic artifacts.
- Semantic Versioning for API version contracts.
- Google SRE book/workbook for risk, release engineering and incident response.
- PostgreSQL documentation for backup and PITR.
- systemd documentation for service supervision.
- Related: `references/engineering/production/build-artifacts-provenance.md`,
  `references/engineering/production/alerting-incident-response.md`,
  `references/engineering/production/enterprise-maintenance.md`,
  `references/platforms/linux/production-ci-cd-linux.md`,
  `references/platforms/linux/production-deployment-infrastructure.md`,
  `references/platforms/linux/production-packaging-lifecycle.md`.
