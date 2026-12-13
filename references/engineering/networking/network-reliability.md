---
title: "Network reliability: load balancing, real partitions, latency and loss, retries, breakers, limits and HTTP/2-3"
topic: "engineering/networking/network-reliability"
scope: "How to distinguish a dead backend, a link partition, a slow proxy and an exhausted client pool; how retries, backoff, circuit breakers, token buckets and timeouts interact; and what a single-host container network can and cannot prove about real networks"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://www.haproxy.org/download/3.2/doc/configuration.txt
  - https://github.com/Shopify/toxiproxy
  - https://www.rfc-editor.org/rfc/rfc9113
  - https://www.rfc-editor.org/rfc/rfc9114
  - https://caddyserver.com/docs/
  - https://coredns.io/manual/toc/
  - https://man7.org/linux/man-pages/man8/tc-netem.8.html
  - https://aws.amazon.com/builders-library/timeouts-retries-and-backoff-with-jitter/
related:
  - references/engineering/operations/scale-index.md
  - references/engineering/operations/reliability-engineering.md
  - references/engineering/operations/observability-and-incidents.md
  - references/application-types/backend-services/apis-and-networking.md
  - references/application-types/backend-services/distributed-systems.md
  - references/engineering/security/pki-tls-lifecycle.md
---

# Network reliability

"The service is down" is four different failures: the process is dead, the link
is gone, the path is slow, or the client has run out of sockets. Each has a
different signal and a different remedy. Adding a retry helps one and makes
another worse.

`labs/network-partition-recovery` ran twelve scenarios against eleven
containers: three HTTP backends behind HAProxy, a real Docker bridge unlink, a
toxiproxy hop with latency and timeout toxics, a client with `NET_ADMIN` and
kernel packet loss, a CoreDNS resolver, three Caddy TLS listeners and a
single-slot backlog server. A full run took 46.4 s on one host.

## Workflow

### 1. Instrument the layers before injecting anything

The order that localises a fault:

```text
DNS ──► TCP connect ──► TLS handshake ──► HTTP status ──► application latency
```

```bash
dig +short app.internal @127.0.0.11
ss -tan state established '( sport = :18080 )'
openssl s_client -connect 127.0.0.1:19444 -servername app.internal -brief
curl -sS -o /dev/null -w '%{http_code} %{time_connect} %{time_appconnect} %{time_total}\n' \
  https://app.internal:19443/health
```

A TCP connect that succeeds while HTTP hangs is not a dead backend; it is a
process that is listening but not serving. A DNS failure looks like a connect
failure to an application that does not log the resolver error.

### 2. Put a load balancer in front and prove it balances

```haproxy
global
  stats socket /var/run/haproxy.sock mode 660 level admin

defaults
  mode http
  timeout connect 1s
  timeout client  5s
  timeout server  5s
  retries 2

frontend http
  bind :18080
  default_backend apps

backend apps
  balance roundrobin
  option httpchk GET /health
  default-server inter 500ms fall 2 rise 2
  server app1 app1:8080 check
  server app2 app2:8080 check
  server app3 app3:8080 check
```

`inter 500ms fall 2` means a dead backend is marked DOWN after roughly one
second of failed checks, not after one failed request. The lab observed
1,716 ms to DOWN and zero client errors because the remaining two backends
absorbed the traffic. Round-robin over 30 requests split 10/10/10.

The HAProxy stats socket and CSV endpoint are the evidence source:

```bash
echo 'show stat' | socat stdio /var/run/haproxy.sock | cut -d, -f1,2,18
curl -s http://127.0.0.1:18404/;csv
```

### 3. Separate a stopped backend from a partitioned link

Stopping a container removes the listener. A partition leaves the process
running but unreachable. They look similar at the client and different at the
balancer.

```bash
docker stop p10net-app1
docker network disconnect p10net_frontend p10net-app2
docker network connect p10net_frontend p10net-app2
```

`docker network disconnect` removes the veth peer from the bridge. The
container keeps its network namespace and process, but no packet reaches it.
That is a genuine link-level isolation at the container boundary, not a proxy
rule. It is still not a switch, route or physical-media failure.

The lab proves detection and recovery:

```text
p10_net_partition=ok method=docker-network-disconnect detected=yes errors=0 detection_ms=1817 recovery_ms=404
```

Measured: 1,817 ms to detect, 404 ms to recover after reconnect, zero client
errors with three backends and two still healthy.

### 4. Inject latency and loss where they actually occur

toxiproxy is a real TCP proxy. Its toxics change the stream, not the
application:

```bash
toxiproxy-cli create app1-proxy -l 0.0.0.0:19001 -u app1:8080
toxiproxy-cli toxic add app1-proxy -t latency -a latency=200
toxiproxy-cli toxic add app1-proxy -t timeout -a timeout=1000
```

Kernel loss needs `NET_ADMIN` in the client namespace and `tc`:

```bash
tc qdisc add dev eth0 root netem loss 30%
```

The lab measured a p50 delta of 201 ms and a p95 delta of 210 ms for a 200 ms
toxic, and 20/20 requests eventually succeeded after 34 attempts with 9 retries
under 30% loss. Those deltas show the toxic is on the path; they are not a
latency SLA.

Label the instrument. A proxy toxic is a proxy toxic. A `tc netem` rule on one
client's egress is not a congested WAN, and neither is a switch failure.

### 5. Make retries bounded, jittered and budgeted

Fixed retries synchronise clients into a storm. Exponential backoff with full
jitter spreads them:

```text
delay = random(0, min(cap, base * 2^attempt))
```

The lab counts attempts for the same workload under both policies:

| Policy | Attempts | Relative |
| --- | --- | --- |
| Fixed 100 ms, 5 retries | 124 | baseline |
| Exponential + full jitter | 18 | 85% fewer |

Fewer attempts is the point, not faster success. A retry storm turns a brief
brownout into a sustained overload because every client amplifies the failure.
Cap total attempts, cap total elapsed time, and retry only idempotent operations
or operations carrying an idempotency key.

The timeout hierarchy must be consistent:

```text
client deadline  >  load-balancer timeout  >  service timeout  >  dependency timeout
```

If the client gives up first, the work continues invisibly. If the dependency
timeout is longer than the caller's, the caller's thread is occupied by work
whose result nobody will read.

### 6. Break the circuit instead of queueing

A circuit breaker has three states:

- **closed**: calls pass; count failures.
- **open**: calls fail immediately for a cooldown; no dependency load.
- **half-open**: a limited probe decides whether to close.

```python
if breaker.state == "open":
    raise FastFail("dependency open")
try:
    result = call_dependency(timeout=0.5)
except TimeoutError:
    breaker.record_failure()
```

The lab observes the open state, a 0.0 ms fast failure, and recovery through
half-open. Fast failure is a feature: it frees the caller's threads and gives
the dependency room to recover. A breaker that never half-opens is an outage
you chose.

### 7. Rate-limit with a token bucket

A token bucket allows bursts up to the bucket size and a sustained rate equal to
the refill rate:

```text
tokens = min(capacity, tokens + rate * elapsed)
if tokens >= cost: tokens -= cost; allow
else: reject with 429 and Retry-After
```

The lab admits 20 and rejects 20 with HTTP 429. Rate limiting at the edge
protects the service; rate limiting inside the service protects a dependency.
Both need a per-tenant key, or one noisy client consumes the whole bucket.

### 8. Exhaust connections on purpose

A server with `backlog=1` and one worker stalls under concurrent connects:

```bash
python3 -m http.server 19080 --bind 0.0.0.0   # not the lab server; illustration
ss -lnt '( sport = :19080 )'
```

The lab drove 80 failures against a deliberately tiny backlog, then recovered
after restarting the process. Connection exhaustion is usually a pool or file
descriptor limit, not a network fault:

```bash
ulimit -n
ss -s
cat /proc/sys/net/core/somaxconn
```

Client pools need a maximum size, a connect timeout and an idle timeout. An
unbounded pool moves the exhaustion to the server.

### 9. Test DNS failure and TLS outcomes separately

DNS:

```bash
docker stop p10net-dns
getent hosts app.internal
docker start p10net-dns
```

The lab detects resolution failure and restores it. A resolver outage is not a
backend outage; cached answers and negative caching change the blast radius.

TLS needs three listeners sharing one CA so the comparison is meaningful:

| Listener | Certificate | Expected |
| --- | --- | --- |
| 19444 | valid for `app.internal` | accepted |
| 19445 | valid for another name | hostname verification fails |
| 19446 | expired | validity check fails |

```text
p10_net_tls=ok valid=yes bad_host=rejected expired=rejected
```

A client that disables verification turns all three into "success" and proves
nothing. The lab's CA is disposable and local; no external CA, OCSP or rotation
is involved.

### 10. Verify HTTP/2 and HTTP/3 as negotiated protocols

```bash
curl -sS --http2 -o /dev/null -w '%{http_version}\n' https://127.0.0.1:19443/
curl -sS --http3-only -o /dev/null -w '%{http_version}\n' https://127.0.0.1:19443/
```

The lab records `alpn=h2` and `alpn=h3` only when curl reports those versions.
HTTP/3 runs over QUIC/UDP; a TCP-only port mapping silently disables it. A
server advertising `Alt-Svc: h3` without a working UDP path is worse than no
advertisement, because clients try and fall back with delay.

## Failure modes

| Symptom | Mechanism | Detection | Mitigation |
| --- | --- | --- | --- |
| 502 from the balancer | Backend dead or failing health check | HAProxy stats, backend logs | Health check interval/fall, keep capacity for N-1 |
| Requests hang, TCP connects | Process listening but event loop blocked | `time_connect` small, `time_total` large | Timeouts, worker isolation, load shedding |
| Errors only from one client | Client-side DNS, proxy or egress loss | Compare clients, `tc` counters, resolver logs | Fix the path, not the service |
| Retry storm after a blip | Synchronised fixed retries | Attempt counts, QPS spike after errors | Exponential backoff + jitter, retry budget |
| Breaker never closes | Half-open probe still failing | Breaker state metric | Correct probe, dependency health, manual reset policy |
| 429s for one tenant | Global token bucket | Per-key rejection metrics | Per-tenant buckets, quotas, `Retry-After` |
| Connection refused under load | Backlog or fd exhaustion | `ss -s`, `nstat`, accept queue overflow | Raise backlog/fds, bound pools, add capacity |
| TLS works in tests, fails in prod | Hostname mismatch or expired chain | `openssl s_client`, certificate expiry alerts | Automated rotation, verification on, correct SNI |
| HTTP/3 silently falls back | UDP blocked | `curl --http3-only` fails, Alt-Svc ignored | Open UDP, or stop advertising h3 |
| Partition looks like a crash | Link removed, process alive | Balancer sees timeouts; process metrics alive | Distinguish liveness from reachability; design for partial reachability |

## Validation

Recorded by `labs/network-partition-recovery` (one run, 46.4 s):

| Scenario | Observation |
| --- | --- |
| Stack | 11 containers, 3 backends, HAProxy 3.2, toxiproxy 2.12.0 |
| Balancing | 30 requests, 10/10/10 |
| Backend stop | 1,716 ms to DOWN, 0 client errors, rejoined |
| Bridge partition | 1,817 ms detect, 404 ms recover, 0 errors |
| 200 ms latency toxic | p50 +200 ms, p95 +201 ms |
| 30% packet loss | 20/20 succeeded after 34 attempts, 9 retried |
| Retry storm | 134 fixed attempts vs 18 jittered (87% fewer) |
| Circuit breaker | opened, 0.0 ms fast fail, half-open recovered |
| Rate limit | 20 accepted, 20 rejected with 429 |
| Connection exhaustion | 80 failed at backlog 1, recovered after restart |
| DNS | resolver stop detected, resolution restored |
| TLS | valid accepted, wrong host and expired rejected |
| HTTP/2, HTTP/3 | `h2` and `h3` negotiated |
| Cleanup | containers and networks removed |

What this does not prove:

- **Physical network failure.** A bridge unlink is one container's link, not a
  switch, route, BGP or WAN failure. There is no IPv6 or DNSSEC.
- **Proxy realism.** Circuit breaking and retries are controlled client logic in
  the harness, not a service mesh or sidecar.
- **Packet loss scope.** Loss is applied to one client's egress interface with
  `netem`, not to a congested link carrying all traffic.
- **TLS production chain.** The CA and leaves are disposable; no external CA,
  OCSP, CT or rotation.
- **Throughput and soak.** No requests-per-second benchmark, long soak or
  high-connection-count profile.
- **Image provenance.** Images are tag-pinned, not digest-pinned.
- **Multi-host or Kubernetes.** Everything runs on one amd64 Linux host.

## Sources and related pages

- HAProxy configuration manual:
  <https://www.haproxy.org/download/3.2/doc/configuration.txt>.
- toxiproxy: <https://github.com/Shopify/toxiproxy>.
- HTTP/2: <https://www.rfc-editor.org/rfc/rfc9113>.
- HTTP/3: <https://www.rfc-editor.org/rfc/rfc9114>.
- Caddy documentation: <https://caddyserver.com/docs/>.
- CoreDNS manual: <https://coredns.io/manual/toc/>.
- `tc-netem(8)`:
  <https://man7.org/linux/man-pages/man8/tc-netem.8.html>.
- Timeouts, retries and backoff with jitter:
  <https://aws.amazon.com/builders-library/timeouts-retries-and-backoff-with-jitter/>.
- API and networking fundamentals:
  `references/application-types/backend-services/apis-and-networking.md`.
- Distributed systems background:
  `references/application-types/backend-services/distributed-systems.md`.
- PKI lifecycle:
  [../linux-infrastructure/pki-tls-lifecycle.md](../security/pki-tls-lifecycle.md).
- Incidents and SLOs: [observability-and-incidents.md](../operations/observability-and-incidents.md).
- Reliability engineering: [reliability-engineering.md](../operations/reliability-engineering.md).
- Scale map: [index.md](../operations/scale-index.md).
