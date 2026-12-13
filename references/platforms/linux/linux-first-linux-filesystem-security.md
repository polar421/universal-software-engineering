---
title: "Linux filesystem behavior, permissions and sandboxing"
topic: "platforms/linux/linux-first-linux-filesystem-security"
scope: "Path and file semantics, ACLs, capabilities, user namespaces, bubblewrap and Flatpak confinement, with executable checks and explicit limits"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://man7.org/linux/man-pages/man7/path_resolution.7.html
  - https://man7.org/linux/man-pages/man7/xattr.7.html
  - https://man7.org/linux/man-pages/man7/user_namespaces.7.html
  - https://github.com/containers/bubblewrap
  - https://docs.flatpak.org/en/latest/sandbox-permissions.html
related:
  - references/platforms/linux/linux-first-linux-native-testing.md
  - references/platforms/linux/linux-first-linux-desktop-runtime.md
  - references/engineering/security/advanced-security.md
  - labs/linux-platform-contract/README.md
---

# Linux filesystem behavior, permissions and sandboxing

Linux does not have one filesystem, one permission model or one sandbox. ext4,
btrfs, XFS, tmpfs, overlayfs, NFS and FUSE differ in case handling, extended
attributes, atomicity, locking and permission enforcement. A path that is
safe on an ext4 home directory can escape a sandbox through a bind mount, a
symlink or a shared writable directory.

This page gives the checks that expose those differences and the sandbox
boundaries that matter for desktop and service applications. It is defensive
engineering, not an offensive guide.

## Path resolution is a sequence of trust decisions

A path is not a string identity. Resolution follows symlinks, mount points,
magic links and `..` components, subject to permissions at every step.
`openat2` with `RESOLVE_BENEATH`, `RESOLVE_NO_SYMLINKS` and `RESOLVE_NO_MAGICLINKS`
lets a process constrain resolution relative to a directory descriptor. Older
code needs `openat` plus `O_NOFOLLOW` and careful `fstat` checks.

Common mistakes:

- checking a path with `stat` and then opening it by name (time-of-check to
  time-of-use race);
- following a symlink in a world-writable directory;
- trusting `realpath` without checking that the result is under the intended
  root;
- assuming a path has no newline, colon or non-UTF-8 bytes;
- using `PATH_MAX` as if every filesystem had the same limit;
- joining user input with `..` and assuming normalisation is sufficient.

Prefer directory file descriptors and relative `openat` operations for
untrusted trees. Write to a temporary file in the same directory, `fsync` it,
then `rename` atomically. `rename` is atomic within one filesystem, not across
filesystems.

## What the lab observes

`labs/linux-platform-contract` runs a deterministic selftest that prints:

```text
selftest=ok root=... fs=btrfs case=distinct symlink=ok nofollow=ok
perms=0600->0644 xattr=ok utf8=ok memfd=ok rename=ok page_size=4096
```

The values mean:

| Field | Observation |
| --- | --- |
| `fs=btrfs` | The host's working tree is btrfs; a container run reported overlayfs |
| `case=distinct` | `Case` and `case` are different directory entries |
| `symlink=ok` | A relative symlink resolves as expected |
| `nofollow=ok` | `O_NOFOLLOW` refuses the symlink with `ELOOP` |
| `perms=0600->0644` | `chmod` changes the mode and a second `stat` sees it |
| `xattr=ok` | `user.contract` can be set and read |
| `utf8=ok` | A `café-Δ.txt` file can be created and read |
| `memfd=ok` | An anonymous executable-capable file can be created |
| `rename=ok` | A file can be replaced by `rename` |

This is deliberately narrow. It does not test ACLs, SELinux, NFS, FUSE,
case-insensitive vfat/NTFS mounts, quotas, immutable attributes, inotify
overflow, `O_TMPFILE`, `openat2` or a hostile directory tree.

## Permissions beyond the rwx bits

Traditional mode bits are only one layer:

- **ACLs** add per-user and per-group entries. Check with `getfacl`, set with
  `setfacl`; a copied file may not carry the ACL you expect.
- **umask** changes the mode of newly created files. A service with `UMask=0077`
  creates private files even if its code asks for 0666.
- **ownership** matters: root-owned files in a user-writable directory can be
  replaced if the directory is writable, regardless of file mode.
- **capabilities** split root privileges into named capabilities. A binary with
  `cap_net_bind_service` can bind a low port without full root, but file
  capabilities are a security-sensitive deployment decision.
- **SELinux/AppArmor** can deny an operation that mode bits allow. Fedora often
  runs SELinux enforcing; Ubuntu uses AppArmor profiles.
- **mount options** (`nosuid`, `noexec`, `nodev`, `ro`) can neutralise an
  otherwise executable or device-capable path.

Check the effective result, not the intent:

```bash
namei -l /path/to/file
getfacl /path/to/file
getcap /usr/local/bin/tool
findmnt -T /path/to/file
ls -lZ /path/to/file          # SELinux context, if SELinux is present
```

Do not add `sudo` or a capability merely to make a test pass. Prefer a user
service, a socket in `$XDG_RUNTIME_DIR`, or a narrowly scoped helper.

## Secrets and files

Service credentials should not be world-readable files in the source tree.
Use the service manager's credential mechanism, an environment file with
restrictive mode, or the desktop keyring. A secret on a command line is visible
in `/proc/<pid>/cmdline` to the same user (and potentially others, depending on
`hidepid`). A secret in an environment variable is visible in `/proc/<pid>/environ`
and may leak into crash reports.

For a user service:

```ini
UMask=0077
LoadCredential=api-token:/run/credentials/api-token
```

`LoadCredential` requires the file to exist before start. Test permissions and
rotation; a credential that is readable by the service but never refreshed is
an operational risk.

## Namespaces and bubblewrap

Linux namespaces isolate mounts, PIDs, networks, IPC, UTS, users, cgroups and
time. A simple network isolation test:

```bash
bwrap --ro-bind /usr /usr --ro-bind /lib /lib --ro-bind /lib64 /lib64 \
  --ro-bind /etc /etc --proc /proc --dev /dev --tmpfs /tmp \
  --unshare-net --die-with-parent /probe netprobe 1.1.1.1 53 200
```

Observed:

```text
network=blocked host=1.1.1.1 port=53 timeout_ms=200 error=Network is unreachable
```

Without `--unshare-net`, the same probe reported `network=reachable`. That is a
useful positive/negative pair: it shows the namespace changed the outcome, not
merely that the program printed a string.

`bwrap` is not a complete security boundary by itself. It relies on user
namespaces and a correct bind set. A writable bind of `/` or a bind of the
session bus socket can undo the isolation. Test what the process can actually
read and connect to, not just what the command line appears to hide.

## Flatpak is a different sandbox

Flatpak combines namespaces, a runtime, portals and a permission manifest. The
manifest is not a Linux capability list. Common `finish-args`:

| Argument | Effect | Risk if overused |
| --- | --- | --- |
| `--socket=wayland` | Wayland socket | Broad display access |
| `--socket=fallback-x11` | X11 fallback | X11 has weaker isolation |
| `--device=dri` | GPU device access | Hardware and driver exposure |
| `--filesystem=home` | Full home access | Defeats most file isolation |
| `--filesystem=xdg-documents` | One XDG directory | Still broad, but narrower |
| `--talk-name=org.freedesktop.Notifications` | Notification bus name | Notification spoofing surface |
| `--share=network` | Network namespace access | Removes network isolation |

The correct workflow is to start with no permissions, add only what fails, and
test the portal path. A manifest that parses is not a sandbox test. Build and
install the Flatpak, run `flatpak run --command=sh <app-id>`, inspect the
mounts and environment, and try the denied operation.

On the evidence host, `flatpak` was installed but `flatpak-builder` was not.
The Phase 7 packaging lab validated the manifest structure and recorded that
the Flatpak was not built. It does not claim otherwise.

## Sandboxing checklist

1. Define the assets and operations the application actually needs.
2. Start with no network, no home, read-only system and a private `/tmp`.
3. Use a portal for user-selected files, notifications and screen capture.
4. Expose only the runtime directory and the specific device nodes required.
5. Test allowed and denied paths, sockets and devices.
6. Test child processes, subprocesses and helper binaries.
7. Test crashes, restarts and cleanup.
8. Record the exact sandbox implementation and version.

## Workflow

1. Write the path and trust boundary: which component supplies each segment,
   whether it can be a symlink, and which user owns the directory.
2. Resolve with `openat2(RESOLVE_BENEATH|RESOLVE_NO_SYMLINKS)` or an equivalent
   `O_NOFOLLOW` sequence; never concatenate untrusted paths.
3. Test case distinction, permission bits, ACLs, xattrs, Unicode names, atomic
   rename and `memfd` on the actual filesystem, not only ext4.
4. Run the same probe under bubblewrap with a private network namespace and
   compare it with a host control run.
5. Test Flatpak and SELinux/AppArmor as separate sandboxes; a bubblewrap result
   does not prove either.
6. Record the mount type (`stat -f`), kernel, permissions and every sandbox
   denial, plus the paths that were not tested.

## Failure modes

| Symptom | Cause | Check |
| --- | --- | --- |
| Sandboxed app cannot see a file | Missing bind/portal permission | `flatpak run --command=sh`; inspect `/proc/self/mountinfo` |
| App sees too much | `--filesystem=home` or writable root bind | Review finish-args and bwrap arguments |
| Permission denied despite 0644 | SELinux/AppArmor, ACL or mount option | `ls -lZ`, `getfacl`, audit log |
| `chmod` appears not to work | Wrong file, overlay copy-up, or ACL mask | `stat`, `getfacl`, `findmnt` |
| Symlink test passes but attack succeeds | Check/use race or parent directory writable | Use `openat2`/`O_NOFOLLOW`, fds and `fstat` |
| Network still reachable in sandbox | `--share=network` or no `--unshare-net` | Inspect namespace and routes from inside |
| Service writes to `$HOME` despite hardening | `ProtectHome` not effective or wrong path | `systemctl show`; run `systemd-analyze security` |

## Validation

```bash
cd labs/linux-platform-contract
make all static test
bwrap --ro-bind /usr /usr --ro-bind /lib /lib --ro-bind /lib64 /lib64 \
  --ro-bind /etc /etc --ro-bind "$PWD/build/platform-contract-static" /probe \
  --proc /proc --dev /dev --tmpfs /tmp --unshare-net --die-with-parent \
  /probe netprobe 1.1.1.1 53 200
```

Expected: `network=blocked`, then a host run `network=reachable` if the host has
outbound network. The selftest's `case`, `nofollow`, `perm`, `xattr`, `utf8`,
`memfd` and `rename` fields must all be observed, not just exit status zero.

## Sources and related pages

- Path resolution: https://man7.org/linux/man-pages/man7/path_resolution.7.html
- Extended attributes: https://man7.org/linux/man-pages/man7/xattr.7.html
- User namespaces: https://man7.org/linux/man-pages/man7/user_namespaces.7.html
- bubblewrap: https://github.com/containers/bubblewrap
- Flatpak sandbox permissions: https://docs.flatpak.org/en/latest/sandbox-permissions.html
- `references/engineering/security/advanced-security.md`
- `references/platforms/linux/linux-first-linux-desktop-runtime.md`
- `labs/linux-platform-contract/README.md`
