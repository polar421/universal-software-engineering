---
title: "Linux networking and IPC"
topic: "platforms/linux/linux-first-linux-networking-ipc"
scope: "Unix and IP sockets, D-Bus, pipes, shared memory, systemd socket activation, peer credentials, namespaces and permission boundaries"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://man7.org/linux/man-pages/man7/unix.7.html
  - https://man7.org/linux/man-pages/man7/socket.7.html
  - https://www.freedesktop.org/wiki/Software/dbus/
  - https://systemd.io/SOCKET_ACTIVATION/
  - https://man7.org/linux/man-pages/man7/shm_overview.7.html
related:
  - references/platforms/linux/linux-first-linux-desktop-runtime.md
  - references/platforms/linux/linux-first-linux-filesystem-security.md
  - references/engineering/networking/advanced-networking.md
  - labs/linux-platform-contract/README.md
---

# Linux networking and IPC

Local IPC is where desktop applications most often make quiet security and
reliability mistakes. A Unix socket in a shared directory with mode 0666, a
D-Bus service that trusts the caller's claimed identity, a pipe protocol with
no message boundary, or a TCP port bound to `0.0.0.0` "for testing" can all
turn a local helper into a privilege boundary failure.

This page covers the transports and their contracts. The Phase 7 lab exercises
a Unix socket with `SO_PEERCRED` and a mode-0600 socket, plus a real D-Bus
session method call. It does not exercise every transport.

## Choose the transport

| Transport | Scope | Message boundary | Identity | Typical use |
| --- | --- | --- | --- | --- |
| Unix stream socket | Local | Byte stream | `SO_PEERCRED`, file permissions | Daemon control socket |
| Unix datagram socket | Local | Datagram | File permissions | Small local events |
| D-Bus | Session/system bus | Typed messages | Bus policy + sender | Desktop APIs, activation |
| Pipe/FIFO | Local | Byte stream | File permissions | Parent/child, shell pipelines |
| `eventfd`/`signalfd` | Process | Fixed-size counter/signal | Same process | Event loop wakeups |
| Shared memory | Local | Ring buffer/custom | File permissions, memfd | High-throughput media |
| TCP/UDP loopback | Host | Stream/datagram | None by default | Local service with ports |
| Netlink | Kernel | Datagrams | Kernel protocol | Network/device events |
| HTTP over Unix socket | Local | HTTP | Socket permissions + auth | Local API |

Use D-Bus for desktop-facing APIs that benefit from activation, introspection
and policy. Use a Unix socket for a private control protocol where you control
both ends. Use TCP only when a network API is actually required; binding to
`127.0.0.1` is a start, not authentication.

## Unix socket contract

A robust server:

1. creates the socket with `SOCK_CLOEXEC`;
2. unlinks only its own stale path, not an arbitrary file;
3. binds to a directory only the service can write;
4. sets mode 0600 (or a deliberate group mode);
5. listens with a bounded backlog;
6. accepts with `accept4(..., SOCK_CLOEXEC)`;
7. reads `SO_PEERCRED` and applies policy;
8. reads a bounded request, handles partial reads and `EINTR`;
9. writes a bounded response and closes;
10. removes the socket on clean shutdown.

The lab's `serve` prints `serve=ready socket=... mode=0600`, reads a line,
checks `SO_PEERCRED`, and replies:

```text
ack:hello peer_uid=1000
```

The test asserts the socket mode, the reply and cleanup. It does not test
concurrent clients, backpressure, large messages, cancellation or a malicious
peer. A production daemon needs those.

### Path length and location

`sun_path` is finite (commonly 108 bytes). Use `$XDG_RUNTIME_DIR` for user
sockets, not `/tmp`, and keep the path short. A path in `/tmp` is vulnerable to
symlink and pre-creation races unless the directory is private and ownership is
checked. `RuntimeDirectory=` in a systemd unit creates a private directory with
the right lifetime.

### Peer credentials are not authorization by themselves

`SO_PEERCRED` gives the peer PID, UID and GID at connect time. PID reuse and
PID namespaces complicate identity. If the peer is another user, a UID check
may be enough for a simple service; if the peer is a sandboxed process, use a
bus policy or a capability token. Do not trust a JSON field called `"user"` in
the request.

## D-Bus contract

D-Bus provides typed methods, signals and properties, a well-known name, bus
policy and optional activation. A session bus service should:

- own a reverse-DNS name such as `org.freebuff.PlatformContract`;
- expose a stable object path and interface;
- validate every argument and return a typed error;
- avoid synchronous calls back into the caller while holding a lock;
- handle disconnect and reconnection;
- not expose privileged operations on the session bus without authorization.

Test with a private bus, as in the lab:

```bash
dbus-run-session -- bash -c '
  ./build/platform-contract-dbus &
  busctl --user call org.freebuff.PlatformContract \
    /org/freebuff/PlatformContract \
    org.freebuff.PlatformContract Ping
'
```

Observed: `s "Pong"` and `s "linux"`. The test proves the method call path. It
does not prove activation, policy, signal delivery, property change
notification or a sandboxed caller.

## systemd socket activation

Socket activation lets systemd own the listening socket and start the service
on first connection. The service receives the file descriptor via
`LISTEN_FDS`/`sd_listen_fds` and must not bind again. Benefits include
on-demand startup and no lost connections during restart. Costs include a more
complex service and a dependency on the unit/socket pair.

Test activation explicitly: stop the service, connect, observe the unit start,
and inspect the file descriptor count. A unit that starts manually is not
socket-activated.

## Pipes and shared memory

Pipes are byte streams, not messages. Define a framing protocol (length prefix,
newline with maximum length, or a self-describing format) and handle partial
writes. A shell pipeline's exit status is not the producer's status unless
`pipefail` is set.

Shared memory needs a lifetime and synchronization design. `memfd_create`
creates an anonymous file that can be sealed and passed over a Unix socket with
`SCM_RIGHTS`. Seals are a security feature: a sealed memfd cannot grow or be
written after sealing. The lab creates and reads a memfd but does not pass it
between processes.

## Network namespaces and loopback

Binding to `127.0.0.1` limits reachability but does not authenticate clients.
Any local user or sandbox with network access can connect. Use a Unix socket
with permissions for same-user control, or add authentication and authorization
for TCP.

A network namespace test changes reachability:

```bash
bwrap ... --unshare-net /probe netprobe 1.1.1.1 53 200
```

Observed `network=blocked ... Network is unreachable`; the host run was
reachable. That proves the namespace affected networking. It does not prove an
application's firewall or proxy behaviour.

## Workflow

1. Choose the transport from the trust and lifecycle requirement: Unix socket
   for local peers, D-Bus for desktop services, pipe or shared memory for a
   parent/child fast path.
2. Bind a path or abstract socket with restrictive permissions and verify peer
   credentials with `SO_PEERCRED` before accepting a request.
3. Test D-Bus on a private session bus, including name ownership, object path,
   interface and a malformed call.
4. Validate systemd socket activation separately from a directly started
   service; the unit file alone is not a runtime test.
5. Run the peer in a network namespace to prove that loopback-only does not mean
   reachable from the host.
6. Record the transport, credentials, namespace and any timeout, concurrency or
   malformed-input surface that was not tested.

## Failure modes

| Symptom | Cause | Check |
| --- | --- | --- |
| `bind: Address already in use` | Stale socket or another daemon | `ss -xlpn`; inspect path ownership before unlink |
| Client connects as another user | Socket mode too broad or directory writable | `stat`, `getfacl`, `SO_PEERCRED` |
| Request truncated | No framing or short read handling | Length prefix; loop until complete |
| D-Bus method returns `UnknownMethod` | Wrong interface/path/member | `busctl introspect`; compare exact names |
| Activation starts service, connection fails | Service binds a second socket instead of using passed FD | `sd_listen_fds`; inspect logs |
| Works in terminal, fails in Flatpak | Sandbox lacks bus name/socket | Check finish-args and portal |
| Localhost service exposed | Bound `0.0.0.0` or firewall open | `ss -ltnp`; bind explicitly |
| Deadlock under load | Synchronous call while holding a lock | Reproduce with concurrency; add timeouts |

## Validation

```bash
cd labs/linux-platform-contract
make all
python3 tests/test_contract.py
dbus-run-session -- bash -c './build/platform-contract-dbus & ...'
ss -xlpn | grep platform-contract || true
```

The first command checks socket mode, peer UID and cleanup. The second checks a
real D-Bus method call. `ss` is a diagnostic, not a test assertion: the socket
should be gone after the `--once` server exits.

## Sources and related pages

- Unix sockets: https://man7.org/linux/man-pages/man7/unix.7.html
- Sockets: https://man7.org/linux/man-pages/man7/socket.7.html
- D-Bus: https://www.freedesktop.org/wiki/Software/dbus/
- systemd socket activation: https://systemd.io/SOCKET_ACTIVATION/
- Shared memory: https://man7.org/linux/man-pages/man7/shm_overview.7.html
- `references/engineering/networking/advanced-networking.md`
- `references/platforms/linux/linux-first-linux-desktop-runtime.md`
- `labs/linux-platform-contract/README.md`
