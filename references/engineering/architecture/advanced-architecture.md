---
title: "Advanced application architecture: forces, patterns and migration"
topic: "engineering/architecture/advanced-architecture"
scope: "How 22 application architectures work, when they are justified, what they cost, and how to migrate between them without a rewrite"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://martinfowler.com/articles/microservices.html
  - https://martinfowler.com/bliki/CQRS.html
  - https://martinfowler.com/eaaDev/EventSourcing.html
  - https://alistair.cockburn.us/hexagonal-architecture/
  - https://learn.microsoft.com/azure/architecture/patterns/
  - https://www.domainlanguage.com/ddd/
  - https://adr.github.io/
related:
  - references/engineering/method/architecture-selection.md
  - references/languages/families/advanced-multi-language.md
  - references/application-types/backend-services/distributed-systems.md
  - references/application-types/plugins/browser-extensions-and-plugins.md
---

# Advanced application architecture

Architecture is the set of decisions that are expensive to reverse: boundaries,
data ownership, communication style, deployment shape and public contracts.
This page is the working catalogue behind the selection guidance in
`references/engineering/method/architecture-selection.md`. It explains mechanism and cost,
not fashion. A pattern is justified by a force; if you cannot name the force that
makes a simpler structure fail, the simpler structure is the better default.

## When to use this page

- Choosing the structure for a new application or a substantial subsystem.
- Reviewing whether a proposed split, event flow or plugin model is justified.
- Planning a migration from a monolith, a legacy UI or a distributed mess.
- Writing an ADR that must state consequences, not just a decision.
- Diagnosing coupling, consistency, tenancy or offline failures.
- Read `references/engineering/method/architecture-selection.md` for the short procedure.

## Contents

- [1. Select from constraints](#1-select-from-constraints)
- [2. The comparison matrix](#2-the-comparison-matrix)
- [3. Patterns that most often go wrong](#3-patterns-that-most-often-go-wrong)
- [4. Testing, security and performance by group](#4-testing-security-and-performance-by-group)
- [5. Migration without a rewrite](#5-migration-without-a-rewrite)
- [6. Anti-patterns](#6-anti-patterns)
- [7. Record the decision](#7-record-the-decision)
- [8. Failure modes](#8-failure-modes)
- [9. Verification](#9-verification)
- [Sources](#sources)
- [Related](#related)

## 1. Select from constraints

Architecture selection is constraint elimination, not pattern selection.

### 1.1 Name the forces

| Force | Evidence | Consequence |
| --- | --- | --- |
| Domain complexity | Invariants, exception rules, expert availability | Modelling, bounded contexts |
| Change rate | Deploy frequency per area | Isolate volatile areas behind seams |
| Team topology | Teams, ownership, on-call | Boundaries that match ownership |
| Scale | Requests/s, data volume, tenants | Partitioning, caching, async |
| Consistency | Invariants needing one transaction | Local transactions vs sagas |
| Latency | p50/p95/p99 budgets | Co-location, protocol, caching |
| Availability | Tolerable downtime, failure domains | Redundancy, isolation, degradation |
| Deployment | Cloud, on-prem, desktop, offline | Packaging, updates, sync model |
| Regulation | Residency, retention, audit, deletion | Tenant isolation, immutable logs |
| Lifetime | Prototype, product, platform | How much structure is justified |

Write the top three down. A design that cannot be traced to one is a preference.

### 1.2 Apply the decision ladder

1. **One deployable, one database.** Can module boundaries satisfy the forces?
2. **One deployable, separate schemas.** Enforce ownership without a network.
3. **A few coarse services.** Split only where a force demands independent
   deployment, scaling, isolation or technology. Two services are valid.
4. **Event-driven integration.** Add asynchrony for decoupling, buffering or
   replay, not to avoid designing an interface.
5. **Specialised patterns.** CQRS, event sourcing, actor clusters, active-active
   and plugin ecosystems are expensive; adopt for a named requirement.

### 1.3 State the architecture budget

Every structural element has a recurring cost: build time, deploy pipeline,
observability, on-call, versioning, documentation and cognitive load. A team of
four that cannot operate a service mesh should not adopt one. Budget is a
constraint, not an excuse for neglecting modularity.

### 1.4 Enforce the decision

A boundary that exists only in a wiki is a suggestion. Express the important
rules as automated checks:

```text
domain/ must not import infrastructure/ or framework packages
module A may call only module B's public API package
each module owns its schema; no cross-module database access
public API changes require a contract test against the previous version
every event schema has a compatibility check in CI
```

Use dependency-cruiser, ArchUnit, import-linter, NetArchTest, ESLint rules or a
small import parser. Run the checks in CI.

## 2. The comparison matrix

| Pattern | How it works | Use when | Avoid when | Main tradeoff |
| --- | --- | --- | --- | --- |
| Modular monolith | One deployable, enforced in-process modules with private data | Most products, small teams, strong consistency | Modules need independent scaling or release | Simple operations vs weaker isolation |
| Microservices | Independently deployable services owning their data | Independent teams, scaling, failure isolation, heterogeneous tech | Domain unknown or ops maturity low | Autonomy vs network and consistency cost |
| Service-oriented (SOA) | Coarse services through an enterprise bus or contracts | Existing enterprise systems, shared governance | Greenfield with simple needs | Reuse vs central bottleneck |
| Event-driven | Producers publish facts; consumers react asynchronously | Decoupling, buffering, replay, multiple consumers | Flow must be synchronous and easy to trace | Flexibility vs eventual consistency |
| Domain-driven design | Bounded contexts, aggregates, ubiquitous language | Complex, contested domain with experts | CRUD with little behavioural logic | Model clarity vs modelling effort |
| Hexagonal | Domain core behind ports; adapters for IO | Long-lived domain code, multiple UIs/datastores | Short script or thin CRUD service | Testability vs mapping indirection |
| Clean architecture | Strict dependency rule, inner layers independent | Domain-heavy systems with a long horizon | Small apps, framework-native products | Isolation vs ceremony |
| Layered | Presentation, application, domain, infrastructure | Conventional business apps | The domain leaks into database or UI | Familiarity vs layer leakage |
| Plugin | Stable core with versioned extension points | Tools, IDEs, platforms, customer extensions | One team owns the whole deployment | Extensibility vs compatibility and sandboxing |
| Component-based | UI/runtime composed of replaceable components | Design systems, large frontends, modular editors | Tiny pages with no reuse | Reuse vs prop/contract complexity |
| Actor model | Isolated actors with mailboxes and supervision | Concurrency, telemetry, games, distributed state | Simple request/response CRUD | Fault isolation vs reasoning and mailbox limits |
| Message-driven | Components communicate through durable messages | Reliable background work, integration, spikes | Immediate user-facing consistency required | Durability vs latency and operations |
| Distributed system | Multiple processes/hosts coordinate over a network | Scale, geography, availability, isolation | One machine and process suffice | Capability vs partial failure |
| Reactive | Event streams, non-blocking propagation, backpressure | Streaming UIs, telemetry, high-concurrency IO | Small request/response workload | Responsiveness vs complexity |
| Data-oriented design | Data layout and access patterns drive structure | Games, simulation, analytics, hot loops | CRUD with varied ad hoc queries | Cache efficiency vs flexibility |
| Functional core, imperative shell | Pure decision logic around effectful orchestration | Business rules with IO at the edges | Logic is inherently stateful and IO-bound | Testability vs discipline |
| CQRS | Separate write and read models | Read/write loads or shapes differ substantially | Simple CRUD or strict read-after-write everywhere | Read performance vs projection complexity |
| Event sourcing | State is a fold over an append-only log | Audit, replay, temporal queries, multiple projections | No audit/replay need, large unstructured state | History vs storage, versioning, rebuild cost |
| Repository | Collection-like interface over persistence | Domain must not depend on a specific ORM | It only wraps an ORM call without a seam | Swappability vs abstraction leakage |
| Dependency injection / IoC | Dependencies supplied at a composition root | Testability, lifecycle scopes, multiple implementations | Exactly one trivial implementation | Explicitness vs container complexity |
| Multi-tenant | Shared code with per-tenant data isolation | SaaS with many customers | A single-tenant deployment is required | Cost efficiency vs isolation risk |
| Offline-first | Local authoritative store plus sync | Mobile, desktop, field work, unreliable networks | Always-online, strongly consistent global writes | Availability vs conflict resolution |

| Pattern | Implementation requirements | Testing focus | Security focus | Performance focus | Migration | Example structure |
| --- | --- | --- | --- | --- | --- | --- |
| Modular monolith | Module APIs, private schemas, dependency rules | Module units, in-process integration, boundary rules | One trust boundary; authorisation per module | In-process calls, query plans, pooling | Extract module behind interface, then process | `src/modules/{orders,billing}/{api,domain,infra}` |
| Microservices | Contracts, per-service CI/CD, tracing, idempotency, data ownership | Contract, component, end-to-end, failure injection | Service identity, mTLS, least privilege | Hops, payload size, pooling, caching | Strangler by capability, never by layer | `services/orders/{src,api,deploy}` |
| SOA | Canonical schemas, bus governance, versioning | Message contracts, bus integration | The bus is a trust boundary | Broker throughput, message size | Facade old and new | `integrations/{crm,erp}/schemas` |
| Event-driven | Schema registry, outbox, idempotent consumers, DLQ | Consumer contract, replay, duplicates | Event authorisation, payload minimisation | Partitioning, ordering keys, lag | Dual-publish, then move consumers | `events/{schema,producer,consumer}` |
| DDD | Context map, aggregates, domain events, ACLs | Aggregate invariants, context mapping | Context/tenant isolation, per-aggregate auth | Aggregate size, lazy loading | Introduce contexts around modules | `contexts/{sales,shipping}/{domain,app,infra}` |
| Hexagonal | Ports, adapters, composition root, DTO mapping | Domain with fakes, adapter contracts | Adapter validates at the edge | Avoid per-call graph mapping | Add port around IO, swap adapter | `core/{domain,ports}`, `adapters/{http,db}` |
| Clean | Dependency rule, use-case interactors, entities | Use-case and boundary tests | Authorisation in use cases | Use-case granularity, transaction scope | Extract one use case at a time | `entities,usecases,adapters,frameworks` |
| Layered | Layer contracts, DTOs, transaction boundaries | Layer integration, service tests | Presentation never trusted | N+1 queries, chatty layers | Add anti-corruption layer first | `web,service,domain,repository` |
| Plugin | Versioned SPI, discovery, permissions, lifecycle, sandbox | Host-with-fake, ABI compatibility, crash isolation | Untrusted code boundary, capability grants | Load time, IPC, plugin memory | Ship SPI, move features out | `host/{spi,loader}`, `plugins/*` |
| Component-based | Component API, state ownership, slots, theming | Visual, interaction, accessibility, contract | XSS (web), IPC (desktop) | Render cost, bundle size | Replace leaf components first | `ui/components`, `ui/patterns` |
| Actor | Mailboxes, supervision, backpressure, location transparency | Deterministic messages, supervision | Message auth, actor isolation | Mailbox depth, scheduling | Wrap stateful services as actors | `actors/{supervisor,worker}` |
| Message-driven | Broker, retries, DLQ, idempotency, schema | Delivery, poison messages, ordering | Authenticity, payload encryption | Throughput, prefetch, batch size | Queue in front of existing calls | `jobs/{producer,worker,contracts}` |
| Distributed | Failure detection, timeouts, consensus or leases | Partition, latency, clock skew, chaos | mTLS, identity, replay protection | Tail latency, fan-out, RTT | Extract stateless edges first | `services`, `infra`, `observability` |
| Reactive | Stream operators, schedulers, backpressure | Stream semantics, cancellation, slow consumer | Resource exhaustion, floods | Demand management, fusion | Introduce at IO edge | `stream/{source,operators,sink}` |
| Data-oriented | SoA layouts, handles, archetypes, batch systems | Property tests, determinism | Bounds checks, untrusted assets | Cache lines, SIMD, allocations | Profile, refactor hot systems | `world/{components,systems,archetypes}` |
| Functional core | Pure functions, immutable data, effect boundary | Property tests, golden cases | Validation at shell | Allocation, copying, laziness | Extract calculations from handlers | `core/`, `shell/{http,db}` |
| CQRS | Separate models, projections, eventual consistency | Projection rebuild, lag, idempotency | Read-model filtering | Read indexes, projection throughput | Add read model beside writes | `write/{domain,store}`, `read/{projections}` |
| Event sourcing | Event store, versioning, snapshots, projections | Replay, upcasters, concurrency | Append auth, tamper evidence | Stream length, snapshot cadence | Introduce for one aggregate | `events/`, `aggregates/`, `projections/` |
| Repository | Interface per aggregate, mapping, transaction scope | Fake repository, contract tests | Tenant/user scoping | Query shape, eager vs lazy | Wrap DAO, move callers | `domain/ports`, `infra/repositories` |
| DI / IoC | Composition root, lifetimes, config validation | Wiring and scope tests | No service-locator leaks | Startup graph, singleton contention | Composition root first | `main.ts`, `container/` |
| Multi-tenant | Tenant identity propagation, row/schema/db isolation | Cross-tenant isolation, migrations | Tenant escape is the critical bug | Noisy neighbour, per-tenant index | Add key, backfill, enforce centrally | `tenant/`, `db/{shared,dedicated}` |
| Offline-first | Local store, operation log, sync, conflict policy | Convergence, replay, conflict, clock skew | Local encryption, server auth | Sync payload, battery, index size | Cache first, then offline writes | `sync/{protocol,merge}`, `local/db` |

## 3. Patterns that most often go wrong

### 3.1 Modular monolith

The failure is not the monolith; it is the absence of enforced modules. Shared
`utils`, cross-module joins and shared entities create a distributed system
without the network.

```text
src/
├── modules/orders/{api,domain,application,infra}
├── modules/billing/{api,domain,application,infra}
├── platform/            # logging, config, clock, ids
└── main.ts              # composition root only
```

- A module owns its tables. No cross-module foreign keys; reference by id.
- Other modules import only `modules/<name>/api`; everything else is private.
- Transactions do not span modules. Use an in-process event or outbox when a
  consequence must be reliable.
- APIs return DTOs, never ORM entities that leak schema and lazy loading.
- Enforce boundaries in CI; review exceptions explicitly.

Extraction is mechanical: put a client behind the same interface, then move the
module and its schema. A modular monolith is a service incubator.

Failure modes: shared entity classes, cross-module repositories, one migration
directory, "just this once" imports, and events that are synchronous calls.

### 3.2 Microservices

A microservice is an independently deployable unit with its own data and
contract. The count is an output of team and scaling constraints.

| Concern | Requirement |
| --- | --- |
| Data | Owns its schema; no other service writes it |
| Contract | Versioned API/event with compatibility tests |
| Deployment | Independent pipeline, rollback, health checks |
| Failure | Timeouts, bounded retries with jitter, circuit breaking |
| Identity | Workload identity, mTLS or signed requests |
| Observability | Correlation ids, RED/USE metrics, structured logs |
| Operations | Runbook, SLO and an owner |

Hard parts: distributed transactions (use a saga or one aggregate per
transaction); version skew (additive changes, tolerant readers); chattiness (fan-
out multiplies tail latency and failure modes; aggregate at a BFF); local
development (fakes, contracts, minimal compose); reporting (warehouse/read model,
not a shared database).

Failure modes: distributed monolith, shared database, unbounded synchronous
chains, entity services, one team owning twenty services.

### 3.3 Event-driven architecture

An event is a fact in the past tense; a command is a request. Mixing them
produces handlers that both decide and announce.

```text
producer: write state + append outbox row in one transaction
relay:    read outbox, publish, mark sent
consumer: deduplicate by event id, apply, acknowledge
failure:  retry with backoff -> DLQ -> operator replay
```

- Publish after commit; dual writes lose events.
- At-least-once is normal: consumers must be idempotent.
- Ordering is per partition key; choose the key that matches the invariant.
- Schema evolution is a contract: add optional fields, never repurpose one.
- Poison messages need a retry budget, DLQ, alert and replay tool.
- Replay changes state; separate side effects such as email from projections.
- Retention and deletion are decisions, not defaults.

Failure modes: event soup, events as RPC, silent consumer failure, unbounded
retries, and a replay that sends real notifications again.

### 3.4 Domain-driven design boundaries

DDD is a modelling discipline, not a folder layout. It earns its cost when the
domain has real invariants and language that experts use differently.

- **Bounded context**: one model with one meaning. Billing's `Customer` and
  support's `Customer` are different models.
- **Aggregate**: the consistency boundary; one transaction modifies one. Large
  aggregates cause contention; small ones move invariants into sagas.
- **Domain event**: a fact emitted after an invariant holds, not a general bus.
- **Anti-corruption layer**: translate at the boundary; do not adopt a vendor or
  legacy model as your domain.
- **Context map**: name relationships so integration cost is visible.

Do not use DDD for CRUD. An anemic model with DDD vocabulary adds ceremony
without protecting invariants. A rich model without transaction discipline is a
demo.

Failure modes: one giant aggregate, cross-aggregate transactions, notification-
only domain events, repositories exposing query objects.

### 3.5 Hexagonal and clean architecture

The dependency rule is the product: domain code depends on abstractions it owns;
infrastructure depends on the domain. The composition root wires adapters.

```text
src/
├── domain/            # entities, value objects, invariants
├── application/{ports,usecases}
├── adapters/{http,postgres,queue}
└── main.ts            # composition root
```

- Ports use domain terms, not SQL or HTTP: `OrderRepository.find_by_customer`,
  not `query(sql)`.
- DTOs at the edge map to domain types; never bind entities to JSON.
- Transaction boundaries live in the application layer.
- Adapters have contract tests against the real dependency; a fake alone does
  not prove the adapter.

Skip a port when there is one implementation and no seam value. Fifteen layers
for a CRUD endpoint is ceremony. Failure modes: ports mirroring the ORM, domain
entities annotated with framework metadata, use cases calling the container.

### 3.6 CQRS and event sourcing

CQRS separates the write model from read models. Event sourcing stores state as
an ordered log and derives state by folding events. They are independent.

Use CQRS when read/write shapes or loads differ materially. Use event sourcing
when audit, temporal queries, replay or multiple projections are genuine needs.

| Requirement | Why |
| --- | --- |
| Event versioning and upcasting | Old events must remain readable |
| Idempotent, ordered application per stream | Retries and concurrency are normal |
| Snapshots or compaction | Rebuild time grows with history |
| Projection rebuild tooling | A projection bug must be repairable |
| Explicit consistency contract | Read models lag; the UI must tolerate it |
| Command-level authorisation | Events are facts, not permissions |
| Retention and deletion policy | Personal data cannot live forever |

Do not event-source a large mutable document, a reporting table, or a system with
no audit/replay need. The cost is schema evolution, projection operations and
reasoning about time.

Failure modes: UI intent encoded as events, unrebuildable projections,
unbounded streams, synchronous read-after-write assumptions.

### 3.7 Plugin architecture

A plugin host trades control for extensibility. Assume plugin code is untrusted
and buggy.

```text
host/{spi,loader,sandbox,registry}
plugins/example/{manifest.toml,src/lib.rs}
```

- Version the ABI, not just the plugin; reject mismatch before calling.
- Pass opaque handles or plain data. Never share runtime objects, allocators or
  exceptions.
- Define lifecycle: discover, validate, load, initialise, enable, disable,
  unload. Unload must release threads, timers, handles and UI.
- Grant capabilities explicitly. A plugin that can do everything is remote code
  execution with a manifest.
- Isolate failure: a native segfault kills the host; use a process or WASM
  sandbox for untrusted extensions.
- Keep the SPI small; every method is a compatibility promise.

See `references/application-types/plugins/browser-extensions-and-plugins.md` for native,
WASM, script, browser and IDE models.

Failure modes: ABI drift, plugins pinned to old hosts, unload leaks, plugin UI
blocking the host thread, no permission review.

### 3.8 Offline-first

Offline-first makes the local store authoritative for user actions and treats the
network as a replication channel. It is a data problem before a sync library.

```text
local write -> local transaction -> operation log -> sync -> server
server -> change feed -> local apply -> conflict policy -> UI
```

Decide explicitly: consistency model (which invariants hold locally); conflict
policy (LWW loses data, CRDTs constrain types, manual merge is honest but
expensive); client-generated ids; logical/server clocks, never device time;
tombstones for deletion; server-authoritative authorisation; encryption at rest;
and a schema window for old clients that sync after upgrade.

Use it for field work, mobile, unreliable desktop and collaborative editing. Do
not use it for globally serialisable writes, data too large to replicate, or a
team that cannot operate conflict resolution.

Failure modes: sync loops, duplicates, clock ordering, unbounded operation logs,
silent LWW loss, unencrypted local databases.

## 4. Testing, security and performance by group

| Group | Test shape | Must prove |
| --- | --- | --- |
| Modular monolith | Unit + in-process integration + boundary rules | Modules cannot bypass APIs |
| Microservices | Contract + component + end-to-end + failure injection | Consumers survive change and partial failure |
| Event-driven | Schema compatibility + replay + duplicate delivery | Idempotency, ordering, DLQ recovery |
| DDD/hexagonal | Domain unit + use-case + adapter contract | Invariants hold without IO; adapters match reality |
| CQRS/ES | Aggregate + projection rebuild + upcaster | Old events replay; read model converges |
| Plugin | Host with fake + ABI mismatch + crash isolation | Incompatible plugins rejected; host survives |
| Offline-first | Convergence + conflict + interrupted sync | Replay idempotent; conflicts resolve per policy |

**Security.** Trust boundaries follow deployment boundaries; an in-process call is
not one. Authenticate at the edge, authorise at the resource, propagate identity
explicitly, validate events and plugin payloads, minimise payloads, test tenant
isolation, and sandbox plugin code.

**Performance.** In-process calls are nanoseconds to microseconds; a network hop
is milliseconds plus failure modes. Do not distribute a hot loop. Measure tail
latency, not averages. Keep projection lag and consumer lag visible. Offline
performance is dominated by local writes, index size and sync batch size.

## 5. Migration without a rewrite

1. **Characterise behaviour.** Capture inputs, outputs, traces and journeys.
   Without an oracle, "preserve behaviour" is an opinion.
2. **Create a seam.** Put the old component behind an interface the domain needs;
   introduce DTOs/view models if callers import framework types.
3. **Route a slice.** One endpoint, screen, file type or tenant behind a flag.
4. **Run in parallel.** Shadow reads, dual writes with reconciliation, or cohort
   A/B on real data.
5. **Cut over by surface.** Each step independently releasable and reversible.
6. **Move data.** Expand, backfill, dual-write/CDC, verify, contract, remove.
7. **Retire.** Delete adapter, dependency, flags and tests when the last caller
   moves, or both paths rot.

| From → To | First move | Parity evidence | Rollback |
| --- | --- | --- | --- |
| Monolith → modules | Module API and private schema | Boundary tests, unchanged behaviour | Keep old package |
| Modules → services | Remote API behind a client | Contract, latency, failure tests | Route in-process |
| Sync → events | Outbox and one consumer | Duplicate/replay tests, lag | Disable consumer |
| CRUD → CQRS | Read model beside writes | Read parity and lag | Read write model |
| State → event-sourced | Events for one aggregate | Replay equals current state | Snapshot as source |
| Single → multi-tenant | Tenant key and enforcement | Cross-tenant isolation tests | Per-tenant flag |
| Online → offline | Cache, then local writes | Convergence and conflict tests | Server-authoritative mode |
| UI → plugin | SPI and one feature | ABI and lifecycle tests | Built-in flag |

Do not split by layer, rewrite and migrate simultaneously, migrate data without
a restore rehearsal, or remove the old path before a full business cycle.

## 6. Anti-patterns

| Anti-pattern | Symptom | Correction |
| --- | --- | --- |
| Distributed monolith | Shared database, joint deploys | Merge or fix ownership |
| Entity services | One CRUD service per table | Coarsen around capabilities |
| Anemic domain + DDD vocabulary | Getters/setters plus "aggregate" folders | Model invariants or drop ceremony |
| Repository over ORM | Interface mirrors ORM, no seam | Use the ORM or design a domain port |
| Event sourcing by default | Every entity is a stream | State + audit unless replay is needed |
| Event soup | No schema owner, key or DLQ | Contract, key, retry, ownership |
| Shared database integration | Hidden coupling, lock contention | API/event contract, one owner |
| Nano-services | Dozens for a small domain | Coarsen; count operational cost |
| Architecture astrology | Diagrams disconnected from code | Fitness functions and ADRs |
| `WHERE tenant_id` only | One missed predicate leaks data | Central enforcement + tests |
| Big-bang replacement | Long branch, no shippable step | Strangler with parity oracle |
| Pattern cargo cult | Pattern present, force absent | Return to constraints |

## 7. Record the decision

```markdown
# ADR-014: Modular monolith for the billing platform

Status: accepted (2026-12-05)
Context: three teams, one Postgres cluster, weekly releases, no independent
scaling requirement, strong consistency for invoicing.
Decision: one deployable; modules `billing`, `ledger`, `invoicing` with private
schemas and API packages; in-process domain events; outbox for external events.
Consequences: local transactions; module boundaries enforced in CI; extracting
`ledger` later needs a client and schema split.
Rejected: microservices (ops cost); shared database (coupling).
Review trigger: ledger throughput exceeds one node, or a team needs independent
releases.
```

Record rejected alternatives and a review trigger. A decision without a trigger
becomes dogma.

## 8. Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Every change deploys several services | Boundaries cut by layer or shared data | Merge or redesign around capabilities |
| Stale reads after writes | Projection or replica lag hidden from UI | Expose pending state or read your writes |
| Duplicate side effects | At-least-once without idempotency | Deduplicate by event id |
| Lost events | Dual write outside a transaction | Transactional outbox |
| Slow p99 with many services | Fan-out and retries | Aggregate at edge, bound retries, cache |
| Plugin crashes the app | Native plugin in-process | Process/WASM isolation |
| Tenant data leak | Ad hoc authorisation | Central scope enforcement + isolation tests |
| Offline edits overwritten | LWW without version checks | Conflict policy and tombstones |
| Migration never finishes | Big-bang branch, no oracle | Slice by surface, measure, retire |

## 9. Verification

```bash
npx depcruise src --config .dependency-cruiser.cjs    # module boundaries
./gradlew test --tests '*ArchitectureTest'            # JVM boundaries
buf breaking --against '.git#branch=main'             # protobuf contracts
check-jsonschema --check-metaschema schemas/*.json    # event schemas
pytest -q tests/security/test_tenant_isolation.py     # tenant isolation
k6 run load/mixed-workload.js                         # load behaviour
```

For review, verify: each module/service has one data owner; every network call
has timeout, retry and idempotency decisions; every event has a schema, ordering
key and DLQ; every tenant query has an isolation test; every migration step has
rollback and parity evidence. Mark unverifiable claims as assumptions in the ADR.

## Sources

- Martin Fowler, Microservices, https://martinfowler.com/articles/microservices.html
- Martin Fowler, CQRS, https://martinfowler.com/bliki/CQRS.html
- Martin Fowler, Event Sourcing, https://martinfowler.com/eaaDev/EventSourcing.html
- Alistair Cockburn, Hexagonal Architecture, https://alistair.cockburn.us/hexagonal-architecture/
- Eric Evans, Domain-Driven Design, https://www.domainlanguage.com/ddd/
- Azure Architecture Patterns, https://learn.microsoft.com/azure/architecture/patterns/
- Architecture Decision Records, https://adr.github.io/

## Related

- `references/engineering/method/architecture-selection.md` for the short decision procedure.
- `references/application-types/backend-services/distributed-systems.md` for retries, idempotency, outbox.
- `references/application-types/plugins/browser-extensions-and-plugins.md` for extension
  ABI, lifecycle and sandboxing.
- `references/languages/families/advanced-multi-language.md` for boundaries across runtimes.
