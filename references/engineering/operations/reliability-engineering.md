---
title: "Reliability engineering: chaos, DR, RTO/RPO, backup verification, rolling deploys, canaries, capacity and isolation"
topic: "engineering/operations/reliability-engineering"
scope: "How to design and verify failure handling: fault-injection experiments with a hypothesis and abort condition, backup restore tests, RTO/RPO measurement, graceful degradation, rolling upgrades, canary gates, load and soak tests, resource isolation and cleanup"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://principlesofchaos.org/
  - https://sre.google/sre-book/release-engineering/
  - https://sre.google/workbook/canarying-releases/
  - https://kubernetes.io/docs/concepts/workloads/controllers/deployment/
  - https://www.postgresql.org/docs/17/continuous-archiving.html
  - https://docs.docker.com/engine/containers/resource_constraints/
  - https://www.freedesktop.org/software/systemd/man/latest/systemd-run.html
  - https://github.com/ColinIanKing/stress-ng
related:
  - references/engineering/operations/scale-index.md
  - references/engineering/databases/distributed-databases.md
  - references/engineering/networking/broker-clusters.md
  - references/engineering/networking/network-reliability.md
  - references/engineering/operations/observability-and-incidents.md
  - references/platforms/linux/production-reliability-recovery.md
---

# Reliability engineering

Reliability is not the absence of failure. It is a measured response to a named
failure under a known load, with a recovery time you can defend and a data-loss
bound you accept. A backup that has never been restored, a failover that has
never been triggered and a canary that has never rejected a bad build are all
plans, not evidence.

The numbers in this page come from four Phase 10 labs and three Phase 9 labs.
They are single-host observations, not SLAs. Each section says which one.

## Workflow

### 1. Write the recovery contract first

| Term | Definition | How to measure it |
| --- | --- | --- |
| RTO | Time from failure to restored service | wall clock from injection to first successful request |
| RPO | Maximum data loss measured in time or rows | acked rows before failure minus rows present after recovery |
| MTTR | Mean time to repair across incidents | incident records, not a single drill |
| MTTD | Mean time to detect | injection timestamp to alert timestamp |
| Error budget | Allowed unreliability for the SLO window | `1 - SLO` times window |

An RTO without a workload is meaningless. "Failover in 1.8 s" means one primary
kill under light write load with a warm standby; it does not mean 1.8 s at
10,000 writes per second with a cold cache.

### 2. Separate backup, restore test and disaster recovery

These are three different claims:

1. **Backup exists.** A file or archive was produced. Weakest.
2. **Restore works.** The backup was restored into a disposable target and the
   data was verified. This is the minimum defensible claim.
3. **DR works.** The restore happened on separate infrastructure, within the
   RTO, with the application reconfigured and traffic served. Strongest.

Phase 9 `labs/linux-service-recovery` executed a destructive PostgreSQL restore
from PITR, Redis persistence recovery, NATS durable-consumer restart and a
migration rollback. Phase 10 `labs/postgres-cluster-failover` executed a PITR
restore into a fourth container and asserted the target boundary. Neither moved
the backup off the host, and neither served production traffic from the restored
copy.

A restore checklist:

```bash
# 1. restore into a disposable target, never over the source
pg_basebackup -h backup-host -D /restore -Fp -Xs -P
# 2. apply archive WAL to the target time
#    restore_command = 'cp /archive/%f %p'
#    recovery_target_time = '...'
# 3. verify row counts and a schema digest
psql -h /restore -c 'select count(*) from orders;'
pg_dump --schema-only -h /restore | sha256sum
# 4. verify the boundary: rows written after the target must be absent
psql -h /restore -c "select count(*) from orders where id > 170;"
# 5. record restore duration and the target LSN
```

If step 4 returns nonzero, the restore overshot or the target time was wrong.
Both are failures, not rounding.

### 3. Measure failover instead of asserting it

Phase 10 PostgreSQL, one recorded run:

```text
p10_pg_failover=ok promoted=p10pg-replica1 recovery_ms=1509 lost_acknowledged_rows=0 acked_lsn=0/8003668 promoted_receive_lsn=0/8003668
p10_pg_switchover=ok ... attempts=40 committed=40 failed_writes=0 downtime_ms=1265
```

The RTO observation is 1,793 ms for an unplanned `SIGKILL`, 1,788 ms for a
planned switchover with 40 writes in flight. RPO is zero for acknowledged rows
because the cluster used synchronous quorum. The two transient errors during
switchover are part of the result: a client that does not retry saw them.

Broker recovery, one recorded run per family:

| Family | Observation | What it means |
| --- | --- | --- |
| Kafka | leader kill, `lost=0` over 40 records, ISR returned to 3 | acknowledged records survived one broker loss |
| RabbitMQ | 30/30 preserved after quorum leader kill; split healed | quorum queue survived one node loss |
| NATS | 25 messages, `lost=0`; restart resync | R3 stream survived one node loss |
| Redis | `WAIT`-acked write preserved; fire-and-forget write lost | durability depends on the client contract |

The Redis pair is the most useful reliability lesson in the set: the same
cluster preserved one write and lost another because the clients asked for
different guarantees.

Network detection, one recorded run:

```text
backend stopped:  1741 ms to DOWN, 0 client errors
bridge partition: 1756 ms to detect, 414 ms to recover
```

The load balancer's health-check interval and fall count set the detection
floor. If `inter 500ms fall 2`, do not claim sub-second detection.

### 4. Run chaos experiments with a hypothesis and an abort condition

A chaos experiment is not "kill something and see". Template:

```yaml
name: primary-kill
steadyState:
  metric: checkout_success_rate
  threshold: ">= 0.99"
  window: 10m
hypothesis: >
  Killing the PostgreSQL primary causes at most 2 s of failed writes and no
  acknowledged-row loss, because one synchronous standby is promoted.
method:
  action: docker kill p10pg-primary
  blastRadius: one container, one database, one host
abort:
  - host_memory_used_pct > 90
  - disk_free_gb < 5
  - unrelated_lab_containers_running == true
measure:
  - recovery_ms
  - lost_acknowledged_rows
  - client_error_count
cleanup: ./scripts/cleanup.sh
```

The abort condition matters as much as the injection. On a shared workstation,
a chaos run that exhausts memory corrupts every other measurement.

Start with one failure, one variable, one measurement. Then increase scope:
process kill, container kill, network unlink, latency, loss, disk fill, clock
skew. Record the run even when it fails; an aborted experiment with a reason is
better evidence than a deleted one.

### 5. Degrade gracefully instead of failing completely

Patterns, in order of preference:

1. **Load shedding.** Reject low-priority work early with 429/503 and
   `Retry-After`; keep the critical path.
2. **Fallback.** Serve cached or stale data with an explicit freshness header.
3. **Bulkhead.** Isolate pools and threads per dependency so one slow dependency
   does not consume all workers.
4. **Circuit breaking.** Fail fast when a dependency is known bad; probe to
   recover.
5. **Feature disable.** Turn off a non-essential feature behind a flag rather
   than taking the service down.

Every degradation needs a signal. A fallback that silently serves stale data
turns a visible outage into a correctness incident.

### 6. Roll out gradually and gate on metrics

A rolling deployment replaces instances in batches. The important parameters
are the batch size, the readiness check and the rollback trigger:

```yaml
# Kubernetes-shaped, illustrative
strategy:
  rollingUpdate:
    maxSurge: 1
    maxUnavailable: 0
minReadySeconds: 10
progressDeadlineSeconds: 300
```

`maxUnavailable: 0` keeps capacity during the roll. `progressDeadlineSeconds`
stops a stuck rollout instead of leaving half the fleet on the new version.

Canary:

```text
1. deploy v2 to 5% of traffic
2. compare error rate, p95 latency and saturation against v1 for N minutes
3. promote to 25%, 50%, 100% only if the gates hold
4. roll back automatically if the error rate exceeds the baseline by X
```

Phase 9 `labs/production-delivery` executed a local OCI registry publish, a
staging blue/green switch, a canary, rejection of an unhealthy candidate and a
verified rollback. That is a real local pipeline; it is not a Kubernetes
controller, a service mesh or production traffic.

### 7. Measure capacity with load and soak, not with a demo

Three different tests:

| Test | Question | Duration | Signal |
| --- | --- | --- | --- |
| Load | What is the throughput at SLO? | minutes | latency percentiles, errors, saturation |
| Stress | Where does it break? | until failure | first bottleneck, queue growth |
| Soak | What degrades over time? | hours | memory, fds, disk, latency drift |

A single request timing is not a load test. A 180-frame GPU benchmark is not a
service capacity test. Record the workload, concurrency, payload size, dataset
size and host resources with every result.

Little's Law is the sanity check:

```text
concurrency = throughput × latency
```

If 100 concurrent clients see 200 ms latency, throughput is about 500 req/s. A
number that violates this is measuring something else.

### 8. Isolate resources so one workload cannot take the host

Containers:

```bash
docker run --memory=512m --memory-swap=512m --cpus=1.5 --pids-limit=256 ...
```

systemd:

```bash
systemd-run --scope -p MemoryMax=512M -p CPUQuota=150% ./service
```

Kernel and disk:

```bash
ulimit -n 4096
ionice -c3 -p "$PID"
tc qdisc add dev eth0 root tbf rate 50mbit burst 32kbit latency 400ms
```

Isolation is what makes a failure local. Without it, a memory leak in one
service becomes a host outage and every other measurement on the machine is
invalid.

### 9. Clean up and prove it

Every experiment ends with a cleanup check, including on failure:

```bash
docker ps -a --filter 'name=p10' --format '{{.Names}}'
docker network ls --filter 'name=p10'
docker volume ls --filter 'name=p10'
```

The Phase 10 labs assert cleanup in their recorded output
(`cleanup=ok`, `p10_cleanup=ok containers=0 networks=0`). A leaked container or
volume is a failed run even when the evidence lines passed, because the next
run no longer starts from a known state.

## Failure modes

| Symptom | Mechanism | Detection | Mitigation |
| --- | --- | --- | --- |
| RTO longer than promised | Cold cache, DNS TTL, connection pool re-establishment | Timed drill | Warm standby, pre-warmed pools, lower TTL |
| Backup restores but app fails | Schema or extension mismatch, credentials, config drift | Restore into a disposable app stack | Test the full stack, not just the database |
| Failover loses acked rows | Async replication, promotion of lagging replica | Compare acked LSN with promoted replay LSN | Synchronous quorum or documented RPO |
| Split brain | Old primary still writable | Two primaries, divergent timelines | Fencing, quorum, routing check |
| Canary passes a bad build | Gate uses only error rate, not latency or saturation | Compare multiple signals | Multi-signal gates, longer window |
| Rollback fails | Database migration is not backward compatible | Rollback drill | Expand/contract migrations, versioned schema |
| Soak reveals a leak | Unbounded cache, fd leak, connection leak | Memory/fd trend over hours | Bounds, restarts with drain, profiling |
| One service takes the host | No memory/CPU limits | Host OOM, latency across services | cgroups, quotas, bulkheads |
| Experiment corrupts other work | No abort condition or isolation | Cross-lab failures | Dedicated host or namespace, abort thresholds |
| Cleanup leaves state | Failure path skipped teardown | Container/volume/network listing | `trap`/`finally`, idempotent cleanup, assert zero |

## Validation

Executed and recorded:

- `labs/postgres-cluster-failover`: primary kill with `lost_acknowledged_rows=0`
  and a measured `recovery_ms=1509`; planned switchover `downtime_ms=1265`,
  `failed_writes=0`; PITR `post_target_rows=0`.
- `labs/broker-cluster-recovery`: Kafka `lost=0`; RabbitMQ 30/30 preserved and
  partition healed; NATS `lost=0` and resync; Redis acked versus unacknowledged
  write distinction.
- `labs/network-partition-recovery`: 1,716 ms to mark a dead backend DOWN;
  1,817 ms to detect a bridge partition, 404 ms to recover.
- `labs/incident-disaster-recovery`: payment kill detected in 184 ms, alert
  routed after 8.2 s, circuit-breaker fast failure in 4.7 ms, recovery in
  12.4 s; PostgreSQL primary kill with a 2.5 s RTO and zero lost acknowledged
  rows; backup restored with an equal checksum; canary 10/50/100% and a
  bad-build rollback with zero failures; 60 s soak of 8,290 requests at p95
  42.7 ms; Redis eviction with checkout still succeeding; 19-event timeline and
  a generated RCA.
- `labs/linux-service-recovery` (Phase 9): PostgreSQL PITR and destructive
  restore, Redis persistence, NATS durable consumer restart, migration rollback.
- `labs/production-delivery` (Phase 9): local registry, blue/green, canary,
  unhealthy rejection, rollback.

Not executed:

- **Real disaster recovery.** No second host, no off-site backup, no region
  failure, no DNS or traffic-manager cutover.
- **Long soak or throughput benchmark.** The incident lab's soak is 60 seconds
  at roughly 140 requests per second; there is no hours-long run, no memory/fd
  trend beyond its peak sample, and no throughput ceiling measurement.
- **Kubernetes rollout or service mesh.** The rolling/canary description is a
  procedure; only a local blue/green and canary were executed.
- **Automated failover manager.** Promotion in the lab is harness-driven, not
  Patroni, repmgr or an operator.
- **Backup encryption, immutability and retention.** The archive is a local
  volume.
- **Multi-tenant isolation under contention.** cgroup limits are described, not
  benchmarked against a noisy neighbour.

## Sources and related pages

- Principles of Chaos: <https://principlesofchaos.org/>.
- SRE release engineering:
  <https://sre.google/sre-book/release-engineering/>.
- Canarying releases: <https://sre.google/workbook/canarying-releases/>.
- Kubernetes Deployments:
  <https://kubernetes.io/docs/concepts/workloads/controllers/deployment/>.
- PostgreSQL continuous archiving:
  <https://www.postgresql.org/docs/17/continuous-archiving.html>.
- Docker resource constraints:
  <https://docs.docker.com/engine/containers/resource_constraints/>.
- `systemd-run`: <https://www.freedesktop.org/software/systemd/man/latest/systemd-run.html>.
- `stress-ng`: <https://github.com/ColinIanKing/stress-ng>.
- Phase 8 recovery page:
  [../linux-production/reliability-recovery.md](../../platforms/linux/production-reliability-recovery.md).
- Database failover detail: [distributed-databases.md](../databases/distributed-databases.md).
- Broker guarantees: [broker-clusters.md](../networking/broker-clusters.md).
- Network failure modes: [network-reliability.md](../networking/network-reliability.md).
- Incident timelines and SLOs:
  [observability-and-incidents.md](observability-and-incidents.md).
- Scale map: [index.md](scale-index.md).
