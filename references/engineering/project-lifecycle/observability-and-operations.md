---
title: "Observability and production operations"
topic: "engineering/project-lifecycle/observability-and-operations"
scope: "Structured logs, metrics, tracing concepts, health and readiness, SLIs, SLOs, error budgets, alert rules, incident records and dashboards, with a demonstrated failure detection"
status: verified
last_verified: 2026-12-07
confidence: high
sources: []
related:
  - references/engineering/project-lifecycle/index.md
  - references/engineering/project-lifecycle/deployment-and-operations.md
  - labs/observability-and-operations/README.md
  - evaluations/phase-16/tasks.json
---

# Observability and production operations

Observability is the ability to answer questions about a running system without
shipping new code. Logs, metrics and traces are the raw material; SLIs, alerts
and runbooks are the decisions built on top. Phase 16 implements a small,
inspectable stack in `evaluations/phase-16/workbench/observability.py` and
demonstrates a real failure detection.

## Three signals, three jobs

| Signal | Answers | Cost | Failure mode |
| --- | --- | --- | --- |
| Logs | what happened in this request? | high volume | noise, secrets, missing context |
| Metrics | how much, how fast, how many errors? | low cardinality | wrong labels, aggregation traps |
| Traces | where did the time go across services? | sampling, storage | incomplete spans, clock skew |

A dashboard of averages is not observability. You need the ability to slice by
route, status, version and user segment, and to follow one request through its
services.

## Structured logs

Log one JSON object per line with stable fields:

```json
{"ts": 1790000000.1, "service": "inventory", "level": "ERROR",
 "event": "http.request", "trace_id": "trace-000123", "span_id": "span-004",
 "fields": {"path": "/sync", "status": 500, "duration_ms": 42.1}}
```

The workbench logger records timestamp, service, level, event, trace id, span id
and fields, and redacts secret canaries recursively (`T16-053`). Rules:

- log at boundaries (request in/out, dependency call, job start/finish);
- include a correlation id and the version;
- never log passwords, tokens, full card numbers or raw personal data;
- make levels meaningful: ERROR means a human should look;
- keep messages stable; put variable data in fields.

Unstructured `printf` debugging is fine locally; it does not survive an
incident.

## Metrics

Use counters for totals, gauges for current values and histograms for
distributions. The workbench registry implements all three and a Prometheus-like
text rendering. Counters are monotonic; a counter that decreases is a bug.

```text
http_requests_total 20
http_requests_by_status{status="200"} 20
http_errors_total 0
http_request_duration_ms_bucket{le="5"} 20
http_request_duration_ms_count 20
```

The accuracy test sends 20 requests and verifies the counter equals 20, the
status counters sum to 20, and the histogram count is 20 (`T16-054`, `T16-055`).
A metric that is off by the number of health checks will mislead every SLO.

Label cardinality is a budget. `user_id` or `request_id` as a label will
explode storage. Prefer route templates (`/projects/{id}`), not raw paths.

## Tracing concepts

A trace is a tree of spans sharing a trace id. Each span has an id, a parent,
a start, a duration, attributes and events. The workbench creates one root span
per run and one child per HTTP request, copies the trace id into every log
record, and exports the tree (`T16-055`).

In a distributed system you also need context propagation across process and
network boundaries, sampling, and a backend (Jaeger, Tempo, an APM). Phase 16
does not run a collector or backend (`D16-016`); the concept and the data model
are exercised locally.

## Health and readiness

Health and readiness are operational contracts, not decoration:

- liveness says whether the process should be restarted;
- readiness says whether it can serve traffic;
- startup says whether initialization is still in progress.

The fixture returns 503 from `/ready` with `FAIL_MODE=not-ready` while
`/health` remains 200. `T16-052` and the deployment group check the distinction.
Alert on symptoms users feel (error rate, latency, saturation), not only on
process liveness.

## SLIs and SLOs

A service-level indicator is a measured ratio or distribution over a window.
Examples:

- availability: successful requests / valid requests;
- latency: proportion of requests faster than 300 ms;
- freshness: age of the most recent successful sync;
- durability: proportion of writes that survive a restart.

A service-level objective sets a target over a window, e.g. 99.9% availability
over 30 days. The workbench computes availability from the observed request
logs and evaluates a 99% target (`T16-056`, `T16-059`).

Define the denominator carefully. Do not count client errors caused by invalid
input as server failures, and do not exclude them silently either; publish the
definition.

## Error budgets

An error budget is the allowed failure: `(1 - SLO) * total`. If the budget is
exhausted, feature work pauses and reliability work takes priority. The
workbench computes allowed failures, consumed budget, remaining budget and a
percentage, and the test checks the arithmetic on a known series (`T16-059`).

Budget policy must be written before the incident, not negotiated during it.
Decide who can approve an exception and how the budget resets.

## Alerts

An alert should be actionable, owned and rare. The workbench rules are:

| Alert | Condition | Severity |
| --- | --- | --- |
| ServiceUnavailable | every observed request failed, at least 5 | critical |
| HighErrorRate | error rate ≥ 20%, at least 10 requests | high |
| LatencyP95 | p95 ≥ 500 ms, at least 10 requests | medium |

`T16-057` kills the fixture service, sends ten requests, and observes both
critical and high alerts with the measured availability. `T16-058` restarts the
service and shows the alert clearing and the incident resolving.

Rules that are too sensitive create fatigue; rules that never fire are
decoration. Test both directions: fire on a real failure and stay quiet on a
healthy run.

## Incident records

An incident record should contain:

- id, severity, status, open and resolve times;
- the alert and the observed values that triggered it;
- evidence links (logs, metrics, trace);
- a timeline of actions;
- the runbook steps;
- impact, root cause and follow-up actions.

The workbench opens an incident from the firing alert, attaches evidence and
resolves it when availability recovers (`T16-060`). A resolved incident without
a follow-up is a missed learning opportunity.

## Dashboards

A dashboard is an argument, not a data dump. Start with the user-facing SLI,
then errors, latency, saturation and the deploy marker. The workbench dashboard
has six panels, each naming its source, and the test checks the panel values
against the computed series (`T16-060`). A panel whose number cannot be traced
to a query is decoration.

## Operational readiness

Before a service is on call:

- logs are structured and correlated;
- metrics cover traffic, errors, latency and saturation;
- a trace can be followed across the critical path;
- health and readiness are distinct;
- an SLO and error budget policy exist;
- alerts have owners and runbooks;
- a dashboard shows the service and its dependencies;
- incident records and a post-incident process exist;
- a rollback has been exercised.

## Limitations

- No collector, long-term storage or distributed tracing backend (`D16-016`).
- No log aggregation service (`D16-017`).
- No paging or on-call integration (`D16-018`).
- No production-scale load test (`D16-019`).
- The SLO window is a single local run, not a calendar window.
- Alert thresholds are demonstrative, not tuned to a real service.
