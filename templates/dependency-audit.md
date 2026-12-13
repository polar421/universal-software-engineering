---
title: "Template: dependency and supply-chain audit"
topic: "templates/dependency-audit"
scope: "An evidence-based inventory, vulnerability triage, licence review and upgrade plan for a dependency graph"
status: verified
last_verified: 2026-12-05
confidence: high
sources: []
related:
  - references/engineering/repository/dependency-engineering.md
  - references/engineering/security/advanced-security.md
  - references/engineering/deployment/advanced-build-release.md
---

# Dependency and supply-chain audit

Use this before a release, after an advisory, during an upgrade, or when a
project cannot explain what its lockfile contains. The output is a decision
record, not a scanner dump.

## 1. Scope and baseline

| Field | Value |
| --- | --- |
| Repository / revision | |
| Package managers | |
| Lockfile(s) and hashes | |
| Runtime / OS / architecture | |
| Audit date | |
| Auditor | |

```bash
# capture the resolved graph, not just the manifest
<package-manager> <lockfile-or-graph-command> > /tmp/deps-before.txt
sha256sum <lockfile>
```

## 2. Inventory

| Package | Version | Direct/transitive | Licence | Source | Maintained? | Native? |
| --- | --- | --- | --- | --- | --- | --- |
| | | | | registry / git / path | | |

Record the resolved version and dependency path. A direct dependency clean at
the top level can still pull a vulnerable transitive version.

## 3. Advisory triage

| Advisory | Package | Affected range | Installed | Fixed version | Severity | Reachable? | Decision |
| --- | --- | --- | --- | --- | --- | --- | --- |
| | | | | | CVSS / vendor | yes / no / unknown | patch / upgrade / accept / remove |

Rules:

- A scanner match is a lead, not a finding. Check the affected range and whether
  the vulnerable code path is built or invoked.
- "Not reachable" requires evidence and still expires; record the reassessment
  date.
- Do not accept a critical advisory on an internet-facing path because an
  upgrade is inconvenient.

## 4. Licence and provenance

| Package | Licence | Policy | Obligation | Decision |
| --- | --- | --- | --- | --- |
| | | allowed / review / denied | attribution, source, copyleft | |

Also record registry authenticity, signatures/provenance, install scripts and
whether the package was vendored.

## 5. Upgrade plan

| Wave | Packages | Reason | Constraint / blocker | Verification | Rollback |
| --- | --- | --- | --- | --- | --- |
| 1 | security patches | advisory | | targeted tests + canary | pin back |
| 2 | minor/patch | maintenance | | full suite | lockfile revert |
| 3 | majors | EOL / capability | breaking changes | migration branch | keep old branch |

Never combine a major upgrade with a feature change. Upgrade one dependency
family at a time, regenerate the lockfile, and review the resolved diff.

## 6. Verification

- [ ] Clean install from the lockfile on a clean machine/container.
- [ ] Lockfile and manifest are consistent; no unrecorded install.
- [ ] Build, unit, integration and smoke checks pass.
- [ ] SBOM generated from the resolved graph and archived with the release.
- [ ] Licence report matches policy.
- [ ] Advisory scan rerun and the delta recorded.
- [ ] Runtime/container image scanned if applicable.
- [ ] Rollback to the previous lockfile tested.

## 7. Decision and follow-up

| Item | Owner | Due | Status |
| --- | --- | --- | --- |
| | | | |

State accepted risks explicitly, with an expiry and a compensating control.
"Do nothing" is a decision and needs an owner.

## 8. Evidence

Archive the commands, scanner versions, advisory IDs, SBOM digest, test output
and the final lockfile hash. A report that cannot be reproduced is not an audit.
