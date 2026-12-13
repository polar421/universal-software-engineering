---
title: "Distributed systems: failure, consistency and coordination"
topic: "application-types/backend-services/distributed-systems"
scope: "How to design services that survive partial failure, duplicate delivery, clock skew and inconsistency"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://12factor.net/
  - https://aws.amazon.com/builders-library/
  - https://martin.kleppmann.com/2016/02/08/how-to-do-distributed-locking.html
  - https://www.rfc-editor.org/rfc/rfc9110
related:
  - references/application-types/backend-services/apis-and-networking.md
  - references/engineering/databases/databases.md
  - references/engineering/method/architecture-selection.md
---

# Distributed systems

The network is not reliable, clocks disagree, processes pause, and messages
arrive twice. A distributed system is a set of components that must remain
correct despite those facts. The design question is not "how do I avoid
failure?" but "what does the system do while a dependency is failing?"

## When to use this page

- Splitting a monolith or adding a second service.
- Adding a queue, scheduler, cache or external API dependency.
- Designing retries, timeouts, idempotency or compensation.
- Choosing a consistency model or handling concurrent updates.
- Diagnosing duplicates, lost messages, stuck queues or split-brain behaviour.

API contract detail: `backend/apis-and-networking.md`. Data and transactions:
`data/databases.md`. Architecture forces: `method/architecture-selection.md`.

## Contents

1. Partial failure
2. Timeouts and retries
3. Idempotency
4. Queues and delivery semantics
5. Outbox and saga
6. Consistency and replication
7. Locks, leases and leader election
8. Clocks and ordering
9. Backpressure and load shedding
10. Service discovery and load balancing
11. Observability
12. Failure modes
13. Verification

## Partial failure

A distributed call can fail in ways a local call cannot:

- Request lost before reaching the server.
- Server processed it, response lost.
- Server still processing when the client times out.
- Response arrives after the client gave up.
- Duplicate request due to retry.
- One dependency slow while others are healthy.

The client cannot distinguish "not done" from "done but no response". That
ambiguity is why idempotency, not retries alone, is the foundation of reliable
systems.

Design for graceful degradation: which features can fail independently? A
recommendation service being down should not prevent checkout.

## Timeouts and retries

- Set a timeout on every network call, including database, cache, HTTP client
  and queue operations. No timeout is an outage waiting for a slow dependency.
- Budget the tail: if the client allows 2 s, the server should not spend 1.9 s
  on a downstream call.
- Retry only transient, idempotent operations. Do not retry validation errors,
  auth failures or 4xx responses (except 408/429 with `Retry-After`).
- Use exponential backoff with full jitter:

```text
delay = random(0, min(cap, base * 2^attempt))
```

- Cap attempts and total elapsed time. Retries consume the same capacity that is
  already scarce.
- Retry budgets prevent retry storms: stop retrying when the error rate crosses
  a threshold.
- Use a circuit breaker for persistently failing dependencies, with a half-open
  probe and a clear fallback.

## Idempotency

An operation is idempotent if repeating it produces the same effect.

Strategies:

- Natural keys and unique constraints: `INSERT ... ON CONFLICT DO NOTHING`,
  `UPSERT`.
- Idempotency keys for HTTP writes, stored with the response and a TTL.
- State machine transitions that reject repeats (`UPDATE ... WHERE status =
  'pending'`).
- Deduplication tables for message consumers, keyed by event id and consumer.
- Conditional writes/ETags (`If-Match`) for optimistic concurrency.

Idempotency must be enforced at the layer that owns the effect, not only at the
edge. A retry that bypasses the API and hits the queue consumer still needs it.

## Queues and delivery semantics

| Guarantee | Meaning | Reality |
| --- | --- | --- |
| At-most-once | Never delivered twice; may be lost | Rarely acceptable for business events |
| At-least-once | Never lost; may duplicate | The normal default; consumers must dedupe |
| Exactly-once | Neither lost nor duplicated | Achieved only within a bounded system with transactional guarantees |

Consumer rules:

- Assume duplicates; dedupe by event id.
- Acknowledge only after the effect is committed.
- Make handlers idempotent and safe to retry.
- Set visibility timeouts longer than the processing time, or extend leases.
- Bound retries and route poison messages to a dead-letter queue with an alert.
- Preserve ordering only where it matters; global ordering is expensive.
- Monitor queue depth, age of oldest message, consumer lag and dead-letter
  growth.

## Outbox and saga

**Transactional outbox**: write the business row and an outbox row in one local
transaction; a relay publishes outbox rows and marks them. This avoids the
dual-write problem where the database commits but the broker publish fails.

```sql
CREATE TABLE outbox (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  topic       text NOT NULL,
  payload     jsonb NOT NULL,
  created_at  timestamptz NOT NULL DEFAULT now(),
  published_at timestamptz,
  attempts    int NOT NULL DEFAULT 0,
  locked_at   timestamptz,
  locked_by   text
);

CREATE INDEX outbox_unpublished ON outbox (id) WHERE published_at IS NULL;
```

The relay claims rows with `FOR UPDATE SKIP LOCKED`, publishes, then marks them.
Crash between publish and mark causes a duplicate, so consumers must dedupe.
The reverse order (mark then publish) loses events.

```sql
WITH claimed AS (
  SELECT id
  FROM outbox
  WHERE published_at IS NULL
    AND (locked_at IS NULL OR locked_at < now() - interval '30 seconds')
  ORDER BY id
  FOR UPDATE SKIP LOCKED
  LIMIT 100
)
UPDATE outbox o
SET locked_at = now(), locked_by = $1, attempts = attempts + 1
FROM claimed c
WHERE o.id = c.id
RETURNING o.*;
```

The lease matters: a relay that dies after claiming must not strand rows, and
two relays must not publish the same row concurrently. After a successful
publish, mark the rows (`UPDATE ... SET published_at = now() WHERE id = ANY($1)`)
in the same order they were claimed. Alert on the age of the oldest unpublished
row; a relay that is down looks like an empty queue from the application side.

**Saga**: a multi-service business transaction is a sequence of local
transactions with compensating actions. It provides eventual consistency, not
atomicity. Every step must be idempotent, and compensations must be designed
before the happy path.

## Consistency and replication

- **Strong consistency**: reads see the latest committed write. Requires
  coordination or a single leader; costs latency and availability under
  partition.
- **Eventual consistency**: replicas converge; reads may be stale. Choose it
  when the business can tolerate a delay and define that delay.
- **Read-your-writes**: a user should see their own update. Route their reads to
  the primary, use a session token, or wait for replication.
- **Monotonic reads**: a client should not go backwards in time. Sticky replicas
  or version checks help.
- **Replication lag** causes stale reads, duplicate-looking writes and broken
  invariants if reads and writes use different replicas.

CAP is often misused: partitions are a fact, and the real choice during a
partition is whether to reject requests (consistency) or serve possibly stale
data (availability). State which behaviour the product needs.

## Locks, leases and leader election

- A lock with a TTL is a lease, not a guarantee. The holder can pause (GC, VM
  freeze) and resume after expiry.
- Use fencing tokens: every lock acquisition gets a monotonically increasing
  token, and the protected resource rejects writes with an older token.
- Do not use wall-clock time for lease correctness; use the system's logical
  mechanism where available.
- Leader election needs a quorum-based system (etcd, Consul, ZooKeeper, database
  with strong guarantees). A single Redis instance is not a consensus system.
- Design for split-brain: what happens if two nodes believe they are leader?
  Fencing and idempotent writes are the answer.

A quorum is a majority of voting members: three nodes tolerate one failure,
five tolerate two, and two tolerate none. Consensus (Raft, Paxos, Zab) orders a
replicated log so that a new leader has every committed entry; it does not make
external side effects atomic. Pair it with the outbox or an idempotent operation,
and use an existing implementation rather than writing the protocol yourself.

## Clocks and ordering

- Wall clocks jump backwards and forwards (NTP, VM migration, manual changes).
  Never order events by wall-clock timestamps alone.
- Use monotonic clocks for durations, and logical clocks/sequence numbers for
  ordering.
- Store timestamps in UTC with an explicit type; render in the user's zone at
  the edge.
- For "last write wins", define what "last" means; with skew, it may be wrong.
  Prefer version vectors or server-assigned sequence numbers where correctness
  matters.
- Event time vs processing time: late events need a watermark or an explicit
  lateness policy.

## Backpressure and load shedding

- Bound every queue, pool and buffer. Unbounded queues convert overload into
  memory exhaustion and latency collapse.
- Reject early with 429/503 and `Retry-After` when saturated; a fast failure is
  kinder than a slow timeout.
- Apply admission control per tenant and per route.
- Use bulkheads so one slow dependency cannot consume all workers.
- Prioritise critical traffic (checkout) over background work (exports).
- Autoscale on queue depth or concurrency, not only CPU; scaling takes time and
  may not save an overloaded database.

## Service discovery and load balancing

An address that is configured once will eventually point at a machine that no
longer exists. Instances are replaced, scaled, rescheduled and drained; callers
need a way to learn the current set and to spread work across it. Discovery and
load balancing are the same problem seen from two sides: **membership** (who is
healthy and eligible) and **selection** (which eligible instance gets this
request).

| Approach | How it works | Fits when | Cost |
| --- | --- | --- | --- |
| DNS + server-side load balancer | A stable name resolves to an LB; the LB owns membership and health checks | Most HTTP services; cloud load balancers; Kubernetes `Service` | Extra hop; DNS TTL limits how fast removal takes effect |
| Client-side registry | Callers watch a registry (Consul, etcd, Kubernetes Endpoints) and pick an instance | Low-latency internal RPC; custom balancing policy | Every client needs discovery logic and a watch/fallback path |
| Service mesh | A sidecar or node proxy handles discovery, mTLS, retries and telemetry | Many services, strict identity and traffic policy | Operational complexity and a new failure domain |
| Static configuration | A fixed list of addresses | A handful of long-lived machines, or bootstrap seeds | Manual change management; no automatic failover |

**Membership rules that prevent most incidents:**

- Distinguish **liveness** (the process is alive) from **readiness** (it can serve
  traffic). Routing to a live-but-not-ready instance produces 503s that look like
  a load-balancer fault.
- Register only after the listener, database pool and required caches are ready;
  deregister or fail readiness *before* shutdown, then drain in-flight requests.
  A `SIGTERM` handler that sleeps while the endpoint is still advertised is a
  planned outage.
- Prefer watch/push updates over polling where the registry supports it, and
  always keep a cached last-known-good set for when the registry is unreachable.
  A discovery outage must not become a total outage.
- Health checks should exercise the dependency path that matters. A TCP connect
  proves the port is open, not that the service can answer.

**Selection rules:**

- Layer 4 balancing spreads connections; layer 7 balancing spreads requests. A
  long-lived gRPC connection pins one backend unless the client or mesh
  rebalances, so “round robin” at L4 is not request-level fairness.
- Algorithms: round robin for homogeneous work, least-request or power-of-two
  for variable latency, consistent hashing for cache locality (accepting hot
  keys), random for simplicity at scale.
- Use zone-aware routing to keep traffic local, with cross-zone fallback when
  local capacity is exhausted. Prefer failing over to a healthy remote zone over
  queueing indefinitely.
- Outlier detection ejects instances that return repeated 5xx or time out, but
  it must be paired with a probe that can bring them back; otherwise one bad
  minute removes a healthy fleet.
- Do not retry at the client, the proxy and the service simultaneously. Retries
  multiply: three layers of three attempts is twenty-seven requests for one user
  action. Set a retry budget and put idempotency at the effect boundary.

Sticky sessions are a scaling tax. If state must live on one instance, store it
in a shared store or use a signed cookie with an explicit drain procedure; do not
assume the same backend will exist for the next request.

| Symptom | Likely cause | Check |
| --- | --- | --- |
| Traffic sent to a terminated instance | Deregistration after process exit, or TTL too long | Shutdown ordering, DNS TTL, endpoint watch lag |
| One instance gets most requests | Long-lived connections, L4 balancing, or hashing hot key | Per-instance request counts, connection age, key distribution |
| Failover causes a latency cliff | Cold caches and connection pools on the survivor | Warm capacity, pool sizing, gradual traffic shift |
| Registry outage takes everything down | No cached endpoint fallback | Registry dependency in the request path |
| 503s while instances are “healthy” | Readiness checks too shallow | Check the dependency path the request actually uses |

**Verification.** Kill one instance during load and watch the request error rate:
membership should remove it before clients retry into it. Scale from one to
three instances and confirm traffic spreads. Block the registry port and confirm
calls continue with the cached set. Send `SIGTERM` and verify the instance stops
receiving new requests before it exits.

## Observability

- Propagate a correlation/trace id through HTTP, queues and scheduled jobs.
- Log state transitions with ids, not payloads containing personal data.
- Emit metrics for request rate, error rate, latency percentiles, queue depth,
  consumer lag, retry counts, circuit state and pool saturation.
- Trace across services; a span per external call with status and duration.
- Alert on user-visible symptoms and error-budget burn, not every counter.
- Keep a runbook per service: dependencies, dashboards, rollback, on-call.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Duplicate charges | Retry without idempotency | Idempotency key at the effect boundary |
| Messages lost | Ack before commit, or publish before commit | Commit then publish, or outbox |
| Queue never drains | Poison message or consumer crash | Retry limits, DLQ, lease handling |
| Two leaders write | Expired lease without fencing | Fencing tokens; quorum election |
| Reads stale after write | Replica lag | Read-your-writes routing or wait |
| Retry storm during outage | Aggressive retries, no jitter | Backoff, budget, circuit breaker |
| Latency collapse under load | Unbounded queue/pool | Bound concurrency, shed load |
| Everything fails when one service slows | Shared pool/no bulkhead | Isolate pools and timeouts |

## Verification

- Inject latency and failure into each dependency; confirm timeouts, retries,
  fallbacks and alerts.
- Kill a consumer mid-processing; confirm the message is redelivered and the
  effect is not duplicated.
- Publish the same event twice; confirm one effect.
- Expire a lease and confirm the old holder cannot write (fencing).
- Partition the network (or block a port) and observe behaviour.
- Read immediately after a write through the same client path; confirm
  read-your-writes.
- Load beyond capacity and confirm bounded queues and deliberate rejection.

A design that has not been tested under failure is a hypothesis.

## Sources

- Amazon Builders' Library, https://aws.amazon.com/builders-library/
- Martin Kleppmann, How to do distributed locking,
  https://martin.kleppmann.com/2016/02/08/how-to-do-distributed-locking.html
- The Twelve-Factor App, https://12factor.net/
- RFC 9110, https://www.rfc-editor.org/rfc/rfc9110

## Related

- `references/application-types/backend-services/apis-and-networking.md` for HTTP and RPC behaviour.
- `references/engineering/databases/databases.md` for transactions and replication.
- `references/engineering/method/architecture-selection.md` for service boundaries.
- `references/engineering/debugging/debugging.md` for incident diagnosis.
