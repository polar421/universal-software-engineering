---
title: "Advanced networking: protocols, resilience and distributed failure"
topic: "engineering/networking/advanced-networking"
scope: "How application traffic behaves across TCP, QUIC, TLS, DNS, HTTP/2 and HTTP/3, and how to design, observe and debug systems that survive network failure"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.rfc-editor.org/rfc/rfc9110
  - https://www.rfc-editor.org/rfc/rfc9113
  - https://www.rfc-editor.org/rfc/rfc9114
  - https://www.rfc-editor.org/rfc/rfc9000
  - https://www.rfc-editor.org/rfc/rfc8446
  - https://www.rfc-editor.org/rfc/rfc8305
  - https://grpc.io/docs/guides/deadlines/
  - https://www.rfc-editor.org/rfc/rfc6455
related:
  - references/engineering/security/advanced-security.md
  - references/engineering/advanced/index.md
  - references/application-types/backend-services/apis-and-networking.md
  - references/application-types/backend-services/distributed-systems.md
---

# Advanced networking

Application networking fails in layers that the application rarely names. A
request that "hangs" may be waiting on a DNS lookup, a TCP retransmission, a TLS
handshake, a proxy's idle timeout, a full connection pool or a server that
accepted the request and then stalled. This page explains the behaviour each
layer exposes, the patterns that keep a system correct while a dependency is
failing, and the observations that separate those causes.

It assumes you can already design an API and run a service. The introductory
material lives in `references/application-types/backend-services/apis-and-networking.md`; distributed
correctness lives in `references/application-types/backend-services/distributed-systems.md`. This page is
the production view: what changes under latency, loss, concurrency and partial
failure.

## Contents

[When to use](#when-to-use-this-page) · [Request path](#the-path-of-a-request) · [Transport](#transport-behaviour) · [HTTP versions](#http-versions) · [TLS](#tls) · [DNS](#dns) · [Realtime](#realtime-transports) · [gRPC](#grpc) · [Discovery](#discovery-and-load-balancing) · [Proxies](#proxies-and-the-edge) · [Brokers](#message-brokers-and-streaming) · [Caches](#distributed-caches) · [Locks](#distributed-locks) · [Consensus](#consensus) · [Resilience](#resilience-patterns) · [Language notes](#implementation-notes-by-language) · [Observability](#observability) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

A request that "hangs" may be waiting on DNS, a TCP retransmission, a TLS
handshake, a proxy timeout, a full pool or a server that accepted and stalled.

## When to use this page

- A request path is slow, intermittent or fails only in one environment.
- You are choosing a transport, an HTTP version or a realtime mechanism.
- You are adding timeouts, retries, circuit breakers or backpressure.
- You need service discovery, load balancing or graceful draining.
- You are debugging duplicates, lost messages, stale reads or split brain.
- You are introducing a cache, broker, lock or consensus dependency.

Read `references/engineering/security/advanced-security.md` when the traffic crosses a trust
boundary, and `references/engineering/databases/databases.md` when the bottleneck is storage.

## The path of a request

```text
client
  │  DNS lookup (A/AAAA, CNAME, cache, search domains)
  ▼
socket ── TCP handshake / QUIC handshake ── TLS handshake (ALPN)
  │
  ├─ proxy / load balancer (TLS termination, routing, limits)
  │
  ├─ service instance (HTTP/1.1, HTTP/2, gRPC)
  │     ├─ connection pool ── downstream service
  │     ├─ cache / broker / database
  │     └─ handler ── response stream
  ▼
response (status, headers, body, trailers)
```

Every stage has its own timeout, buffer and failure mode. A correct timeout
budget is ordered outward-in: the client's deadline is larger than the proxy's,
which is larger than the handler's, which is larger than each downstream call.
When the order is inverted, the caller gives up while the server still works,
and the server's retry produces load for a response nobody will read.

## Transport behaviour

### TCP

TCP provides a reliable, ordered byte stream. The application sees none of the
segments, but it feels their consequences:

- **Handshake cost.** One round trip before data (plus TLS). Reusing connections
  matters more than most micro-optimisations.
- **Congestion control.** Throughput is limited by the congestion window and the
  path's round-trip time. A single lost segment can stall all streams on the
  connection until recovery.
- **Head-of-line blocking.** Bytes are delivered in order. One missing segment
  blocks later bytes even if they belong to an unrelated response.
- **Nagle and keepalive.** Small writes can wait for more data, so latency-
  sensitive protocols set `TCP_NODELAY`. Idle connections are dropped by NATs,
  firewalls and load balancers; heartbeats or TCP keepalive detect dead peers,
  neither instantly.
- **`TIME_WAIT`.** The side that closes first holds the tuple for twice the
  maximum segment lifetime. Churn exhausts ephemeral ports; pooling helps, but
  the real fix is fewer connections.
- **Reset (`RST`).** A reset is immediate and can discard buffered data. A
  reset during a request usually means the peer, a proxy or the kernel refused
  or aborted the connection, not that the application returned an error.

### UDP

UDP preserves message boundaries, not delivery, order or uniqueness. It is the
right base for latency-sensitive or multiplexed protocols (QUIC, DNS, RTP,
games) and the wrong base for anything that needs reliable ordered bytes unless
you implement the missing pieces. Application datagrams must fit the path MTU;
IP fragmentation is fragile and often filtered. Assume loss, duplication and
reordering in the design, not as an exception.

### QUIC

QUIC runs over UDP, integrates TLS 1.3, and exposes independent streams. Its
application-visible properties:

- Streams are independently flow-controlled, so loss on one stream does not
  block another.
- Connection IDs allow migration across IP address changes (useful on mobile).
- The handshake combines transport and cryptographic setup, typically one round
  trip; resumption can allow 0-RTT data.
- 0-RTT data is replayable. A server must not apply a non-idempotent operation
  from early data without its own replay defence.
- QUIC is encrypted end to end, including most transport metadata; middleboxes
  see less and some networks block UDP altogether.

## HTTP versions

| Property | HTTP/1.1 | HTTP/2 | HTTP/3 |
| --- | --- | --- | --- |
| Transport | TCP | TCP | QUIC over UDP |
| Concurrency | One request per connection (pipelining is not used in practice) | Multiplexed streams | Multiplexed streams |
| Head-of-line blocking | Yes, per connection | At the TCP layer only | Removed between streams |
| Header compression | None | HPACK | QPACK |
| Server push | No | Defined, removed by major browsers | Not applicable |
| Typical use | Simple services, proxies, legacy clients | Service-to-service, browsers | Browsers and latency-sensitive clients |
| Failure signature | Connection pool exhaustion, queueing | One loss stalls all streams | UDP blocked, CPU cost, connection migration |

HTTP semantics are the same across versions. Methods, status codes, caching and
idempotency do not change. What changes is connection behaviour: HTTP/2 needs
one connection per origin for many requests, which makes connection-level flow
control and `SETTINGS_MAX_CONCURRENT_STREAMS` operationally important. A proxy
that translates HTTP/2 to HTTP/1.1 reintroduces a pool and its limits.

Use HTTP/2 or HTTP/3 where client and server support it. Do not add HTTP/3 to
a reliable service-to-service path without measuring the UDP path; QUIC wins
most on lossy, mobile or long-RTT links. Keep HTTP/1.1 compatibility, but do
not design around pipelining.

## TLS

TLS provides confidentiality, integrity and peer authentication. The
application-visible details:

- **TLS 1.3** reduces the handshake to one round trip (0-RTT on resumption) and
  removes legacy ciphers. TLS 1.2 remains common; disable versions below 1.2.
- **Certificates** bind a name to a key. The client must verify the chain to a
  trusted root and match the hostname (or SAN). Missing intermediates are a
  common "works in the browser, fails in the client" cause.
- **SNI** carries the requested hostname in the handshake so one address can
  serve many certificates. A client that omits SNI gets the default certificate
  and often a hostname mismatch.
- **ALPN** negotiates the application protocol (`h2`, `h3`, `http/1.1`). A
  mismatch produces a connection that succeeds at TLS and fails immediately
  afterwards.
- **mTLS** authenticates both peers. It proves possession of a key, not
  authorization; map the certificate identity to a policy on the server.
- **Session resumption** trades forward secrecy for latency. 0-RTT early data is
  replayable, so require idempotency or an anti-replay mechanism.
- **Revocation** (CRL/OCSP) is unreliable. Treat short lifetimes, rotation and
  monitoring as primary controls; do not assume a revoked certificate is
  unusable everywhere.

Diagnostics:

```bash
openssl s_client -connect api.example.com:443 -servername api.example.com \
  -showcerts </dev/null
curl -v --http2 https://api.example.com/health
curl -v --http3 https://api.example.com/health   # only with a QUIC-enabled curl
```

Read the negotiated protocol, cipher, certificate chain and verification result.
A successful `openssl s_client` does not prove the application protocol works.

## DNS

DNS is a distributed, cached, hierarchy of name-to-record mappings. Application
failures that look like "the service is down" are often DNS:

- **Caching layers.** OS stub resolver, systemd-resolved or nscd, the local
  network resolver, and the authoritative server each cache for a TTL. Lowering
  a record's TTL does not retroactively shorten caches that already hold it.
- **Negative caching.** "No such record" is cached too, governed by the SOA
  minimum. A record created after a failed lookup may remain invisible.
- **Multiple addresses.** `A` and `AAAA` records return sets. Happy Eyeballs
  (RFC 8305) races IPv6 and IPv4 with a short head start; a broken IPv6 path
  without that logic produces multi-second stalls.
- **Search domains and SRV.** A bare hostname may be tried with several
  suffixes, multiplying lookups; use fully qualified names in service config.
  SRV records carry host and port, but many client libraries ignore them.
- **Split horizon** returns different answers inside and outside a network.
  A record that works on a laptop may be wrong inside the cluster.
- **DNS over HTTPS/TLS** changes the transport, not the trust model; the
  resolver still sees the names unless the query is encrypted end to end.

```bash
dig +short api.example.com A
dig +short api.example.com AAAA
dig +trace api.example.com
resolvectl query api.example.com       # systemd-resolved hosts
getent hosts api.example.com           # what the C library actually returns
```

`getent` is the important check: it uses the same NSS path as most applications,
including `/etc/hosts` and search domains.

## Realtime transports

| Need | Mechanism | Cost | Avoid when |
| --- | --- | --- | --- |
| Server-to-client notifications | Server-Sent Events | One long HTTP response; reconnect built in | You need low-latency client-to-server messages |
| Bidirectional low-latency | WebSocket | Connection state, heartbeats, reconnect, sticky routing or pub/sub | A request/response API is sufficient |
| Peer-to-peer audio/video/data | WebRTC | Signalling, ICE, STUN/TURN, NAT traversal, codec negotiation | You control both ends and can use a server relay |
| Request/response with streaming | gRPC streaming or HTTP streaming | Proxy support, buffering, timeouts | Intermediaries cannot pass trailers or long-lived streams |

**WebSockets** upgrade an HTTP connection, then exchange frames. The
application owns heartbeat, reconnect with backoff, resume tokens, ordering and
authorization expiry: a token valid at handshake may expire while the socket
stays open. Fan-out across replicas needs shared pub/sub or sticky routing.

**WebRTC** separates signalling (your application) from media (DTLS-SRTP) and
data (SCTP). ICE gathers candidates, STUN discovers the public address and TURN
relays when direct connectivity fails. Budget for TURN: a significant fraction
of real networks cannot connect peer to peer. Signalling is an authenticated
API like any other.

## gRPC

gRPC maps typed methods onto HTTP/2 streams with protobuf payloads. The
production details that cause incidents:

- **Deadlines** propagate as a header. Set one on every call; a server that
  ignores the deadline continues work whose response is discarded. Deadlines
  are absolute times, so clock skew between services matters.
- **Streaming** comes in unary, server-streaming, client-streaming and
  bidirectional forms. Long-lived streams need keepalive, flow control and a
  reconnect strategy; they are not a substitute for a queue.
- **Status codes** are part of the contract: `INVALID_ARGUMENT` (3),
  `DEADLINE_EXCEEDED` (4), `NOT_FOUND` (5), `RESOURCE_EXHAUSTED` (8),
  `UNAVAILABLE` (14). Do not collapse everything into `UNKNOWN`.
- **Message size** limits are enforced by both client and server. Large payloads
  belong in object storage with a reference, not in a message.
- **Load balancing** happens per connection by default. A long-lived gRPC
  connection pins one backend unless the client, proxy or mesh rebalances.
- **Retries** are configurable but dangerous without idempotency; a retry policy
  in the service config can multiply load during an outage.

## Discovery and load balancing

Discovery answers "who is eligible?"; load balancing answers "which one now?".
They fail in different ways.

| Model | Membership owner | Selection | Failure to watch |
| --- | --- | --- | --- |
| DNS + load balancer | Load balancer | L4 or L7 algorithm | TTL and health-check lag |
| Client-side registry | Registry/watch | Client policy | Registry outage, stale cache |
| Service mesh | Sidecar/control plane | Mesh policy | New failure domain, mTLS config |
| Static seeds | Configuration | Client | Manual change, no failover |

Rules that prevent most incidents:

- Separate liveness from readiness. Route only to instances that can serve the
  dependency path the request needs.
- Deregister or fail readiness before shutdown, then drain. A process that exits
  while still advertised is a planned outage.
- Keep a last-known-good endpoint cache so a registry outage does not stop all
  traffic.
- Use L7 balancing for request-level fairness when connections are long-lived.
- Use consistent hashing only when cache locality is worth hot-key risk.
- Enable outlier ejection with a probe that can restore an instance; otherwise a
  transient failure removes healthy capacity permanently.
- Put retries in one layer, not three. Three layers of three attempts is 27
  requests for one user action.

## Proxies and the edge

A reverse proxy terminates TLS, routes, buffers, compresses, rate-limits and
authenticates. Its limits become your service's limits:

- Header size, body size, request line length and idle timeout.
- Buffering changes streaming behaviour and memory use.
- `X-Forwarded-For` and `Forwarded` are trustworthy only from a known proxy.
  Append, do not replace; parse from the trusted edge inward.
- Hop-by-hop headers (`Connection`, `Transfer-Encoding`, `Upgrade`) must not be
  forwarded blindly.
- HTTP/2 to HTTP/1.1 translation reintroduces a connection pool and its
  head-of-line blocking.
- A proxy retry can duplicate a non-idempotent request. Disable retries for
  unsafe methods or make the operation idempotent.
- `504` means the proxy gave up; the upstream may still be working. Check both
  sides before concluding the request failed.

WebSocket and gRPC streaming require proxy support for long-lived connections
and trailers. An idle timeout of 60 seconds will silently kill a stream that
sends data every two minutes.

## Message brokers and streaming

Brokers decouple producers from consumers and turn synchronous failure into
asynchronous backlog. They do not make delivery free.

| Concern | Practical rule |
| --- | --- |
| Delivery | Assume at-least-once; deduplicate on event id at the consumer |
| Ordering | Per partition/key only; global ordering costs throughput |
| Acknowledgement | Ack after the effect commits, not after reading |
| Retries | Bound them; route poison messages to a dead-letter queue with an alert |
| Retention | Size by replay requirement and disk budget, not by default |
| Schema | Version events; additive changes only; validate at the boundary |
| Backpressure | Bound consumer concurrency; monitor lag and oldest message age |
| Exactly once | Only within a system that owns the transaction; across services, use idempotency |

Kafka-style logs retain events and let consumers replay; queue-style brokers
delete after acknowledgement. Choose by replay and fan-out needs, not by
popularity. A broker is not a database: do not use it as the system of record
unless you accept its retention and consistency model.

## Distributed caches

Caching moves latency and load, and introduces a second source of truth.

| Pattern | Read path | Write path | Risk |
| --- | --- | --- | --- |
| Cache-aside | App reads cache, on miss reads DB and fills | App updates DB and invalidates cache | Stale data if invalidation fails |
| Read-through | Cache library loads on miss | Invalidate on write | Library behaviour differs |
| Write-through | Cache writes and DB synchronously | Both must succeed | Higher write latency |
| Write-behind | Cache acknowledges, flushes later | Loss on crash | Durability tradeoff |

Operational rules:

- Key by tenant and version; never share a key across authorization scopes.
- Add TTLs even when you invalidate explicitly; invalidation is best effort.
- Protect against stampede with a single-flight lock or probabilistic early
  expiry; a cold cache after deploy can take down the database. Treat cache loss
  as normal and measure recovery load.
- Hot keys need replication or local caching; one key can saturate a shard.
- Do not cache authorization decisions without a revocation path.

## Distributed locks

A lock with a TTL is a lease. The holder can pause (GC, VM freeze, network
partition), resume after expiry, and write while another holder believes it owns
the lock. The fix is not a longer TTL; it is a **fencing token**: every
acquisition gets a monotonically increasing number, and the protected resource
rejects writes with an older token.

- Use a consensus-backed store (etcd, Consul, ZooKeeper) when correctness
  matters, or make the operation idempotent so a double holder is harmless.
- A single Redis instance is not a consensus system; Redlock-style algorithms
  have documented timing assumptions.
- Prefer conditional writes (`UPDATE ... WHERE version = ?`) or unique
  constraints when the database can enforce the invariant. Release in a
  `finally` path and bound the critical section.

## Consensus

Consensus orders a replicated log across a cluster. Raft, Paxos and Zab provide
the same core guarantee: a committed entry is present on a quorum and survives
leader changes. Application-visible consequences:

- A quorum is a majority: three nodes tolerate one failure, five tolerate two,
  two tolerate none. Writes need a quorum round trip, so latency is bounded by
  the slowest member; cross-region placement changes the floor.
- A leader lease is an optimisation that depends on bounded clock drift, not a
  substitute for quorum writes.
- Consensus does not make external side effects atomic; pair it with an outbox,
  idempotency or compensation.
- Use an existing implementation. Hand-rolled Raft is a research project with
  production consequences.

When a system claims "strong consistency", ask which operations are linearizable
and which are only serializable or read-your-writes. The difference determines
whether a stale read is a bug or a documented tradeoff.

## Resilience patterns

| Pattern | What it buys | What it costs | Apply when |
| --- | --- | --- | --- |
| Timeout | Bounds waiting | Premature cancellation if too tight | Every network call |
| Retry with jitter | Survives transient loss | Amplifies load during outage | Idempotent, transient failures |
| Circuit breaker | Stops calls to a failing dependency | False opens, recovery lag | Persistent dependency failure |
| Bulkhead | Isolates resource pools | Lower utilisation | One dependency can starve others |
| Backpressure | Keeps latency bounded | Rejects work | Arrival rate exceeds capacity |
| Load shedding | Protects the system | User-visible errors | Saturation |
| Idempotency key | Makes retries safe | Storage and lookup cost | Any non-idempotent write |
| Hedged request | Cuts tail latency | Extra load | Read-only, low-fan-out, measured |
| Graceful degradation | Keeps core flows alive | Reduced features | Optional dependencies |

Retry budget formula in practice: cap attempts (often 2–3), cap total elapsed
time, add full jitter, and stop retrying when the error rate is high. A retry
that fires immediately after a timeout is a second request to a system that is
already struggling.

## Implementation notes by language

These are client configuration patterns, not complete programs. Each shows the
same three controls: connect timeout, overall deadline and bounded connection
pool.

```rust
// Rust: reqwest
use std::time::Duration;

let client = reqwest::Client::builder()
    .connect_timeout(Duration::from_secs(2))
    .timeout(Duration::from_secs(10))
    .pool_max_idle_per_host(32)
    .tcp_nodelay(true)
    .build()?;
```

```go
// Go: net/http
srv := &http.Server{
    Addr:              ":8080",
    ReadHeaderTimeout: 5 * time.Second,
    ReadTimeout:       15 * time.Second,
    WriteTimeout:      30 * time.Second,
    IdleTimeout:       60 * time.Second,
}
client := &http.Client{
    Timeout: 10 * time.Second,
    Transport: &http.Transport{
        MaxIdleConnsPerHost: 32,
        IdleConnTimeout:     90 * time.Second,
    },
}
```

```cpp
// C++: libcurl
curl_easy_setopt(curl, CURLOPT_URL, url);
curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT_MS, 2000L);
curl_easy_setopt(curl, CURLOPT_TIMEOUT_MS, 10000L);
curl_easy_setopt(curl, CURLOPT_TCP_KEEPALIVE, 1L);
curl_easy_setopt(curl, CURLOPT_MAXCONNECTS, 32L);
```

```python
# Python: httpx
import httpx

limits = httpx.Limits(max_connections=100, max_keepalive_connections=20)
timeout = httpx.Timeout(10.0, connect=2.0)
with httpx.Client(timeout=timeout, limits=limits, http2=True) as client:
    response = client.get("https://api.example.com/health")
```

```java
// Java 21: java.net.http
HttpClient client = HttpClient.newBuilder()
    .connectTimeout(Duration.ofSeconds(2))
    .version(HttpClient.Version.HTTP_2)
    .build();

HttpRequest request = HttpRequest.newBuilder(URI.create("https://api.example.com/health"))
    .timeout(Duration.ofSeconds(10))
    .GET()
    .build();
```

```ts
// TypeScript: Node's undici
import { Agent, request } from "undici";

const agent = new Agent({
  connect: { timeout: 2_000 },
  keepAliveTimeout: 10_000,
  connections: 32,
});

const response = await request("https://api.example.com/health", {
  dispatcher: agent,
  signal: AbortSignal.timeout(10_000),
});
```

The language matters less than the controls. A client without a deadline, a
pool bound or a body-size limit is an outage waiting for a slow dependency.

## Observability

- **Metrics**: rate, errors and duration percentiles (p50/p95/p99) by route;
  pool use, DNS and TLS duration, retries, circuit state, queue depth and lag.
- **Tracing**: one trace per user action, spans for DNS, connect, TLS, proxy,
  handler and each downstream call; propagate `traceparent` across HTTP and
  message headers.
- **Logs**: request and trace ids, route, status, duration and peer identity;
  never tokens, cookies or payloads with personal data.
- **Packets, sockets and kernel**: `tcpdump` for loss and resets, `ss -tanp` for
  queue states, `nstat`/`perf`/eBPF for retransmits and drops. Decrypt only
  traffic you are authorized to inspect.

```bash
ss -tanp | awk 'NR==1 || /ESTAB|TIME-WAIT|SYN-SENT/'
ss -s
nstat -az | grep -E 'TcpRetrans|TcpExtListenDrops|UdpInErrors'
curl -sS -o /dev/null -w 'dns=%{time_namelookup} connect=%{time_connect} tls=%{time_appconnect} ttfb=%{time_starttransfer} total=%{time_total}\n' \
  https://api.example.com/health
```

The `curl -w` breakdown localises latency to DNS, connect, TLS or server time.
Do not tune a timeout until you know which segment consumes the budget.

## Failure modes

| Symptom | Likely cause | Diagnosis | Fix |
| --- | --- | --- | --- |
| All requests slow after deploy | DNS negative cache or cold connection pools | `getent`, `curl -w`, pool metrics | TTL-aware rollout, warm pools |
| One large response stalls others | HTTP/2 over a lossy TCP path | packet loss, stream timing | HTTP/3, separate connections, smaller payloads |
| Intermittent 502/504 | Timeout order inverted | proxy and upstream logs, trace spans | Align budgets; make handler deadline shorter |
| Retry storm during outage | Immediate retries at several layers | retry metrics, request amplification | Jitter, budget, one retry layer, idempotency |
| Connection pool exhaustion | Leaked responses, unbounded concurrency | pool in-use, goroutine/thread dump | Bound work, close bodies, raise capacity only after fixing |
| Stale reads after write | Replica lag or cache invalidation | replication lag, cache version | Read-your-writes routing, versioned keys |
| Duplicate writes | Retry without idempotency | request ids, unique constraints | Idempotency key at effect boundary |
| WebSocket disconnects every minute | Proxy idle timeout | proxy config, heartbeat logs | Heartbeats, timeout above heartbeat interval |
| gRPC calls pin one backend | Per-connection balancing | per-instance request counts | Client-side/mesh balancing, `MAX_CONNECTION_AGE` |
| TLS works in browser, fails in CLI | Missing intermediate or SNI | `openssl s_client -showcerts` | Install full chain, send SNI |
| DNS works on host, fails in container | Different resolver/search domain | `getent` inside container | Explicit FQDN, resolver config |
| Half-open connections accumulate | Peer vanished without FIN/RST | `ss` states, keepalive | Application heartbeat, TCP keepalive, idle timeout |

## Verification

A network change is verified by observing the failure path, not only the happy
path:

1. Measure the baseline with `curl -w` and server-side percentiles.
2. Add latency and loss with `tc netem` on a test interface; confirm timeouts,
   retries and circuit behaviour.
3. Block the DNS resolver or return NXDOMAIN; confirm cached endpoints keep
   serving or the failure is explicit.
4. Stop a backend during load; confirm draining, readiness removal and no
   duplicate effects.
5. Exhaust the connection pool deliberately; confirm bounded latency and a
   documented error rather than memory growth.
6. Replay an idempotent write and a non-idempotent one; compare effects.
7. Force a TLS failure (wrong SNI, expired test certificate) and confirm the
   client reports a verification error instead of falling back to plaintext.
8. For HTTP/3, verify the negotiated protocol with `curl -v` and test on a
   network that blocks UDP; the fallback must be deliberate.

Record the environment, the injected fault and the observed result. "It worked
on my machine" is not a network verification.

## Sources

- RFC 9110, HTTP Semantics, https://www.rfc-editor.org/rfc/rfc9110
- RFC 9113, HTTP/2, https://www.rfc-editor.org/rfc/rfc9113
- RFC 9114, HTTP/3, https://www.rfc-editor.org/rfc/rfc9114
- RFC 9000, QUIC: A UDP-Based Multiplexed and Secure Transport, https://www.rfc-editor.org/rfc/rfc9000
- RFC 8446, TLS 1.3, https://www.rfc-editor.org/rfc/rfc8446
- RFC 8305, Happy Eyeballs v2, https://www.rfc-editor.org/rfc/rfc8305
- gRPC deadlines, https://grpc.io/docs/guides/deadlines/
- RFC 6455, The WebSocket Protocol, https://www.rfc-editor.org/rfc/rfc6455

## Related

- `references/engineering/security/advanced-security.md` for TLS trust, IPC and supply-chain risk.
- `references/application-types/backend-services/apis-and-networking.md` for API contracts and HTTP semantics.
- `references/application-types/backend-services/distributed-systems.md` for idempotency, outbox and consistency.
- `references/engineering/advanced/index.md` for the rest of the Phase 4 layer.
