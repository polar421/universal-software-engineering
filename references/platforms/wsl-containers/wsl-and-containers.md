---
title: "WSL and container-based development"
topic: "platforms/wsl-containers/wsl-and-containers"
scope: "How WSL 1/2 work, how to configure them for development, and how to build, run and secure containers with Docker and Podman"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://learn.microsoft.com/en-us/windows/wsl/
  - https://docs.docker.com/
  - https://podman.io/docs
  - https://containers.dev/
  - https://docs.kernel.org/admin-guide/cgroup-v2.html
related:
  - references/platforms/windows/windows.md
  - references/platforms/linux/linux.md
  - references/engineering/deployment/ci-cd-and-release.md
---

# WSL and container-based development

WSL gives Windows a real Linux kernel and userland without a separate machine;
containers give any host a reproducible userland without a virtual machine. Both
are built from the same kernel primitives — namespaces, cgroups, mounts — and
both fail in the same places: filesystem boundaries, user IDs, networking, and
assuming the host's tools are visible inside.

This page covers WSL configuration for development and the container workflow
that follows it: images, compose, multi-arch builds, devcontainers, permissions
and hardening.

## Contents

- [When to use this page](#when-to-use-this-page)
- [WSL architecture](#wsl-architecture)
- [Configuring WSL](#configuring-wsl)
- [Filesystem, networking and GUI](#filesystem-networking-and-gui)
- [Containers on Linux and Windows](#containers-on-linux-and-windows)
- [Images and Dockerfiles](#images-and-dockerfiles)
- [Running and composing services](#running-and-composing-services)
- [Volumes, users and permissions](#volumes-users-and-permissions)
- [Multi-arch builds and devcontainers](#multi-arch-builds-and-devcontainers)
- [Container security](#container-security)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Setting up a Windows machine for Linux development without dual boot.
- A build works in a container but not on the host, or the reverse.
- You need to run a Linux service on Windows for local development.
- File watching, permissions or networking behave strangely under WSL.
- You are deciding between Docker Desktop, Docker Engine in WSL, and Podman.
- Read `windows.md` for Win32, services and Windows packaging.
- Read `linux.md` for the namespaces, cgroups and permissions underneath.

## WSL architecture

WSL 2 runs a real Linux kernel in a lightweight utility VM. The distribution's
filesystem lives in a virtual disk (`ext4.vhdx`), and Windows reaches it through
a 9p/drvfs bridge for `/mnt/c` and through a Plan 9 file server for
`\\wsl.localhost`. WSL 1 translated Linux syscalls to NT calls instead; it is
still available for some workflows but has no real kernel, no containers and
different filesystem semantics.

| Property | WSL 1 | WSL 2 |
| --- | --- | --- |
| Linux kernel | None (syscall translation) | Real kernel in a VM |
| Filesystem performance on `/mnt/c` | Faster than WSL 2 | Slower for many small files |
| Filesystem performance inside distro | Comparable | Native ext4 |
| systemd | Not supported | Supported when enabled |
| Docker/Podman inside | Not possible | Works |
| Networking | Shared with Windows | NAT VM, localhost forwarding |
| Memory | Shared | Dynamic, limited by `.wslconfig` |

Use WSL 2 unless a specific tool requires WSL 1. The cost is memory: the VM
takes what it needs and releases it lazily, so a long-running build can make
Windows feel short of RAM until the cache is reclaimed.

```powershell
wsl --status
wsl --version
wsl --list --verbose
wsl --set-default-version 2
```

## Configuring WSL

Two files control behaviour: `.wslconfig` on the Windows side for the VM, and
`/etc/wsl.conf` inside each distribution for the Linux side.

```ini
# %UserProfile%\.wslconfig
[wsl2]
memory=8GB
processors=4
swap=2GB
localhostForwarding=true
# networkingMode=mirrored   # Windows 11 22H2+, useful with VPNs and IPv6
# autoMemoryReclaim=gradual
```

```ini
# /etc/wsl.conf
[boot]
systemd=true

[automount]
enabled=true
options="metadata,umask=22,fmask=11"

[interop]
enabled=true
appendWindowsPath=false

[user]
default=dev
```

`systemd=true` requires a WSL version that supports it; `systemctl
is-system-running` confirms it. `appendWindowsPath=false` keeps Windows
executables out of the Linux `PATH` — useful because `find`, `sort` and `python`
otherwise resolve to Windows binaries with different flags. Keep interop enabled
so `explorer.exe` and `code` still work when called explicitly.

Apply changes by restarting the VM:

```powershell
wsl --shutdown
```

Manage distributions without losing data:

```powershell
wsl --install -d Ubuntu
wsl --export Ubuntu D:\backup\ubuntu.tar
wsl --import Ubuntu D:\wsl\ubuntu D:\backup\ubuntu.tar --version 2
wsl --terminate Ubuntu
```

`wsl --unregister <distro>` deletes the distribution and its filesystem. Treat
it as destructive and back up first.

Inside the distribution, install development tools the normal Linux way; WSL is
not a different distribution. The only differences are the kernel version,
systemd availability and the Windows interop paths.

## Filesystem, networking and GUI

**Keep source trees on the Linux filesystem.** A repository under
`/mnt/c/Users/...` crosses the 9p boundary on every file operation; `git status`,
`cargo build` and `npm install` can be several times slower than in `~/src`.
Clone into the Linux home and open it from Windows through
`\\wsl.localhost\<Distro>\home\<user>\src`.

```bash
wslpath -w ~/src/app          # -> \\wsl.localhost\Ubuntu\home\user\src\app
wslpath -u 'C:\Users\polar'   # -> /mnt/c/Users/polar
explorer.exe .
code .
```

Permissions on `/mnt/c` are synthesized from Windows ACLs. The `metadata` mount
option stores Linux permissions in extended attributes; without it, `chmod` on
`/mnt/c` appears to succeed but does not persist. Never build a Linux package
from a tree on `/mnt/c` and expect reproducible modes.

**Networking.** WSL 2 is NATed by default. A server listening on `0.0.0.0:8080`
inside WSL is reachable from Windows at `localhost:8080` through localhost
forwarding, but not necessarily from other machines. Mirrored networking mode
(Windows 11 22H2+) shares interfaces and fixes VPN and IPv6 edge cases; older
builds need a port proxy (`netsh interface portproxy`) for inbound access.

**GUI.** WSLg provides Wayland and X11 sockets, PulseAudio and GPU access on
Windows 11 and updated Windows 10. GUI applications started from the Linux shell
appear as Windows windows.

```bash
sudo apt install x11-apps
xeyes                                   # proves WSLg is working
echo "$DISPLAY $WAYLAND_DISPLAY"        # typically :0 and wayland-0
```

If GUI applications fail, check `wsl --version` and the WSLg package; a missing
`DISPLAY` usually means WSLg is not available on that Windows build.

## Containers on Linux and Windows

A container is a process with its own namespaces, a filesystem image and cgroup
limits. It shares the host kernel, so a Linux container needs a Linux kernel:
on Windows that means WSL 2 or a VM.

| Setup | Engine | When to use |
| --- | --- | --- |
| Linux host | Docker Engine or Podman | Servers, CI, development |
| Windows + WSL 2 | Docker Engine inside the distro | Linux containers, no Docker Desktop licence |
| Windows + WSL 2 | Docker Desktop with WSL integration | Mixed Windows/Linux containers, GUI integration |
| Windows native | Windows containers | Windows-only images, same kernel requirement |
| macOS | Docker Desktop, Colima, Podman machine | Linux containers in a VM |

Do not run two engines against the same daemon socket. If Docker Desktop and a
native engine are both installed, `docker context ls` shows which one the CLI is
talking to.

```bash
docker context ls
docker context use default          # native engine in WSL
docker context use desktop-linux    # Docker Desktop
```

Podman is daemonless and rootless by default on Linux; the CLI is compatible
enough that `alias docker=podman` often works, but compose and build behaviour
differ. Use `podman compose` or `podman-compose` deliberately.

## Images and Dockerfiles

An image is an ordered set of layers; each `RUN`, `COPY` and `ADD` creates one.
Order instructions from least to most frequently changing so the cache survives
source edits. A multi-stage build keeps the compiler out of the runtime image.

```dockerfile
# syntax=docker/dockerfile:1
FROM rust:1-slim AS build
WORKDIR /src
COPY Cargo.toml Cargo.lock ./
RUN mkdir src && echo 'fn main() {}' > src/main.rs \
    && cargo build --release
COPY . .
RUN cargo build --release

FROM debian:stable-slim
RUN useradd --system --uid 10001 --create-home app
COPY --from=build /src/target/release/app /usr/local/bin/app
USER 10001
EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/app"]
```

The dummy `main.rs` build caches dependencies separately from the source. It is
a cache optimisation, not a correctness requirement; `COPY . .` invalidates the
second build when any source file changes.

```bash
docker build -t example/app:dev .
docker run --rm -p 127.0.0.1:8080:8080 example/app:dev
docker image inspect example/app:dev --format '{{.Size}}'
```

Publish only to loopback during development (`127.0.0.1:8080:8080`), not to every
interface. Use a `.dockerignore` containing `.git`, `target`, `node_modules`,
build outputs and secrets; a large build context is slow and can leak files into
the image.

For Go, Rust and C, a static or musl-linked binary can run in `scratch` or
`distroless`, which removes the shell and package manager from the attack
surface. For interpreted languages, install production dependencies only
(`npm ci --omit=dev`, `pip install --no-cache-dir -r requirements.txt`) and run
as a non-root user.

## Running and composing services

Compose describes a local multi-service environment. Use health checks so
dependent services wait for readiness rather than for a fixed sleep.

```yaml
# compose.yaml
services:
  api:
    build: .
    ports:
      - "127.0.0.1:8080:8080"
    environment:
      DATABASE_URL: postgres://app:app@db:5432/app
    depends_on:
      db:
        condition: service_healthy

  db:
    image: postgres:17-alpine
    environment:
      POSTGRES_USER: app
      POSTGRES_PASSWORD: app
      POSTGRES_DB: app
    volumes:
      - db-data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U app"]
      interval: 5s
      timeout: 3s
      retries: 10

volumes:
  db-data:
```

```bash
docker compose up --build -d
docker compose logs -f api
docker compose exec api sh
docker compose down            # keeps named volumes
docker compose down -v         # deletes volumes: destructive
```

`localhost` inside a container is the container, not the host. Use the service
name (`db`) on the compose network, or `host.docker.internal` where the engine
provides it. On Linux, `--network host` removes isolation and is usually the
wrong fix for a name-resolution problem.

## Volumes, users and permissions

Container processes run as a UID. If that UID does not match the owner of a bind
mount, writes fail or create root-owned files on the host. The fix is to run as
the host user, not to `chmod 777`.

```bash
docker run --rm -it \
  --user "$(id -u):$(id -g)" \
  -v "$PWD":/src -w /src \
  node:lts-alpine sh

podman run --rm -it --userns=keep-id \
  -v "$PWD":/src:Z -w /src \
  node:lts-alpine sh
```

`:Z` relabels the bind mount for SELinux (Fedora, recent openSUSE). On a
non-SELinux host it is unnecessary; on an SELinux host, omitting it produces
permission denied even with correct Unix modes.

Use named volumes for database state and bind mounts for source. A named volume
is initialised from the image with the image's ownership; a bind mount is not.
When an image writes as root into a bind mount, `COPY --chown` in the image and
`--user` at runtime are the portable fixes.

## Multi-arch builds and devcontainers

Multi-arch images let an `amd64` CI runner publish an `arm64` image for Apple
Silicon or ARM servers.

```bash
docker buildx create --name multiarch --use
docker buildx build \
  --platform linux/amd64,linux/arm64 \
  -t registry.example.com/app:1.4.0 --push .
```

Emulation requires binfmt handlers; Docker Desktop provides them. On a Linux
host, install them explicitly (the privileged container is a one-time host
setup, not part of the application):

```bash
docker run --privileged --rm tonistiigi/binfmt --install all
```

Cross-built images are slower under emulation. Do not benchmark them; build
native images when performance matters.

A devcontainer describes the development environment as code, so every
contributor gets the same toolchain:

```json
{
  "name": "example",
  "image": "mcr.microsoft.com/devcontainers/base:debian",
  "features": {
    "ghcr.io/devcontainers/features/rust:1": {}
  },
  "postCreateCommand": "cargo fetch",
  "forwardPorts": [8080],
  "remoteUser": "vscode"
}
```

Open the folder in a container-capable editor, or run
`devcontainer up --workspace-folder .` with the reference CLI. The configuration
is portable across machines; the image tag still needs pinning for
reproducibility.

## Container security

Containers are isolation, not a security boundary by default. A privileged
container is effectively root on the host.

Baseline for a service container:

```bash
docker run --rm \
  --read-only --tmpfs /tmp \
  --cap-drop=ALL \
  --security-opt no-new-privileges \
  --memory=512m --cpus=1.5 \
  --user 10001:10001 \
  -p 127.0.0.1:8080:8080 \
  example/app:dev
```

- Run rootless (Podman, or Docker rootless mode) where possible.
- Drop capabilities; add back only what is needed (`--cap-add NET_BIND_SERVICE`
  rather than running as root to bind port 80).
- Never mount the Docker socket into a container that serves untrusted input;
  it grants control of the host engine.
- Pin base images by digest in production, not by a floating tag.
- Scan images (`trivy image example/app:dev`) and sign them (`cosign sign`) if
  you distribute them.
- Keep secrets out of images and build args; inject at runtime from a secret
  store or environment.
- Set `--pids-limit` for services that fork; a fork bomb otherwise exhausts the
  host.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| File watching misses changes under WSL | Project on `/mnt/c`, inotify not delivered reliably | Move the project into the Linux filesystem |
| `npm install` takes minutes in WSL | Same cross-filesystem penalty | Clone to `~/src`, not `/mnt/c` |
| `systemctl` says "System has not been booted with systemd" | systemd disabled in WSL | Set `[boot] systemd=true` in `/etc/wsl.conf`, then `wsl --shutdown` |
| GUI app cannot open display | WSLg missing or `DISPLAY` unset | Check `wsl --version`; run `xeyes`; update WSL |
| Windows cannot reach a WSL server | Bound to `127.0.0.1` inside WSL, or firewall/NAT | Bind `0.0.0.0` (carefully), check localhost forwarding or mirrored networking |
| Container writes root-owned files | UID mismatch on bind mount | Run with `--user "$(id -u):$(id -g)"`; fix image ownership |
| `permission denied` on bind mount with SELinux | Missing relabel | Add `:Z` to the volume, or a proper policy |
| `docker` talks to the wrong engine | Multiple contexts | `docker context ls`; select the intended context |
| Build is slow every time | Cache invalidated by early `COPY . .` | Copy manifests first, install deps, then copy source |
| Image is hundreds of MB | Build tools in the runtime stage | Multi-stage build; use slim/distroless runtime |
| `exec format error` on ARM | Image built for another architecture | Build multi-arch or use the matching platform |
| Compose service cannot reach `localhost:5432` | `localhost` is the container itself | Use the service name `db` on the compose network |

## Verification

```bash
# WSL
wsl --status
wsl --list --verbose
systemctl is-system-running
df -h / /mnt/c
wslpath -w "$PWD"

# Containers
docker version
docker context show
docker run --rm hello-world
docker inspect --format '{{.Config.User}} {{.Config.WorkingDir}}' example/app:dev
docker stats --no-stream
```

A container is verified when the image starts as the intended user, the service
answers on the published port from the host, the health check reports healthy,
and it stops cleanly on `SIGTERM`. A successful `docker build` proves only that
the layers were created.

## Sources

- WSL documentation: <https://learn.microsoft.com/en-us/windows/wsl/>,
  including `wsl.conf` and `.wslconfig` reference pages.
- Docker documentation: <https://docs.docker.com/>; Compose:
  <https://docs.docker.com/compose/>; Buildx:
  <https://docs.docker.com/build/building/multi-platform/>.
- Podman documentation: <https://podman.io/docs>; rootless:
  <https://github.com/containers/podman/blob/main/docs/tutorials/rootless_tutorial.md>.
- Development containers: <https://containers.dev/> and the specification at
  <https://containers.dev/implementors/spec/>.
- cgroup v2: <https://docs.kernel.org/admin-guide/cgroup-v2.html>.

## Related

- `references/platforms/windows/windows.md` — Windows services, permissions and
  the host side of WSL.
- `references/platforms/linux/linux.md` — namespaces, cgroups and the system
  model containers rely on.
- `references/engineering/deployment/ci-cd-and-release.md` — using the same container images
  in CI and production.
- `references/engineering/security/quality-security.md` — threat modelling, secret handling and
  supply-chain checks for images.
