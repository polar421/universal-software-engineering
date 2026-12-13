---
title: "Template: booted VM harness"
topic: "templates/booted-vm-harness/README"
scope: "A QEMU/KVM and cloud-init harness for a disposable Linux guest with a pinned image, overlay disk and SSH scenario"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.qemu.org/docs/master/system/
  - https://cloud-init.io/
related:
  - references/linux-infrastructure/booted-vm-testing.md
---

# Booted VM harness template

A minimal QEMU/KVM + cloud-init harness for testing a Linux package on a real
guest kernel and init. Copy this directory into a lab, replace the image URL and
hash, and add your scenario over SSH.

## What it gives you

- a pinned cloud image download (URL + SHA-256),
- a qcow2 overlay so the base image is never modified,
- a cloud-init seed with one unprivileged user and an SSH key,
- a headless QEMU boot with a serial log,
- an SSH wait loop and a cleanup command.

It does not install QEMU for you and it does not provide a scenario. The point
is the isolation boundary, not a framework.

## Prerequisites

- `qemu-system-x86_64`, `qemu-img`, `cloud-localds` (cloud-image-utils),
  `ssh`, `ssh-keygen`, `curl`, `sha256sum`.
- KVM access (`/dev/kvm`) for usable speed. Without it QEMU falls back to TCG;
  the guest still boots, but package operations become slow.
- About 3 GB RAM and 12 GB disk per guest. Run one guest at a time on a small
  host.

## Use

```bash
export IMAGE_URL="https://cloud.debian.org/images/cloud/trixie/latest/debian-13-genericcloud-amd64.qcow2"
export IMAGE_SHA256="<sha256 from the distribution image index>"
export IMAGE_NAME="debian-13.qcow2"
export VM_NAME="lab-debian"
./run-vm.sh
```

`run-vm.sh` downloads the image once into `cache/`, verifies the hash, creates
`run/<name>/disk.qcow2` and `seed.iso`, boots QEMU and waits for SSH. When it
prints the port, run your scenario:

```bash
ssh -i run/keys/id_ed25519 -p "$PORT" \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  lab@127.0.0.1 'systemd-detect-virt; cat /proc/1/comm; uname -r'
```

Power off and clean up:

```bash
ssh -i run/keys/id_ed25519 -p "$PORT" lab@127.0.0.1 'systemctl poweroff' || true
rm -rf "run/$VM_NAME"
```

## What to assert before trusting a result

```bash
systemd-detect-virt       # kvm
cat /proc/1/comm          # systemd
cat /proc/sys/kernel/random/boot_id
uname -r
```

If `systemd-detect-virt` says `docker`, `podman` or `none`, you are not in a VM
and must not label the result `vm-tested`. If the guest reboots, compare
`boot_id` before and after; a reconnect to the same process is not a reboot.

## Customize

- `cloud-init.yaml`: hostname, user, SSH key token, optional `runcmd`. Keep
  password authentication disabled.
- `run-vm.sh`: memory, CPUs, disk size, port forwarding. Port 22 is forwarded to
  an ephemeral loopback port by default.
- Your scenario: copy packages with `scp`, run a script over `ssh`, and assert
  the exact output you need. Keep destructive package operations inside the
  guest; never run them on the host.

## Limitations

- One guest, one boot, one scenario. This is not a fleet or a rollout.
- The guest uses virtio disk/NIC and QEMU user-mode networking, not the user's
  hardware.
- No GPU passthrough, desktop session, Secure Boot or TPM testing.
- The SSH host keys are disposable and host-key checking is disabled. That is
  acceptable for a throwaway guest and unacceptable for a real server.
- The base image is cached and reused. Update the SHA-256 deliberately when the
  distribution publishes a new image; a mismatch must fail closed.

See `references/linux-infrastructure/booted-vm-testing.md` for the engineering
rationale and failure diagnosis.
