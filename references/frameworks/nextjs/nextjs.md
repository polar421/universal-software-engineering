---
title: "Next.js: App Router, caching and server/client boundaries"
topic: "frameworks/nextjs/nextjs"
scope: "How Next.js App Router rendering, server and client components, caching, deployment and security interact in production applications"
status: researched
last_verified: 2026-12-13
confidence: medium
sources:
  - https://nextjs.org/docs
  - https://nextjs.org/docs/app/getting-started/server-and-client-components
  - https://nextjs.org/docs/app/getting-started/caching
  - https://nextjs.org/docs/app/getting-started/deploying
related:
  - references/application-types/web/frameworks.md
  - references/application-types/web/advanced-web.md
  - references/engineering/deployment/ci-cd-and-release.md
---

# Next.js

Next.js is a React meta-framework that adds file-system routing, server
rendering, static generation, route handlers, server functions, and a build and
deployment model. The App Router makes server components the default, which is
powerful and easy to misread: not every component runs in the browser, not every
cache is shared, and not every deployment target supports the same runtime. This
page covers those boundaries at implementation depth. Framework selection
remains in `references/application-types/web/frameworks.md`.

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

- Starting an App Router project and choosing static, server, or edge rendering
  per route.
- Deciding whether a component, data access module, or third-party library can
  cross into the client bundle.
- Debugging stale data, a cache that does not invalidate, or a route that became
  dynamic unexpectedly.
- Preparing a self-hosted, container, serverless, or static deployment.
- Reviewing server actions, route handlers, and middleware for authorisation and
  secret-handling mistakes.

Read `references/application-types/web/advanced-web.md` for full-stack identity,
contracts, and operations; this page does not repeat that architecture.

## The model

The App Router maps folders to route segments. A `page` renders a URL, a `layout`
wraps a segment and its children, and special files such as `loading`, `error`,
and `not-found` define UI states. Server components render on the server and do
not ship their component code to the browser. A `"use client"` module marks a
client boundary; that module and its client imports can use state, effects, and
browser APIs.

```text
request
  |
  v
routing + layout composition
  |
  +--> server component tree: data access, secrets, HTML/RSC payload
  |          |
  |          +--> client boundary: interactive component + props
  |
  +--> route handler / server function for mutations and APIs
  |
  v
response: HTML, RSC payload, or JSON
```

Props crossing the server/client boundary must be serialisable. A server
component can pass JSX children to a client component, which lets the client own
an interactive shell while the server keeps data access. A client component
cannot import a server-only module and expect it to stay on the server; the
bundler follows the import graph. Use server-only markers and inspect the built
output.

### Rendering modes

| Mode | What is produced | Good fit | Main constraint |
| --- | --- | --- | --- |
| Static | HTML/RSC output at build or revalidation | Content, marketing, catalogues | Freshness depends on revalidation |
| Server-rendered | Output per request | Personalised or session-aware pages | Needs a running server and cache discipline |
| Streaming | Shell first, slow segments later | Dashboards with independent data | Error and loading boundaries must be deliberate |
| Client-rendered island | Browser component inside a server page | Editors, maps, rich controls | Bundle and hydration cost |
| Static export | Files only, no Next server | Fully static sites | No server actions, dynamic routes at request time, or image optimisation server |

A route becomes dynamic when it reads request-specific data such as cookies,
headers, or a search parameter according to the framework's rules. The exact
rules and defaults change between majors. Verify the resolved version's
documentation and inspect the build output instead of assuming that a page is
static because it has no obvious database call.

### Caching layers

Next.js has several caches, and they are not interchangeable:

- **Request memoisation** deduplicates identical work within one render pass.
- **Data cache** stores fetch or data results across requests, subject to the
  configured lifetime and tags.
- **Route output cache** stores a rendered route where the rendering mode allows
  it.
- **Client router cache** keeps recently visited route payloads in the browser.

Cache keys, defaults, and invalidation APIs are version-sensitive. Treat the
resolved major's documentation as authoritative. The durable rules are: cached
data must be safe to share, every cache needs an owner and an invalidation path,
and a mutation must invalidate every representation that can show stale state.

## Working knowledge

A route-oriented layout keeps server-only code out of the client graph:

```text
app/
  layout.tsx
  page.tsx
  products/
    page.tsx                 server component: list
    loading.tsx
    error.tsx
    [id]/
      page.tsx               server component: detail
      not-found.tsx
  api/
    health/route.ts          route handler
  actions/
    cart.ts                  server functions
components/
  add-to-cart.tsx            client component
lib/
  server/                    database, secrets, server-only helpers
  validation/                shared schemas with no secrets
```

A server page that loads data and delegates interaction:

```tsx
// app/products/[id]/page.tsx
import { notFound } from "next/navigation";
import { getProduct } from "@/lib/server/products";
import { AddToCart } from "@/components/add-to-cart";

export default async function ProductPage({
  params,
}: {
  params: { id: string };
}) {
  const product = await getProduct(params.id);
  if (!product) notFound();

  return (
    <main>
      <h1>{product.name}</h1>
      <p>{product.description}</p>
      <AddToCart productId={product.id} />
    </main>
  );
}
```

Some Next.js majors pass route params as a promise; use the generated types and
the installed version's convention. This snippet is illustrative and was not
compiled in this batch.

```tsx
// components/add-to-cart.tsx
"use client";

import { useState } from "react";

export function AddToCart({ productId }: { productId: string }) {
  const [state, setState] = useState<"idle" | "sending" | "error">("idle");

  async function add() {
    setState("sending");
    const response = await fetch("/api/cart/items", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ productId, quantity: 1 }),
    });
    setState(response.ok ? "idle" : "error");
  }

  return (
    <button onClick={add} disabled={state === "sending"}>
      {state === "sending" ? "Adding..." : "Add to cart"}
    </button>
  );
}
```

A server function must validate and authorise independently, even if the UI only
shows the action to signed-in users:

```ts
// app/actions/cart.ts
"use server";

import { requireUser } from "@/lib/server/auth";
import { addItem } from "@/lib/server/cart";
import { z } from "zod";

const Input = z.object({ productId: z.string().uuid(), quantity: z.number().int().min(1).max(20) });

export async function addToCart(input: unknown) {
  const user = await requireUser();
  const parsed = Input.safeParse(input);
  if (!parsed.success) return { ok: false, error: "invalid_input" as const };
  await addItem(user.id, parsed.data.productId, parsed.data.quantity);
  return { ok: true as const };
}
```

### Data fetching and invalidation

Fetch on the server when the initial render needs the data and the result can be
kept out of the client bundle. Use a client query cache when the screen polls,
refetches on focus, or performs optimistic updates. Do not maintain two
authoritative copies without an explicit invalidation contract.

For cached reads, identify:
1. the cache key (URL, arguments, tenant, locale, user scope);
2. the lifetime and whether stale data is acceptable;
3. the tags or paths that a mutation invalidates;
4. whether the cache is per-instance or shared across instances.

A local in-memory cache in a multi-instance deployment can serve different data
from different instances. If consistency matters, use a shared cache or make the
route dynamic. Never cache a response that contains one user's private data in a
shared cache.

## Testing and debugging

Test server components through the rendered route or a route-level integration
test, not by calling implementation details. Test client components through the
DOM. Test route handlers and server functions as HTTP or command boundaries with
unauthenticated, unauthorised, invalid, duplicate, and successful requests. Use a
browser test for navigation, streaming, redirects, and hydration.

Debugging checklist:

- Run the production build and start the production server; development caching
  and error overlays differ.
- Inspect the build output to see which routes are static, dynamic, or
  server-rendered.
- Check the Network panel for repeated RSC requests and unexpected client
  bundles.
- Inspect server logs for render errors that the browser reports only as a
  generic hydration failure.
- Test invalidation with two clients: mutate in one and confirm the other sees
  the intended freshness.
- Check environment variables at build time and runtime; public variables are
  inlined into the client bundle at build time.

## Security

- Treat server actions and route handlers as public endpoints. Authenticate,
  authorise the specific object, validate input, and rate-limit sensitive
  operations inside them.
- Do not rely on middleware alone for authorisation. Enforce it in the data
  access path that actually reads or writes the object.
- Keep secrets in server-only modules. Any `NEXT_PUBLIC_` value is public;
  server environment variables must not be read by client components.
- Guard server-side fetches against SSRF. Do not fetch arbitrary user-supplied
  URLs without an allow-list, scheme check, redirect policy, and timeout.
- Review caching for private data. A cache key that omits the tenant or user can
  serve one user's data to another.
- Validate redirect targets and callback URLs. Open redirects are common in
  login flows.
- Set a Content Security Policy and review third-party scripts. Server rendering
  does not remove XSS risk from `dangerouslySetInnerHTML` or unsafe URLs.
- Keep dependencies and build plugins reviewable; the framework's supply chain
  includes the bundler, image pipeline, and deployment adapter.

## Performance

- Measure the deployed application, including cold starts, cache misses, and
  hydration.
- Keep client boundaries small. A single client component at the root can pull
  most of the application into the browser graph.
- Stream independent slow sections behind Suspense boundaries rather than
  blocking the whole page on the slowest query.
- Avoid request waterfalls: start independent data loads together, and do not
  await one query before starting another that has no dependency.
- Paginate large result sets and select only the columns the page renders.
- Split heavy client widgets and load them only when needed.
- Measure LCP, INP, and CLS on the production build; test with a throttled network
  and a cold cache.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| "You're importing a component that needs useState" in a server file | Client-only API used in a server component | Move the interactive part behind `"use client"` |
| Nonserialisable prop error at the server/client boundary | Passing a function, class instance, or server-only object | Pass plain data or a server function with the correct contract |
| Page is always dynamic | Reading cookies, headers, or search params in a route expected to be static | Remove the request dependency or accept dynamic rendering |
| Data stays stale after a mutation | Wrong cache key, missing invalidation, or a separate client cache | Invalidate every representation and verify with two clients |
| Works locally, fails after deploy | Build-time environment, runtime API, or adapter mismatch | Reproduce with the production build and target runtime |
| Hydration mismatch | Server and client render different values | Make output deterministic; move browser-only state after mount |
| Unauthorised action succeeds | Authorisation only in the UI or middleware | Check the user and object inside the action or handler |
| Private data appears in a shared cache | Cache key or cache policy ignores identity | Make the route private/dynamic or include the correct scope |

## Verification

This batch is documentation-only. No Next.js project was installed, built, or
deployed. On the target project, resolve the installed Next.js and React versions
from the lockfile, then run the project's real checks:

```bash
npm ci
npm run typecheck
npm run lint
npm test
npm run build
```

Start the production output with the deployment adapter you actually use. Verify
one static route, one dynamic route, one server action, one unauthorised action,
and one cache invalidation across two clients. Inspect the client bundle for
server-only module names and secrets. Check the build output for routes that
became dynamic unexpectedly. A successful build is not evidence that caching or
authorisation behaves correctly in production.

## Sources

- Next.js documentation: https://nextjs.org/docs
- Next.js documentation, *Server and Client Components*: https://nextjs.org/docs/app/getting-started/server-and-client-components
- Next.js documentation, *Caching*: https://nextjs.org/docs/app/getting-started/caching
- Next.js documentation, *Deploying*: https://nextjs.org/docs/app/getting-started/deploying

## Related

- `references/application-types/web/frameworks.md` compares Next.js with other
  React meta-frameworks and owns the adoption decision.
- `references/application-types/web/advanced-web.md` covers full-stack
  architecture, identity, contracts, and operations.
- `references/engineering/deployment/ci-cd-and-release.md` covers build
  pipelines, artifacts, and release gates.
