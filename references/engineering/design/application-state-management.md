---
title: "Application state management: ownership, lifetime and persistence"
topic: "engineering/design/application-state-management"
scope: "How to decide where application state lives, which copy is authoritative, when it is persisted, and how UI, domain, server and local state stay consistent across app types"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://react.dev/learn/managing-state
  - https://developer.android.com/topic/architecture/ui-layer
  - https://developer.apple.com/documentation/swiftui/managing-model-data-in-your-app
  - https://redux.js.org/usage/structuring-reducers/normalizing-state-shape
  - https://tanstack.com/query/latest/docs/framework/react/overview
related:
  - references/application-types/desktop/advanced-desktop.md
  - references/application-types/web/advanced-web.md
  - references/application-types/mobile/advanced-mobile.md
  - references/engineering/design/ui-ux.md
---

# Application state management

State is any data whose value can change while the application runs. The hard
part is not storing it; it is deciding which copy is authoritative, which copies
are derived, which lifetime each value has, and what happens when two writers
disagree. Most state bugs are not framework bugs. They are duplicate ownership:
the same fact is stored in a component, a global store, a URL and a server cache,
and one copy is updated while the others go stale.

This page owns the cross-application state contract. Platform pages own their
state holders: desktop document and window state is in
`references/application-types/desktop/advanced-desktop.md`, mobile lifecycle and
process death are in `references/application-types/mobile/advanced-mobile.md`,
and browser state and hydration are in
`references/application-types/web/advanced-web.md`. Read those for API names and
platform mechanics; use this page to decide ownership, persistence and
reconciliation.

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

- Adding state to a new screen, document, workflow or background job.
- Two components show different values for the same object.
- A refresh loses a draft, or a process restart restores the wrong selection.
- Client state, server cache and URL state disagree after a mutation.
- An undo, optimistic update or offline queue needs a defined source of truth.
- A state library is being chosen, and the decision is not yet about ownership.

## The model

Classify state by **who owns it**, **how long it lives** and **whether it can be
recomputed**. The category determines the storage, not the framework.

| State | Owner | Lifetime | Authoritative copy | Example |
| --- | --- | --- | --- | --- |
| Ephemeral UI | Component or view | Until unmount or hide | Itself | Open menu, hover, scroll offset |
| Form draft | Screen or document | Until submit, discard or crash | Local draft store | Unsaved text, selected rows |
| Navigation | Router or app shell | Until navigation or restart | URL or route model | Page, filter, tab, sort |
| Server cache | Data layer | Until invalidated or evicted | Server | Account, order, issue |
| Domain state | Domain model | Until persisted or closed | Domain store or aggregate | Cart total, document invariants |
| Local durable | Local database or file | Across restarts | Local store | Offline records, settings |
| Session/auth | Auth boundary | Until logout or expiry | Server plus secure session | User id, tenant, scopes |
| Operational | Process or service | Process lifetime | Runtime | Connection pool, job queue |

A value should have one authoritative copy. Other copies are caches, projections
or drafts with an explicit reconciliation rule. "Keep it in both places for
speed" is a decision to solve consistency later; only accept it when the
inconsistency has a bounded, visible behaviour.

### State flow

Use unidirectional data flow unless the platform makes it impossible:

```text
event -> command/action -> reducer or use case -> new state
                                      |
                                      +-> persistence or side effect
state -> view/model -> user event
```

The UI renders state and sends intent. It does not mutate the domain store
directly. A shared state holder exposes immutable snapshots or observable values;
derived values are computed from the source instead of stored again.

This mirrors the Android UI-layer guidance: the state holder receives events,
produces UI state, and the UI observes it. React describes the same rule as
avoiding redundant state and lifting shared state to the closest common owner.
SwiftUI's observation model tracks the properties a view actually reads; a view
does not need a second copy just to react to a change.

### State lifetime and persistence

Ask four questions for every value:

1. **Can it be recomputed?** If yes, do not persist it as authoritative state.
2. **Must it survive a crash?** If yes, it belongs in durable storage with a
   schema and migration path.
3. **Must it survive navigation?** Put it in the route, a parent holder or a
   document model, not in a component that unmounts.
4. **Is it shared across users or devices?** If yes, the server owns it and the
   client holds a cache with a freshness policy.

| Need | Wrong default | Better default |
| --- | --- | --- |
| Preserve a filter across refresh | Component state | URL query parameter |
| Preserve a document after crash | In-memory store | Journal or versioned local file |
| Share server data across screens | Copy into global store | Server-state cache with keys |
| Keep a large list snappy | Deep-copy on every update | Normalised entities and selectors |
| Support undo | Store every full snapshot | Commands or bounded snapshots |
| Offline edits | Re-fetch and overwrite | Local outbox plus conflict policy |

### Normalisation and duplication

Relational data becomes duplicated when nested objects are copied into several
parents. Normalise entities by id and keep a separate collection for ordering or
membership. Redux's normalisation guidance describes the useful shape: one lookup
keyed by id plus a list of ids. The idea applies beyond Redux.

```text
entities: {
  projects: { "p1": { id, name, ownerId }, ... },
  tasks:    { "t1": { id, projectId, title, status }, ... }
}
collections: {
  projectOrder: ["p1", "p2"],
  tasksByProject: { "p1": ["t1", "t2"] }
}
```

A mutation updates one entity. Views select the entity and the membership they
need. If the backend returns a full aggregate, map it into entities at the data
boundary; do not let every screen keep its own nested copy.

## Working knowledge

### A state contract for one feature

```text
Feature: issue detail

Authoritative:
  - issue record on the server
  - current user's permission on the server

Local durable:
  - unsent comment draft, keyed by issue id and user id
  - last selected tab, if the product wants it restored

URL:
  - issue id, active tab, comment anchor

Derived:
  - canEdit = permission includes "issue:write"
  - visibleComments = comments matching the active filter

Ephemeral:
  - hovered comment, open menu, text selection
```

Write this table before choosing a state library. The library is an
implementation detail; the ownership table is the design.

### Finite states, not booleans

A screen that can be loading, empty, ready, stale, offline and failed should not
use independent `isLoading`, `hasError` and `isEmpty` booleans. They can all be
true at once. Use a tagged union or a state machine:

```typescript
type LoadState<T> =
  | { status: "idle" }
  | { status: "loading"; previous?: T }
  | { status: "ready"; data: T; stale: boolean }
  | { status: "error"; message: string; retryable: boolean };

type IssueEvent =
  | { type: "load"; issueId: string }
  | { type: "loaded"; issue: Issue }
  | { type: "failed"; message: string; retryable: boolean }
  | { type: "refresh" };
```

The example is illustrative and was not executed. Its value is the exhaustive
state set: the renderer must decide what to show for every state, and impossible
combinations cannot be represented by accident.

### Server state is not client state

Server state is persisted remotely, can change without the client, requires
asynchronous fetching and can be stale. TanStack Query calls this out directly:
server state needs caching, deduplication, background refresh and invalidation,
which are different from local UI state.

Keep server state in a data layer with:

- a stable key that includes tenant, user scope and resource id;
- a freshness policy (`staleTime`, refetch trigger, cache lifetime);
- request cancellation when the key changes;
- mutation invalidation or optimistic update with rollback;
- a visible stale/offline indicator where correctness matters.

Do not copy query results into a global client store and then update both. If a
screen needs a derived value, select it from the cache. If a mutation changes
several resources, invalidate by key or update the cache in one transaction.

### URL and navigation state

State that a user expects to share, bookmark or restore belongs in the URL:
resource id, filter, sort, page, active tab and, sometimes, a selected item.
Keep secrets, large payloads and sensitive drafts out of the URL. Avoid storing
transient hover or unsaved text in history entries.

On mobile, deep links are external input. Parse them into a route, validate the
target and authorization, then navigate. Do not let a link construct an
arbitrary internal object graph. A restored route is a request to show a screen,
not proof that the user may see its data.

### Drafts and optimistic updates

An optimistic update shows the expected result before the server confirms it.
It needs:

1. a client-generated operation id;
2. a rollback value or a server-confirmed snapshot;
3. a pending indicator that is visible when the operation matters;
4. idempotent retry;
5. a conflict path when the server rejects the change.

For a draft, separate **local editing state** from the last saved server value.
Store the draft under a stable key and timestamp. On reconnect, do not silently
overwrite a newer server value: show the conflict, offer a merge or let the user
choose. Last-write-wins is acceptable for low-value preferences, not for money,
permissions or inventory.

### Undo and history

Choose one model:

| Model | Best for | Cost |
| --- | --- | --- |
| Full snapshot | Small documents, simple state | Memory grows with history |
| Inverse command | Large documents, precise operations | Every command needs a correct inverse |
| Event log | Collaborative or auditable state | Replay and schema evolution |
| Server-side history | Multi-device or regulated data | Network and retention cost |

Bound the history. An unbounded undo stack is a memory leak with a friendly
button. Decide whether undo survives navigation, restart or sync; most apps
should clear it on restart unless the history is durable by design.

### Persistence schema

Every persisted state needs a version and a migration path:

```text
state_version = 2
saved_at = <logical timestamp>
route = ...
draft = ...
```

On load:

1. parse the envelope;
2. reject or isolate a newer version;
3. migrate older versions in order;
4. validate required fields;
5. discard derived fields;
6. mark incomplete operations for recovery.

Do not persist runtime handles, promises, DOM nodes, database connections or
secret values. Persist identifiers and reconstruct services at startup.

## Platform notes

- **Desktop:** keep document state separate from window state. A document can be
  open in two windows; a window can switch documents. Persist geometry and
  preferences in the platform store, document content in the document store, and
  secrets in the keyring.
- **Web:** URL, server cache and component state have different lifetimes. During
  hydration, the first client render must match the server's initial state;
  move time, randomness and locale reads after mount. Avoid storing server data
  in a global store that is not invalidated by mutations.
- **Mobile:** process death can remove all in-memory state. Save a small route
  and draft key, not a large object graph. The UI holder survives configuration
  changes, not process death; durable data belongs in a database or file.
- **Services:** request state is not application state. Keep per-request context
  explicit, scope caches by tenant and user, and do not share mutable state
  between workers without a defined consistency model.

## Testing and debugging

| Test | What it proves |
| --- | --- |
| Reducer/state-machine tests | Every event produces a legal state; invalid transitions fail |
| Property tests | Normalisation and merge rules preserve invariants |
| Component tests | Each loading/empty/error/stale state renders distinctly |
| Cache-key tests | Tenant and user scope cannot collide |
| Optimistic rollback | A rejected mutation restores the previous visible value |
| Process death | A restored route and draft match the last durable checkpoint |
| Offline/reconnect | Queued writes reconcile once, without duplication |
| Undo boundary | History is bounded and clears at the documented event |
| Memory test | Repeated navigation does not retain old screens or listeners |

Debug by inspecting transitions, not only final values. Log the event name,
entity id, previous state category and new state category; never log the full
state object, which may contain personal data or secrets.

Useful checks:

```bash
# Web: inspect storage size and keys during a session.
# DevTools -> Application -> Storage; clear one key and reproduce the bug.

# Android: force process death, then restore.
adb shell am kill com.example.app

# Desktop: launch with a fresh config and a copied data directory.
# Confirm the route and draft restore without a warm cache.
```

## Security

- State that contains tokens, personal data or tenant identifiers must not be
  written to logs, analytics, URLs or unencrypted local storage.
- Scope every cache key by tenant and user where data is not public. A cache hit
  that crosses a tenant boundary is a data breach.
- Re-check authorization when restoring a route or replaying a queued mutation.
  A saved screen is not a capability.
- Treat loaded state as untrusted if it can be modified by a user, another app or
  an older version. Validate before applying.
- Clear sensitive state on logout, account switch and permission change.
- Keep secrets out of general-purpose state containers that are serialised for
  debugging, persistence or crash reports.

## Performance

- Derive instead of duplicating; less state means fewer updates and fewer stale
  copies.
- Select the smallest value a view needs. A selector that returns a new object on
  every call defeats memoisation.
- Normalise large collections and index by id. Avoid deep clones on every change.
- Batch updates that belong to one user action so the UI renders once.
- Bound caches, undo history and event logs. Measure retained memory after
  repeated navigation.
- Keep server-state refresh out of the render path; stale-while-revalidate is a
  policy, not a reason to block the first paint.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Two screens show different values | Duplicated authoritative state | Choose one owner; make the other a selector |
| Refresh loses a draft | Draft stored only in component memory | Persist a keyed draft or route state |
| Stale data after a mutation | Server cache not invalidated | Invalidate by key or update atomically |
| Impossible UI combination | Independent booleans | Tagged union or state machine |
| Undo restores the wrong thing | Inverse command does not cover all effects | Snapshot or a complete command inverse |
| Memory grows after navigation | Unbounded store, listeners or history | Scope lifetime; remove subscriptions; cap history |
| Cross-tenant data appears | Cache key omits tenant | Include tenant and user in every key |
| Restored screen bypasses auth | Route treated as permission | Re-check session and authorization on restore |
| Optimistic update flickers | Rollback to an old snapshot | Keep the confirmed value and the pending overlay separate |

## Verification

Verify the ownership table, not only the UI:

1. For every state category, name the authoritative store and the persistence
   lifetime in code review.
2. Run the reducer or state-machine tests for every legal and illegal transition.
3. Force process death and cold start; the restored route and draft must match
   the last checkpoint and must not duplicate a queued write.
4. Change tenant, user or permission while a cached screen is open; the old data
   must not remain visible.
5. Reject an optimistic mutation and confirm the visible state rolls back once.
6. Navigate repeatedly and measure retained memory and listener counts.
7. Inspect storage, URLs and logs for secrets and personal data.

A state library that passes its own tests does not prove the application's
ownership model. The evidence is the transition, the restored data and the
authorization boundary.

## Sources

- React, *Managing State*: <https://react.dev/learn/managing-state>
- Android Developers, *UI layer*: <https://developer.android.com/topic/architecture/ui-layer>
- Apple Developer, *Managing model data in your app*: <https://developer.apple.com/documentation/swiftui/managing-model-data-in-your-app>
- Redux, *Normalizing State Shape*: <https://redux.js.org/usage/structuring-reducers/normalizing-state-shape>
- TanStack Query, *Overview*: <https://tanstack.com/query/latest/docs/framework/react/overview>

## Related

- `references/application-types/desktop/advanced-desktop.md` — document state,
  commands, undo, window state and settings on desktop.
- `references/application-types/web/advanced-web.md` — rendering, hydration,
  URL state, server cache and request-path consistency.
- `references/application-types/mobile/advanced-mobile.md` — lifecycle,
  process death, saved state and offline data on mobile.
- `references/engineering/design/ui-ux.md` — visible states, forms, navigation
  and interface behaviour that consume application state.
