---
title: "Messaging infrastructure: RabbitMQ, Kafka, Redis Streams and NATS JetStream delivery semantics"
topic: "engineering/networking/messaging-brokers"
scope: "How four real brokers differ in acknowledgement, consumer groups, lag, retries, dead letters, persistence, ordering and backpressure, with observed single-node evidence and the production properties that were not tested"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.rabbitmq.com/docs/confirms
  - https://www.rabbitmq.com/docs/dlx
  - https://www.rabbitmq.com/docs/quorum-queues
  - https://kafka.apache.org/documentation/
  - https://redis.io/docs/latest/develop/data-types/streams/
  - https://docs.nats.io/nats-concepts/jetstream
related:
  - references/engineering/production/distributed-systems.md
  - references/engineering/databases/advanced-databases.md
  - references/platforms/linux/production-reliability-recovery.md
  - references/platforms/linux/infrastructure-index.md
  - references/engineering/method/evidence-model.md
---

# Messaging infrastructure

## Contents

- [Workflow](#workflow)
- [Failure modes](#failure-modes)
- [Validation](#validation)
- [Security and operational notes](#security-and-operational-notes)
- [Sources and related pages](#sources-and-related-pages)

A broker is not a queue with a different logo. RabbitMQ acknowledges individual
messages on a queue, Kafka tracks a consumer group's committed offset in a
partitioned log, Redis Streams tracks a pending entries list per consumer group,
and NATS JetStream combines a stream, a durable consumer and server-side
duplicate suppression. Those models produce different answers to "where is the
message?", "who will redeliver it?" and "what happens when the broker restarts?"

This page is based on `labs/messaging-brokers`, which runs each broker as a real
single-node container with a small set of messages, records the observed values,
and tears the container and volume down. The numbers are single-run observations
on one host, not a benchmark.

## Workflow

### 1. Fix the delivery question before choosing a broker

| Requirement | RabbitMQ | Kafka | Redis Streams | NATS JetStream |
| --- | --- | --- | --- | --- |
| Per-message ack | yes (basic.ack/nack) | offset commit (batch/async) | XACK per entry | ack per message |
| Consumer group position | queue consumers compete | committed offset per group | last-delivered ID + PEL | durable consumer state |
| Replay old messages | not from a queue by default | yes, seek offset | yes, XRANGE | yes, by sequence/time |
| Broker dead-letter | exchange + routing key | no built-in DLQ | no built-in DLQ | no built-in DLQ |
| Duplicate suppression | no (consumer dedupe) | idempotent producer only | no | `Nats-Msg-Id` window |
| Ordering | per queue, with competing consumers not guaranteed | per partition | per stream entry | per subject/stream |
| Backpressure primitive | queue max-length + reject-publish | `max.poll.records`, fetch limits | `MAXLEN`, consumer count | `MaxAckPending`, `MaxDeliver` |
| Persistence | durable queue + durable messages | log segments + replication | AOF/RDB | file/memory storage |

The table is a starting point, not a decision. A broker that fits the table can
still fail the workload: a single node has no failover, a queue with competing
consumers does not preserve global order, and a log with one partition cannot
scale consumer parallelism.

### 2. Run one broker at a time

Each scenario gets its own container, network and named volume. That prevents a
failed run from leaving an offset, consumer group, pending entry or AOF file
that changes the next result. The lab uses:

```text
rabbitmq:4.4.1-management-alpine
apache/kafka:4.4.0          (KRaft, one combined broker/controller)
redis:7.4-alpine           (AOF everysec)
nats:2.15.3-alpine         (JetStream file storage)
```

Containers are limited to 768 MiB (Kafka 1536 MiB) and 1.5 CPUs, publish only on
`127.0.0.1`, and carry a lab label so cleanup can target exactly them. A broker
that starts is not ready: readiness is a client-level operation, not an open
socket.

### 3. Prove delivery, not a publish return

A publish call can succeed while the message is lost (no durable queue, no
confirms, a consumer that never sees it). The scenarios consume the messages and
count distinct payload IDs:

```text
rabbitmq_delivery=ok published=40 consumed=40 distinct=40
kafka_delivery=ok produced=30 consumed=30 partitions=3
redis_delivery=ok added=30 read=30 stream=memory
nats_delivery=ok published=30 consumed=30 pending=0
```

The counts are small on purpose. The test is about semantics, not throughput.

### 4. Distinguish broker and consumer deduplication

Send the same logical message twice and observe what the broker stores:

```text
rabbitmq_duplicates=ok sent=2 distinct_ids=1 deduped=1 via=consumer_message_id
kafka_duplicates=ok produced=2 distinct_ids=1 deduped=1 via=consumer_idempotency
redis_duplicates=not-reported (consumer dedupe by entry id)
nats_duplicates=ok sent=2 stored=1 deduped=1
```

Only NATS JetStream suppressed the duplicate in the broker (`Nats-Msg-Id`
within its duplicate window). RabbitMQ, Kafka and Redis required the consumer to
dedupe by message ID. A claim of "exactly once" based on a publish call is
false; an idempotent consumer is a different guarantee.

Kafka's idempotent producer prevents duplicate *producer retries* within a
session; it does not deduplicate two deliberate sends with the same payload.
The lab does not test Kafka transactions or read-process-write exactly-once.

### 5. Exercise consumer groups and observe the split

```text
rabbitmq_groups=ok consumers=2 delivered=40 split=20/20 registered=2
kafka_groups=ok consumers=2 partitions=3 delivered=30 split=19/11
redis_groups=ok consumers=2 delivered=20 split=10/10
nats_groups=ok queue=workers consumers=2 delivered=20
```

RabbitMQ's competing consumers split a queue; Kafka assigns partitions to
group members (3 partitions cannot split evenly across 2 consumers); Redis and
NATS assign entries/messages to consumers in the group. A split is not a
guarantee of fairness, and a consumer leaving triggers a rebalance whose
duration was not measured.

### 6. Measure lag as the broker defines it

Lag is not one metric:

- **RabbitMQ:** `messages_ready` and `messages_unacknowledged` from
  `rabbitmqctl list_queues`.
- **Kafka:** `end offset - committed offset` per partition, summed.
- **Redis:** `XINFO GROUPS` `lag` field.
- **NATS:** consumer `num_pending` and `num_ack_pending`.

Observed:

```text
rabbitmq_lag=ok ready_before=30 ready_mid=20 ready_after=0
kafka_lag=ok lag_before=10 lag_after=0 committed=30
redis_lag=ok lag_before=20 lag_after=0 drained=20
nats_lag=ok pending_before=30 pending_mid=20 pending_after=0
```

The values are read before and after draining. A broker dashboard that reports
"lag 0" while messages are unacked is reporting the wrong field.

### 7. Test redelivery after a worker disappears

Read messages without acknowledging, close the consumer, and observe another
consumer:

```text
rabbitmq_pending=ok unacked=5 requeued=5 redelivered=yes
kafka_worker_restart=ok uncommitted_redelivered=5 commit=manual
redis_pending=ok unacked=5 claimed=5 redelivered=yes pending_after=0
nats_pending=ok unacked=1 redelivered=yes
```

RabbitMQ requeues when the channel/connection closes. Kafka redelivers from the
last committed offset; the five uncommitted records are read again by the new
group member. Redis requires `XAUTOCLAIM` (or `XCLAIM`) to move the pending
entries to another consumer. NATS redelivers after the ack wait.

A worker restart is not a broker restart. The next test is the broker's.

### 8. Bound retries and route dead letters

```text
rabbitmq_retry=ok attempts=3 dlq=1 x_death=1 reason=rejected
kafka_retry=ok attempts=3 dlt=1 topic=jobs.dlt
redis_retry=ok attempts=3 dlq=1 stream=jobs:dead
nats_retry=ok max_deliver=3 deliveries=3 dlq=1
```

Only RabbitMQ has a broker-side dead-letter exchange with `x-death` metadata.
Kafka, Redis and NATS require the worker to publish the failed message to a
dead-letter topic/stream/copy after a bounded number of attempts. NATS enforces
`MaxDeliver=3`; the worker writes the dead copy because JetStream has no DLQ.
The pattern is application-level for three of four brokers; a page that says
"Kafka DLQ" without naming the application convention is incomplete.

### 9. Restart the broker and measure recovery

```text
rabbitmq_restart=ok persisted=yes messages=10 recovery_ms=3190
kafka_restart=ok persisted=yes messages=10 recovery_ms=3417 kraft=single-node
redis_restart=ok persisted=yes entries=10 recovery_ms=160 aof=everysec
nats_restart=ok persisted=yes messages=10 recovery_ms=333 storage=file
```

Recovery time is measured from the restart command to the first successful
consume of a message published before the restart. It is host-specific and
single-run. Kafka's KRaft startup and RabbitMQ's boot dominate; Redis and NATS
start faster here. None of these numbers predicts a production restart.

Persistence configuration matters: Redis AOF `everysec` can lose up to one
second of writes on a crash; the lab uses a graceful stop/start, not a
`kill -9`. RabbitMQ durable queues and persistent messages survive, but quorum
queues and replication were not tested. Kafka replication factor is 1; a broker
loss is a data loss.

### 10. Check ordering within the unit that guarantees it

```text
rabbitmq_ordering=ok messages=50 order=preserved
kafka_ordering=ok messages=50 partitions=1 order=preserved
redis_ordering=ok entries=50 order=preserved
nats_ordering=ok messages=50 order=preserved
```

Ordering is per queue, per partition, per stream or per subject. Kafka with 3
partitions and multiple producers does not guarantee a global order. RabbitMQ
with competing consumers does not guarantee processing order even if the queue
is FIFO. The test uses one partition/queue/stream and one producer to isolate
the guarantee.

### 11. Make backpressure visible

```text
rabbitmq_backpressure=ok published=25 retained=10 dropped=15 policy=max-length=10,reject-publish
kafka_backpressure=ok max_poll_records=5 batch=5 lag=15 published=20
redis_backpressure=ok published=25 retained=10 trimmed=15 policy=MAXLEN=10
nats_backpressure=ok max_ack_pending=1 observed_pending=1 blocked=yes
```

Each broker applies a different mechanism. RabbitMQ rejects new publishes at
the queue limit, Redis trims old entries, Kafka limits how many records a poll
returns (lag grows), and NATS blocks the next fetch while `MaxAckPending` is
saturated. A generic "the queue is full" statement hides which messages were
dropped, delayed or refused.

## Failure modes

| Symptom | Likely cause | Diagnosis |
| --- | --- | --- |
| Publish succeeds, consumer sees nothing | non-durable queue, no binding, wrong routing key | list queues/bindings; publish with confirms |
| Duplicate processing after reconnect | ack lost, at-least-once delivery | dedupe by message ID; check ack timing |
| Lag never reaches zero | unacked messages, stuck consumer, wrong offset | inspect ready vs unacked, PEL, group offsets |
| Message redelivered forever | poison message, no retry bound | add attempt count and DLQ/DLT |
| Broker restart loses messages | non-durable queue/topic, no persistence | declare durable, use persistent messages |
| Kafka consumer rebalance loop | session timeout too low, processing too slow | increase `max.poll.interval.ms`, reduce batch |
| Redis pending entries grow | consumer crashed without XACK | `XPENDING`, `XAUTOCLAIM` |
| NATS redelivery storm | ack wait too short, handler slow | increase `AckWait`, bound `MaxDeliver` |
| Ordering broken | multiple partitions/consumers | use one partition or a partition key |

## Validation

The lab's steps assert:

1. pinned client dependencies and a virtualenv;
2. nine broker-free contract tests (pinned versions, versioned images,
   loopback ports, limits, label-scoped cleanup);
3. RabbitMQ delivery, lag, duplicates, groups, pending, DLX, ordering,
   backpressure and restart;
4. Redis delivery, lag, groups, PEL claim, retry stream, ordering, MAXLEN and
   AOF restart;
5. NATS delivery, lag, dedupe, queue group, ack-wait redelivery, MaxDeliver,
   ordering, MaxAckPending and file-storage restart;
6. Kafka delivery, duplicates, groups, committed offsets, lag, worker restart,
   DLT, ordering, poll backpressure and KRaft restart.

### What this does not prove

- **Clustering or failover.** Every broker is one node. No RabbitMQ quorum
  queue, Kafka replication factor > 1, Redis Sentinel/Cluster or NATS cluster.
- **TLS, SASL, mTLS or ACLs.** No broker connection was authenticated or
  encrypted.
- **Exactly-once.** NATS proves broker-side duplicate suppression in one
  window; Kafka's idempotent producer is enabled but transactions were not
  tested; RabbitMQ and Redis dedupe in the consumer.
- **Crash durability.** Restarts are graceful stop/start, not `kill -9` or a
  power loss. AOF `everysec` and Kafka's unflushed tail can lose writes.
- **Throughput or latency.** The messages are small and the counts are tiny.
  No benchmark, soak, network partition, disk-full or broker crash test.
- **Global ordering.** Ordering is only within one queue/partition/stream/
  subject.
- **Managed services.** No cloud broker, hosted queue or Kubernetes operator.

## Security and operational notes

- Containers bind to `127.0.0.1` only. The management UI is not exposed.
- Test credentials are scoped to the disposable container; no production
  credential is used.
- Message payloads are synthetic IDs and counters; no personal data.
- A broker volume persists across a container restart by design. Cleanup removes
  it by lab label, not by a broad `docker volume prune`.
- In production, enable TLS/SASL, ACLs, resource limits and monitoring before
  trusting any of these semantics under load.

## Sources and related pages

- RabbitMQ confirms, dead-lettering and quorum queues:
  <https://www.rabbitmq.com/docs/confirms>, <https://www.rabbitmq.com/docs/dlx>.
- Kafka documentation: <https://kafka.apache.org/documentation/>.
- Redis Streams: <https://redis.io/docs/latest/develop/data-types/streams/>.
- NATS JetStream: <https://docs.nats.io/nats-concepts/jetstream>.
- Distributed systems background: `references/engineering/production/distributed-systems.md`.
- Phase 8 service recovery: `references/platforms/linux/production-reliability-recovery.md`.
- Evidence model: [evidence-model.md](../method/evidence-model.md).
- Infrastructure map: [index.md](../../platforms/linux/infrastructure-index.md).
