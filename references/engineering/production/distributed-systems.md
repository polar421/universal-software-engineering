---
title: "Distributed systems in production: contracts, delivery and recovery"
topic: "engineering/production/distributed-systems"
scope: "Choose service boundaries and transports, run queues and streams, and design idempotent, retryable, backpressured and observable interactions that survive partial failure"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://martinfowler.com/articles/microservices.html
  - https://grpc.io/docs/what-is-grpc/core-concepts/
  - https://kafka.apache.org/documentation/
  - https://www.rabbitmq.com/docs/confirms
  - https://docs.nats.io/nats-concepts/jetstream
  - https://redis.io/docs/latest/develop/data-types/streams/
  - https://microservices.io/patterns/data/saga.html
  - https://microservices.io/patterns/data/transactional-outbox.html
  - https://aws.amazon.com/builders-library/timeouts-retries-and-backoff-with-jitter/
  - https://www.w3.org/TR/trace-context/
related:
  - references/engineering/repository/service-architecture.md
  - references/engineering/architecture/advanced-architecture.md
  - references/application-types/backend-services/distributed-systems.md
  - references/engineering/networking/advanced-networking.md
  - references/engineering/repository/observability-reliability.md
  - references/engineering/production/database-production.md
---

# Distributed systems in production

A distributed system is not a collection of services. It is a set of independent
failure domains that must still produce one coherent user-visible outcome. The
network is part of the program: calls can be slow, messages can arrive twice,
a consumer can die after writing but before acknowledging, and two healthy
replicas can disagree for seconds. Production engineering means designing for
those facts instead of hoping the happy path is typical.

This page owns the **runtime interaction contract**: topology, transport,
delivery semantics, retries, idempotency, consistency and recovery. The decision
to split a repository is in `references/engineering/repository/service-architecture.md`;
protocol and broker internals are in `references/application-types/backend-services/distributed-systems.md`
and `references/engineering/networking/advanced-networking.md`. Read those for mechanism; use this page
when a system must survive real traffic.

## Contents

- [When to use this page](#when-to-use-this-page)
- [When not to use this page](#when-not-to-use-this-page)
- [Workflow](#workflow)
- [1. Choose the topology before the transport](#1-choose-the-topology-before-the-transport)
- [2. Extract a service with a reversible sequence](#2-extract-a-service-with-a-reversible-sequence)
- [3. REST and gRPC have different failure shapes](#3-rest-and-grpc-have-different-failure-shapes)
- [4. Service discovery and configuration](#4-service-discovery-and-configuration)
- [5. Queues, logs and brokers](#5-queues-logs-and-brokers)
- [6. Delivery semantics and the exactly-once myth](#6-delivery-semantics-and-the-exactly-once-myth)
- [7. A duplicate-delivery sequence](#7-a-duplicate-delivery-sequence)
- [8. Idempotency is a data design decision](#8-idempotency-is-a-data-design-decision)
- [9. Retries, backoff, jitter and dead-letter queues](#9-retries-backoff-jitter-and-dead-letter-queues)
- [10. Timeouts, circuit breakers and bulkheads](#10-timeouts-circuit-breakers-and-bulkheads)
- [11. Backpressure is a product requirement](#11-backpressure-is-a-product-requirement)
- [12. Sagas, outbox and distributed transactions](#12-sagas-outbox-and-distributed-transactions)
- [13. Eventual consistency and read-your-writes](#13-eventual-consistency-and-read-your-writes)
- [14. Failure recovery and replay](#14-failure-recovery-and-replay)
- [15. Observability of an interaction](#15-observability-of-an-interaction)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A monolith is being split, or a service is being extracted from a shared table.
- Two components need to communicate across a process or network boundary.
- Events, queues, retries or a saga are being introduced to an existing flow.
- A consumer occasionally charges twice, loses an order or stalls under load.
- A timeout produces duplicate work because the caller cannot tell whether the
  server committed.
- A system needs a recovery procedure after a broker, consumer or dependency
  outage.
- A design review needs evidence for delivery, ordering and consistency claims.

## When not to use this page

- A performance problem caused by one slow query. Fix the query before adding a
  cache, queue or circuit breaker.

## Workflow

1. **Name the user-visible outcome and its owner.** One capability owns the
   decision; other components contribute evidence or side effects.
2. **Draw the failure domains.** Which process can die independently? Which data
   can be lost? Which dependency can be slow without taking the product down?
3. **Choose synchronous or asynchronous interaction.** Synchronous when the
   caller cannot proceed without the answer; asynchronous when it can accept a
   pending state and reconcile later.
4. **Write the contract.** Schema, version, required fields, error semantics,
   timeout, idempotency key, retry policy and compatibility window.
5. **Choose the delivery guarantee.** At-most-once, at-least-once, or an
   effectively-once outcome built from at-least-once delivery plus idempotency.
6. **Design the state machine.** Pending, committed, failed, compensating,
   compensated, dead-lettered; every transition must be persisted.
7. **Add failure controls.** Timeouts, bounded retries with jitter, circuit
   breakers, bulkheads, queue limits and dead-letter handling.
8. **Make recovery executable.** Replay, redrive, reconcile, resume a consumer
   from a checkpoint, and repair inconsistent records.
9. **Instrument the interaction.** Correlation ID, trace context, queue depth,
   age, retry count, duplicate count, compensation count and end-to-end latency.
10. **Test the failure paths.** Duplicate delivery, consumer crash after write,
    broker restart, dependency timeout, poison message and partial outage.

## 1. Choose the topology before the transport

Topology is about ownership and failure, not about how many repositories exist.
A modular monolith with enforced module boundaries is often the correct
production system. A service boundary is justified only when independent
deployment, scaling, isolation or ownership is worth the network and operational
cost.

| Force | Monolith | Modular monolith | Services |
| --- | --- | --- | --- |
| One team, one release | simplest | simple | unnecessary |
| One ACID transaction | natural | natural | saga/outbox |
| Independent scaling | coarse | coarse | measured benefit |
| Independent failure | poor | poor | possible with bulkheads |
| Many teams, many cadences | contention | workable | justified |
| Polyglot runtime | awkward | awkward | only with a real need |
| Operational maturity | low | medium | tracing, on-call, versioning |
| Latency | in-process | in-process | network, serialization, retries |

Use a **modular monolith** when the problem is tangled code, not independent
operations. Extract a service when the module has its own data, its own release
cadence, a measurable scaling need or a regulatory isolation requirement. "The
microservice book says so" is not a force.

## 2. Extract a service with a reversible sequence

An extraction is a migration, not a rewrite. The old path remains available
until the new path has proven parity.

1. **Map the capability and its data.** Identify every writer, reader, job and
   report that touches the tables. A reader outside the new boundary is a
   contract, not an implementation detail.
2. **Create the new owner.** New service, new schema, explicit API or events. It
   must not write the old owner's tables.
3. **Dual-run reads or writes.** Shadow traffic or dual-write with comparison.
   Record mismatches; do not hide them in logs.
4. **Move one traffic slice.** A tenant, region, account cohort or operation
   type. Keep the old path for the rest.
5. **Verify parity and latency.** Compare business outcomes, not only HTTP 200s.
   A different total, timestamp or rounding is a defect.
6. **Switch ownership.** Make the new service authoritative for the slice. Stop
   old writes before deleting old code.
7. **Remove the old path after a bounded window.** Keep a rollback artefact and a
   documented reverse migration.

The reverse path is mandatory. If the old path cannot be restored without
restoring a database backup, the extraction is a cutover with a data-loss risk,
not a reversible migration.

## 3. REST and gRPC have different failure shapes

REST over HTTP is broad, cacheable and easy to inspect. gRPC provides typed
contracts, streaming and efficient binary framing, but it is not automatically
more reliable. Both cross the same unreliable network.

| Concern | REST/JSON | gRPC |
| --- | --- | --- |
| Contract | OpenAPI or hand-written schema | Protobuf service and messages |
| Compatibility | additive fields, tolerant readers | field numbers, reserved tags |
| Errors | status code plus body | status code plus typed details |
| Streaming | SSE, chunked, WebSocket | unary, server, client, bidi |
| Browser support | native | gRPC-Web or proxy |
| Debugging | curl and readable bodies | reflection, grpcurl, generated clients |
| Deadline | client timeout, server budget | explicit deadline propagation |
| Retry safety | method semantics plus idempotency key | same; status codes are not enough |

Rules that apply to both:

- A timeout is not proof that the server did not commit. Design every mutating
  operation for duplicate delivery.
- Propagate a deadline or budget; do not reset the clock at each hop.
- Return a machine-readable error code and a correlation ID. Do not make the
  caller parse prose.
- Version additive changes. Removing or renaming a field is a breaking change,
  even when the JSON still parses.
- Limit response size. A large payload turns a slow dependency into an
  out-of-memory event.

## 4. Service discovery and configuration

Hard-coded hostnames and ports are acceptable for a single local process. In a
dynamic environment, the address is a runtime fact.

- **DNS and platform discovery.** Kubernetes Services, Consul, etcd or a cloud
  load balancer provide a stable name in front of changing instances. The client
  still needs a timeout and a plan for an empty endpoint set.
- **Client-side discovery.** The client chooses an instance from a registry. It
  needs health awareness, load balancing and a stale-registry strategy.
- **Server-side discovery.** A proxy or load balancer chooses. The client is
  simpler; the proxy becomes a critical dependency.
- **Configuration.** Environment-specific values belong in configuration, not
  in the artefact. Secrets come from a secret store, not from a ConfigMap or a
  committed `.env` file.
- **Feature flags.** A flag is a runtime contract with a cleanup date. An
  abandoned flag is hidden branching and a future incident.


## 5. Queues, logs and brokers

A queue delivers work to one consumer. A log retains an ordered sequence that
multiple consumers can read at their own position. A stream/broker may offer
both. The semantics matter more than the product name.

| System | Strong fit | Weak fit | Delivery and operations |
| --- | --- | --- | --- |
| Kafka | high-throughput durable event log, replay, many consumers | per-message delayed scheduling, tiny deployments | partitions, consumer groups, offset commits; retention and rebalance behaviour |
| RabbitMQ | task queues, routing, per-message acknowledgement, delayed retry | long-retention event replay at very large scale | exchanges, queues, publisher confirms, dead-letter exchanges |
| NATS/JetStream | low-latency messaging, simple subjects, durable streams and consumers | complex routing topologies and very long retention | at-least-once with acks; stream/consumer configuration and storage limits |
| Redis Streams | lightweight streams and consumer groups beside a Redis deployment | durable system of record, strict delivery guarantees under eviction | consumer groups, pending entries, `XAUTOCLAIM`; persistence and memory policy |
| Database outbox | transactional publish from an existing database | high fan-out, long retention, independent scaling | relay process, ordering, duplicate suppression, table growth |

Do not choose a broker from a benchmark alone. Ask:

- What is the retention requirement: minutes, days or a rebuildable history?
- Must a new consumer replay old events?
- Is ordering required globally, per entity or not at all?
- What happens when the broker is unavailable: buffer, reject or degrade?
- Who operates it, backs it up and upgrades it?
- What is the message size and fan-out?
- Can the business tolerate duplicate delivery? It must, unless the outcome is
  idempotent.

## 6. Delivery semantics and the exactly-once myth

Transport guarantees are narrower than business guarantees.

| Guarantee | What it means | What can still happen |
| --- | --- | --- |
| At-most-once | Send once; no retry after an uncertain failure | Message lost |
| At-least-once | Retry until acknowledged | Duplicate delivery, out-of-order retry |
| Effectively once | At-least-once plus idempotent state transition | Duplicate side effects outside the idempotent boundary |
| "Exactly once" | A specific broker/transaction configuration | Not a universal property across HTTP, email, payments and databases |

Kafka transactions can make a consume-transform-produce loop atomic within
Kafka, and some brokers offer deduplication windows. Those are useful, but they
do not make an external payment, an email or a third-party API exactly-once.
The reliable pattern is: **at-least-once delivery, a durable idempotency key, and
a transaction that records the effect and the key together.**

## 7. A duplicate-delivery sequence

The happy path is not the interesting one. Consider an order consumer that
writes a reservation and then acknowledges.

```text
producer            broker                 consumer                 database
   |                  |                       |                        |
   |-- publish msg=A ->|                       |                        |
   |                  |-- deliver A --------->|                        |
   |                  |                       |-- BEGIN -------------->|
   |                  |                       |-- insert reservation ->|
   |                  |                       |   (key = A)            |
   |                  |                       |-- COMMIT ------------->|
   |                  |                       |                        |
   |                  |       consumer crashes before ack               |
   |                  |                       |                        |
   |                  |-- redeliver A ------->|                        |
   |                  |                       |-- BEGIN -------------->|
   |                  |                       |-- insert reservation ->|
   |                  |                       |   duplicate key        |
   |                  |                       |-- detect existing ---->|
   |                  |                       |-- COMMIT (no change) ->|
   |                  |<------ ack A ---------|                        |
```

The second delivery is expected. The database uniqueness constraint or
idempotency table makes it harmless. If the consumer instead increments a
counter, sends an email or calls a payment API before recording the key, the
duplicate escapes the boundary and the business is wrong.

The sequence also shows why "ack after processing" is not sufficient by itself:
the crash can happen after the database commit and before the ack. Only a
transactional record of the processed key closes that window.

## 8. Idempotency is a data design decision

An idempotency key is not a random header invented by the gateway. It is a
business operation identifier with a retention period and a stored result.

Design it explicitly:

1. **Scope.** Key per tenant, per operation type. Reusing a key across different
   payloads is a client bug; the server should reject it.
2. **Storage.** A unique constraint in the same database transaction as the
   effect. For external side effects, use an outbox or a state machine with a
   terminal "sent" state.
3. **Response replay.** Store the original status and body (or a safe summary)
   so a retry receives the same answer, not a second effect.
4. **Retention.** Keep keys longer than the maximum retry window, including
   client backoff, queue retention and disaster recovery replay.
5. **Payload fingerprint.** Hash the canonical request. Same key with a
   different body is a conflict, not a retry.
6. **Failure states.** A failed attempt may be retryable. Do not mark a key as
   permanently successful before the effect commits.

For a database-backed consumer, the strongest simple pattern is:

```sql
BEGIN;
INSERT INTO processed_messages (consumer, message_id, processed_at)
VALUES ($1, $2, now())
ON CONFLICT (consumer, message_id) DO NOTHING;
-- If the insert affected zero rows, this is a duplicate: commit and ack.
-- Otherwise perform the effect in this same transaction.
COMMIT;
```

If the effect is an external API, the transaction can only record intent. The
outbox relay then performs the call and records the provider's idempotency key.
The state machine must handle "sent but response lost".

## 9. Retries, backoff, jitter and dead-letter queues

Retries improve availability only when the failure is transient and the
operation is safe to repeat. A retry storm turns a small dependency slowdown
into a full outage.

- Retry **connection failures, timeouts and explicit retryable statuses**, not
  validation errors, authorization failures or deterministic business rejects.
- Use exponential backoff with full jitter. A fixed one-second retry from
  thousands of clients synchronises the load.
- Cap attempts and total elapsed time. Include the original deadline; do not
  let each hop create a fresh generous timeout.
- Retry at one layer. A gateway, client and queue consumer all retrying the same
  call multiplies traffic.
- Make the operation idempotent before enabling automatic retries.
- Send exhausted messages to a dead-letter queue with the original payload,
  headers, failure reason, attempt count and trace ID.

Example policy:

| Failure | Retry? | Policy |
| --- | --- | --- |
| DNS failure or connection refused | yes | 5 attempts, 200 ms base, full jitter, 10 s cap |
| HTTP 429 | yes | honour `Retry-After`, bounded attempts |
| HTTP 500/502/503 | yes | idempotent operations only; jittered backoff |
| HTTP 400/401/403/404 | no | surface the error; retrying cannot fix it |
| Timeout after mutation | only with idempotency key | treat as unknown outcome |
| Poison message / schema error | no | park in DLQ, alert, fix consumer |

## 10. Timeouts, circuit breakers and bulkheads

A timeout is a latency budget, not a guess. Set it from the caller's remaining
budget and the dependency's expected tail latency. A timeout longer than the
user's patience is just a slower failure.

A circuit breaker protects a caller from a failing dependency:

- **Closed:** requests pass; count failures.
- **Open:** fail fast for a cooldown; do not queue unbounded work.
- **Half-open:** allow a small probe; close on success, reopen on failure.

The breaker must distinguish business errors from transport errors. An
authorization failure is not a reason to open the payment circuit.

A bulkhead isolates resources: separate connection pools, thread pools, queues
or worker pools per dependency or tenant. One slow report should not consume
every request thread. Limits must be measured; an arbitrarily small pool turns
a healthy dependency into a queue.

## 11. Backpressure is a product requirement

When input arrives faster than the system can process it, something must give:
latency, memory, dropped work or a rejected request. Pretending the queue is
infinite moves the failure to the out-of-memory killer.

- Bound every queue and connection pool.
- Reject or shed load at the edge with a clear retryable response.
- Apply per-tenant quotas so one producer cannot starve the rest.
- Slow producers using consumer lag and age, not only queue length.

## 12. Sagas, outbox and distributed transactions

A single ACID transaction cannot span independent services without a distributed
transaction protocol, and even then the business must handle ambiguity. Prefer
one owner and one transaction where possible; use a saga when the work genuinely
crosses boundaries.

A saga is a sequence of local transactions with compensating actions:

```text
Order created
  -> reserve inventory (local tx) --fail--> cancel order
  -> authorize payment (local tx) --fail--> release inventory -> cancel order
  -> confirm order (local tx)
```

Rules:

- Every step is idempotent.
- Every compensation is idempotent and safe to retry.
- The saga state is durable; a process crash must not lose the current step.
- Compensations are not database rollbacks. A sent email cannot be unsent; the
  compensation is a new business action.
- A timeout is an unknown state; query the provider or use a reconciliation job.

The **transactional outbox** avoids the dual-write problem:

1. In one database transaction, write the business row and an outbox row.
2. A relay reads unpublished outbox rows and publishes them.
3. Mark the outbox row published after the broker acknowledges.
4. Consumers deduplicate by event ID.

The outbox can publish duplicates if the relay crashes after publishing and
before marking. That is acceptable because consumers are idempotent. The outbox
does not need a distributed transaction with the broker; it needs a durable
local commit and a retryable relay.

## 13. Eventual consistency and read-your-writes

Eventual consistency is a promise about convergence, not a promise that the user
will see their own write immediately. Many products need stronger user-visible
guarantees even when the backend is eventually consistent.

- After a write, route the user's reads to the authoritative source for a short
  window, or return the written representation in the response.
- Carry a version or sequence number; reject stale reads where the product
  requires monotonicity.
- Use an outbox event to update a read model, and expose the read model's lag.
- For cross-service workflows, show a pending state with a clear eventual
  outcome instead of pretending the operation is complete.
- Define the reconciliation job that repairs records when events are lost or
  applied out of order.


## 14. Failure recovery and replay

Recovery is a feature with a runbook, not an improvised console session.

- **Consumer crash:** restart from the last committed offset or ack; duplicates
  are handled by idempotency.
- **Broker outage:** pause producers or buffer within a bounded local outbox;
  do not lose accepted work silently.
- **Poison message:** park in DLQ, preserve headers, alert, fix, redrive.
- **Dependency outage:** fail fast with a circuit breaker, queue work if the
  business allows, or degrade the feature explicitly.
- **Data inconsistency:** stop the affected consumer, reconcile from the source
  of truth, replay a bounded window, verify counts and checksums.
- **Replay:** bound by time, tenant or event ID; throttle to protect downstream
  systems; make replay itself idempotent.

A replay that runs the old buggy code again is not recovery. Version the consumer
and record which version processed each event.

## 15. Observability of an interaction

A distributed interaction needs one story across processes.

- Propagate W3C `traceparent` and `tracestate` through HTTP, gRPC and message
  headers.
- Log a correlation ID, tenant, operation, message ID, attempt and outcome.
- Emit metrics for request rate, error rate, duration, queue depth, oldest
  message age, retry count, duplicate count, DLQ size and compensation count.
- Trace the producer, broker receive, consumer processing and downstream call.
  A trace that stops at the broker is incomplete.
- Sample deliberately: keep all errors and a representative baseline; do not
  sample away the incident.
- Alert on user-visible symptoms (error budget burn, age, failed orders), not
  only CPU or broker uptime.

## Failure cases

| Symptom | Likely cause | First check | Corrective action |
| --- | --- | --- | --- |
| Duplicate charge | retry after timeout, no idempotency | payment provider reference and request key | add idempotency key and reconciliation; refund duplicates |
| Order stuck pending | event lost or consumer dead | outbox rows, consumer lag, DLQ | replay bounded events; repair state |
| Read-after-write missing | replica lag or read model lag | replication/consumer lag | route to primary, version check, pending UI |
| Saga compensates forever | non-idempotent compensation or unknown provider state | saga state and provider query | reconcile manually, make compensation idempotent |
| Broker restart loses work | non-durable topic/stream or auto-ack | retention and ack configuration | durable storage, manual ack, replay test |
| Latency spike at one service | pool exhaustion, head-of-line blocking | saturation, pool wait, queue age | bulkhead, pool sizing, timeout budget |
| Trace missing consumer span | context not propagated through message | headers and consumer instrumentation | inject/extract context at broker boundary |

## Validation checklist

- [ ] Every mutating operation has an idempotency key and a retention policy.
- [ ] A duplicate delivery test proves one business effect, not one log line.
- [ ] A crash-after-commit-before-ack test leaves the system consistent.
- [ ] Retry policy is bounded, jittered, and applied at one layer.
- [ ] Every queue and pool has a finite limit and an alert on age/depth.
- [ ] A poison message reaches a DLQ with the original payload and trace ID.
- [ ] Timeouts are shorter than the caller's remaining budget.
- [ ] Saga state is durable and every compensation is idempotent.
- [ ] Outbox publish is retryable and consumers deduplicate by event ID.
- [ ] Read-your-writes behaviour is explicitly designed, not assumed.
- [ ] Traces cross HTTP/gRPC/message boundaries and include the consumer.
- [ ] The runbook names the owner, the rollback and the reconciliation job.

## Sources

- Martin Fowler, "Microservices": <https://martinfowler.com/articles/microservices.html>
- gRPC core concepts, deadlines, metadata and status: <https://grpc.io/docs/what-is-grpc/core-concepts/>
- Apache Kafka documentation, partitions, consumer groups and retention: <https://kafka.apache.org/documentation/>
- RabbitMQ publisher confirms and duplicate delivery: <https://www.rabbitmq.com/docs/confirms>
- NATS JetStream streams, durable consumers and acknowledgement: <https://docs.nats.io/nats-concepts/jetstream>
- Redis Streams consumer groups and pending entries: <https://redis.io/docs/latest/develop/data-types/streams/>
- microservices.io saga pattern: <https://microservices.io/patterns/data/saga.html>
- microservices.io transactional outbox: <https://microservices.io/patterns/data/transactional-outbox.html>
- AWS Builders' Library, timeouts, retries and jitter: <https://aws.amazon.com/builders-library/timeouts-retries-and-backoff-with-jitter/>
- W3C Trace Context: <https://www.w3.org/TR/trace-context/>

## Related

- `references/engineering/repository/service-architecture.md` for the boundary decision and
  extraction sequence.
- `references/engineering/architecture/advanced-architecture.md` for consistency and pattern catalogues.
- `references/application-types/backend-services/distributed-systems.md` for transport and broker
  mechanics.
- `references/engineering/repository/observability-reliability.md` for telemetry and SLOs.
- `references/engineering/production/database-production.md` for transactions, outbox
  storage and pool sizing.
