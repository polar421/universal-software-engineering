---
title: "Technical debt: Phase 8 packaging duplication, AppImage pinning and the remaining infrastructure gaps"
topic: "engineering/project-management/infrastructure-technical-debt"
scope: "Which accepted Phase 8 debts Phase 9 resolved with executable evidence, which are only partially closed, and which remain open, with the regression mechanism that keeps the resolution honest"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.debian.org/doc/debian-policy/
  - https://rpm-packaging-guide.github.io/
  - https://wiki.archlinux.org/title/PKGBUILD
  - https://docs.appimage.org/
  - https://github.com/AppImage/type2-runtime
related:
  - references/platforms/linux/production-packaging-lifecycle.md
  - references/platforms/linux/production-distro-compatibility.md
  - references/engineering/method/evidence-model.md
  - references/engineering/testing/booted-vm-testing.md
  - references/engineering/deployment/container-runtime-parity.md
  - evaluations/phase-8/frozen-suite.json
  - reports/phase-8-final-report.md
---

# Technical debt

## Contents

- [Workflow](#workflow)
- [Failure modes](#failure-modes)
- [Validation](#validation)
- [Sources and related pages](#sources-and-related-pages)

Phase 8 closed with a short list of accepted debts. Accepting a debt is only
honest if it has an owner, a reason and a test that will fail when the debt is
"fixed" incorrectly. Phase 9 resolves two of them with executable evidence,
partially closes several others, and leaves the genuinely large ones open.

This page is the disposition record. It is not a claim that the whole
infrastructure layer is debt-free.

## Workflow

### 1. Start from the frozen baseline

Before changing anything, freeze the Phase 8 evidence:

```bash
node scripts/freeze-phase8.mjs --force
node scripts/freeze-phase8.mjs --check
```

The snapshot stores the historical 47-lab / 179-step summary, the seven Phase 8
lab records, full step output, per-step output hashes, status, limitations and
cleanup exit, plus a digest over the canonical snapshot. A later change can add
labs and rerun other work, but it cannot silently alter a frozen step output.

The live `labs/results.json` total grows as Phase 9 labs are added; that is
expected. Historical totals come from the snapshot, not from the live summary.

### 2. Debt 1: duplicated DEB/RPM/Arch lifecycle logic

**What was accepted.** `labs/linux-package-lifecycle/tests/lifecycle.py`
contained four near-identical shell programs for DEB, Ubuntu, RPM and Arch:
install v1, check files, set config, upgrade, check preservation, downgrade,
remove, reinstall, print a summary. A change to the sequence had to be made four
times, and the four copies could drift.

**What changed.** The four blocks became one `NativeLifecycle` specification and
one `build_lifecycle_script()` composer. The composer owns the phase order and
the version/config assertions; a family supplies only the commands that differ:
image, package paths, install/upgrade/downgrade/remove commands, signature
prelude, version query and optional reinstall. The summary lines were kept
byte-identical on purpose.

**How it is proven.** `labs/packaging-debt-regression` contains:

- 12 contract tests that generate each family's shell program and check the
  image, package manager, both versions, removal, reinstall, config marker,
  `0600` mode (Debian only), shell quoting and `bash -n`;
- a parity step per family that runs the real package manager in a disposable
  container and compares the emitted summary line to
  `evaluations/phase-8/frozen-suite.json` and to `labs/results.json`.

Observed:

```text
tests=ok cases=12
frozen=ok family=deb source=evaluations/phase-8/frozen-suite.json line_sha256=e7dbe1208af1ea19
parity_deb=ok line_sha256=e7dbe1208af1ea19
deb_lifecycle=ok install=ok launch=ok upgrade=ok downgrade=ok remove=ok reinstall=ok config=preserved permissions=0600 desktop=present
frozen=ok family=rpm ... parity_rpm=ok
frozen=ok family=arch ... parity_arch=ok
```

**What it does not prove.** Only the summary lines are compared, not the full
install transcript. The three families run in container userspaces, not booted
VMs. The Phase 8 lab itself was not rerun; its frozen record remains the
historical evidence, and the new lab is the regression proof for the refactored
code. A future change that preserves the summary line but breaks a non-summary
assertion would not be caught by this parity check.

**Status:** resolved with executable evidence for the stated scope; the
non-summary transcript and booted-VM rerun remain open.

### 3. Debt 2: unpinned AppImage runtime

**What was accepted.** `appimagetool` downloads a type-2 runtime (about 944 KB)
and the build reused a cached `.tools/runtime-x86_64`. The runtime is executable
content that becomes part of every AppImage; trusting whatever bytes were in the
cache is a supply-chain gap.

**What changed.** `build-appimage.sh` now has a `PINNED_RUNTIME_SHA256` constant
(`617aa77314d57c8b8e4fae9c3f0b35af7b30d5529cb69e98f64f92510ed98a46`) and verifies
the runtime after download and again immediately before `appimagetool` reads it.
A mismatch prints `runtime=checksum-mismatch`, exits 4 and produces no AppImage.

**How it is proven.** `labs/packaging-debt-regression/scripts/runtime_pin.py`
copies the cached runtime, flips one byte and invokes the real build script with
`APPIMAGE_RUNTIME` pointing at the tampered copy:

```text
runtime=pin-ok sha256=617aa77314d57c8b8e4fae9c3f0b35af7b30d5529cb69e98f64f92510ed98a46 size=944632
runtime=checksum-mismatch expected=617aa773... actual=7b627797...
tamper=blocked exit=4 artifact=absent
```

**What it does not prove.** It pins the cached bytes; it does not protect
against a compromised pin constant or a compromised `appimagetool`. Embedded
AppImage signing remains unexecuted. The upstream runtime URL is the moving
`continuous` tag, so a future re-download may not match the pin; that is a
fail-closed state and requires a deliberate pin update with provenance, not a
bypass.

**Status:** resolved for cache integrity; toolchain trust and AppImage signing
remain open.

### 4. Debt 3: booted distribution VMs

**What was accepted.** Phase 8's DEB/RPM/Arch lifecycles ran in container
userspaces. They shared the host kernel and never exercised the distribution's
systemd, kernel modules, SELinux/AppArmor policy or a reboot.

**What changed.** `labs/booted-vm-matrix` downloads pinned cloud images for
Debian 13, Ubuntu 26.04, Fedora 43 and Arch, boots them under QEMU/KVM with
cloud-init, installs the same versioned package through `apt`, `dnf` or
`pacman`, verifies files, permissions, config preservation and additive ABI,
reboots the guest, checks that the service starts automatically, removes the
package, rejects an unsatisfiable dependency and reinstalls.

The harness asserts `systemd-detect-virt=kvm`, PID 1 `systemd`, a changed
`boot_id` across reboot and a heartbeat file that keeps updating. It keeps
per-step output and a serial log for diagnosis.

**What remains open.** CachyOS has no cloud image, so the guest matrix is
Debian/Ubuntu/Fedora/Arch; CachyOS is the native host. No GPU passthrough and no
desktop session were tested. One VM per distribution is not a fleet rollout.

**Status:** harness and evidence path implemented; the per-distribution record
is the lab result, not an inference from the container runs.

### 5. Debt 4: container compatibility gaps

**What was accepted.** Phase 8 executed Docker Compose only. Podman was present
but parity was not tested, and container signing, OCI transfer and rootless
behavior were unexamined.

**What changed.** `labs/container-runtime-parity` builds the same image with
Docker and Podman, exchanges OCI archives, applies read-only rootfs, volume,
secret, memory/CPU limits and healthchecks, resolves a service by name on a
bridge network, pushes/pulls by digest through a loopback registry, signs the
digest with cosign and runs the same Compose file under `docker compose` and
`podman-compose`.

Observed differences include: Docker's legacy builder changes the image ID
between no-cache builds while the layer stays identical; Podman reproduces the
image ID with `SOURCE_DATE_EPOCH`; rootful Docker writes volumes as `0:0` while
rootless Podman writes as `1000:1000`; registry digests differ because the
manifest media types differ; container names differ under Compose.

**What remains open.** `podman compose` on this host delegates to
`docker-compose`; the lab uses pinned `podman-compose` instead. Docker rootless,
Podman rootful, Kubernetes, multi-arch and a production registry were not
tested. The image has no `RUN` step, so package-install reproducibility is not
covered.

**Status:** partially resolved; the observed differences are recorded rather
than smoothed over.

### 6. Debt 5: single-vendor GPU evidence

**What was accepted.** Phase 8 had one NVIDIA RTX 3060 and no AMD or Intel
hardware. AMD/Intel paths were documented, not executed.

**What changed.** `labs/gpu-vendor-matrix` adds vendor-agnostic DRM/PCI/sysfs
inventory, NVIDIA/AMD/Intel classification with fixtures, EGL surfaceless
initialization and a deterministic render on NVIDIA, the same render through
Mesa llvmpipe, GBM device creation, and four failure paths. It records both
digests and does not force them to match.

**What remains open.** AMD and Intel hardware is still absent. Classification
is fixture-tested only; no AMDGPU/RADV, i915/xe/ANV device was initialized or
rendered. Software Vulkan (lavapipe) is absent. Presentation is not tested by
this lab (Phase 8's one X11/XWayland capture remains the only presentation
evidence). No performance or multi-GPU test.

**Status:** partially resolved; the hardware gap remains explicit.

### 7. Debt 6: RabbitMQ, Kafka and broker semantics

**What was accepted.** Phase 8 executed PostgreSQL, Redis and NATS; RabbitMQ and
Kafka were documented-only.

**What changed.** `labs/messaging-brokers` runs RabbitMQ 4.4.1, Kafka 4.4.0
(KRaft), Redis 7.4 and NATS 2.15.3 as real containers, and observes delivery,
duplicates, consumer groups, acks, lag, retries, dead letters, broker restart,
worker restart, persistence, ordering and backpressure. It records genuine
semantic differences: only NATS suppresses duplicates in the broker; only
RabbitMQ has a broker-side DLX; Kafka's and Redis's dead-letter paths are
application-level.

**What remains open.** Every broker is single-node. No cluster, quorum queue,
replication factor > 1, Sentinel/Cluster, TLS/SASL, ACL, crash-kill, network
partition or throughput test. Exactly-once is not claimed.

**Status:** partially resolved; single-node semantics are executed, HA is not.

### 8. Debt 7: CI configuration without execution

**What was accepted.** Phase 8 validated GitHub Actions, GitLab CI and Jenkins
files statically and executed a local pipeline script. No CI runner ran the
workflow.

**What changed.** `labs/ci-release-provenance` executes the actual GitHub
Actions workflow with pinned `act` 0.2.99 in a `debian:13-slim` job container,
proves a deterministic artifact digest across a repeated build and a cache hit,
stops the release on a failing test, signs an in-toto/SLSA-shaped provenance
statement with cosign, rejects artifact and provenance tampering, and enforces a
digest gate.

**What remains open.** No GitHub-hosted runner, run URL, hosted cache or hosted
release. GitLab CI and Jenkins remain static-only. `act` is not GitHub's runner
image, marketplace actions were not executed, and the provenance builder is
self-asserted (`act-local`).

**Status:** partially resolved; hosted execution is still zero.

### 9. Debt 8: production PKI and updates

**What was accepted.** Phase 8 used a self-signed test certificate for the
deployment lab. There was no CA hierarchy, mTLS, revocation, rotation or signed
release.

**What changed.** `labs/pki-tls-lifecycle` builds a root/intermediate hierarchy,
issues SAN-correct server and client certificates, performs verified TLS and
mTLS, proves seven trust failures with classified reasons, enforces a CRL,
rotates with overlap and an atomic symlink switch, signs a release artifact and
canonical manifest, and rejects artifact, manifest and digest tampering before
install.

**What remains open.** No HSM, public CA, ACME, certificate transparency, OCSP,
CA/Browser Forum policy or production key custody. Rotation is one in-process
listener, not a load balancer. The update path is a local verification gate, not
TUF, an OS package manager policy or an A/B updater with rollback protection.

**Status:** local mechanics resolved; production custody and updater semantics
remain open.

### 10. What is still genuinely open

| Gap | Why it matters | Next test |
| --- | --- | --- |
| Multi-node deployment / HA | single-host evidence cannot prove failover | two-node service with fencing, rolling update and load |
| Hosted CI | `act` is local; provider scheduling/caching differs | self-hosted runner registered to a real service, record run URL |
| AMD and Intel GPUs | vendor-specific driver bugs are invisible | run the same probe on AMDGPU/RADV and i915/xe/ANV hardware |
| Presentation and front-buffer | offscreen render is not what the user sees | swapchain + compositor capture + front-buffer readback where possible |
| AppImage signing | runtime pin does not sign the artifact | embed and verify an AppImage signature |
| Broker clusters | single-node semantics do not survive a node loss | quorum queue, Kafka replication, Redis Sentinel, NATS cluster |
| PostgreSQL replication | PITR is not failover | streaming standby, promotion, split-brain test |
| TUF-style updates | rollback/freeze resistance is unimplemented | metadata roles, expiry, anti-rollback state |
| CachyOS VM | Arch guest is not CachyOS | automated CachyOS install or an official cloud image |
| Desktop interaction | portal presence is not a picker/tray action | nested compositor + accessibility-driven interaction |

These are not "nice to have" footnotes. Each one changes a claim from "works on
my host" to "works in the environment the user actually has".

## Failure modes

| Debt-resolution mistake | Consequence | Prevention |
| --- | --- | --- |
| Refactor without output parity | a "cleanup" silently changes behavior | freeze exact output and compare |
| Mark debt resolved from a README | no executable evidence | require a lab step and observed line |
| Rerun the historical lab and overwrite it | old evidence lost | freeze the snapshot; run the new lab separately |
| Pin a moving artifact without recording the pin | future builds fail mysteriously | record hash, size, URL and date; fail closed |
| Claim VM testing from a container | tier confusion | assert `systemd-detect-virt=kvm` and PID 1 |
| Claim hosted CI from act | local runner is not hosted | keep `hosted_runner=no` |
| Claim multi-vendor from fixtures | parsing is not hardware | name the vendor and the fixture boundary |
| Add a lab without cleanup | next run sees stale state | label-scoped cleanup in `finally` |

## Validation

The debt resolution is valid when:

1. `node scripts/freeze-phase8.mjs --check` passes;
2. `labs/packaging-debt-regression` passes its contract, parity and runtime-pin
   steps;
3. the frozen summary lines match the live Phase 8 records and the snapshot;
4. the booted-VM, parity, messaging, CI, PKI and GPU labs record their own
   evidence with explicit limitations;
5. no Phase 8 step output changed to make a new result pass;
6. the final report lists the debts that remain open.

### What this page does not claim

- That the Phase 8 lab was rerun after the refactor. It was not; the frozen
  record is the historical run, and the regression lab proves the refactored
  code against the frozen summary lines.
- That the new labs are production systems. They are single-host, mostly
  single-node, disposable test environments.
- That the debt list is complete. It covers the debts Phase 8 named, not every
  possible weakness in the corpus.

## Sources and related pages

- Debian policy, RPM packaging guide, Arch PKGBUILD and AppImage documentation
  for the packaging mechanics.
- Frozen Phase 8 evidence: `evaluations/phase-8/frozen-suite.json`.
- Phase 8 final report and its limitations:
  `reports/phase-8-final-report.md`.
- Packaging lifecycle: `references/platforms/linux/production-packaging-lifecycle.md`.
- Distribution compatibility:
  `references/platforms/linux/production-distro-compatibility.md`.
- Evidence model: [evidence-model.md](../method/evidence-model.md).
- Booted VM testing: [booted-vm-testing.md](../testing/booted-vm-testing.md).
- Container parity: [container-runtime-parity.md](../deployment/container-runtime-parity.md).
- Infrastructure map: [index.md](../../platforms/linux/infrastructure-index.md).
