---
title: "Template: OpenTelemetry incident stack"
topic: "templates/otel-incident-stack/README"
scope: "A local OTLP-to-Jaeger, Prometheus, Alertmanager and Loki stack with an SLO burn-rate rule and a webhook receiver, for incident exercises on one host"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://opentelemetry.io/docs/collector/configuration/
  - https://www.jaegertracing.io/docs/1.65/
  - https://prometheus.io/docs/prometheus/latest/configuration/configuration/
  - https://prometheus.io/docs/alerting/latest/alertmanager/
  - https://grafana.com/docs/loki/latest/
related:
  - references/engineering/operations/observability-and-incidents.md
  - references/engineering/operations/reliability-engineering.md
  - labs/incident-disaster-recovery/README.md
---

# OpenTelemetry incident stack

A minimal local telemetry plane for a multi-service incident exercise. It
accepts OTLP/HTTP traces, Prometheus scrapes, alert rules routed through
Alertmanager, and JSON logs pushed to Loki. Grafana is optional and omitted to
keep the memory footprint low.

## Files

- `docker-compose.yml`: collector, Jaeger, Prometheus, Alertmanager, Loki, and a
  webhook receiver that records alerts.
- `otel-collector.yaml`: OTLP HTTP receiver, batch processor, Jaeger exporter,
  Prometheus exporter.
- `prometheus.yml`: one scrape job per service plus the collector.
- `alerts.yml`: service-down and SLO burn-rate rules.
- `alertmanager.yml`: a `page` route to the webhook receiver.
- `loki.yaml`: single-binary filesystem Loki with a short retention.

## Run

```bash
docker compose up -d
docker compose ps
curl -s localhost:13133/   # collector health
curl -s localhost:19090/-/ready
curl -s localhost:19093/-/ready
```

Send a test span to the collector:

```bash
curl -s -X POST localhost:14318/v1/traces -H 'content-type: application/json' -d @span.json
```

Open Jaeger at <http://127.0.0.1:16686>. Scrape targets are at
<http://127.0.0.1:19090/targets>. Alerts appear at
<http://127.0.0.1:19093>; the receiver logs what it receives on
`127.0.0.1:15000/alerts`.

## SLO rule shape

`alerts.yml` computes a 5-minute success ratio from a counter pair and fires a
`CheckoutSloBurn` alert when the ratio falls below 0.99 for two minutes. That is
a start, not an SLO programme: a real one needs a windowed budget, multi-window
burn rates, recording rules and ownership. The
`incident-disaster-recovery` lab implements the budget arithmetic in code and
tests it.

## What this does not do

- No durable object storage, HA, retention policy or tenant isolation.
- No authentication on any endpoint; bind everything to loopback.
- No real pager: Alertmanager posts to a local webhook.
- No Kubernetes, service mesh, eBPF or auto-instrumentation agent.
- No load generator; pair it with your service's own or the incident lab's.

## Incident exercise

1. Start the stack and one service with a `/healthz` and a latency histogram.
2. Confirm traces, metrics and logs all arrive.
3. Kill the service. Expect `ServiceDown` to fire after the scrape interval plus
   `for:`, and the receiver to log the alert.
4. Restart it and record detection, alert and recovery timestamps.
5. Write the timeline and RCA from those timestamps, not from memory.
