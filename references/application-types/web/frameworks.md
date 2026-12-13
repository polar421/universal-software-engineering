---
title: "Web frameworks: choosing by constraint, not by popularity"
topic: "application-types/web/frameworks"
scope: "How the major frontend and full-stack frameworks differ, and which one fits a given product constraint"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://react.dev/
  - https://vuejs.org/guide/
  - https://angular.dev/
  - https://svelte.dev/docs
  - https://nextjs.org/docs
  - https://nuxt.com/docs
  - https://astro.build/docs
related:
  - references/application-types/web/frontend.md
  - references/application-types/web/backend.md
  - references/languages/families/javascript-typescript.md
---

# Web frameworks

Frameworks encode opinions about rendering, routing, data loading and state.
The useful question is not "which is best" but "which opinions match this
product, this team and this hosting model". A content site and a real-time
dashboard should not converge on the same answer.

## When to use this page

- Starting a new web product and choosing a framework.
- Adding server rendering, routing or data loading to an existing app.
- Evaluating a migration or a second framework in the same codebase.
- Reviewing whether a framework's rendering model matches the deployment.

Read `web/frontend.md` for the browser mechanics these frameworks sit on, and
`web/backend.md` when the server API is the larger part of the work.

## Contents

1. The axes that matter
2. Framework profiles
3. Decision matrix
4. Rendering and hosting fit
5. Mixing frameworks and micro-frontends
6. Anti-patterns
7. Migration notes
8. Verification

## 1. The axes that matter

| Axis | Why it decides things |
| --- | --- |
| Rendering model | CSR, SSR, SSG, islands, streaming; determines SEO, TTFB and hosting |
| Routing | File-based vs config-based; nested layouts and data precedence |
| Data loading | Loader/action, server components, client fetching, cache semantics |
| Reactivity | Virtual DOM, fine-grained signals, compiler-driven |
| Language | TypeScript-first, templating language, or both |
| Ecosystem | Component libraries, auth, forms, testing, deployment adapters |
| Team | Existing skills and ability to operate the framework in production |
| Longevity | Release cadence, maintainers, migration history, corporate backing |
| Output | Client bundle, server runtime, static files, edge constraints |

A framework that wins on developer experience but requires a runtime the team
cannot operate is not a win. A static site generator used for an authenticated
dashboard is a mismatch, not a shortcut.

## 2. Framework profiles

### React

A UI library, not a complete framework. Components are functions; state and
effects are explicit; the ecosystem supplies routing, data and meta-framework
concerns. Its strength is breadth and hiring; its cost is decision fatigue and
the need to choose (and maintain) the surrounding stack. Server Components
change the boundary between server and client, but require a compatible
meta-framework and discipline about what crosses it.

Use when: the team knows it, the UI is highly interactive, or the component
ecosystem is the deciding factor.

### Vue

Progressive adoption, single-file components, reactivity that tracks
dependencies automatically. The API is approachable and the official router,
state and build tooling are coherent. Good fit for teams that want structure
without the React ecosystem assembly.

Use when: incremental adoption in an existing page, a small team wanting
official answers, or a preference for template syntax.

### Angular

A complete, opinionated framework: DI, router, forms, HTTP, testing, CLI.
Strong for large teams that benefit from one way to do things and long-term
support. Steep initial learning; heavier runtime than the smallest options.

Use when: enterprise structure, many contributors, and a need for built-in
consistency outweigh bundle minimalism.

### Svelte / SvelteKit

Compiler-driven reactivity; components compile to small imperative updates.
SvelteKit provides routing, SSR, SSG and adapters. Excellent for
interactive sites where bundle size matters.

Use when: you want reactivity without a virtual DOM and a batteries-included
meta-framework.

### Solid

Fine-grained reactivity with JSX and a familiar component model, without a
virtual DOM. Small runtime and predictable updates. Smaller ecosystem than
React; fewer ready-made integrations.

Use when: React-like authoring with tighter performance and you can accept the
ecosystem trade-off.

### Next.js

React meta-framework with file-system routing, server components, route
handlers, SSR/SSG/ISR and deployment adapters. Convenient and capable; the
server/client boundary is the main source of bugs (importing server-only code
into a client component, passing non-serialisable props across the boundary).

Use when: a React product needs SSR/SEO and a full-stack structure, and the
hosting model matches its supported runtimes.

### Nuxt

Vue equivalent: file-based routing, SSR/SSG, auto-imports, server routes,
modules. Strong convention and a mature module ecosystem.

Use when: Vue plus server rendering and a conventional project structure.

### Remix / React Router framework mode

Loaders and actions colocate data mutation with routes, leaning on web
standards (forms, HTTP caching, progressive enhancement). Good for
form-heavy, server-driven apps where the network is the state boundary.

Use when: you want progressive enhancement and fewer client-side state
machines, and the team is comfortable with route-level data contracts.

### Astro

Content-first with islands: pages ship static HTML by default, and only
interactive components hydrate. Supports React/Vue/Svelte/Solid components in
the same project. Less suitable for highly stateful application shells.

Use when: marketing, docs, blogs, content sites with pockets of interactivity.

### Qwik and HTMX (alternatives worth knowing)

Qwik focuses on resumability: minimal client JS until interaction. HTMX keeps
state on the server and swaps HTML fragments over the wire, which is a strong
fit for server-rendered CRUD and avoids a large client app. Both trade
ecosystem familiarity for a different execution model.

## 3. Decision matrix

| Constraint | First choice | Also reasonable | Poor fit |
| --- | --- | --- | --- |
| Content site, SEO critical | Astro, Next SSG, Nuxt SSG | SvelteKit prerender | Client-only SPA |
| Authenticated dashboard | React/Vue/Svelte SPA or SSR shell | Angular, Solid | Static-only generator |
| Form-heavy CRUD, server team | Remix/React Router, Rails/Django templates, HTMX | Next server actions | Heavy client state framework |
| Highly interactive canvas/editor | React, Svelte, Solid | Vue | Server-rendered HTML swaps |
| Large enterprise team | Angular, Next, Nuxt | React with conventions | Unopinionated micro-stack |
| Small bundle, fast startup | Svelte, Solid, Preact, Qwik | Astro islands | Angular full framework |
| Mixed content and app | Astro islands, Next/Nuxt hybrid | SvelteKit | Two separate apps by default |
| Existing Vue team | Nuxt | Vue + Vite | React rewrite |

No row is universal. Team familiarity and operational ability can legitimately
outrank a technical difference on paper.

## 4. Rendering and hosting fit

- **Static output** needs a CDN and a rebuild/revalidation strategy. It cannot
  personalise per request without client fetching or edge logic.
- **SSR** needs a long-running server or a compatible serverless/edge runtime,
  plus cache and streaming strategy. Check that the framework's adapter
  supports the host you actually use.
- **ISR/revalidation** needs a shared cache and a plan for invalidation. On
  multi-instance deployments, local caches diverge.
- **Server components / server actions** need a bundler that understands the
  boundary and a runtime that supports the required Node APIs. Edge runtimes
  have narrower APIs and time limits.
- **Islands** need a clear hydration boundary; state cannot be shared freely
  across islands without a store or events.

Before committing, build the production artifact and deploy it to a staging
environment that matches production. A dev server that hot-reloads tells you
nothing about cold starts, caching or SSR errors.

## 5. Mixing frameworks and micro-frontends

Mixing is sometimes justified (incremental migration, independent teams), but
it multiplies build, routing, styling and state complexity.

If you must mix:

- Give each framework a clear route or region ownership.
- Share design tokens and a base stylesheet, not component internals.
- Define contracts at the boundary (URL, events, props) and version them.
- Avoid two routers owning the same history.
- Measure the combined bundle, not each app in isolation.

A single framework with a few web components is usually cheaper than two
frameworks sharing a page.

## 6. Anti-patterns

| Pattern | Why it hurts |
| --- | --- |
| Choosing by GitHub stars alone | Stars measure attention, not fit or maintenance |
| Two meta-frameworks in one repo | Duplicate routing, builds and deployment models |
| Client-rendering a content site | Poor SEO, slow LCP, unnecessary JS |
| SSR for an app behind login with no SEO need | Server cost and hydration complexity for little gain |
| Global state for server data | Stale copies and invalidation bugs |
| Adopting server components without understanding serialisation | Runtime errors and accidental secret leakage |
| Rewriting a working app for a new framework | Large risk, unclear benefit; migrate incrementally instead |
| Ignoring the framework's accessibility primitives | Custom widgets that fail keyboard and screen readers |

## 7. Migration notes

1. Inventory routes, data dependencies and shared components.
2. Establish a parity checklist and analytics baseline before changing.
3. Migrate route by route behind a proxy or router, not all at once.
4. Keep the old app deployable until the new one is proven.
5. Delete the old path only after traffic and error rates confirm parity.
6. Remove dead dependencies and update the build pipeline.

Do not combine a framework migration with a redesign unless the user explicitly
wants both; it becomes impossible to attribute regressions.

## 8. Verification

- Build the production artifact and serve it from the deployment target.
- Check SEO essentials on a server-rendered page: status code, title, canonical,
  meta robots, structured data, and content present without JavaScript.
- Disable JavaScript and confirm the baseline still works where promised.
- Measure LCP/INP/CLS on the built artifact, not the dev server.
- Test deep links, back/forward, refresh and 404 routes.
- Run keyboard and screen-reader checks on the framework's own controls.
- Confirm server-only code and secrets are absent from the client bundle.

## Sources

- React documentation, https://react.dev/
- Vue guide, https://vuejs.org/guide/
- Angular documentation, https://angular.dev/
- Svelte documentation, https://svelte.dev/docs
- Next.js documentation, https://nextjs.org/docs
- Nuxt documentation, https://nuxt.com/docs
- Astro documentation, https://astro.build/docs

## Related

- `references/application-types/web/frontend.md` for browser mechanics and performance.
- `references/application-types/web/backend.md` for API and auth implementation.
- `references/languages/families/javascript-typescript.md` for the language layer.
