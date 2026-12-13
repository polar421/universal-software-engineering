---
title: "Technical debt as an engineering portfolio: inventory, interest and payoff"
topic: "engineering/repository/technical-debt"
scope: "How to inventory, score, prioritise and fund technical debt as a portfolio, with evidence-based interest, capacity budgets, a three-horizon roadmap and honest exit criteria"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://martinfowler.com/bliki/TechnicalDebt.html
  - https://martinfowler.com/bliki/TechnicalDebtQuadrant.html
  - https://agilealliance.org/glossary/technical-debt/
  - https://dora.dev/guides/dora-metrics-four-keys/
  - https://refactoring.com/catalog/
  - https://keepachangelog.com/en/1.1.0/
  - https://semver.org/
related:
  - references/engineering/architecture/advanced-modernization.md
  - references/engineering/method/repository-analysis.md
  - references/engineering/method/engineering-workflow.md
  - references/engineering/testing/testing.md
  - references/engineering/deployment/advanced-build-release.md
  - templates/implementation-plan.md
  - templates/architecture-decision-record.md
---

# Technical debt as an engineering portfolio

Technical debt is the future cost of a past decision that made today cheaper.
The definition matters because it separates debt from mere ugliness. A duplicated
helper that nobody changes costs almost nothing. A missing tenant predicate in a
shared query costs an incident. A framework two years past end-of-life costs
every security patch, every hire and every upgrade estimate. The first is a
preference; the second and third are debt.

This page treats debt as a portfolio: many items, limited capacity, different
interest rates and different risks. It does not repeat the code-level migration
mechanics in `references/engineering/architecture/advanced-modernization.md`; it covers how to decide what
to pay, when to leave debt alone, how to fund the work, and how to prove the
payoff without turning "technical debt" into a vague reason for a rewrite.

## Contents

- [When to use this page](#when-to-use-this-page)
- [When not to use this page](#when-not-to-use-this-page)
- [1. Define what counts as debt](#1-define-what-counts-as-debt)
- [2. A taxonomy that survives prioritisation](#2-a-taxonomy-that-survives-prioritisation)
- [3. Inventory: the minimum viable debt register](#3-inventory-the-minimum-viable-debt-register)
- [4. Scoring without false precision](#4-scoring-without-false-precision)
- [5. Prioritisation: pay, contain, replace, accept](#5-prioritisation-pay-contain-replace-accept)
- [6. Capacity and funding](#6-capacity-and-funding)
- [7. The three-horizon roadmap](#7-the-three-horizon-roadmap)
- [8. Metrics: leading and lagging](#8-metrics-leading-and-lagging)
- [9. Stakeholder communication](#9-stakeholder-communication)
- [10. When to leave debt alone](#10-when-to-leave-debt-alone)
- [11. Worked register: legacy billing service](#11-worked-register-legacy-billing-service)
- [12. Failure cases](#12-failure-cases)
- [13. Validation checklist](#13-validation-checklist)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Planning a quarter or a release and deciding how much capacity goes to
  maintenance.
- A codebase is slowing delivery, causing incidents, or blocking upgrades.
- Preparing a business case for modernisation or a platform investment.
- Deciding whether to fix, contain, replace or accept a problem found during
  feature work.
- Reviewing a proposed rewrite or "cleanup sprint" and testing whether it is
  justified.
- Setting engineering metrics that do not reward debt theatre.

## When not to use this page

- A single local defect. Fix it or record it; do not create a portfolio item.
- A stylistic preference with no measurable cost. Put it in a style guide or
  leave it.
- A decision that is cheap to reverse and affects one file. Decide in the review.
- An emergency. Stabilise first; debt analysis happens after the incident review.
- A codebase with no product owner and no change pressure. Inventory it only if
  someone will fund action.

## 1. Define what counts as debt

A useful debt item has three parts:

1. **A past decision or omission.** "We skipped the migration because the release
   was frozen." "We forked the library because the upstream fix was slow."
2. **A present or future cost.** Incidents, slower changes, security exposure,
   inability to upgrade, onboarding time, data risk.
3. **A plausible remedy.** Pay it down, contain it, replace it, or explicitly
   accept it.

If one of the three is missing, it is not yet a debt item. It may be a bug, a
preference, an unknown, or a decision that should simply be documented.

### Debt is not the same as bad code

| Observation | Debt? | Why |
| --- | --- | --- |
| A messy module nobody has changed in three years | Usually not | No interest is being paid; leave it unless it blocks work |
| A duplicated pricing rule changed in two places every quarter | Yes | Each change risks divergence and costs double work |
| A test suite that takes 50 minutes and is skipped locally | Yes | It changes behaviour: people stop running it |
| A dependency with an unpatched critical CVE | Yes, urgent | Security exposure and upgrade blockage |
| A missing abstraction that would make a hypothetical future feature easier | Usually not | Speculative; the future feature may never arrive |
| A documented workaround for an upstream bug | Yes, with a removal condition | It carries maintenance and upgrade risk |
| Dead code with no callers | Not debt; waste | Delete it if safe; do not "maintain" it |

Debt is contextual. The same code can be acceptable in a stable internal tool and
unacceptable in a payment path. Record the context, not only the code smell.

## 2. A taxonomy that survives prioritisation

Categories are useful only if they lead to different remedies and owners.

| Type | Examples | Typical remedy | Owner |
| --- | --- | --- | --- |
| Code/design | Duplicated rules, god objects, hidden coupling, missing seams | Refactor, extract, introduce boundary | Team owning the module |
| Test | Missing regression tests, flaky suite, mock-only coverage, slow feedback | Characterisation tests, contract tests, test data | Team + test owner |
| Dependency | Unmaintained package, version skew, licence conflict, native build | Upgrade, replace, vendor with policy, remove | Platform/security + team |
| Data | Unversioned schema, ambiguous ownership, no backfill, no retention | Migration, constraint, catalog, retention policy | Data owner + service owner |
| Infrastructure/build | Snowflake environment, unpinned toolchain, manual deploy, slow CI | Infrastructure as code, pins, pipeline, caching | Platform team |
| Operational | No metrics, noisy alerts, no runbook, unclear on-call | Observability, SLOs, runbooks, alert tuning | Service owner |
| Documentation | Stale setup steps, missing API contract, undocumented decisions | Rewrite from source, contract docs, ADR | Team |
| Organisational | Single expert, no review, unclear ownership, knowledge silo | Pairing, rotation, ownership map, docs | Engineering manager |

The type determines what evidence to collect and who can authorize the fix. A
dependency upgrade needs security and platform input; a missing tenant scope needs
the service owner and a security review; a slow test suite needs the team that
feels the delay.

## 3. Inventory: the minimum viable debt register

Keep the register in the repository or the team's tracker, not in a slide deck.
One row per item, with enough evidence that a new maintainer can act without
re-investigating.

| Field | Purpose | Example |
| --- | --- | --- |
| ID | Stable reference | `DEBT-014` |
| Title | One line, outcome-oriented | "Invoice reads bypass tenant scope" |
| Type | Taxonomy above | Code/security |
| Location | Files, service, table, pipeline | `src/invoice/repository.ts` |
| Cause | The past decision | Repository lookup by primary key only |
| Symptom/evidence | Observed cost, not opinion | Pentest finding; two-tenant test fails |
| Affected users/systems | Blast radius | All tenants; API, export, reporting |
| Impact (1-5) | Consequence if it bites | 5 (data exposure) |
| Frequency (1-5) | How often the area changes or fails | 4 (weekly changes) |
| Blast radius (1-5) | How far a failure spreads | 5 (all tenants) |
| Effort (1-13) | Engineer-days, including tests/rollout | 5 |
| Risk of change | What could break while fixing | Medium: shared read path |
| Interest | Cost already being paid | 2 incidents/quarter; slow reviews |
| Trend | Growing, stable, shrinking | Growing with new read endpoints |
| Owner | Accountable person/team | Billing team |
| Remedy | Pay, contain, replace, accept | Pay: scoped repository + tests |
| Decision/date | Explicit disposition | Approved for Q3; review 2026-09-30 |
| Dependencies | Blockers/sequencing | Requires reporting query rewrite |

Do not invent numbers where you have none. "Unknown; measure with X" is a valid
impact or frequency value and becomes the first task. A register full of
confidence without evidence is debt theatre.

### Evidence sources

- Incident reviews and support tickets (frequency, impact, time lost).
- Version-control history: how often the file/module changes; co-change with
  defects.
- CI data: duration, flake rate, skipped tests, queue time.
- Dependency and vulnerability scanners, licence inventory.
- Cloud/infra cost and capacity headroom.
- Onboarding notes and time-to-first-change.
- Code review comments repeated across changes.
- Migration/rollback drills and restore tests.

A debt item without at least one evidence source should be labelled a hypothesis,
not scheduled as fact.

## 4. Scoring without false precision

A simple score is a sorting aid, not a truth. Use it to make trade-offs visible,
then apply judgement for security, data loss and irreversible risk.

### Base score

```text
priority = (impact x frequency x blast_radius) / effort
```

All factors use a 1-5 scale; effort uses engineer-days (1, 2, 3, 5, 8, 13) to
avoid pretending that a 40-day task is "effort 4".

| Factor | 1 | 3 | 5 |
| --- | --- | --- | --- |
| Impact | Internal annoyance | User-visible degradation | Data loss, security breach, outage |
| Frequency | Rarely touched/fails | Monthly | Every change or every request |
| Blast radius | One function | One service/team | All tenants/systems/regions |
| Effort | <1 day | ~1 week | >1 month |

Example: impact 5, frequency 4, blast 5, effort 5 → `(5 x 4 x 5) / 5 = 20`.
A cosmetic cleanup with impact 1, frequency 1, blast 1, effort 3 → `0.33`.

### Adjustments

Apply these as explicit overrides, not hidden multipliers:

| Condition | Adjustment |
| --- | --- |
| Active security exposure | Move to the top regardless of score; contain first |
| Data loss or corruption risk | Top band; require backup/restore evidence |
| Blocks a supported platform or compliance requirement | Top band with a dated deadline |
| Interest is growing (new callers, new tenants) | Raise frequency/blast at the next review |
| Fix requires a risky migration | Split into containment + migration; do not let risk hide the item |
| Item is a prerequisite for other high-value work | Sequence first; record the dependency |

Bands are more honest than decimals:

| Band | Meaning | Planning |
| --- | --- | --- |
| Critical | Security, data loss, active outage risk, blocked compliance | Stop and contain; schedule now |
| High | Repeated incidents or blocks a roadmap item | Next planning cycle |
| Medium | Real cost, contained, workaround exists | Budgeted backlog |
| Low | Minor friction, stable | Opportunistic or accept |
| Not debt | Preference, dead code, speculative abstraction | Delete, style guide, or ignore |

### Interest, not only principal

Principal is the cost to fix. Interest is what you pay while it exists.

```text
monthly_interest = incident_hours x hourly_cost
                 + extra_change_hours x changes_per_month x hourly_cost
                 + risk_exposure (unquantified, but named)
```

Use a range, not a fake precise number. "Two incidents per quarter, each ~6
engineer-hours, plus ~2 extra hours per change on 8 changes/month" is enough to
compare against a 5-day fix. The point is to show that delay is not free.

## 5. Prioritisation: pay, contain, replace, accept

Every item gets an explicit disposition. "It's on the backlog" is not one.

| Disposition | Choose when | Evidence required | Exit criterion |
| --- | --- | --- | --- |
| Pay down | Interest is real, remedy is understood, capacity exists | Baseline, tests, rollback | Cost metric improves and stays improved |
| Contain | Fix is large/risky; exposure must drop now | Boundary, monitoring, owner | Risk bounded; migration scheduled |
| Replace | Component is unsupported or wrong at the boundary | Build-vs-buy, compatibility, cutover plan | Old path removed after parity |
| Accept | Cost is lower than fix; area is stable | Written rationale, review date | Re-reviewed on date or trigger |
| Delete | Code/data is unused | Reference search, retention check | Removed with backup/approval |

### Decision table for common cases

| Situation | Do this | Do not do this |
| --- | --- | --- |
| Critical CVE in a transitive dependency | Patch/override or remove the dependency; add a scanner gate | Wait for the quarterly upgrade |
| Missing tenant scope in one query | Fix the data-access boundary and all read paths | Hide the UI link |
| Slow test suite blocking feedback | Profile, parallelise, remove sleeps, split integration | Delete tests to make it fast |
| Framework end-of-life in 12 months | Plan a staged upgrade with parity harness | Big-bang rewrite in the last month |
| One expert owns a critical service | Pair, document, rotate, add runbooks | Declare "bus factor" and move on |
| Duplicated business rule in two services | Extract or define ownership; contract tests | Let both drift until reconciliation |
| Legacy module stable, no changes, no incidents | Accept and document; revisit on trigger | Rewrite because it is old |
| Dead feature flag/code | Verify no traffic, remove behind a flag | Keep it "just in case" forever |

## 6. Capacity and funding

Debt work loses to feature work unless it is funded explicitly. There are three
common models; choose one and make it visible.

| Model | Mechanism | Strength | Failure mode |
| --- | --- | --- | --- |
| Fixed allocation | 15-20% of each sprint/quarter reserved | Predictable, reduces starvation | Becomes a dumping ground or is silently borrowed |
| Dedicated rotation | One pair/team per cycle | Deep work, fewer context switches | Hero dependency; feature teams ignore their own debt |
| Pay-as-you-go | Every change pays a small toll in touched code | Local, low ceremony | Does not address cross-cutting/platform debt |
| Debt sprint | Periodic stop-the-world cleanup | Visible | Big-bang risk, unclear payoff, feature debt returns |

Most healthy teams combine a **fixed allocation for portfolio items** with
**pay-as-you-go for local debt**. The fixed allocation should be protected like a
feature commitment; if it is always borrowed, it is not a budget.

### Funding rules

- Fund outcomes, not "cleanup": "reduce invoice read risk" or "cut CI feedback
  from 40 to 10 minutes", not "refactor repository layer".
- Cap work in progress. Two or three debt items at a time, each with an owner.
- Include tests, rollout, monitoring and rollback in the estimate. A refactor
  without a verification budget is not funded.
- Do not mix a debt payoff with a feature release unless the dependency is
  explicit; mixed changes are hard to evaluate and revert.
- For platform work, name the consumers and the migration path. A new internal
  platform nobody adopts is debt with extra steps.
- Keep a small emergency reserve for security/compliance items.

## 7. The three-horizon roadmap

Debt portfolios fail when everything is scheduled "later". Separate horizons by
uncertainty and reversibility, not by ambition.

### Horizon 1 — 0-90 days: stop the bleeding

Focus: security, data safety, feedback speed, high-interest small items.

| Work | Example | Exit criterion |
| --- | --- | --- |
| Contain critical exposure | Add authorization scope; disable unsafe endpoint | Exploit path closed; monitoring proves no use |
| Make the baseline visible | CI runs on the supported matrix; flaky tests quarantined with owner | Green baseline with known exceptions |
| Fix high-frequency friction | Slow test subset, broken local setup, noisy alert | Measured time/alert reduction |
| Record decisions and owners | Register populated for critical/high items | Every critical item has an owner/date |
| Delete waste | Dead flags, unused dependencies, abandoned scripts | Removed with reference evidence |

Do not start a framework rewrite in Horizon 1. Stabilise first.

### Horizon 2 — 3-12 months: create seams and reduce interest

Focus: module boundaries, testability, dependency lifecycle, schema ownership.

| Work | Example | Exit criterion |
| --- | --- | --- |
| Introduce seams | Port/adapter around legacy billing or storage | Old and new paths selectable; parity tests |
| Upgrade dependencies in order | Runtime, build/test tooling, libraries | Supported versions; scanner clean |
| Expand/contract schema changes | Add new shape, dual-write, backfill | Old readers still work; rollback tested |
| Improve test architecture | Contract tests at boundaries; mutation testing on critical rules | Tests fail on injected defects |
| Observability for top failure modes | Request IDs, RED metrics, SLOs | Incident can be diagnosed from telemetry |

### Horizon 3 — 12-36 months: change the system

Focus: platform/framework migrations, data model, architecture, organisational
capability.

| Work | Example | Exit criterion |
| --- | --- | --- |
| Framework/runtime modernisation | End-of-life platform to supported stack | Parity, canary, old path removed on schedule |
| Data platform change | Engine/partitioning/ownership | Integrity, performance and restore proven |
| Architectural boundary | Monolith extraction or consolidation | Measured autonomy/reliability gain; no distributed mess |
| Knowledge resilience | Ownership rotation, runbooks, onboarding path | Bus factor reduced; onboarding time measured |

Horizon 3 items need a business case and an exit/rollback plan. Revisit them
quarterly; a horizon that never starts is a wish, not a roadmap.

## 8. Metrics: leading and lagging

Do not measure "lines cleaned" or "tickets closed". Measure the cost and risk the
portfolio is meant to reduce.

### Leading indicators (act on these)

| Metric | What it shows | Guardrail |
| --- | --- | --- |
| Critical/high debt items with owner and date | Whether the portfolio is managed | Do not reward closing items by re-labelling them low |
| Interest paid (incident hours + extra change time) | Cost of delay | Use ranges; avoid false precision |
| Change lead time for affected area | Friction | Segment by area, not only repo average |
| CI feedback time / flake rate | Feedback quality | Pair with test coverage/mutation, not speed alone |
| Dependency age / unsupported versions | Upgrade lag | Count security-relevant, not every patch |
| Vulnerability age (open critical/high) | Exposure | Include transitive and container layers |
| Test gap on critical paths | Regression risk | Measure contract coverage, not only line coverage |
| Onboarding time to first safe change | Knowledge debt | Survey + observed, not self-report alone |

### Lagging indicators (validate the bet)

- Change failure rate and mean time to restore (DORA four keys).
- Incident count/severity in the affected area.
- Delivery predictability and cycle time.
- Infrastructure cost per unit of work.
- Attrition/on-call burden in the owning team.
- Audit/compliance findings.

`dora.dev` publishes the four keys and their measurement caveats. Use them as
system health indicators, not individual performance targets. A team can improve
change failure rate by shipping less; pair it with lead time and throughput.

### Before/after discipline

Record the baseline before the payoff work and re-measure after a fixed window.
A refactor that "feels faster" without a measurement is a claim, not a result.
Use the same workload, environment and percentile; state what changed.

## 9. Stakeholder communication

Engineers experience debt as friction; stakeholders experience it as risk, cost,
delay or missed commitments. Translate.

### One-page memo structure

```text
Decision requested: fund <outcome> for <horizon>, <capacity>, owner <name>.
Current cost: <incidents/time/risk> with evidence.
Options:
  A. Contain: <scope, cost, residual risk>
  B. Pay down: <scope, cost, payoff, rollback>
  C. Replace/rewrite: <scope, cost, risk, time>
Recommendation: <option> because <evidence>.
What we will not do: <explicit non-goals>.
Success measure: <metric + baseline + target + date>.
Review date / stop condition: <date or trigger>.
```

Rules:

- Lead with the decision, not the technology.
- Quantify what can be quantified; name what cannot.
- Offer a containment option even when the right long-term answer is a rewrite.
- State the cost of doing nothing, including the risk of an incident.
- Do not use "technical debt" as a synonym for "work engineers prefer".
- Do not promise a rewrite will be faster/cheaper without a parity and rollout
  plan; most rewrites underestimate the compatibility surface.

## 10. When to leave debt alone

Not all debt should be paid. Leaving it is a valid decision when:

- The code is stable, rarely changed, and has no security/data exposure.
- The remedy costs more than the interest over the expected life of the system.
- The system is scheduled for replacement and containment is sufficient.
- The "debt" is a deliberate, documented trade-off with a removal condition.
- Fixing it would require a risky change without a verification seam.
- The item is cosmetic and the team has no shared style standard.

Record the acceptance and a review date or trigger (for example, "revisit if
monthly changes exceed two" or "when the vendor ends support"). Accepted debt
with an owner and a trigger is managed; ignored debt is not.

## 11. Worked register: legacy billing service

| ID | Item | Type | Impact | Freq | Blast | Effort | Score | Interest | Disposition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| DEBT-014 | Invoice reads bypass tenant scope | Code/security | 5 | 4 | 5 | 5 | 20 | Pentest finding; 2 incidents/qtr | Pay now (contain + fix) |
| DEBT-021 | Billing rules duplicated in API and worker | Code | 4 | 5 | 3 | 8 | 7.5 | ~3 extra h/change, 8 changes/mo | Pay in H2 after contract tests |
| DEBT-027 | Python 3.9 runtime unsupported | Dependency | 5 | 2 | 5 | 13 | 3.8 | Security patches unavailable | Fund H2 migration |
| DEBT-033 | CI takes 42 min; integration tests flaky | Test/build | 3 | 5 | 2 | 5 | 6 | Feedback delay; tests skipped locally | H1 profile + split |
| DEBT-041 | Invoice export reads primary DB directly | Data | 4 | 3 | 4 | 8 | 6 | Contention during month-end | Contain with read replica; H2 ownership |
| DEBT-052 | On-call runbook missing for queue backlog | Operational | 4 | 2 | 3 | 2 | 12 | 1 incident/qtr; 3 h diagnosis | H1 write runbook + alert |
| DEBT-063 | Old `invoices.name` column retained | Data | 2 | 1 | 2 | 3 | 1.3 | Confusing schema; no incidents | Accept until contract migration |
| DEBT-071 | Dead feature flag `new_pricing_v1` | Code | 1 | 1 | 1 | 1 | 1 | None; adds branches | Delete after traffic check |

Portfolio shape: one critical security item, two high-interest items, one
platform migration prerequisite, and two small cleanups. The total effort is
about 45 engineer-days, which is why it becomes a multi-horizon plan rather than
one "debt sprint".

### Sequencing

1. **Week 1:** contain DEBT-014 (scope reads; add two-tenant tests; monitor 404s).
2. **Weeks 2-4:** DEBT-052 runbook; DEBT-033 profile and split CI; delete DEBT-071.
3. **Quarter 2:** DEBT-021 contract tests, then extract billing rules; DEBT-041
   read replica and ownership decision.
4. **Quarters 2-3:** DEBT-027 runtime migration with parity harness and canary.
5. **After old readers drain:** DEBT-063 contract migration.

This order buys safety and feedback first, then removes duplication, then changes
the platform. It does not start with the most interesting rewrite.

## 12. Failure cases

| Symptom | Cause | Prevention |
| --- | --- | --- |
| Rewrite takes years and delivers less | Big-bang scope; compatibility underestimated | Strangler slices, parity harness, rollback; link `advanced/modernization.md` |
| Debt backlog grows but nothing changes | No funded capacity or owner | Fixed allocation; WIP limit; one owner per item |
| "Debt sprint" fixes cosmetics | Score driven by easy items | Score by interest/risk; require evidence |
| Marker comments become the register | No context, no cost, no owner | Convert only items with evidence and remedy; delete the rest |
| Metrics improve, incidents do not | Gaming (closing items, re-labelling) | Pair leading and lagging metrics; audit samples |
| Team refactors stable code nobody changes | Confusing ugliness with debt | Require change frequency/impact evidence |
| Dependency upgrade breaks production | No compatibility tests or staged rollout | Upgrade in order; canary; keep previous artifact |
| Security debt waits behind features | No severity override | Critical exposure stops feature work until contained |
| Fix creates a new outage | No seam, no rollback, mixed changes | Separate refactor/behaviour; expand/contract; tested restore |
| Stakeholders reject the case | Technology-first memo, no cost/options | Decision memo with risk, cost, options and non-goals |

## 13. Validation checklist

For the portfolio:

- [ ] Every item has a type, location, evidence, owner and disposition.
- [ ] Critical security/data items are contained, not merely listed.
- [ ] Scores use explicit factors; no unexplained precision or hidden multipliers.
- [ ] Interest is estimated from incidents/change friction, with ranges.
- [ ] Accepted items have a rationale and a review date/trigger.
- [ ] Funded capacity is protected and WIP is capped.
- [ ] Horizon 1 contains safety/feedback work, not a rewrite.
- [ ] Horizon 2/3 items have seams, parity and rollback plans.
- [ ] Leading and lagging metrics are defined with baselines and targets.
- [ ] The register is reviewed on a schedule; stale items are closed or re-scored.
- [ ] No item claims payoff without a before/after measurement.

For a single payoff change:

- [ ] The behaviour contract and baseline are recorded before refactoring.
- [ ] The change is split into reversible, independently verifiable steps.
- [ ] Tests prove the old behaviour survived (or the intended change).
- [ ] Rollback is tested, including data/schema if applicable.
- [ ] The metric that justified the work is measured afterwards.
- [ ] New debt created by the fix is recorded rather than hidden.

## Sources

- Martin Fowler, Technical Debt: https://martinfowler.com/bliki/TechnicalDebt.html
- Martin Fowler, Technical Debt Quadrant: https://martinfowler.com/bliki/TechnicalDebtQuadrant.html
- Agile Alliance, Technical Debt: https://agilealliance.org/glossary/technical-debt/
- DORA, Four Keys: https://dora.dev/guides/dora-metrics-four-keys/
- Refactoring catalog: https://refactoring.com/catalog/
- Keep a Changelog: https://keepachangelog.com/en/1.1.0/
- Semantic Versioning: https://semver.org/

## Related

- `references/engineering/architecture/advanced-modernization.md` — code-level seams, parity harnesses and
  migration mechanics once an item is funded.
- `references/engineering/repository/repository-analysis.md` — collecting the evidence a register needs.
- `references/engineering/method/engineering-workflow.md` — the task loop for paying an item.
- `references/engineering/testing/testing.md` — characterisation, contract and mutation tests
  that make payoff work safe.
- `references/engineering/deployment/advanced-build-release.md` — staged rollout and rollback.
- `templates/implementation-plan.md` — per-step plan for a funded item.
- `templates/architecture-decision-record.md` — recording costly-to-reverse
  decisions.
