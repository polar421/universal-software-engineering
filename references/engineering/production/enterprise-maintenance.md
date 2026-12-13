---
title: "Enterprise maintenance: debt, deprecation and long-lived systems"
topic: "engineering/production/enterprise-maintenance"
scope: "Run a long-lived software estate: prioritise debt, govern architecture, manage dependency and API lifecycles, plan multi-stage modernisation, schedule maintenance and price change risk"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://martinfowler.com/bliki/TechnicalDebt.html
  - https://semver.org/
  - https://www.rfc-editor.org/rfc/rfc8594.html
  - https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Deprecation
  - https://keepachangelog.com/en/1.1.0/
  - https://dora.dev/guides/dora-metrics-four-keys/
  - https://sre.google/workbook/postmortem-culture/
  - https://endoflife.date/
related:
  - references/engineering/repository/technical-debt.md
  - references/engineering/repository/legacy-modernization.md
  - references/engineering/repository/api-evolution.md
  - references/engineering/repository/dependency-engineering.md
  - references/engineering/repository/observability-reliability.md
  - references/engineering/production/cross-platform-delivery.md
  - templates/architecture-decision-record.md
---

# Enterprise maintenance

Most software is not greenfield. It is a portfolio of systems with different
ages, owners, contracts, runtimes and risk profiles. The engineering problem is
not "rewrite everything modern"; it is to keep the estate changeable, supportable
and safe while the business keeps using it. That requires a funded maintenance
programme, explicit compatibility promises, an API and dependency lifecycle, and
a change-risk process that is proportional to blast radius.

This page owns the **long-horizon management system**: how work is selected,
funded, governed and retired. The mechanics of a single refactor are in
`references/engineering/repository/legacy-modernization.md`; the debt inventory method is in
`references/engineering/repository/technical-debt.md`. Use this page when the unit of work is
a quarter, a product line or an estate rather than one pull request.

## Contents

- [When to use this page](#when-to-use-this-page)
- [When not to use this page](#when-not-to-use-this-page)
- [Workflow](#workflow)
- [1. The maintenance portfolio](#1-the-maintenance-portfolio)
- [2. A debt register that survives budgeting](#2-a-debt-register-that-survives-budgeting)
- [3. Prioritisation and funding](#3-prioritisation-and-funding)
- [4. Architecture governance and fitness functions](#4-architecture-governance-and-fitness-functions)
- [5. Ownership and long-term operability](#5-ownership-and-long-term-operability)
- [6. Dependency lifecycle and end-of-life](#6-dependency-lifecycle-and-end-of-life)
- [7. API deprecation and compatibility](#7-api-deprecation-and-compatibility)
- [8. Versioning and migration promises](#8-versioning-and-migration-promises)
- [9. A multi-stage modernisation programme](#9-a-multi-stage-modernisation-programme)
- [10. Incident management and repeat failures](#10-incident-management-and-repeat-failures)
- [11. Maintenance scheduling](#11-maintenance-scheduling)
- [12. Reliability reviews](#12-reliability-reviews)
- [13. Change-risk analysis](#13-change-risk-analysis)
- [14. Metrics and the funding conversation](#14-metrics-and-the-funding-conversation)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A quarterly plan must balance features, maintenance and risk reduction.
- A framework, runtime or database version is approaching end-of-life.
- An API has consumers you cannot see, or a deprecation has no exit date.
- A modernisation proposal is a big-bang rewrite with no intermediate value.
- Incidents repeat in the same subsystem and action items keep rolling over.
- An acquisition or audit requires an ownership and supportability inventory.
- A change is high risk but the review process treats it like a typo fix.

## When not to use this page

- A single defect or a trivial dependency bump. Use the normal change workflow.
- A greenfield prototype with no users, contracts or operational history.
- A team-level sprint decision with no cross-team dependency or long-lived
  support obligation. Use the local backlog.
- An emergency. Stabilise first; the maintenance review follows the incident.

## Workflow

1. **Inventory the estate.** Systems, owners, users, contracts, runtimes,
   dependencies, data classification, support dates and revenue/criticality.
2. **Make cost visible.** Incidents, change lead time, failed changes, security
   findings, upgrade blockers, on-call load and hiring risk.
3. **Register and score debt.** Separate debt from preference; record evidence,
   interest, remedy, owner and expiration.
4. **Set compatibility promises.** Versioning, deprecation windows, support
   policy and consumer obligations.
5. **Plan in stages.** Each stage delivers a usable state, a measurable risk
   reduction and a reversible cutover.
6. **Govern with fitness functions.** Automate the constraints that matter:
   dependency age, API compatibility, ownership, SLOs, build reproducibility.
7. **Fund a maintenance capacity.** Reserve a percentage, protect it from
   feature borrowing, and report what it bought.
8. **Review incidents and reliability.** Fix causes, not only symptoms; track
   action items to closure and look for repeat patterns.
9. **Reassess dates.** End-of-life, contract and platform changes move; a static
   roadmap becomes false quickly.

## 1. The maintenance portfolio

Treat each system as an asset with a lifecycle, not a permanent fixture.

| Field | Why it matters |
| --- | --- |
| System and capability | What business outcome it owns |
| Owner and on-call | Who can change and operate it |
| Consumers | Internal teams, public APIs, partners, batch jobs |
| Contracts | API versions, event schemas, file formats, SLAs |
| Runtime and dependencies | Language, framework, database, OS, EOL dates |
| Data classification | Personal, financial, regulated, retention |
| Criticality and revenue | Impact of outage or degradation |
| Change frequency | How often it actually needs to change |
| Incident history | Repeat failures and operational load |
| Support date | Vendor support, security patches, platform compatibility |
| Modernisation state | Current stage and next gate |

An estate inventory that lists only servers is incomplete. A service may run on a
supported OS but use an unmaintained library, an expired TLS certificate or a
database version outside the vendor's support window.

## 2. A debt register that survives budgeting

A debt item is actionable only when it has evidence and an owner.

| Field | Example |
| --- | --- |
| ID | DEBT-014 |
| Title | Billing service on Python 3.8 (EOL) |
| Evidence | Runtime scan, vendor EOL page, blocked security patch |
| Interest | Cannot patch CVE, upgrade estimates grow, hiring pool shrinks |
| Blast radius | Billing, refunds, finance reporting |
| Remedy | Upgrade to 3.12, rebuild wheels, run parity suite |
| Effort | 6 engineer-weeks plus 1 week rehearsal |
| Risk of change | Medium: stateful workers, payment provider SDK |
| Owner | Payments platform team |
| Expiry | 2026-03-31 |
| Decision | Pay, contain, replace or accept |

The register should be small enough to review. Do not create one item per stray comment;
group by remedy and system. Every accepted item gets a review date; every paid
item gets an exit criterion. A register that only grows is a museum.

### Debt vs. preference

| Observation | Is it debt? | Reason |
| --- | --- | --- |
| Inconsistent naming in one module | usually no | no measurable future cost |
| Missing tenant predicate in a shared query | yes | security and correctness risk |
| Two-year-old framework with no EOL yet | maybe | upgrade cost and skill risk; quantify |
| Duplicate utility with no change pressure | no | not worth the coordination |
| Flaky test retried in CI | yes | hides regressions and slows delivery |
| Manual deploy with a documented runbook | maybe | risk depends on frequency and reversibility |

## 3. Prioritisation and funding

Use a transparent score, not a false-precision number. One workable model:

```text
priority = impact (1-5)
         × likelihood (1-5)
         × interest multiplier (1-3)
         ÷ effort (1-5)
```

Then override with hard constraints:

- security exposure or unsupported runtime: act by date, not by score;
- contractual or regulatory deadline: fixed date;
- dependency of a funded feature: sequence before it;
- high-risk change near a freeze: defer or stage.

Classify each item:

- **Pay:** remove the cause now because interest or risk is high.
- **Contain:** reduce blast radius while the real fix waits (feature flag,
  network policy, backup, monitoring).
- **Replace:** retire the system or capability; the cheapest maintenance is no
  system.
- **Accept:** document the cost, owner and review date. Acceptance is a decision,
  not neglect.

Fund maintenance explicitly: a percentage of engineering capacity, a named
budget line, or a reliability workstream. Unallocated "20% time" is the first
thing borrowed during a launch. Report the risk retired, not the number of
tickets closed.

## 4. Architecture governance and fitness functions

Governance is not an architecture review board that approves diagrams. It is a
set of automated and social constraints that keep the estate evolvable.

Fitness functions are executable checks on architectural properties:

| Property | Fitness function |
| --- | --- |
| Module boundaries | import-linter or dependency-cruiser fails on forbidden edges |
| API compatibility | contract tests against the previous published version |
| Dependency age | CI fails on unsupported runtime or critical advisory |
| Data ownership | schema scan finds no cross-service writes |
| SLO compliance | error-budget burn review, not only uptime |
| Build reproducibility | same source and lockfile produce the same digest |
| Documentation freshness | owner, runbook and support date present |
| Security baseline | no critical vulnerability or committed secret |

Fitness functions must have an owner, a failure message that explains the fix,
and an exception process with an expiry. A rule nobody can waive safely will be
disabled; a rule with no expiry becomes permanent accidental complexity.

Architecture decisions are recorded in ADRs with context, options, decision and
consequences. Revisit an ADR when its assumptions change, not on a calendar.

## 5. Ownership and long-term operability

Every production system needs a team that can answer:

- What does it do, and which business capability depends on it?
- How is it deployed, rolled back and restored?
- Which dashboards and alerts are authoritative?
- What is the on-call escalation path?
- Which dependencies and credentials does it use, and when do they expire?
- Where is the runbook, and when was it last exercised?
- Who can approve a breaking change?

Unowned systems decay faster because no one is rewarded for maintenance. During
an acquisition or reorg, ownership transfer must include runbooks, access,
dashboards, backup restore evidence and an explicit support date. "The team that
left" is not an owner.

Bus factor is a maintenance risk. Require at least two people who can deploy,
restore and diagnose the critical path; record exceptions and a plan.

## 6. Dependency lifecycle and end-of-life

Dependencies are part of the support contract. Track them by **support status**,
not only by version number.

| State | Action |
| --- | --- |
| Supported, current | normal updates; watch advisories |
| Supported, older minor | plan upgrade within the vendor window |
| Security-only support | upgrade before the next feature dependency |
| End-of-life / unsupported | treat as an incident-level risk; contain or replace |
| Abandoned fork | assess maintainership, patch burden and exit plan |
| Transitive-only | identify the owner; do not assume it is safe because it is indirect |

Minimum practices:

- generate an SBOM and resolve the actual graph, including transitive packages;
- subscribe to advisories for the runtime and direct dependencies;
- pin versions and lockfiles, and test upgrades in a branch;
- define an update cadence (monthly patch, quarterly minor, annual major);
- track EOL dates for language, framework, database, OS and TLS libraries;
- keep an exit plan for any dependency that is critical and unmaintained;
- verify licences and redistribution obligations before shipping.

An upgrade is a change with a rollback. Snapshot the database, run the old and
new versions in parallel where possible, and test the data migration, not only
the build.

## 7. API deprecation and compatibility

A deprecation is a migration programme for consumers, not a header.

Good deprecation practice:

1. **Know the consumers.** Instrument API keys, client versions, user agents and
   callers. If you cannot identify them, you cannot migrate them.
2. **Publish the contract.** Document the old and new behaviour, migration
   guide, timeline, support contact and breaking-change definition.
3. **Signal in-band.** Return `Deprecation` and, where appropriate, `Sunset`
   headers; include a link to the migration guide. Do not make clients parse a
   header to discover the date.
4. **Provide a migration path.** New version, adapter, SDK update or data export.
   A deprecation without a replacement is a removal.
5. **Measure adoption.** Track calls by version and consumer; alert on laggards
   before the deadline.
6. **Support a window.** The window must cover the slowest supported client
   release, contractual notice and the time to deploy. Publish the policy.
7. **Remove deliberately.** After the sunset date, return a clear error and keep
   a rollback plan for emergencies. Do not silently change semantics.

`Sunset` is an HTTP date for when the resource is expected to become
unavailable; `Deprecation` signals that a resource is deprecated. Use both when
your API style supports them, and document the behaviour for non-HTTP contracts
(events, SDKs, files) in the same terms.

| Change | Breaking? | Typical path |
| --- | --- | --- |
| Add optional response field | no | tolerant readers; document |
| Add required request field | yes | new version or defaulted field |
| Remove field or endpoint | yes | deprecate, migrate, sunset |
| Change type or format | yes | new field/version plus adapter |
| Change default behaviour | yes, often | opt-in flag, then new default with notice |
| Tighten validation | potentially | announce, instrument rejects, stage |
| Change auth scope | yes | new scope, dual-read window |

## 8. Versioning and migration promises

Semantic versioning is a communication tool, not a guarantee that every consumer
is compatible. Define what the version means for your artefact:

- **Library:** public API compatibility; major for breaking changes.
- **Service API:** URL or media-type version; additive changes within a major.
- **Event schema:** compatibility direction (consumer reads old and new), field
  numbering and default rules.
- **Database:** migration version, not product version; expand/contract.
- **Configuration:** schema version and defaulting behaviour.
- **Artifact/package:** version plus build metadata and provenance.

A support policy should state:

- which versions receive security fixes;
- the minimum notice for a breaking change;
- how long old versions remain available;
- who is responsible for upgrading;
- what happens after end-of-support (read-only, blocked, best effort).

Write the policy where consumers can find it, and test that the published package
or API actually follows it.

## 9. A multi-stage modernisation programme

A large modernisation should be a sequence of **production-valid states**, not a
two-year branch.

| Stage | Goal | Exit gate | Rollback |
| --- | --- | --- | --- |
| 0. Baseline | Characterise behaviour, data and dependencies | Reproducible build/tests; traffic and error baseline; owner | none needed |
| 1. Contain | Reduce risk without changing behaviour | Unsupported dependency isolated; backups/monitoring proven | restore previous config |
| 2. Seams | Introduce interfaces and parity harness | Old and new implementations pass the same cases | feature flag to old |
| 3. Strangle | Route one slice to the new path | Parity, latency, error and data checks on real traffic | route slice back |
| 4. Cut over | New path authoritative; old read-only | Data reconciliation, rollback rehearsal, support handover | reverse migration or old read path |
| 5. Decommission | Remove old code, credentials and infrastructure | No traffic, no jobs, backups retained, cost reduced | restore from archive |

Rules:

- Each stage has a measurable benefit and a bounded blast radius.
- The parity harness is built before the rewrite, from production behaviour.
- Data migration is reversible or has a verified restore.
- Do not run two owners indefinitely; dual-run has an exit date.
- The programme is funded as a portfolio, not a single heroic project.
- Report stage outcomes to the business in risk and cost, not story points.

A rewrite that cannot be rolled back at every stage is a bet, not a programme.

## 10. Incident management and repeat failures

Maintenance engineering learns from incidents without turning every outage into
a blame exercise.

- Severity is based on user/business impact, not on how interesting the bug is.
- One incident commander owns coordination; responders own diagnosis.
- Communicate status and next update time; silence is an incident multiplier.
- Preserve evidence before remediation: logs, metrics, traces, deploy IDs,
  configuration and database state.
- Separate containment from cause. Restore service first when safe.
- Blameless postmortem: timeline, contributing conditions, detection gap,
  response gap, systemic fixes, owners and dates.
- Track action items in the same system as other work; unowned actions do not
  exist.
- Look for repeat failure classes across systems, not only the same service.

A postmortem that ends with "engineer error" has not found a system problem.
Ask which guardrail, test, permission, alert or rollout control would have
prevented or contained it.

## 11. Maintenance scheduling

Maintenance needs a calendar and a capacity model, not a backlog graveyard.

| Cadence | Work |
| --- | --- |
| Continuous | security alerts, failed backups, SLO burn, dependency advisories |
| Weekly | incident actions, flaky tests, small debt, certificate/expiry review |
| Monthly | patch/minor upgrades, access review, capacity trend, restore sample |
| Quarterly | reliability review, EOL roadmap, dependency majors, DR exercise |
| Annually | architecture review, support policy, vendor contracts, test strategy |

Protect maintenance windows from feature pressure. Avoid Friday or peak-season
changes for high-risk work; define freeze exceptions and who can approve them.
Batch low-risk updates, but do not bundle unrelated high-risk changes into one
release. A maintenance window is not a substitute for a rollback plan.

## 12. Reliability reviews

A reliability review is a structured conversation about evidence, not a
dashboard walkthrough. Cover:

- SLOs and error budgets: are they met, and what consumed the budget?
- Top incidents and near misses since the last review; repeat causes.
- Capacity and growth: disk, connections, queues, latency headroom.
- Backup/restore and failover evidence: when was it last tested?
- Dependency and platform support dates.
- Toil and on-call load; alert quality and false pages.
- Change failure rate and rollback frequency.
- Open risk acceptances and expirations.
- One or two decisions with owners, dates and funding.

The output is a short record, not a slide deck. If nothing changes, the review
was theatre.

## 13. Change-risk analysis

Risk should determine the review and rollout, not the seniority of the author.

| Factor | Low | Medium | High |
| --- | --- | --- | --- |
| Blast radius | one internal user | one service/tenant cohort | all users or money/data |
| Reversibility | feature flag off | redeploy previous build | destructive migration, no rollback |
| Observability | covered by SLI/alerts | partial | blind or noisy |
| Test evidence | unit + integration | staging + load | production-like fault injection |
| Novelty | routine change | new dependency | new architecture or platform |
| Concurrency | single writer | bounded parallel | distributed race/consistency |
| Data | stateless | reversible schema | destructive or regulated data |
| Timing | normal | near peak | freeze/seasonal peak |

High-risk changes need a named owner, staged rollout, health criteria, abort
threshold, rollback rehearsal and a communication plan. Low-risk changes should
not be forced through the same ceremony; that teaches people to bypass it.

## 14. Metrics and the funding conversation

Use a small set of outcome metrics:

- change lead time and deployment frequency (delivery capacity);
- change failure rate and time to restore (quality and recovery);
- error-budget consumption and customer-impacting minutes;
- mean time to upgrade critical dependencies;
- percentage of supported runtimes and dependencies;
- restore-drill success and actual RTO;
- incident action-item closure rate and repeat-incident rate;
- maintenance capacity spent versus planned, and risk retired.

Do not reward ticket volume or lines changed. Reward reduced risk, faster safe
change and fewer repeat failures. When asking for funding, show the cost of
inaction: incidents, blocked features, audit findings, hiring difficulty and
vendor support loss.

## Failure cases

| Symptom | Likely cause | First check | Corrective action |
| --- | --- | --- | --- |
| Debt register grows, nothing paid | no capacity or no decision | funded hours, owners | reserve capacity; accept or schedule explicitly |
| Rewrite stalls for years | big-bang scope, no intermediate value | stage gates and shipped slices | re-plan into reversible stages |
| Deprecation misses deadline | consumers unknown or no migration path | call telemetry, SDK adoption | inventory consumers, extend with a dated plan |
| Unsupported runtime discovered late | no EOL tracking | dependency/SBOM report | contain, upgrade, add fitness function |
| Same incident repeats | actions unowned or symptom-only | postmortem actions | assign systemic fixes and verify |
| Architecture review blocks everything | manual governance, no risk tiers | review queue and criteria | automate fitness functions; tier by risk |
| Maintenance always deferred | no protected budget | planned vs actual | fund and publish maintenance capacity |
| Version promise broken | no compatibility tests | contract suite | add old-version tests and a support policy |
| Ownership gap after reorg | transfer omitted operations | runbook/access/backup evidence | assign owner and rehearse handover |

## Validation checklist

- [ ] Every production system has an owner, support date and runbook.
- [ ] Debt items have evidence, interest, remedy, owner and review date.
- [ ] Maintenance capacity is funded and protected, not aspirational.
- [ ] Fitness functions enforce the boundaries that matter and have waivers.
- [ ] Dependency EOL dates and advisories are tracked with an upgrade cadence.
- [ ] SBOM and licence obligations are generated for shipped artifacts.
- [ ] API deprecation has consumer telemetry, headers, guide and sunset date.
- [ ] Compatibility tests run against the oldest supported consumer/version.
- [ ] Modernisation stages each have value, a gate and a rollback.
- [ ] Backup restore and failover are rehearsed, not merely documented.
- [ ] Postmortem actions are owned, dated and reviewed for closure.
- [ ] Change risk determines rollout, review and rollback requirements.
- [ ] Reliability review produces decisions, not only observations.
- [ ] Metrics show risk retired, not just activity.

## Sources

- Martin Fowler, "TechnicalDebt": <https://martinfowler.com/bliki/TechnicalDebt.html>
- Semantic Versioning 2.0.0: <https://semver.org/>
- RFC 8594, "The Sunset HTTP Header Field": <https://www.rfc-editor.org/rfc/rfc8594.html>
- MDN, `Deprecation` header: <https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Deprecation>
- Keep a Changelog: <https://keepachangelog.com/en/1.1.0/>
- DORA four keys: <https://dora.dev/guides/dora-metrics-four-keys/>
- Google SRE Workbook, postmortem culture: <https://sre.google/workbook/postmortem-culture/>
- endoflife.date, lifecycle data index: <https://endoflife.date/>

## Related

- `references/engineering/repository/technical-debt.md` for the debt inventory method.
- `references/engineering/repository/legacy-modernization.md` for parity and cutover.
- `references/engineering/repository/api-evolution.md` for API contract mechanics.
- `references/engineering/repository/dependency-engineering.md` for graph and advisory
  analysis.
- `references/engineering/repository/observability-reliability.md` for SLOs and incidents.
- `templates/architecture-decision-record.md` for governance decisions.
