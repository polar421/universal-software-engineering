---
title: "Real-time web applications: connections, fan-out and resume"
topic: "application-types/web/real-time-web-applications"
scope: "How to design live web features with WebSocket or server-sent events: connection lifecycle, subscriptions, presence, fan-out, backpressure, resume and live operations"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.rfc-editor.org/rfc/rfc6455
  - https://html.spec.whatwg.org/multipage/server-sent-events.html
  - https://cheatsheetseries.owasp.org/cheatsheets/WebSocket_Security_Cheat_Sheet.html
  - https://hexdocs.pm/phoenix/channels.html
related:
  - references/application-types/web/advanced-web.md
  - references/engineering/networking/advanced-networking.md
  - references/application-types/backend-services/distributed-systems.md
  - references/engineering/security/application-security.md
---

# Real-time web applications

A real-time feature looks like a persistent connection. The product problem is
different: a client must know what it missed, a server must fan out one event to
many connections, and both must survive reconnects, slow consumers, expired
sessions and a deploy that closes every socket. A WebSocket that works on one
laptop is not a live system.

This page owns the live connection and fan-out model. The HTTP request path,
sessions, API contracts and caching topology stay in
`references/application-types/web/advanced-web.md`; transport and proxy detail is
in `references/engineering/networking/advanced-networking.md`.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Adding live notifications, chat, collaborative editing, dashboards or presence.
- Choosing WebSocket, server-sent events, long polling or a managed pub/sub.
- Debugging missed events after reconnect, duplicate messages or presence ghosts.
- Scaling a live feature from one server to several instances.
- Adding a resume cursor, replay or at-least-once delivery.
- Reviewing a live endpoint for origin, authorization, message-size or DoS risk.

Read `references/application-types/web/advanced-web.md` first for the ordinary
HTTP path. This page starts when a connection outlives a request.

## The model

A real-time application has six layers:

```text
client connection
  | handshake + session
  v
subscription/topic  ----> authorization per event
  |
  v
event sequence -----> resume cursor -----> replay/backfill
  |
  v
fan-out layer (in-process, pub/sub, broker)
  |
  +----> presence store
  +----> notification service
  +----> metrics/tracing
```

### Transport choices

| Transport | Direction | Reconnect | Best for | Main cost |
| --- | --- | --- | --- | --- |
| WebSocket | Bidirectional frames | Application-owned | Chat, collaboration, low-latency commands | Stateful connections, heartbeats, fan-out |
| Server-sent events | Server to client | Browser reconnects with `Last-Event-ID` | Feeds, notifications, progress | One-way; connection limits and proxy buffering |
| Long polling | Request/response | Client repeats | Legacy environments, simple updates | Latency and server churn |
| WebRTC data channel | Peer-to-peer or relayed | Application-owned | Low-latency peer interaction | Signalling, ICE, TURN, NAT |
| Managed pub/sub | Usually WebSocket/SSE underneath | SDK-specific | Fast product delivery | Vendor limits and lock-in |

Use server-sent events when the client only needs a stream and the browser's
reconnect behaviour is enough. Use WebSocket when both sides need low-latency
messages or the protocol has its own acknowledgements. Do not choose WebSocket
just because it sounds "real-time"; ordinary HTTP with a short poll is simpler
for low-frequency updates.

### Connection lifecycle

A live connection has more states than "open":

```text
CONNECTING -> AUTHENTICATING -> OPEN -> DRAINING -> CLOSED
                    |             |
                    +-> REJECTED  +-> BACKOFF -> CONNECTING
```

- **Handshake.** Authenticate before subscribing. For browser WebSockets, the
  HTTP upgrade carries cookies and `Origin`; do not rely on CORS. A token in the
  query string leaks through logs, proxies and browser history.
- **Authorization.** Check that this connection may subscribe to this topic.
  Re-check when membership or permissions change; a socket opened before a
  revocation must not keep receiving data.
- **Session expiry.** A handshake token can expire while the connection stays
  open. Enforce an absolute session deadline or require a re-authentication
  message, and close the socket when it expires.
- **Drain.** On deploy or shutdown, stop accepting new subscriptions, send a
  close reason, let clients reconnect to another instance, then close.
- **Backoff.** Reconnect with exponential backoff and jitter. A fleet that
  reconnects in lockstep after a deploy creates a second outage.

### Event identity, ordering and resume

Every event that a client may need to replay needs a stable id and a
per-subscription sequence or cursor. The server should be able to answer "give me
everything after this cursor" for a bounded retention window.

```json
{
  "event_id": "01J8R2...",
  "topic": "project:42",
  "sequence": 1842,
  "type": "document.updated",
  "payload": { "revision": 17 },
  "created_at": "2026-12-13T10:16:00Z"
}
```

A cursor is opaque. Do not use a client timestamp. If the client reconnects with
a cursor that is too old, send a `resync_required` control event and make the
client fetch a fresh snapshot; silently skipping history is a data-loss bug.

Delivery is normally at-least-once. Clients must deduplicate by event id and
apply events idempotently. Exactly-once delivery over a network is not a free
property; it is an end-to-end design with durable cursors and idempotent effects.

### Subscriptions and fan-out

A connection can subscribe to many topics, and a topic can have many connections.
The fan-out layer turns one publish into N deliveries.

| Scale | Fan-out design | Watch |
| --- | --- | --- |
| One process | In-memory topic map | Memory, slow consumers, restart loss |
| Several processes | Shared pub/sub (Redis, NATS, Phoenix PubSub) | Duplicate delivery, cluster partition |
| Many regions | Regional pub/sub plus global control plane | Cross-region latency and data residency |
| Very large broadcast | Edge fan-out or CDN-style distribution | Amplification and cost |
| Media | SFU or TURN relay, not a WebSocket fan-out | Bandwidth and codec negotiation |

Phoenix Channels uses a PubSub layer so a broadcast reaches subscribers connected
to different nodes. The application still owns topic authorization, message
schema, replay and slow-consumer policy.

### Presence and typing

Presence is a lease with an expiry, not a permanent boolean. Each connection
publishes a heartbeat; the server stores `(user, device, connection, last_seen,
state)` and expires stale entries. A user is online if any live device is online,
but "online" does not mean "available" or "looking at this conversation".

Typing indicators are ephemeral, rate-limited and scoped to a conversation. Do
not persist them or fan them out to users who are not participants. Presence
fan-out can be larger than message fan-out; aggregate by roster and cap update
frequency.

### Backpressure and slow consumers

A live server cannot let one slow client consume unbounded memory. Every
connection needs a bounded outbound queue and a policy:

- drop oldest for lossy telemetry;
- close with a policy violation for interactive streams;
- coalesce updates by key (latest cursor, latest value);
- send a snapshot or `resync_required` when the queue overflows.

The same rule applies to inbound messages: cap size, rate and concurrent
requests per connection. A WebSocket is not a bypass around HTTP limits.

## Working knowledge

### Browser reconnect with backoff

The following client sketch is illustrative and was not executed. It uses a
resume cursor and caps the delay.

```js
let cursor = localStorage.getItem("cursor") || null;
let attempt = 0;

function connect() {
  const url = new URL("/live", location.origin);
  url.protocol = location.protocol === "https:" ? "wss:" : "ws:";
  if (cursor) url.searchParams.set("since", cursor);

  const ws = new WebSocket(url);
  ws.onopen = () => { attempt = 0; };
  ws.onmessage = (event) => {
    const msg = JSON.parse(event.data);
    if (msg.type === "resync_required") {
      cursor = null;
      localStorage.removeItem("cursor");
      ws.close();
      return;
    }
    applyEvent(msg);
    cursor = msg.cursor;
    localStorage.setItem("cursor", cursor);
  };
  ws.onclose = () => {
    const delay = Math.min(30000, 500 * 2 ** attempt++);
    setTimeout(connect, delay + Math.random() * 500);
  };
}

connect();
```

Do not put a bearer token in the URL. Use the authenticated cookie or a
short-lived ticket obtained over HTTPS, and bind the ticket to the connection.

### Server-sent events resume

`EventSource` reconnects automatically. The browser sends `Last-Event-ID` with
the last event id it saw. The server must use that header to replay from the
correct point, or return a full snapshot with a new id.

```http
GET /events?topic=project:42 HTTP/1.1
Accept: text/event-stream
Last-Event-ID: 01J8R2...
```

```text
id: 01J8R3...
event: document.updated
data: {"revision":18}

```

The blank line terminates an event. Set `Cache-Control: no-cache` and disable
proxy buffering for the stream, or the client receives nothing until the buffer
fills. Heartbeats keep intermediaries from closing an idle connection.

### Presence lease

```text
PUT /presence/{topic}
{ "state": "active", "ttl_seconds": 30 }

server stores last_seen = now
expiry job removes entries older than ttl
```

A client that loses the network stops heartbeating; the server expires it. Do
not mark a user offline immediately on a single missed heartbeat. Use a grace
period longer than the heartbeat interval and show "last seen" when presence is
unknown.

### Fan-out envelope

The publisher writes one event; the fan-out layer delivers a per-connection
message with the same event id and a topic sequence. The client acknowledgement,
if any, is separate from server durability. Do not block the publisher on every
recipient.

For a large room, fan-out cost is `connections × events`. Measure the
amplification, not only the publish rate.

## Testing and debugging

Test with multiple browsers or clients, a controllable network and a fake clock.
Single-client tests cannot catch ordering, fan-out or presence bugs.

| Test | What it proves |
| --- | --- |
| Two clients, one event | Both receive the same event id |
| Disconnect, publish, reconnect | Cursor replay fills the gap |
| Cursor older than retention | Client receives `resync_required`, not silence |
| Duplicate publish/retry | Client deduplicates by event id |
| Slow consumer | Server bounds memory and applies the documented policy |
| Token expires while connected | Socket closes or re-authenticates |
| Deploy closes sockets | Clients reconnect without a thundering herd |
| Permission revoked | Next event is denied and subscription is removed |
| Proxy idle timeout | Heartbeat keeps the stream alive |

Debug with connection id, session id, topic, event id and cursor. Log connection
open/close reasons and authorization failures, not message payloads. For a
missing update, check publish durability, fan-out delivery, client cursor and
client apply logic in that order.

## Security

- **Origin and handshake.** Browsers send `Origin`; validate it against an
  allow-list. CORS does not protect WebSocket upgrades. Reject cross-site
  connections that carry cookies.
- **Authentication.** Authenticate at handshake and bind the connection to the
  session. Prefer `HttpOnly`, `Secure` cookies or a short-lived ticket over a
  token in the query string.
- **Per-message authorization.** A subscription is not a permanent grant. Check
  topic and object permissions on every publish and after membership changes.
- **Input validation.** Validate message shape, type, size and rate. OWASP
  recommends conservative message limits (commonly 64 KiB or less) and per-user
  connection and message limits; tune to the product.
- **Denial of service.** Cap total connections, connections per user/IP, message
  size and publish rate. Bound outbound queues. A live endpoint is an
  unauthenticated resource until the handshake completes.
- **Compression side channels.** Per-message compression can leak secrets through
  compressed length. Disable it unless measured and understood.
- **Proxies and logs.** Proxies may log URLs, headers and close codes. Do not put
  secrets in query parameters. Redact cookies and tokens.
- **Cross-site WebSocket hijacking.** Cookie-authenticated sockets need origin
  checks and CSRF-resistant handshake design. A valid cookie is not proof of
  user intent.
- **Message injection.** Treat every payload as untrusted. Escape on render,
  validate commands and never evaluate client text as code.

## Performance

- **Connection count** is a memory and file-descriptor limit. Measure per
  connection overhead, not just throughput.
- **Fan-out amplification** is the dominant cost for large topics. Use pub/sub,
  sharding by topic and edge distribution where needed.
- **Head-of-line blocking** at the TCP layer can delay independent messages on
  one connection. Separate bulk transfer from latency-sensitive control messages.
- **Heartbeats** keep NAT and proxy state alive but cost bandwidth and wakeups.
  Tune interval and jitter; do not send one per client per second at scale.
- **Compression** reduces bandwidth but costs CPU and can create side channels.
  Benchmark with realistic payloads.
- **Backfill** can be more expensive than live traffic after an outage. Bound
  replay, use snapshots, and rate-limit reconnects.
- **Presence** fan-out often exceeds message fan-out. Aggregate and coalesce.
- Measure connection churn, reconnect success, publish-to-deliver p50/p95/p99,
  queue depth, dropped messages, fan-out factor and memory per connection.

## Failure modes

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| Events missing after reconnect | No cursor or cursor advanced past a gap | Persist cursor; replay or require resync |
| Duplicate messages | At-least-once delivery without idempotency | Deduplicate by event id |
| User stays "online" after closing laptop | Presence has no expiry | Lease with heartbeat and grace period |
| Server memory grows during incident | Unbounded per-connection queue | Bounded queue and slow-consumer policy |
| All clients reconnect at once after deploy | No jitter or drain | Backoff with jitter; graceful drain |
| Cross-site socket reads private data | Cookie auth without Origin check | Validate Origin; use a ticket |
| Socket works through one proxy only | Proxy buffers SSE or times out WebSocket | Disable buffering; heartbeat; test the edge |
| Revoked user keeps receiving events | Authorization only at handshake | Re-check membership and close on revocation |
| Broadcast is slow at scale | Per-connection fan-out in one process | Shared pub/sub and sharding |

## Verification

This page is a design guide, not an execution report. Verify a real system with
two browsers, a proxy and a controllable network:

1. Connect two clients, publish one event, and compare event ids and order.
2. Disconnect one client, publish several events, reconnect, and verify replay
   from its cursor.
3. Reconnect with a cursor older than retention and confirm a clear
   `resync_required` response.
4. Fill a slow client's queue and verify the documented drop or close policy.
5. Expire a session while connected and confirm the socket is closed.
6. Revoke topic permission and confirm no further events arrive.
7. Deploy a new server version and measure reconnect success and load.
8. Send oversized, malformed and high-rate messages and confirm limits hold.

A WebSocket that opens in the browser is not a tested live feature.

## Sources

- RFC 6455, The WebSocket Protocol:
  <https://www.rfc-editor.org/rfc/rfc6455>
- HTML Standard, Server-sent events:
  <https://html.spec.whatwg.org/multipage/server-sent-events.html>
- OWASP, WebSocket Security Cheat Sheet:
  <https://cheatsheetseries.owasp.org/cheatsheets/WebSocket_Security_Cheat_Sheet.html>
- Phoenix Channels: <https://hexdocs.pm/phoenix/channels.html>

## Related

- `references/application-types/web/advanced-web.md` for HTTP, sessions, API
  contracts and caching.
- `references/engineering/networking/advanced-networking.md` for transport,
  proxies, timeouts and connection behaviour.
- `references/application-types/backend-services/distributed-systems.md` for
  retries, idempotency, queues and backpressure.
- `references/engineering/security/application-security.md` for authorization
  and input-validation review.
