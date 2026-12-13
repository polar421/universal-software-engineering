---
title: "The evidence model: fifteen dimensions, tagged steps and frozen historical claims"
topic: "engineering/method/evidence-model"
scope: "How Phase 9 separates documented, static, compiled, unit, integration, runtime, native, container, VM, real-service, hardware, rendering, presentation, hosted-runner and audited evidence, and how a passing tagged step—not prose—credits a dimension"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.qemu.org/docs/master/
  - https://docs.docker.com/
  - https://docs.podman.io/
  - https://docs.kernel.org/gpu/
  - https://slsa.dev/
related:
  - references/platforms/linux/production-index.md
  - references/platforms/linux/infrastructure-index.md
  - references/engineering/testing/booted-vm-testing.md
  - references/engineering/deployment/container-runtime-parity.md
  - references/engineering/deployment/ci-provenance.md
  - references/engineering/project-management/infrastructure-technical-debt.md
  - evaluations/phase-8/frozen-suite.json
---

# The evidence model

## Contents

- [Workflow](#workflow)
- [Failure modes](#failure-modes)
- [Validation](#validation)
- [Sources and related pages](#sources-and-related-pages)

Most engineering claims fail at the boundary between "I configured it" and "it
ran". A Dockerfile is not a running container. A valid workflow is not a
pipeline. A container install is not a booted distribution. An offscreen render
is not a presented frame. A signature is not a deployment.

Phase 4–8 introduced a thirteen-dimension model for exactly this reason. Phase 9
extends it to fifteen and makes the derivation stricter: a dimension is credited
only when a named step passes and carries the matching evidence tag. Prose,
README headings and a successful build cannot credit a runtime dimension.

## Workflow

### 1. Read the claim at the level it was made

| Claim | Minimum dimension | Not sufficient |
| --- | --- | --- |
| "The API is documented" | documented | a code comment |
| "The config is valid" | static validated | a file that exists |
| "It compiles" | compiled | an editor with no errors |
| "The function is correct" | unit tested | a manual click |
| "The components work together" | integration tested | two separate unit tests |
| "The process starts" | runtime tested | a successful compile |
| "It works on Linux" | native Linux | a container on Linux |
| "The distro package works" | containerized distro | a tarball extracted |
| "The installed system works" | VM tested | a container userspace |
| "The broker delivers" | real service | a client library import |
| "The GPU works" | hardware tested | `lspci` output |
| "The render is correct" | rendering tested | an API initialization |
| "The user saw it" | presentation tested | an offscreen framebuffer |
| "Hosted CI ran it" | hosted runner | a YAML lint |
| "Someone independent checked it" | audited | the author's own review |

The right-hand column is where most overclaims live. The model exists to make
the left column cost something.

### 2. The fifteen dimensions

| Dimension | Credited by | What it proves | What it does not |
| --- | --- | --- | --- |
| `documented` | all 16 README sections plus page terms | a procedure is described | anything ran |
| `staticValidated` | a passing syntax/contract/manifest check | structure is valid | behavior |
| `compiled` | a passing build that produced the artifact | the toolchain accepted it | it starts |
| `unitTested` | a passing isolated test step | a unit behaves as asserted | integration |
| `integrationTested` | components or a local service together | they interacted | scale or production |
| `runtimeTested` | a process produced observed output | it ran | correctness beyond the assertion |
| `nativeLinuxExecuted` | a process ran on the host kernel | host Linux execution | another distro |
| `containerizedDistroTested` | another distro's package manager/binary ran | userspace compatibility | guest kernel/init |
| `virtualMachineTested` | a guest with its own kernel/init ran | installed-system behavior | bare metal/fleet |
| `realServiceTested` | a database/broker/proxy process was queried | service semantics | HA or scale |
| `hardwareTested` | a real device/API was initialized and used | that device path | other vendors |
| `renderingTested` | verified pixels/data in a target | render correctness | presentation |
| `presentationTested` | a visible surface/compositor capture | the frame reached a surface | front-buffer/vsync |
| `hostedRunnerTested` | a hosted CI service scheduled the job | provider execution | self-hosted parity |
| `independentlyAudited` | a completed audit names the lab | external review | execution |

Phase 8 called the presentation dimension `framePresented`; Phase 9's matrix
labels it `presentationTested` and treats it as the same claim. The Phase 8
record is preserved under its original name in the frozen snapshot.

### 3. Tag steps, derive dimensions, never hand-write the matrix

Each `lab.json` step declares evidence tags:

```json
{
  "name": "install and reboot",
  "run": "python3 scripts/vm.py --distro=debian",
  "expect": {"contains": ["vm_ok=debian", "reboot=ok"]},
  "evidence": ["integration", "runtime", "vm-tested"]
}
```

The generator reads the recorded result and credits a tag only if the step
exists, exited 0 and did not time out. A failed step credits nothing. The
checker recomputes the matrix from the same rule, so a hand-edited matrix row
fails.

Tag mapping:

```text
static → staticValidated          compiled → compiled
unit → unitTested                 integration → integrationTested
runtime → runtimeTested           native-linux → nativeLinuxExecuted
containerized-distro → containerizedDistroTested
vm-tested → virtualMachineTested  real-service → realServiceTested
hardware-gpu → hardwareTested     software-gpu → (supporting tag only)
rendering → renderingTested       frame-presented → presentationTested
hosted → hostedRunnerTested       provenance/pki/real-runner/packaged → supporting
```

`software-gpu` is deliberately not a dimension. Rendering through llvmpipe is
real rendering, but it is not hardware execution; mixing the two would let a
software fallback satisfy a hardware claim. The same logic keeps `provenance`
and `pki` as supporting tags rather than letting a signature imply a deployed
update.

### 4. Keep the tiers separate

```text
host process ──► nativeLinuxExecuted
container userspace ──► containerizedDistroTested
guest VM ──► virtualMachineTested
```

A container package install is real work. It is credited as
`containerizedDistroTested`, never as `nativeLinuxExecuted` or
`virtualMachineTested`. A VM package install is credited as
`virtualMachineTested`; it also ran a process, so it may carry `runtime` and
`integration`, but the VM dimension is the one that answers the kernel/init
question.

The booted-VM lab asserts `systemd-detect-virt=kvm` and PID 1 `systemd` before
crediting the VM dimension. If the guest reports `docker` or `none`, the run is
mislabeled and should fail.

### 5. Don't let a configuration file become execution

This is the most common anti-pattern in infrastructure work:

| Artifact | Wrong claim | Correct claim |
| --- | --- | --- |
| GitHub Actions YAML | "CI runs" | static validated; `act` execution is a real (local) runner |
| GitLab CI YAML | "GitLab pipeline passes" | static only |
| Jenkinsfile | "Jenkins builds" | static only |
| docker-compose.yml | "deployment works" | static until `up` and health checks run |
| Kubernetes manifests | "the service is deployed" | static until applied to a cluster |
| Prometheus rules | "alerting works" | static until evaluated |
| Nginx config | "TLS is configured" | static until a handshake succeeds |
| systemd unit | "the service starts" | static until `systemctl start` and a health check |
| TUF metadata | "updates are secure" | static until verification and rollback tests |

The corpus labels static-only artifacts explicitly, including `hosted_runner=no`
and `executed=no` lines in the CI lab.

### 6. Separate initialization, rendering and presentation

GPU claims are the clearest example:

```text
DRM/PCI enumeration        → inventory (not a dimension of its own)
EGL/Vulkan context created  → hardwareTested (with hardware-gpu tag)
FBO pixels verified         → renderingTested
visible surface captured    → presentationTested
```

An EGL context proves the driver loaded. A digest proves the render target
contained expected pixels. A compositor screenshot proves the frame reached a
visible surface. None implies the next. Phase 8 captured one X11/XWayland
screenshot; Phase 9's vendor lab deliberately reports `presentation=none`.

### 7. Measure real services, not client libraries

A broker scenario that imports `pika` and asserts a publish return has not
proven delivery. The messaging lab consumes messages, counts distinct IDs,
reads broker lag, closes a consumer to force redelivery, restarts the broker and
measures recovery. Those are `realServiceTested` + `integration` + `runtime`.
A single-node broker is still not `hosted` or highly available; the limitations
say so.

The same rule applies to databases: a successful `SELECT 1` is not a restore.
The Phase 8 PostgreSQL lab restores a base backup, replays WAL and proves a row
after the target is absent; that is a real-service recovery test.

### 8. Credit audits only when the record is complete

`independentlyAudited` is derived from `evaluations/phase-N/audits.json`: an
audit counts only when its status is `complete` and it names the lab. A planned
audit, a self-review or an audit of a different phase does not count.

The audit itself cannot promote an unexecuted surface. A review can find that a
claim is unsupported; it cannot make a container into a VM or a local runner
into a hosted one.

### 9. Freeze historical evidence

Adding Phase 9 labs changes `labs/results.json` totals. That must not rewrite
Phase 8's record, so the corpus stores
`evaluations/phase-8/frozen-suite.json`:

- the historical 47-lab / 179-step summary,
- all seven Phase 8 lab records,
- full step output plus a SHA-256 of each output,
- status, partial flag, limitations and cleanup exit,
- a digest over the canonical snapshot.

`node scripts/freeze-phase8.mjs --check` recomputes the live Phase 8 records and
fails if a status, step exit, output hash, limitation or cleanup exit changed.
Later phases may add labs; they may not silently edit the frozen outputs. A
deliberate snapshot update requires `--force` and a review, and the old
snapshot remains in version control history.

This is what makes "preserve Phase 4–8 results" executable rather than a
promise. The same pattern should be used for Phase 9 when Phase 10 starts.

### 10. Score tasks against named steps and output

An executed evaluation task declares:

```json
{
  "id": "p9-vm-debian",
  "evidenceClass": "executed",
  "lab": "booted-vm-matrix",
  "requiredSteps": ["Debian VM package lifecycle and reboot"],
  "requiredOutput": ["vm_ok=debian", "phase2=ok"],
  "requiredEvidence": ["virtualMachineTested", "runtimeTested"]
}
```

The scorer marks the task `verified` only if the lab status matches, every named
step passed and every required output substring is present. A partial lab yields
a partial task; a gap is a failure, not a low score. Documented tasks check the
named page for required terms and cannot be satisfied by a lab run.

### 11. Report the boundary with the claim

Every lab README ends with `Known limitations`, and every page in this layer has
a "what this does not prove" section. A limitation is not a disclaimer bolted on
at the end; it is the part that tells the next engineer which test to run when
their environment differs.

Examples of honest boundary statements:

- "A container userspace accepted the package; the guest kernel and systemd were
  not exercised."
- "The workflow ran under act in Docker; no hosted runner, cache or release was
  used."
- "The classifier recognizes AMD and Intel IDs from fixtures; no AMD or Intel
  device was initialized or rendered."
- "The CRL rejected the leaf when loaded; without a CRL the same leaf is
  accepted."
- "The build produced the same digest twice; this does not generalize to
  compiler or package-manager builds."

### 12. Recompute, don't trust

The final gate is mechanical:

```bash
node scripts/run-labs.mjs --filter=<lab> --merge
node scripts/build-phase9.mjs
node scripts/freeze-phase8.mjs --check
node scripts/check-phase9.mjs
```

The checker recomputes every dimension, every task score, every figure and every
frozen hash. If a report says 179 steps and the frozen snapshot says otherwise,
the gate fails. If a matrix says a lab is VM-tested but no `vm-tested` step
passed, the gate fails. Stale prose is treated as a defect.

## Failure modes

| Anti-pattern | Why it misleads | Correction |
| --- | --- | --- |
| Config counted as execution | syntax is not behavior | execute the unit/action or label static |
| Container counted as VM | shared kernel, no guest init | assert `systemd-detect-virt=kvm` and PID 1 |
| Compile counted as runtime | linking is not starting | run the binary and assert output |
| Unit test counted as integration | mocks are not services | start the service and query it |
| Offscreen counted as presentation | no surface reached | capture a compositor/window or say none |
| One vendor counted as multi-vendor | fixture parsing is not hardware | name the vendor and mark others unexecuted |
| Hosted claimed from YAML | no scheduler ran it | record a run URL or keep `hosted=0` |
| Audit claimed from a plan | no independent review | require a completed audit record |
| Frozen evidence silently rewritten | history becomes unfalsifiable | hash and check the snapshot |
| Matrix hand-edited | numbers drift from runs | derive from tagged passing steps |

## Validation

A Phase 9 evidence run is valid when:

1. every lab has `lab.json`, a README with all 16 sections and a cleanup command;
2. every step has evidence tags from the controlled vocabulary;
3. every recorded step exited 0 (or the lab is honestly failed/blocked);
4. the matrix is generated from those records, not typed;
5. every executed task names a step and output substring that exist;
6. every figure in the reports is captured from recorded output;
7. the frozen Phase 8 snapshot still verifies;
8. the fifteen dimensions and the preserved counts are present;
9. the audits are complete and name all labs;
10. no dimension is credited without a passing tagged step.

### What the model cannot do

- It cannot make a weak test strong. A passing assertion on the wrong output is
  still wrong; the review and the negative cases are what keep tags meaningful.
- It cannot prove production fitness. `virtualMachineTested` means one guest,
  not a fleet; `realServiceTested` means one service, not HA.
- It cannot replace judgment about scope. A lab can be fully executed and still
  answer a narrower question than the user asked.
- It cannot make an audit independent. The audit process and the reviewer's
  incentives are outside the schema.

## Sources and related pages

- QEMU/KVM, Docker/Podman, kernel DRM, SLSA and the service documentation cited
  by the individual labs.
- Phase 8 map: `references/platforms/linux/production-index.md`.
- Infrastructure map: [index.md](../../platforms/linux/infrastructure-index.md).
- Booted VM tier: [booted-vm-testing.md](../testing/booted-vm-testing.md).
- Runtime parity: [container-runtime-parity.md](../deployment/container-runtime-parity.md).
- CI provenance: [ci-provenance.md](../deployment/ci-provenance.md).
- Frozen Phase 8 evidence: `evaluations/phase-8/frozen-suite.json`.
- Debt dispositions: [technical-debt.md](../project-management/infrastructure-technical-debt.md).
