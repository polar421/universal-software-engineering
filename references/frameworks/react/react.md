---
title: "React: component model, state ownership and server boundaries"
topic: "frameworks/react/react"
scope: "How to structure React applications around rendering, state ownership, data fetching, server/client boundaries, testing and measured performance"
status: researched
last_verified: 2026-12-13
confidence: medium
sources:
  - https://react.dev/learn
  - https://react.dev/reference/react
  - https://react.dev/reference/rsc/server-components
  - https://react.dev/learn/thinking-in-react
related:
  - references/application-types/web/frameworks.md
  - references/application-types/web/frontend.md
  - references/application-types/web/advanced-web.md
  - references/engineering/testing/testing.md
---

# React

React is a rendering library built around a small idea: a component returns a
description of the interface for a given props and state, and React updates the
host tree to match. The difficult decisions are not JSX syntax; they are where
state lives, which code runs on the server, what crosses the client boundary,
and which cache owns each piece of data. This page covers those decisions at
implementation depth. Framework selection and comparisons remain in
`references/application-types/web/frameworks.md`.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)

## When to use this page

- Structuring a new React application, or deciding between a client-only app and
  a server-rendered meta-framework.
- Reviewing a component that re-renders too often, loses state, or shows stale
  data after a mutation.
- Adding Server Components, server functions, streaming, or a client-side data
  cache to an existing app.
- Choosing between local state, lifted state, context, an external store, the
  URL, and server state.
- Debugging hydration mismatch, effect loops, or a secret that reached the
  browser bundle.

Read `references/application-types/web/frontend.md` for browser rendering and
accessibility, and `references/application-types/web/frameworks.md` when the
question is which framework to adopt rather than how to build in React.

## The model

A React render must be pure: given the same props and state, it returns the same
element description and does not mutate values created outside the render. React
may render more than once, discard a render, or render on the server. Side
effects belong in event handlers or in an effect that synchronises with an
external system.

```text
event / server response / subscription
                |
                v
        state update scheduled
                |
                v
   render component tree (pure)
                |
                v
 reconcile previous and next elements
                |
                v
 commit host changes, run effects
```

Reconciliation compares the element type and position. A different type
unmounts the old subtree and mounts a new one; state is not preserved. Keys give
siblings a stable identity when a list is reordered, inserted into, or filtered.
An index key is only safe when the list never reorders and items have no state.

Hooks are positional. React associates hook state with the component's position
in the tree and the order of hook calls, not with variable names. A hook inside a
condition, loop, or early return changes the order and corrupts the mapping.
Custom hooks compose behaviour but do not share state unless they call a shared
store.

### State categories

| State kind | Owner | Examples | Do not copy into |
| --- | --- | --- | --- |
| Local interaction | Component | open/closed, draft text, selected tab | A global store by default |
| Shared UI state | Nearest common parent or a small store | selected rows, wizard step | Every leaf component |
| Server state | A query cache or route loader | user profile, orders, search results | `useState` plus manual refetch |
| Navigation state | URL | filters, pagination, sort, resource id | Component state that cannot be shared |
| Form state | Form library or local reducer | dirty fields, validation, submission | Derived global state |
| Derived data | Computed during render | totals, filtered lists, validity | A second state variable |

If a value can be computed from props or existing state, compute it. Duplicating
it creates two sources of truth that eventually disagree.

### Client and server environments

In an app that supports Server Components, components are server components by
default. A server component can read databases, files, and secrets, and its code
is not sent to the browser. The `"use client"` directive marks a module and its
imported client graph as client code. Client components can use state, effects,
browser APIs, and event handlers. Server components cannot use those client
features.

Props crossing from server to client must be serialisable. Functions are not
serialisable unless they are server functions marked for that purpose. A server
component can pass rendered children to a client component, which lets the client
own an interactive shell without importing the server-only implementation.
Secrets must remain in server-only modules; a client component that imports a
module containing a secret can pull that module into the browser graph.

## Working knowledge

A feature-oriented layout keeps server and client code easy to audit:

```text
src/
  app/                  routes, layouts, server components
    (shop)/
      products/
        page.tsx        server component: load and compose
        loading.tsx     streaming fallback
        error.tsx       route error boundary
  components/           shared presentational components
  features/cart/        feature components, hooks, tests
  lib/server/           database and secret-bearing modules
  lib/client/           browser-only utilities
  test/                 setup and fixtures
```

Keep the client boundary low in the tree. A page can be a server component that
loads data and renders a small client island for interaction:

```tsx
// app/products/page.tsx — server component by default
import { db } from "@/lib/server/db";
import { AddToCart } from "@/features/cart/add-to-cart";

export default async function ProductsPage() {
  const products = await db.product.findMany({ orderBy: { name: "asc" } });
  return (
    <main>
      <h1>Products</h1>
      <ul>
        {products.map((product) => (
          <li key={product.id}>
            {product.name}
            <AddToCart productId={product.id} />
          </li>
        ))}
      </ul>
    </main>
  );
}
```

```tsx
// features/cart/add-to-cart.tsx
"use client";

import { useState } from "react";

export function AddToCart({ productId }: { productId: string }) {
  const [pending, setPending] = useState(false);
  const [message, setMessage] = useState("");

  async function add() {
    setPending(true);
    try {
      const response = await fetch("/api/cart/items", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ productId, quantity: 1 }),
      });
      setMessage(response.ok ? "Added" : "Could not add");
    } finally {
      setPending(false);
    }
  }

  return (
    <button onClick={add} disabled={pending}>
      {pending ? "Adding..." : "Add to cart"}
    </button>
  );
}
```

These snippets are illustrative and were not compiled in this batch. The
important part is the boundary: the database call and product query stay on the
server; only the identifier and the interactive control enter the client bundle.

### Effects and external systems

Use an effect to synchronise with something outside React: a subscription, a
timer, a browser API, or a third-party widget. Do not use an effect to derive
state from props; derive it during render. Do not use an effect to fetch data
that a route loader or query cache can own, unless the component genuinely owns
that lifecycle.

Every effect that subscribes or starts work must return a cleanup function.
Async work needs cancellation, not just an ignored result:

```tsx
useEffect(() => {
  const controller = new AbortController();
  void loadPreview(id, controller.signal).catch((error) => {
    if (error.name !== "AbortError") reportPreviewError(error);
  });
  return () => controller.abort();
}, [id]);
```

In development, StrictMode can mount, unmount, and remount components to expose
missing cleanup. A double request is often a correct warning about an impure
effect, not a reason to remove StrictMode.

### Data fetching ownership

| Mechanism | Best fit | Cost |
| --- | --- | --- |
| Server component await | Initial data for a route; secrets stay server-side | Tied to the server render; needs loading and error boundaries |
| Route loader / server function | Data tied to navigation or a mutation | Framework-specific conventions and cache semantics |
| Client query cache | Interactive screens with refetch, polling, optimistic updates | Duplicate cache if mixed carelessly with server data |
| Local state plus `fetch` | One component, one request, no sharing | Manual loading, cancellation, invalidation, and error handling |

Choose one owner per resource. If the server render and a client cache both hold
the same resource, define which one is authoritative and how a mutation
invalidates the other. A global store is a poor server-state cache because it
has no request lifecycle, deduplication, or invalidation model.

## Testing and debugging

Test behaviour through the rendered interface, not hook internals. A component
test should render the component with the providers it needs, interact as a user
would, and assert visible output or a callback. Mock the network at the HTTP
boundary so request shape and error handling are exercised. Use an end-to-end
test for navigation, authentication, streaming, and server/client integration.

Useful checks:

- React DevTools Profiler to find expensive commits and components that render
  without a visible change.
- The browser Network panel to catch request waterfalls and duplicate fetches.
- Server logs and traces to see the server render and data calls, which the
  browser cannot show.
- A production build with source maps for stack traces; development behaviour is
  not deployment behaviour.

## Security

- Treat `dangerouslySetInnerHTML` as an HTML injection primitive. Sanitise with a
  maintained allow-list sanitiser, or render text instead.
- Validate URLs before putting them in `href` or `src`; reject `javascript:` and
  unexpected schemes. User-controlled `target="_blank"` links need
  `rel="noopener noreferrer"`.
- Enforce authentication and object-level authorisation on the server. Hiding a
  button is not authorisation.
- Keep secrets in server-only modules. Anything imported by a client component
  can be shipped to the browser; audit the bundle instead of trusting a naming
  convention.
- Server functions and route handlers are public endpoints. Validate input,
  check the request origin or CSRF token where cookie authentication is used,
  rate-limit sensitive actions, and return stable error codes without internal
  details.
- Treat server-rendered props as data, not trusted markup. Escape text and
  serialise state safely; a JSON blob inserted into a script tag needs correct
  escaping for `<`, `>`, and line separators.
- Keep dependencies reviewable. A large component ecosystem increases supply
  chain risk; pin lockfiles and review install scripts.

## Performance

Measure first. React is usually fast enough; the common costs are oversized
client bundles, request waterfalls, unnecessary client boundaries, and work that
runs on every keystroke.

- Keep server components server-side and move `"use client"` down to the
  smallest interactive island.
- Split routes and heavy widgets; do not ship an editor to a page that only
  displays text.
- Stabilise list keys and avoid recreating large trees on every render.
- Use memoisation only after a profile shows a costly render. `memo`, `useMemo`,
  and `useCallback` add comparison and dependency costs and do not fix an
  unstable data model.
- Prefer derived values over duplicated state, and prefer a reducer when several
  updates must change together.
- Use transitions for non-urgent updates that would otherwise block typing.
- Paginate or virtualise long lists; do not render ten thousand rows to prove a
  point.
- Measure LCP, INP, and CLS on the built artifact, not the development server.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| "Too many re-renders" or an endless request loop | State set during render, or an effect without a stable dependency | Move the update to an event; derive during render; fix or remove the effect |
| Component loses input state when a sibling appears | Positional identity changed, or an index key was used | Give each item a stable key; keep the component type stable |
| Handler sees an old value | Stale closure captured by a memoised callback or subscription | Use a functional update, a ref for the latest value, or re-subscribe on change |
| Hydration mismatch | Server and client rendered different dates, random values, locale output, or browser-only state | Render deterministic markup; move browser-only differences into an effect or client-only boundary |
| Secret appears in the JavaScript bundle | Server module imported by a client module | Move the import behind a server-only boundary; inspect the production bundle |
| Mutation succeeds but the page stays stale | Two data owners, or no invalidation after the write | Name one cache owner; invalidate or refetch by key after success |
| Memory or CPU grows while navigating | Subscription, timer, observer, or request not cleaned up | Return cleanup from the effect; abort requests; remove listeners |
| Context change re-renders the whole app | One large context value changes frequently | Split contexts by update frequency; use a selector-based external store |

## Verification

This batch is documentation-only. No React project was installed, compiled,
tested, or rendered. On the target project, resolve the installed React and
meta-framework versions from the lockfile, then run the project's real checks:

```bash
npm ci
npm run typecheck
npm test
npm run build
```

Serve the production build and verify a server-rendered route with JavaScript
disabled where the product promises progressive enhancement. Inspect the client
bundle for server-only module names and secrets. Test one authenticated mutation,
one failed request, and one navigation with a slow network profile. A successful
build is not evidence that hydration, caching, or authorisation works.

## Sources

- React documentation, *Learn React*: https://react.dev/learn
- React API reference: https://react.dev/reference/react
- React documentation, *Server Components*: https://react.dev/reference/rsc/server-components
- React documentation, *Thinking in React*: https://react.dev/learn/thinking-in-react

## Related

- `references/application-types/web/frameworks.md` compares React with other
  frameworks and owns the adoption decision.
- `references/application-types/web/frontend.md` covers browser rendering,
  accessibility, and frontend delivery.
- `references/application-types/web/advanced-web.md` covers full-stack
  architecture, identity, and operations.
- `references/engineering/testing/testing.md` explains how to choose test
  evidence that matches the claim.
