---
title: "Evidence at scale: the eighteen dimensions, how each is credited, and the traps that inflate claims"
topic: "engineering/method/evidence-at-scale"
scope: "A precise definition of every Phase 10 evidence dimension, the step tag that credits it, the claim it supports, the claim it does not support, and the common substitutions that produce false confidence"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://www.postgresql.org/docs/17/warm-standby.html
  - https://www.rabbitmq.com/docs/quorum-queues
  - https://docs.github.com/en/actions
  - https://registry.khronos.org/vulkan/
  - https://wayland.freedesktop.org/docs/html/
  - https://slsa.dev/spec/v1.0/provenance
related:
  - references/engineering/operations/scale-index.md
  - references/engineering/databases/distributed-databases.md
  - references/engineering/networking/broker-clusters.md
  - references/engineering/networking/network-reliability.md
  - references/platforms/linux/gpu-presentation-and-readback.md
  - references/engineering/deployment/hosted-ci-provenance.md
  - references/engineering/method/evidence-model.md
---

# Evidence at scale

Scale claims fail in a predictable way: a true observation is stretched one
step beyond what it measured. Three containers are described as a cluster, a
proxy as a partition, a fixture as hardware, one green run as reproducibility.
The eighteen dimensions exist to make that stretch visible.

A dimension is credited only by a **passing step** that is explicitly tagged
with it. Documentation is credited by prose alone. Independent audit is credited
only by an audit record. Nothing else counts.

## The eighteen dimensions

| # | Dimension | Credited by tag | Proves | Does not prove |
| --- | --- | --- | --- | --- |
| 1 | documented | README sections | The design, commands and limits are written down | Anything ran |
| 2 | staticValidated | `static` | Files parse and satisfy declared checks | Behaviour |
| 3 | compiled | `compiled` | Source builds with the stated toolchain | It runs correctly |
| 4 | unitTested | `unit` | Pure logic and parsers behave on tested inputs | Integration |
| 5 | integrationTested | `integration` | Components interact in a declared topology | Production load |
| 6 | runtimeTested | `runtime` | A process executed and produced output | Correctness under failure |
| 7 | nativeLinuxExecuted | `native-linux` | The path ran on the host kernel | Other OSes |
| 8 | containerizedDistroTested | `containerized-distro` | A different userspace ran in a container | A VM or guest kernel |
| 9 | virtualMachineTested | `vm-tested` | A guest kernel and init booted | Physical hardware |
| 10 | multiNodeTested | `multi-node` | Separate processes/containers with own state | Multi-machine or rack isolation |
| 11 | realServiceTested | `real-service` | A real server, not a mock, served the protocol | High availability |
| 12 | replicationTested | `replication` | State was copied and observed on another node | Failover works |
| 13 | failoverTested | `failover` | A leader loss was survived and observed | Data loss is zero |
| 14 | hostedRunnerTested | `hosted` | A hosted runner executed the commit | Reproducibility or signing |
| 15 | hardwareTested | `hardware-gpu` | A real GPU was enumerated and used | Rendering or presentation |
| 16 | renderingTested | `rendering` | Pixels were produced by the API | They were read back correctly |
| 17 | presentationTested | `frame-presented` | A compositor consumed and presented a frame | Physical scanout |
| 18 | independentlyAudited | audit record | A separate reviewer checked the evidence | The claim is true in all environments |

The list is deliberately ordered from weakest to strongest, but strength is not
transitive. A `virtualMachineTested` lab can fail `runtimeTested`; a
`hardwareTested` lab can fail `presentationTested`.

## Crediting rules

### Rule 1: a step must pass

A dimension is credited from a recorded step with `exit = 0` and no timeout. A
step that printed the right words and exited nonzero credits nothing.

### Rule 2: the tag must be on the step

A tag in prose, a README heading or a lab title does not count. The mapping is
explicit:

```text
static              → staticValidated
compiled            → compiled
unit                → unitTested
integration         → integrationTested
runtime             → runtimeTested
native-linux        → nativeLinuxExecuted
containerized-distro→ containerizedDistroTested
vm-tested           → virtualMachineTested
multi-node          → multiNodeTested
real-service        → realServiceTested
replication         → replicationTested
failover            → failoverTested
hosted              → hostedRunnerTested
hardware-gpu        → hardwareTested
rendering           → renderingTested
frame-presented     → presentationTested
```

Supporting tags (`pki`, `provenance`, `software-gpu`, `front-buffer`, `ocsp`,
`amd-gpu`, `intel-gpu`, `native-windows`, `native-macos`) refine a claim but do
not create a new dimension. A lab that wants to claim AMD hardware must use
`amd-gpu` and the matrix must count it; a fixture is not that tag.

### Rule 3: documentation is not execution

`documented` is satisfied by a README with the required sections. Every other
dimension requires a passing step. A well-written page with no lab is
`documented` and nothing else.

### Rule 4: audit is separate

`independentlyAudited` is credited only when an audit record lists the lab and
marks the audit complete. Self-review is not an audit. The audit can confirm or
reject a dimension, but it cannot manufacture a passing step.

### Rule 5: the matrix is derived, not authored

The capability matrix is generated from `lab.json` tags and `results.json`
steps. If the matrix says a dimension is credited, there is a passing tagged
step behind it. Editing the matrix by hand breaks the derivation and is a
checker failure.

## Worked examples

### "The database survives a primary failure"

Minimum set:

```text
documented          README describes the topology and limits
multiNodeTested     three separate postmasters with own data directories
realServiceTested   real PostgreSQL, real SQL, real WAL
replicationTested   standby replay observed via pg_stat_replication
failoverTested      primary killed, standby promoted, writes resumed
runtimeTested       the harness executed and produced evidence
nativeLinuxExecuted the containers ran on this host kernel
```

Optional but necessary for a stronger claim: `unitTested` for the harness,
`integrationTested` for the router, `independentlyAudited` for review.

Not sufficient: a single PostgreSQL process with a logical replica script; a
`pg_basebackup` that was never promoted; a mock that returns "promoted".

### "The broker is highly available"

Minimum set:

```text
multiNodeTested     three separate brokers, own storage
realServiceTested   real Kafka/RabbitMQ/NATS/Redis protocols
replicationTested   replicas/ISR/quorum observed
failoverTested      leader killed, client continued, loss measured
```

Not sufficient: a single broker with replication configured; three brokers that
never lost a leader; a `docker restart` that waited for a clean shutdown.

### "The GPU presented a frame"

Minimum set:

```text
hardwareTested      real GPU enumerated by vendor/device ID
renderingTested     API rendered pixels into an image
presentationTested  compositor consumed the commit and called frame_done
```

Optional: readback digest (part of rendering validation), benchmark
(`runtimeTested` plus a performance record).

Not sufficient: `vulkaninfo`; an offscreen render; a screenshot of a window; a
software ICD; a compositor that was started but never received a commit.

### "The artifact came from a hosted runner"

Minimum set:

```text
hostedRunnerTested  run id, job id, runner image, archived log, artifact digest
```

Optional: `unitTested` for the payload, `static` for the workflow, `compiled`
if the artifact is a binary.

Not sufficient: a local `act` run; a workflow that was never dispatched; a
screenshot of a green check; an artifact uploaded by a local script.

## Failure modes

These are failures of the evidence process itself, not of the system under
test. They are the ones that produce a green matrix with a false claim.

| Symptom | Mechanism | Detection | Mitigation |
| --- | --- | --- | --- |
| Matrix credits a dimension with no passing step | Matrix hand-edited or generated before a rerun | Regenerate and diff | Derive the matrix; never edit it |
| Tag exists but the step failed | Evidence collected from an earlier run | Compare `exit` and timestamps | Re-run the lab; fail closed |
| Lab definition changed after the run | Assertions loosened to match a failure | `git diff` or recorded hash | Re-run after every definition change |
| README claims a result the lab does not print | Prose drift | Search README evidence block for the line | Generate evidence blocks from logs |
| Dimension count used as a score | Eighteen weak credits read as strength | Inspect the actual steps | Read dimensions per claim, not summed |
| Audit listed but incomplete | Self-review recorded as audit | Audit status field | Only complete audits credit the dimension |
| Stale results survive a cleanup | `results.json` not regenerated | Compare `generatedAt` and lab mtimes | Re-run the canonical runner |
| Partial lab described as verified | Limitations ignored | Read `partial` and `status` | Say partial when any declared scope is unexecuted |

## Traps

| Trap | What it looks like | Why it is wrong | Correct evidence |
| --- | --- | --- | --- |
| Container as VM | `debian:13-slim` with systemd installed | Shares the host kernel; no guest init or reboot | `vm-tested` with a booted kernel |
| Single node as HA | One broker with `replication.factor=3` in config | No second process ever held the data | Three nodes, leader killed |
| Proxy as partition | toxiproxy timeout toxic | The process is still reachable on the network | Bridge unlink or real link failure |
| Fixture as hardware | AMD/Intel JSON device records | No AMD/Intel GPU executed | `amd-gpu`/`intel-gpu` tag with real hardware |
| Local runner as hosted | `act` green run | Different image, permissions and artifact service | `hosted` tag with run URL |
| Screenshot as presentation | PNG of a window | May be stale or offscreen | Frame callback count from the compositor |
| Compile as runtime | `make` succeeds | The binary was never executed | `runtime` step with output |
| Unit as integration | Mocked client passes | No real protocol or network | `integration` with a real service |
| One run as reproducible | Single digest | No second build or image | Two builds, same digest, stated scope |
| Backup as restore | `pg_dump` file exists | Never restored or verified | Restore into a disposable target |
| Replication as backup | Standby is streaming | A bad `DELETE` replicates too | PITR plus off-host retention |
| Metric as SLO | Dashboard shows 99.9% | No window, no good/valid definition | SLI ratio and error budget |
| Green health as ready | `/healthz` returns 200 | Dependency may be down | Readiness plus dependency check |
| Cleanup omitted | Containers left running | Next run starts dirty; host resources leak | `cleanup=ok`, zero resources |

## Workflow

Use this sequence on any scale claim, from the matrix down to the recorded
step. It takes about ten minutes per lab and it is the difference between a
review and a vibe check.

For each lab row:

1. Check `status`: `verified` means every declared step passed; `partial` means
   a declared scope was not executed; `failed`/`blocked` credit nothing.
2. Read the dimensions left to right. A gap is information, not a defect to
   hide.
3. Cross-check the lab's `limitations`. A dimension can be credited while a
   stronger claim remains false.
4. Check the audit column. `independentlyAudited` is the only dimension that
   depends on a reviewer rather than a step.
5. Never sum dimensions into a score. Eighteen weak dimensions do not equal one
   strong one.

## Validation

To audit a claim yourself:

```bash
# 1. which steps passed and what they were tagged with
node -e "const r=require('./labs/results.json');
for (const l of r.labs) console.log(l.id, l.status,
  l.steps.filter(s=>s.exit===0).map(s=>s.name).join(' | '));"

# 2. what the lab declares
node -e "const j=require('./labs/postgres-cluster-failover/lab.json');
console.log(j.steps.map(s=>[s.name, s.evidence]));"

# 3. what the matrix derived
node -e "const m=require('./reports/phase-10-capability-matrix.json');
console.log(m.labs.find(l=>l.id==='postgres-cluster-failover').evidence);"
```

If the three disagree, the generated matrix is stale or the lab definition
changed after the run. Regenerate; do not hand-edit.

The rule is uncomfortable by design. It means many honest labs are `partial`,
and many useful pages credit only `documented`. That is the correct outcome: a
claim should be as strong as its weakest executed step, not as strong as its
author's confidence.

## Sources and related pages

- PostgreSQL replication:
  <https://www.postgresql.org/docs/17/warm-standby.html>.
- RabbitMQ quorum queues: <https://www.rabbitmq.com/docs/quorum-queues>.
- GitHub Actions: <https://docs.github.com/en/actions>.
- Vulkan: <https://registry.khronos.org/vulkan/>.
- Wayland: <https://wayland.freedesktop.org/docs/html/>.
- SLSA provenance: <https://slsa.dev/spec/v1.0/provenance>.
- Phase 9 evidence model:
  [../linux-infrastructure/evidence-model.md](evidence-model.md).
- Database evidence: [distributed-databases.md](../databases/distributed-databases.md).
- Broker evidence: [broker-clusters.md](../networking/broker-clusters.md).
- GPU evidence:
  [gpu-presentation-and-readback.md](../../platforms/linux/gpu-presentation-and-readback.md).
- Hosted evidence: [hosted-ci-provenance.md](../deployment/hosted-ci-provenance.md).
- Scale map: [index.md](../operations/scale-index.md).
