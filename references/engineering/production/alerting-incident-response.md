---
title: "Alerting and incident response: from error budget to postmortem"
topic: "engineering/production/alerting-incident-response"
scope: "Turn SLIs and error budgets into actionable alerts, route and run an incident, diagnose from telemetry, and close the loop with a blameless postmortem"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://sre.google/workbook/alerting-on-slos/
  - https://sre.google/sre-book/postmortem-culture/
  - https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/
  - https://prometheus.io/docs/alerting/latest/alertmanager/
  - https://grafana.com/docs/grafana/latest/alerting/
  - https://response.pagerduty.com/
  - https://www.rfc-editor.org/rfc/rfc9110
related:
  - references/engineering/repository/observability-reliability.md
  - references/engineering/production/telemetry-stack.md
  - references/engineering/repository/ci-cd-release.md
  - templates/incident-review.md
---

# Alerting and incident response

An alert is a request for a human to act. An incident is an unplanned condition
that harms users or threatens to. A postmortem is the mechanism that converts
one incident into fewer future incidents. These are operational contracts, not
dashboards or documents: each has an owner, a trigger, a time bound and a
verification.

This page owns the **production alert path and incident execution**: Prometheus
rules and Alertmanager routing, dashboards used under pressure, incident roles
and communication, diagnosis from metrics/logs/traces, mitigation, timeline,
root-cause analysis and postmortem follow-through. The definitions of SLIs,
SLOs and error budgets, and the instrumentation contract behind them, are in
`references/engineering/repository/observability-reliability.md`; building and querying the
telemetry backends is in `references/engineering/production/telemetry-stack.md`. This page
does not repeat the signal schema or the collector pipeline.

## When to use this page

- A team has SLOs but pages on raw CPU, error counts or every deploy.
- Alerts fire too often, are ignored, or arrive after customers report the
  outage.
- Multiple alerts fire for one cause and the on-call cannot tell which matters.
- An incident needs a commander, a timeline, stakeholder updates and a clear
  mitigation path.
- A postmortem has narrative but no owned, verified actions.
- You need to distinguish a simulated incident exercise from a real production
  incident in an evaluation or report.

## Contents

[Workflow](#workflow) · [Symptoms](#1-alert-on-symptoms-not-causes) · [Burn rates](#2-burn-rate-alerts-and-rule-structure) · [Routing](#3-alertmanager-routing-and-inhibition) · [Grafana](#4-grafana-alerting-and-dashboard-design) · [Severity/roles](#5-incident-severity-roles-and-declaration) · [Communication](#6-communication-and-status-updates) · [Diagnosis](#7-diagnosis-from-metrics-logs-and-traces) · [Mitigation](#8-mitigation-before-root-cause) · [Timeline/RCA](#9-timeline-evidence-and-root-cause-analysis) · [Postmortems](#10-postmortems-and-action-quality) · [Simulated vs real](#11-simulated-incidents-versus-real-incidents) · [Failure cases](#failure-cases) · [Validation](#validation-checklist) · [Sources](#sources)

## Workflow

1. **Define the user-facing SLI and SLO.** Population, good event, window and
   consequence; write the query.
2. **Choose the response.** Page, urgent ticket, backlog ticket, dashboard or
   automation. If no action exists, do not page.
3. **Encode multi-window burn-rate rules.** Fast burn pages; slow burn creates a
   ticket. Add `for`, labels, annotations and a runbook URL.
4. **Route and inhibit.** Alertmanager sends to an owned receiver; inhibition
   suppresses downstream noise while the root alert is firing.
5. **Declare and assign.** Incident commander, operations lead, communications
   lead and scribe; severity based on user impact, not on how interesting the
   bug is.
6. **Stabilize.** Roll back, disable a flag, fail over, shed load or degrade;
   verify with the same SLI that detected the problem.
7. **Diagnose and record.** Timeline, impact, hypotheses, discriminating
   evidence, contributing conditions.
8. **Review and act.** Blameless postmortem with owned, dated, verified actions.

## 1. Alert on symptoms, not causes

Users experience latency, errors, missing data and incorrect results. They do
not experience high CPU, a full queue or a restarted pod. Those are causes and
early-warning indicators; they belong on dashboards or in tickets unless they
are known to precede user impact within the response window.

| Signal | Page? | Why |
| --- | --- | --- |
| Checkout error ratio burning the SLO budget | yes | Users cannot complete a critical action |
| p95 latency above the SLO threshold for 10 minutes | yes | The latency promise is broken |
| Queue age growing and projected to breach freshness SLO | yes, if user-visible | Delayed work is a user outcome |
| CPU at 85% but latency and errors normal | no | Capacity headroom, not current harm |
| One pod restarted | no | Self-healing event; investigate if repeated |
| Certificate expires in 30 days | ticket | Actionable but not urgent |
| Disk will fill in 6 hours | page or urgent ticket | Imminent write failure |
| A single retry occurred | no | Expected transient behavior |

A page that fires for a cause without a user symptom teaches on-call to ignore
pages. A page that fires only after the SLO is exhausted detects too late; the
art is to alert on the rate of budget consumption with enough lead time to act.

## 2. Burn-rate alerts and rule structure

For a 30-day SLO, 1% error budget is about 43 minutes of complete outage. Burn
rate is the observed bad-event ratio divided by the budget ratio. A burn rate of
14.4x consumes 2% of the monthly budget in one hour.

A common multi-window policy:

| Severity | Long window | Short window | Burn rate | Budget consumed | Response |
| --- | --- | --- | --- | --- | --- |
| Page | 1h | 5m | 14.4x | 2% in 1h | Immediate |
| Page/ticket | 6h | 30m | 6x | 5% in 6h | Urgent |
| Ticket | 3d | 6h | 1x | 10% in 3d | Planned |
| Dashboard | 30d | — | — | Trend | Review |

The short window confirms the problem is still active; requiring both windows
reduces flapping. Exact multipliers depend on the SLO window and the team's
response capability. Record the arithmetic in the runbook so the alert can be
reviewed rather than trusted as magic.

Prometheus rule file:

```yaml
groups:
  - name: checkout-slo
    interval: 30s
    rules:
      - record: checkout:request_error_ratio5m
        expr: |
          sum(rate(http_requests_total{job="checkout-api",status=~"5.."}[5m]))
          /
          sum(rate(http_requests_total{job="checkout-api"}[5m]))

      - alert: CheckoutErrorBudgetBurnFast
        expr: |
          checkout:request_error_ratio5m > (14.4 * 0.001)
          and
          checkout:request_error_ratio1h > (14.4 * 0.001)
        for: 2m
        labels:
          severity: page
          service: checkout-api
          slo: availability
        annotations:
          summary: "Checkout is burning its 99.9% error budget at >14.4x"
          description: "Error ratio is {{ $value | humanizePercentage }}; users are failing checkout."
          runbook_url: "https://runbooks.example/checkout/error-budget"
```

Rules:

1. **Use a ratio, not a raw error count.** A count threshold fires on traffic
   growth and stays silent on a low-traffic total outage.
2. **Use `rate()` over a window longer than the scrape interval.** A one-scrape
   window is noise.
3. **Guard against an empty denominator.** `sum(rate(...))` with no traffic
   produces no series; use `absent()`/`vector(0)` deliberately and alert on
   missing telemetry separately. Do not turn "no data" into "healthy".
4. **Keep `for` short enough to act, long enough to suppress a single spike.**
5. **Put the service, SLO, severity and runbook in labels/annotations.** The
   alert payload is the first diagnostic document.
6. **Recording rules make pages cheap and consistent.** Precompute the ratio so
   the alert and dashboard use the same definition.
7. **Test the rule with `promtool check rules` and a unit test.** A syntactically
   valid expression can still compare the wrong labels.

A missing-data alert is separate:

```yaml
- alert: CheckoutMetricsMissing
  expr: absent(up{job="checkout-api"} == 1)
  for: 5m
  labels:
    severity: ticket
  annotations:
    summary: "No healthy checkout scrape target"
```

Whether missing metrics should page depends on whether another symptom alert
would catch the outage. Do not page twice for the same condition.

## 3. Alertmanager routing and inhibition

Prometheus evaluates rules; Alertmanager groups, deduplicates, routes, inhibits
and silences. A page path is incomplete until a receiver actually receives a
test alert.

```yaml
route:
  receiver: team-default
  group_by: [alertname, service, environment]
  group_wait: 30s
  group_interval: 5m
  repeat_interval: 4h
  routes:
    - matchers: [severity="page"]
      receiver: primary-oncall
      continue: false
    - matchers: [severity="ticket"]
      receiver: team-tickets

receivers:
  - name: team-default
    webhook_configs:
      - url: http://alert-sink:8080/alerts
  - name: primary-oncall
    webhook_configs:
      - url: http://alert-sink:8080/page
        send_resolved: true
  - name: team-tickets
    webhook_configs:
      - url: http://alert-sink:8080/ticket

inhibit_rules:
  - source_matchers: [severity="page"]
    target_matchers: [severity="ticket"]
    equal: [service, environment]
```

Design decisions:

- **Group by cause, not by every label.** Grouping by `instance` creates one
  page per replica for a service-wide failure.
- **`group_wait`** batches related alerts; too long delays the first page, too
  short creates a burst.
- **`repeat_interval`** is a reminder cadence, not a detection interval. Do not
  repeat every minute.
- **Inhibition** suppresses a downstream ticket when a page for the same service
  is already firing. It must not suppress the only page.
- **Silences** need an owner, reason and expiry. A permanent silence is an
  unowned outage.
- **Secrets** for receivers come from the platform secret store, not the
  committed config. Webhook URLs can contain tokens.
- **High availability** of Alertmanager is a cluster with gossip; two independent
  instances can send duplicate pages. Test failover if pages are business-critical.

A test alert should be sent through the same route as a real one, with a unique
label, and the receiver should confirm receipt. Checking `amtool config routes
test` proves routing logic, not delivery.

## 4. Grafana alerting and dashboard design

Grafana can evaluate alert rules and send notifications, or it can display
Prometheus/Alertmanager state. Choose one evaluation path per alert to avoid two
independent pages for the same condition.

If Grafana owns evaluation:

- provision contact points, notification policies and alert rules as code;
- set `no_data_state` and `exec_err_state` deliberately (usually `NoData` or
  `Alerting`, never silently `OK`);
- link each rule to a dashboard panel and runbook;
- test a firing and a resolved notification, not only the rule's query;
- keep secrets in Grafana's secret store, not in dashboard JSON.

A service dashboard used during an incident should answer, in order:

1. **Are users affected?** Error ratio, latency attainment, throughput.
2. **Which surface?** Route, operation, tenant class, region, version.
3. **When did it start?** Deploy annotations and change markers.
4. **What changed?** Version, configuration, dependency, traffic.
5. **Where is the bottleneck?** Saturation, dependency latency, queue age.
6. **Is it recovering?** The same SLI over a short window.

Avoid a wall of host metrics at the top. Host CPU is useful after the user
impact is established; it is not the first question. Put the SLI row above the
infrastructure row, and link each panel to logs/traces filtered to the same
service, route and time range.

Dashboards are read under stress. Use consistent units, fixed color thresholds,
and a time picker that defaults to the incident window rather than "last 6
hours" with no context. A dashboard that requires the on-call to know a PromQL
label scheme is a runbook gap.

## 5. Incident severity, roles and declaration

Severity is about user and business impact, not technical novelty.

| Severity | Definition | Examples | Response |
| --- | --- | --- | --- |
| SEV1 | Critical user-facing outage or data/security risk | Checkout down, cross-tenant data exposed | Page immediately, exec/legal as needed |
| SEV2 | Major degradation or critical function impaired | Elevated errors, p95 3x SLO, one region down | Page, incident channel, regular updates |
| SEV3 | Limited impact or workaround exists | One route degraded, non-critical job delayed | Urgent ticket/team response |

Declare early. It is cheaper to downgrade an incident than to discover after an
hour that nobody was coordinating. A declaration should state: severity,
affected surface, start time, incident commander and current hypothesis.

Minimum roles for a significant incident:

| Role | Responsibility | May be combined? |
| --- | --- | --- |
| Incident commander (IC) | Owns priorities, decisions and the incident process | Yes, in a small team; not with deep debugging |
| Operations lead | Runs technical investigation and mitigation | Yes, if IC is separate |
| Communications lead | Status page, stakeholders, support | Often combined with scribe in small teams |
| Scribe | Timeline, decisions, owners, follow-ups | Yes, but not with IC during a fast incident |

The IC does not have to be the most senior engineer. The IC keeps the response
coherent, asks for impact estimates, prevents parallel uncoordinated changes and
ensures someone is communicating. A senior engineer debugging alone is not an
incident command structure.

## 6. Communication and status updates

Communication is part of mitigation: it prevents duplicate work, customer
support surprises and unnecessary escalation.

An initial update should answer:

- What is affected, for whom, and since when?
- What is the current severity and who is coordinating?
- What are users experiencing, in plain language?
- What is the next update time?
- What should support/stakeholders do or not do?

Cadence depends on severity: SEV1 every 15–30 minutes, SEV2 every 30–60
minutes, or sooner at a meaningful change. An update with no new information is
still useful if it says "still investigating; next update at 14:30 UTC." Do not
promise a fix time you cannot support.

Keep an internal timeline and an external status message separate. Internal
notes can contain hypotheses and customer identifiers; the status page should
not. Never publish another customer's data, an exploit detail or an unverified
root cause.

## 7. Diagnosis from metrics, logs and traces

Start with impact, then narrow by time and surface.

1. **Confirm the symptom.** Query the same SLI that triggered the alert; check
   the denominator and traffic volume.
2. **Localize.** Break down by route, version, region, tenant class, dependency
   and status. A global average can hide one failing route.
3. **Correlate with change.** Compare the start time to deploys, feature flags,
   configuration, schema migrations and dependency releases.
4. **Check saturation.** Pool, queue, thread, connection, disk and memory
   headroom; a latency rise with no error rise is often saturation.
5. **Follow one failing request.** Use the trace to find the slow/error span,
   then the correlated logs for the exact error and request context.
6. **Check the dependency.** Timeouts, retries, circuit state, DNS, TLS,
   certificate, rate limits and upstream status.
7. **Check data and configuration.** A bad row, a missing migration, a wrong
   limit or a stale cache can look like a code defect.
8. **Record discriminating evidence.** For each hypothesis, note what confirmed
   or falsified it.

Useful first queries:

```promql
# Error ratio by route
sum by (route) (rate(http_requests_total{status=~"5.."}[5m]))
/
sum by (route) (rate(http_requests_total[5m]))

# p95 latency by version (histogram buckets)
histogram_quantile(0.95,
  sum by (le, version) (rate(http_request_duration_seconds_bucket[5m])))

# Saturation: pool waiters and queue age
pg_pool_waiting_requests
max by (queue) (queue_oldest_message_age_seconds)
```

```logql
{service_name="checkout-api"} |= "error" | json | status >= 500
{service_name="checkout-api"} | json | trace_id="4bf92f3577b34da6a3ce929d0e0e4736"
```

Do not equate correlation with cause. A deploy immediately before an incident
is a strong lead, but a dependency outage, traffic spike or data change can
coincide. Check whether rollback or flag-off changes the symptom; that is a
causal experiment, not proof of the original defect.

Preserve evidence before retention deletes it: export the relevant metric range,
log lines, trace IDs and deploy metadata into the incident record. Do not paste
secrets or personal data into the ticket.

## 8. Mitigation before root cause

The first goal is to restore the user promise. Acceptable mitigations include:

| Mitigation | Use when | Risk |
| --- | --- | --- |
| Roll back the last deploy | Change-correlated regression | Schema/config compatibility |
| Disable a feature flag | New path is faulty | Flag may be stale or shared |
| Fail over region/zone | Localized infrastructure failure | Capacity and data consistency |
| Shed or rate-limit load | Overload is the cause | Some users still fail; fairness |
| Degrade non-critical features | Protect the critical path | Product behavior changes |
| Increase pool/capacity | Saturation with headroom | Masks a leak; cost |
| Restart a process | Deadlock/leak with safe restart | Data loss if state is in memory |
| Roll forward a fix | Fix is ready and lower risk than rollback | Needs the same verification |

Every mitigation needs a verification: the SLI returns to baseline, the error
rate falls, the queue drains, or the synthetic probe succeeds. A green pod is
not recovery. Record the exact action and timestamp; a later reviewer must be
able to tell what changed the curve.

Do not perform a risky migration or destructive repair during the acute phase
unless it is the only way to stop harm. Stabilize first, then fix the cause with
a tested change.

## 9. Timeline evidence and root-cause analysis

A timeline is the backbone of the review. Use UTC and one clock.

| Time (UTC) | Actor | Observation/action | Evidence |
| --- | --- | --- | --- |
| 14:02:10 | monitoring | Error-budget page fired | Alert ID, query |
| 14:04:30 | IC | Declared SEV2, checkout affected | Incident channel |
| 14:07:15 | ops | Deploy 42 correlated with error start | Deploy record |
| 14:12:40 | ops | Rolled back to digest 41 | Deployment log |
| 14:18:05 | IC | Error ratio below 1%, recovery confirmed | Prometheus snapshot |

Root-cause analysis is not "the deploy." Ask:

- **Trigger:** what event started the failure? (a config change, traffic shift,
  dependency release)
- **Defect:** what was wrong in the code, data, configuration or design?
- **Exposure:** why did it reach users? (missing test, canary, validation,
  rollout gate)
- **Detection:** why was it not caught earlier? (alert gap, dashboard blind spot)
- **Response:** what made mitigation slower? (no rollback, unclear ownership)
- **Contributing conditions:** what made impact worse? (retry storm, no timeout,
  shared pool)

Five whys can help but often produces a single linear story for a systemic
failure. Prefer a causal graph with contributing factors and counterfactuals:
"if the timeout had been set, would the pool have saturated?" Record uncertainty;
do not invent a neat root cause to close the review.

## 10. Postmortems and action quality

A blameless postmortem assumes people acted in good faith with the information
they had. It still identifies decisions, incentives and system conditions that
should change.

Minimum sections:

```text
Summary          customer-readable, one paragraph
Impact           users, duration, operations, data/security effects
Detection        how and when; what delayed detection
Timeline         UTC observations and actions
Contributing     trigger, defect, exposure, detection and response gaps
What went well   specific behaviours to preserve
What was hard    tooling, ownership, communication gaps
Actions          owner, due date, verification, priority
```

An action is only useful if it changes a future outcome:

| Weak action | Stronger action |
| --- | --- |
| "Be more careful" | Add a regression test for the exact bad input |
| "Improve monitoring" | Add an SLI alert with a tested threshold and runbook |
| "Fix the bug" | Patch, backport to supported lines, verify the exploit path |
| "Document rollback" | Rehearse rollback in staging and record the time |
| "Review deploys" | Add a canary gate with automatic abort on the SLI |

Separate **prevent**, **detect** and **mitigate** actions. A detection action does
not prevent recurrence. Track actions in the normal backlog with an owner and a
date; review aging actions monthly. If the team accepts the risk instead of
fixing it, record that decision explicitly.

## 11. Simulated incidents versus real incidents

Exercises are valuable, but they are not production incidents.

| Evidence | Exercise | Real incident |
| --- | --- | --- |
| Fault injection | Controlled, known blast radius | Unknown cause and scope |
| Participants | Often know it is a drill | Real customer and business pressure |
| Data | Synthetic or staging | Real user data and legal exposure |
| Alert path | May use a test receiver | Real pager, escalation and status page |
| Recovery | Scripted rollback | May require an improvised mitigation |
| Postmortem | Learning exercise | Accountable actions and external reporting |

A game day can prove that the pager route works, the runbook is usable and the
team can find the dashboard. It cannot prove production resilience at real
traffic, multi-tenant scale or regulatory impact. Label the evidence
accordingly. If a report says "incident response tested," specify whether it was
a drill, a staging fault injection or a real production event.

## Failure cases

| Failure | Symptom | Root cause | Correction |
| --- | --- | --- | --- |
| Alert on raw errors | Pages during traffic spikes, silence at low traffic | Count threshold instead of ratio | SLO burn-rate ratio |
| Alert on cause only | Users report outage before page | No symptom SLI | Page on user-facing error/latency |
| Missing-data treated as healthy | Outage invisible when scrape dies | `absent()` not handled | Separate missing-telemetry alert |
| Alert storm | Dozens of pages for one cause | No grouping/inhibition | Group by service; inhibit downstream |
| Permanent silence | Real outage suppressed | No expiry/owner | Time-bounded silence with review |
| Postmortem has no actions | Same failure recurs | Narrative-only review | Owned, dated, verified actions |
| Simulated incident called real | Overstated operational readiness | Evidence conflated | Label drill/staging/real separately |

## Validation checklist

- [ ] Each page maps to a user-facing SLI and an action.
- [ ] Alert expressions use ratios/burn rates and have a tested `for` window.
- [ ] `absent()`/no-data behavior is deliberate and does not report healthy.
- [ ] Rules pass `promtool check rules` and a rule unit test.
- [ ] Alertmanager routes, grouping, inhibition and silences are reviewed.
- [ ] Diagnosis queries for metrics, logs and traces are in the runbook.
- [ ] Mitigation options and their verification are known before an incident.
- [ ] Timeline uses UTC and preserves evidence.
- [ ] Postmortem actions have owners, dates and verification.
- [ ] Reports distinguish drills and staging tests from real incidents.

## Sources

- Google SRE Workbook, alerting on SLOs: multi-window, multi-burn-rate alerts.
  <https://sre.google/workbook/alerting-on-slos/>
- Google SRE Book, postmortem culture: blameless review and learning.
  <https://sre.google/sre-book/postmortem-culture/>
- Prometheus alerting rules: rule files, `for`, labels and annotations.
  <https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/>
- Prometheus Alertmanager: routing, grouping, inhibition and silences.
  <https://prometheus.io/docs/alerting/latest/alertmanager/>
- Grafana alerting: alert rules, contact points and notification policies.
  <https://grafana.com/docs/grafana/latest/alerting/>
- PagerDuty incident response documentation: roles, severity and communication.
  <https://response.pagerduty.com/>
- RFC 9110, HTTP semantics: status codes used in error-ratio SLIs.
  <https://www.rfc-editor.org/rfc/rfc9110>
