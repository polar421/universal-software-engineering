---
title: "Production-scale engineering: multi-node data, brokers, reliability, observability and hardware evidence"
topic: "engineering/operations/scale-index"
scope: "Route Phase 10 work across distributed PostgreSQL, broker clusters, network reliability, observability and incidents, reliability engineering, GPU presentation, hosted CI provenance and the eighteen-dimension evidence model"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://www.postgresql.org/docs/17/warm-standby.html
  - https://kafka.apache.org/documentation/
  - https://www.rabbitmq.com/docs/quorum-queues
  - https://docs.nats.io/running-a-nats-service/configuration/clustering/jetstream_clustering
  - https://redis.io/docs/latest/operate/oss_and_stack/management/sentinel/
  - https://www.haproxy.org/download/3.2/doc/configuration.txt
  - https://opentelemetry.io/docs/collector/
  - https://sre.google/workbook/error-budget-policy/
  - https://registry.khronos.org/vulkan/
  - https://wayland.freedesktop.org/docs/html/
  - https://docs.github.com/en/actions
related:
  - references/engineering/databases/distributed-databases.md
  - references/engineering/networking/broker-clusters.md
  - references/engineering/networking/network-reliability.md
  - references/engineering/operations/observability-and-incidents.md
  - references/engineering/operations/reliability-engineering.md
  - references/platforms/linux/gpu-presentation-and-readback.md
  - references/engineering/deployment/hosted-ci-provenance.md
  - references/engineering/method/evidence-at-scale.md
  - references/platforms/linux/infrastructure-index.md
  - references/engineering/production/distributed-systems.md
---

# Production-scale engineering

Phase 9 pushed this corpus from one process to real infrastructure surfaces:
a booted VM, a second container runtime, real brokers, a local CA, a signed
artifact. Phase 10 attacks the next boundary. A three-node database, a broker
cluster, a partitioned network, a GPU frame that is actually presented, a
hosted runner and an incident are all claims that a single-host, single-process
lab cannot support.

This page is the map. It does not claim that every production surface in it has
been executed. Each child page states its own boundary, and the evidence model
in [evidence-at-scale.md](../method/evidence-at-scale.md) explains which claim a piece of
evidence can and cannot carry.

## The scale ladder

```text
single process on one host
        │
        ▼
single-host multi-node      three containers, own postmaster/broker, one kernel
        │
        ├──────────────► replication ──► failover ──► rejoin
        │
        ▼
real network conditions     proxy latency/loss, link disconnect, DNS, TLS
        │
        ▼
observable system           traces, metrics, logs, alerts, SLO, timeline, RCA
        │
        ▼
disaster recovery           backup restore, RTO/RPO, rolling deploy, capacity
        │
        ▼
hardware and hosted paths   GPU render/readback/presentation, hosted runner
```

The rungs are not transitive. Three postmasters in containers prove process
topology and replication; they do not prove rack, host or power isolation. A
Wayland frame callback proves the compositor consumed and presented a buffer;
it does not prove a monitor lit up. A GitHub-hosted run proves one runner image
executed one commit; it does not prove reproducibility across images.

## Start here

| Question | Page | Lab that executed it |
| --- | --- | --- |
| How do I run PostgreSQL with synchronous standbys and survive a primary kill? | [distributed-databases.md](../databases/distributed-databases.md) | `labs/postgres-cluster-failover` |
| How do Kafka, RabbitMQ, NATS and Redis behave when a node dies or a link splits? | [broker-clusters.md](../networking/broker-clusters.md) | `labs/broker-cluster-recovery` |
| How do I tell a network partition from a slow service, and what does a retry storm do? | [network-reliability.md](../networking/network-reliability.md) | `labs/network-partition-recovery` |
| How do I instrument three services, alert on an SLO and write an incident timeline? | [observability-and-incidents.md](observability-and-incidents.md) | `labs/incident-disaster-recovery`; Phase 9 `telemetry-stack`, `observability` |
| What is the difference between a backup, a restore test and a disaster-recovery run? | [reliability-engineering.md](reliability-engineering.md) | `labs/incident-disaster-recovery`, `labs/postgres-cluster-failover`, `labs/linux-service-recovery` |
| Did the GPU render, and did the compositor present the frame? | [gpu-presentation-and-readback.md](../../platforms/linux/gpu-presentation-and-readback.md) | `labs/gpu-presentation-pipeline` |
| Did a hosted runner build the artifact, or only a local emulator? | [hosted-ci-provenance.md](../deployment/hosted-ci-provenance.md) | `labs/hosted-ci-provenance` |
| Which of the eighteen dimensions does my evidence credit? | [evidence-at-scale.md](../method/evidence-at-scale.md) | generated lab matrix |

If the question is about packaging, desktop integration, deployment, profiling
or local CI on one machine, the Phase 8 map is still correct:
`references/platforms/linux/production-index.md`. If it is about booted distributions,
container-runtime parity, local PKI or local CI provenance, use the Phase 9 map:
[references/platforms/linux/infrastructure-index.md](../../platforms/linux/infrastructure-index.md).

## The evidence rule

Phase 10 tracks eighteen dimensions separately. A dimension is credited only by
a passing step that is explicitly tagged with it. Prose credits documentation
and nothing else.

The rule exists because scale claims are unusually easy to inflate:

- a container is not a virtual machine, even with systemd and a package manager;
- three containers on one host are not a multi-machine cluster;
- a TCP proxy that adds latency is not a network partition, and a bridge unlink
  is not a switch failure;
- a MySQL/PostgreSQL primary with no standby is not high availability;
- a synthetic AMD/Intel device record is not AMD/Intel hardware;
- a local `act` run is not a hosted runner;
- an offscreen framebuffer is not a presented frame.

Each page below names the trap next to the mechanism, and each lab's
`limitations` field says what its pass does not prove.

## Reading order

1. **Name the claim.** "The database survives a primary failure" and "no
   acknowledged write is lost" are different claims with different setups.
2. **Pick the topology tier.** Single process, single-host multi-node, or real
   multi-machine. Phase 10 has only the middle tier plus hosted CI.
3. **Run the lab and read its recorded output.** The stable `p10_*` lines are
   the evidence; volatile timings are observations, not thresholds.
4. **Read the limitations before repeating the claim.** A result is valid for
   its host, versions, load and fault model.
5. **Check the matrix.** If the dimension is not credited, do not write it as
   if it were.

## What Phase 10 actually executed

Six labs carry Phase 10 work:

- `labs/postgres-cluster-failover` — three PostgreSQL 17 containers, streaming
  replication, `ANY 1` synchronous quorum, a `SyncRep` commit gate, lag
  injection, PITR from an archive volume, protocol-aware write routing, an
  advisory-locked migration, a primary `SIGKILL` with promotion and rejoin, and
  a planned switchover.
- `labs/broker-cluster-recovery` — three-node Kafka KRaft, RabbitMQ quorum
  queues, NATS JetStream R3 and Redis primary/replica/Sentinel, each with a
  leader kill and, where applicable, a link partition and resync.
- `labs/network-partition-recovery` — eleven containers, HAProxy health checks,
  a real bridge unlink, toxiproxy latency, kernel packet loss, retry storms,
  circuit breaking, token-bucket limits, connection exhaustion, DNS failure,
  three TLS outcomes and HTTP/2 plus HTTP/3.
- `labs/gpu-presentation-pipeline` — a Vulkan render on an NVIDIA RTX 3060,
  deterministic readback, a 180-frame benchmark, and 96 real Wayland frame
  callbacks through a headless weston compositor.
- `labs/hosted-ci-provenance` — one real GitHub Actions run on
  `ubuntu-24.04`, a SHA-pinned workflow, a deterministic tar, an uploaded
  artifact whose downloaded bytes match GitHub's digest and two local builds,
  and a verifier that re-hashes all of it offline.
- `labs/incident-disaster-recovery` — fourteen containers: three services, a
  PostgreSQL primary and streaming replica, Redis, OTel Collector, Jaeger,
  Prometheus, Alertmanager, Loki and HAProxy. A payment kill, a primary kill
  and promotion, a backup restore, a 10/50/100% canary with a bad-build
  rollback, a 60 s soak and Redis exhaustion produce a 19-event timeline and a
  generated RCA. The alert is routed to a webhook, not a pager, and every
  "node" is a container on one host.

## Boundaries that remain

- No multi-machine cluster, no second physical host, no rack or power fault.
- No Kubernetes, no managed database or managed broker.
- No AMD or Intel GPU; vendor fixtures are synthetic.
- No physical display scanout; presentation is compositor composition.
- No Windows or macOS execution in Phase 10.
- No long soak or capacity benchmark; the incident lab's soak is 60 seconds
  and every timing is a single run.
- One hosted runner image and one operating system.
- No external CA, OCSP or production PKI.

These boundaries are not a disclaimer bolted onto the end. They decide which
sentence you are allowed to write.

## Sources and related pages

- PostgreSQL warm standby and synchronous replication:
  <https://www.postgresql.org/docs/17/warm-standby.html>.
- Kafka documentation: <https://kafka.apache.org/documentation/>.
- RabbitMQ quorum queues: <https://www.rabbitmq.com/docs/quorum-queues>.
- NATS JetStream clustering:
  <https://docs.nats.io/running-a-nats-service/configuration/clustering/jetstream_clustering>.
- Redis Sentinel:
  <https://redis.io/docs/latest/operate/oss_and_stack/management/sentinel/>.
- HAProxy configuration manual:
  <https://www.haproxy.org/download/3.2/doc/configuration.txt>.
- OpenTelemetry Collector: <https://opentelemetry.io/docs/collector/>.
- Google SRE error-budget policy:
  <https://sre.google/workbook/error-budget-policy/>.
- Vulkan specification: <https://registry.khronos.org/vulkan/>.
- Wayland protocol documentation:
  <https://wayland.freedesktop.org/docs/html/>.
- GitHub Actions: <https://docs.github.com/en/actions>.
- Phase 9 infrastructure map:
  [../linux-infrastructure/index.md](../../platforms/linux/infrastructure-index.md).
- Distributed systems background:
  `references/engineering/production/distributed-systems.md`.
- Evidence dimensions: [evidence-at-scale.md](../method/evidence-at-scale.md).
