---
title: "Template: release report"
topic: "templates/release-report"
scope: "Record the artefact, hash, build and test evidence, install and rollback results, and the limits of a release"
status: verified
last_verified: 2026-12-06
confidence: high
sources: []
related:
  - references/engineering/autonomy/delivery-and-release.md
  - templates/release-checklist.md
---

# Release report

A release report is written from recorded results, not from the plan. If a check
was not run, say "not run" and why.

## Identity

| Field | Value |
| --- | --- |
| Product | |
| Version | |
| Source revision | |
| Build date | |
| Builder / host | |
| Licence | |

## Artefact

| Field | Value |
| --- | --- |
| Path | |
| Size | |
| SHA-256 | |
| Signature / provenance | none / details |
| SBOM | none / path |

## Build

```fish
<build command>
```

| Check | Result |
| --- | --- |
| Clean build | pass / fail / not run |
| Rebuild hash matches | yes / no / not checked |
| Warnings | |
| Reproducibility limits | |

## Test evidence

| Level | Command | Result |
| --- | --- | --- |
| Unit | | |
| Integration | | |
| End-to-end | | |
| Runtime / packaged | | |
| Platform | | |

Quote the exact summary line (`Ran N tests ... OK`) and the environment.

## Install, upgrade, uninstall

| Check | Command | Result |
| --- | --- | --- |
| Fresh install | | |
| Run installed artefact | | |
| Upgrade preserves data | | |
| Uninstall policy | | |
| Rollback | | |

## Known issues and limitations

- <Platform not executed.>
- <Auth, scale or integration not tested.>
- <Signing or provenance absent.>
- <Accepted risks from the risk register.>

## Rollback

- Previous artefact:
- Data compatibility:
- Command:
- Verification after rollback:
- Decision owner / deadline:

## Verification statement

<One paragraph: what was verified, on which host, with which commands, and what
was not. Do not claim production readiness from a local run.>
