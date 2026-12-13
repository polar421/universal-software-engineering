---
title: "Communication applications: messages, presence, calls and federation"
topic: "application-types/communication/communication-applications"
scope: "How to design chat, email, presence, push, voice/video and federated communication products with explicit delivery, ordering, identity and abuse boundaries"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://spec.matrix.org/latest/
  - https://www.w3.org/TR/activitypub/
  - https://www.w3.org/TR/webrtc/
  - https://www.rfc-editor.org/rfc/rfc8030
  - https://www.rfc-editor.org/rfc/rfc6455
related:
  - references/application-types/web/advanced-web.md
  - references/application-types/mobile/advanced-mobile.md
  - references/engineering/architecture/advanced-architecture.md
  - references/engineering/security/application-security.md
---

# Communication applications

A communication product is a distributed system with a user interface. The hard
parts are not the message bubble: they are identity, ordering, duplicate
delivery, offline sync, presence, media negotiation, abuse handling and the
difference between "accepted by the server" and "read by the person". A chat
feature added to a CRUD application usually fails on the first network partition
or multi-device login.

This page owns the communication-specific model. The web request path, generic
authentication, caching and deployment mechanics are in
`references/application-types/web/advanced-web.md`; mobile lifecycle and push
constraints are in `references/application-types/mobile/advanced-mobile.md`.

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

- Designing chat, direct messages, group rooms, threads or a notification inbox.
- Adding presence, typing indicators, read receipts or unread counts.
- Adding voice, video or screen sharing to an existing application.
- Connecting separate servers through federation or a shared protocol.
- Reviewing a design for duplicate messages, lost messages, ordering bugs,
  notification spam, abuse or metadata leaks.
- Choosing between a chat model, an email-style store-and-forward model and a
  publish/subscribe feed.

Read `references/application-types/web/advanced-web.md` for HTTP, sessions and
deployment. Read this page for the conversation model and delivery contract.

## The model

A communication application has five separate state machines:

```text
identity and devices
        |
        v
conversation membership ----> message event log ----> per-device sync cursor
                                      |
                                      +----> delivery and read state
                                      +----> push notification
                                      +----> search/index projection
        |
        +----> presence leases -----> ephemeral UI

voice/video: signalling ----> ICE/DTLS ----> media path (often TURN relay)
```

### Conversation and event log

Store messages as immutable events in a conversation, not as rows that every
client mutates. Each event needs a stable id, a conversation id, a sender, a
client-generated idempotency key, a server sequence or ordering token, a
timestamp and a payload. The server sequence is authoritative for the order the
server accepted; it is not a wall-clock truth.

| Product shape | Ordering authority | Membership | Typical failure |
| --- | --- | --- | --- |
| Direct chat | One server or room | Two users, many devices | Duplicate send after retry |
| Group chat | Room server | Moderated membership | Missing event after reconnect |
| Broadcast/feed | Publisher log | Followers or audience | Fan-out and backfill cost |
| Federated chat | Per-room event graph | Servers and users | Partial history, delayed delivery |
| Email | Per-recipient mailbox | Address routing | No global read state or recall |

Matrix models a room as a replicated event graph across participating
homeservers. ActivityPub models actors with inboxes and outboxes and expects
server-to-server delivery to be asynchronous and retried. These are different
contracts from a single-server chat table; choose the model before the schema.

### Message identity and idempotency

A client must be able to retry a send without creating two messages. Generate a
client message id before the first attempt and keep it until the server returns
the canonical event id. The server enforces a unique constraint on
`(sender_id, client_message_id)` or an equivalent idempotency record.

This is not optional on mobile. A request can succeed on the server and fail
before the response reaches the phone. The retry is normal; the duplicate is a
product bug.

### Delivery, read and unread state

"Sent", "delivered" and "read" are different facts:

| State | Meaning | Owner |
| --- | --- | --- |
| Composed | The user has a local draft | Client |
| Accepted | The server durably stored the event | Server |
| Delivered | A target device fetched or received the event | Device or push service |
| Read | A user opened the conversation at or after the event | Client report |
| Unread | The user's cursor is before the event | Server projection |

Do not collapse these into one boolean. A push service accepting a notification
does not prove the device displayed it. A read receipt from one device does not
automatically mean every device or every participant read the message.

### Presence and typing

Presence is a lease, not a permanent user attribute. A client publishes
`online`, `away` or `busy` with an expiry; the server expires the lease when
heartbeats stop. Typing indicators should be short-lived, rate-limited and never
persisted as history.

Presence fan-out can dominate a large room. Prefer subscription by visible
roster, aggregate states, and a bounded update rate over broadcasting every
keystroke or every heartbeat to every member.

### Push notifications

Web Push uses three actors: the user agent, a push service and the application
server. The application sends an encrypted message to a subscription endpoint;
the push service delivers it to the browser or device. The application still
needs an in-app event log and a sync cursor, because push is a wake-up hint, not
the source of truth.

For mobile, the platform push service has similar limits: payload size, collapse
keys, delivery priority, permission state and background restrictions. Send a
small notification that causes the client to fetch the event; do not put the
whole conversation in the push payload.

### Voice, video and screen sharing

WebRTC separates signalling from media. Your application server authenticates
participants and exchanges session descriptions and ICE candidates. The media
path uses DTLS-SRTP and ICE; STUN discovers a public address and TURN relays
media when direct connectivity fails.

```text
caller -> signalling API -> room authorization -> callee devices
caller <-> signalling: offer/answer, ICE candidates, renegotiation
media:  caller <-> ICE/DTLS-SRTP <-> callee, or through TURN
```

A production calling product needs TURN capacity, codec policy, device
permissions, ring/timeout rules, reconnection, moderation and a recording
policy. Peer-to-peer is not guaranteed on real networks.

### Federation and email-style delivery

Federation adds server-to-server trust, retries, backfill and inconsistent
history. ActivityPub expects delivery to be asynchronous and retried; Matrix
uses a replicated event graph and eventual consistency. Email is a
store-and-forward system with per-recipient mailboxes. None of these is a chat
table with a bigger user list.

If you federate, define discovery, server identity, signing, block lists,
retention, deletion propagation and what happens when a remote server is
unreachable. Do not promise global ordering or immediate deletion.

## Working knowledge

### Message envelope

The following schema is illustrative and was not executed. It separates the
client idempotency key from the server event id and includes a per-conversation
sequence.

```json
{
  "event_id": "srv_01J8...",
  "conversation_id": "room_42",
  "sender_id": "user_7",
  "client_message_id": "3f1c9c2e-...",
  "sequence": 9182,
  "type": "message.text",
  "created_at": "2026-12-13T10:15:30Z",
  "payload": { "text": "The build is green." },
  "reply_to": null
}
```

The server stores the event and emits a change record in one transaction. The
change record feeds connected devices, push notifications and search indexing.
If the transaction commits but the push fails, the event is still available on
the next sync.

### Sync cursor

A client asks for changes after its last cursor and applies them in server order.
The cursor must be opaque and monotonic per conversation or account. Do not use a
client timestamp; device clocks drift and a late event can be skipped forever.

```text
GET /sync?since=opaque_cursor
200 { "events": [...], "next_cursor": "opaque_cursor_2", "has_more": true }
```

On reconnect, fetch pages until `has_more` is false, then update the durable
cursor. Apply events idempotently by event id. Render optimistic local messages
until the matching `client_message_id` arrives, then replace the local id with
the canonical event id.

### Read receipts and unread counts

Keep a per-user, per-conversation read cursor. A receipt is an event with the
highest contiguous sequence the user has seen, not a list of every message. The
unread count is the number of visible events after that cursor, excluding the
user's own messages and hidden or deleted events according to policy.

Read receipts are privacy-sensitive. Make them optional per user or per
conversation, and do not expose them to people outside the conversation.

### Moderation and abuse controls

Communication products need controls before launch:

- Blocking that suppresses delivery, presence and notifications in both
  directions.
- Reporting with a bounded evidence package: message ids, timestamps and
  context, not the reporter's entire history.
- Rate limits per sender, conversation and recipient.
- Spam signals such as new-account velocity, repeated links and bulk invites.
- Admin actions with audit logs and an appeal path.
- Media scanning policy that states what is inspected, where and for how long.

Moderation is a product surface. A report button without review, retention and
deletion rules creates legal and safety debt.

### Notification policy

Notifications should be coalesced by conversation. One message can produce an
in-app badge, a push and an email; three independent fan-outs create noise and
duplicate work. Keep a per-user preference matrix and a quiet-hours policy.
Never put message text, attachment names or sender details in a push payload if
the lock screen is a privacy boundary.

## Testing and debugging

Test with at least two clients, two accounts and two devices per account. Use a
fake clock and a controllable network proxy; real time and real retries make
delivery tests flaky.

| Test | What it proves |
| --- | --- |
| Send, timeout, retry with same client id | No duplicate event |
| Disconnect before sync, reconnect | Missed events arrive in order |
| Two devices read the same conversation | Per-device cursor does not erase the other |
| Server commits, push fails | Event still syncs later |
| Read receipt out of order | Unread count converges |
| Membership revoked during fan-out | Removed user stops receiving events |
| Call with forced TURN relay | Media survives no direct path |
| Federated peer offline then returns | Backfill is bounded and idempotent |

Debug with event ids, client message ids, conversation ids and sync cursors in
structured logs. Never log message bodies or attachment URLs at info level. For a
missing message, compare the server event, the recipient's cursor and the push
attempt; these are three different failure points.

## Security

- **Authentication is not authorization.** Check membership and per-event access
  on every read and write. A user who left a room must stop receiving its events.
- **End-to-end encryption is a protocol, not a toggle.** If you claim E2EE, define
  device verification, key backup, multi-device history, metadata exposure and
  recovery. Matrix makes encryption optional per room; do not imply that every
  Matrix room is encrypted.
- **Metadata leaks.** Who talks to whom, when and how often is sensitive even
  when content is encrypted. Minimise retention and restrict analytics.
- **Media security.** Validate upload type and size, strip metadata where
  required, serve from a separate origin, and scan untrusted files. Do not let a
  link preview fetch arbitrary internal URLs (SSRF).
- **WebSocket and push endpoints.** Authenticate the connection, validate the
  `Origin` where browsers are involved, limit message size and rate, and expire
  sessions while the socket is open.
- **Abuse and spam.** Rate limits, block lists, report workflows and audit logs
  are security controls, not only community features.
- **Notification privacy.** Lock-screen previews, push payloads and email
  subjects can leak content. Default to minimal content and let users opt in.

## Performance

Message fan-out is usually more expensive than message storage. A room with
10,000 members can turn one send into 10,000 deliveries, 10,000 unread updates
and many push attempts. Design for fan-out amplification:

- Store the event once; project per-user cursors and unread counts separately.
- Fan out to online devices through a pub/sub layer, not by polling the database.
- Batch presence and typing updates; coalesce notifications.
- Paginate history backwards with a stable cursor; do not `OFFSET` through a
  large event log.
- Use per-conversation partitioning for hot rooms and keep ordering local to the
  conversation.
- For calls, media bandwidth is separate from signalling. Size TURN relays for
  the fraction of calls that cannot connect directly.
- Measure p95/p99 delivery latency, reconnect success, push-to-open time and
  unread-count lag on the target devices and networks.

## Failure modes

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| Same message appears twice | Retry created a new server event | Enforce client idempotency key |
| Messages arrive out of order | Client sorts by wall-clock time | Apply server sequence per conversation |
| User misses messages after flight mode | Cursor advanced past an incomplete page | Advance only after the final page commits |
| Unread count never reaches zero | Read cursor is per device, not per user | Store a per-user conversation cursor |
| Removed member still gets messages | Fan-out uses a cached membership list | Re-check membership at delivery; invalidate cache |
| Push arrives but app shows nothing | Push is treated as the source of truth | Fetch the event log after wake-up |
| Call fails on corporate Wi-Fi | No TURN relay or UDP blocked | Provide TURN/TCP/TLS fallback and test it |
| Federated history has holes | Remote server was offline; backfill not implemented | Define backfill, retry and visible partial-history state |
| Report evidence includes unrelated messages | Report captures the whole account | Capture a bounded, disclosed evidence package |

## Verification

This page describes mechanisms; it is not an execution report. Verify a real
implementation with two accounts and at least two devices:

1. Send a message, kill the connection before the response, retry with the same
   client id, and confirm one event.
2. Read on device A, reopen on device B, and confirm the unread state follows the
   user rather than one device.
3. Revoke membership while a client is connected and confirm the next message is
   denied and the socket is closed.
4. Force a TURN-only call path and verify audio/video recovery after a network
   change.
5. Stop the push provider and confirm the in-app sync still receives events.
6. Inspect logs for message bodies, tokens and attachment URLs; none should be
   present at normal levels.

A green API test does not prove delivery, presence, calls or moderation.

## Sources

- Matrix Specification: <https://spec.matrix.org/latest/>
- ActivityPub: <https://www.w3.org/TR/activitypub/>
- WebRTC: <https://www.w3.org/TR/webrtc/>
- RFC 8030, Generic Event Delivery Using HTTP Push:
  <https://www.rfc-editor.org/rfc/rfc8030>
- RFC 6455, The WebSocket Protocol:
  <https://www.rfc-editor.org/rfc/rfc6455>

## Related

- `references/application-types/web/advanced-web.md` for the request path,
  sessions and deployment boundaries.
- `references/application-types/mobile/advanced-mobile.md` for mobile lifecycle,
  push permissions and offline behaviour.
- `references/engineering/architecture/advanced-architecture.md` for event,
  outbox and consistency patterns.
- `references/engineering/security/application-security.md` for authorization
  and input-validation review.
