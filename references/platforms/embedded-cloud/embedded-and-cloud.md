---
title: "Embedded targets and cloud runtimes"
topic: "platforms/embedded-cloud/embedded-and-cloud"
scope: "Choosing and building for the two extremes: constrained devices with cross toolchains, and cloud runtimes from VM to serverless"
status: researched
last_verified: 2026-12-04
confidence: medium
sources:
  - https://buildroot.org/downloads/manual/manual.html
  - https://docs.yoctoproject.org/
  - https://docs.rust-embedded.org/book/
  - https://12factor.net/
  - https://docs.docker.com/build/building/best-practices/
related:
  - references/languages/families/embedded-hardware.md
  - references/application-types/backend-services/distributed-systems.md
  - references/engineering/deployment/packaging-and-updates.md
---

# Embedded targets and cloud runtimes

Software runs on a spectrum from a microcontroller with 32 KiB of RAM to a
managed serverless platform that scales to zero. The programming languages may
be the same; the constraints, build systems, failure modes and update mechanisms
are not. Confusing the two produces firmware that assumes a filesystem and
services that assume they can reboot the machine.

Use this page when selecting a target runtime, setting up a cross toolchain,
building an embedded Linux image, containerising a service, or deciding whether
a workload belongs on a VM, a container or a function platform. For board-level
protocols and HDL see `languages/embedded-hardware.md`; for service-level
reliability see `backend/distributed-systems.md`.

## Contents

- [The runtime spectrum](#the-runtime-spectrum)
- [Embedded build model](#embedded-build-model)
- [Bare metal and RTOS constraints](#bare-metal-and-rtos-constraints)
- [Embedded Linux](#embedded-linux)
- [Cloud runtime shapes](#cloud-runtime-shapes)
- [Building deployable artifacts](#building-deployable-artifacts)
- [Choosing a runtime](#choosing-a-runtime)
- [What cannot be verified locally](#what-cannot-be-verified-locally)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources and further reading](#sources-and-further-reading)

## The runtime spectrum

| Target | Typical memory | Boot | Update | Determinism | You own |
| --- | --- | --- | --- | --- | --- |
| Bare metal MCU | KiBs | milliseconds | SWD/JTAG, bootloader, DFU | Hard, cycle-level | Everything |
| RTOS | 10s–100s KiB | milliseconds | Bootloader, dual-bank flash | Hard, bounded latency | Scheduler config, drivers |
| Embedded Linux | 10s–100s MiB | seconds | A/B partitions, package or image | Soft, kernel-dependent | Kernel, rootfs, init |
| Desktop | GiB | seconds | Package manager, self-update | Soft | App only |
| VM | GiB | 10s of seconds | Image replacement | Soft | OS and app |
| Container | MiB–GiB | 100s ms–seconds | Image replacement | Soft | Image contents |
| Serverless function | MiB | ms–seconds cold start | Deployment | Soft | Handler only |

The further right you go, the more the platform owns and the less you can
observe. Choose the leftmost point that satisfies latency, hardware access and
cost — not the rightmost point that is fashionable.

## Embedded build model

An embedded build is a *cross* build: the compiler runs on a host (Linux,
Windows, macOS) and emits code for a different CPU and ABI. Three things must be
correct at once: the target triple, the sysroot (headers and libraries for the
target), and the startup/linker configuration.

```bash
# Debian/Ubuntu host packages for ARM Cortex-M development
sudo apt install gcc-arm-none-eabi binutils-arm-none-eabi \
  libnewlib-arm-none-eabi gdb-multiarch openocd

arm-none-eabi-gcc -mcpu=cortex-m4 -mthumb -mfpu=fpv4-sp-d16 \
  -mfloat-abi=hard -O2 -ffreestanding -c main.c -o main.o
arm-none-eabi-gcc -mcpu=cortex-m4 -mthumb -T linker.ld \
  main.o startup.o -o firmware.elf -Wl,--gc-sections -nostartfiles
arm-none-eabi-size firmware.elf
arm-none-eabi-objcopy -O binary firmware.elf firmware.bin
```

For Rust, the target is a built-in triple and the linker comes from the C
toolchain:

```bash
rustup target add thumbv7em-none-eabihf
cargo build --target thumbv7em-none-eabihf --release
# .cargo/config.toml
# [target.thumbv7em-none-eabihf]
# runner = "probe-rs run --chip STM32F407VG"
```

Key concepts:

- **Linker script.** Places vectors, code, read-only data, initialised data and
  BSS in the right memory regions, and defines the stack pointer. A wrong script
  links successfully and crashes on boot.
- **Startup code.** Copies `.data` from flash to RAM, zeroes `.bss`, sets the
  vector table, enables the FPU, then calls `main`. C runtimes usually provide it;
  a bare-metal Rust project uses `cortex-m-rt`.
- **`-ffreestanding` / `#![no_std]`.** No hosted libc assumptions. You provide
  allocation, panics and I/O or link a small libc such as newlib or picolibc.
- **`--gc-sections` and `-Os`/`opt-level = "s"`.** Flash is the scarce resource.
  Check the map file, not the source, to find what is large.
- **Floating point ABI.** `-mfloat-abi=hard` with the wrong FPU setting produces
  a link error or a hard fault at runtime; match the exact core.
- **Semihosting and RTT.** Debug output over the debug probe without a UART.
  Semihosting halts the CPU on every write; RTT is buffered and faster.

Flashing and debugging tools:

| Tool | Use |
| --- | --- |
| `openocd` | Generic JTAG/SWD server, GDB remote |
| `probe-rs` | Rust-friendly flashing and debugging for many probes |
| `esptool.py` / `esptool` | Espressif ESP32/ESP8266 flashing |
| `dfu-util` | USB DFU bootloaders |
| `st-flash` / STM32CubeProgrammer | STM32-specific flashing |
| `avrdude` | AVR parts |
| `J-Link` tools | SEGGER probes, production flashing |

## Bare metal and RTOS constraints

These rules are not stylistic. Violating them produces intermittent field
failures that are expensive to diagnose.

1. **No MMU means no process isolation.** A stray pointer corrupts anything.
   Bound every array, check every length, and avoid dynamic allocation after
   initialisation.
2. **Stack sizing is a correctness property.** Compute worst-case stack from the
   call graph and interrupt nesting, then measure high-water marks. A stack
   overflow silently corrupts adjacent memory.
3. **Heap fragmentation is a long-term failure.** Prefer static pools and
   fixed-size allocators. If you must allocate, allocate at startup and never
   free.
4. **`volatile` is not synchronisation.** It prevents some compiler
   optimisations; it does not make multi-core access atomic. Use atomics or
   disable interrupts around a critical section.
5. **Interrupt handlers must be short.** Defer work to a task or bottom half.
   A long ISR increases latency for everything and can starve the scheduler.
6. **Watchdog must be fed only by healthy code.** A watchdog fed from a timer
   interrupt proves the timer works, not the application.
7. **Flash wear is finite.** Logging or configuration writes on every boot can
   destroy a device within its warranty. Use wear levelling, append-only records
   and a write budget.
8. **Power loss is normal.** Assume power can disappear during any write. Use
   atomic swap, journaling or a dual-bank scheme, and verify the image at boot.

Real-time scheduling needs a model: priorities, worst-case execution time,
blocking time from shared resources, and priority inversion. A mutex that
priority-inherits is not optional in a system with mixed priorities. Measure
interrupt latency on the target with a GPIO toggle and an oscilloscope or logic
analyser; a datasheet number is not your system's number.

## Embedded Linux

Embedded Linux trades determinism for a full userspace: networking, filesystems,
languages and drivers. Two build systems dominate.

### Buildroot

Buildroot is a make-based system that builds a toolchain, kernel, bootloader and
root filesystem from a defconfig.

```bash
git clone https://buildroot.org/
cd buildroot
make list-defconfigs | grep raspberry
make raspberrypi4_64_defconfig
make menuconfig          # Target packages, System configuration, Kernel
make -j"$(nproc)"
ls output/images/        # Image, rootfs.ext4, sdcard.img
```

Buildroot is fast and simple, with no package metadata beyond its own `.mk`
files. It is a good fit for appliances with a fixed package set.

### Yocto / OpenEmbedded

Yocto generates a full distribution with layers, recipes and a package feed. It
is heavier, more reproducible at scale, and better when multiple boards or
long-term maintenance matter.

```bash
git clone https://git.yoctoproject.org/poky
cd poky
git checkout <release-branch>     # use a supported release branch, not master
source oe-init-build-env build
bitbake core-image-minimal
bitbake -e myapp | grep ^WORKDIR=
```

A recipe (`myapp_1.0.bb`) declares source, licence, dependencies and install
steps. Layers isolate board support (BSP) from application recipes. Do not
modify `poky` in place; create your own layer.

Operational rules for embedded Linux:

- **Read-only root filesystem** with a writable overlay or separate data
  partition. This makes corruption after power loss far less likely.
- **A/B updates with rollback.** Write the inactive slot, verify the signature,
  switch the bootloader variable, and keep the previous slot until the new one
  has booted successfully. Tools: RAUC, SWUpdate, Mender, OSTree.
- **Device tree** describes hardware; a wrong `dtb` produces a board that boots
  but has no Ethernet or the wrong pinmux.
- **Cross-compilation needs a sysroot.** Use the SDK generated by Yocto
  (`bitbake -c populate_sdk`) or Buildroot's `output/host`; do not point the
  cross compiler at the host's `/usr/include`.
- **glibc vs musl.** Alpine and some Buildroot configs use musl. Prebuilt
  binaries linked against glibc will not run; build from source or use a
  matching sysroot.

## Cloud runtime shapes

| Shape | Strength | Cost/limit | Use when |
| --- | --- | --- | --- |
| VM | Full control, persistent disk, any daemon | Patching, cost at low utilisation | Legacy software, custom kernel modules, stateful services |
| Container | Reproducible image, fast start, density | Orchestration complexity, image size | Most stateless services and batch jobs |
| Serverless function | Scale to zero, managed runtime | Cold starts, time limits, statelessness | Spiky HTTP workloads, event handlers, glue |
| Managed platform (PaaS) | Build/deploy handled | Less control, vendor constraints | Small teams shipping a web app |
| Edge | Low latency, data locality | Fleet management, limited resources | IoT gateways, retail/industrial inference |

The twelve-factor model remains a useful checklist for services: one codebase
per deployable, explicit dependencies, config in the environment, backing
services as attached resources, build/release/run separation, stateless
processes, port binding, concurrency via the process model, disposability,
dev/prod parity, logs as event streams, and admin processes run as one-offs.
It is guidance, not a law; a stateful database is still a legitimate deployable.

Cloud-specific correctness rules:

- **The filesystem is ephemeral.** Write to object storage or a database, not to
  the container's disk, unless the platform explicitly provides a volume.
- **Instances are killed without warning.** Handle `SIGTERM`, stop accepting new
  work, finish in-flight requests within the grace period, and exit non-zero only
  on failure.
- **Startup must be fast and idempotent.** A cold start that runs migrations
  concurrently on ten replicas corrupts schemas; run migrations as a separate job.
- **Connections are finite.** Serverless concurrency multiplied by a connection
  pool exhausts the database. Use a pooler or a serverless-friendly driver.
- **Retries are normal.** Make handlers idempotent and distinguish retryable
  from terminal errors.
- **Time and identity are external.** Use the platform clock (NTP), workload
  identity or instance metadata; do not bake credentials into images.

## Building deployable artifacts

A container image is a build output with its own supply chain.

```dockerfile
# syntax=docker/dockerfile:1
FROM rust:1.100-bookworm AS build
WORKDIR /src
COPY Cargo.toml Cargo.lock ./
COPY src ./src
RUN cargo build --release --locked

FROM gcr.io/distroless/cc-debian12:nonroot
COPY --from=build /src/target/release/example /usr/local/bin/example
USER nonroot:nonroot
EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/example"]
```

```bash
docker buildx build --platform linux/amd64,linux/arm64 \
  -t registry.example.com/example:1.0.0 --push .
docker image inspect registry.example.com/example:1.0.0 \
  --format '{{.RepoDigests}}'
```

Rules that prevent most production surprises:

- Pin the base image by digest for reproducible builds, and rebuild regularly for
  security patches. A tag such as `latest` moves under you.
- Use multi-stage builds so compilers and source do not ship.
- Run as a non-root user and drop capabilities you do not need.
- Include CA certificates and timezone data if the app uses TLS or local time;
  `scratch` and distroless images omit them.
- Handle `SIGTERM`; PID 1 in a container must reap children or use an init shim.
- Keep secrets out of layers. A secret copied in one layer remains in the image
  history even if deleted later.
- Produce an SBOM and provenance attestation; see `quality/security.md`.
- Test the image, not just the binary: `docker run --rm image --version` and a
  health-check request.

## Choosing a runtime

| Requirement | Choose | Avoid |
| --- | --- | --- |
| Microsecond deterministic control | Bare metal or RTOS | Linux, containers |
| Battery-powered sensor for years | MCU with aggressive sleep | Raspberry Pi-class Linux |
| Custom hardware with networking and a filesystem | Embedded Linux | Bare metal unless necessary |
| Existing Windows service with drivers | VM or dedicated host | Containers |
| Stateless HTTP API with spiky traffic | Serverless or autoscaled containers | Single VM |
| Long-running stateful service | VM or container with persistent volume | Serverless functions |
| GPU inference at the edge | Edge device with vendor runtime | Cloud round trip |
| Regulatory isolation per tenant | VM or dedicated host | Shared process |

## What cannot be verified locally

- **Real hardware timing.** Interrupt latency, bus timing and power consumption
  need the board, a probe and a measurement.
- **Cloud IAM and network policy.** Emulators approximate APIs, not permissions
  or VPC routing. Test in a staging account with production-shaped policy.
- **Cold-start behaviour.** Local containers start warm. Measure on the target
  platform with production image size and dependencies.
- **Managed service limits.** Connection caps, request timeouts and quotas are
  platform facts; read the current limits and test at the boundary.
- **Fleet update failure modes.** Power loss during update, rollback, and mixed
  versions require a device farm or staged rollout.

State these gaps in the completion report instead of implying the local run
proves production behaviour.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Firmware boots then hard-faults immediately | `.data`/`.bss` not initialised, wrong linker script | Check startup code and map file; verify RAM regions |
| Device works on the bench, resets in the field | Watchdog, brown-out, stack overflow, EMI | Measure supply and reset cause; enable stack checking |
| Cross-compiled binary runs on the build host | Host toolchain used, not the cross compiler | Check `file` output and the compiler prefix |
| Embedded Linux has no network | Wrong device tree or missing driver | Compare `dmesg` with the board's reference image |
| Container works locally, fails in production | Missing CA certs, non-root permissions, arch mismatch | Test the pushed multi-arch image in staging |
| Serverless timeouts under load | Cold start plus downstream latency | Increase memory/CPU, reduce init work, add caching |
| Database connection exhaustion | Per-instance pools × autoscaled replicas | External pooler, smaller pools, queueing |
| Writes disappear after redeploy | Ephemeral filesystem | Object storage or a database |
| Update bricks a fraction of devices | No A/B rollback or signature verification | Dual-bank update with verified rollback |
| Image is 1.5 GB and slow to pull | Build tools and caches in the final stage | Multi-stage build, distroless base |

## Verification

```bash
# Embedded artifact
file firmware.elf
arm-none-eabi-size -A firmware.elf
arm-none-eabi-objdump -h firmware.elf
openocd -f interface/cmsis-dap.cfg -f target/stm32f4x.cfg
```

For cloud artifacts, verify the image digest, run it as the production user,
check the health endpoint, send `SIGTERM` and confirm graceful shutdown, and
inspect the deployed revision rather than the local build. A successful
`docker build` is not a deployment, and a green pipeline is not a running
service.

## Sources and further reading

- Buildroot manual: https://buildroot.org/downloads/manual/manual.html
- Yocto Project documentation: https://docs.yoctoproject.org/
- The Embedded Rust Book: https://docs.rust-embedded.org/book/
- Docker, *Building best practices*: https://docs.docker.com/build/building/best-practices/
- The Twelve-Factor App: https://12factor.net/

## Related

- `languages/embedded-hardware.md` — C/C++/Rust on MCUs, MicroPython and HDL.
- `backend/distributed-systems.md` — retries, idempotency and observability for
  services that run in these runtimes.
- `delivery/packaging-and-updates.md` — update channels and rollback strategy.
