---
title: "Linux deployment infrastructure: containers, systemd, TLS edges and rollback"
topic: "platforms/linux/production-deployment-infrastructure"
scope: "Build and operate a local Linux deployment with Docker or Podman, Compose, Nginx or Caddy, TLS, secrets, health checks, blue/green and canary traffic, rollback, resource limits, log rotation and persistent storage"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.docker.com/
  - https://podman.io/docs
  - https://docs.docker.com/compose/
  - https://nginx.org/en/docs/
  - https://caddyserver.com/docs/
  - https://systemd.io/
  - https://www.rfc-editor.org/rfc/rfc8446
  - https://sre.google/sre-book/release-engineering/
related:
  - references/engineering/production/deployment-strategies.md
  - references/engineering/production/ci-cd-platforms.md
  - references/platforms/linux/production-ci-cd-linux.md
  - references/platforms/linux/production-reliability-recovery.md
  - labs/linux-deploy-reliability/README.md
---

# Linux deployment infrastructure

A deployment is a change in which version serves traffic, with a way to observe
and reverse it. Containers make the artifact reproducible; they do not create
health, TLS, secrets management, traffic control or rollback. A Compose stack
that starts is not a production deployment. This page covers the local,
executable core that a Linux engineer can prove without a cloud account:

- building and running the application image;
- a TLS reverse proxy with a health-gated upstream;
- blue/green and canary traffic selection;
- rollback to a known-good version;
- persistent storage, resource limits, log rotation and secret injection;
- systemd supervision where containers are not the right unit.

## Workflow

1. Build an immutable image tagged with the release version and a digest. Do
   not deploy a mutable `latest` tag.
2. Define the runtime contract: port, health endpoint, readiness, environment
   variables, writable paths, secret files, CPU/memory limits and shutdown
   behaviour.
3. Start the old version and prove it serves through the edge. A direct
   container check is not an edge check.
4. Start the new version beside it. Gate promotion on health and a small
   functional probe, not just a running process.
5. Shift a bounded canary slice, compare versions and errors, then promote or
   abort.
6. Roll back by switching traffic to the old version. Keep the old image and
   configuration until the new version has survived the observation window.
7. Test a deliberately broken release. If the gate does not reject it, the
   deployment system is not safe.
8. Inspect persistence, resource limits, log rotation and secret exposure.
9. Clean up containers, networks, volumes and generated secrets; record what
   remains.

## Docker, Podman and Compose

Docker and Podman both run OCI images, but their daemon model, rootless
behaviour, networking and Compose integration differ. Compose is a local
orchestration format, not a scheduler. A single-host Compose stack has no
multi-node failover, no rolling replacement controller and no distributed
health management.

A minimal application service should be explicit:

```yaml
services:
  blue:
    image: registry.example/app:1.0.0
    read_only: true
    tmpfs: ["/tmp"]
    user: "10001:10001"
    environment:
      APP_VERSION: "1.0.0"
      APP_SECRET_FILE: /run/secrets/app_secret
    secrets: [app_secret]
    volumes:
      - app_state:/var/lib/app
    healthcheck:
      test: ["CMD", "/app", "-health"]
      interval: 2s
      timeout: 1s
      retries: 10
    restart: unless-stopped
    mem_limit: 64m
    cpus: 0.5
    logging:
      driver: json-file
      options:
        max-size: "1m"
        max-file: "3"
```

The image should run as a non-root user, use an explicit entrypoint, and exit
cleanly on `SIGTERM`. `read_only: true` plus a writable state volume is a good
default. Do not mount the Docker socket into the application.

Podman's rootless mode changes UID mapping and port binding. Test the same
Compose file with `podman compose` only if that provider is installed; otherwise
test a `podman run` smoke separately and state that Compose parity was not
proven. Do not claim Podman support from an image alone.

## Reverse proxy and TLS

Nginx or Caddy terminates TLS and selects an upstream. The certificate must
match the hostname the client uses. A self-signed certificate is fine for a
loopback lab; it is not public trust. Verify it with the CA file, not
`curl -k`:

```bash
openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj "/CN=localhost" -keyout certs/key.pem -out certs/cert.pem
curl --cacert certs/cert.pem --resolve localhost:8443:127.0.0.1 \
  https://localhost:8443/version
```

Nginx needs an `upstream` block and a `location` that proxies to it. Keep the
proxy's health check separate from the application's readiness: the proxy can
reach a port while the application returns 503. Configure timeouts, request
size limits and forwarded headers deliberately. Do not expose the application
container directly to the host if the edge is the only intended entry point.

Caddy can obtain certificates automatically, but a local lab has no public DNS.
Use its internal CA or a supplied certificate and state that public ACME was
not exercised. Do not make a production deployment depend on a certificate
authority that the user did not authorize.

## Secrets and configuration

Never bake secrets into an image, commit them, pass them on a command line that
appears in `ps`, or log them. Use an untracked environment file or a mounted
secret file with restrictive permissions. For a local lab, generate a random
secret at setup:

```bash
umask 077
openssl rand -hex 32 > .secrets/app_secret
docker compose up -d
```

Check the container sees the secret but `docker inspect` does not print its
value. Distinguish build-time configuration from runtime configuration.
Configuration changes should not require rebuilding the image; secrets should
not be in the image at all.

## Health, readiness and startup

A process being alive is not a healthy service. Define:

- **liveness**: the process is running and not deadlocked;
- **readiness**: it can serve requests, including dependencies;
- **startup**: it has completed initialization and migrations.

The health endpoint should be cheap, deterministic and independent of user
input. It must not expose secrets or internal topology. Test both healthy and
unhealthy states. A broken release should return a non-2xx status from
`/health` and be rejected by the deployment gate.

Docker healthchecks are local checks. Compose does not automatically wait for
all dependencies unless `depends_on: condition: service_healthy` is set. A
healthcheck that always returns 200 is worse than no healthcheck because it
creates false confidence.

## Blue/green and canary

Blue/green keeps two complete versions and switches the edge. Canary sends a
subset of traffic to the new version before promotion. Both require:

- two addressable backends;
- a way to change the upstream without editing the image;
- a success metric and an abort condition;
- a rollback path that does not rebuild.

A simple Nginx canary uses `split_clients`:

```nginx
split_clients "${remote_addr}${http_user_agent}" $app_backend {
    10%  green;
    *    blue;
}
```

The percentage is a routing decision, not a statistical guarantee. A bounded
sample can observe both versions but cannot prove the true ratio. Record the
sample size and observed counts. For a serious canary, use request-level
metrics, error budgets and a defined observation window; do not promote because
one request succeeded.

## Rollback

Rollback is a rehearsed operation, not a hope. Keep the old image, old
configuration, old schema compatibility and old secret version available. Test:

```text
deploy v1 -> healthy -> serve
deploy v2 -> healthy -> canary -> promote
deploy v3 -> unhealthy -> reject
rollback to v1 -> healthy -> serve
```

If the new release performed an irreversible database migration, traffic
rollback may not be enough. Use expand/contract migrations, keep the old code
compatible with the new schema, or roll forward with a fix. Document which kind
of rollback the release supports.

## systemd supervision

A non-container service can be supervised by a systemd unit. Use a dedicated
user, `WorkingDirectory`, `EnvironmentFile`, `Restart=on-failure`,
`NoNewPrivileges=yes`, `PrivateTmp=yes`, `ProtectSystem=strict` and a writable
`StateDirectory`/`RuntimeDirectory`. Validate and run it:

```bash
systemd-analyze verify ./app.service
systemd-run --user --unit=app-smoke --wait ./app --selftest
```

A transient user service proves systemd can execute the binary; it does not
prove boot ordering, an installed unit or a system service under SELinux. Test
`systemctl enable`, reboot behaviour and logs separately in a disposable VM.

## Resource limits and log rotation

Set memory/CPU limits and verify them from the runtime, not from the YAML:

```bash
docker inspect --format '{{.HostConfig.Memory}} {{.HostConfig.NanoCpus}}' app
docker inspect --format '{{.HostConfig.LogConfig.Type}} {{json .HostConfig.LogConfig.Config}}' app
```

A memory limit without an OOM policy can cause a restart loop. A log driver
without rotation can fill the disk. Test a restart, a log write and a volume
survive. For systemd, use `MemoryMax=`, `CPUQuota=`, `TasksMax=` and
`journalctl`/`logrotate` as appropriate.

## Persistent storage

State must live outside the container's writable layer. Use a named volume or a
bind mount with a documented owner and mode. Test persistence by writing,
restarting the container and reading the value. Back up the volume with the
application stopped or a database-consistent method. A bind mount of the host
root is not a storage strategy.

For databases, a volume snapshot is not a transactionally consistent backup
unless the database is quiesced or the snapshot mechanism is coordinated. Use
the database's backup tooling.

## Failure modes

| Symptom | Check | Likely cause |
| --- | --- | --- |
| Edge returns 502 | upstream DNS, port, health | wrong service name or app down |
| TLS verification fails | certificate SAN, CA, hostname | self-signed cert or wrong name |
| Canary sends no traffic to green | Nginx config reload, resolver | old config or DNS caching |
| Rollback cannot start | image/tag, volume, schema | missing artifact or incompatible state |
| App restarts constantly | logs, OOM, healthcheck | memory limit, crash, bad probe |
| Logs fill disk | `docker inspect` log config | no max-size/max-file |
| Data disappears | volume mount, UID | writable layer or permission |
| Secret visible in inspect | env vs file | secret passed as env value |

## Validation

A local deployment lab should record:

```text
edge_version=1.0.0 tls_verified=yes
canary_blue=120 canary_green=40
promoted=2.0.0 requests=8
bad_health=503 edge_version=2.0.0 gate=rejected
rollback=1.0.0 requests=8
state_before=1 state_after_restart=3 persisted=yes
limits=memory:67108864 cpus:500000000 log=json-file
secret_source=generated_env committed=no
cleanup=ok
```

The canary counts are sample observations. The TLS verification is against the
lab CA. The health gate is a script, not a Kubernetes controller. The rollback
is a traffic switch on one host, not a multi-region recovery. State those limits.

## Sources and related pages

- Docker, Podman and Compose documentation for images, services and runtime
  configuration.
- Nginx and Caddy documentation for upstreams, TLS and reload behaviour.
- systemd documentation for units, sandboxing and resource control.
- RFC 8446 for TLS 1.3; public PKI behaviour is separate from local test certs.
- Google SRE release engineering for canary and rollback concepts.
- Related: `references/engineering/production/deployment-strategies.md`,
  `references/engineering/production/ci-cd-platforms.md`,
  `references/platforms/linux/production-ci-cd-linux.md`,
  `references/platforms/linux/production-reliability-recovery.md`.
- Executed evidence: `labs/linux-deploy-reliability/README.md`.
