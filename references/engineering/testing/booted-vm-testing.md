---
title: "Booted Linux distribution testing: QEMU/KVM, cloud-init, systemd and package lifecycles"
topic: "engineering/testing/booted-vm-testing"
scope: "How to boot disposable Debian, Ubuntu, Fedora and Arch VMs with pinned cloud images, run package and systemd lifecycles over SSH, prove ABI compatibility and reboot persistence, and diagnose failures without confusing a VM with a container"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.qemu.org/docs/master/system/
  - https://cloud-init.io/
  - https://cloud.debian.org/images/cloud/
  - https://cloud-images.ubuntu.com/
  - https://docs.fedoraproject.org/en-US/cloud/
  - https://gitlab.archlinux.org/archlinux/arch-boxes
  - https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html
related:
  - references/platforms/linux/production-distro-compatibility.md
  - references/platforms/linux/production-packaging-lifecycle.md
  - references/platforms/linux/linux-first-linux-native-testing.md
  - references/platforms/linux/linux-first-linux-packaging.md
  - references/platforms/linux/infrastructure-index.md
  - references/engineering/method/evidence-model.md
---

# Booted Linux distribution testing

## Contents

- [Workflow](#workflow)
- [Failure modes](#failure-modes)
- [Validation](#validation)
- [Diagnosing a failed boot](#diagnosing-a-failed-boot)
- [Security and resource notes](#security-and-resource-notes)
- [Sources and related pages](#sources-and-related-pages)

A container package install is a real package-manager operation in another
distribution's userspace, but it shares the host kernel. The guest never runs
its own init, never loads its own kernel modules, never applies its own
SELinux/AppArmor policy and never reboots. Those omissions matter exactly where
packaging bugs live: unit ordering, kernel-dependent dependencies, filesystem
policy and post-install state.

This page describes the QEMU/KVM harness used by `labs/booted-vm-matrix`. The
harness is deliberately boring: download a pinned cloud image, create a qcow2
overlay, inject a cloud-init seed with one SSH key, boot, run a scenario over
SSH, reboot, check again, destroy the overlay. No golden image, no configuration
management server and no shared state between distributions.

## Workflow

### 1. Choose the isolation tier honestly

| Tier | What runs | What it proves | What it cannot prove |
| --- | --- | --- | --- |
| Host | Native binary/package | Host integration | Another distribution's policy |
| Container userspace | Distro package manager on host kernel | Package metadata and files | Guest kernel, init, reboot, SELinux |
| Booted VM | Guest kernel + guest systemd | Installed-system lifecycle | Bare metal, GPU passthrough, fleet behavior |

Neither tier is "better" in general. The point is to label the evidence. A
Debian container install is useful and fast; a Debian VM install is slower and
answers a different question. The booted-VM lab exists because Phase 8 had only
the first.

### 2. Pin the image before booting

The harness stores each image's URL and SHA-256 in `images.json` and verifies
the cached bytes before every boot. If the file is missing or does not match,
it downloads to a `.part` file, verifies again, and only then renames it. A
mismatch is a hard error.

| Distribution | Image | Guest kernel family | Package manager |
| --- | --- | --- | --- |
| Debian 13 | `debian-13-genericcloud-amd64.qcow2` | Debian cloud kernel | `apt` / `dpkg` |
| Ubuntu 26.04 | `ubuntu-26.04-server-cloudimg-amd64.img` | Ubuntu generic | `apt` / `dpkg` |
| Fedora 43 | `Fedora-Cloud-Base-Generic-43-1.6.x86_64.qcow2` | Fedora cloud kernel | `dnf` / `rpm` |
| Arch Linux | `Arch-Linux-x86_64-cloudimg.qcow2` | Arch `linux` | `pacman` |

The SHA-256 values are part of the lab contract. They are not decorative: an
image that changes upstream without a deliberate pin update must fail closed.
Cloud images are rebuilt regularly, so pinning a URL alone is not enough.

CachyOS has no published cloud image. The host runs CachyOS natively, and the
Arch cloud image is an Arch guest, not a CachyOS guest. Do not label an Arch VM
result as CachyOS.

### 3. Use a copy-on-write overlay

The base image is never modified. Each run creates a qcow2 overlay with the base
as its backing file:

```bash
qemu-img create -f qcow2 \
  -b /lab/cache/images/debian-13-genericcloud-amd64.qcow2 -F qcow2 \
  /lab/.vm/debian/disk.qcow2 12G
```

The overlay is deleted after the run, so the next distribution starts from the
pristine image. A failed run leaves no package database, service enablement or
user account behind. Keeping the base image cached turns a multi-minute
download into a local copy-on-write create.

### 4. Inject cloud-init, not a hand-built image

The seed ISO contains `user-data` and `meta-data`. The harness writes one
unprivileged user, one authorized key, password authentication disabled, a
`sudoers` drop-in with `NOPASSWD`, and a marker file written by `runcmd`:

```yaml
#cloud-config
hostname: p9-debian
users:
  - name: lab
    shell: /bin/bash
    ssh_authorized_keys:
      - ssh-ed25519 AAAA... lab
ssh_pwauth: false
disable_root: true
write_files:
  - path: /etc/sudoers.d/90-lab
    owner: root:root
    permissions: '0440'
    content: |
      lab ALL=(ALL) NOPASSWD:ALL
runcmd:
  - [ sh, -c, 'echo cloud-init=done > /var/tmp/cloud-init-ready' ]
```

`cloud-localds` builds the seed ISO. A unique `instance-id` per boot prevents
cloud-init from reusing a cached instance record from a previous overlay. The
harness waits for SSH and for `cloud-init status --wait` before running the
scenario; a boot that reaches a login prompt but has not finished cloud-init is
not ready.

### 5. Boot with KVM and a serial log

QEMU runs inside a pinned Debian container so the emulator version does not
depend on the host's packages. The container receives `/dev/kvm`; the guest
therefore runs with hardware virtualization, not TCG emulation:

```bash
qemu-system-x86_64 \
  -machine q35,accel=kvm -cpu host -smp 2 -m 3072 \
  -drive file=/lab/.vm/debian/disk.qcow2,if=virtio,cache=unsafe \
  -drive file=/lab/.vm/debian/seed.iso,media=cdrom,readonly=on \
  -netdev user,id=net0,hostfwd=tcp:0.0.0.0:22-:22 \
  -device virtio-net-pci,netdev=net0 \
  -display none -serial file:/lab/.vm/debian/serial.log -monitor none
```

Port 22 is published to an ephemeral loopback port; the harness reads the port
from `docker port` rather than hard-coding 2222. The serial log is the primary
diagnostic when SSH never arrives: kernel panic, missing virtio driver, cloud-init
failure and systemd emergency mode all appear there before any SSH error.

Do not use `-no-reboot` if the scenario tests a reboot; QEMU must be allowed to
restart the guest. `-display none` is correct for a headless harness; a missing
display is not a test failure.

### 6. Run one scenario, then reboot and run another

The package scenario is split so the reboot is a real boundary:

```text
phase 1 (pre-reboot)
  install v1
  verify version, files, config mode, desktop entry
  enable + start the systemd service
  verify the heartbeat file updates
  upgrade to v1.1.0
  verify config preservation and additive ABI
  downgrade to v1.0.0
  upgrade back to v1.1.0
  stop here; leave the service enabled

reboot (systemctl reboot, wait for SSH, compare boot_id)

phase 2 (post-reboot)
  boot_id changed
  service is active and enabled without manual start
  heartbeat updates
  config marker survived
  remove the package; binary, unit and library are gone
  attempt a package with an unsatisfiable dependency; it is rejected
  reinstall v1.1.0 and run it
```

Splitting the phases is intentional. A single script that reboots cannot assert
post-boot state unless the harness reconnects; more importantly, a post-boot
check is the only way to prove that a unit was enabled rather than started by
the previous script.

### 7. Verify the virtual-machine facts

Before trusting any package result, assert that the guest is what the label
claims:

```bash
systemd-detect-virt          # kvm
cat /proc/1/comm             # systemd
uname -r                     # guest kernel, not the host kernel
cat /proc/sys/kernel/random/boot_id
```

The lab records these values in the step output. If `systemd-detect-virt`
returns `docker`, `podman` or `none`, the harness is not testing a VM and the
result must not be promoted. The `boot_id` comparison across reboot is the
cheapest proof that the guest actually restarted rather than reconnecting to the
same process.

### 8. Test ABI compatibility with a copied old binary

The package installs a shared library with a stable SONAME
(`liblifecycle.so.1`) and a CLI linked against it. The scenario copies the v1
binary to `/tmp/lifecycle-v1` before upgrading, then runs the old binary after
the library upgrade:

```text
install 1.0.0:      lifecycle 1.0.0 abi=1
upgrade to 1.1.0:   lifecycle 1.1.0 abi=2 feature2=42
old binary on new lib: lifecycle 1.0.0 abi=2
```

The third line is the ABI evidence: the old executable resolves the unchanged
SONAME to the new library, and the additive symbol does not break it. It does
not prove that every ABI change is compatible; it proves this additive change is.
A soname bump or a removed symbol would be a different test and should fail
against the old binary.

### 9. Use the package manager's real preservation rules

Config preservation is not generic across formats:

| Format | Mechanism | Observed behaviour |
| --- | --- | --- |
| DEB | `DEBIAN/conffiles` + `--force-confold` | Modified config kept; new file may appear as `.dpkg-dist` |
| RPM | `%config(noreplace)` | Modified config kept; new file appears as `.rpmnew` |
| Arch | `backup=('etc/...')` | Modified config kept; new file appears as `.pacnew` |

A DEB without a `conffiles` entry silently overwrites the modified config on
upgrade. That is a real defect, not a test artifact: it was found by this
harness. Recording the delta file (`rpmnew`, `pacnew`, `dpkg-dist`) is useful
because it shows which mechanism actually ran.

### 10. Destroy the VM and keep only the evidence

The harness powers the guest off, waits for the container to exit, removes it,
copies the serial log to `artifacts/`, and deletes the overlay and seed. Cleanup
also runs after a failed phase. The base image cache remains, because
re-downloading several gigabytes on every run is wasteful and does not improve
the evidence.

A cleanup command that kills containers by name pattern is dangerous on a shared
host; scope it to the lab's container prefix and exact IDs. The lab's `lab.json`
cleanup is a `docker rm -f` over the `p9vm-` prefix plus removal of `.vm`.

## Failure modes

| Symptom | Likely cause | Diagnosis |
| --- | --- | --- |
| SSH never answers | cloud-init failed, no key, wrong port | read the serial log; check `cloud-init status` via console |
| SSH answers but `sudo` fails | sudoers drop-in missing or wrong mode | `visudo -c`, check `/etc/sudoers.d/90-lab` mode `0440` |
| `systemd-detect-virt` is not `kvm` | KVM device missing or TCG fallback | check `/dev/kvm` in the container and QEMU stderr |
| Package install fails only in the VM | dependency on a kernel module, systemd or policy | compare `dpkg -I`/`rpm -qpR` with the container run |
| Config lost on DEB upgrade | missing `DEBIAN/conffiles` | inspect the package control archive |
| Service active before reboot, inactive after | unit not enabled, wrong `WantedBy`, failed dependency | `systemctl is-enabled`, `systemctl status`, `journalctl -b` |
| Heartbeat missing | `StateDirectory` not writable or `DynamicUser` failed | `systemctl show -p StateDirectory`, unit journal |
| Old binary fails after upgrade | SONAME changed or symbol removed | `ldd`, `readelf -d`, compare exported symbols |
| Reboot never returns | guest panic, disk full, QEMU `-no-reboot` | serial log; remove `-no-reboot` |
| VM is slow or OOM-killed | too little RAM for the guest and broker/image | raise memory or run one guest at a time |

The serial log is the first tool, not the last. A failed cloud-init run often
prints the exact YAML error before SSH exists, and a kernel panic is obvious
there while the harness only reports "SSH did not become ready".

## Validation

The lab's steps assert, in order:

1. All packages build for two versions and three formats, plus a
   bad-dependency variant.
2. The harness unit tests pass (cloud-init generation, port parsing, checksum
   verification, scenario syntax).
3. Each distribution boots, reports `systemd-detect-virt=kvm` and PID 1
   `systemd`, installs v1, verifies files and permissions, enables the service,
   and observes a changing heartbeat.
4. Upgrade preserves the config and the old binary still runs against the new
   library.
5. Downgrade restores the old version and preserves the config.
6. Reboot changes `boot_id`, starts the service automatically, and preserves the
   config.
7. Removal deletes the binary, unit and library.
8. A package with an unsatisfiable dependency is rejected and leaves no binary.
9. Reinstall works and the final version runs.
10. The filesystem is case-sensitive and the installed symlink resolves.

A pass means the installed system accepted the package, ran the binary, started
the unit and survived a reboot. It does not mean the package is correct for
every release of that distribution, that the desktop session works, or that the
same result holds on bare metal.

### What a booted VM still does not prove

- **Bare metal.** A VM's virtio disk, NIC and console are not the hardware a
  user has. Driver and firmware bugs can differ.
- **Desktop session.** The guest is headless. GTK/Qt, portals, Wayland and
  compositor behavior are out of scope.
- **Graphics.** No GPU passthrough was used; the guest has no NVIDIA/AMD/Intel
  device path.
- **Fleet behavior.** One VM per distribution is not a rollout, an upgrade
  campaign or a rollback across machines.
- **Distribution policy.** SELinux/AppArmor may be present but the lab does not
  attempt a full policy conformance test.
- **CachyOS.** There is no CachyOS cloud image; the host is CachyOS but the
  guest is Arch/Debian/Ubuntu/Fedora.

## Diagnosing a failed boot

```bash
# Is QEMU alive?
docker ps --filter name=p9vm-
docker logs p9vm-debian-<pid> 2>&1 | tail -50

# What did the guest print?
tail -100 .vm/debian/serial.log

# Is the port published?
docker port p9vm-debian-<pid> 22/tcp

# Can SSH reach it with the generated key?
ssh -i .vm/keys/id_ed25519 -p <port> \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  lab@127.0.0.1 'cloud-init status; systemctl is-system-running'
```

If the guest is up but the scenario fails, rerun with `--keep` to preserve the
overlay and `--trace` to run the scenario under `bash -x`. Trace output goes to
the step's stderr and is captured by the runner, which is usually faster than
adding print statements to the scenario.

## Security and resource notes

- The guest has outbound network access through QEMU user-mode NAT. The lab
  does not need it for local package installs, but cloud-init and package
  metadata may use it. Ports are published on `127.0.0.1` only.
- The SSH key is generated per workspace under `.vm/keys` and is never
  committed. The guest's host keys are disposable; `UserKnownHostsFile=/dev/null`
  is acceptable for a throwaway guest and unacceptable for a real server.
- KVM access is a privileged capability. The container receives `/dev/kvm` but
  not `--privileged`; the guest cannot reach the host filesystem beyond the
  mounted lab directory.
- The base images are multi-gigabyte downloads. Cache them outside version
  control and verify their hashes; do not commit qcow2 files.
- Run one VM at a time on a 16 GB host. A Kafka or RabbitMQ container alongside
  a 3 GB guest can exhaust memory and turn a package failure into an OOM kill.

## Sources and related pages

- QEMU system emulation and KVM documentation: <https://www.qemu.org/docs/master/>.
- cloud-init documentation: <https://cloud-init.io/>.
- Debian, Ubuntu, Fedora and Arch cloud image indexes for the pinned images.
- systemd `StateDirectory`, `DynamicUser` and unit ordering:
  <https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html>.
- Phase 8 distribution compatibility: `references/platforms/linux/production-distro-compatibility.md`.
- Phase 8 packaging lifecycle: `references/platforms/linux/production-packaging-lifecycle.md`.
- Linux native testing: `references/platforms/linux/linux-first-linux-native-testing.md`.
- Evidence model: [evidence-model.md](../method/evidence-model.md).
- Phase 9 infrastructure map: [index.md](../../platforms/linux/infrastructure-index.md).
