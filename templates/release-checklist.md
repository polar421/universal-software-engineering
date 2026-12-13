---
title: "Template: release checklist"
topic: "templates/release-checklist"
scope: "A per-platform checklist from code freeze to published artifact and rollback"
status: verified
last_verified: 2026-12-04
confidence: high
sources: []
related:
  - references/engineering/deployment/packaging-and-updates.md
  - references/engineering/deployment/ci-cd-and-release.md
---

# Release checklist

Copy per release. Tick only what was actually done; note deviations next to the
item. A release with unticked security or rollback items is not ready.

## Release identity

| Field | Value |
| --- | --- |
| Product | |
| Version | |
| Release type | major / minor / patch / hotfix |
| Commit / tag | |
| Build number | |
| Release manager | |
| Target date | |

## 1. Scope and freeze

- [ ] Changelog drafted from user-visible changes.
- [ ] All intended changes merged; no "just one more" after freeze.
- [ ] Known issues documented with workarounds.
- [ ] Deprecations announced with removal timeline.
- [ ] Translations/strings complete or explicitly deferred.

## 2. Quality gates

- [ ] CI green on the release commit for every target platform.
- [ ] Unit, integration and end-to-end tests pass.
- [ ] Static analysis and type checks clean (no new suppressions).
- [ ] Dependency audit triaged; no unpatched critical vulnerability.
- [ ] Licence check for new dependencies.
- [ ] Performance regression check against the previous release.
- [ ] Accessibility check on changed UI.
- [ ] Security review for auth, crypto, parsing, file and network changes.

## 3. Build and artifacts

| Platform | Artifact | Built on | Reproducible | Notes |
| --- | --- | --- | --- | --- |
| Linux x86_64 | | | | |
| Linux aarch64 | | | | |
| Windows x64 | | | | |
| Windows arm64 | | | | |
| macOS | | | | |
| Other | | | | |

- [ ] Version strings embedded correctly (`--version`, About, package metadata).
- [ ] Build from a clean checkout, not a dirty tree.
- [ ] Artifact checksums generated and recorded.
- [ ] SBOM generated and attached.
- [ ] No debug symbols, secrets, source maps or test fixtures in public artifacts.

## 4. Signing

- [ ] Linux packages signed (GPG/repo metadata).
- [ ] Windows binaries signed (Authenticode) and timestamped.
- [ ] macOS app signed, hardened runtime, notarised and stapled.
- [ ] Mobile builds signed with the release key/profile.
- [ ] Signing keys not exposed in logs or artifacts.
- [ ] Signature verification performed on the final artifact.

## 5. Install, upgrade and uninstall

| Scenario | Platform | Result |
| --- | --- | --- |
| Fresh install | | |
| Upgrade from previous version | | |
| Upgrade with existing data | | |
| Downgrade / rollback | | |
| Uninstall leaves no services | | |
| Multiple users / per-machine install | | |

- [ ] Settings and data survive upgrade.
- [ ] Migrations applied and timed.
- [ ] Uninstall removes services, shortcuts and scheduled tasks it created.

## 6. Distribution

- [ ] Release notes published with upgrade instructions.
- [ ] Packages uploaded to each channel (repo, store, registry).
- [ ] Package metadata (description, screenshots, licence) current.
- [ ] Store review requirements met (privacy, permissions, account deletion).
- [ ] Update manifest points to the new version and is signed.
- [ ] Rollout percentage / staged rollout configured.
- [ ] Download links verified from a clean machine.

## 7. Operations

- [ ] Monitoring dashboards show the new version.
- [ ] Alerts have runbooks and owners.
- [ ] Rollback artifact and procedure available.
- [ ] Database backup taken before migration.
- [ ] On-call informed of the release window.
- [ ] Kill switch / feature flag tested.

## 8. Rollback plan

| Trigger | Action | Owner | Time to recover |
| --- | --- | --- | --- |
| Crash rate > threshold | | | |
| Error rate > threshold | | | |
| Data corruption | | | |
| Security issue | | | |

Rollback must not require rebuilding from source. Verify the previous artifact is
still available and installable.

## 9. Post-release

- [ ] Smoke test the published artifact, not the build output.
- [ ] Watch errors, latency and crash reports for the first hour.
- [ ] Confirm telemetry version tags.
- [ ] Announce release.
- [ ] Close the milestone; move unfinished items.
- [ ] Record actual vs planned timeline and any incidents.

## Sign-off

| Role | Name | Date | Signature / approval |
| --- | --- | --- | --- |
| Engineering | | | |
| QA | | | |
| Security | | | |
| Release manager | | | |
