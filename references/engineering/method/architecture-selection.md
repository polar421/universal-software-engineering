---
title: "Architecture selection: choosing structure from forces"
topic: "engineering/method/architecture-selection"
scope: "How to choose paradigms, boundaries and patterns from constraints, and how to record and evolve the decision"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://martinfowler.com/architecture/
  - https://adr.github.io/
  - https://12factor.net/
  - https://learn.microsoft.com/azure/architecture/guide/
related:
  - references/engineering/method/engineering-workflow.md
  - references/application-types/backend-services/distributed-systems.md
  - references/engineering/project-management/documentation-and-project-management.md
---

# Architecture selection

Architecture is the set of decisions that are expensive to reverse: boundaries,
data ownership, communication style, deployment shape and public contracts.
Most architecture advice fails because it prescribes a pattern without naming
the forces that make it appropriate.

## When to use this page

- Starting a system or a significant new subsystem.
- Deciding whether to split a monolith or merge services.
- Choosing module boundaries, layering or a plugin model.
- Reviewing a design for coupling, testability or operational cost.
- Recording a decision that future maintainers will question.

Pattern catalogues and API details live in `backend/distributed-systems.md`
and `method/evidence-and-reporting.md`.

## Contents

1. Forces before patterns
2. Paradigms and what they change
3. Boundary styles
4. Distributed vs modular monolith
5. Domain-driven design, used sparingly
6. Patterns worth knowing
7. Dependency injection and composition
8. Public contracts and versioning
9. Recording decisions and debt
10. Decision matrix
11. Replacing a component without a rewrite
12. Failure modes

## 1. Forces before patterns

Ask these before drawing boxes:

| Force | Question | Consequence |
| --- | --- | --- |
| Domain complexity | Are the rules intricate and changing? | Investment in modelling and boundaries |
| Change rate | Which parts change weekly, which yearly? | Isolate the volatile parts |
| Team shape | How many teams, where, with what skills? | Conway's law is real; boundaries should match ownership |
| Scale | Requests, data volume, tenants | Caching, partitioning, async |
| Consistency | Which invariants must be immediate? | Transactions vs eventual consistency |
| Latency | User-facing budget, tail behaviour | Co-location, caching, protocol choice |
| Deployment | On-prem, cloud, desktop, offline | Packaging, updates, connectivity assumptions |
| Regulatory | Data residency, audit, retention | Isolation, logging, deletion paths |
| Lifetime | Prototype, product, platform | How much structure is justified |

Write the top three forces down. A design that ignores them is fashion.

## 2. Paradigms and what they change

- **Procedural**: explicit steps and shared state. Simple for scripts and
  data pipelines; scales poorly when state and rules spread.
- **Object-oriented**: polymorphism and encapsulation around behaviour. Strong
  for UI frameworks and rich domains; prone to deep hierarchies and mutable
  shared state.
- **Functional**: pure functions, immutable data, composition. Strong for data
  transformation, concurrency and testing; can be inefficient without care and
  alien to teams without the background.
- **Data-oriented**: layout and access patterns first (ECS, columnar data).
  Strong for games, simulation and analytics; less natural for CRUD.

Most production systems mix them. The mistake is applying one paradigm as an
identity rather than a tool.

## 3. Boundary styles

**Layered**: presentation → application → domain → infrastructure. Simple and
familiar; the risk is the domain depending on the database and framework.

**Hexagonal / ports and adapters**: the domain exposes ports (interfaces);
adapters implement them for HTTP, database, queue, UI. Testable core, explicit
integration seams. Costs indirection and mapping code.

**Clean architecture**: a stricter dependency rule (inner layers know nothing
of outer). Useful for long-lived domain-heavy systems; overkill for CRUD.

**Modular monolith**: one deployable with enforced module boundaries (separate
packages, no cross-module imports of internals). The best default for most
teams: transactions are local, operations are simple, boundaries can become
services later.

**Microservices**: independently deployable services owning their data. Justified
by independent scaling, team autonomy, fault isolation or heterogeneous
technology. Costs: network failure, distributed transactions, observability,
versioning, operational load.

**Event-driven**: producers emit events, consumers react. Decouples and enables
replay; makes flow hard to follow and consistency eventual.

**Plugin architecture**: a stable core with extension points. Good for tools and
platforms; requires versioned interfaces and sandboxing.

## 4. Distributed vs modular monolith

Split only when at least two of these are true:

- Different scaling needs that cannot be met by one deployable.
- Separate teams that cannot coordinate releases.
- A hard isolation requirement (security, compliance, failure domain).
- A technology mismatch that is genuinely necessary.
- Independent release cadence that materially matters.

Do not split because "microservices are modern", because the codebase is messy
(a mess in one process becomes a distributed mess), or to avoid fixing module
boundaries.

If you split:

- One owner per data set; no shared database writes.
- Contracts versioned; backward compatibility is a requirement.
- Timeouts, retries with jitter, idempotency and circuit breakers from day one.
- Distributed tracing and correlation ids.
- A local development story that does not require ten services.

## 5. Domain-driven design, used sparingly

DDD is valuable when the domain is complex and the language is contested.

Useful concepts:

- **Ubiquitous language**: the same terms in code, docs and conversation.
- **Bounded context**: a boundary within which a model has one meaning.
  "Customer" in billing and in support may be different models.
- **Aggregate**: a consistency boundary; one transaction modifies one aggregate.
- **Domain event**: something that happened, in past tense, that other contexts
  may react to.
- **Anti-corruption layer**: translation at the boundary between models.

Skip the ceremony (repositories for every entity, domain services everywhere)
when the domain is simple CRUD. Complexity that does not pay for itself is
technical debt with better vocabulary.

## 6. Patterns worth knowing

| Pattern | Use when | Avoid when |
| --- | --- | --- |
| Strategy | Behaviour varies by configuration or platform | One implementation will ever exist |
| Adapter | Integrating a third-party or platform API | The API is already yours and stable |
| Repository | Persistence must be swappable or testable | It merely wraps an ORM with no abstraction gain |
| Unit of work | Multiple writes must commit together | Each write is independent |
| Observer/event emitter | Decoupled notification | Ordering and failure semantics are critical |
| CQRS | Read and write models differ substantially | Simple CRUD; it adds sync complexity |
| Saga | Multi-service business transaction | A local transaction suffices |
| Outbox | Reliable event publication with a database write | Events are best-effort and loss is acceptable |
| Circuit breaker | Remote dependency fails repeatedly | Local calls or guaranteed availability |
| Strangler fig | Incremental replacement of a legacy system | A small system that can be rewritten safely |
| Feature flag | Decoupling deploy from release | Permanent branching by flag; flag debt |

Patterns are vocabulary for trade-offs, not checkboxes.

## 7. Dependency injection and composition

The goal is explicit dependencies and testability, not a container.

- Pass dependencies into constructors/functions; do not reach for globals.
- Compose the object graph at the application boundary (`main`, startup,
  composition root).
- In dynamic languages, a module-level singleton is still a global; make
  replacement possible for tests.
- Use a DI container when the graph is large and lifecycle scopes matter
  (request, job, session); otherwise manual wiring is clearer.
- Avoid service locators; they hide dependencies and complicate tests.

## 8. Public contracts and versioning

Anything another team, app or customer depends on is a contract:

- HTTP/GraphQL/gRPC APIs, message schemas, CLI flags, file formats, database
  views, plugin interfaces, environment variables.
- Additive changes are usually safe; removals and semantic changes are not.
- Version explicitly when breaking; support the previous version for a stated
  window.
- Validate requests against the schema; generate clients from the contract
  where possible.
- Deprecate in public: announce, instrument usage, set a removal date, remove.
- Test backward compatibility with a consumer or a golden client.

## 9. Recording decisions and debt

Use an ADR (template: `templates/architecture-decision-record.md`) for decisions
that are costly to reverse:

```text
Title: Use a modular monolith for the billing platform
Status: accepted
Context: three teams, one database, weekly releases, no independent scaling need
Decision: single deployable with enforced module packages and separate schemas
Consequences: local transactions; module boundaries enforced in CI; split later if needed
Alternatives: microservices (operational cost), shared database with separate apps (coupling)
```

Keep a debt register with impact, likelihood, owner and trigger for repayment.
Debt that nobody owns is not a plan; it is a hope.

## 10. Decision matrix

| Situation | Default | Consider instead |
| --- | --- | --- |
| New product, small team | Modular monolith | Serverless for spiky workloads |
| Complex domain, long life | Hexagonal core + modular monolith | DDD tactical patterns where justified |
| Many teams, independent releases | Service boundaries aligned to ownership | Modular monolith with module ownership if ops are immature |
| Read-heavy public content | Static/CDN + cache | SSR for personalisation |
| High-volume writes | Queue + batch/stream processing | Synchronous writes only if required |
| Desktop app needing native integration | Native shell + shared core | Tauri/Electron for web skills |
| Plugin ecosystem | Stable core + versioned interfaces | Forking per customer |
| Prototype | Simplest thing that works | Architecture investment after product fit |

## 11. Replacing a component without a rewrite

Replacing a UI toolkit, ORM, protocol or runtime is a migration, not a rewrite.
The expensive failure is a big-bang branch that diverges for months and cannot
be shipped incrementally.

1. **Make the seam explicit first.** Put the old component behind an interface
   the domain already needs (render, persist, publish). If the domain imports
   toolkit types directly, extract view models or DTOs before swapping anything.
2. **Turn current behaviour into an oracle.** Characterization tests, golden
   files and recorded inputs define parity. Without them, "preserve behaviour"
   is an opinion.
3. **Run both implementations.** For a UI, render the same state through old and
   new views behind a flag; for a data layer, shadow-read and compare. Keep the
   comparison in production-like data, not only fixtures.
4. **Cut over by surface, not by layer.** One screen, one endpoint or one file
   format at a time is reversible. Rewriting every call site before the first
   one ships is not.
5. **Keep rollback real.** The old path stays deployable until parity is
   measured. A flag that cannot be turned off is a rewrite with extra steps.
6. **Check what the compiler cannot.** Keyboard order, focus, screen-reader
   names, HiDPI, platform menus, file dialogs, installer size and startup time
   are part of the behaviour being preserved.
7. **Retire deliberately.** Delete the old adapter, its dependencies and its
   tests in the same change that removes the flag; otherwise both paths rot.

Exit criteria belong in the plan: which surfaces are migrated, which parity
checks pass, what performance delta is acceptable, and when the old dependency
is removed. For UI work, pair this with the framework-specific verification in
`references/platforms/linux/desktop-frameworks.md` or `references/languages/rust/rust-gui.md`.

## 12. Failure modes

| Failure | Symptom | Correction |
| --- | --- | --- |
| Distributed monolith | Services deploy together and share a database | Merge or fix data ownership |
| Abstraction astronautics | Every call goes through three interfaces | Delete layers that add no seam |
| Pattern-driven design | Patterns without a force | Return to constraints |
| Shared database across services | Hidden coupling, lock contention | One owner per dataset |
| No composition root | Globals and hidden dependencies | Explicit wiring at startup |
| Breaking API change without version | Clients fail on deploy | Additive change or versioned endpoint |
| Architecture by diagram | Reality diverges from the document | Fitness functions and code review |
| Big-bang replacement | Long-lived branch, no shippable intermediate | Migrate behind a seam, one surface at a time |

## Sources

- Martin Fowler, Architecture, https://martinfowler.com/architecture/
- Architecture Decision Records, https://adr.github.io/
- Azure Architecture Center, https://learn.microsoft.com/azure/architecture/guide/
- The Twelve-Factor App, https://12factor.net/

## Related

- `references/engineering/method/engineering-workflow.md` for executing the decision.
- `references/application-types/backend-services/distributed-systems.md` for service-level patterns.
- `templates/architecture-decision-record.md` for recording it.
- `references/engineering/project-management/documentation-and-project-management.md` for docs.
