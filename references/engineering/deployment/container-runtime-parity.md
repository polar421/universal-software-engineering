---
title: "Docker and Podman parity: images, OCI transfer, cgroups, networking, registries, signing and Compose"
topic: "engineering/deployment/container-runtime-parity"
scope: "What actually differs between rootful Docker and rootless Podman for reproducible builds, OCI archives, limits, healthchecks, volumes, bridge DNS, registry digests, cosign signing and Compose, with the observed differences from one host"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.docker.com/build/
  - https://docs.docker.com/engine/security/rootless/
  - https://docs.podman.io/
  - https://github.com/opencontainers/image-spec
  - https://compose-spec.io/
  - https://docs.sigstore.dev/cosign/overview/
  - https://docs.kernel.org/admin-guide/cgroup-v2.html
related:
  - references/platforms/linux/production-deployment-infrastructure.md
  - references/platforms/linux/production-release-operations.md
  - references/platforms/linux/production-distro-compatibility.md
  - references/platforms/linux/linux-first-linux-native-testing.md
  - references/platforms/linux/infrastructure-index.md
  - references/engineering/deployment/ci-provenance.md
---

# Docker and Podman parity

## Contents

- [Workflow](#workflow)
- [Failure modes](#failure-modes)
- [Validation](#validation)
- [Security notes](#security-notes)
- [Sources and related pages](#sources-and-related-pages)

"OCI compatible" means the image format and runtime spec are shared. It does not
mean two runtimes build the same bytes, apply limits the same way, expose the
same DNS behavior, own volumes the same way, or produce the same registry
digest. Assuming parity hides bugs that appear only when a team switches from
Docker to Podman, or from rootful to rootless.

This page is based on `labs/container-runtime-parity`: one static Go binary, one
Dockerfile, one Compose file, executed under rootful Docker 29.10.1 (legacy
builder, no buildx) and rootless Podman 6.2.1 (systemd cgroup manager, netavark)
on one cgroup v2 host.

## Workflow

### 1. Make the workload explain as little as possible

The lab image is `FROM scratch` plus a single static Go file. There is no base
distribution, package manager, shell or init. If Docker and Podman differ, the
difference belongs to the runtime, not to a base layer.

The binary also implements the probes (`limits`, `secret`, `write-test`, `stat`,
`client`), so the test does not need a shell inside the image. That is a useful
pattern for parity tests: put observation in the application, not in a debug
container.

### 2. Compare builds at three levels

Two no-cache builds per runtime, then across runtimes:

```bash
docker build --no-cache -t labapp:docker-a .
docker build --no-cache -t labapp:docker-b .
podman build --no-cache --format docker -t labapp:podman-a .
podman build --no-cache --format docker -t labapp:podman-b .
```

Compare:

- **image ID** (config digest + manifest),
- **layer digest** (the filesystem content),
- **config `created` timestamp** and history.

Observed:

```text
docker_repeat=different docker_layer_repeat=same
podman_repeat=same podman_layer_repeat=same
cross_runtime_layer=same cross_runtime_image=different
```

Docker's legacy builder stamps the current time into the config `created`
field even when `SOURCE_DATE_EPOCH` is set, so the image ID changes while the
layer stays identical. Podman with `SOURCE_DATE_EPOCH`, `--format docker` and a
single-file `COPY` produces the same image ID and layer twice.

The lesson is not "Podman is reproducible and Docker is not." It is that
reproducibility depends on the builder, the config timestamp and the file
metadata. A Docker host with buildx may behave differently; the lab records the
legacy builder because that is what this host has.

### 3. Move the image as an OCI archive

A tag is not a portable artifact. Export and import:

```bash
docker save labapp:docker-export -o docker.tar
podman load -i docker.tar
podman save --format oci-archive labapp:podman-export -o podman.tar
docker load -i podman.tar
```

Observed:

```text
archive_media=application/vnd.oci.image.manifest.v1+json both_runtimes=oci
docker_archive_to_podman=ok version=1.0.0
oci_archive_to_docker=ok version=1.0.0
cross_runtime_image=different
```

Both runtimes accepted the other's archive and ran the imported image. The image
IDs still differ because the config differs. If a release process pins an image
ID, a cross-runtime transfer is not a no-op; pin the manifest digest and the
media type instead.

### 4. Apply constraints and inspect the real cgroup values

Run the same container with a read-only rootfs, a named volume, an env-file
secret, a 64 MiB memory limit, 0.5 CPU and a healthcheck:

```bash
docker run -d --name labapp-docker \
  --read-only --tmpfs /tmp \
  --mount type=volume,src=labdata,dst=/data \
  --env-file secret.env \
  --memory 64m --cpus 0.5 \
  --health-cmd '/labapp health' --health-interval 2s \
  labapp:1.0.0 serve
```

Read the limits from inside, not from the run flags:

```text
docker_limits=cgroup=v2 memory_max=67108864 cpu_max=50000 100000
podman_limits=cgroup=v2 memory_max=67108864 cpu_max=50000 100000
```

Both applied the same cgroup v2 values. The healthcheck reached `healthy` in
both. The rootfs was read-only; the named volume remained writable.

The important part is the observation: `--memory` is a request, and
`memory.max` is the result. A runtime can accept a flag and not enforce it (for
example, without cgroup delegation under rootless Podman), so the test must read
the cgroup file.

### 5. Compare volume and bind-mount ownership

Rootful Docker and rootless Podman map container root differently:

```text
docker_volume_owner=0:0 docker_uid_map=0:0:1
podman_volume_host_owner=1000:1000 podman_uid_map=0:1000:1
docker_bind_host_owner=0:0
podman_bind_host_owner=1000:1000
```

A bind mount written by container root is host-root-owned under rootful Docker
and host-user-owned under rootless Podman. This is a real deployment difference:
a file created by the container may be readable by one host user and not
another, and a backup job running as a non-root host user may fail on Docker but
succeed on Podman (or vice versa).

Do not "fix" this by running Podman rootful unless the deployment requires it;
record the ownership and design the volume permissions for the target runtime.

### 6. Test bridge DNS by name

Create a user-defined network, start a dependency container and an app
container, and resolve the dependency by name:

```text
docker_network=driver:bridge subnet:172.19.0.0/16
podman_network=driver:bridge subnet:10.89.0.0/24
dns=name-resolution-ok both-runtimes
client_status=200
```

Both resolved `dependency:8080`. The subnets differ, which matters if a firewall
rule or a hard-coded address assumes one. Use names, not IPs, in configuration.

### 7. Push, pull by digest and roll back

A local registry on loopback is enough to test the distribution API:

```bash
docker run -d -p 127.0.0.1:5000:5000 --name labregistry registry:2
docker tag labapp:1.0.0 127.0.0.1:5000/labapp:1.0.0
docker push 127.0.0.1:5000/labapp:1.0.0
podman push 127.0.0.1:5000/labapp:1.0.0
```

Observed:

```text
registry=ok endpoint=127.0.0.1:5000
registry_parity=ok digest_match=no dual_media_push=yes
cross_pull=ok podman_from_docker=version=1.0.0 docker_from_podman=version=1.0.0
rollback=2.0.0->1.0.0 pinned_by=digest
```

The digests differ because the manifest media type and config differ. Podman
exposes both OCI and Docker manifest views under one tag; Docker requests one
view. A digest recorded from one tool may not resolve for a consumer using the
other `Accept` header. Pin the digest **and** the media type, or publish an OCI
index that includes both.

### 8. Sign the digest, not the tag

```bash
cosign generate-key-pair
cosign sign --key cosign.key --tlog-upload=false 127.0.0.1:5000/labapp@sha256:...
cosign verify --key cosign.pub --insecure-ignore-tlog 127.0.0.1:5000/labapp@sha256:...
```

Observed:

```text
signing=ok tool=cosign-3.1.6
signing_verification=ok unsigned_digest=rejected wrong_key=rejected
private_key=not-printed key_mode=0600
```

An unsigned digest and a signature from a different key both failed. That
proves the verification path, not a trust policy: there is no Fulcio identity,
Rekor transparency log, admission controller or registry authentication. A tag
can still move; the signature binds the digest.

### 9. Compare Compose, including the provider

```bash
docker compose -f compose.yaml up -d
podman-compose -f compose.yaml up -d
```

Observed:

```text
compose_docker=ok provider=docker-compose health=healthy names=labparity-app-1,labparity-dependency-1 volume_owner=0:0
compose_podman=ok provider=podman-compose-1.5.0 health=healthy names=labparity-podman_app_1,labparity-podman_dependency_1 volume_owner=1000:1000
naming=different volume_owner=different
```

On this host, `podman compose` delegates to the external `docker-compose`
provider and would target Docker unless `DOCKER_HOST` is redirected. The lab
uses pinned `podman-compose` 1.5.0 so the test actually runs Podman. That is a
critical distinction: a "Podman Compose" test that silently uses Docker is not a
parity test.

Container naming and volume ownership differ. `depends_on` health gating was not
stress-tested; do not assume identical startup ordering.

### 10. Clean up both runtimes

```bash
docker rm -f labregistry labapp-docker dependency
podman rm -f labregistry labapp-docker dependency
docker network rm labnet; podman network rm labnet
docker volume rm labdata; podman volume rm labdata
```

Observed `cleanup=ok docker_left=0 podman_left=0 keys=removed secret_file=removed`.
A parity lab that leaves a rootless volume behind can make the next run observe
stale data.

## Failure modes

| Symptom | Likely cause | Diagnosis |
| --- | --- | --- |
| Docker image ID changes every build | legacy builder timestamps config | compare layer digest; use buildx or accept layer-only reproducibility |
| Podman cannot pull Docker digest | media type/Accept mismatch | query manifest with both Accept headers; pin media type |
| Rootless Podman ignores memory limit | cgroup delegation missing | read `memory.max`, check `podman info` cgroup manager |
| Volume files owned by wrong host user | rootful vs rootless UID mapping | compare `uid_map` and host ownership |
| `podman compose` runs Docker | external provider delegates to docker-compose | set `DOCKER_HOST` or use `podman-compose` |
| Healthcheck never becomes healthy | no health command, wrong interval, app not ready | inspect `.State.Health`, run the probe manually |
| DNS name fails | wrong network, container not attached | `podman network inspect`, `getent hosts dependency` |
| Secret visible in `inspect` | env-file variables are inspectable | use a file/secret mount, not an env var, for production |
| Registry 404 on HEAD | missing/incorrect `Accept` header | request both OCI and Docker media types |

## Validation

The lab's nine steps assert:

1. unit helpers (digest shortening, OCI media parsing, image/Compose contracts);
2. two builds per runtime with layer and image comparisons;
3. OCI archive exchange in both directions and execution;
4. read-only rootfs, volume, secret, memory/CPU limits and healthcheck;
5. bridge DNS by container name;
6. registry push/pull by digest and a digest-pinned rollback;
7. cosign sign/verify with unsigned and wrong-key rejection;
8. the same Compose file under both providers;
9. cleanup with zero remaining containers in both runtimes.

### What this does not prove

- **General build reproducibility.** The image has no `RUN` step. Package
  installs, network fetches, multi-stage builds and timestamps created inside a
  layer were not tested.
- **Docker buildx behavior.** Docker 29 here uses the legacy builder; a
  buildx-equipped host may produce different image IDs.
- **Rootless Docker or rootful Podman.** Only rootful Docker and rootless Podman
  were compared. The privilege difference is part of the observed result.
- **Production registry.** The registry is HTTP on loopback with no auth, TLS,
  replication, garbage collection or retention.
- **Production signing.** cosign uses a local key with no transparency log,
  identity or admission policy.
- **Kubernetes or Swarm.** No orchestrator scheduling, rollout or disruption
  budget was tested.
- **Multi-arch, Windows or macOS.** One `linux/amd64` image on one host.
- **Performance.** No startup, throughput or image-size benchmark.

## Security notes

- Env-file secrets are visible in `inspect` under both runtimes. The lab records
  `secret_in_inspect=yes` rather than pretending otherwise. Use a secret mount
  or a secret manager for production.
- The signing key is generated under `build/cosign` with mode `0600`, never
  printed, and removed by cleanup.
- The registry is unauthenticated HTTP; never expose it beyond loopback.
- Containers run as root inside the image; rootless Podman maps that to the host
  user, rootful Docker does not. Design file ownership for the target runtime.
- No container runs privileged, mounts the Docker socket or uses host PID/network
  namespaces.

## Sources and related pages

- Docker build and rootless documentation: <https://docs.docker.com/build/>,
  <https://docs.docker.com/engine/security/rootless/>.
- Podman documentation: <https://docs.podman.io/>.
- OCI image spec: <https://github.com/opencontainers/image-spec>.
- Compose spec: <https://compose-spec.io/>.
- cosign: <https://docs.sigstore.dev/cosign/overview/>.
- cgroup v2: <https://docs.kernel.org/admin-guide/cgroup-v2.html>.
- Phase 8 deployment infrastructure:
  `references/platforms/linux/production-deployment-infrastructure.md`.
- Release operations: `references/platforms/linux/production-release-operations.md`.
- CI provenance: [ci-provenance.md](ci-provenance.md).
- Infrastructure map: [index.md](../../platforms/linux/infrastructure-index.md).
