---
title: "Service architecture: boundaries, events and extraction"
topic: "engineering/repository/service-architecture"
scope: "How to choose between a monolith, a modular monolith and services, then extract or evolve one without creating a distributed monolith"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://martinfowler.com/articles/microservices.html
  - https://martinfowler.com/bliki/MonolithFirst.html
  - https://microservices.io/patterns/data/saga.html
  - https://microservices.io/patterns/data/transactional-outbox.html
  - https://learn.microsoft.com/en-us/azure/architecture/patterns/idempotent-consumer
  - https://aws.amazon.com/builders-library/timeouts-retries-and-backoff-with-jitter/
  - https://www.w3.org/TR/trace-context/
  - https://kubernetes.io/docs/concepts/workloads/controllers/deployment/
related:
  - references/engineering/architecture/advanced-architecture.md
  - references/application-types/backend-services/distributed-systems.md
  - references/engineering/networking/advanced-networking.md
  - references/engineering/repository/schema-migrations.md
  - references/engineering/repository/observability-reliability.md
---

# Service architecture

A service boundary is a promise about what can change independently. It is not a
deployment unit, a repository, a team name or a network hop. The promise is
expensive: data ownership, versioned contracts, independent failure, operational
tooling and a migration path for every existing caller. Most "microservice"
problems are not failures of the pattern; they are boundaries drawn around code
instead of around data and business capabilities, or a split made before the
monolith was understood.

This page owns the repository-level decision and the extraction procedure.
Pattern mechanics, consistency models and transport details live in
`references/engineering/architecture/advanced-architecture.md`, `references/application-types/backend-services/distributed-systems.md`
and `references/engineering/networking/advanced-networking.md`. Read those for the catalogue; use this
page to decide whether to split, where, in what order, and how to prove the new
boundary is safe.

## Contents

- [When to use this page](#when-to-use-this-page)
- [When not to use this page](#when-not-to-use-this-page)
- [The decision](#the-decision)
- [Workflow](#workflow)
- [Worked example: extract notifications from a monolith](#worked-example-extract-notifications-from-a-monolith)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Deciding whether a new subsystem belongs in the monolith, a module or a service.
- Planning an extraction from a monolith, a shared database or an in-process job.
- A service is being proposed because of team size, scaling or release cadence.
- Two services share a table, a transaction or a deploy and cannot change alone.
- Adding events, an outbox, a saga or an idempotent consumer to an existing flow.
- Reviewing a "microservices migration" plan that has no parity or rollback.
- A distributed system is failing in ways the monolith never did: retries,
  partial failure, duplicate messages, inconsistent reads.

## When not to use this page

- Choosing an internal module layout for a small application. Use a modular
  monolith and a clear package boundary; a network boundary buys nothing.
- Designing a public API surface. See `references/engineering/repository/api-evolution.md`.
- Choosing a message broker or transport. See `references/engineering/networking/advanced-networking.md`.
- A single-process concurrency problem. See
  `references/engineering/repository/concurrency-memory.md`.
- A one-off script or internal tool with one deployer and no independent scaling.

## The decision

Start with the simplest structure that preserves the actual constraints. A
monolith is not a failure state; a distributed system is a tax paid for a
specific benefit. Name the benefit before paying.

| Force | Monolith | Modular monolith | Services |
| --- | --- | --- | --- |
| One team, one deploy cadence | best fit | good fit | unnecessary overhead |
| Many teams needing independent deploys | contention | works if modules are real | justified |
| One ACID transaction across capabilities | easy | easy inside one process | saga/outbox complexity |
| Independent scaling of one capability | coarse | coarse | justified if measured |
| Failure isolation between capabilities | weak | weak | possible, with bulkheads |
| Polyglot runtime requirement | awkward | awkward | justified only if real |
| Strong data ownership | optional | enforceable by schema | enforceable by contract |
| Operational maturity | low | medium | high: tracing, deploys, on-call |
| Latency budget | in-process | in-process | network + serialization + retries |

A **modular monolith** is usually the right next step from a tangled monolith:
extract modules with explicit public interfaces and private schemas, enforce the
boundary in the build, and keep one deploy. It gives most of the design benefit
without distributed failure. Split a module into a service only when a force in
the table is measured, not anticipated.

### Boundary test

A candidate boundary is real if all of these are true:

1. It owns a business capability with a name a domain expert recognises.
2. It owns its data; no other service writes its tables.
3. It can make its core decisions without a synchronous call to a sibling for
   every request.
4. Its public contract is smaller than its implementation.
5. It can be unavailable without taking down the whole product, or the product
   explicitly accepts that dependency.
6. A change to its internals does not require a coordinated deploy of another
   service.
7. A team can operate it: deploy, observe, page and roll back.

If (2) is false, you have a distributed monolith with a network delay. If (3) is
false, you have split a transaction into a chatty dependency graph. If (7) is
false, you have added operational load without capability.

## Workflow

### 1. Inventory capabilities and data

Build a capability map from the repository, not the org chart:

```text
Capability        Entry points             Tables owned        Jobs
Orders            POST /orders, worker     orders, order_lines  expiry
Notifications     in-process send          notifications        retry
Inventory         /stock, /reserve         stock, reservations  reconcile
Reporting         nightly export           reads everything     export
```

For each capability record: who writes each table, which synchronous calls cross
the boundary, which events exist, and which reports read across boundaries. A
capability that only reads other owners' tables is a reporting concern, not a
service with its own data.

### 2. Choose the boundary and the contract

Write the contract before the code:

- **Commands**: requests that ask the owner to do something. They have an
  explicit outcome and an idempotency key.
- **Queries**: reads owned by the service. They are versioned and paginated.
- **Events**: facts that already happened, named in the past tense, with a schema
  version and a stable identity.
- **Data ownership**: one writer per table; readers use the API or a read model.

Do not expose an internal table as the contract. Do not let a consumer join
across the owner's schema. If a consumer needs a join, the owner publishes a read
model or the consumer maintains a projection.

### 3. Decide synchronous or asynchronous

| Interaction | Use sync when | Use async when |
| --- | --- | --- |
| User waits for the result | yes, with a strict timeout | only for accepted-work flows |
| Caller needs the current authoritative value | yes | projection is explicitly eventual |
| Work is long, retryable or bursty | no | yes, via queue/outbox |
| Fan-out to many consumers | no | yes, events |
| Cross-service transaction | no | saga/outbox with compensation |
| Failure of the receiver must not fail the request | no | yes, with durable acceptance |

An HTTP call is not a transaction. A timeout means "unknown", not "failed"; a
retry can duplicate a side effect. Every synchronous call needs a deadline, a
bounded retry policy, a circuit breaker or load-shedding decision, and an
idempotency strategy for writes. Every asynchronous flow needs a durable record,
a consumer dedupe key and a plan for poison messages.

### 4. Make the write atomic with an outbox

A service cannot atomically commit a database row and publish to a broker. Use a
transactional outbox:

```sql
CREATE TABLE outbox (
  id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  aggregate_id text NOT NULL,
  event_type   text NOT NULL,
  event_version int NOT NULL,
  payload      jsonb NOT NULL,
  created_at   timestamptz NOT NULL DEFAULT now(),
  published_at timestamptz,
  attempts     int NOT NULL DEFAULT 0,
  locked_at    timestamptz,
  locked_by    text
);

CREATE INDEX outbox_pending ON outbox (id) WHERE published_at IS NULL;
```

The business write and the outbox insert share one local transaction. A relay
claims pending rows with `FOR UPDATE SKIP LOCKED`, publishes, then marks them.
A crash between publish and mark produces a duplicate; consumers must dedupe.
Marking before publishing loses events. The outbox is not a message bus; it is
the durable bridge between the database commit and the bus.

### 5. Make consumers idempotent

At-least-once delivery is the normal guarantee. A consumer must survive the same
event twice, out of order, and after a restart.

```sql
CREATE TABLE processed_events (
  consumer   text NOT NULL,
  event_id   text NOT NULL,
  processed_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (consumer, event_id)
);

BEGIN;
INSERT INTO processed_events (consumer, event_id)
VALUES ('notification-worker', :event_id)
ON CONFLICT DO NOTHING;
-- If the insert affected 0 rows, this event was already handled: commit and return.
-- Otherwise apply the effect in this same transaction.
COMMIT;
```

The dedupe record and the effect must commit together. A separate "seen" cache
that is updated before the effect can suppress a retry after a crash; one updated
after the effect can duplicate it. Use the database transaction or an idempotent
upsert on the effect itself.

### 6. Design failure and consistency explicitly

- **Timeouts**: set a deadline per hop, shorter than the caller's deadline. Do not
  use one global timeout for a chain.
- **Retries**: only for transient, idempotent operations. Exponential backoff
  with jitter, a maximum attempt count and a retry budget. Retrying a
  non-idempotent write without a key creates duplicates.
- **Backpressure**: bound queues and thread pools; reject or shed load when full.
  An unbounded queue converts a slowdown into an outage.
- **Circuit breaking**: stop calling a failing dependency for a cool-down period;
  provide a degraded response or a clear error.
- **Ordering**: define the partition key. Per-aggregate ordering is achievable;
  global ordering is expensive and usually unnecessary.
- **Sagas**: each step has a compensating action; compensations must be
  idempotent and may themselves fail. A saga is not a distributed transaction.
- **Read consistency**: tell the user or the caller when a read model is eventual.
  A UI that reads its own write from a lagging projection looks broken.

### 7. Sequence the extraction

Extract one capability at a time, in this order:

1. **Characterise** the current behaviour: inputs, outputs, side effects, error
   cases, latency and volume. Record a baseline.
2. **Create a seam** inside the monolith: an interface for the capability, with
   the old implementation behind it. No behaviour change.
3. **Move the code** behind the seam into a module with a private schema. Keep
   the same process and transaction. This proves the boundary without a network.
4. **Add the contract**: API or events, versioned and tested against the old
   implementation as an oracle.
5. **Dual-run**: shadow reads or duplicate writes to the new service. Compare
   results; do not send user-visible effects twice.
6. **Cut over by cohort**: tenant, route, region or percentage behind a flag.
   Keep the old path available for rollback.
7. **Stop the old path**, drain in-flight work, reconcile data, then remove the
   seam, flags and old tables after the retention window.

Do not combine the code move, the data move and the protocol change in one
release. If the extraction fails, you need to know which step caused it.

### 8. Publish a service catalogue entry

Every service needs an owner-visible record:

| Field | Example | Why |
| --- | --- | --- |
| Name / purpose | `notifications` sends user notifications | discoverability |
| Owner / on-call | Growth Platform | escalation |
| Repository / deploy | `notifications`, pipeline `notifications-prod` | change traceability |
| Runtime / region | Python 3.14, `eu-west-1` | compatibility |
| Data owned | `notifications`, `notification_attempts` | ownership |
| Contracts | `NotificationRequested` v2, `GET /v1/notifications` | consumers |
| Dependencies | email provider, preferences API | failure graph |
| SLO | 99.9% accepted within 5s | reliability |
| Runbook | `docs/runbooks/notifications.md` | incident response |
| Rollback | flag `notifications.new_sender`, previous image | recovery |

Without this, the estate is a set of repositories nobody can safely change.

## Worked example: extract notifications from a monolith

The monolith writes orders and sends a confirmation email inline. Email latency
is now affecting checkout, and the growth team wants independent deploys. The
extraction must not lose a notification or send duplicates.

### Baseline

```text
Checkout p99: 480 ms, of which email provider p99 is 300 ms.
Notifications: 12k/day, 0.4% provider failures, 3 retries inline.
Coupling: order transaction waits for send; a provider timeout rolls back? No,
  the order commits and the send failure is logged, so notifications are lost.
Data: notification text is built from order + customer rows in the monolith.
```

The baseline already exposes the real bug: the monolith has no durable record of
the notification, so a failure after commit loses it. The extraction must fix
that, not just move the call.

### Phase 1: durable intent in the monolith

Add an outbox and write `NotificationRequested` in the same transaction as the
order state change. Do not send inline yet. The monolith still sends after commit
for compatibility, but now the intent is durable.

```text
BEGIN;
  UPDATE orders SET status = 'confirmed' WHERE id = :id;
  INSERT INTO outbox (aggregate_id, event_type, event_version, payload)
  VALUES (:order_id, 'NotificationRequested', 1, :payload);
COMMIT;

-- after commit, old path still sends (temporary dual path)
send_confirmation(order)
```

The payload is a contract, not a serialized internal row. Include the recipient,
template key, template variables and a stable `notification_id`. Do not include
the customer's entire record.

### Phase 2: notification service with an inbox

The new service consumes `NotificationRequested`, records the event id, renders
the template and calls the provider. It stores attempts and status.

```text
on event:
  BEGIN
    INSERT INTO processed_events (consumer, event_id)
    VALUES ('notification-worker', :event_id) ON CONFLICT DO NOTHING;
    if inserted == 0: COMMIT; return          -- duplicate, already handled
    INSERT INTO notifications (id, recipient, template, status)
    VALUES (:notification_id, :recipient, :template, 'pending')
    ON CONFLICT (id) DO NOTHING;
  COMMIT

  attempt = send_with_timeout(provider, ...)
  UPDATE notifications SET status = ..., attempts = attempts + 1
  WHERE id = :notification_id

  if permanent failure:
      move to dead-letter with reason
  if transient failure:
      set next_attempt_at with backoff; the notification retry worker owns it
```

The provider call is outside the database transaction. A crash after the provider
accepts but before the status update causes a retry and a possible duplicate
email. That is why the provider request carries the stable `notification_id` as
its idempotency key, where the provider supports one; otherwise the business must
accept at-least-once email or add a suppression window. Event redelivery is not
the retry mechanism after the inbox row commits: it is deduplicated. Retries are
driven by the notification row's attempt state, so a stuck notification is
visible and can be replayed independently of the broker.

### Phase 3: shadow send

The service runs in shadow mode: it renders and records the notification but
does not call the provider. Compare its rendered output with the monolith's
rendered output for a sample. The monolith remains the sender.

```text
shadow_compare:
  monolith_rendered = ...
  service_rendered = ...
  assert recipient, template, variables, locale match
  record mismatches by template version
```

Do not shadow by sending to real customers twice. Shadow the decision and the
rendering, not the external side effect.

### Phase 4: cut over by cohort

Enable the service as the sender for internal accounts, then 1%, then 10%, then
100%. The monolith stops sending only after the service's success rate and
latency meet the baseline. Keep the inline path behind a flag for rollback.

Rollback is a flag flip to the monolith sender. The outbox continues to record
intent, so notifications created during the rollback are still durable and can be
sent later. The service's inbox prevents replay from duplicating effects it
already handled.

### Phase 5: contract and retire

After a full business cycle with no inline sends, delete the monolith's email
code, the provider dependency and the temporary dual path. Keep the outbox: it is
now the integration mechanism. Remove old event versions only after every
consumer reports the new version.

### What this extraction bought

- Checkout no longer waits for the provider.
- Notification intent is durable; a provider outage is a retry, not a lost email.
- The notification service can deploy and scale independently.
- The cost is a new failure mode: duplicates, consumer lag and a dead-letter
  queue that must be operated.

If the only goal was to remove 300 ms from checkout, a background thread or a
local queue in the monolith might have been enough. The service split is
justified only if independent ownership and scaling are also required.

## Failure cases

| Failure | Mechanism | Symptom | Prevention |
| --- | --- | --- | --- |
| Distributed monolith | Services share a database or deploy in lockstep | every change needs many deploys | one writer per table; contract tests; independent pipelines |
| Shared database | Two services write the same rows | lost updates, lock contention, unclear ownership | assign a single owner; others use API/events |
| Unbounded retries | Retry loop with no budget or backoff | retry storm, outage amplification | backoff + jitter + max attempts + budget |
| Event schema breakage | Producer removes/renames a field | consumer crash or silent data loss | versioned events, compatibility tests, consumer-driven contracts |
| Lost event on publish | Mark published before broker ack, or no outbox | missing notifications/orders | transactional outbox, publish then mark, dedupe consumers |
| Duplicate side effect | At-least-once delivery without idempotency | double email/charge | idempotency key + inbox/dedupe in same transaction |
| Saga without compensation | Step fails after irreversible action | stuck order, manual repair | design compensations first; test failure at each step |
| Chatty services | One request fans out to many synchronous calls | latency and cascading failure | aggregate at the owner; cache/read model; async where possible |
| Unbounded queue | Producer outruns consumer | memory growth, latency, data loss on restart | bounded queues, backpressure, load shedding |
| Trace gap | No context propagation across async hop | cannot locate failure | W3C traceparent on messages and HTTP; log correlation ids |
| Eventual read looks broken | UI reads a lagging projection after write | "my change disappeared" | read-your-writes route or explicit pending state |

**The distributed monolith in disguise.** A service that cannot be deployed
without its sibling, shares the sibling's schema, and fails when the sibling is
down is a module with a network boundary. The operational cost is real; the
independence is not. Merge it back or finish the boundary work.

**The event as a remote procedure call.** An event named `SendEmail` or
`CreateInvoice` is a command in disguise. Events describe facts the owner has
already committed; commands have one recipient and an outcome. Mixing them makes
retries and ownership ambiguous.

## Validation checklist

Boundary:

- [ ] The capability has a domain name and an owner.
- [ ] One writer per table; no consumer joins private schema.
- [ ] The contract is smaller than the implementation and versioned.
- [ ] The service can be unavailable without an undocumented global outage.
- [ ] The team can deploy, observe, page and roll back independently.

Data and failure:

- [ ] Every cross-service write has an idempotency key or a dedupe record.
- [ ] The outbox write is in the same transaction as the business change.
- [ ] Consumers handle duplicate, out-of-order and replayed events.
- [ ] Retries are bounded, backed off and limited to transient failures.
- [ ] Timeouts decrease along the call chain.
- [ ] Queues and pools are bounded; load shedding is defined.
- [ ] Sagas have compensations and a test for each failure point.
- [ ] Read consistency is documented and visible to callers.

Extraction:

- [ ] A behavioural baseline exists before the code moves.
- [ ] The seam exists and is tested in-process.
- [ ] Shadow/dual-run compares outcomes without duplicate user effects.
- [ ] Cutover is cohort-based and reversible by flag.
- [ ] Reconciliation covers writes during the transition.
- [ ] Old path, flags and data are retired only after the retention window.

Operations:

- [ ] Service catalogue entry is current.
- [ ] SLO, dashboards, alerts and runbook exist.
- [ ] Traces propagate across HTTP and asynchronous messages.
- [ ] A failed deploy and a failed dependency were both exercised.
- [ ] The rollback was performed in staging, not just documented.

## Sources

- Martin Fowler, Microservices:
  https://martinfowler.com/articles/microservices.html
- Martin Fowler, MonolithFirst:
  https://martinfowler.com/bliki/MonolithFirst.html
- microservices.io, Saga:
  https://microservices.io/patterns/data/saga.html
- microservices.io, Transactional outbox:
  https://microservices.io/patterns/data/transactional-outbox.html
- Microsoft Azure Architecture Center, Idempotent consumer:
  https://learn.microsoft.com/en-us/azure/architecture/patterns/idempotent-consumer
- AWS Builders' Library, Timeouts, retries and backoff with jitter:
  https://aws.amazon.com/builders-library/timeouts-retries-and-backoff-with-jitter/
- W3C, Trace Context:
  https://www.w3.org/TR/trace-context/
- Kubernetes, Deployments:
  https://kubernetes.io/docs/concepts/workloads/controllers/deployment/

## Related

- `references/engineering/architecture/advanced-architecture.md` for the pattern catalogue, comparison
  matrix and migration mechanics.
- `references/application-types/backend-services/distributed-systems.md` for partial failure, idempotency,
  leases, clocks and consistency.
- `references/engineering/networking/advanced-networking.md` for HTTP, gRPC, brokers and discovery.
- `references/engineering/repository/schema-migrations.md` for moving the data.
- `references/engineering/repository/observability-reliability.md` for SLOs, tracing and
  incident response.
