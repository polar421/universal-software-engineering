---
title: "Observability and incidents: traces, metrics, logs, SLOs, error budgets, timelines and RCA"
topic: "engineering/operations/observability-and-incidents"
scope: "How to wire an OpenTelemetry, Prometheus, Loki and Jaeger stack, define an SLI and error budget, alert on burn rate, run a multi-service failure exercise and write a timeline and root-cause analysis without inventing evidence"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://opentelemetry.io/docs/collector/configuration/
  - https://opentelemetry.io/docs/specs/otlp/
  - https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/
  - https://prometheus.io/docs/alerting/latest/alertmanager/
  - https://grafana.com/docs/loki/latest/reference/loki-http-api/
  - https://www.jaegertracing.io/docs/1.65/apis/
  - https://sre.google/workbook/implementing-slos/
  - https://sre.google/workbook/error-budget-policy/
  - https://www.rfc-editor.org/rfc/rfc9110
related:
  - references/engineering/operations/scale-index.md
  - references/engineering/networking/network-reliability.md
  - references/engineering/operations/reliability-engineering.md
  - references/engineering/method/evidence-at-scale.md
---

# Observability and incidents

An incident is not diagnosed by dashboards. It is diagnosed by a question that
a signal can answer: which service, which dependency, since when, how bad, and
what changed. Traces, metrics and logs answer different parts of that question;
an SLO decides whether the answer matters.

`labs/telemetry-stack` executed a real local pipeline: an application emitting
OTLP traces and metrics to an OpenTelemetry Collector, traces exported to
Jaeger, metrics scraped by Prometheus, structured logs pushed to Loki, Grafana
provisioned with all three datasources, and one injected checkout failure that
fired a real Prometheus alert and was diagnosed across the backends.
`labs/observability` executed the telemetry contract and the SLO arithmetic.
`labs/incident-disaster-recovery` (Phase 10) executed the multi-service version:
three services, a PostgreSQL primary and streaming replica, Redis, an OTel
collector, Jaeger, Prometheus, Alertmanager, Loki and HAProxy in fourteen
containers. A payment kill produced 184 ms detection, an Alertmanager-routed
`PaymentServiceDown` alert after 8.2 s, circuit-broken fast failure and
recovery; a primary kill produced a 2.5 s measured RTO with zero lost
acknowledged rows, and a 19-event timeline plus a generated RCA. The procedure
below is the general form that lab implements. The lab is still one host: it is
not a physical node failure and its alert reaches a webhook, not a pager.

## Workflow

### 1. Define the telemetry contract before the dashboard

| Signal | Question it answers | Minimum fields |
| --- | --- | --- |
| Trace | Where did this request spend time and fail? | trace_id, span_id, parent_id, service, operation, start/end, status |
| Metric | How many, how fast, how bad, compared to what? | name, type, labels, unit, timestamp |
| Log | What exactly happened in this process? | timestamp, level, service, trace_id, message, error |
| Alert | Who needs to act, now? | rule, severity, labels, annotations, runbook URL |

Correlation is the contract. A log line without `trace_id` cannot join a trace.
A metric label with a user ID explodes cardinality. A span without a status
cannot distinguish slow from failed.

### 2. Configure the collector as a pipeline, not a dumping ground

```yaml
receivers:
  otlp:
    protocols:
      http:
        endpoint: 0.0.0.0:4318
      grpc:
        endpoint: 0.0.0.0:4317

processors:
  memory_limiter:
    check_interval: 1s
    limit_mib: 256
  batch:
    timeout: 2s
    send_batch_size: 512

exporters:
  otlp/jaeger:
    endpoint: jaeger:4317
    tls:
      insecure: true
  prometheus:
    endpoint: 0.0.0.0:8889
  loki:
    endpoint: http://loki:3100/loki/api/v1/push

service:
  pipelines:
    traces:
      receivers: [otlp]
      processors: [memory_limiter, batch]
      exporters: [otlp/jaeger]
    metrics:
      receivers: [otlp]
      processors: [memory_limiter, batch]
      exporters: [prometheus]
```

`memory_limiter` first, `batch` second. A collector without a memory limit is a
process that dies under a traffic spike, taking the observability with it.

### 3. Make health checks tell the truth

Three probes, three questions:

```text
/healthz   liveness   is the process alive and not deadlocked?
/readyz    readiness  can it serve traffic now (dependencies reachable)?
/metrics   scrape     what is it doing?
```

A readiness probe that returns 200 while the database is unreachable removes the
service from the load balancer only after it has already failed requests. A
liveness probe that checks dependencies restarts a healthy service during a
dependency outage. The Phase 9 observability lab proves the two diverge
correctly.

On Linux, the process-level checks that sit behind those endpoints are:

```bash
systemctl status checkout-api
journalctl -u checkout-api --since '10 min ago' -p warning
ss -lntp '( sport = :18080 )'
cat /proc/<pid>/status | grep -E 'VmRSS|Threads'
```

A container has no systemd unit; use `docker logs --since 10m`, `docker stats`
and `docker inspect --format '{{.State.Health.Status}}'` instead. The signals
are the same even when the supervisor differs.

### 4. Write an SLI and compute the error budget

An SLI is a ratio of good events to valid events over a window:

```text
SLI = good / valid
error_rate = 1 - SLI
error_budget = 1 - SLO
burn_rate = error_rate / error_budget
```

For a 99.9% availability SLO over 30 days:

```text
allowed downtime = 0.001 * 30 * 24 * 60 = 43.2 minutes
```

The Phase 9 observability lab asserts `slo=0.999 burn_rate=1.000` for its
synthetic window. The arithmetic is tested; no production traffic or
multi-window burn-rate alert is involved.

A practical burn-rate alert set uses two windows:

| Long window | Short window | Burn rate | Action |
| --- | --- | --- | --- |
| 1 h | 5 m | 14.4× | page: 2% of budget in an hour |
| 6 h | 30 m | 6× | page: 5% in six hours |
| 3 d | 6 h | 1× | ticket: budget will exhaust in the period |

Alert on burn rate, not on a raw error count. A raw count pages on a fixed
threshold that is either too noisy at high traffic or blind at low traffic.

### 5. Route alerts to an owner

```yaml
route:
  receiver: default
  group_by: [alertname, service]
  group_wait: 30s
  group_interval: 5m
  repeat_interval: 4h
  routes:
    - matchers: [severity="page"]
      receiver: oncall
      continue: false
    - matchers: [severity="ticket"]
      receiver: backlog

receivers:
  - name: default
    webhook_configs: [{url: "http://hooks.internal/default"}]
  - name: oncall
    webhook_configs: [{url: "http://hooks.internal/oncall"}]
```

Every alert needs an owner, a runbook link and a severity that maps to an action.
An alert with no action is a dashboard with a pager attached.

### 6. Run the exercise with a hypothesis and an abort condition

The Phase 10 incident exercise is specified as three services plus PostgreSQL,
Redis, the collector, Prometheus, Alertmanager and Jaeger:

```text
checkout-api ──► inventory-api ──► postgres-primary
      │                │                 │
      └────────────► payment-api ──► redis
                       │
                 otel-collector ──► jaeger
                       │
                 prometheus ──► alertmanager
```

Steady state: checkout success rate ≥ 99%, p95 latency < 300 ms, no alerts for
10 minutes. Hypothesis: killing the node that hosts `payment-api` and the
PostgreSQL primary degrades checkout but does not corrupt data; the SLO burn
alert fires within 2 minutes; recovery restores success rate within 5 minutes.

Procedure:

```bash
# 1. baseline
curl -s http://127.0.0.1:18080/checkout -o /dev/null -w '%{http_code} %{time_total}\n'
# 2. inject: stop payment-api and the primary container
docker stop p10inc-payment p10inc-postgres-primary
# 3. observe: alert state, traces, logs, queue depth
curl -s http://127.0.0.1:19090/api/v1/alerts
curl -s 'http://127.0.0.1:16686/api/traces?service=checkout-api&limit=20'
# 4. recover: promote the replica, restart the service
docker start p10inc-payment
# 5. verify: success rate, latency, no new alerts
```

Acceptance checks:

- the alert fires from a real rule evaluation, not a manual `curl`;
- at least one trace shows the failing span and the dependency that timed out;
- logs from the failing service carry the same `trace_id`;
- the timeline has timestamps for detection, diagnosis, mitigation and recovery;
- data loss is measured (rows before/after), not assumed;
- the error budget consumed is computed from the observed window.

The abort condition is part of the experiment: if the host memory or disk crosses
a threshold, stop and record the aborted run rather than claiming a result.

### 7. Write the timeline from timestamps, not memory

```json
{
  "incident": "checkout-degradation",
  "startedAt": "2026-12-06T21:00:00Z",
  "detectedAt": "2026-12-06T21:01:40Z",
  "mitigatedAt": "2026-12-06T21:04:10Z",
  "resolvedAt": "2026-12-06T21:06:00Z",
  "impact": {"failedRequests": 42, "affectedService": "checkout-api"},
  "events": [
    {"at": "2026-12-06T21:00:00Z", "event": "primary killed", "source": "injector"},
    {"at": "2026-12-06T21:01:40Z", "event": "alert fired", "source": "alertmanager"},
    {"at": "2026-12-06T21:03:12Z", "event": "replica promoted", "source": "operator"}
  ]
}
```

The gap between `startedAt` and `detectedAt` is the detection time. The gap
between `detectedAt` and `mitigatedAt` is the response time. Both belong in the
RCA; neither belongs in a claim that the system "recovered in 90 seconds".

### 8. Separate trigger, cause and contributing factors

An RCA that says "the database went down" is a trigger, not a cause. A useful
structure:

```text
Trigger:          SIGKILL on the PostgreSQL primary at 21:00:00Z
Cause:            no automated failover; HAProxy health check only
Contributing:     checkout retried a non-idempotent charge; no circuit breaker
Detection gap:    100 s because the alert window was 2 minutes
Impact:           42 failed checkouts, 0 duplicated charges (idempotency key held)
What worked:      replica promotion, trace correlation, runbook step 4
What did not:     no page for replication lag before the kill
Actions:          add failover automation; shorten burn window; add lag alert
```

## Failure modes

| Symptom | Mechanism | Detection | Mitigation |
| --- | --- | --- | --- |
| Alert never fires | Rule evaluates a metric nobody exports, or `for:` too long | Unit-test rules, synthetic failure | Rule tests, short burn window, alert on absence |
| Alert storm | Grouping by a high-cardinality label | Alertmanager notifications | Group by service and alertname; inhibit related alerts |
| Trace missing a service | No propagation header, sampler dropped it | Trace has a gap | W3C `traceparent` on every hop; tail sampling |
| Logs cannot be joined to traces | No `trace_id` in the log schema | Spot-check a failing request | Structured logging contract |
| Dashboard green during outage | Health check only tests the process | Probe from outside, check dependencies | Readiness distinct from liveness; synthetic checks |
| SLO impossible to meet | SLI counts retries or excludes failures | Compare SLI with user-visible errors | Define good/valid precisely, review monthly |
| Error budget ignored | No policy for exhaustion | Budget report | Freeze releases at 0 budget, or renegotiate SLO |
| Cardinality explosion | User ID, URL path or request ID as a label | Prometheus memory and scrape time | Bound labels, exemplars for IDs |
| Clock skew breaks timelines | Hosts not synchronised | Compare timestamps across signals | NTP/chrony, UTC everywhere |
| Log volume fills disk | Debug logging in production | Disk and Loki ingestion rate | Sampling, levels, retention |

## Validation

What was actually executed:

- `labs/incident-disaster-recovery` ran three services (`gateway`, `inventory`,
  `payment`) with a PostgreSQL primary plus streaming replica, Redis, OTel
  Collector 0.120.0, Jaeger 1.65.0, Prometheus 3.1.0, Alertmanager 0.28.1, Loki
  3.3.2 and HAProxy 3.2-alpine. Baseline: 1,461 requests, 100% success, p95
  31.2 ms. Payment kill: 184 ms detection, `PaymentServiceDown` firing through
  Alertmanager to a webhook after 8.2 s, circuit open, 4.7 ms fast failure, and
  recovery. Primary kill: replica promoted, 2.5 s RTO, zero lost acknowledged
  rows, backup restored with an equal checksum. A 60 s soak served 8,290
  requests at 100% success with p95 42.7 ms, and Redis `maxmemory` eviction left
  checkout working. The run wrote a 19-event timeline and an RCA.
- `labs/telemetry-stack` ran the collector, Prometheus, Loki, Jaeger and Grafana
  on one host, injected a checkout failure, fired a real Prometheus alert,
  diagnosed it from metrics, logs and traces, and verified recovery. It used no
  Alertmanager and no external network target.
- `labs/observability` validated the log/trace/metric contract, liveness versus
  readiness, and SLO arithmetic (`slo=0.999 burn_rate=1.000` on a synthetic
  window).

What was not executed:

- **Physical node failure.** All fourteen containers share one kernel, disk and
  power supply. The "node" that fails is a container; there is no host, switch
  or power loss, and no second machine to fail over to.
- **Pager delivery.** Alertmanager routes to a local webhook that records the
  payload; no human is paged and no escalation policy runs.
- **Production traffic.** SLO arithmetic is computed from the harness's own
  requests; there is no multi-window burn-rate rule, no month-long budget, and
  no error-budget policy enforced in a release gate.
- **Long-term storage and cost.** Loki retention, Prometheus remote write and
  cardinality at scale are not measured.
- **Kubernetes or cloud monitoring.** No operator, no managed observability.

The lab is the executable form of this procedure; run it before claiming an
incident-response result, and quote its recorded timeline rather than this page.

## Sources and related pages

- Collector configuration:
  <https://opentelemetry.io/docs/collector/configuration/>.
- OTLP specification: <https://opentelemetry.io/docs/specs/otlp/>.
- Prometheus alerting rules:
  <https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/>.
- Alertmanager:
  <https://prometheus.io/docs/alerting/latest/alertmanager/>.
- Loki HTTP API:
  <https://grafana.com/docs/loki/latest/reference/loki-http-api/>.
- Jaeger APIs: <https://www.jaegertracing.io/docs/1.65/apis/>.
- Implementing SLOs: <https://sre.google/workbook/implementing-slos/>.
- Error-budget policy: <https://sre.google/workbook/error-budget-policy/>.
- HTTP semantics: <https://www.rfc-editor.org/rfc/rfc9110>.
- Network fault injection: [network-reliability.md](../networking/network-reliability.md).
- Recovery, RTO and RPO: [reliability-engineering.md](reliability-engineering.md).
- Evidence dimensions: [evidence-at-scale.md](../method/evidence-at-scale.md).
- Scale map: [index.md](scale-index.md).
