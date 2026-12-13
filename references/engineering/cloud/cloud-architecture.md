---
title: "Cloud architecture: identity, network, resilience and cost"
topic: "engineering/cloud/cloud-architecture"
scope: "How to choose cloud workload shapes and design identity, network, data, resilience, cost controls and migration paths without treating a provider catalogue as architecture"
status: researched
last_verified: 2026-12-13
confidence: medium
sources:
  - https://csrc.nist.gov/pubs/sp/800/145/final
  - https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html
  - https://learn.microsoft.com/en-us/azure/architecture/framework/
  - https://cloud.google.com/architecture/framework
  - https://kubernetes.io/docs/concepts/architecture/
  - https://www.finops.org/framework/
related:
  - references/platforms/embedded-cloud/embedded-and-cloud.md
  - references/engineering/production/deployment-strategies.md
  - references/engineering/operations/reliability-engineering.md
---

# Cloud architecture

Cloud architecture is the design of failure domains, identities, data flows and cost boundaries across rented infrastructure. The provider catalogue is an implementation detail; the architecture is the set of decisions that remain true when a managed service is replaced.

This page covers workload shape, landing zones, identity, network segmentation, resilience, cost, infrastructure as code and portability. It does not attempt to compare every provider service or replace a provider's reference architecture. Runtime packaging and deployment mechanics are covered by the linked pages.

## When to use this page

- You are starting a new cloud-hosted system and need to choose workload and data-service shapes.
- You are reviewing an existing deployment for single points of failure, excessive privilege or uncontrolled cost.
- You are planning a migration from a VM, a data centre or another provider.
- You need a landing-zone structure for accounts, projects, network and audit.
- You need to explain the availability and durability claims of a design.
- Do not use this page as a provider certification guide; verify service limits, SLAs and regional availability in the provider's current documentation.

## The model

Cloud architecture has four planes:

| Plane | Question | Typical controls |
| --- | --- | --- |
| Identity and governance | Who may create, read, change or delete what? | Accounts/projects, roles, policy, audit logs, guardrails |
| Network | How does traffic reach the service, and what can it reach? | Segmentation, ingress/egress, DNS, TLS, load balancing, private endpoints |
| Workload | Where does code run, and how does it scale? | VM, container, serverless, batch, managed runtime |
| Data | Where does state live, and how is it protected and recovered? | Managed database, object storage, backup, replication, retention |

A provider's **region** is a geographic failure domain. An **availability zone** is an isolated failure domain inside a region, but the exact isolation and latency guarantees are provider-specific. A multi-zone design improves availability for many failures; it does not survive a regional control-plane outage or a bad global configuration change. Multi-region adds data consistency, cost and operational complexity; use it only when the recovery objective justifies it.

The **shared responsibility model** is a boundary, not a transfer of all risk. The provider secures the underlying facilities and managed-service infrastructure. You remain responsible for identity configuration, data classification, access policy, application code, network rules, encryption choices and the correctness of your backups. A managed database is not a backup; a managed Kubernetes service is not a secure workload configuration.

## Working knowledge

### Choose the workload shape

| Shape | Good fit | Watch |
| --- | --- | --- |
| Virtual machine | Lift-and-shift, custom kernel or agent, predictable long-running load | Patching, scaling, host failure, image lifecycle |
| Container on a managed orchestrator | Many services, standard deployment units, team autonomy | Cluster upgrades, network policy, resource requests, control-plane cost |
| Serverless function | Event-driven, spiky, short-lived work | Cold start, execution limits, local state, vendor API coupling |
| Managed application runtime | Web apps with a supported language/runtime contract | Runtime version support, build model, scaling limits |
| Batch or job service | ETL, rendering, periodic heavy work | Queueing, retries, idempotency, cost of idle capacity |
| Edge/CDN | Static content and latency-sensitive ingress | Cache invalidation, auth at the edge, origin protection |

Start from the workload's latency, duration, state and scaling profile. A container platform is not automatically better than a VM, and serverless is not automatically cheaper. Measure the unit cost at realistic utilization.

### Landing zone and accounts

Use separate accounts, projects or subscriptions for environments and for security boundaries. A shared account with naming conventions is not a security boundary.

A minimal landing zone includes:

- a central identity provider and a break-glass procedure;
- separate production, staging, development and shared-services scopes;
- centralized audit logs with restricted write access and a retention policy;
- organization-level guardrails that block public storage, unused regions or privilege escalation;
- a network baseline with defined ingress, egress and private connectivity;
- a tagging and cost-allocation standard;
- an infrastructure-as-code repository and a reviewed change path.

Guardrails should be enforceable policy, not a wiki page. Test that a prohibited resource is actually denied. Keep an exception process with an owner and an expiry.

### Identity is the primary control

- Prefer workload identity or short-lived credentials over static access keys.
- Give each workload its own role and the minimum actions on specific resources. Avoid wildcard actions and wildcard resources.
- Separate human administrative access from application runtime identity.
- Require strong authentication for humans and log every privileged action.
- Use permission boundaries or policy conditions to limit delegated administration.
- Remove unused roles and credentials; rotate secrets that cannot be removed.
- Protect the identity provider itself: it is a high-value control plane.

A compromised workload with broad instance-role permissions can read data, delete backups and create new resources. Treat the role as part of the application's security design, not as deployment plumbing.

### Network design

Define the traffic paths before choosing services:

```text
internet -> edge/CDN/WAF -> load balancer -> service -> private data endpoint
internal service -> service discovery -> private service
operator -> bastion/identity-aware proxy -> private administration endpoint
```

- Put data stores and internal services in private subnets or private endpoints. Do not rely on a security group alone to make a public service private.
- Restrict egress. A workload that can reach the whole internet can exfiltrate data and download tooling.
- Use TLS for service-to-service traffic where the threat model requires it; do not assume the private network is trusted.
- Centralize DNS and certificate management. A failed certificate renewal is an outage.
- Protect the instance metadata endpoint against server-side request forgery. Require IMDSv2-style protections where the provider offers them, and block metadata access from application proxies.
- Log flow logs, DNS queries and load-balancer access logs with a retention and privacy policy.

### Data and recovery

Classify data before choosing a store. The classification determines encryption, residency, retention, access and backup requirements.

- Use managed backups with point-in-time recovery where the recovery objective requires it, and test restore. A backup that has never been restored is a hypothesis.
- Understand replication lag and failover semantics. A read replica is not a backup; a cross-region copy may be asynchronous.
- Define recovery point objective (RPO) and recovery time objective (RTO) before choosing a topology.
- Encrypt at rest and in transit, and manage keys separately from data.
- Set retention and deletion policies that satisfy legal and privacy obligations.
- Test restore into an isolated environment and verify application-level integrity, not only that the database starts.

### Resilience

Map the failure domains:

| Failure | Typical effect | Mitigation |
| --- | --- | --- |
| Process crash | One instance unavailable | Health checks, restart, multiple replicas |
| Zone failure | Some instances and managed services unavailable | Multi-zone deployment, zone-aware data |
| Region failure | Regional control plane and services unavailable | Multi-region only if the RTO justifies it |
| Dependency outage | Requests fail or queue | Timeouts, circuit breakers, degraded mode |
| Bad deployment | New version fails | Canary, rollback, feature flags |
| Data corruption | Wrong data replicated everywhere | Immutable backups, delayed replication, restore tests |
| Quota exhaustion | New resources cannot be created | Quota monitoring and capacity planning |

Resilience is not "we have three replicas". It is a tested response to a named failure with a measurable recovery outcome. Run game days and restore drills; record what actually happened.

### Cost as an architectural constraint

Cost is a non-functional requirement. Model it per unit of work: per request, per tenant, per job or per stored gigabyte. A design that is cheap at low volume can become expensive at scale because of cross-zone traffic, egress, idle capacity, managed-service tiers or log retention.

- Tag resources and enforce cost allocation.
- Set budgets and alerts, but also review the unit cost trend.
- Prefer scale-to-zero for spiky non-critical work; avoid it where cold start violates latency.
- Understand storage tiers, request costs, egress and cross-region replication.
- Delete orphaned volumes, snapshots, load balancers and old images.
- Measure the cost of observability; high-cardinality metrics and long log retention can exceed compute cost.

### Infrastructure as code

Manage cloud resources through versioned code, not console changes.

- Plan and review changes before apply; treat a plan diff as a code review.
- Use remote state with locking and access control.
- Separate state per environment and security boundary.
- Detect and reconcile drift; do not let manual changes accumulate silently.
- Apply policy as code for prohibited resource types and required tags.
- Keep secrets out of state where possible; mark sensitive outputs and restrict access to state storage.
- Test destroy and recreate paths for non-production environments.

### Observability and operations

Collect control-plane audit logs, resource metrics, application traces and structured logs. The provider's control plane can fail independently of your workload; monitor both.

Alert on user-visible symptoms: error rate, latency, saturation and failed background work. A dashboard of CPU graphs is not an SLO. Define service-level indicators and error budgets, and page on burn rate rather than every threshold crossing.

### Portability and exit

Portability is a spectrum, not a binary. Managed services buy operational simplicity at the cost of coupling. Record the coupling you accept:

- proprietary APIs and data formats;
- identity and policy models;
- network primitives and private connectivity;
- managed-service limits and quotas;
- egress and migration costs.

A practical exit plan names the data export path, the replacement service, the test that proves the export is usable and the expected downtime. Do not build a lowest-common-denominator abstraction that gives up the provider's reliability without a concrete portability requirement.

## Testing and debugging

- Deploy to a production-like account with the same network, identity and policy controls. A developer subscription does not prove production guardrails.
- Inject zone failure, dependency latency and quota exhaustion in a controlled environment.
- Restore a backup into an isolated account and verify application reads.
- Run a canary and compare error rate, latency and business metrics.
- Test the break-glass path and confirm it is audited.
- Test that a denied public-storage or wildcard-role change is actually blocked.
- Load-test the ingress path, not only the application process.
- Review the cost of a representative workload, including logs, egress and idle resources.

For debugging, correlate the cloud resource ID, request ID, trace ID and deployment version. Check the control plane first when resources cannot be created or permissions changed; check the data plane when requests fail. A provider status page is evidence of a provider event, not proof that your service failed for the same reason.

## Security

- Treat the cloud control plane as a privileged system. Protect administrator accounts with strong authentication and least privilege.
- Enforce policy at the organization level; do not rely on every team to opt in.
- Block public object storage and public database endpoints by default.
- Use private endpoints and restrict egress.
- Encrypt data and manage keys with a clear rotation and revocation plan.
- Protect workload metadata and instance credentials from SSRF.
- Scan images and infrastructure code; pin and verify third-party modules.
- Log administrative actions and retain them where an attacker cannot delete them.
- Classify data and apply residency, retention and deletion rules.
- Test incident response, including provider escalation and credential revocation.

## Performance

Cloud performance is dominated by distance, queueing and managed-service limits.

- Measure latency from the user's region, not only from the development host.
- Understand cross-zone and cross-region latency and cost.
- Set connection pools and concurrency limits for managed databases; more clients can reduce throughput.
- Watch cold starts, scaling delays and provisioned concurrency.
- Monitor quotas and API rate limits; they become production outages during autoscaling.
- Use caching and CDNs for repeatable content, with correct invalidation.
- Load-test the full path, including identity, TLS, WAF, load balancer and data store.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| One zone outage takes the service down | All replicas or the database primary in one zone | Multi-zone placement; zone-aware failover; test it |
| Backup exists but restore fails | Untested backup, missing keys or wrong permissions | Restore into isolation on a schedule; verify data integrity |
| Costs spike without traffic growth | Idle resources, cross-zone traffic, log retention or orphaned storage | Unit-cost review, tagging, lifecycle policies and cleanup |
| Public bucket or database exposed | Default or manual change bypassed guardrails | Organization policy, deny-by-default, continuous detection |
| Autoscaling cannot create capacity | Quota or subnet/IP exhaustion | Monitor quotas and IP space; pre-provision headroom |
| Administrator account compromised | Long-lived keys or excessive privilege | Short-lived identity, least privilege, break-glass review, rotation |
| Multi-region design has inconsistent data | Asynchronous replication and local writes | Define consistency, conflict handling and failover rules |
| Deployment works in staging, fails in production | Different identity, network or policy | Production-like accounts and policy tests |

## Verification

This page is documentation-only. No cloud account, workload or infrastructure change was made for this batch. To verify a design:

1. Resolve provider service limits, regional availability and SLA terms from the current official documentation.
2. Deploy into a production-like account with the same guardrails.
3. Test zone failure, dependency failure, backup restore and rollback.
4. Verify identity boundaries with negative tests, not only successful calls.
5. Review a representative month of cost at expected and peak utilization.
6. Confirm audit logs survive a compromised workload.
7. Record the evidence, environment and unverified provider properties.

## Sources

- NIST SP 800-145, cloud computing definition: <https://csrc.nist.gov/pubs/sp/800/145/final>
- AWS Well-Architected Framework: <https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html>
- Azure Architecture Framework: <https://learn.microsoft.com/en-us/azure/architecture/framework/>
- Google Cloud Architecture Framework: <https://cloud.google.com/architecture/framework>
- Kubernetes architecture: <https://kubernetes.io/docs/concepts/architecture/>
- FinOps Framework: <https://www.finops.org/framework/>

Provider frameworks describe their own services and recommended practices. They are not independent benchmarks or guarantees of a particular design.

## Related

- [Embedded and cloud](../../platforms/embedded-cloud/embedded-and-cloud.md): runtime shapes from constrained devices to cloud execution.
- [Deployment strategies](../production/deployment-strategies.md): rolling, blue/green, canary and rollback.
- [Reliability engineering](../operations/reliability-engineering.md): recovery objectives, failure injection and capacity.