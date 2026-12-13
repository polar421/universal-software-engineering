---
title: "Frontend engineering: the browser as a runtime"
topic: "application-types/web/frontend"
scope: "How browsers render, how to structure frontend code, and how to make interfaces fast, accessible and secure"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://developer.mozilla.org/en-US/docs/Web
  - https://web.dev/articles/vitals
  - https://www.w3.org/WAI/standards-guidelines/wcag/
  - https://html.spec.whatwg.org/
related:
  - references/application-types/web/frameworks.md
  - references/engineering/design/accessibility-i18n.md
  - references/application-types/web/backend.md
  - references/engineering/performance/performance.md
---

# Frontend engineering

The browser is a constrained, hostile, backwards-compatible runtime. Frontend
work goes wrong when it is treated as "just HTML and a framework": the failures
are layout thrash, hydration mismatches, inaccessible controls, bundle bloat,
and security holes opened by rendering untrusted data.

## When to use this page

- Building or changing a browser interface, single-page app or server-rendered site.
- Diagnosing slow loads, layout shift or interaction latency.
- Choosing between client rendering, SSR, SSG and islands.
- Reviewing frontend code for accessibility or XSS.
- Setting up a frontend project, bundler and performance budget.

For framework-specific routing and data APIs read `web/frameworks.md`. For
server APIs read `web/backend.md`. For WCAG detail read
`design/accessibility-i18n.md`.

## Contents

1. The rendering pipeline
2. HTML is the application
3. CSS architecture that survives
4. Components and state
5. TypeScript and bundling
6. Performance and Core Web Vitals
7. Rendering strategies
8. Accessibility is correctness
9. Security in the browser
10. Compatibility and progressive enhancement
11. Project layout
12. Failure modes
13. Verification

## 1. The rendering pipeline

A browser turns bytes into pixels in stages. Knowing which stage a change
touches explains most performance advice.

```text
HTML bytes -> parse -> DOM
CSS bytes  -> parse -> CSSOM
                 \        /
                  style/layout -> paint -> composite -> screen
JS: parse -> compile -> execute (can mutate DOM/CSSOM at any point)
```

- **DOM/CSSOM construction** is incremental and can be blocked by synchronous
  scripts and stylesheets.
- **Layout** computes geometry. Reading `offsetWidth`, `getBoundingClientRect`
  or `scrollTop` forces it. Writing styles after a read in the same frame causes
  layout thrash.
- **Paint** rasterises layers; **composite** combines them on the GPU.
  `transform` and `opacity` can be composited without layout or paint; changing
  `width`, `top` or `font-size` usually cannot.
- The main thread also runs JavaScript. Long tasks block input handling, which
  is what Interaction to Next Paint measures.

Practical consequences:

- Prefer `transform`/`opacity` for animation; use `will-change` sparingly.
- Batch DOM reads and writes; do not read layout in a loop after writing.
- Keep the initial JS small; defer non-critical work until after first paint.
- A web worker moves CPU work off the main thread but cannot touch the DOM.

## 2. HTML is the application

Semantic HTML gives you keyboard behaviour, form validation, screen-reader
structure and browser autofill for free. Most "we need a custom component"
problems are missing native elements.

```html
<form action="/subscribe" method="post">
  <label for="email">Email</label>
  <input id="email" name="email" type="email" autocomplete="email" required>
  <button type="submit">Subscribe</button>
</form>
```

Guidelines:

- One `<h1>` per page; headings in order; landmarks (`header`, `nav`, `main`,
  `footer`, `aside`) for structure.
- Use `<button type="button">` for actions and `<a href>` for navigation. A
  clickable `<div>` loses keyboard, focus and context-menu behaviour.
- Labels are not placeholders. Placeholders vanish on input and are not read
  reliably by assistive technology.
- `lang` on `<html>`; `dir` when the content direction differs.
- Images need `alt` (empty for decorative), `width`/`height` to reserve space.
- Lazy-load below-the-fold images with `loading="lazy"`, not the hero image,
  which delays LCP.
- Forms: correct `type`, `name`, `autocomplete`, server-side validation, and
  `<fieldset>`/`<legend>` for groups.

## 3. CSS architecture that survives

The cascade is a feature. Fight it with structure, not `!important`.

**Cascade layers** make origin and order explicit:

```css
@layer reset, tokens, base, components, utilities;

@layer tokens {
  :root {
    --color-bg: oklch(98% 0.01 250);
    --color-text: oklch(22% 0.02 250);
    --space-2: 0.5rem;
    --radius: 0.5rem;
  }
}

@layer components {
  .card {
    background: var(--color-bg);
    color: var(--color-text);
    padding: var(--space-2);
    border-radius: var(--radius);
  }
}
```

**Layout**: use flexbox for one-dimensional flow, grid for two dimensions,
container queries for components that must adapt to their container rather than
the viewport.

```css
.card-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(min(18rem, 100%), 1fr));
  gap: 1rem;
}

@container (min-width: 30rem) {
  .card { grid-template-columns: 8rem 1fr; }
}
```

**Responsive strategy**: design from content breakpoints, not device names.
Use fluid type and spacing with `clamp()`, but test at 320 px, 200% zoom and
with long translations. Avoid fixed heights for text containers.

**Theming**: define semantic tokens (`--color-surface`, `--color-danger`) once,
map them to light/dark and high-contrast variants, and let components consume
only semantic names. Respect `prefers-color-scheme` and
`prefers-reduced-motion`.

**Specificity**: keep selectors shallow; scope by component; avoid IDs for
styling; do not use `!important` to win a fight you created.

## 4. Components and state

A component is a function from state to UI. Keep the boundary honest:

- **Local state** for UI that only one component owns (open/closed, draft text).
- **Lifted state** when siblings must agree.
- **Server state** fetched and cached separately from client state; do not copy
  it into a global store and forget invalidation.
- **URL state** for anything shareable, bookmarkable or back-button relevant
  (filters, tabs, pagination).
- **Global state** only for genuinely cross-cutting concerns (session, theme,
  feature flags).

Framework-agnostic rules:

1. Derive what can be derived; do not store redundant copies.
2. Normalise collections by id when updates are frequent.
3. Keep effects for synchronisation with the outside world, not for
   computation that belongs in render.
4. Cancel in-flight work on unmount/navigation; ignore stale responses with a
   request id or abort signal.
5. Test behaviour through the UI, not internal state.

## 5. TypeScript and bundling

TypeScript prevents a class of mistakes but does not validate runtime data.
Parse network and storage input at the boundary (Zod, Valibot, hand-written
guards) and let the type flow inward.

```ts
type User = { id: string; name: string };

function isUser(value: unknown): value is User {
  return typeof value === "object" && value !== null
    && typeof (value as User).id === "string"
    && typeof (value as User).name === "string";
}

const data: unknown = await response.json();
if (!isUser(data)) throw new Error("unexpected payload");
```

Bundling choices:

- **Vite** for app development: fast dev server, Rollup production build.
- **esbuild** for libraries and simple pipelines; fast, fewer transforms.
- **Rollup** for library output with fine-grained control.
- **Framework meta-builds** (Next, Nuxt, SvelteKit, Astro) own the bundling;
  do not add a second bundler on top without a reason.
- Ship ESM to modern browsers; transpile only what the support matrix requires.
  Check `browserslist` and the actual output size, not the source size.

Measure with the bundle analyser, and treat a dependency's transitive weight as
part of its cost.

## 6. Performance and Core Web Vitals

| Metric | Measures | Common cause of failure |
| --- | --- | --- |
| LCP | When the largest visible element renders | Slow server/TTFB, render-blocking CSS, hero image, client-only rendering |
| INP | Responsiveness to input | Long tasks, heavy hydration, large DOM updates |
| CLS | Unexpected layout movement | Missing image dimensions, injected banners, font swap |

Method:

1. Measure in the field if possible (Real User Monitoring), then reproduce in
   the lab with throttling and a cold cache.
2. Record a baseline with the same device profile and network.
3. Fix the largest contributor, not the most discussed one.
4. Re-measure and keep the number.

A budget makes regressions visible:

```json
{
  "initialJs": "170 kB compressed",
  "initialCss": "40 kB compressed",
  "heroImage": "120 kB",
  "lcp": "2.5 s on mid-tier mobile, slow 4G",
  "inp": "200 ms p75",
  "cls": "0.1"
}
```

Techniques that usually pay: server-render the critical shell, preload the LCP
image and font, self-host/subset fonts with `font-display: swap`, split routes,
remove unused polyfills, avoid layout reads in scroll handlers, virtualise very
long lists, and defer analytics until after interaction.

Do not "optimise" by removing content, hiding the LCP element, or shipping a
skeleton that never resolves. Those improve the metric and damage the product.

## 7. Rendering strategies

| Strategy | HTML arrives | Good for | Costs |
| --- | --- | --- | --- |
| CSR | Empty shell; JS renders | Highly interactive, authenticated apps | Slow first paint, SEO risk, large JS |
| SSR | Rendered per request | Personalised pages, fresh data | Server cost, hydration, caching complexity |
| SSG | Pre-rendered at build | Content, docs, marketing | Rebuild for changes; stale until rebuilt |
| ISR / revalidate | Pre-rendered, refreshed on a schedule/on demand | Large content sites | Cache invalidation semantics |
| Islands | Static HTML plus selective hydration | Content sites with pockets of interactivity | Framework constraints, integration seams |
| Streaming SSR | Chunks flushed as ready | Slow data sources, large pages | Error handling after headers, crawler nuance |

Hydration is the risky seam: server and client must produce the same markup.
Common causes of mismatch are `Date.now()`, `Math.random()`, locale-dependent
formatting, `window` access during render, and invalid nesting the parser
repairs. Render time-dependent values after mount or pass them from the server.

## 8. Accessibility is correctness

Accessibility is not a later audit; it is how the interface behaves for keyboard
and assistive-technology users.

- Every interactive control is reachable and operable by keyboard, with a
  visible focus indicator. Do not remove outlines without replacing them.
- Focus order follows visual order. Modals trap focus deliberately and restore
  it on close; route changes move focus to the new heading or main region.
- Use native semantics before ARIA. Incorrect ARIA is worse than none.
- Colour is never the only carrier of meaning; contrast meets WCAG AA
  (4.5:1 for normal text, 3:1 for large text and UI components).
- Respect `prefers-reduced-motion`; avoid autoplaying media with sound.
- Form errors are announced, associated with the field, and preserve input.
- Test with a keyboard only, then with one screen reader (Orca on Linux,
  Narrator on Windows, VoiceOver on macOS/iOS, TalkBack on Android), then with
  zoom at 200% and 400%.

Automated scanners catch perhaps a third of issues. They do not replace manual
keyboard and screen-reader checks.

## 9. Security in the browser

The browser trusts the server's JavaScript completely; everything else is
untrusted input.

- **XSS**: never inject untrusted strings as HTML. Prefer text nodes and
  framework escaping. If HTML is unavoidable, sanitise with a maintained
  library and a strict allowlist. `dangerouslySetInnerHTML`, `v-html`,
  `innerHTML` and `document.write` are audit points.
- **CSP**: restrict script sources, disallow inline script where possible, use
  nonces or hashes, and treat `unsafe-inline` as a finding. CSP is a mitigation,
  not a substitute for escaping.
- **CSRF**: cookies used for authenticated state changes need `SameSite`,
  CSRF tokens or origin checks. `SameSite=Lax` is a default, not a complete
  defence for all flows.
- **Third-party scripts** run with your origin's privileges. Each one is a
  supply-chain decision; load them with `defer`, restrict with CSP, and remove
  what nobody uses.
- **Secrets** never belong in frontend code or build-time public variables.
- **postMessage** handlers validate `event.origin` and the message shape.
- **Open redirects** and URL parameters that become `href`/`src` need schemes
  validated (`javascript:` is not a URL you want).
- **Dependencies**: audit the lockfile, pin CI installs, and review postinstall
  scripts before adding a package.

## 10. Compatibility and progressive enhancement

Feature-detect instead of user-agent sniffing:

```js
if ("showPicker" in HTMLInputElement.prototype) {
  input.showPicker();
} else {
  input.focus();
}
```

Use `@supports` for CSS. Ship a working baseline (semantic HTML, server-rendered
content, ordinary links and forms) and layer enhancements. Test the support
matrix the product actually claims; "works in Chrome" is not a matrix.

## 11. Project layout

```text
web/
├── index.html                 app shell (or framework entry)
├── public/                    static files copied verbatim
├── src/
│   ├── main.ts                bootstrap
│   ├── app/                   routes/screens
│   ├── components/            reusable UI + styles
│   ├── features/              domain slices (api, state, ui)
│   ├── lib/                   framework-free helpers
│   ├── styles/                tokens.css, base.css, layers.css
│   └── types/                 shared types
├── tests/                     component and e2e tests
├── vite.config.ts
├── tsconfig.json
└── package.json
```

Keep framework-free domain logic in `lib/` or `features/*/model` so it can be
tested without a DOM and reused by a server or mobile client.

## 12. Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Page flashes then changes | Client render overwrote server markup; hydration mismatch | Render identical initial state; move time/random/locale reads after mount |
| Click feels delayed | Long task or heavy hydration | Split work, defer non-critical JS, profile with Performance panel |
| Layout jumps on load | Images/banners/fonts without reserved space | Set dimensions, reserve slots, use font metrics |
| Styles "randomly" lose | Specificity war, unlayered overrides | Move to cascade layers, reduce selector depth |
| Modal focus escapes | No focus trap/restore | Implement dialog semantics or use native `<dialog>` |
| Form submits twice | No idempotency and double event binding | Disable while submitting, server-side idempotency key |
| Works locally, blank in production | Absolute asset paths, missing env, CSP block | Check console/network on the built artifact, verify base path |
| SEO traffic collapses | Content rendered only on the client or blocked by robots | Server-render or pre-render, check robots and canonical URLs |

## 13. Verification

```bash
npm ci
npm run typecheck          # tsc --noEmit
npm run lint
npm run test
npm run build
npx serve dist             # inspect the production artifact, not the dev server
```

Then, on the built artifact:

- Load with cache disabled and network throttled; record LCP/INP/CLS.
- Tab through every interactive element; confirm visible focus and logical order.
- Run one screen reader over the primary flow.
- Check the console and network panel for errors and blocked resources.
- Submit forms with invalid, empty and oversized input.
- Confirm that no secret or internal URL is present in the bundle.
- Test the declared browser matrix, including one browser you did not develop in.

Static analysis does not prove runtime behaviour. A passing build with a blank
page is a failure.

## Sources

- MDN Web Docs, https://developer.mozilla.org/en-US/docs/Web
- WHATWG HTML Standard, https://html.spec.whatwg.org/
- web.dev, Core Web Vitals, https://web.dev/articles/vitals
- W3C WCAG 2.2, https://www.w3.org/WAI/standards-guidelines/wcag/

## Related

- `references/application-types/web/frameworks.md` for framework selection and rendering APIs.
- `references/application-types/web/backend.md` for the server side of the contract.
- `references/engineering/design/accessibility-i18n.md` for WCAG detail and localisation.
- `references/engineering/performance/performance.md` for measurement discipline.
