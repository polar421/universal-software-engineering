---
title: "Production telemetry stack: OpenTelemetry, Prometheus, Grafana, Loki and Jaeger"
topic: "engineering/production/telemetry-stack"
scope: "Build and verify a working telemetry pipeline from application SDK to collector, metrics, logs, traces and dashboards, and distinguish a queried backend from a configuration file"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://opentelemetry.io/docs/collector/configuration/
  - https://opentelemetry.io/docs/specs/otlp/
  - https://opentelemetry.io/docs/languages/sdk-configuration/
  - https://prometheus.io/docs/prometheus/latest/configuration/configuration/
  - https://grafana.com/docs/grafana/latest/administration/provisioning/
  - https://grafana.com/docs/loki/latest/reference/loki-http-api/
  - https://grafana.com/docs/loki/latest/query/
  - https://www.jaegertracing.io/docs/latest/apis/
related:
  - references/engineering/repository/observability-reliability.md
  - references/engineering/performance/advanced-performance.md
  - references/application-types/backend-services/distributed-systems.md
  - references/engineering/production/alerting-incident-response.md
  - labs/observability/README.md
---

# Production telemetry stack

A telemetry stack is not a folder of YAML. It is a chain of running processes in
which an application emits a signal, a collector transports it, a backend stores
it, and an operator retrieves it with a query that answers a question. Every link
can fail independently. A healthy Grafana login proves nothing about whether the
application's traces reached Jaeger, and a valid collector configuration proves
nothing about whether Prometheus is scraping the right endpoint.

This page owns the **tooling and verification path** for OpenTelemetry,
Prometheus, Grafana, Loki and Jaeger. The signal contract — which events, fields
and SLOs a service should emit — belongs to
`references/engineering/repository/observability-reliability.md`. Read that first when the
question is "what should we measure?"; read this page when the question is "is
the pipeline carrying it, and can an operator query it?".

## When to use this page

- A service has an OpenTelemetry SDK but traces never appear in the trace store.
- Prometheus targets are down, metric names are wrong, or histograms cannot
  answer a latency question.
- Grafana has datasources but no provisioned dashboards, or panels show "No
  data" while the application is serving traffic.
- Logs cannot be correlated with traces by `trace_id`.
- A local Docker stack must be distinguished from a managed production backend.
- An evaluation claims observability integration and you need real evidence.

## Contents

[Workflow](#workflow) · [Pipeline](#1-the-reference-pipeline) · [SDK](#2-instrument-the-application-once) · [Collector](#3-configure-the-opentelemetry-collector) · [Prometheus](#4-scrape-and-store-metrics-with-prometheus) · [Grafana](#5-provision-grafana-datasources-and-dashboards) · [Loki](#6-ingest-and-query-logs-with-loki) · [Jaeger](#7-store-and-query-traces-with-jaeger) · [Verification](#8-verify-by-querying-every-backend) · [Local vs managed](#9-local-docker-versus-managed-backends) · [Budgets](#10-cardinality-sampling-and-retention-budgets) · [Security](#11-security-privacy-and-tenancy) · [Diagnosis](#12-diagnosing-a-broken-pipeline) · [Failure cases](#failure-cases) · [Validation](#validation-checklist) · [Sources](#sources)

## Workflow

1. **Name the service and environment.** Set `service.name`,
   `service.version`, `deployment.environment.name` and an instance ID.
2. **Instrument at boundaries.** Ingress, egress, jobs, database calls and
   message publish/consume; propagate W3C Trace Context.
3. **Send OTLP to a collector.** The collector is the replaceable egress point;
   do not hard-code a vendor endpoint in every process.
4. **Fan out deliberately.** Traces to Jaeger or another store, metrics to a
   Prometheus-compatible store, logs to Loki or another log store.
5. **Provision queries, not just datasources.** Dashboards, alert rules and
   saved queries belong in version control with the service.
6. **Generate traffic and query every backend.** Use a known marker request.
7. **Break one link on purpose.** Stop the collector or use a wrong endpoint;
   confirm the failure is visible and bounded.
8. **Record retention, access and cost.** A pipeline without an owner and a
   retention policy becomes an unbounded bill and a privacy liability.

## 1. The reference pipeline

```text
 application
   ├── OTLP/HTTP or OTLP/gRPC ──► OpenTelemetry Collector
   │                                  ├── traces ──► Jaeger
   │                                  └── metrics ─► Prometheus exporter :8889
   ├── JSON logs ────────────────────► Loki push API
   └── /metrics (optional direct) ───► Prometheus scrape

 Grafana ──► Prometheus datasource
         ├─► Loki datasource
         └─► Jaeger datasource
```

| Shape | Flow | Use when |
| --- | --- | --- |
| Collector-centric | App → OTLP → Collector → backends | Multiple signals, sampling, redaction, vendor routing |
| Direct-to-backend | App → Prometheus scrape / Loki push / Jaeger OTLP | One small service, few signals, no cross-cutting processing |

The collector adds a process that can drop data; the direct shape couples the app
to each backend. In both, verify the final query, not the first connection.

| Contract | Producer | Consumer | Evidence |
| --- | --- | --- | --- |
| OTLP endpoint/protocol | SDK | Collector | Accepted-span counters and a backend query |
| Scrape contract | Collector exporter or app | Prometheus | Target `UP`, expected series/labels |
| Log push contract | App or agent | Loki | Query returns the line with expected labels |
| Query contract | Grafana/operator | Backend API | A saved query returns the request under test |

## 2. Instrument the application once

Use the OpenTelemetry SDK for the language; it supplies propagation, batching,
resource merging and exporters. Replacing it piecemeal is how context is lost.

| Resource attribute | Example | Why |
| --- | --- | --- |
| `service.name` | `checkout-api` | Stable service identity |
| `service.version` | commit SHA / release ID | Compare deploys |
| `deployment.environment.name` | `staging` | Never mix environments |
| `service.instance.id` | pod/process UUID | Distinguish replicas |
| `host.name` | node/pod | Infrastructure correlation |

Do not use a mutable pod name as `service.name`. Do not put tenant IDs, user IDs
or tokens in resource attributes; they are indexed across every signal.

```text
OTEL_SERVICE_NAME=checkout-api
OTEL_RESOURCE_ATTRIBUTES=service.version=2026.12.05-1,deployment.environment.name=staging
OTEL_EXPORTER_OTLP_ENDPOINT=http://otel-collector:4318
OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf
OTEL_TRACES_SAMPLER=parentbased_traceidratio
OTEL_TRACES_SAMPLER_ARG=0.1
OTEL_BSP_MAX_QUEUE_SIZE=2048
OTEL_BSP_MAX_EXPORT_BATCH_SIZE=512
OTEL_BSP_SCHEDULE_DELAY=5000
```

1. **Bound the queue.** An unbounded span queue turns a backend outage into an
   application memory leak. Drop telemetry before user requests.
2. **Set export timeouts.** Export off the request path with a background batch
   processor and a short timeout.
3. **Flush on shutdown.** SIGTERM should stop traffic, flush within a deadline,
   then exit. A hard kill loses the last batch.
4. **Use semantic conventions.** `http.request.method`,
   `http.response.status_code`, `url.path`, `db.system`, `messaging.system` and
   `rpc.system` keep dashboards portable. Do not invent names casually.
5. **Do not record secrets.** Query strings, authorization headers, cookies and
   bodies are not span attributes. Record route templates and stable error codes.
6. **Propagate across queues.** Put `traceparent` in message attributes; a trace
   that stops at the producer cannot explain consumer latency.

Head sampling at the SDK is cheap but can discard rare failures. Tail sampling at
the collector can retain all errors and slow traces but needs buffering and a
decision window. A workable policy is parent-based 10% head sampling plus
collector tail sampling that keeps `status=ERROR` and traces above the SLO
latency. Record the effective policy; sampled trace counts are not request
counts.

## 3. Configure the OpenTelemetry Collector

| Component | Job | Typical choices |
| --- | --- | --- |
| Receiver | Accept data | `otlp` (gRPC/HTTP), `prometheus`, `filelog` |
| Processor | Transform/filter/batch | `memory_limiter`, `batch`, `resource`, `tail_sampling` |
| Exporter | Send data | `otlp`, `otlphttp`, `prometheus`, `debug` |
| Connector | Join pipelines | `spanmetrics`, `routing` |

```yaml
receivers:
  otlp:
    protocols:
      grpc: { endpoint: 0.0.0.0:4317 }
      http: { endpoint: 0.0.0.0:4318 }

processors:
  memory_limiter:
    check_interval: 1s
    limit_mib: 400
    spike_limit_mib: 100
  batch: {}

exporters:
  otlp/jaeger:
    endpoint: jaeger:4317
    tls: { insecure: true }
  prometheus:
    endpoint: 0.0.0.0:8889
  debug:
    verbosity: basic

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

- Put `memory_limiter` first in every pipeline; an OOMing collector removes the
  only path to diagnosis.
- Use bounded `batch` before exporters, and expose the collector health endpoint
  on an internal interface only.
- Validate with the collector's own `validate` subcommand. A YAML parser
  accepting the file is not collector validation.
- Add persistent queue storage only when the queue must survive restart; it has
  its own disk, corruption and replay semantics.
- Remove `debug` from high-volume production pipelines; it prints every span and
  can expose sensitive attributes.
- A logs pipeline must appear in `service.pipelines.logs` with a receiver. YAML
  that defines a receiver but never wires it receives nothing.

## 4. Scrape and store metrics with Prometheus

Prometheus pulls metrics over HTTP on a schedule. The target must expose a
Prometheus exposition endpoint, or the collector's `prometheus` exporter must be
scraped. A push-only application is not a Prometheus target.

```yaml
global:
  scrape_interval: 15s
  evaluation_interval: 15s

scrape_configs:
  - job_name: otel-collector
    static_configs:
      - targets: ["otel-collector:8889"]
        labels: { environment: staging }
  - job_name: checkout-api
    metrics_path: /metrics
    static_configs:
      - targets: ["checkout-api:8000"]
```

- **Name stability.** Counters end in `_total`; histograms use `_seconds` or
  `_bytes`. OTel `checkout.requests` may become `checkout_requests_total`; verify
  the exported name, do not guess from the SDK.
- **Target health.** Check `up{job="..."}` and `/targets`. A target can be `UP`
  while the application returns errors; `UP` only proves the scrape succeeded.
- **Staleness.** A vanished target is marked stale after a grace period. A long
  window can keep showing traffic after the process is gone; use a window shorter
  than the detection window.
- **Remote write.** Long-term storage uses the remote-write protocol. It is not a
  backup: it can drop samples under backpressure and does not automatically keep
  every label. Monitor its queue and failed samples.

```promql
# Requests per second by status, last 5 minutes
sum by (status) (rate(http_requests_total{job="checkout-api"}[5m]))

# Fraction of requests slower than 300 ms
sum(rate(http_request_duration_seconds_bucket{le="0.3"}[5m]))
/
sum(rate(http_request_duration_seconds_count[5m]))
```

The second query is an SLI, not an average. Averaging p95 values across instances
produces a number no user experienced; aggregate histogram buckets or compute
quantiles from raw observations.

## 5. Provision Grafana datasources and dashboards

Provisioning makes dashboards reproducible, but provisioning files are still
configuration. Verify that Grafana loaded them and each panel returns data.

```yaml
apiVersion: 1
datasources:
  - name: Prometheus
    type: prometheus
    access: proxy
    url: http://prometheus:9090
    isDefault: true
    jsonData: { timeInterval: 15s }
  - name: Loki
    type: loki
    access: proxy
    url: http://loki:3100
  - name: Jaeger
    type: jaeger
    access: proxy
    url: http://jaeger:16686
```

```yaml
apiVersion: 1
providers:
  - name: service-dashboards
    folder: Services
    type: file
    options:
      path: /var/lib/grafana/dashboards
```

A dashboard that answers an operational question has:

1. a service/environment selector with a safe default;
2. a top row of user-facing SLIs: rate, error ratio, latency attainment,
   saturation;
3. deploy/version annotations;
4. drill-down links to logs and traces filtered by the same service, route and
   time range;
5. units and thresholds on every axis;
6. a query cheap enough to render on a phone during an incident.

Loki derived fields can turn a `trace_id` in a log line into a Jaeger link. That
works only if the application emitted the same ID into both signals. Test with
one request: take the trace ID from Jaeger, query Loki for it, then follow the
dashboard link back.

```bash
curl -fsS http://localhost:3000/api/health
curl -fsS -u "$GRAFANA_AUTH" http://localhost:3000/api/datasources
curl -fsS -u "$GRAFANA_AUTH" \
  http://localhost:3000/api/dashboards/uid/service-overview
```

The dashboard response should contain the expected panels and datasource UIDs.
Then query one panel's PromQL/LogQL directly; a provisioned panel with an empty
datasource UID is a broken dashboard that still renders.

## 6. Ingest and query logs with Loki

Loki indexes labels, not full text. The label set is the sharding and query
boundary; log lines are compressed chunks.

| Label | Good | Why |
| --- | --- | --- |
| `service_name` | `checkout-api` | Bounded by service catalogue |
| `environment` | `production` | Bounded |
| `level` | `error` | Small enum |
| `cluster`/`region` | `eu-west-1` | Bounded infrastructure |
| `trace_id` | **not a label** | Unbounded; put it in the line |
| `user_id`/`request_id` | **not a label** | Unbounded and private |

```bash
curl -fsS -X POST http://localhost:3100/loki/api/v1/push \
  -H 'Content-Type: application/json' \
  -d '{"streams":[{"stream":{"service_name":"checkout-api","environment":"staging","level":"error"},"values":[["'"$(date +%s%N)"'","checkout failed trace_id=4bf92f3577b34da6a3ce929d0e0e4736"]]}]}'
```

```logql
{service_name="checkout-api", environment="staging"} |= "error"
{service_name="checkout-api"} | json | status >= 500
sum by (level) (count_over_time({service_name="checkout-api"}[5m]))
```

- Start with a narrow selector and a bounded time range. Scanning every stream
  for 30 days is an outage, not an investigation.
- Parse (`| json`, `| logfmt`) only after filtering; parsing every line first is
  expensive.
- Use UTC and preserve nanosecond precision; mixed clocks break timelines.
- Set retention before ingest. Infinite retention is a cost and compliance
  problem.
- Redact at the producer. Once a secret is in a chunk, removing a label does not
  remove the line.
- A production agent (Alloy, Promtail, Fluent Bit, collector filelog) handles
  tailing, batching, retries and positions. The direct push above is a lab
  convenience, not a substitute.

## 7. Store and query traces with Jaeger

Jaeger receives OTLP traces, stores spans and exposes a query service and UI. The
all-in-one image uses in-memory storage: suitable for a lab, useless for durable
production retention. Production deployments choose a supported storage backend
and run collector/query components separately.

```bash
curl -fsS http://localhost:16686/api/services
curl -fsS 'http://localhost:16686/api/traces?service=checkout-api&limit=20&lookback=1h'
curl -fsS http://localhost:16686/api/traces/4bf92f3577b34da6a3ce929d0e0e4736
```

Inspect span names, service names, start/duration/status, parent-child
relationships across processes, route/dependency/error attributes, and links to
logs (`trace_id`) and metrics (exemplars). If the failing request has no trace,
check sampling first, then propagation at the first untraced boundary. If a child
span is missing, the client may be uninstrumented or the context may be dropped
when crossing a queue.

## 8. Verify by querying every backend

Integration is proven by a query returning the event generated by a known
request, not by a container being "Up".

| Link | Query | Passing evidence |
| --- | --- | --- |
| App → Collector | Collector accepted-span metrics/logs | Receiver accepted; no export errors |
| Collector → Jaeger | `/api/services`, `/api/traces?service=...` | Marker trace ID present |
| Collector → Prometheus | `/api/v1/targets`, `/api/v1/query` | Target `UP`; expected series exists |
| App → Loki | `/loki/api/v1/query_range` | Marker line returned with labels |
| Grafana → backends | `/api/health`, datasource proxy query | Each datasource returns data |
| Dashboard | panel query/API | Non-empty series and correct units |

```bash
set -euo pipefail
BASE=http://localhost:18080
MARK="probe-$(date +%s)"
curl -fsS "$BASE/healthz"
curl -fsS "$BASE/checkout?marker=$MARK" >/dev/null

curl -fsS --get http://localhost:19090/api/v1/query \
  --data-urlencode 'query=sum(rate(http_requests_total{job="checkout-api"}[5m]))' \
  | jq -e '.data.result | length > 0'

curl -fsS --get http://localhost:13100/loki/api/v1/query_range \
  --data-urlencode 'query={service_name="checkout-api"} |= "'"$MARK"'"' \
  | jq -e '.data.result | length > 0'

curl -fsS 'http://localhost:16686/api/services' \
  | jq -e '.data | index("checkout-api")'
```

Exact metric and log names come from the application contract; the queries are
shapes, not universal constants. If a query returns empty, do not mark the link
integrated. Check time range, labels, name translation and sampling first.

| Claim | Sufficient evidence | Insufficient evidence |
| --- | --- | --- |
| Metrics integrated | Target `UP` and a request-generated series | `prometheus.yml` exists |
| Logs integrated | Loki returns a known test line | A log file is mounted |
| Traces integrated | Jaeger returns the marker trace with child spans | An OTLP endpoint is configured |
| Dashboard works | API returns dashboard; a panel query returns data | A dashboard JSON file is committed |
| Alerting works | Rule loaded; alert fires; receiver gets it | An `alert:` block exists |

## 9. Local Docker versus managed backends

A local stack proves protocol compatibility, query semantics, dashboard
provisioning and failure handling. It does not prove production capacity,
durability, multi-tenant isolation or on-call readiness. For migration, keep the
collector as the stable application-facing endpoint and change exporters behind
it. Pin image versions and digests; `latest` makes an incident unreproducible.

## 10. Cardinality, sampling and retention budgets

Active series is roughly metric count × product of bounded label cardinalities ×
targets. A metric with `route` (50), `status` (10), `method` (5) and `version`
(20) can produce 50,000 series per target before any user label. A single
`user_id` makes it unbounded. Require a bounded domain, owner and query for every
new label.

Do not sample errors, security events or audit records without a documented
decision. Record the sampling rate beside sampled counts; set retention from the
investigation, SLO or compliance requirement.

## 11. Security, privacy and tenancy

- **Authenticate every hop.** OTLP, remote write, Loki push, Jaeger query and
  Grafana need authentication outside a trusted local network; use TLS.
- **Authorize by tenant and role.** A shared Grafana must not let one team query
  another's logs. Enforce backend and datasource isolation; a dashboard variable
  is not a security boundary.
- **Redact at source.** Authorization headers, cookies, passwords, tokens,
  private keys, card numbers and sensitive bodies never enter spans, logs or
  metric labels.
- **Minimize retention.** Keep raw logs only as long as investigation, contract
  or regulation requires.
- **Protect the collector.** Examples often accept unauthenticated OTLP; expose
  it internally, add auth/mTLS where supported, and rate-limit clients.
- **Audit access.** Query access to logs/traces is access to user data. Record
  exports, especially for sensitive tenants.
- **Metadata is data.** Trace IDs, tenant labels and URL paths can be sensitive.

## 12. Diagnosing a broken pipeline

| Symptom | First check | Likely cause |
| --- | --- | --- |
| No traces in Jaeger | Collector received spans? Export errors? | Wrong endpoint, TLS, sampling, no flush |
| Traces partial | Propagation at HTTP/queue boundary | Missing instrumentation or `traceparent` |
| Prometheus target down | `/targets`, DNS, port, path | Scrape config or network policy |
| Metric missing, target up | Exposition and translated name | Name suffix/label mismatch; not emitted |
| Loki returns nothing | Label selector and time range | Wrong labels, clock skew, push rejected |
| Grafana "No data" | Datasource UID/test, panel time range | Provisioning mismatch or query typo |
| Collector OOM | `memory_limiter`, queue, batch | Unbounded telemetry/cardinality |
| Trace/log IDs do not join | Field names and formats | Different ID or lost context |

Capture the exact query, time window and result; "the target is UP, but the
counter lost its `route` label after deploy 42" is actionable.

## Failure cases

| Failure | Symptom | Root cause | Correction |
| --- | --- | --- | --- |
| Config-only integration | Stack starts, no data | Pipeline missing or exporter unused | Query a marker request |
| Unbounded span queue | App memory grows in outage | No queue limit/drop policy | Bound queue, batch, timeout |
| High-cardinality labels | Prometheus memory/disk grows | User ID/raw URL label | Bounded labels, exemplars |
| Sampling hides errors | Failed request has no trace | Uniform head sampling | Tail/error-biased sampling |
| Logs not queryable | Loki selector empty | Missing/wrong labels, time zone | Fix schema/timestamp |
| Dashboard empty | Panels "No data" | Datasource UID or query | Provision UIDs; test panel |
| Context lost at queue | Trace ends at producer | Context not serialized | Propagate `traceparent` |

## Validation checklist

- [ ] Service name, version, environment and instance ID are on every signal.
- [ ] Collector has `memory_limiter`, bounded batches and a health endpoint.
- [ ] Prometheus target is `UP` and a known request appears in a query.
- [ ] Loki labels are bounded; a known line is returned by a query.
- [ ] Trace IDs join logs, metrics and traces for one request.
- [ ] Jaeger returns the marker trace with child spans.
- [ ] Grafana datasources/dashboards load via API; a panel query returns data.
- [ ] Sampling, cardinality and retention budgets are written down.
- [ ] TLS/auth/tenancy are configured beyond a local lab.
- [ ] A killed collector or wrong endpoint degrades safely and is visible.
- [ ] Evidence distinguishes a local stack from managed production.

## Sources

- OpenTelemetry Collector configuration: receivers, processors, exporters and
  service pipelines. <https://opentelemetry.io/docs/collector/configuration/>
- OpenTelemetry Protocol (OTLP) specification.
  <https://opentelemetry.io/docs/specs/otlp/>
- OpenTelemetry SDK configuration via environment variables.
  <https://opentelemetry.io/docs/languages/sdk-configuration/>
- Prometheus configuration: scrape configs and remote write.
  <https://prometheus.io/docs/prometheus/latest/configuration/configuration/>
- Grafana provisioning for datasources and dashboards.
  <https://grafana.com/docs/grafana/latest/administration/provisioning/>
- Loki HTTP API: push and query endpoints.
  <https://grafana.com/docs/loki/latest/reference/loki-http-api/>
- LogQL: log and metric queries over Loki streams.
  <https://grafana.com/docs/loki/latest/query/>
- Jaeger APIs: query services, traces and dependencies.
  <https://www.jaegertracing.io/docs/latest/apis/>
