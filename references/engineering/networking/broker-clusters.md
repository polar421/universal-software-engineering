---
title: "Broker clusters: Kafka KRaft, RabbitMQ quorum queues, NATS JetStream and Redis Sentinel"
topic: "engineering/networking/broker-clusters"
scope: "How four broker families replicate and elect leaders, what each delivery guarantee actually means, how to measure failover and loss, and which failures a single-host three-container cluster cannot reproduce"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://kafka.apache.org/documentation/#replication
  - https://kafka.apache.org/documentation/#design_ha
  - https://www.rabbitmq.com/docs/quorum-queues
  - https://www.rabbitmq.com/docs/partitions
  - https://docs.nats.io/running-a-nats-service/configuration/clustering/jetstream_clustering
  - https://docs.nats.io/using-nats/developer/develop_jetstream/model_deep_dive
  - https://redis.io/docs/latest/operate/oss_and_stack/management/replication/
  - https://redis.io/docs/latest/operate/oss_and_stack/management/sentinel/
related:
  - references/engineering/operations/scale-index.md
  - references/engineering/databases/distributed-databases.md
  - references/engineering/operations/reliability-engineering.md
  - references/engineering/networking/messaging-brokers.md
  - references/engineering/production/distributed-systems.md
---

# Broker clusters

A broker with a replication factor of three is not automatically safe. Kafka can
be configured to accept writes that only one replica has; RabbitMQ can lose a
classic queue's contents on node loss; NATS can acknowledge a publish before a
quorum stores it; Redis can acknowledge a write that the promoted replica never
received. The guarantee is a property of the configuration and the client's
acknowledgement contract, not of the product name.

`labs/broker-cluster-recovery` ran four three-node families on one host: Kafka
4.4.0 in KRaft mode, RabbitMQ 4.4.1 with quorum queues, NATS 2.15.3 with a
JetStream R3 stream, and Redis 7.4 with two replicas plus three Sentinels. Each
phase killed a leader and measured what survived. The cluster is real
multi-node process topology; it is not multi-machine.

## Workflow

### 1. Write down the guarantee before choosing a broker

| Family | Replication unit | Acknowledgement that matters | Loss window if misconfigured |
| --- | --- | --- | --- |
| Kafka | partition log, ISR | `acks=all` + `min.insync.replicas` | leader elected from out-of-sync replica |
| RabbitMQ | quorum queue (Raft) | publisher confirm after quorum write | classic queue on a lost node |
| NATS JetStream | stream replica set (Raft) | publish ack after Raft quorum | stream with `replicas=1` |
| Redis | primary → replicas (async) | `WAIT` or Sentinel + `min-replicas-to-write` | failover promotes a lagging replica |

"Exactly once" is a pipeline property, not a broker setting. Kafka transactions
and idempotent producers, RabbitMQ deduplication with a message ID, NATS
`Nats-Msg-Id` dedupe and Redis consumer-side idempotency all solve different
parts of it.

### 2. Kafka: size the ISR and refuse writes without a quorum

```bash
kafka-topics.sh --bootstrap-server kafka1:9092 \
  --create --topic orders --partitions 3 --replication-factor 3 \
  --config min.insync.replicas=2
```

Producer:

```properties
acks=all
enable.idempotence=true
max.in.flight.requests.per.connection=5
retries=2147483647
delivery.timeout.ms=120000
```

With `acks=all` and `min.insync.replicas=2`, a partition with only one in-sync
replica rejects the write with `NOT_ENOUGH_REPLICAS` instead of silently
accepting it. That refusal is the guarantee. The lab proves it and proves the
offset did not advance:

```text
p10_kafka_quorum=refused min_isr=2 offsets_before=1 offsets_after=1 producer_exit=1 reason=broker_unavailable
```

KRaft separates the controller quorum from the broker role. In a three-node
combined deployment each node is both broker and controller; losing one node
leaves a controller majority of two. Losing two stops metadata changes even if
one broker still holds data. The lab kills one broker, waits for ISR to return
to three, and consumes from the beginning:

```text
p10_kafka_failover=ok killed=... recovery_ms=... lost=0 messages=40
```

`lost=0` is a record-count check over IDs 1–40, not an offset-by-offset audit.

Do not enable `unclean.leader.election.enable=true` to improve availability
unless you have measured the data loss you are accepting. It elects an
out-of-sync replica and discards the divergent tail.

### 3. RabbitMQ: use quorum queues and confirms

```bash
rabbitmqadmin declare queue name=orders durable=true \
  arguments='{"x-queue-type":"quorum"}'
```

Quorum queues replicate through Raft and need a majority (two of three) to
accept a publish. Publisher confirms must be enabled, otherwise the broker's
acknowledgement says nothing about replication:

```python
channel.confirm_delivery()
channel.basic_publish(exchange="", routing_key="orders", body=body,
                      properties=pika.BasicProperties(delivery_mode=2))
```

Partition handling is a cluster policy:

```conf
cluster_partition_handling = pause_minority
```

`pause_minority` makes the minority side stop serving rather than diverge.
`autoheal` lets the majority continue and reconciles later, which can lose
messages that the minority accepted. The lab uses a real bridge disconnect,
shows the majority still serving while the isolated node sees a one-node
cluster, then heals and resyncs:

```text
p10_rabbit_partition=ok served=yes isolated=yes node=p10brk-rabbit2
p10_rabbit_partition_heal=ok resync=yes members=3
```

The isolated node's own `cluster_status` is evidence of what that node believed,
not an external packet capture. The lab is honest about that distinction.

Dead-lettering is an application topology, not a broker guarantee:

```bash
rabbitmqadmin declare exchange name=orders.dlx type=direct
rabbitmqadmin declare queue name=orders.dead durable=true \
  arguments='{"x-queue-type":"quorum"}'
rabbitmqadmin declare binding source=orders.dlx destination=orders.dead \
  routing_key=orders
```

Set `x-dead-letter-exchange` on the work queue and a delivery limit
(`x-delivery-limit`) so a poison message moves aside instead of looping. A DLQ
without an owner, an alert and a replay procedure is a graveyard.

### 4. NATS JetStream: R3 and a dedupe window

```bash
nats stream add P10 --subjects 'p10.events' --replicas 3 \
  --storage file --retention limits --max-age 1h
```

A publish is acknowledged after the stream's Raft group stores it on a quorum.
`--replicas 1` is the default in many examples and is not durable against node
loss. The lab creates R3, kills the stream leader, consumes from the start and
then restarts the killed peer:

```text
p10_nats_cluster=ok nodes=3 replicas=3 stream=P10
p10_nats_failover=ok killed=... recovery_ms=... messages=25 lost=0
p10_nats_restart=ok node=... replicas=3 resync=yes
```

`info.cluster.replicas` lists followers only; a replica count of three includes
the leader. The lab's readiness check waits for a meta leader and reconnects to
it before creating the stream, because a static route mesh can form before the
RAFT meta group elects.

Duplicate suppression is opt-in per message:

```text
Nats-Msg-Id: order-12345
```

The stream's `duplicate-window` (default two minutes) drops a repeated ID inside
the window. Outside the window it is a new message. That is not exactly-once
delivery; it is a bounded dedupe cache, and the consumer still needs an
idempotency key.

### 5. Redis: know which write you are acknowledging

Redis replication is asynchronous. A primary can acknowledge a write that no
replica has applied. Sentinel promotes a replica after a quorum of Sentinels
agree the primary is down, but it cannot recover the missing tail.

The lab demonstrates both sides deliberately:

```text
p10_redis_durable=ok acked_write=preserved replicas_acked=2
p10_redis_sentinel=ok replicas=2 promotion_ms=3470 last_write=lost new_master=...
p10_redis_last_write=lost acked_write=preserved replication=async networking=severed unacknowledged=yes
```

The preserved write used `WAIT 1 5000` before returning to the caller. The lost
write was fire-and-forget and the lab severed both replication links before the
kill, so the loss is deterministic rather than a race. Both lines are the point:
durability depends on what the client asked for.

Sentinel configuration:

```conf
sentinel monitor p10master 172.28.0.10 6379 2
sentinel down-after-milliseconds p10master 3000
sentinel failover-timeout p10master 60000
sentinel parallel-syncs p10master 1
```

`quorum 2` of three Sentinels is the agreement needed to start a failover, not
the majority needed to elect a leader among replicas. Add
`min-replicas-to-write 1` and `min-replicas-max-lag 10` on the primary if you
would rather refuse writes than accept ones that cannot be replicated.

### 6. Consumer recovery and lag

A broker failover is only half the recovery. Consumers must reconnect, rejoin
groups, and resume from committed offsets.

Kafka:

```bash
kafka-consumer-groups.sh --bootstrap-server kafka1:9092 \
  --describe --group orders-worker
```

`LAG` per partition is `log-end-offset - current-offset`. A consumer that
commits after processing is at-least-once; a crash between processing and commit
replays the batch. That is why the consumer needs an idempotent sink.

RabbitMQ quorum queues redeliver unacked messages after a consumer dies; the
`x-delivery-limit` moves a repeatedly failing message to the DLQ. NATS explicit
acks redeliver after `ack_wait`; `max_deliver` bounds the loop. Redis Streams
consumer groups track a pending entries list with `XPENDING` and `XCLAIM`; the
lab does not exercise Streams, only replication and Sentinel.

Backpressure is a capacity decision:

- Kafka: bounded `max.poll.records`, pause/resume partitions, monitor consumer
  lag against time, not just count.
- RabbitMQ: `prefetch_count`, queue length limits, memory alarms; a full queue
  blocks publishers rather than dropping by default.
- NATS: `max_msgs`, `max_bytes`, discard policy, consumer `max_ack_pending`.
- Redis: `maxmemory-policy`, stream `MAXLEN`, client output buffer limits.

## Failure modes

| Symptom | Mechanism | Detection | Mitigation |
| --- | --- | --- | --- |
| Kafka producer gets `NOT_ENOUGH_REPLICAS` | Fewer than `min.insync.replicas` in ISR | Producer error, `UnderReplicatedPartitions` | Restore the replica; do not lower min ISR under pressure |
| Kafka loses the tail after failover | Unclean leader election | Divergent offsets, consumer gaps | Keep unclean election disabled; accept unavailability |
| RabbitMQ quorum queue unavailable | No majority of Raft group | Queue leader unavailable, `rabbitmqctl cluster_status` | Three or five nodes across failure domains |
| RabbitMQ split-brain | Partition policy allows both sides | Two nodes claim leadership | `pause_minority`; fencing; monitor partitions |
| NATS publish acked then lost | Stream replicas=1 | Stream info, consumer gap | `--replicas 3`, file storage, quorum |
| NATS duplicate after reconnect | Publish retried without `Nats-Msg-Id` | Duplicate business keys | Dedupe ID plus idempotent consumer |
| Redis acked write lost | Async replication and failover | `WAIT` not used, replica offset behind | `WAIT`, `min-replicas-to-write`, or a durable store |
| Sentinel flapping | Too-aggressive `down-after-milliseconds` | Repeated failovers, logs | Tune timeouts, quorum, network stability |
| Consumer storm after failover | All consumers rejoin at once | Rebalance latency, CPU | Static membership, backoff, incremental cooperative rebalance |
| DLQ grows silently | Poison messages, no owner | Queue depth alert | Alert, replay tooling, delivery limit, schema validation |
| Broker disk full | Retention, large messages, no quotas | Disk alert, write errors | Quotas, retention, tiered storage, capacity plan |

## Validation

Recorded artifacts from `labs/broker-cluster-recovery` (one run; timings vary):

| Phase | Measured | Artifact |
| --- | --- | --- |
| Kafka | RF 3, ISR 3, 3 partitions; failover with `lost=0`; min-ISR refusal left the offset unchanged | `artifacts/kafka.json` |
| RabbitMQ | 3 nodes; 30/30 messages preserved; partition served, isolated and healed | `artifacts/rabbit.json` |
| NATS | 3 nodes, R3; 25 messages, `lost=0`; restart resync; partition active replicas 2 | `artifacts/nats.json` |
| Redis | 2 replicas; `WAIT`-acked write preserved; fire-and-forget write lost; Sentinel promotion | `artifacts/redis.json` |

The aggregate run printed `p10_broker_summary=ok ... multi_machine=no`, and
cleanup removed every container and the network. That `multi_machine=no` is not
decoration: all four clusters shared one kernel, one disk and one Docker bridge.

What this does not prove:

- **Multi-machine or rack failure.** A host crash stops all three nodes.
- **TLS, SASL or authorization.** The lab uses plaintext listeners and lab
  credentials.
- **Throughput, soak or capacity.** Message counts are tens, not millions.
- **Rolling upgrades.** Broker version skew and rolling restart are not tested.
- **Managed services or Kubernetes.** No operator, no cloud broker.
- **Redis Cluster.** Only primary/replica plus Sentinel; sharding and `MOVED`
  redirection are out of scope.
- **Exactly-once end to end.** Dedupe and idempotence are discussed as
  mechanisms, not proven across a consumer sink.

## Sources and related pages

- Kafka replication and ISR:
  <https://kafka.apache.org/documentation/#replication>.
- Kafka design and high availability:
  <https://kafka.apache.org/documentation/#design_ha>.
- RabbitMQ quorum queues: <https://www.rabbitmq.com/docs/quorum-queues>.
- RabbitMQ partitions: <https://www.rabbitmq.com/docs/partitions>.
- NATS JetStream clustering:
  <https://docs.nats.io/running-a-nats-service/configuration/clustering/jetstream_clustering>.
- NATS JetStream model:
  <https://docs.nats.io/using-nats/developer/develop_jetstream/model_deep_dive>.
- Redis replication:
  <https://redis.io/docs/latest/operate/oss_and_stack/management/replication/>.
- Redis Sentinel:
  <https://redis.io/docs/latest/operate/oss_and_stack/management/sentinel/>.
- Phase 9 broker page:
  [../linux-infrastructure/messaging-brokers.md](messaging-brokers.md).
- Distributed systems background:
  `references/engineering/production/distributed-systems.md`.
- Database replication: [distributed-databases.md](../databases/distributed-databases.md).
- Reliability and RTO/RPO: [reliability-engineering.md](../operations/reliability-engineering.md).
- Scale map: [index.md](../operations/scale-index.md).
