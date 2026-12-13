---
title: "Template: Linux production readiness review"
topic: "templates/linux-production-readiness"
scope: "A release-gate review for Linux services and desktop software covering packaging, deployment, observability, recovery, security and rollback"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://sre.google/sre-book/embracing-risk/
  - https://sre.google/workbook/incident-response/
  - https://slsa.dev/
  - https://www.postgresql.org/docs/current/continuous-archiving.html
related:
  - references/platforms/linux/production-release-operations.md
  - references/platforms/linux/production-deployment-infrastructure.md
  - references/platforms/linux/production-reliability-recovery.md
---

# Linux production readiness review

Use this before the first production release and after any material change to
packaging, deployment, data or security. An unchecked box is a known gap; a
checked box needs a command, log or artifact that supports it.

## Service identity

| Field | Value |
| --- | --- |
| Service | `<name>` |
| Version / digest | `<version, image digest>` |
| Owner / on-call | `<team, rotation>` |
| Supported distributions | `<CachyOS, Arch, Debian, Ubuntu, Fedora versions>` |
| Supported architectures | `<x86_64, arm64>` |
| Data classification | `<public/internal/confidential>` |
| Recovery objectives | `<RPO, RTO>` |

## Build and artifact

- [ ] Build is reproducible or the non-reproducible inputs are documented.
- [ ] Dependencies are locked; base images are pinned by digest.
- [ ] Artifact has a version, SHA-256 and SBOM.
- [ ] Artifact is signed and verified from a clean client.
- [ ] The artifact deployed is the artifact tested, by digest.
- [ ] No secrets, build caches or source maps are in the artifact.

## Packaging and installation

- [ ] DEB/RPM/Arch/Flatpak/AppImage formats that are claimed were built.
- [ ] Install, launch, upgrade, downgrade, remove and reinstall tested.
- [ ] Dependencies resolve through the distribution's package manager.
- [ ] Desktop file, icon, metainfo and service unit validate.
- [ ] File ownership and modes are intentional.
- [ ] User data survives upgrade, downgrade and removal.

## Runtime and deployment

- [ ] The service runs as a non-root user with minimal capabilities.
- [ ] Health, readiness and startup checks are distinct.
- [ ] TLS certificate validation succeeds with the real CA.
- [ ] Secrets come from a secret store or restricted file, not the image.
- [ ] CPU/memory limits and log rotation are configured.
- [ ] Persistent state lives on a volume with a backup plan.
- [ ] Blue/green or canary traffic shift has an abort condition.
- [ ] Rollback to the previous artifact was executed, not just documented.
- [ ] A deliberately unhealthy release is rejected by the gate.

## Data and recovery

- [ ] A base backup or logical backup completed successfully.
- [ ] The backup was restored into a clean instance and queried.
- [ ] PITR target and data-loss window are recorded.
- [ ] Migration failure leaves the schema recoverable.
- [ ] Old code can run against the new schema during rollback.
- [ ] Queue consumers survive restart with the stated delivery guarantee.
- [ ] Backup and restore alarms were tested.

## Observability

- [ ] Request/error/latency metrics are visible.
- [ ] Logs include request IDs and exclude secrets.
- [ ] Dashboard shows deployed version and instance identity.
- [ ] Alerts cover user-visible symptoms and backup failure.
- [ ] A test alert reached the on-call channel.
- [ ] Capacity at 2× expected load is measured or explicitly unknown.

## Security

- [ ] Threat model reviewed for the changed surface.
- [ ] No known high-severity dependency finding without a documented exception.
- [ ] CI token and deployment credentials follow least privilege.
- [ ] Untrusted pull requests cannot access production secrets.
- [ ] Container/filesystem/network isolation is intentional.
- [ ] Signing keys are not on developer workstations or in the repository.

## Operations

- [ ] Runbook covers start, stop, rollback, restore and common failures.
- [ ] Incident contact and escalation path are current.
- [ ] On-call has access to logs, metrics and the previous artifact.
- [ ] Maintenance window and support policy are documented.
- [ ] Deprecation/removal plan exists for the previous release.

## Decision

| Result | Meaning |
| --- | --- |
| Go | All required checks pass; residual risks accepted by owner |
| Conditional | Named gap with an owner, deadline and compensating control |
| No-go | Required check fails or an unowned high-severity risk remains |

**Decision:** `<go / conditional / no-go>`
**Residual risks:** `<list>`
**Approver:** `<name, date>`
