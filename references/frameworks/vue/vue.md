---
title: "Vue: reactivity, SFCs and application architecture"
topic: "frameworks/vue/vue"
scope: "How Vue reactivity, single-file components, state, routing, server rendering and testing fit together in a maintainable application"
status: researched
last_verified: 2026-12-13
confidence: medium
sources:
  - https://vuejs.org/guide/introduction.html
  - https://vuejs.org/guide/essentials/reactivity-fundamentals.html
  - https://vuejs.org/guide/scaling-up/state-management.html
  - https://vuejs.org/guide/scaling-up/ssr.html
related:
  - references/application-types/web/frameworks.md
  - references/application-types/web/frontend.md
  - references/application-types/web/component-languages.md
---

# Vue

Vue combines a template compiler, a dependency-tracking reactivity system, and
single-file components that keep markup, logic, and scoped styles together. The
framework is approachable, but production problems usually come from losing
reactivity at a boundary, putting server state in a global store, or rendering
different markup on the server and the client. This page covers those mechanics
and the project structure that keeps them visible. Framework selection remains
in `references/application-types/web/frameworks.md`.

## When to use this page

- Structuring a Vue application with the Composition API, a router, and a store.
- Debugging a computed value that does not update, a watcher that loops, or a
  component that loses reactivity after destructuring.
- Adding server-side rendering, hydration, or a meta-framework such as Nuxt.
- Deciding whether a value belongs in component state, a Pinia store, the URL,
  or a server query cache.
- Reviewing a Vue app for XSS, SSR state serialisation, or authentication
  mistakes.

Read `references/application-types/web/component-languages.md` for the SFC
compilation model and `references/application-types/web/frontend.md` for browser
performance and accessibility.

## The model

Vue's reactivity system tracks reads and triggers updates. A reactive proxy
intercepts property access during a render, computed evaluation, or watcher. When
a tracked property changes, dependent work is scheduled. Components render in a
scheduler rather than synchronously on every assignment, which batches updates
and avoids some repeated work.

```text
reactive read -> dependency tracked
       |
       v
render / computed / watcher
       |
   state write
       |
       v
dependent effects scheduled -> component update or callback
```

`ref` holds a value in a reactive container; in script code the value is read and
written through `.value`. `reactive` returns a proxy for an object. `computed`
caches a derived value until a dependency changes. `watch` runs a side effect
when selected sources change; `watchEffect` tracks whatever it reads. Computed
values should be pure and free of side effects.

Single-file components are compiled into a component options object and render
function. `<script setup>` exposes top-level bindings to the template and reduces
ceremony. Scoped styles add attributes to selectors; they are not a security
boundary and do not automatically protect against global style leakage.

### Reactivity boundaries

| Operation | Result | Correct approach |
| --- | --- | --- |
| `const { count } = state` where `count` is a ref | Copies the current value and loses the reactive link | Use `state.count` or `toRefs(state)` |
| `state = { ...state, value: 1 }` on a `reactive` binding | Replaces the local binding, not the proxy target | Mutate the reactive object or use a ref |
| Destructuring a reactive object | Extracted primitives are plain values | Keep the object, or use `toRef` |
| Replacing an array item by index | Vue can track the assignment, but identity and keys still matter | Use stable keys and replace through the reactive array |
| Async setup without a boundary | The component needs a loading strategy | Use a route loader, Suspense, or an explicit loading state |

## Working knowledge

A feature-oriented layout keeps components, stores, and route modules close
together without hiding shared code:

```text
src/
  main.ts
  App.vue
  router/index.ts
  stores/cart.ts
  features/
    catalog/
      ProductList.vue
      useProductFilters.ts
  components/
    BaseButton.vue
  views/
    ProductView.vue
  tests/
```

A small component with the Composition API:

```vue
<script setup lang="ts">
import { computed, ref } from "vue";

const props = defineProps<{ unitPrice: number }>();
const quantity = ref(1);
const total = computed(() => props.unitPrice * quantity.value);
</script>

<template>
  <label>
    Quantity
    <input v-model.number="quantity" type="number" min="1" />
  </label>
  <p>Total: {{ total }}</p>
</template>
```

This snippet is illustrative and was not compiled in this batch. `v-model.number`
applies numeric conversion, but the server must still enforce the allowed range;
client input validation is not a security control.

A Pinia store using the setup style:

```ts
import { computed, ref } from "vue";
import { defineStore } from "pinia";

export const useCart = defineStore("cart", () => {
  const items = ref<Array<{ id: string; price: number; quantity: number }>>([]);
  const total = computed(() =>
    items.value.reduce((sum, item) => sum + item.price * item.quantity, 0),
  );

  function add(item: { id: string; price: number }) {
    const existing = items.value.find((candidate) => candidate.id === item.id);
    if (existing) existing.quantity += 1;
    else items.value.push({ ...item, quantity: 1 });
  }

  return { items, total, add };
});
```

Keep server data out of Pinia unless the store is explicitly a cache with
invalidation rules. A store is excellent for client-owned state shared across
routes; it is a poor substitute for a query cache or a server loader.

### Routing and data loading

The router owns URL state: resource identifiers, filters, pagination, and sort
order. Route components should derive their view from route params and query
values rather than copying them into local state and then trying to synchronise
both directions. Navigation guards can check authentication, but the server must
still authorise the data request.

In a server-rendered Vue app, the server creates the app, renders it to a string,
and serialises the initial state. The client creates a new app with the same
state and hydrates the existing DOM. Both sides must produce the same markup.
Browser-only branches, random values, current time, and locale-dependent output
are common sources of mismatch.

## Testing and debugging

Test components through their public interface: props in, events and rendered
output out. Vue Test Utils mounts a component with stubs and provides DOM
interactions. Mock the network at the HTTP boundary, not by replacing the store's
public methods with assertions about internal calls. Use an end-to-end test for
routing, SSR hydration, authentication, and a real browser interaction.

Debugging checklist:

- Use Vue DevTools to inspect component props, state, and emitted events.
- Check whether a computed value is actually read in the effect that should
  depend on it.
- Use the browser Performance panel for long tasks and layout shifts.
- Compare server HTML with the first client render when hydration warns.
- Log route transitions and failed requests with a request id, not `console.log`
  in every component.

## Security

- Vue escapes interpolated text by default. `v-html` bypasses that protection and
  must receive only sanitised, trusted HTML.
- Do not build URLs from unvalidated user input. Reject dangerous schemes and
  validate redirect targets against an allow-list.
- Keep tokens and secrets out of `localStorage` when an HttpOnly cookie is
  possible. Any value in the browser is readable by injected script.
- Server-rendered state embedded in HTML needs safe serialisation. Escape
  characters that could terminate a script element and do not inject raw JSON
  into an executable context.
- Authenticate and authorise on the server. Route guards improve navigation but
  do not protect an API.
- Set a Content Security Policy and review third-party scripts. A component
  library does not remove the need for a trust boundary.
- Validate file uploads by content and size on the server; previews are not
  validation.

## Performance

- Measure the built application. Development mode includes warnings and is not a
  performance baseline.
- Keep computed values pure and cheap; a computed that performs a large sort on
  every dependency change is still expensive when it runs.
- Use `shallowRef` for large objects that are replaced wholesale rather than
  deeply mutated, once the behaviour is understood.
- Virtualise long lists and paginate server queries. Rendering every row is a
  product decision with a measurable cost.
- Split routes and heavy components so the initial bundle contains the shell and
  the first screen, not the whole application.
- Avoid a single global store that every component watches; select only the
  state a component needs.
- Measure LCP, INP, and CLS on the deployed artifact, including the hydration
  phase.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| A computed value never updates | The dependency was destructured or read outside the tracked scope | Read through the reactive object or use `toRefs` |
| A watcher fires in a loop | The callback writes a source it also watches | Separate input and output state; guard the write |
| The page flickers or hydration warns | Server and client rendered different markup or state | Make rendering deterministic; serialise initial state correctly |
| Store state leaks between users during SSR | A module-level store is shared across requests | Create a store per request and provide it to the app |
| `v-model` sends a string where a number is expected | Input conversion is missing, or the server expects a different type | Use the correct modifier and validate on the server |
| A list updates in the wrong place | Index keys with reordered items | Use a stable domain id as the key |
| Route param changes but the view does not reload | Data was fetched once and copied into local state | Derive from the route or watch the param and cancel stale work |
| Styles leak across components | Unscoped selectors or global CSS | Scope styles deliberately; use a naming convention for global rules |

## Verification

This batch is documentation-only. No Vue project was installed, built, or
rendered. On the target project, resolve the installed Vue, router, Pinia, and
meta-framework versions from the lockfile, then run the project's checks:

```bash
npm ci
npm run typecheck
npm test
npm run build
```

Serve the production build and verify one server-rendered route, one hydrated
interactive route, and one failed data request. Disable JavaScript on a page that
claims to work without it. Inspect the built HTML for serialised secrets and the
client bundle for server-only imports. A passing build does not prove that SSR
state is isolated between requests.

## Sources

- Vue documentation, *Introduction*: https://vuejs.org/guide/introduction.html
- Vue documentation, *Reactivity Fundamentals*: https://vuejs.org/guide/essentials/reactivity-fundamentals.html
- Vue documentation, *State Management*: https://vuejs.org/guide/scaling-up/state-management.html
- Vue documentation, *Server-Side Rendering*: https://vuejs.org/guide/scaling-up/ssr.html

## Related

- `references/application-types/web/frameworks.md` compares Vue with React,
  Svelte, Angular, and the meta-frameworks.
- `references/application-types/web/frontend.md` covers browser mechanics,
  accessibility, and frontend delivery.
- `references/application-types/web/component-languages.md` explains how SFCs
  and other component languages are compiled.
