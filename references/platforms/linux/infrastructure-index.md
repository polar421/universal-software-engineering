---
title: "Linux infrastructure engineering: booted systems, multi-runtime containers, brokers, PKI and provenance"
topic: "platforms/linux/infrastructure-index"
scope: "Route Phase 9 infrastructure work across booted VMs, GPU vendor portability, Docker/Podman parity, real brokers, executed CI provenance, local PKI, secure updates, the evidence model and technical-debt dispositions"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.qemu.org/docs/master/
  - https://cloud-init.io/
  - https://docs.kernel.org/gpu/
  - https://docs.docker.com/
  - https://docs.podman.io/
  - https://www.rabbitmq.com/docs
  - https://kafka.apache.org/documentation/
  - https://docs.nats.io/
  - https://docs.openssl.org/
related:
  - references/platforms/linux/production-index.md
  - references/platforms/linux/linux-first-index.md
  - references/engineering/testing/booted-vm-testing.md
  - references/platforms/linux/gpu-portability.md
  - references/engineering/deployment/container-runtime-parity.md
  - references/engineering/networking/messaging-brokers.md
  - references/engineering/deployment/ci-provenance.md
  - references/engineering/security/pki-tls-lifecycle.md
  - references/engineering/deployment/secure-updates.md
  - references/engineering/method/evidence-model.md
  - references/engineering/project-management/infrastructure-technical-debt.md
---

# Linux infrastructure engineering

Phase 8 proved that this corpus can build, package, deploy, profile and recover a
Linux application on one host. Phase 9 attacks the places where that evidence
stopped: the package lifecycle never ran on a booted distribution, the GPU was
one vendor, the container story was Docker-only, RabbitMQ and Kafka were plans
rather than processes, CI was a local script, PKI was a self-signed certificate,
and the accepted technical debts had no regression gate.

This index is the map. It is deliberately not a claim that every infrastructure
surface is now production-ready. Each child page names the boundary between what
was executed and what remains a documented procedure.

## Start here

| Task | Primary page | Executed evidence |
| --- | --- | --- |
| Test packages on a real booted distro kernel and systemd | [booted-vm-testing.md](../../engineering/testing/booted-vm-testing.md) | `labs/booted-vm-matrix` |
| Diagnose NVIDIA/AMD/Intel, Mesa, EGL, Vulkan and GBM portability | [gpu-portability.md](gpu-portability.md) | `labs/gpu-vendor-matrix` |
| Compare Docker and Podman instead of assuming OCI parity | [container-runtime-parity.md](../../engineering/deployment/container-runtime-parity.md) | `labs/container-runtime-parity` |
| Run RabbitMQ, Kafka, Redis Streams and NATS JetStream | [messaging-brokers.md](../../engineering/networking/messaging-brokers.md) | `labs/messaging-brokers` |
| Execute CI and bind artifacts to signed provenance | [ci-provenance.md](../../engineering/deployment/ci-provenance.md) | `labs/ci-release-provenance` |
| Build a local CA, mTLS, revocation and rotation | [pki-tls-lifecycle.md](../../engineering/security/pki-tls-lifecycle.md) | `labs/pki-tls-lifecycle` |
| Design a signed, rollback-resistant update path | [secure-updates.md](../../engineering/deployment/secure-updates.md) | local PKI + provenance labs |
| Decide which evidence dimension a claim needs | [evidence-model.md](../../engineering/method/evidence-model.md) | generated matrix |
| See which Phase 8 debts are resolved and which remain | [technical-debt.md](../../engineering/project-management/infrastructure-technical-debt.md) | `labs/packaging-debt-regression` |

If the question is about packaging, desktop integration, deployment, database
recovery, profiling or local CI, the Phase 8 map is still the right entry point:
`references/platforms/linux/production-index.md`.

## Workflow

Use this map in four steps:

1. **Name the claim.** "The package installs", "the broker delivers", "the GPU
   renders" and "the frame is visible" are different claims with different
   evidence.
2. **Pick the isolation tier.** Host process, container userspace or booted VM.
   If the claim depends on the guest kernel, init, systemd or a reboot, only the
   VM tier answers it.
3. **Read the child page and run its lab.** The page explains the mechanism and
   the failure modes; the lab records the exact commands and observed output.
4. **Read the limitations before repeating the claim.** A lab result is valid
   for its host, versions and scope. The limitations say what would invalidate
   it.

When two pages apply, start with the narrower one. A packaging question that
only needs metadata does not need the GPU page; a GPU claim that needs a visible
frame does not stop at the render page.

## The infrastructure ladder

Phase 9 adds four rungs that Phase 8 could not reach.

```text
documented procedure
        │
        ▼
static validation ──► compiled ──► unit tested
                                        │
                                        ▼
                            integration tested on one host
                                        │
              ┌─────────────────────────┼─────────────────────────┐
              ▼                         ▼                         ▼
     native Linux process      container userspace          booted VM
     (host kernel)             (host kernel, other          (own kernel,
                                distro userspace)             own init/systemd)
              │                         │                         │
              └─────────────────────────┼─────────────────────────┘
                                        ▼
                              real service / hardware
                                        │
                                        ▼
                           rendering ──► presentation
                                        │
                                        ▼
                              independently audited
```

The rungs are not a ladder in the sense that a higher rung proves a lower one.
A booted VM can still fail to start the application; a container can pass while
the host fails; a real broker can be a single node with no fault tolerance. Each
page states its own exclusions.

### The three isolation tiers

| Tier | Kernel | Init | Package database | Typical evidence |
| --- | --- | --- | --- | --- |
| Native host | Host | Host systemd | Host | `native-linux` |
| Container userspace | Host | Usually none (or a fake init) | Container image | `containerized-distro` |
| Booted VM | Guest kernel | Guest systemd | Guest disk | `virtualMachineTested` |

A container package install is real package-manager work, but it is not an
installed system. A booted VM is the first tier where kernel modules, systemd
unit ordering, SELinux/AppArmor policy, `/proc` content and a reboot are the
guest's own. The booted-VM lab exists to make that distinction measurable rather
than rhetorical.

## What Phase 9 adds

The seven Phase 9 labs are not seven variations of the same smoke test. Each
records its own observed output and limitations; this page does not promote a
lab result beyond what its README records.

- **Booted VM matrix** downloads pinned cloud images, boots them under KVM,
  installs the same versioned package through `apt`, `dnf` or `pacman`, and
  checks the service after a real reboot.
- **GPU vendor matrix** inventories DRM/PCI/sysfs, initializes EGL surfaceless,
  renders the same shader through NVIDIA and Mesa llvmpipe, and classifies AMD
  and Intel only against fixtures.
- **Container parity** builds, transfers, limits, signs and composes the same
  workload under rootful Docker and rootless Podman, and records the differences.
- **Messaging brokers** runs RabbitMQ, Kafka KRaft, Redis Streams and NATS
  JetStream with duplicates, groups, lag, retries, dead letters, restarts,
  ordering and backpressure observed per broker.
- **CI provenance** executes a GitHub Actions workflow with `act`, proves
  deterministic artifacts and cache hits, gates on failing tests, and signs an
  in-toto/SLSA-shaped provenance statement.
- **PKI/TLS lifecycle** issues a root → intermediate → leaf hierarchy, proves
  seven trust failures, enforces a CRL, rotates with overlap, and signs a
  release.
- **Packaging debt regression** refactors the duplicated lifecycle runner,
  pins the AppImage runtime, and compares the result to frozen Phase 8 output.

Each lab has a README with exact commands and observed lines. This reference
layer explains the engineering, not the lab bookkeeping.

## Choosing an evidence class before claiming success

Ask four questions in order:

1. **Did a process run, or did a file parse?** A valid YAML or a green linter is
   static evidence. It is not a pipeline run.
2. **Whose kernel and init ran?** The host, a container userspace, or a guest?
   The answer changes the claim from native to containerized to VM-tested.
3. **Was a service actually queried?** A container that starts is not a broker
   that delivers. A database that accepts a connection is not a restore.
4. **Did the user-visible surface receive the result?** An offscreen FBO is not
   a presented frame. A signed digest is not a deployed update.

The fifteen-dimension model in [evidence-model.md](../../engineering/method/evidence-model.md) turns
those questions into fields a generator can check. The Phase 8 thirteen
dimensions are preserved; Phase 9 adds `virtualMachineTested`,
`hardwareTested`, `presentationTested` and `hostedRunnerTested` as separate
claims.

## Failure modes

| Symptom | Misleading conclusion | Better next step |
| --- | --- | --- |
| Container install passes, VM install fails | "the package is fine" | compare kernel, systemd ordering, SELinux/AppArmor and filesystem |
| VM install passes, service fails after reboot | "the package is fine" | inspect unit enablement, `WantedBy`, state directory and boot ordering |
| Docker build is reproducible, Podman is not | "the Dockerfile is deterministic" | compare builder timestamps, media types and config digests |
| Broker publish succeeds, consumer loses messages | "delivery is guaranteed" | inspect ack mode, persistence, redelivery and consumer offsets |
| CI workflow lints, release is never produced | "CI is green" | execute the workflow and assert the artifact digest |
| TLS handshake succeeds with a test CA | "TLS is secure" | test wrong CA, expiry, hostname, revocation and key custody |
| Signed artifact verifies | "updates are safe" | test rollback, freeze, key rotation and metadata expiry |
| GPU FBO digest matches | "the GPU works" | separate device init, render, swapchain and compositor capture |

## Reproducibility rules that apply to every page

- **Pin inputs.** Image digests, package versions, tool versions and client
  libraries are exact. A moving `latest` is a reproducibility defect unless the
  page says why it is unavoidable.
- **Verify downloads.** Cloud images and CI tools are checked by SHA-256 before
  use. A checksum mismatch is a failure, not a warning.
- **Record the host.** Kernel, driver, runtime, cgroup version and architecture
  belong in the evidence, because most infrastructure results are host-specific.
- **Clean up by label.** Containers, volumes, networks and VMs are removed in a
  `finally` block or a scoped cleanup command. A test that leaves a broker
  volume behind can change the next run.
- **Keep private material out of evidence.** Keys live under ignored build
  directories with `0600`; reports use fingerprints and digests only.
- **Freeze historical phases.** Phase 4–8 records are compared against
  `evaluations/phase-8/frozen-suite.json`; a later phase cannot silently rewrite
  them.

## Validation sequence

For a Phase 9 change:

```bash
node scripts/run-labs.mjs --filter=<lab> --merge
node scripts/build-phase9.mjs
node scripts/freeze-phase8.mjs --check
node scripts/check-phase9.mjs
node scripts/check-phase8.mjs
node scripts/check-phase7.mjs
node scripts/validate.mjs
python3 scripts/validate_frontmatter.py
node scripts/check-inventory.mjs
```

The lab runner records exact step output; the Phase 9 generator derives every
dimension from a passing tagged step. A green build does not satisfy a runtime
task, and a documented page does not satisfy an executed task.

## What this layer does not claim

- **No hosted CI execution.** `act` is a local GitHub-Actions-compatible runner.
  GitLab CI and Jenkinsfiles are static-only. `hostedRunnerTested` is zero.
- **No AMD or Intel GPU execution.** Only an NVIDIA RTX 3060 and Mesa llvmpipe
  ran. AMD/Intel classification is fixture-tested.
- **No software Vulkan.** The lavapipe ICD is absent; Vulkan enumeration is the
  NVIDIA device only.
- **No booted CachyOS VM.** Cloud images exist for Debian, Ubuntu, Fedora and
  Arch; CachyOS is the native host. A CachyOS ISO install was not automated.
- **No multi-node brokers or databases.** Every broker is one container on one
  host; no quorum queue, Kafka replication, Redis Sentinel/Cluster or NATS
  cluster was tested.
- **No production PKI or HSM.** Revocation is CRL-only; there is no OCSP,
  certificate transparency, ACME or organizational key custody.
- **No production updater.** The signed-manifest flow is a local verification
  gate, not TUF, an OS package manager policy or an A/B partition updater.
- **No Kubernetes, multi-host scheduling or cloud load balancer.** Container
  orchestration beyond Compose was not exercised.

## Sources and related pages

- QEMU, cloud-init, Docker, Podman, RabbitMQ, Kafka, NATS, OpenSSL and the
  kernel DRM documentation for the mechanisms in the child pages.
- Phase 8 map and non-claims: `references/platforms/linux/production-index.md`.
- Linux-first fundamentals: `references/platforms/linux/linux-first-index.md`.
- Booted-VM harness: [booted-vm-testing.md](../../engineering/testing/booted-vm-testing.md).
- GPU portability: [gpu-portability.md](gpu-portability.md).
- Runtime parity: [container-runtime-parity.md](../../engineering/deployment/container-runtime-parity.md).
- Brokers: [messaging-brokers.md](../../engineering/networking/messaging-brokers.md).
- CI provenance: [ci-provenance.md](../../engineering/deployment/ci-provenance.md).
- PKI: [pki-tls-lifecycle.md](../../engineering/security/pki-tls-lifecycle.md).
- Updates: [secure-updates.md](../../engineering/deployment/secure-updates.md).
- Evidence model: [evidence-model.md](../../engineering/method/evidence-model.md).
- Debt: [technical-debt.md](../../engineering/project-management/infrastructure-technical-debt.md).
- Frozen Phase 8 evidence: `evaluations/phase-8/frozen-suite.json`.
- Lab catalogue: `labs/README.md`.
