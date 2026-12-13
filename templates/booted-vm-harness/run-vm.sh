#!/usr/bin/env bash
# Boot a disposable cloud image under QEMU/KVM with a cloud-init seed.
#
# Required:
#   IMAGE_URL, IMAGE_SHA256, IMAGE_NAME, VM_NAME
# Optional:
#   MEMORY_MB (default 3072), CPUS (default 2), DISK_GB (default 12)
#
# This script never modifies the base image and never runs package commands on
# the host. It prints the SSH port and leaves the guest running; power it off
# and remove run/$VM_NAME when done.
set -euo pipefail

: "${IMAGE_URL:?set IMAGE_URL}"
: "${IMAGE_SHA256:?set IMAGE_SHA256}"
: "${IMAGE_NAME:?set IMAGE_NAME}"
: "${VM_NAME:?set VM_NAME}"
MEMORY_MB="${MEMORY_MB:-3072}"
CPUS="${CPUS:-2}"
DISK_GB="${DISK_GB:-12}"
SSH_PORT="${SSH_PORT:-2222}"
BOOT_TIMEOUT="${BOOT_TIMEOUT:-240}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CACHE="$ROOT/cache"
RUN="$ROOT/run/$VM_NAME"
BASE="$CACHE/$IMAGE_NAME"
DISK="$RUN/disk.qcow2"
SEED="$RUN/seed.iso"
SERIAL="$RUN/serial.log"
KEY="$ROOT/run/keys/id_ed25519"
PORT_FILE="$RUN/port"

for tool in qemu-system-x86_64 qemu-img cloud-localds ssh ssh-keygen curl sha256sum; do
  command -v "$tool" >/dev/null || { echo "missing tool: $tool" >&2; exit 2; }
done
[ -e /dev/kvm ] || echo "warning: /dev/kvm is absent; QEMU will be slow" >&2

mkdir -p "$CACHE" "$RUN" "$ROOT/run/keys"
if [ ! -f "$KEY" ]; then
  ssh-keygen -q -t ed25519 -N "" -f "$KEY"
fi
PUBKEY="$(cat "$KEY.pub")"

if [ ! -f "$BASE" ]; then
  echo "downloading $IMAGE_URL"
  curl -fL --retry 3 -o "$BASE.part" "$IMAGE_URL"
  mv "$BASE.part" "$BASE"
fi
ACTUAL="$(sha256sum "$BASE" | awk '{print $1}')"
if [ "$ACTUAL" != "$IMAGE_SHA256" ]; then
  echo "image checksum mismatch: expected $IMAGE_SHA256, got $ACTUAL" >&2
  exit 3
fi

sed "s|__SSH_PUBLIC_KEY__|$PUBKEY|" "$ROOT/cloud-init.yaml" > "$RUN/user-data"
printf 'instance-id: %s-%s\nlocal-hostname: %s\n' "$VM_NAME" "$$" "$VM_NAME" > "$RUN/meta-data"
cloud-localds "$SEED" "$RUN/user-data" "$RUN/meta-data"

rm -f "$DISK"
qemu-img create -q -f qcow2 -b "$BASE" -F qcow2 "$DISK" "${DISK_GB}G"

ACCEL="kvm"
CPU_MODEL="host"
if [ ! -e /dev/kvm ]; then
  ACCEL="tcg"
  CPU_MODEL="max"
fi
qemu-system-x86_64 \
  -machine "q35,accel=$ACCEL" \
  -cpu "$CPU_MODEL" \
  -smp "$CPUS" \
  -m "$MEMORY_MB" \
  -drive "file=$DISK,if=virtio,cache=unsafe" \
  -drive "file=$SEED,media=cdrom,readonly=on" \
  -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:$SSH_PORT-:22" \
  -device virtio-net-pci,netdev=net0 \
  -display none \
  -serial "file:$SERIAL" \
  -monitor none \
  -daemonize \
  -pidfile "$RUN/qemu.pid"

echo "guest started; serial log: $SERIAL"
for _ in $(seq 1 "$BOOT_TIMEOUT"); do
  if ssh -q -o BatchMode=yes -o StrictHostKeyChecking=no \
       -o UserKnownHostsFile=/dev/null -o ConnectTimeout=2 \
       -i "$KEY" -p "$SSH_PORT" lab@127.0.0.1 true 2>/dev/null; then
    echo "ssh ready on 127.0.0.1:$SSH_PORT"
    echo "verify: ssh -i $KEY -p $SSH_PORT lab@127.0.0.1 'systemd-detect-virt; cat /proc/1/comm'"
    echo "power off: ssh -i $KEY -p $SSH_PORT lab@127.0.0.1 'systemctl poweroff'"
    echo "cleanup: kill \$(cat $RUN/qemu.pid) 2>/dev/null; rm -rf $RUN"
    exit 0
  fi
  sleep 1
done

echo "guest did not become reachable on port $SSH_PORT within ${BOOT_TIMEOUT}s" >&2
echo "last serial lines:" >&2
tail -40 "$SERIAL" >&2 || true
exit 4
