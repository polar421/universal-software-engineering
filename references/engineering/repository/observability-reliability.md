---
title: "Observability and reliability: telemetry, SLOs and incident evidence"
topic: "engineering/repository/observability-reliability"
scope: "Instrument a repository so logs, metrics and traces answer operational questions, then use SLIs, error budgets, alerts and postmortems to run it"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://opentelemetry.io/docs/concepts/signals/
  - https://www.w3.org/TR/trace-context/
  - https://prometheus.io/docs/practices/naming/
  - https://sre.google/workbook/alerting-on-slos/
  - https://sre.google/sre-book/postmortem-culture/
  - https://opentelemetry.io/docs/concepts/semantic-conventions/
  - https://www.rfc-editor.org/rfc/rfc9110
related:
  - references/application-types/backend-services/distributed-systems.md
  - references/engineering/debugging/advanced-debugging.md
  - references/engineering/security/quality-security.md
  - labs/observability/README.md
---

# Observability and reliability

Observability is the ability to answer a question about a running system from
its outputs without changing the code and redeploying. Reliability is the
ability to keep the promises that matter while the system is imperfect. They are
connected by evidence: a log line, a metric series, a trace span and an error
budget are only useful if they shorten the path from "something is wrong" to
"here is the cause and the blast radius".

This page owns the **operational contract around telemetry**: what to emit, how
to join signals, how to define an SLI and alert on it, how to investigate an
incident and how to test reliability before users do. The distributed-systems
failure mechanics — retries, idempotency, leases, outbox — are in
`references/application-types/backend-services/distributed-systems.md`; low-level defect diagnosis is in
`references/engineering/debugging/advanced-debugging.md`. Do not repeat those patterns here; instrument
them.

## When to use this page

- A service has logs but nobody can find the request that failed.
- A dashboard exists but the team cannot tell whether users are affected.
- An alert fires repeatedly without an action, or an outage is discovered by a
  customer before an alert fires.
- A repository is adding a new endpoint, worker or dependency that introduces a
  new failure mode.
- An incident review needs a timeline, contributing factors and tracked actions.
- A reliability claim ("three nines") needs a measurement window and an error
  budget, not a slogan.

## When not to use this page

- The system is not yet correct. Fix correctness before optimising detection.
- The question is why a single process crashed; use a debugger and core dump
  first, then add the telemetry that would have shortened the search.
- The task is only to add a log line with no schema, retention or privacy
  decision. That is still a small reliability change; use the schema section.
- The organisation has no owner for alerts. Adding more alerts will not create
  one; start with a service ownership and escalation decision.

## Contents

- [Workflow](#workflow)
- [1. Start from questions, not signals](#1-start-from-questions-not-signals)
- [2. The three signals and their jobs](#2-the-three-signals-and-their-jobs)
- [3. Structured logs and redaction](#3-structured-logs-and-redaction)
- [4. Metrics, labels and cardinality](#4-metrics-labels-and-cardinality)
- [5. Traces and context propagation](#5-traces-and-context-propagation)
- [6. SLIs, SLOs and error budgets](#6-slis-slos-and-error-budgets)
- [7. Alerting that deserves a human](#7-alerting-that-deserves-a-human)
- [8. Health, readiness and dependency state](#8-health-readiness-and-dependency-state)
- [9. Incident investigation](#9-incident-investigation)
- [10. Reliability testing](#10-reliability-testing)
- [11. Worked example: a real lab](#11-worked-example-a-real-lab)
- [12. Postmortems and follow-through](#12-postmortems-and-follow-through)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)

## Workflow

1. **Write the operational questions.** Who needs to know what, during which
   failure, and what action follows?
2. **Define the user-facing SLI and SLO.** Population, good event, threshold and
   window; link it to a consequence.
3. **Design the telemetry contract.** Log schema, metric names and labels, span
   boundaries, join keys and redaction rules.
4. **Instrument at boundaries.** Ingress, egress, dependencies, jobs and state
   transitions; propagate context through HTTP and queues.
5. **Add health and readiness.** Separate local liveness from bounded serving
   readiness and dependency state.
6. **Alert on budget burn.** Page only for sustained user impact; attach a
   runbook, owner and escalation path.
7. **Test the failure path.** Fault injection, load, soak and a restore drill;
   verify detection and recovery, not just the happy path.
8. **Investigate and learn.** Timeline, impact, hypotheses, mitigation, cause,
   tracked actions; distinguish detection, mitigation and prevention.

## 1. Start from questions, not signals

Before adding instrumentation, write the questions an operator will ask:

| Situation | Question | Signal that can answer it |
| --- | --- | --- |
| A user reports a failed checkout | Which request, and where did it fail? | request ID + trace + error log |
| Latency rises after a deploy | Which route, version and dependency? | histogram by route, version, upstream |
| A queue backs up | Is production slower or consumption stalled? | queue depth, age, consume rate |
| A dependency is down | Is the service failing or degrading? | dependency latency/errors, circuit state |
| Capacity planning | When will we exhaust the current pool? | saturation and headroom series |
| Billing dispute | What exactly happened to this account? | immutable audit event with correlation ID |

If no question requires a signal, do not add it. Every field, label and span
has a cost: storage, cardinality, CPU, privacy exposure and the attention of the
person reading the dashboard. Instrumentation that is never queried becomes
noise that makes the useful signal harder to find.

Prefer a small number of high-quality signals at boundaries:

- ingress and egress of the service;
- every external dependency call;
- every background job attempt and retry;
- every state transition that changes money, access or data ownership;
- every rejected request, with a stable reason code.

## 2. The three signals and their jobs

| Signal | Strength | Weakness | Use it for |
| --- | --- | --- | --- |
| Logs | high detail, arbitrary context | expensive at volume, schema drift | discrete events, errors, audit |
| Metrics | cheap aggregation, alerting | no per-request detail | rates, latency distributions, saturation |
| Traces | causal path across components | sampling, storage cost | latency attribution, dependency joins |

They are complements, not alternatives. A metric says the error rate rose; a
trace shows which dependency and route; a log carries the exact error and the
request ID. Design the join keys deliberately: `trace_id`, `request_id`,
`span_id`, `service`, `version`, `route`, `tenant` (only if cardinality and
privacy allow it).

Do not put a user ID, email, token or raw request body in a metric label. Do not
put high-cardinality values in logs unless retention and access are designed for
them. The security page's logging guidance applies:
`references/engineering/security/quality-security.md`.

## 3. Structured logs and redaction

A log record should be machine-queryable, not a sentence assembled by string
concatenation. A stable schema makes alerts, joins and retention policies
possible.

| Field | Type | Required | Notes |
| --- | --- | --- | --- |
| `timestamp` | RFC 3339 UTC | yes | include milliseconds; do not log local time only |
| `level` | enum | yes | debug/info/warn/error; not free text |
| `service` | string | yes | stable service name |
| `version` | string | yes | deployed artifact identity |
| `environment` | string | yes | production/staging/development |
| `request_id` | string | at ingress | generated if absent; propagated |
| `trace_id` | hex string | when tracing | W3C 32-hex lowercase |
| `span_id` | hex string | when tracing | W3C 16-hex lowercase |
| `route` | string | for HTTP | templated path, not raw URL |
| `status` | integer | for HTTP | final status code |
| `duration_ms` | number | for completed work | monotonic clock |
| `error.code` | string | on failure | stable, low-cardinality reason |
| `error.message` | string | on failure | no secrets or personal data |
| `event` | string | yes | stable event name, not prose |

Rules that prevent most log incidents:

1. **Redact at the producer.** Authorization headers, cookies, passwords,
   tokens, private keys, full card numbers and sensitive query parameters must
   never reach the serializer. A downstream scrubber is a second chance, not the
   primary control.
2. **Bound field size.** Truncate user-controlled strings; do not log an entire
   request body by default.
3. **Use one serializer.** A JSON encoder with a schema, not ad-hoc `%s` calls
   scattered through the codebase.
4. **Separate audit from diagnostics.** Audit events have different retention,
   access and integrity requirements. Do not bury them in debug logs.
5. **Log outcomes, not just starts.** A "starting job" line without a terminal
   state is an incomplete event.
6. **Keep a stable error code.** Humans read the message; machines route on the
   code. Changing a code is a compatibility change.

Sampling logs is acceptable for high-volume debug/info events, but not for
errors, security events or audit records unless the sampling decision is
documented and preserves all failures. If sampling, include the sampling rate so
counts can be interpreted.

## 4. Metrics, labels and cardinality

A metric is a name, a type, a unit and a set of labels. Treat that surface as an
API.

| Type | Use | Example |
| --- | --- | --- |
| Counter | monotonically increasing events | `http_requests_total` |
| Gauge | current value that can go up or down | `queue_depth` |
| Histogram | distribution with buckets | `http_request_duration_seconds` |
| Summary | client-side quantiles | rarely appropriate for aggregation |

Naming conventions:

- include the unit in the name (`_seconds`, `_bytes`, `_total`);
- use a base unit (seconds, bytes), not milliseconds in one metric and seconds
  in another;
- use `_total` for counters;
- keep label values bounded and documented;
- avoid putting the environment, region or version in the metric name; use a
  label so queries can aggregate.

Cardinality is the main operational risk. A label with 100,000 distinct values
creates 100,000 series per metric, per scrape target. High-cardinality labels
include user IDs, raw URLs, email addresses, error messages, IP addresses and
request bodies. Use route templates, status classes and stable error codes
instead.

| Label | Safe? | Why |
| --- | --- | --- |
| `route="/orders/{id}"` | yes | bounded by route table |
| `status="503"` | yes | small enum |
| `method="GET"` | yes | small enum |
| `user_id="12345"` | no | unbounded, privacy risk |
| `url="/orders/12345?token=..."` | no | unbounded and leaks secrets |
| `error="timeout after 30s"` | usually no | message text varies; use a code |

Histograms need bucket design. Default buckets that are too coarse hide the SLO
boundary; buckets that are too fine cost memory. Put explicit buckets around the
latency target (for example 50, 100, 200, 300, 500, 1000 ms) and record the
unit in the metric name. Do not average percentiles; aggregate histograms or
compute quantiles from raw observations.

## 5. Traces and context propagation

A trace is a tree of spans. Each span records an operation, its start and end,
its status and attributes. The minimum useful span set for a request is:

```text
ingress span (route, method, status)
  ├── auth span (decision, not token)
  ├── database span (operation, table, rows, status)
  ├── dependency span (host class, operation, status)
  └── publish span (topic, message class, status)
```

Propagation is the part that usually breaks. Use W3C Trace Context:

```text
traceparent: 00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01
             version-trace_id-span_id-flags
```

Validate the header at the boundary. If it is missing or malformed, start a new
trace and record that decision; do not crash, and do not silently accept an
invalid ID into storage. Propagate the context through HTTP headers, message
attributes and job payloads. A background job that starts a new trace per retry
is easier to operate than one that reuses a stale parent from hours ago; record
the enqueue trace as a link if your tracer supports it.

Sampling policy:

- head sampling at ingress is cheap but can miss rare failures;
- tail sampling can keep all errors and slow traces, at the cost of buffering;
- always preserve traces for failed and unusually slow requests where possible;
- record the sampling decision and rate; do not present sampled counts as exact.

Trace attributes must follow the same privacy rules as logs. Do not attach raw
SQL with parameters, authorization headers or full URLs containing tokens. Use
parameterized operation names and bounded status codes.

## 6. SLIs, SLOs and error budgets

An SLI is a measured ratio over a window. An SLO is the target for that ratio. An
error budget is the amount of failure the target permits.

```text
SLI (availability) = good requests / valid requests
SLI (latency)      = requests faster than threshold / valid requests
SLO                = 99.9% over 30 days
Error budget       = 1 - 0.999 = 0.001 = 43m 12s of full outage
Burn rate          = observed error rate / budget rate
```

Define "good" and "valid" precisely:

| Choice | Example | Why it matters |
| --- | --- | --- |
| Population | all requests, or only authenticated checkout? | broad SLIs hide critical-path pain |
| Good event | status < 500, or status < 400? | client errors are not server failures |
| Latency threshold | 300 ms at p95, or 500 ms at p99? | p50 can look healthy while users suffer |
| Window | rolling 28 days, calendar month? | budget resets change behaviour |
| Exclusions | planned maintenance, load tests? | unrecorded exclusions become fiction |

A latency SLO should use a threshold that users feel, not an arbitrary average.
If 5% of requests take 2 seconds, the mean may still look acceptable. Use a
histogram and compute the fraction below the threshold; do not average
percentiles.

Error budgets change priorities. If the budget is exhausted, reliability work
takes precedence over new features until the burn rate is under control. That
policy only works if the budget is visible and the calculation is trusted. Put
the query and the window in the runbook, not only in a dashboard.

## 7. Alerting that deserves a human

An alert is a request for action. If no action exists, it is a dashboard or a
ticket, not a page.

| Condition | Response | Channel |
| --- | --- | --- |
| SLO burn rate high and sustained | page: users are affected now | on-call |
| Disk will fill within 24h | ticket: capacity work | backlog |
| Single dependency error spike, service degraded but within SLO | dashboard/investigate | team channel |
| Certificate expires in 30 days | automated renewal or ticket | owner |
| A job failed once and will retry | log/metric only | none |

Multi-window burn-rate alerting is preferred to static thresholds because it
balances detection speed and noise:

- fast burn: 14.4x budget over 1 hour (2% of 30-day budget) — page;
- medium burn: 6x over 6 hours (5% of budget) — page or urgent ticket;
- slow burn: 1x over 3 days (10% of budget) — ticket.

The exact multipliers depend on the SLO window and the team's tolerance; the
principle is to alert on the rate at which the budget is being consumed, not on
a raw error count that scales with traffic.

Every page needs a runbook entry with: what the alert means, how to confirm
impact, first three diagnostics, mitigation options, escalation, and how to
silence it without hiding a real outage. A page without a runbook is an
interruption with homework.

## 8. Health, readiness and dependency state

Health endpoints are contracts, not decoration.

| Endpoint | Question | Must not do |
| --- | --- | --- |
| liveness | is the process alive and not deadlocked? | check every dependency; a slow DB would restart a healthy process |
| readiness | can this instance serve traffic now? | return 200 before migrations/config are ready |
| startup | has initialization completed? | report ready while the cache is still empty if that breaks requests |
| deep health | are dependencies usable, for operators? | expose secrets, versions or internal topology publicly |

A readiness check should reflect the conditions required to serve the route.
During a migration, an instance may be alive but not ready because it cannot read
the new schema. That is correct: remove it from the load balancer, do not kill it.

Health checks need timeouts and bounded work. A readiness probe that performs an
unbounded query becomes a self-inflicted outage under load. Cache the dependency
state briefly if necessary and state the staleness.

## 9. Incident investigation

An incident is an unplanned degradation or loss of service. The investigation
has two tracks: mitigate impact, then establish cause. Do not wait for root cause
to stop the bleeding.

Workflow:

1. **Declare and assign.** Name an incident commander and a scribe. Record the
   start time, affected surfaces and current severity.
2. **Build a timeline.** Append timestamped observations from alerts, deploys,
   dashboards, logs, traces and human reports. Use one clock and UTC.
3. **Quantify impact.** How many users/requests/tenants, which regions, which
   operations, since when? Distinguish "elevated errors" from "checkout is
   failing".
4. **Form hypotheses.** For each, write the observation that would confirm or
   falsify it. Common categories: recent change, dependency, capacity,
   configuration, data, certificate, network, malicious traffic.
5. **Check the cheapest discriminating signal first.** A deploy diff or a
   dependency status page may settle more than a deep trace hunt.
6. **Mitigate.** Roll back, disable a flag, shed load, fail over, extend a pool,
   or degrade a non-critical feature. Record the exact action and time.
7. **Verify recovery with the same SLI** that detected the incident. Do not
   declare recovery from a single green dashboard panel.
8. **Preserve evidence.** Keep relevant logs, traces, metrics snapshots and
   deploy IDs before retention deletes them.
9. **Find cause after stability.** Distinguish trigger (the deploy, the traffic
   spike) from contributing conditions (no timeout, unbounded queue, missing
   canary) and from the root cause (the defect or design gap).
10. **Write actions with owners and dates.** A postmortem without tracked
    actions is a story.

Blameless does not mean causeless. It means the review focuses on conditions and
decisions that can be changed, not on punishing the person who clicked deploy.
The Google SRE postmortem culture guidance is the reference:
<https://sre.google/sre-book/postmortem-culture/>.

## 10. Reliability testing

You cannot observe a failure mode you never exercise.

| Test | What it proves | What it does not |
| --- | --- | --- |
| Fault injection (kill a dependency, add latency) | timeout, retry, circuit and degradation paths work | production traffic mix |
| Load test at expected peak | capacity and latency at that rate | behaviour beyond the knee |
| Soak test for hours | leaks, queue growth, connection drift | rare cold-start failures |
| Chaos experiment in staging | recovery procedures and alerts | customer impact |
| Game day with responders | runbooks, escalation, communication | code correctness |
| Restore drill from backup | backup is usable within RTO | every data-loss scenario |

Run the smallest test that can falsify the reliability claim. A load test that
only measures throughput at 10% of capacity proves little. A fault injection
that bypasses the real client library proves the mock, not the timeout.

Record the test's starting state, load profile, injected fault, observed SLI,
and recovery time. Clean up the fault and verify the system returned to baseline;
a test that leaves a dependency disabled is an incident.

## 11. Worked example: a real lab

`labs/observability` implements a dependency-free request pipeline with three
components, a structured log schema, W3C trace propagation, Prometheus text
metrics, health/readiness states, redaction and SLO arithmetic. Its observed
evidence on this host:

```text
tests=ok assertions=108
logs=11 metrics=16 traces=4 slo=0.999 burn_rate=1.000
health=ok readiness=ready redacted=yes
demo=ok logs=11 metrics=16 traces=4 slo=0.999
```

What the lab actually asserts:

- every log record has the required fields, and `Authorization`/cookie values
  are redacted before serialization;
- a valid `traceparent` is parsed and propagated across four spans, while an
  invalid one starts a new trace without crashing;
- counters and cumulative histogram buckets expose deterministic values in
  Prometheus text format;
- liveness, readiness and dependency-degraded states transition as specified;
- an SLO of 0.999 and the observed requests produce the stated error budget and
  burn rate.

What it does **not** prove: no HTTP server, Prometheus server, OTLP collector,
log shipper, trace store, dashboard, pager or alert route was used. `lab.json`
marks the lab `partial: true` for that reason. It validates the telemetry
contracts, not a deployed observability stack. The distinction belongs in the
report; a green test suite is not an on-call runbook.

A useful exercise on top of the lab: take the failing-request scenario, write
the three queries an on-call engineer would run (error rate by route, latency
histogram, trace lookup by request ID), and verify each one returns the fields
the schema promises.

## 12. Postmortems and follow-through

A postmortem should be readable by someone who was not on call. Use this shape:

```text
Summary:        one paragraph a customer could understand
Impact:         users, duration, operations, data effects
Detection:      how and when it was noticed; what delayed detection
Timeline:       UTC timestamps, actions, observations
Contributing:   trigger, conditions, detection gap, response gap
What went well: specific behaviours worth keeping
Actions:        owner, date, verification, priority
```

Separate **detection**, **mitigation** and **prevention**. Adding a dashboard
does not prevent the defect; it may shorten the next detection. Adding a
regression test prevents a class of recurrence only if it exercises the actual
failure path. Adding a timeout prevents a hang only if every caller uses it.

Track actions in the same backlog as product work, with an owner. Review aging
actions monthly. An action that stays open for a year is a decision that the risk
is accepted; say so explicitly rather than pretending it is planned.

## Failure cases

| Failure | Symptom | Root cause | Correction |
| --- | --- | --- | --- |
| Logs without request IDs | cannot join a failure to a request | schema designed for humans only | propagate request and trace IDs at ingress |
| High-cardinality labels | metrics storage explodes, queries slow | user ID/raw URL as a label | bounded labels; exemplars for detail |
| Alert flood | on-call ignores pages | static thresholds on raw counts | SLO burn-rate alerts with runbooks |
| Dashboard-only observability | outage found by customers | no alert on user-facing SLI | alert on symptom, investigate with cause |
| Health check checks everything | restart loops during dependency outage | liveness conflated with readiness | liveness local, readiness bounded |
| Trace context dropped at a queue | traces end at the producer | context not serialized into message | propagate in message attributes |
| Unsampled counts presented as exact | wrong impact estimate | sampling rate omitted | record and display sampling policy |
| Logs contain secrets | credential leak | redaction only downstream | redact at producer, test the serializer |
| Postmortem has no actions | same incident recurs | review ended at narrative | owners, dates, verification |
| Reliability test only in staging | production-only failure missed | configuration/data differ | canary plus production probes |

## Validation checklist

- [ ] Each signal answers a named operational question.
- [ ] Logs use one schema with timestamp, level, service, version and IDs.
- [ ] Secrets and personal data are redacted and tested.
- [ ] Metric names include units; labels are bounded and documented.
- [ ] Histogram buckets bracket the SLO threshold.
- [ ] Trace context is validated, propagated through HTTP and queues, and
      sampled with a recorded policy.
- [ ] SLI population, good event and window are written down.
- [ ] Error budget and burn-rate queries are in the runbook.
- [ ] Every page has an owner, runbook and escalation path.
- [ ] Liveness and readiness have different, bounded checks.
- [ ] A fault-injection or load test exercises the claimed failure path.
- [ ] An incident timeline and postmortem template are available.
- [ ] The report distinguishes contract tests from a deployed stack.

## Sources

- OpenTelemetry, signals: traces, metrics, logs and baggage.
  <https://opentelemetry.io/docs/concepts/signals/>
- W3C Trace Context: `traceparent` and `tracestate` formats.
  <https://www.w3.org/TR/trace-context/>
- Prometheus, metric and label naming practices.
  <https://prometheus.io/docs/practices/naming/>
- Google SRE Workbook, alerting on SLOs.
  <https://sre.google/workbook/alerting-on-slos/>
- Google SRE Book, postmortem culture.
  <https://sre.google/sre-book/postmortem-culture/>
- OpenTelemetry semantic conventions: stable attribute names.
  <https://opentelemetry.io/docs/concepts/semantic-conventions/>
- RFC 9110, HTTP semantics: status codes and method semantics.
  <https://www.rfc-editor.org/rfc/rfc9110>
