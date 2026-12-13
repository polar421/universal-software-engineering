---
title: "Angular: standalone components, signals, dependency injection and delivery"
topic: "frameworks/angular/angular"
scope: "How Angular applications are structured and delivered: components, signals, dependency injection, routing, forms, SSR, testing, security and build constraints"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://angular.dev/guide/components
  - https://angular.dev/guide/signals
  - https://angular.dev/guide/di
  - https://angular.dev/guide/routing
  - https://angular.dev/guide/forms
  - https://angular.dev/guide/ssr
  - https://angular.dev/guide/testing
  - https://angular.dev/guide/build
related:
  - references/languages/typescript/typescript.md
  - references/application-types/web/advanced-web.md
  - references/application-types/web/frameworks.md
  - references/engineering/design/ui-ux.md
---

# Angular

Angular is a TypeScript application framework with a component model, a
dependency-injection container, a router, forms, server-side rendering and a
build pipeline. It is opinionated enough that the framework structure is part
of the application architecture: change detection, injector scope, route
loading and build output all affect how the product behaves.

Use this page when the framework itself is the decision surface. Browser
rendering, authentication, caching and deployment are owned by the full-stack
web page; TypeScript type design is owned by the TypeScript page.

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

- Starting or restructuring an Angular application.
- Choosing between standalone components and an older NgModule layout.
- Designing injector scope, route boundaries or shared state.
- Adding server-side rendering, hydration or a prerender step.
- Debugging change-detection loops, dependency cycles or hydration mismatch.
- Reviewing a build for bundle size, lazy loading or browser support.

Read `references/application-types/web/advanced-web.md` for the request path,
authentication, caching and deployment. Read
`references/languages/typescript/typescript.md` for structural typing and
declaration boundaries.

## The model

Angular compiles templates into instructions that create and update DOM nodes.
A component owns a template, a lifecycle and a change-detection context. The
framework does not scan every object for changes; it uses signals, template
events, inputs, async pipes and explicit notifications to decide what to check.

```text
bootstrapApplication
  └── root injector
       ├── router
       │    ├── route A -> lazy standalone component
       │    └── route B -> lazy feature area
       ├── HttpClient / interceptors
       ├── application services (providedIn: root)
       └── component tree
            ├── inputs and signals
            ├── template bindings
            └── child components
```

Three boundaries matter:

1. **Component boundary.** A component owns a view and a lifecycle. It should
   not become the place where domain rules, HTTP calls and persistence meet.
2. **Injector boundary.** The root injector holds application-wide services.
   Route and component injectors create shorter lifetimes. A provider in a
   lazy route is not the same instance as the root provider.
3. **Route boundary.** A route controls lazy loading, data resolution, guards
   and the lifetime of its component subtree. Route boundaries are the natural
   unit for code splitting and authorization.

Angular supports both standalone components and NgModules. Current Angular
treats standalone components as the normal form; NgModules remain relevant for
older applications and libraries. Do not mix the two styles without a migration
rule, because declarations, imports and provider scope become hard to trace.

## Working knowledge

### Application layout

```text
src/
├── app/
│   ├── app.config.ts          # providers for the root application
│   ├── app.routes.ts          # top-level route table
│   ├── core/                  # auth, logging, error handling, API clients
│   ├── shared/                # reusable UI and pipes
│   └── features/
│       ├── orders/
│       │   ├── orders.routes.ts
│       │   ├── order-list.ts
│       │   ├── order-detail.ts
│       │   └── orders.service.ts
│       └── inventory/
├── environments/
└── main.ts
```

Keep feature code together. A `shared` folder that every feature imports becomes
a dumping ground; promote a component only when at least two features use it and
its API is stable. `core` holds singleton application services, not feature
business logic.

### Bootstrapping and providers

```ts
// app.config.ts (illustrative; not executed)
import { ApplicationConfig, provideZoneChangeDetection } from '@angular/core';
import { provideRouter } from '@angular/router';
import { provideHttpClient, withInterceptors } from '@angular/common/http';
import { routes } from './app.routes';
import { authInterceptor } from './core/auth.interceptor';

export const appConfig: ApplicationConfig = {
  providers: [
    provideZoneChangeDetection({ eventCoalescing: true }),
    provideRouter(routes),
    provideHttpClient(withInterceptors([authInterceptor])),
  ],
};
```

`provideRouter` installs the router and its initial navigation. `provideHttpClient`
installs the HTTP client and interceptor chain. Keep provider registration in
the application config or a feature's route config; do not hide global providers
inside a component that happens to be created first.

### Standalone component

```ts
// order-list.ts (illustrative; not executed)
import { Component, inject } from '@angular/core';
import { CurrencyPipe, DatePipe } from '@angular/common';
import { OrdersService } from './orders.service';

@Component({
  selector: 'app-order-list',
  standalone: true,
  imports: [CurrencyPipe, DatePipe],
  template: `
    @if (orders.isLoading()) {
      <p>Loading orders…</p>
    } @else {
      <ul>
        @for (order of orders.items(); track order.id) {
          <li>{{ order.id }} — {{ order.total | currency }}</li>
        }
      </ul>
    }
  `,
})
export class OrderList {
  protected readonly orders = inject(OrdersService);
}
```

`inject()` makes the dependency explicit without a constructor parameter. It
must run in an injection context: a component field initializer, a factory or a
route guard. Calling it later from an event handler is not valid.

### Signals and derived state

```ts
// illustrative; not executed
import { computed, signal } from '@angular/core';

const quantity = signal(1);
const unitPrice = signal(19.95);
const total = computed(() => quantity() * unitPrice());

quantity.set(2);
console.log(total()); // 39.9
```

A signal is a function that returns a value and records dependencies when read.
`computed` derives a value lazily. `effect` is for synchronising with an external
system, not for copying one signal into another. Derived state should be computed,
not stored in two places that can disagree.

### Dependency injection

```ts
// illustrative; not executed
import { Injectable, inject } from '@angular/core';
import { HttpClient } from '@angular/common/http';

@Injectable({ providedIn: 'root' })
export class OrdersService {
  private readonly http = inject(HttpClient);

  list() {
    return this.http.get<Order[]>('/api/orders');
  }
}
```

Use `providedIn: 'root'` for stateless application services. Provide a service
at a route or component when it must have a shorter lifetime or isolate state
between feature instances. A request-scoped service in a browser app is not the
same concept as a server request; define what the lifetime means in the UI.

### Routing and lazy loading

```ts
// app.routes.ts (illustrative; not executed)
import { Routes } from '@angular/router';
import { authGuard } from './core/auth.guard';

export const routes: Routes = [
  { path: '', pathMatch: 'full', redirectTo: 'orders' },
  {
    path: 'orders',
    canActivate: [authGuard],
    loadChildren: () => import('./features/orders/orders.routes')
      .then((m) => m.ORDERS_ROUTES),
  },
  { path: '**', loadComponent: () => import('./shared/not-found').then((m) => m.NotFound) },
];
```

Route guards decide navigation, not data authorization. The server must still
enforce permission on every request. Resolvers can prefetch data, but a slow
resolver blocks navigation; show a loading state or load in the component when
the data is not required to render the route shell.

### Forms

Use reactive forms for complex validation and typed form models. Use template
driven forms for small forms where the template is the source of truth. In both
cases keep validation rules in a shared function when the server and client must
agree.

```ts
// illustrative; not executed
import { FormControl, FormGroup, Validators } from '@angular/forms';

const orderForm = new FormGroup({
  customerId: new FormControl('', { nonNullable: true, validators: [Validators.required] }),
  quantity: new FormControl(1, { nonNullable: true, validators: [Validators.min(1)] }),
});
```

Do not treat client validation as security. Validate again at the API boundary
and enforce invariants in the database.

### Server-side rendering

Angular SSR renders the application on the server and can hydrate the client
tree. The common failures are browser-only APIs during rendering, non-deterministic
initial state and transferring secrets into the HTML.

- Guard `window`, `document`, `localStorage` and `navigator` behind
  `isPlatformBrowser` or a platform service.
- Do not read time, randomness or request-specific data during a build-time
  prerender and then expect it to match the client.
- Use the framework's transfer-state mechanism for data that the client should
  reuse, and keep secrets out of it.
- Test the rendered HTML and the hydrated application, not only the client build.

### Build and environments

The Angular CLI owns the build pipeline. Production builds enable optimization,
tree shaking and hashed asset names. Budgets fail a build when a bundle grows.
Environment files are compile-time configuration, not a secret store; anything
in a client bundle is public.

```bash
npm ci
npm run build
npx ng build --configuration production
npx ng test --watch=false
```

These commands are illustrative and were not executed here. The actual scripts
depend on the project's `package.json`.

## Testing and debugging

| Level | Tool | What it proves |
| --- | --- | --- |
| Unit | Vitest/Jest or the project's configured runner | Pure functions and services |
| Component | TestBed and ComponentFixture | Template rendering, inputs, outputs and DOM state |
| HTTP | provideHttpClientTesting and HttpTestingController | Request shape and error handling |
| Router | RouterTestingHarness or a test router | Guards, resolvers and navigation |
| End-to-end | Playwright/Cypress or the project's E2E tool | The built application in a browser |

`TestBed` creates an isolated injector. Provide only the dependencies the test
needs; otherwise the test recreates the application and becomes slow. For HTTP,
assert the URL, method and body, then flush a typed response. A test that calls
the real network is an integration test, not a unit test.

Change-detection bugs usually show up as stale values or `ExpressionChangedAfterItHasBeenChecked`
errors. Use `ChangeDetectorRef.markForCheck()` when a component uses OnPush and
is updated outside its normal event path. Do not call `detectChanges()` in
production code to hide a state-flow problem.

## Security

- Angular escapes interpolated values by default. `innerHTML` and
  `bypassSecurityTrustHtml` are explicit trust decisions; sanitise or avoid them.
- Do not put tokens, API keys or internal URLs in the client environment files.
  They are shipped to the browser.
- Treat route guards as navigation UX. The API must authorize every read and
  write, including nested resources.
- Set a Content Security Policy and avoid inline script where the deployment
  allows it. SSR makes CSP and nonce handling a server concern.
- Validate redirect targets and return URLs against an allowlist to prevent open
  redirects.
- Keep dependencies current. The Angular build is a supply-chain boundary; a
  compromised package can run at build time or in the browser.

## Performance

- Lazy-load feature routes; do not put the whole application in the initial
  bundle.
- Prefer OnPush components and signals over broad two-way binding.
- Use `track` in `@for` loops so DOM nodes are reused by identity.
- Virtualise very large lists; rendering ten thousand rows is not a change-
  detection problem alone.
- Optimise images and fonts at the build/CDN boundary; a JavaScript optimisation
  cannot fix a multi-megabyte hero image.
- Measure with the browser performance panel and real user metrics. A production
  build is not a performance measurement.
- Keep bundle budgets in CI and investigate every increase, not only the total.

## Failure modes

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| `NullInjectorError` | Provider missing from the active injector | Add it at the root or correct route/component level |
| Service state leaks between routes | Root singleton holds feature state | Scope the provider or reset explicitly on route exit |
| Infinite change detection | Effect writes a signal it also reads | Separate source and derived state; remove the loop |
| Hydration mismatch | Browser-only value rendered on the server | Render a stable value and move browser work after hydration |
| Slow first load | Entire feature tree in the initial bundle | Lazy-load routes and split shared code |
| Guard checks pass but API returns 403 | Client guard treated as authorization | Enforce permission on the server |
| Form appears valid but API rejects | Duplicated validation rules drift | Share the contract or validate against the server schema |
| Build passes, deployed app 404s on refresh | Server rewrite missing for client routes | Configure the host to serve `index.html` for app routes |
| Memory grows after navigation | Subscriptions or DOM listeners not released | Use `takeUntilDestroyed`, `DestroyRef` or template lifecycle |

## Verification

Run the project's own checks, then verify the built artifact:

```bash
npm ci
npm run lint
npm test -- --watch=false
npm run build
```

Open the production build and check: initial route, direct deep-link refresh,
lazy route load, expired session, denied permission, form error, slow network
and a 200% zoom layout. For SSR, request a page with JavaScript disabled and
compare the rendered content with the hydrated result. A passing unit test does
not prove the router, server rewrite or hydration path works.

## Sources

- Angular, *Components*: https://angular.dev/guide/components
- Angular, *Signals*: https://angular.dev/guide/signals
- Angular, *Dependency injection*: https://angular.dev/guide/di
- Angular, *Routing*: https://angular.dev/guide/routing
- Angular, *Forms*: https://angular.dev/guide/forms
- Angular, *Server-side rendering*: https://angular.dev/guide/ssr
- Angular, *Testing*: https://angular.dev/guide/testing
- Angular, *Build and optimize*: https://angular.dev/guide/build

## Related

- `references/languages/typescript/typescript.md` — TypeScript types, strictness and declaration boundaries.
- `references/application-types/web/advanced-web.md` — full-stack request path, auth, caching and deployment.
- `references/application-types/web/frameworks.md` — framework selection across the web ecosystem.
- `references/engineering/design/ui-ux.md` — layout, states, accessibility and platform conventions.
