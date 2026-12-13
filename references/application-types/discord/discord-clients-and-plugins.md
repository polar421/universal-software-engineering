---
title: "Discord clients and plugins: gateway, OAuth2 and policy limits"
topic: "application-types/discord/discord-clients-and-plugins"
scope: "How to build official Discord bots, apps and plugin architectures with the Gateway, OAuth2, slash commands, rate limits, sandboxing and platform policy boundaries"
status: researched
last_verified: 2026-12-13
confidence: medium
sources:
  - https://docs.discord.com/developers/intro
  - https://docs.discord.com/developers/topics/gateway
  - https://docs.discord.com/developers/topics/oauth2
  - https://docs.discord.com/developers/interactions/application-commands
  - https://docs.discord.com/developers/topics/rate-limits
  - https://docs.discord.com/developers/policies/developer-policy
related:
  - references/application-types/plugins/advanced-plugins.md
  - references/application-types/backend-services/apis-and-networking.md
  - references/engineering/security/quality-security.md
---

# Discord clients and plugins

There are three different products behind this topic, and only two are
supported ways to build on Discord:

1. **Official applications and bots** use the documented HTTP API, Gateway and
   interactions endpoints.
2. **Embedded apps and activities** run inside Discord's supported app surface.
3. **Modified desktop clients and injected plugins** alter the official client
   or automate a user account. They are outside the supported API and conflict
   with Discord's terms. This page does not explain how to build them.

If the request is "make a Discord client", clarify whether it means a bot, an
activity, or a third-party client. A third-party client that logs in with user
credentials is not a supported integration; the architecture and policy
sections below explain why.

## When to use this page

- Building a bot that responds to slash commands, events or messages.
- Choosing between the Gateway, HTTP interactions and a webhook.
- Adding OAuth2 so a user can install or authorize an application.
- Designing a plugin or command module system for your own bot.
- Diagnosing disconnects, rate limits, missing events or permission failures.

For general plugin isolation, read
`references/application-types/plugins/advanced-plugins.md`. For HTTP, TLS and
retry behaviour, read
`references/application-types/backend-services/apis-and-networking.md`.

## The model

A Discord application has an ID, a public key, credentials and a bot user. The
bot user is a member of guilds and acts through the REST API. The application can
also receive interactions through an HTTP endpoint or the Gateway.

| Surface | Direction | Best for |
| --- | --- | --- |
| REST API | App → Discord | Creating messages, managing resources, fetching data |
| Gateway WebSocket | Discord → App | Real-time events, presence, guild and message updates |
| Interactions endpoint | Discord → App | Slash commands, buttons, modals and autocomplete |
| Webhook | App → channel | One-way posts without a bot user in the guild |
| OAuth2 | User → App | Installing an app and granting scopes |

The Gateway delivers events over a persistent WebSocket connection. A session
has a sequence number and a resume window. On disconnect, resume when possible;
otherwise identify again and reconcile state from REST. Events are not a
transactional log, and a reconnect can replay events. Handlers must be
idempotent.

HTTP interaction requests are signed. Discord signs the raw request body with
the application's public key. Verify the signature before parsing or acting.
Respond within the interaction deadline; defer a response when work will take
longer, then edit the deferred response.

## Working with the platform

### Bot service layout

Keep the Gateway connection, REST calls and slow work separate:

```text
Gateway process ──> event queue ──> command workers ──> REST API
       │                                  │
       └── session/resume state           └── database, cache, external APIs
```

A single process is fine for a small bot, but do not run a long database query
or image render inside the WebSocket event handler. The Gateway connection must
keep heartbeating while workers do the slow work. A bounded queue gives
backpressure; an unbounded queue hides an overload until memory or latency
collapses.

Sharding is required at scale, not by default. A shard owns a subset of guilds;
the bot must route events and REST calls with the correct shard information.
Do not build custom sharding before measuring the connection and event load.

### Register a slash command

Commands are declared with a name, description, options and permissions. Global
commands can take time to propagate; guild commands are useful for development
but must not become an accidental production path.

```json
{
  "name": "invoice",
  "description": "Look up an invoice",
  "options": [
    {
      "name": "id",
      "description": "Invoice identifier",
      "type": 3,
      "required": true
    }
  ]
}
```

A command handler should validate the option types again on the server. The
client-side command definition is not an authorization decision. Check that the
invoking member has the required role or permission in the guild, and check that
the requested invoice belongs to that guild or user.

### Verify interactions

The interaction endpoint is public. Without signature verification, anyone can
post a forged command. Use the raw body, the signature header and the timestamp
header, and reject stale requests according to the documented tolerance.

```text
verify(public_key, timestamp + raw_body, signature) -> accept or 401
```

Verify before JSON parsing, because the signature covers the exact bytes. Parse
into a typed model only after verification. Do not trust the interaction's
`user`, `guild_id` or permission fields without checking that they are consistent
with the authenticated app and the current guild state.

### OAuth2 and installation

Use OAuth2 when a user must authorize the app or when the app needs
user-delegated scopes. Request the minimum scopes. A bot installation uses the
`bot` and `applications.commands` scopes plus the minimum permissions; do not
request administrator because it is convenient.

- Store the client secret only on the server.
- Use the authorization-code flow for a web app; use PKCE where the client
  cannot keep a secret.
- Validate the `state` parameter to prevent login CSRF.
- Exchange the code server-side, store tokens encrypted, and support revocation.
- Never put a bot token in browser JavaScript, a mobile app or a public repo.

Tokens are credentials. A leaked bot token can act as the bot in every guild it
has joined. Rotate it immediately if exposed; do not rely on deleting the
message that contained it.

### Plugin and command modules

For your own bot, a plugin is a command group with a manifest, declared
permissions, configuration schema and lifecycle. Discovery can scan a directory
or a registry; loading must not execute arbitrary code from a guild member.

```text
plugin.json -> id, version, api range, commands, required permissions
loader      -> validate manifest, check compatibility, register handlers
runtime     -> per-guild config, rate limits, audit log
```

Isolate untrusted plugins in a worker or WebAssembly sandbox with a narrow
message API. A plugin that runs in the bot process can read the bot token and
every guild's data. If plugins are first-party only, say so and sign the bundle;
do not imply a sandbox you do not have.

## Policy and platform limits

The Developer Policy and Developer Terms are part of the product contract. They
restrict API circumvention, illegal or harmful use, monetization outside the
supported Premium Apps path, and collection of data beyond what the app needs.
They also require compliance with the Community Guidelines.

- Do not automate a user account, self-bot, scrape members, or bypass rate
  limits. These are not "unofficial optimizations"; they can terminate accounts
  and applications.
- Do not inject code into the official client or redistribute a modified client.
  Client mods are outside the supported API and this corpus.
- Respect the documented rate limits and back off on 429. Do not shard or
  rotate tokens to evade a limit.
- Request only the intents and permissions the feature needs. Message content
  and member data are privileged and may require verification.
- Publish a privacy policy, retain the minimum data, and delete it on request.
- Monetization must follow the current Premium Apps requirements; check them
  before building a paid feature.

Policy is version-dependent. This page records the categories that matter but
does not substitute for the current Developer Policy, Terms and API docs.

## Security

- Treat every interaction, message, attachment and embed as untrusted input.
- Verify interaction signatures over raw bytes and enforce a timestamp window.
- Authorize per guild, channel and resource; a command being visible does not
  grant access.
- Escape mentions and markdown when echoing user content; prevent `@everyone`
  and role mention abuse.
- Validate URLs before fetching them; do not build an SSRF proxy for embeds.
- Bound uploads and image decoding; scan files before serving them to others.
- Keep tokens, webhook URLs and signing keys in a secret manager.
- Log command IDs and guild IDs, not message contents or tokens.

## Performance and reliability

- Acknowledge interactions quickly; defer when work exceeds the deadline.
- Use a bounded queue between Gateway events and workers.
- Cache guild configuration and permissions with a short TTL, and invalidate on
  membership changes.
- Respect rate-limit buckets; a global 429 means every request is competing for
  the same budget.
- Reconnect with resume and reconcile missed state; do not assume event delivery
  is exactly once.
- Monitor gateway latency, reconnect rate, command duration and 429 counts.

## Testing and debugging

- Use a dedicated test guild and test application; never point tests at a
  production guild.
- Send a signed interaction fixture and an invalid signature; both paths must be
  covered.
- Test permission denial, missing guild, expired token and rate limit.
- Simulate a Gateway disconnect and confirm resume or full reconnect.
- Test duplicate interaction delivery and confirm one effect.
- Load-test command handlers with the REST client mocked, then run a small real
  canary.

Discord's API changes. Check the changelog and the current docs before assuming
an intent, scope or endpoint still behaves as described.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Bot is online but commands do nothing | Commands not registered or wrong scope | Re-register in the right guild/global scope; check propagation |
| 401 on interactions | Signature verification over parsed JSON | Verify the raw body and correct headers |
| "Unknown interaction" | Response after the deadline | Defer immediately, then edit the response |
| 429 storms | No bucket-aware backoff | Honour retry headers and reduce concurrency |
| Missing message content | Privileged intent not enabled | Request the minimum intent and complete verification |
| Duplicate replies | Event or interaction retried | Make handlers idempotent with an interaction/event ID |
| Bot token leaked | Token in client code or logs | Rotate, purge logs, audit guild actions |
| Plugin reads other guilds' data | In-process plugin without isolation | Worker/WASM boundary and scoped data access |

## Verification

This page is documentation-only. No bot, command or signature example was
executed in this batch, and no API limit is claimed as a number.

In a real integration:

1. Register a test command and invoke it in a test guild.
2. Send a valid and an invalid signed interaction; confirm 200 and 401.
3. Force a 429 with a test path and confirm backoff.
4. Disconnect the Gateway and confirm resume or a clean reconnect.
5. Remove a permission and confirm the command fails closed.
6. Replay the same interaction and confirm one side effect.
7. Review the current Developer Policy and Terms before release.

## Sources

- Discord developer documentation: <https://docs.discord.com/developers/intro>
- Gateway: <https://docs.discord.com/developers/topics/gateway>
- OAuth2: <https://docs.discord.com/developers/topics/oauth2>
- Application commands: <https://docs.discord.com/developers/interactions/application-commands>
- Rate limits: <https://docs.discord.com/developers/topics/rate-limits>
- Developer Policy: <https://docs.discord.com/developers/policies/developer-policy>

## Related

- `references/application-types/plugins/advanced-plugins.md` for plugin
  manifests, isolation and safe unload.
- `references/application-types/backend-services/apis-and-networking.md` for
  HTTP retries, webhooks and rate limiting.
- `references/engineering/security/quality-security.md` for threat modelling and
  secret handling.
