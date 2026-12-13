---
title: "Linux production engineering: evidence map, workflow and non-claims"
topic: "platforms/linux/production-index"
scope: "Route Linux packaging, distribution, desktop, GPU, deployment, reliability, performance, CI/CD and release work, with a thirteen-dimension evidence ladder and explicit execution boundaries"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.kernel.org/doc/html/latest/
  - https://systemd.io/
  - https://wayland.freedesktop.org/
  - https://docs.docker.com/
  - https://www.postgresql.org/docs/current/
  - https://docs.nats.io/
  - https://perf.wiki.kernel.org/
related:
  - references/platforms/linux/linux-first-index.md
  - references/engineering/production/index.md
  - evaluations/phase-8/suite.md
  - reports/phase-8-capability-matrix.md
  - labs/README.md
---

# Linux production engineering

Phase 8 extends the Linux-first layer from “can build and run on Linux” to “can
package, install, deploy, operate, observe, debug and recover a real Linux
system.” It is deliberately built on the Phase 4–7 corpus: packaging recipes,
desktop integration, GPU inventory, PostgreSQL/NATS reliability, production
delivery and performance pages already exist. Phase 8 adds the missing
end-to-end evidence and an honest boundary between what ran and what was only
documented.

## Start here

| Task | Primary page |
| --- | --- |
| Build and test AppImage, Flatpak, DEB, RPM and Arch installs | [packaging-lifecycle.md](production-packaging-lifecycle.md) |
| Check CachyOS/Arch/Debian/Ubuntu/Fedora compatibility | [distro-compatibility.md](production-distro-compatibility.md) |
| Build a GTK4/Qt6 app with KDE/GNOME integration | [desktop-integration.md](production-desktop-integration.md) |
| Diagnose NVIDIA/AMD/Intel and prove rendering vs presentation | [gpu-presentation.md](production-gpu-presentation.md) |
| Deploy with Docker/Podman, Nginx/Caddy, TLS and rollback | [deployment-infrastructure.md](production-deployment-infrastructure.md) |
| Recover PostgreSQL, Redis, NATS, RabbitMQ and Kafka | [reliability-recovery.md](production-reliability-recovery.md) |
| Profile CPU, memory, I/O, contention, leaks and startup | [performance-profiling.md](production-performance-profiling.md) |
| Run a local or hosted Linux CI/CD pipeline | [ci-cd-linux.md](production-ci-cd-linux.md) |
| Prepare a release, provenance, signing and maintenance | [release-operations.md](production-release-operations.md) |

Read the narrow page for the task. Read this index when deciding what a test
proves, or when a claim spans more than one layer.

## The production loop

```text
repository analysis
      │
      ▼
build ──► test ──► package ──► install ──► launch
  │                                         │
  └──────────────► deploy ◄─────────────────┘
                     │
          ┌──────────┼──────────┐
          ▼          ▼          ▼
       observe     fail       recover
          │          │          │
          └──────────┴──────────┘
                     │
                 maintain/release
```

A break at any arrow is a real limitation. A build without a package is not an
install; an install without a launch is not a usable product; a launch without a
health check is not a deployment; a deployment without a rollback is not
operable.

## Thirteen evidence dimensions

Phase 8 tracks these separately. A higher dimension does not imply a lower one.
In particular, a container is not a native installed system, a headless
offscreen render is not a presented frame, and a local Compose stack is not a
multi-node production deployment.

| Dimension | Meaning | Example |
| --- | --- | --- |
| Documented | A named reference or README describes the procedure | packaging matrix |
| Static validated | Metadata, config or source passes a structural check | `desktop-file-validate`, YAML parse |
| Compiled | A compiler/build produced the claimed artifact | C17 binary, Flatpak build |
| Unit tested | Isolated tests passed | state-store tests |
| Integration tested | Multiple components or a real local service ran together | Nginx + app + TLS |
| Runtime tested | A process produced observable output | installed CLI `--version` |
| Native Linux tested | A process ran on the Linux host kernel | GTK4 app, GPU probe |
| Containerised distro tested | Another distro userspace ran on the host kernel | Debian/Fedora/Arch install |
| Real-service tested | A database/broker/proxy actually ran | PostgreSQL PITR, NATS |
| GPU initialized | A graphics API created a device/context | EGL/Vulkan probe |
| Rendering tested | Commands produced verified pixels/data | FBO digest |
| Frame presented | A rendered frame reached a visible surface | compositor screenshot |
| Independently audited | A completed audit reviewed the evidence | three Phase 8 audits |

### What each boundary means

- **Compiled** says the toolchain accepted the code. It does not say the binary
  starts.
- **Containerised distro tested** says a package manager and userspace worked
  under the host kernel. It does not say the distribution's kernel, init,
  SELinux/AppArmor or desktop session worked.
- **Real-service tested** says the service process ran and answered. It does not
  say the service is highly available or production-sized.
- **GPU initialized** says EGL/Vulkan/OpenGL opened a device. It does not say a
  draw produced the right pixels.
- **Rendering tested** says an offscreen target had the expected digest. It does
  not say the user saw it.
- **Frame presented** says a surface reached a compositor and a screenshot
  showed the expected content. It does not say the application used the GPU for
  every stage.
- **Independently audited** says a separate review examined the claims. It does
  not make an unexecuted surface executed.

## Phase 8 lab map

| Lab | Focus | What ran | What remains |
| --- | --- | --- | --- |
| `linux-package-lifecycle` | five formats, signed repos, lifecycle | real builds, container installs, AppImage/Flatpak | booted distro VMs, AppImage signing, full dnf policy |
| `linux-desktop-integration` | GTK4, D-Bus, settings, clipboard, portals | headless Weston + KDE portal query | tray, interactive picker, global shortcut, GUI review |
| `linux-gpu-presentation` | NVIDIA/DRM/EGL/Vulkan, offscreen and XWayland | EGL/GLES2 render, compositor screenshot | AMD/Intel, native Wayland, front-buffer readback |
| `linux-deploy-reliability` | Compose, Nginx TLS, canary, rollback | real edge, health gate, persistence | multi-node, Podman parity, external secrets |
| `linux-perf-investigation` | perf/GDB/ASan and benchmarks | measured speedups, leak, startup, I/O | valgrind, heaptrack, strace, bpftrace, perf record |
| `linux-service-recovery` | PostgreSQL/Redis/NATS recovery | PITR, AOF/RDB, durable consumer | RabbitMQ, Kafka, replication/failover |
| `linux-ci-pipeline` | local CI, artifacts, failure gate, rollback | executed local pipeline | GitHub/GitLab/Jenkins controllers |

The lab READMEs contain exact commands, outputs and limitations. The capability
matrix is generated from the recorded results, not hand-edited.

## What Phase 8 does not claim

- No native Windows or macOS execution. Those remain Phase 7 compatibility
  targets, not local requirements.
- No hosted CI runner execution. GitHub Actions, GitLab CI and Jenkins files are
  validated configuration; the local pipeline is the executed path.
- No booted Debian/Ubuntu/Fedora VM package test. Container userspaces are
  labeled as such.
- No AMD or Intel GPU run. The GPU lab executed on one NVIDIA RTX 3060 with the
  proprietary driver.
- No native Wayland window presentation in the GPU lab; the presented window was
  X11/XWayland and the front buffer could not be read.
- No multi-node deployment, Kubernetes, cloud load balancer, public DNS or
  production PKI.
- No RabbitMQ or Kafka execution in the Phase 8 environment; their test plans
  are documented, not simulated.
- No claim that a local microbenchmark predicts production throughput.
- No claim that an audit turns an unexecuted surface into executed evidence.

These are not footnotes. They are the boundaries that make the rest of the
claims usable.

## Validation sequence

For a Phase 8-style change, run:

```bash
node scripts/run-labs.mjs --filter=<lab> --merge
node scripts/build-phase8.mjs
node scripts/check-phase8.mjs
node scripts/validate.mjs
python3 scripts/validate_frontmatter.py
node scripts/check-inventory.mjs
```

Also run the historical gates (`check-phase4`, `check-phase5`, `check-phase6`,
`check-phase7`). A green Phase 8 gate does not excuse a broken preserved layer.
If a historical gate asserts a frozen count that legitimately changed because a
new phase added labs, update the assertion to preserve the old record while
describing the new suite, and rerun it.

## Failure modes across layers

| Cross-layer symptom | Wrong conclusion | Correct next step |
| --- | --- | --- |
| App builds but package fails | “the code is broken” | inspect dependency metadata and installed path |
| Package installs but app crashes | “the package is broken” | run installed binary, `ldd`, ABI check |
| Container passes, host fails | “host is misconfigured” | compare libc, driver, policy, session |
| Health check passes, users fail | “deployment is healthy” | add a functional probe and error-rate gate |
| Offscreen render passes, screen blank | “GPU works” | separate initialization, render and presentation |
| Benchmark faster, tests fail | “optimization worked” | restore parity; a wrong answer is not faster |
| Backup succeeds, restore fails | “backup is fine” | restore into a clean instance and query data |
| CI YAML parses, pipeline never runs | “CI is green” | execute the local pipeline or a real runner |

## Sources and related pages

- Linux kernel, systemd, Wayland, Docker, PostgreSQL, NATS and perf documentation
  for the mechanisms described in the child pages.
- Phase 7 Linux-first evidence:
  `references/platforms/linux/linux-first-index.md`.
- Production engineering map: `references/engineering/production/index.md`.
- Phase 8 evaluation: `evaluations/phase-8/suite.md`.
- Capability matrix: `reports/phase-8-capability-matrix.md`.
- Lab catalogue: `labs/README.md`.
