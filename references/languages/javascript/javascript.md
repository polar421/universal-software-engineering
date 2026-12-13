---
title: "JavaScript: event loop, modules and runtime targets"
topic: "languages/javascript/javascript"
scope: "JavaScript event loop, modules, prototypes, async control flow, browser and server runtime targets, supply chain and testing"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://developer.mozilla.org/en-US/docs/Web/JavaScript
  - https://tc39.es/ecma262/
  - https://nodejs.org/api/
  - https://deno.com/manual
  - https://bun.sh/docs
related:
  - references/languages/families/javascript-typescript.md
  - references/application-types/web/frontend.md
  - references/application-types/web/backend.md
---

# JavaScript

JavaScript is a dynamic, prototype-based language standardised by ECMA-262. The same source can run in a browser,
Node.js, Deno, Bun, an edge worker or an embedded runtime, but those environments do not provide the same APIs, module
resolution, permissions or concurrency primitives. This page explains the language and host boundaries that cause
production failures: the event loop, module systems, prototype lookup, async control flow, runtime differences and the
dependency supply chain. Runtime installation and the TypeScript toolchain are covered in
`references/languages/families/javascript-typescript.md`.

## When to use this page

- A promise resolves but the UI still freezes, or a timer fires in an unexpected
  order.
- A package works in Node but fails in the browser, Deno, Bun or an edge runtime.
- CommonJS and ES modules collide during a build or at runtime.
- Prototype mutation or `this` binding produces behaviour that is hard to trace.
- You need to review a dependency tree, install script or postinstall hook.
- For TypeScript's type system, read the sibling TypeScript page; for frontend
  rendering and accessibility, read
  `references/application-types/web/frontend.md`.

## The model

### The event loop

JavaScript runs one call stack per agent. Asynchronous work is coordinated by a host event loop. The precise phases are
host-specific, but the durable rule is:

1. Run the current synchronous stack to completion.
2. Drain the microtask queue (promise reactions, `queueMicrotask`, mutation observers in browsers).
3. Run the next macrotask (timer, I/O callback, message event).
4. Repeat, rendering between tasks when the host decides to render.

A promise callback is a microtask, so it runs before the next timer even when the timer was scheduled first. A long
synchronous loop blocks timers, rendering, input and network callbacks. `await` yields to the microtask queue; it does
not move work to another thread. CPU-bound work needs a worker, a child process or a native addon.

```js
console.log("A");
setTimeout(() => console.log("D"), 0);
Promise.resolve().then(() => console.log("C"));
console.log("B");
// Order: A, B, C, D. Illustrative; not executed in this batch.
```

### Modules

ES modules (`import`/`export`) are the standard. They are statically analysed, live-bound and evaluated once per module
graph. CommonJS (`require`/`module.exports`) is the older Node system: synchronous loading, a mutable exports object,
and `require` available at runtime.

Mixing them creates three common failures:

- A package exports different entry points for `import` and `require`; the two
  graphs load separate state.
- A default export is wrapped differently by an interop layer.
- Top-level `await` is legal in an ES module but not in CommonJS.

Use `"type": "module"` deliberately, declare `exports` in published packages, and test both import styles if consumers
may use either. Do not rely on a bundler to hide a resolution error that production will expose.

### Prototypes and `this`

Objects inherit through a prototype chain. A property lookup walks the chain; assignment creates or updates an own
property, it does not update a prototype property unless you explicitly assign through the prototype. `class` syntax is
prototype-based inheritance with a clearer surface, not a separate object model.

`this` is determined by the call site for normal functions, lexical for arrow functions, and explicitly bound by
`call`/`apply`/`bind`. Losing `this` when passing a method as a callback is a design smell: bind once at construction,
use an arrow wrapper, or make the function take its data explicitly.

## Working knowledge

### Project layout

Use `package.json`, one lockfile, `src/` and `test/`. Declare the public entry points in `exports`, including the
`types` condition when the package ships declarations. Test the packed artifact from a separate consumer; importing
from inside the package can bypass the map.

### Async control flow

```js
async function loadAll(ids, fetchOne, limit = 8) {
  const results = [];
  let next = 0;

  async function worker() {
    while (next < ids.length) {
      const index = next++;
      results[index] = await fetchOne(ids[index]);
    }
  }

  await Promise.all(Array.from({ length: Math.min(limit, ids.length) }, worker));
  return results;
}
```

This is a bounded worker pool, not an unbounded `Promise.all(ids.map(...))`. The latter starts every request at once and
can exhaust sockets, file handles or a rate limit. `Promise.all` rejects on the first failure but does not cancel the
other promises; use `Promise.allSettled` when every result matters, and an `AbortController` when the underlying API
supports cancellation.

- Do not mix callbacks and promises without a wrapper that handles both error
  paths.
- Never leave a promise rejection unhandled; attach a handler at the boundary.
- `await` inside a loop is sequential. That is correct for dependent work and
  wrong for independent work that should be bounded and concurrent.
- Timers are not precise. Use a monotonic clock for elapsed time and do not
  build scheduling logic on `setTimeout` drift.
- `queueMicrotask` can starve I/O if it recursively schedules more microtasks.

### Runtime targets

| Target | Strength | Constraint to check |
| --- | --- | --- |
| Browser | DOM, Web APIs, user-facing UI | No filesystem or raw sockets; CORS, CSP and storage limits |
| Node.js | Mature server ecosystem, native addons | CommonJS/ESM interop, permissions and event-loop blocking |
| Deno | Web-standard APIs and explicit permissions | Different module and package conventions; permission flags |
| Bun | Integrated runtime, package manager and test runner | Compatibility surface and native module behaviour |
| Edge/serverless | Low-latency global execution | Restricted APIs, cold starts, CPU and duration limits |

Write the host boundary explicitly. A module that imports `node:fs` cannot run in a browser. A module that assumes
`document` cannot run on a server. Put host-specific code behind an adapter and test each adapter in its real runtime.
Feature detection is safer than user-agent sniffing, but it does not replace a build-target check.

### Package and supply-chain hygiene

```bash
npm ci
npm ls --all
npm audit --omit=dev
npm pack --dry-run
```

`npm ci` installs from the lockfile and removes the existing tree; use it in CI. `npm install` may update the lockfile
and is a development command, not a reproducible install. Review lifecycle scripts: `preinstall`, `install` and
`postinstall` execute code with the installing user's privileges. Use `--ignore-scripts` where the dependency does not
need a build step, and allow scripts only for packages that require them. Pin CI actions and container images by digest
where the platform supports it.

## Testing and debugging

- Use the runtime's built-in test runner or the project's existing framework;
  do not add a second test stack for one file.
- Test the public module boundary, not private functions.
- Use fake timers for scheduling logic and real timers for integration tests
  that depend on the host.
- Test both success and rejection paths; an unhandled rejection should fail the
  test run.
- For browser code, run at least one test in a real browser engine; a jsdom
  test does not prove layout, CSP or Web API behaviour.
- Use `AbortController` tests to prove cancellation reaches the transport.

```bash
node --test
node --test --test-name-pattern 'order'
node --inspect-brk src/index.js
```

The debugger attaches to the process, not to a promise. To diagnose a hang, capture a stack of the synchronous work,
inspect pending handles with the runtime's diagnostics, and check whether the event loop is starved by a microtask loop
or a CPU-bound callback.

## Security

- Treat all input as hostile: URL parameters, `postMessage` payloads, files,
  environment variables and third-party API responses.
- Never pass untrusted strings to `eval`, `new Function`, `innerHTML` or a shell.
  Use a parser, a template with escaping, or a structured API.
- Cookies used for sessions need `HttpOnly`, `Secure` and an appropriate
  `SameSite` policy; CSRF protection is still required for cookie-authenticated
  state changes.
- A Content Security Policy is a mitigation, not a substitute for output
  encoding. Avoid `unsafe-inline` and `unsafe-eval`.
- Do not expose secrets in client bundles. Anything shipped to a browser is
  public, including source maps and environment variables inlined by a bundler.
- Lockfiles and install scripts are part of the attack surface. Review new
  dependencies and keep the tree small.

## Performance

Measure in the target runtime. A Node benchmark does not predict browser rendering, and a browser benchmark does not
predict server throughput. Separate CPU time from wall time and report percentiles. A synchronous JSON parse, a
catastrophic regex or a CPU-heavy loop blocks every other callback; move CPU work to a worker or another process. For
memory, inspect retained heap rather than RSS alone.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Timer runs after a promise that was scheduled later | Promise reactions are microtasks; timers are tasks | Reorder the control flow; do not depend on timer ordering for correctness |
| UI freezes during a request | CPU-bound synchronous work on the main thread | Move work to a worker; yield between chunks |
| `require` works locally, `import` fails in production | Package exports or module type mismatch | Declare `exports` and `type`; test the packed artifact in a clean consumer |
| Two copies of a library hold separate state | Dual package graph or duplicate dependency | Deduplicate the tree; use a single module format at the boundary |
| `this` is undefined in a callback | Method passed without its receiver | Bind at construction or pass data explicitly |
| Process exits with an unhandled rejection | Missing boundary handler or floating promise | Attach handlers; fail fast at the process boundary |
| Install works locally, CI fails | Lockfile not committed or install scripts blocked | Use `npm ci`; review scripts; pin the toolchain |
| Memory grows after every request | Listener, cache or timer retained | Remove listeners; bound caches; take a heap snapshot |

## Verification

This page is documentation-only. No JavaScript example was executed for this batch. To verify a real project, run the
test suite with the same runtime and module mode used in production, pack the package and install it in a clean
consumer, then exercise the built artifact in its actual host. Check the event loop with a deliberate CPU-heavy task,
verify cancellation through the transport, and inspect the dependency tree and install scripts. A browser test is not
evidence that a server build works, and a Node test is not evidence that a browser bundle renders.

## Sources

- MDN JavaScript guide and reference:
  <https://developer.mozilla.org/en-US/docs/Web/JavaScript>
- ECMA-262 language specification: <https://tc39.es/ecma262/>
- Node.js API documentation: <https://nodejs.org/api/>
- Deno manual: <https://deno.com/manual>
- Bun documentation: <https://bun.sh/docs>

## Related

- `references/languages/families/javascript-typescript.md` — runtime
  installation, TypeScript configuration, bundling and package publishing.
- `references/application-types/web/frontend.md` — browser rendering,
  accessibility, assets and frontend architecture.
- `references/application-types/web/backend.md` — Node services, API contracts,
  authentication and deployment.
