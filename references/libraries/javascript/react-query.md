---
title: "TanStack Query: server state, cache keys and mutations"
topic: "libraries/javascript/react-query"
scope: "How to model server state with TanStack Query: query keys, freshness, invalidation, mutations, optimistic updates, SSR and tests"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://tanstack.com/query/latest/docs/framework/react/overview
  - https://tanstack.com/query/latest/docs/framework/react/guides/query-keys
  - https://tanstack.com/query/latest/docs/framework/react/guides/query-invalidation
  - https://tanstack.com/query/latest/docs/framework/react/guides/mutations
  - https://tanstack.com/query/latest/docs/framework/react/guides/optimistic-updates
  - https://tanstack.com/query/latest/docs/framework/react/guides/ssr
related:
  - references/application-types/web/frontend.md
  - references/application-types/web/frameworks.md
  - references/application-types/web/advanced-web.md
---

# TanStack Query

TanStack Query, still commonly called React Query, manages **server state** in a
client application. It does not replace local component state or a global store.
It owns a cache keyed by serialisable query keys, tracks freshness, deduplicates
in-flight requests, retries failures and coordinates mutations with cached data.

The hard part is not calling `useQuery`. It is deciding which key identifies a
piece of server data, how long it may be trusted, and which mutations make it
wrong.

## When to use this page

- A component fetches data with `useEffect` and manages loading, error and race
  conditions by hand.
- Two components request the same resource and should share one request.
- A mutation must update, invalidate or optimistically change cached lists.
- The app needs SSR or hydration without a second, incompatible cache.
- Tests pass alone but fail when queries share a cache.

For rendering and accessibility, read
`references/application-types/web/frontend.md`. For the full request path and
caching topology, read `references/application-types/web/advanced-web.md`.

## The model

A query has five identities:

| Part | Meaning |
| --- | --- |
| Query key | Serialisable array that uniquely names the data |
| Query function | Async function that resolves or throws |
| Observer | The component or caller watching a key |
| Cache entry | Data, error, status, timestamps and fetch metadata |
| Query client | The cache and policy owner shared by the app |

The key is the cache address. The query function is the loader. Two observers
with the same key share one cache entry and, within the deduplication window,
one in-flight request.

```text
useQuery({ queryKey: ['invoice', id], queryFn })
                    |
             QueryClient cache
             ['invoice', 42] -> { data, status, dataUpdatedAt }
                    |
          +---------+---------+
          v                   v
     <InvoiceHeader>     <InvoiceLines>
```

Freshness and retention are separate. **`staleTime`** is how long data is
considered fresh; fresh data is served without a background refetch on mount or
focus. **`gcTime`** is how long an unused entry is retained before garbage
collection. A query can be `pending`, `error` or `success`, and independently
`fetching`; use `isFetching` for the network indicator and `isPending` for "no
data yet".

## Working with the cache

Create one client per browser session, not one per component.

```tsx
const queryClient = new QueryClient({
  defaultOptions: {
    queries: { staleTime: 30_000, retry: 2, refetchOnWindowFocus: true },
  },
});
```

These defaults are illustrative. A live dashboard and a settings page do not
need the same freshness. Set `staleTime` per query where the rate of change is
known.

### Keys are part of the API

A key must contain every variable that changes the query result. Array order
matters; object property order does not, because keys are hashed
deterministically. `undefined` properties are ignored, so do not rely on them.

```tsx
const invoiceKeys = {
  all: ["invoices"] as const,
  list: (filters: InvoiceFilters) => ["invoices", "list", filters] as const,
  detail: (id: string) => ["invoices", "detail", id] as const,
};
```

A key factory keeps list and detail keys related without making them identical.
Include tenant, user or organization scope in every key. A cache shared across
logout is a data leak.

The query function must throw on HTTP failure. `fetch` resolves for 404 and 500;
returning that response as data puts an error in the success cache.

```ts
async function fetchInvoice(id: string, signal: AbortSignal) {
  const response = await fetch(`/api/invoices/${encodeURIComponent(id)}`, {
    signal,
    headers: { Accept: "application/json" },
  });
  if (!response.ok) throw new Error(`invoice ${id}: HTTP ${response.status}`);
  return response.json();
}
```

Pass the provided `signal` to `fetch` so an unmounted or superseded query can be
cancelled. Deduplication does not make an arbitrary query function safe to run
twice.

### Invalidation and mutations

Invalidation marks matching queries stale; active observers refetch and inactive
entries refetch on their next mount.

```tsx
await queryClient.invalidateQueries({ queryKey: invoiceKeys.all });
```

Prefer targeted invalidation over clearing the cache. A mutation is an action
with side effects and does not share the query cache automatically.

```tsx
const mutation = useMutation({
  mutationFn: updateInvoice,
  onSuccess: (_data, variables) => {
    queryClient.invalidateQueries({ queryKey: invoiceKeys.all });
    queryClient.invalidateQueries({ queryKey: invoiceKeys.detail(variables.id) });
  },
});
```

Invalidate both the affected detail and any list whose ordering or aggregates
may have changed. If the server returns the updated record, `setQueryData` can
write it directly, but list queries still need invalidation.

### Optimistic updates

An optimistic update writes the expected result before the server confirms it.
It must be reversible.

```tsx
useMutation({
  mutationFn: updateTodo,
  onMutate: async (next) => {
    await queryClient.cancelQueries({ queryKey: ["todos"] });
    const previous = queryClient.getQueryData<Todo[]>(["todos"]);
    queryClient.setQueryData<Todo[]>(["todos"], (current = []) =>
      current.map((todo) => (todo.id === next.id ? { ...todo, ...next } : todo)),
    );
    return { previous };
  },
  onError: (_error, _next, context) => {
    if (context?.previous) queryClient.setQueryData(["todos"], context.previous);
  },
  onSettled: () => queryClient.invalidateQueries({ queryKey: ["todos"] }),
});
```

`cancelQueries` prevents an in-flight refetch from overwriting the optimistic
value. `onMutate` returns the rollback context; `onError` restores it;
`onSettled` reconciles with the server. Use this only when the UI benefit is
real. A spinner is simpler and safer for financial or destructive operations.

### SSR and hydration

Create a fresh `QueryClient` per request. Do not share one across requests: the
cache contains user-specific data. Prefetch on the server, `dehydrate` the
client, and wrap the tree in `HydrationBoundary`. `staleTime` decides whether the
client refetches immediately. Serialise only what this user is allowed to see; a
server cache containing another tenant's data must never be dehydrated into this
response.

## Testing, security and performance

Use a new `QueryClient` for each test, with retries disabled and a `gcTime` set
for the test. Sharing a client leaks entries and makes failures order-dependent.
Mock at the network boundary, not at `useQuery`, so keys and invalidation are
exercised. Assert request counts and cache state.

Test the same key from two components, a different key for a different record,
an HTTP error becoming `error`, detail and list invalidation after a mutation,
optimistic rollback, logout clearing tenant data, and SSR hydration not
refetching fresh data.

The cache is application data. Scope keys by tenant and user, clear the client on
logout or account switch, and do not persist it to `localStorage` without
encryption and expiry. Never put access tokens, passwords or personal data in
query keys. Validate and encode URL parameters; a key is not an authorization
check.

Use `select` so a component subscribes only to the slice it renders. Keep keys
granular enough to avoid refetching a whole list for one record, but not so
granular that every row becomes a request. Use `placeholderData` for pagination,
not as fake freshness. Tune `staleTime` from the data's change rate: zero
everywhere causes request storms; infinity everywhere produces stale screens.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Two components fetch twice | Different keys or different clients | Share one provider and one key factory |
| Data never refreshes | `staleTime` too long or no invalidation | Set freshness from the change rate |
| Old data after mutation | List query not invalidated | Invalidate list and detail keys |
| Optimistic UI sticks after error | No rollback context | Restore `previous` in `onError` |
| Error rendered as data | Query function did not throw | Check `response.ok` and throw |
| Cache leak after logout | Client survives; keys lack user scope | Clear the cache on identity change |
| SSR sends another user's data | Shared client across requests | Create a client per request |
| Test order changes results | Shared cache between tests | New client per test; disable retries |

## Verification

This page is documentation-only. No example was built, run or tested in this
batch, and no performance number is claimed.

In a real app, use the network panel and query devtools: confirm two consumers
share one request, a filter change creates a new key, a mutation updates detail
and list, a failed mutation rolls back, an account switch removes old data, and
an SSR payload contains no other tenant's data. Resolve the installed TanStack
Query version and read its migration guide before changing option names.

## Sources

- TanStack Query overview: <https://tanstack.com/query/latest/docs/framework/react/overview>
- Query keys: <https://tanstack.com/query/latest/docs/framework/react/guides/query-keys>
- Invalidation: <https://tanstack.com/query/latest/docs/framework/react/guides/query-invalidation>
- Mutations: <https://tanstack.com/query/latest/docs/framework/react/guides/mutations>
- Optimistic updates: <https://tanstack.com/query/latest/docs/framework/react/guides/optimistic-updates>
- SSR and hydration: <https://tanstack.com/query/latest/docs/framework/react/guides/ssr>

## Related

- `references/application-types/web/frontend.md` for rendering, accessibility
  and browser performance.
- `references/application-types/web/frameworks.md` for choosing the React
  meta-framework around the cache.
- `references/application-types/web/advanced-web.md` for auth, API contracts and
  end-to-end caching.
