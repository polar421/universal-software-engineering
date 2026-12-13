---
title: "Application caching: keys, freshness and invalidation"
topic: "engineering/performance/application-caching"
scope: "How to design cache layers across browser, CDN, service, process and local storage: keys, scope, freshness, invalidation, stampede control and security"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.rfc-editor.org/rfc/rfc9111.html
  - https://developer.mozilla.org/en-US/docs/Web/HTTP/Guides/Caching
  - https://web.dev/articles/http-cache
  - https://developers.cloudflare.com/cache/
  - https://learn.microsoft.com/en-us/azure/architecture/patterns/cache-aside
related:
  - references/application-types/web/advanced-web.md
  - references/engineering/performance/advanced-performance.md
  - references/engineering/databases/databases.md
  - references/engineering/design/application-state-management.md
---

# Application caching

A cache is a copy of data kept closer to the consumer than the source of truth.
It improves latency and reduces load only when the copy is the right data for
the right scope and the staleness has a defined limit. A cache without a key
contract, a freshness policy and an invalidation path is a second database with
weaker rules.

This page owns the cross-application cache contract. The web request-path cache
topology, including browser/CDN/application layers, is developed in
`references/application-types/web/advanced-web.md`; profiling and CPU cache
behaviour are in `references/engineering/performance/advanced-performance.md`;
storage engines and materialised views are in
`references/engineering/databases/databases.md`. Read those for their mechanics.
This page decides what may be cached, under which key, for how long, and how it
is invalidated across app types.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Platform notes](#platform-notes)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Adding a cache in a browser, CDN, service, desktop app or local database.
- A stale value is shown after a write, or one user sees another user's data.
- A hot key expires and every request hits the database at once.
- The team cannot say what the cache key contains or who invalidates it.
- A cache is being used to hide a slow query instead of fixing it.
- An offline copy and a server cache disagree about which is authoritative.

## The model

Every cache entry needs six properties:

| Property | Question | Failure if missing |
| --- | --- | --- |
| Source of truth | Which store is authoritative? | The cache becomes an accidental primary database |
| Key | What exactly identifies this value? | Wrong user, tenant, locale or version is served |
| Scope | Who may receive it? | Private data leaks through a shared cache |
| Freshness | How long may it be stale? | Users see outdated or illegal state |
| Invalidation | What removes or replaces it? | Writes appear to succeed but reads stay old |
| Failure policy | What happens when the cache is down? | An outage becomes a correctness or availability failure |

### Layers and ownership

| Layer | Typical owner | Key includes | Best for | Main risk |
| --- | --- | --- | --- | --- |
| Browser HTTP cache | Browser | URL, method, `Vary` headers | Static assets, public GETs | Private response cached as public |
| CDN/edge | CDN configuration | URL, host, selected headers/query | Public content and assets | Purge delay, poisoning, wrong tenant key |
| Reverse proxy | Service/platform | Path, host, headers | Repeated public API reads | Shared cache of authenticated responses |
| Process memory | Application | Domain id and scope | Hot, small, recomputable values | Per-instance inconsistency |
| Shared cache | Cache service | Domain key and tenant | Cross-instance reads and sessions | Network dependency, eviction |
| Local disk/database | Client app | Entity id, user/workspace, schema | Offline reads and drafts | Stale data after sync, encryption |
| Materialised view | Database | Query/tenant scope | Expensive aggregates | Refresh cost and read-after-write lag |

The cache should sit beside the source of truth, not replace it. A read path can
consult the cache first, but the write path must update or invalidate the source
and the cache in a defined order.

### Freshness is a product decision

Define a staleness budget: how old a value may be before the product is wrong.
A public image can tolerate hours. A balance, permission check or inventory count
may tolerate zero. That budget determines TTL, validation and whether a cache is
allowed at all.

Three useful freshness modes:

- **Immutable/versioned:** content at a versioned URL never changes. Cache for a
  long time and change the URL on release.
- **Validated:** the client may keep a copy but revalidates with `ETag` or
  `Last-Modified` before use.
- **Time-bounded:** a value is accepted as fresh for a fixed TTL. This is the
  easiest and the easiest to get wrong.

### Invalidation is part of the write path

Invalidation options, from simplest to strongest:

1. **Expiry only.** Accept bounded staleness; no event needed.
2. **Delete after write.** Write the source, then delete or update the cache key.
3. **Versioned key.** Include a version or generation in the key; readers use the
   new version and old entries expire.
4. **Event-driven purge.** Publish an invalidation event through an outbox or
   change feed and purge by key/tag.
5. **Write-through.** Update source and cache together. It is only as safe as the
   transaction or retry that covers both.

Deleting after a database commit is common because it avoids caching a value
that a concurrent transaction will immediately overwrite. The delete can still
fail; a retry or short TTL must cover it. Do not write the new value to the cache
before the source commit unless the inconsistency is acceptable.

## Working knowledge

### HTTP cache headers

For public, versioned assets:

```http
Cache-Control: public, max-age=31536000
ETag: "asset-v42"
```

For a private API response that may be held only by the browser:

```http
Cache-Control: private, max-age=30
Vary: Accept-Encoding
ETag: "order-123-v7"
```

For sensitive data that must not be stored:

```http
Cache-Control: no-store
```

`public` allows shared caches; `private` forbids shared caching but allows the
browser. `s-maxage` applies to shared caches. `no-cache` means revalidate before
use, not "do not store". `no-store` means do not store. These are different
directives and should not be used interchangeably.

RFC 9111 defines freshness, validation and the `Vary` mechanism. `Vary` is part
of the cache key: if the response changes by `Accept-Language`, a cache that
ignores it will serve the wrong language. Do not add a header to `Vary` unless
the representation really depends on it; every value creates another cache
variant.

### Cache-aside read path

```text
read(key):
  value = cache.get(key)
  if value is not None:
      return value, hit
  value = source.load(key)
  if value is not None:
      cache.set(key, value, ttl=policy(key))
  else:
      cache.set(key, NEGATIVE, ttl=short)
  return value, miss
```

The example is pseudocode and was not executed. The important decisions are the
key, the TTL policy and what happens when the loader fails. Do not cache a
loader exception as a permanent negative result; use a short negative TTL and a
clear error path.

### Cache keys

A key must include every input that changes the representation:

```text
tenant:{tenant_id}:user:{user_id}:order:{order_id}:v{schema_version}
public:product:{product_id}:locale:{locale}:currency:{currency}
asset:{content_hash}
```

Rules:

- Scope private data by tenant and user, not only by record id.
- Include locale, currency, timezone or feature variant when the response varies.
- Include a schema or projection version when the shape can change.
- Hash long or untrusted components; do not build a key by concatenating raw
  user input without a delimiter and length discipline.
- Keep keys stable across instances. A process-local counter is not a global key.
- Avoid hot keys that concentrate all traffic on one shard.

### Stampede and hot keys

A popular key expiring under load can send every request to the source at once.
Mitigations:

| Technique | How it works | Cost |
| --- | --- | --- |
| Single-flight | One loader per key; others wait for its result | Waiters need a timeout and error path |
| Short lock | One worker refreshes; others serve stale or wait | Lock expiry and failure handling |
| Probabilistic early refresh | Some requests refresh before expiry | More refresh traffic, smoother load |
| Stale-while-revalidate | Serve stale briefly while one refresh runs | Bounded staleness must be acceptable |
| TTL jitter | Spread expirations across a window | Slightly less predictable freshness |

A lock without a timeout can turn a slow source into a stuck cache. A
stale-while-revalidate policy is wrong for values that must be correct at the
moment of the read.

### Local caches and offline copies

A local cache is still a cache. It needs a version, an eviction policy and a
clear relationship with the server:

- store the entity id and a schema/projection version;
- distinguish a cached read from an unsynced local write;
- encrypt personal or secret data at rest;
- bound disk and memory use; evict least-useful entries, not random files;
- invalidate on logout, account switch and permission change;
- show stale/offline state instead of pretending the copy is current.

Offline-first applications make the local store authoritative for local edits
and use the network as a replication channel. That is a different contract from
a read cache. Do not let a read cache silently accept writes that the sync layer
does not know about.

### What not to cache

- Authorization decisions that depend on current group membership, unless the
  cache is scoped and invalidated by the identity provider.
- Balances, inventory, seat maps and prices during a transaction, unless the
  write path uses a versioned conditional update.
- CSRF tokens, session ids or personal data in a shared cache.
- Whole responses whose body depends on an unkeyed cookie or header.
- Errors caused by a client-specific bad request.
- Large objects that evict the working set and are rarely reused.

## Platform notes

- **Browser:** the HTTP cache is shared by tabs and can serve a response after a
  reload. Use versioned asset URLs and explicit `Cache-Control`; do not rely on
  clearing the cache as a deployment strategy.
- **CDN:** cache rules, cache keys and purge APIs are provider-specific. Test the
  actual key and purge path, not only the origin headers. A purge that takes
  minutes is not an invalidation mechanism for a just-completed write.
- **Desktop:** a local cache can outlive an update. Version its schema and delete
  incompatible entries instead of deserialising unknown data.
- **Mobile:** the OS may evict caches; never make correctness depend on a cache
  file. Store durable offline data in the app database and keep caches
  disposable.
- **Services:** a process-local cache is per instance. If response consistency
  across instances matters, use a shared cache or make the stale window visible.

## Testing and debugging

| Test | Expected result |
| --- | --- |
| Cold cache | First read misses, loads source and stores the value |
| Warm cache | Second read hits the same key and returns the same shape |
| Write then read | New value is visible within the stated freshness budget |
| Tenant isolation | A key from tenant A never returns tenant B data |
| Header variance | Different `Accept-Language`/encoding variants do not collide |
| Expiry | Entry is gone or revalidated after TTL |
| Source failure | Cache miss fails safely; stale policy is explicit |
| Stampede | Concurrent misses produce bounded source load |
| Eviction | Working set survives; cache does not grow without bound |
| Logout/account switch | Private entries are cleared or unreachable |

Useful checks:

```bash
# Inspect cache headers and age.
curl -sSI https://example.test/assets/app.v42.js | \
  grep -iE 'cache-control|etag|age|vary'

# Conditional request: expect 304 when the representation is unchanged.
curl -sS -o /dev/null -w '%{http_code}\n' \
  -H 'If-None-Match: "app-v42"' \
  https://example.test/assets/app.v42.js

# Compare two identities; a shared cache must not return the same private body.
curl -sS -H "Authorization: Bearer $USER_A" https://example.test/api/me
curl -sS -H "Authorization: Bearer $USER_B" https://example.test/api/me
```

For an application cache, instrument hit, miss, load time, source error,
eviction and stale-serve counts. A high hit rate can still be wrong if the key
is too broad.

## Security

- Cache private responses only with a private scope. A shared cache keyed only by
  URL is a data-leak risk.
- Treat cache keys as security boundaries: tenant, user, role and permission
  changes must invalidate or bypass entries.
- Validate and canonicalise URLs before using them as keys. Cache poisoning can
  turn an unkeyed header or path normalisation difference into a stored attack.
- Do not cache `Set-Cookie`, authorization exchanges, CSRF tokens or password
  reset responses in a shared cache.
- Encrypt local caches that contain personal data. A cache file is still data at
  rest.
- Clear private caches on logout, account switch and role change. A stale
  permission cache can outlive the revocation.
- Cap cache size and entry size. An attacker-controlled key space can exhaust
  memory or disk.

## Performance

Measure the cache, not only the endpoint:

| Metric | Why it matters |
| --- | --- |
| Hit ratio by key class | A global ratio hides a cold or poisoned hot key |
| Source load on miss | The cache must reduce source work, not move it |
| p50/p95/p99 latency | A cache can improve the average and worsen the tail |
| Stale-serve rate | Too much stale data may violate the product contract |
| Eviction rate | High eviction means the working set does not fit |
| Memory/disk usage | Unbounded caches become outages |
| Refresh duration | A slow refresh extends the stale window |

Caching a slow query can hide an index problem. Measure the source path with the
cache disabled before choosing a TTL. A cache that reduces p50 but leaves p99
dominated by misses or refreshes has not solved the tail.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Old value after save | Write path does not invalidate or version the key | Delete/update after commit; add a bounded TTL |
| User sees another user's data | Key omits tenant/user or private response is public | Scope the key; use `private`/`no-store` |
| Language or currency mix-up | `Vary` missing or key omits locale | Add the dimension to the key and test variants |
| Database overload at expiry | Hot key stampede | Single-flight, jitter, stale-while-revalidate |
| Cache hit rate high but errors high | Negative or error response cached too long | Short negative TTL; do not cache 5xx |
| Memory grows without bound | No size limit or eviction | Bound entries and bytes; monitor evictions |
| Cache works locally, not across instances | Process-local cache with no shared invalidation | Shared cache or explicit consistency contract |
| Offline edit disappears | Read cache used as a write store | Separate cache from durable local data |
| Rollout serves mixed versions | HTML and assets cached with same policy | Version assets, keep old hashes during rollout |

## Verification

A cache design is ready when the following are demonstrated:

1. The key includes every input that changes the representation, and a test
   proves tenant and user isolation.
2. A write is followed by a read within the stated freshness budget; the result
   is the new value or a documented stale response.
3. Expiry and purge are tested against the real cache layer, not only a fake.
4. A concurrent miss test shows bounded source load, not a stampede.
5. A source outage leaves the application in a defined state: fail, serve stale
   with a warning, or use a durable local copy.
6. The cache size limit, eviction and metrics are visible in the target
   environment.
7. Sensitive data is absent from shared caches and encrypted in local caches.

Record which layer was tested: browser, CDN, application memory, shared cache or
local database. A unit test of a cache wrapper does not prove the deployed
cache key or purge path.

## Sources

- RFC 9111, *HTTP Caching*: <https://www.rfc-editor.org/rfc/rfc9111.html>
- MDN Web Docs, *HTTP caching*: <https://developer.mozilla.org/en-US/docs/Web/HTTP/Guides/Caching>
- web.dev, *Prevent unnecessary network requests with the HTTP Cache*: <https://web.dev/articles/http-cache>
- Cloudflare, *Cache*: <https://developers.cloudflare.com/cache/>
- Microsoft Learn, *Cache-Aside pattern*: <https://learn.microsoft.com/en-us/azure/architecture/patterns/cache-aside>

## Related

- `references/application-types/web/advanced-web.md` — request-path cache
  topology, headers, browser/CDN/application layers and deployment.
- `references/engineering/performance/advanced-performance.md` — profiling,
  cache hardware behaviour and measurement discipline.
- `references/engineering/databases/databases.md` — indexes, query plans,
  materialised views and source-of-truth storage.
- `references/engineering/design/application-state-management.md` — separating
  server cache, local durable state and UI state.
