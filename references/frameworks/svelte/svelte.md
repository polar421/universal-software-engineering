---
title: "Svelte and SvelteKit: compilation, routing and SSR"
topic: "frameworks/svelte/svelte"
scope: "How Svelte's compiler model, runes, SvelteKit routing and load functions, server rendering and adapters affect application design"
status: researched
last_verified: 2026-12-13
confidence: medium
sources:
  - https://svelte.dev/docs/svelte/overview
  - https://svelte.dev/docs/kit/introduction
  - https://svelte.dev/docs/svelte/$state
  - https://svelte.dev/docs/kit/load
related:
  - references/application-types/web/frameworks.md
  - references/application-types/web/frontend.md
  - references/application-types/web/component-languages.md
---

# Svelte and SvelteKit

Svelte is a compiler: component source becomes JavaScript that updates the DOM
directly, instead of shipping a general virtual-DOM runtime and diffing a tree at
runtime. SvelteKit adds routing, data loading, form actions, server rendering,
and adapters for different deployment targets. The result can be small and fast,
but the compiler model changes where state, reactivity, and server-only code
live. This page covers those mechanics; framework selection remains in
`references/application-types/web/frameworks.md`.

## When to use this page

- Starting a SvelteKit application and choosing a rendering and adapter model.
- Deciding whether a value belongs in a component, a shared module, a load
  function, a form action, or the URL.
- Debugging a component that does not update, a load function that runs twice,
  or a browser API that fails during server rendering.
- Reviewing a SvelteKit app for state leaking between requests, authorisation
  gaps, or unsafe HTML.
- Understanding how the compiled output affects bundle size and hydration.

Read `references/application-types/web/component-languages.md` for the compiler
and component-language context, and `references/application-types/web/frontend.md`
for browser rendering and accessibility.

## The model

Svelte compiles each component into code that creates DOM nodes, updates the
parts that can change, and tears the component down. Reactivity is expressed
through the component language rather than a runtime proxy. The compiler can
remove work that a virtual-DOM runtime would perform, but it cannot remove the
cost of hydration, data fetching, or a large dependency.

The current component model uses runes such as `$state`, `$derived`, `$effect`,
and `$props`. A `$state` value is deeply reactive when it holds an object or
array; `$derived` expresses a value computed from other reactive values; `$effect`
runs a side effect when its dependencies change. Older Svelte code may use
top-level `let` declarations and `$:` reactive statements. Check the installed
major before mixing syntaxes in one codebase.

```text
.svelte source
    |
 compiler
    |
    +--> client component: DOM creation + targeted updates
    +--> server render: HTML string + serialised data
                |
                v
        browser hydration -> interactive
```

SvelteKit's routing is filesystem-based. `+page.svelte` renders a route,
`+layout.svelte` wraps child routes, `+page.ts` provides universal load data, and
`+page.server.ts` provides server-only load data or form actions. `+server.ts`
creates an HTTP endpoint. A load function can run on the server during SSR and in
the browser during client-side navigation unless it is server-only. That dual
execution is the source of many bugs: a universal load function must not assume
`window`, a database, or a secret.

## Working knowledge

A small SvelteKit project keeps routes and reusable code separate:

```text
src/
  routes/
    +layout.svelte
    +page.svelte
    products/
      +page.ts             universal load
      +page.server.ts      server-only load or actions
      [id]/
        +page.svelte
  lib/
    components/
    server/                server-only modules
  app.html
static/
tests/
```

A component with runes:

```svelte
<script lang="ts">
  let { unitPrice }: { unitPrice: number } = $props();
  let quantity = $state(1);
  let total = $derived(unitPrice * quantity);
</script>

<label>
  Quantity
  <input bind:value={quantity} type="number" min="1" />
</label>
<p>Total: {total}</p>
```

This is illustrative and was not compiled in this batch. The server must still
validate quantity and price; the browser input is only a convenience.

A server-only load function and a form action:

```ts
// src/routes/products/+page.server.ts
import { db } from "$lib/server/db";
import { fail } from "@sveltejs/kit";

export async function load() {
  return { products: await db.product.findMany() };
}

export const actions = {
  add: async ({ request, locals }) => {
    if (!locals.user) return fail(401, { message: "Sign in first" });
    const form = await request.formData();
    const productId = String(form.get("productId") ?? "");
    if (!productId) return fail(400, { message: "Missing product" });
    await db.cart.add(locals.user.id, productId);
    return { ok: true };
  },
};
```

`$lib/server` is a convention for modules that must never enter the client
bundle. It is not a runtime sandbox by itself: the build must fail or warn when a
server module is imported into client code, and the deployment must still protect
the endpoint.

### Rendering and adapters

SvelteKit can prerender pages, render on the server per request, or run as a
static export. The adapter determines the output: a Node server, a serverless
platform, or static files. Choose the adapter from the hosting constraint, not
from a tutorial default. A static adapter cannot serve a per-request authenticated
dashboard; a Node adapter requires a long-running process and a filesystem or
cache plan.

Forms and actions are a strong fit for server-owned mutations: the browser posts
a form, the server validates and mutates, and the page reloads or invalidates
data. This keeps the mutation path usable without client JavaScript. Interactive
enhancement can add pending states and optimistic UI, but the server action
remains the authority.

## Testing and debugging

Test components with the Svelte testing setup and a DOM testing library; test
route behaviour with an end-to-end browser test. Test load functions at their
boundary: call them with a realistic event object and a test database, or run
them through the route in an integration test. Test form actions with
unauthenticated, unauthorised, invalid, duplicate, and successful submissions.

Debugging checklist:

- Check whether code runs on the server, the client, or both. Add temporary
  request-scoped logging rather than module-level mutable logs.
- Inspect the compiled output when a reactivity question is not obvious.
- Use the browser Network panel for duplicate loads during hydration and
  navigation.
- Compare server HTML and client DOM when hydration warns.
- Reproduce with JavaScript disabled for form and navigation paths that claim
  progressive enhancement.

## Security

- `{@html ...}` renders raw HTML and bypasses escaping. Use it only with
  sanitised content from a trusted source.
- Keep secrets in `$lib/server` modules and server-only load functions. A
  universal load function and any module it imports can run in the browser.
- Authenticate and authorise in server load functions, form actions, and
  `+server.ts` endpoints. A layout guard is not a substitute for checking the
  specific object.
- Validate and normalise form data on the server. Do not trust hidden fields for
  price, role, tenant, or ownership.
- Set CSRF protections for cookie-authenticated mutations and verify the
  framework's defaults for the resolved version. SameSite cookies help but are
  not a complete design.
- Escape serialised data embedded in the HTML document. Do not concatenate
  untrusted JSON into a script context.
- Apply a Content Security Policy and review third-party scripts, including
  analytics and chat widgets.

## Performance

- Measure the production build, including hydration, not only the compiled
  bundle size.
- Keep server-only dependencies out of the client graph; a single import can
  pull a large library into the browser.
- Prerender content that does not depend on the request, and use server rendering
  only where personalisation or freshness requires it.
- Split routes and lazy-load heavy interactive components.
- Avoid `$effect` for derived state; `$derived` expresses the dependency without
  an extra commit.
- Virtualise or paginate long lists, and avoid sending an entire table to the
  browser when the first screen needs twenty rows.
- Measure LCP, INP, and CLS on the deployed adapter, not the development server.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| A value changes but the view does not | The value is not reactive, or reactivity was lost through a plain object copy | Use `$state` or the supported store; read through the reactive container |
| Effect runs repeatedly | The effect writes a value it reads | Separate input and output state; guard the update |
| `window is not defined` during SSR | Browser API used in a component or universal load | Guard with a browser lifecycle or move it to a client-only path |
| Data leaks between users | Module-level mutable state reused across requests | Create state per request; keep shared caches explicit and keyed |
| Load runs twice | Universal load executes on SSR and again during hydration/navigation | Accept the contract, deduplicate with a cache, or use a server-only load |
| Form action succeeds without permission | Authorisation only in the page or layout | Check the user and object inside the action |
| Hydration mismatch | Time, random values, locale, or browser-only state differ | Render deterministic markup and initialise client-only state after mount |
| Static deploy has no API | The adapter cannot serve per-request routes | Choose a server adapter or move the API to a separate service |

## Verification

This batch is documentation-only. No SvelteKit project was installed, built, or
rendered. On the target project, resolve the installed Svelte, SvelteKit, and
adapter versions from the lockfile, then run the project's checks:

```bash
npm ci
npm run check
npm test
npm run build
```

Run the built adapter output, not only the development server. Verify one
prerendered page, one server-rendered page, one form action, and one unauthorised
action. Disable JavaScript and confirm the form path still rejects invalid input.
Inspect the client bundle for server-only module names and secrets. A successful
build does not prove that SSR state is isolated or that an action is authorised.

## Sources

- Svelte documentation, *Overview*: https://svelte.dev/docs/svelte/overview
- SvelteKit documentation, *Introduction*: https://svelte.dev/docs/kit/introduction
- Svelte documentation, *$state*: https://svelte.dev/docs/svelte/$state
- SvelteKit documentation, *Load*: https://svelte.dev/docs/kit/load

## Related

- `references/application-types/web/frameworks.md` compares Svelte with React,
  Vue, Angular, and the meta-frameworks.
- `references/application-types/web/frontend.md` covers browser rendering,
  accessibility, and frontend delivery.
- `references/application-types/web/component-languages.md` explains how Svelte
  components are compiled alongside other component languages.
