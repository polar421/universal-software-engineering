---
title: "Advanced JavaScript and TypeScript: runtime, types and application architecture"
topic: "languages/families/advanced-javascript-typescript"
scope: "Production JavaScript/TypeScript engineering: event loop, V8 behaviour, workers, modules, advanced types, frontend/backend architecture and WebAssembly boundaries"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://nodejs.org/en/learn/asynchronous-work/event-loop-timers-and-nexttick
  - https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Execution_model
  - https://v8.dev/blog/fast-properties
  - https://v8.dev/blog/trash-talk
  - https://www.typescriptlang.org/docs/handbook/2/types-from-types.html
  - https://www.typescriptlang.org/docs/handbook/project-references.html
  - https://web.dev/articles/vitals
  - https://nodejs.org/api/worker_threads.html
related:
  - references/application-types/web/advanced-web.md
  - references/languages/families/advanced-multi-language.md
  - references/languages/families/javascript-typescript.md
  - references/engineering/performance/performance.md
---

# Advanced JavaScript and TypeScript

JavaScript's execution model is small enough to state in a paragraph and subtle
enough to cause most production incidents in a large application: a blocked
event loop, an unhandled rejection, a retained listener, a dual-package
singleton, a hydration mismatch. TypeScript removes a class of mistakes before
runtime, but its types erase, so it cannot validate data or prove that the
runtime resolved the module you meant.

Coverage level 4: runtime mechanism, type-system design and the architecture
decisions that decide whether an application stays correct under load.

## When to use this page

- Diagnosing an event-loop stall, memory leak or process exit on rejection.
- Designing worker, shared-memory or WebAssembly boundaries.
- Untangling ESM/CJS resolution, conditional exports or a dual-package hazard.
- Designing advanced TypeScript that stays readable and compiles quickly.
- Setting frontend state ownership, rendering and hydration architecture.
- Designing a Node service's request lifecycle, auth, jobs and shutdown.

## Contents

- Execution: [runtime](#runtime-model) · [event loop](#the-event-loop-precisely) · [V8](#v8-behaviour-that-changes-application-code) · [async](#async-correctness-and-cancellation) · [workers](#workers-and-shared-memory) · [modules](#modules-and-package-boundaries)
- Applications: [TypeScript](#typescript-at-depth) · [frontend](#frontend-architecture) · [backend](#backend-architecture) · [performance](#performance-engineering) · [Wasm](#webassembly-boundaries)
- Operations: [platform](#platform-notes) · [failures](#failure-modes) · [verification](#verification)

## Runtime model

The language is standardized; the host is not.

| Capability | Browser | Node.js | Edge/serverless |
| --- | --- | --- | --- |
| Entry point | Document or worker | Module or script | Request handler |
| Filesystem | Sandboxed OPFS only | `node:fs` | Usually absent |
| Shared memory | `SharedArrayBuffer` with isolation | `SharedArrayBuffer` | Runtime-dependent |
| Process control | None | `child_process`, signals | None |

`node -p "[typeof fetch, typeof structuredClone, typeof Promise.withResolvers].join(' ')"`
printed `function function function` on Node 24.21.0; older LTS lines differ.

## The event loop, precisely

Each agent has one call stack. Work that cannot run now is queued as a
macrotask (task) or a microtask. The loop runs one task to completion, then
drains all microtasks before the next task. Nothing preempts running
JavaScript: synchronous work blocks timers, I/O, rendering and health checks.

Node's phases are timers, pending callbacks, poll, check (`setImmediate`) and
close; microtasks and `process.nextTick` run between phases and after each
callback. The browser has task sources rather than phases, but the priority rule
is the same. `requestAnimationFrame` runs before paint; `requestIdleCallback` is
opportunistic, not a deadline.

### An ordering example

Run `node io-order.cjs` (CommonJS avoids the module-evaluation microtask turn):

```js
const fs = require("node:fs");
fs.readFile(__filename, () => {
  setTimeout(() => console.log("timeout"), 0);
  setImmediate(() => console.log("immediate"));
  Promise.resolve().then(() => console.log("microtask"));
  process.nextTick(() => console.log("nextTick"));
  console.log("callback sync");
});
```

On Node 24.21.0 the output was stable across repeated runs:

```text
callback sync
nextTick
microtask
immediate
timeout
```

The poll callback runs first. `nextTick` precedes promise microtasks, then the
check phase runs the immediate, and the timer runs next turn. At module scope,
`setTimeout(0)` versus `setImmediate()` is not portable: in an ESM module on the
same host, `nextTick` ran after promise microtasks. Do not build ordering on it.

- Recursive `queueMicrotask`/`nextTick` starves I/O and rendering.
- `await` yields to microtasks, not the renderer; resolved chains delay paint.
- Timer delays are minimums; `setInterval` overlaps async callbacks, so self-schedule.

## V8 behaviour that changes application code

V8 compiles to bytecode, then optimizes hot functions on speculative type and
shape assumptions. Source structure changes whether those assumptions hold.

Every object has a hidden class (map) describing layout. Adding properties in a
consistent order creates a stable map chain that inline caches specialize on.
Conditional properties, different key order and `delete` create new maps; access
becomes polymorphic or megamorphic. Omit a property at construction rather than
deleting it, keep field order fixed, and use `Map` for unbounded string-keyed
data. Arrays have element kinds (packed integers, doubles, objects, holey
variants); one hole or mixed type moves an array to a more general
representation, and the transition is one-way. `--trace-opt` and `--trace-deopt`
show why a function was optimized or fell back; read them before rewriting a
micro-benchmark.

New objects are allocated in the young generation and collected by a scavenger
that copies survivors between semi-spaces. Survivors are promoted to the old
generation, collected by mark-compact or mark-sweep with incremental and
concurrent marking. Allocation is cheap; retention is what costs. Large arrays
and buffers live in large-object space and are expensive to copy. `global.gc()`
exists only with `--expose-gc` and is a diagnostic, not a fix.

Use `node --trace-gc app.js` for pause and heap growth, `--max-old-space-size`
to change the heap ceiling, and `--inspect` for heap snapshots. `process.memoryUsage()`
separates `rss`, `heapTotal`, `heapUsed`, `external` and `arrayBuffers`; rising
`rss` with flat `heapUsed` points at native memory, Buffers or an addon.
Compare retained sizes across three snapshots, not shallow sizes. A removed DOM
node or closed socket stays alive while a closure, listener or array references
it. `WeakRef` and `FinalizationRegistry` are not deterministic and must not
manage resources with deadlines. Remove the reference: `removeEventListener`,
an `AbortController`, cache eviction.

## Async correctness and cancellation

An unhandled rejection is a bug. Node terminates by default; the browser fires
`unhandledrejection`. Add one process handler that logs structured context and
sets a failure exit code rather than serving with unknown state.

`Promise.all` rejects on the first failure but does not cancel the rest.
`Promise.allSettled` is the default for independent work. `Promise.race` leaves
the loser running. Real cancellation threads an `AbortSignal` through every
layer that can stop work: `fetch`, timers, database drivers, queues and loops.

```js
async function mapLimit(items, limit, fn, signal) {
  const results = new Array(items.length);
  let next = 0;
  async function worker() {
    while (true) {
      if (signal?.aborted) throw signal.reason ?? new DOMException("Aborted", "AbortError");
      const index = next++;
      if (index >= items.length) return;
      results[index] = await fn(items[index], index);
    }
  }
  await Promise.all(Array.from({ length: Math.min(limit, items.length) }, worker));
  return results;
}
```

This bounds concurrency and observes cancellation between items; it does not
cancel an in-flight `fn` unless `fn` also takes the signal.

- `Promise.withResolvers()` exposes a promise settled elsewhere.
- `return await` in `try/catch` is required for `catch` to see the rejection.
- `for await` applies backpressure only when the source does.
- `AbortSignal.timeout(ms)` creates a signal; `AbortSignal.any([a, b])` composes one.
- `AsyncLocalStorage` propagates context across awaits, not across workers.

## Workers and shared memory

A worker has its own stack, heap and loop. It cannot touch the DOM or the
parent's variables. Data crosses by message and is structured-cloned (a copy
proportional to size) unless transferred (transferables move ownership).

| Concern | Browser `Worker` | Node `worker_threads` |
| --- | --- | --- |
| Creation | `new Worker(url, { type: "module" })` | `new Worker(new URL("./w.js", import.meta.url))` |
| Transfer | `ArrayBuffer`, `MessagePort`, `OffscreenCanvas` | `ArrayBuffer`, `MessagePort` |
| Shared memory | `SharedArrayBuffer` (isolated page) | `SharedArrayBuffer` |
| Blocking wait | `Atomics.wait` only in workers | Only off the main thread |

A `SharedArrayBuffer` is shared, not copied. `Atomics` operations are
sequentially consistent for those operations; the rest of the buffer is ordinary
non-atomic data. Message passing is usually safer than building a lock from
`Atomics.wait`/`notify`. Browsers expose `SharedArrayBuffer` only on a
cross-origin-isolated page: send `Cross-Origin-Opener-Policy: same-origin` and
`Cross-Origin-Embedder-Policy: require-corp` (or credentialless), and expect
third-party resources without CORP/CORS to stop loading.

Size pools to the work: roughly one worker per available core for CPU-bound
tasks, leaving headroom. `os.availableParallelism()` and
`navigator.hardwareConcurrency` are hints. Worker startup costs milliseconds and
memory; reuse workers and recreate only for isolation or after a crash. Handle
`error` and `exit`; a throwing worker does not kill the parent.

## Modules and package boundaries

| Property | ESM | CommonJS |
| --- | --- | --- |
| Syntax | `import` / `export` | `require` / `module.exports` |
| Analysis | Static, before evaluation | Runtime, synchronous |
| Bindings | Live, read-only views | Copied values |
| Top-level await | Yes | No |
| Top-level `this` | `undefined` | `module.exports` |
| File selection | `.mjs` or `.js` with `"type": "module"` | `.cjs` or plain `.js` |

The `exports` field is the public contract; conditions match in order, with
`types` first and `default` last. Anything not listed is unreachable. Declare
each public entry as `{ "types": …, "import": …, "require": … }`.

The **dual-package hazard** appears when one process loads both builds: module
state, caches, class identities and `instanceof` diverge. Make the CJS entry a
thin wrapper over the ESM implementation, share state through a global symbol,
or ship ESM only.

Native ESM requires explicit extensions; bundlers often do not. Import maps are
browser-only; Node's `imports` field provides private aliases. `"Bundler"`
resolution can accept imports Node rejects, so test the built artifact. Recent
Node can `require()` some ESM graphs, but support depends on the version and
top-level await; check the minimum runtime.

## TypeScript at depth

TypeScript is structural and erased. Its job is to make illegal states
unrepresentable at the boundary and keep refactors honest; it is not a runtime
validator.

Mutable properties are checked covariantly (unsound for writes), method
parameters are bivariant unless `strictFunctionTypes` applies, and arrays are
covariant. Use `readonly` for inputs and explicit `in`/`out` annotations to
document intent:

```ts
type Producer<out T> = { get(): T };
type Consumer<in T> = { accept(value: T): void };
```

Conditional types distribute over a naked parameter, `infer` extracts
components, mapped types transform keys, and template literal types model string
protocols:

```ts
type Unwrap<T> = T extends PromiseLike<infer U> ? Unwrap<U> : T;
type EventName<T extends string> = `on${Capitalize<T>}`;
type Getters<T> = { [K in keyof T as `get${Capitalize<string & K>}`]: () => T[K] };
```

Prefer a named intermediate type over a deeply nested inline conditional, and
bound recursion: a type that compiles today can exceed instantiation limits
after one more union member. `satisfies` checks a contract without widening
literal inference (`const config = { retries: 3 } satisfies { retries: number }`).

A brand (`string & { readonly [brand]: "UserId" }`) models a validated
identifier; apply it in a parser, not with scattered `as` casts. Discriminated
unions plus an exhaustive `never` default turn a missing case into a compile
error; assign the narrowed value to `never` in the default branch.

`declare module "pkg"` augments an existing module only when the file is itself a
module; otherwise it replaces the declaration. Declaration merging lets
consumers extend an interface, so added members are API. `isolatedDeclarations`
requires explicit public types so a transpiler can emit `.d.ts` without
whole-program analysis. Project references split a repository into composite
projects; `tsc -b` builds only stale ones. `paths` aliases affect type
resolution only and do not rewrite emitted imports. Use `import type` with
`verbatimModuleSyntax` so type-only imports emit nothing.

```bash
npx tsc --noEmit --extendedDiagnostics
npx tsc --generateTrace trace-dir
```

If `Check time` or instantiation counts explode, simplify the type.
`skipLibCheck` hides dependency errors but does not make your types cheaper.

## Frontend architecture

Component boundaries follow change and ownership, not file size. The component
that owns a piece of state should be the one that can change it; global state
trades locality for hard-to-undo coupling.

| State kind | Owner | Example |
| --- | --- | --- |
| Local UI | Component | Open/closed, draft input |
| Shared UI | Nearest common parent or context | Selected tab, theme |
| URL (routing) | Router | Filters, pagination, shareable view |
| Server data | Query cache with a key | Profile, order list |
| Machine state | Explicit state machine | Checkout, upload, connection |

Client rendering ships JavaScript and builds the DOM. Server rendering returns
HTML and hydrates it. Static generation renders at build time. Streaming SSR
sends a shell early and fills Suspense boundaries as data resolves. Islands
hydrate only interactive regions. Server components keep component code on the
server and send a serialized tree, reducing client JavaScript but changing the
data and boundary model.

Hydration mismatches come from values that differ between server and client:
`Date.now()`, `Math.random()`, locale/timezone formatting, `window`-only
branches, invalid nesting and third-party DOM mutation. Fix the nondeterminism;
suppressing it forces a full re-render that can lose input.

Streaming changes failure handling: an error after the shell is sent cannot
change the HTTP status, so render an error boundary inside the stream. Put
primary content in the shell and boundaries where failures are independent.
Error boundaries do not catch handlers, timers or settled promises.

Component-level fetching creates waterfalls: parent fetches, renders child,
child fetches. Start independent requests together or move the graph to the
route/server layer. Every cache needs a key, lifetime, revalidation rule and
invalidation event; "forever" and "never" are policies, not defaults.

A design system is an API: tokens generate CSS variables and platform constants,
primitives compose, and accessibility (focus, keyboard, ARIA) is documented and
tested. Fix the system rather than bypassing it in one screen.

## Backend architecture

A request moves through accept, TLS, parse, route, middleware, validation,
authorization, handler, transaction, serialization, headers and telemetry.
Middleware order is behaviour. Security headers and request IDs come early;
body parsing needs a size limit; authentication precedes authorization; the
error handler is last so it catches everything above. A middleware that writes a
response without returning ends the chain and makes later layers dead code.

Validate at the boundary and parse into a domain type. A schema that accepts
unknown fields becomes mass assignment when the object reaches an ORM. Reject
unknown fields on writes, coerce only where the protocol requires it, and keep
validation failures distinct from authorization failures.

Authentication proves identity; authorization decides access on every object,
not just the route. Scope queries by subject (`WHERE owner_id = $1`), not a
template check. Cookie sessions need `HttpOnly`, `Secure`, `SameSite` and CSRF;
browser-stored bearer tokens are exposed to XSS. Rotate and revoke sessions.

Background work needs request-path rigor:

- Write the job and state change in one transaction (outbox), then publish.
- Make handlers idempotent; retries are inevitable.
- Back off exponentially with jitter, cap attempts, and use a dead-letter queue.
- Bound queues and shed load; an unbounded in-memory queue becomes an OOM crash.
- Set a visibility timeout longer than the worst-case handler.

Graceful shutdown is correctness. On `SIGTERM`, stop accepting connections,
drain in-flight requests within a deadline, stop consumers, flush telemetry,
close the pool, then exit. Windows signal semantics differ; test there.

Clustering multiplies processes, not state. In-memory sessions, rate-limit
counters and caches stop being coherent across workers; move them to a shared
store or make them stateless. Sticky sessions reduce the symptom without fixing
shared mutable state.

## Performance engineering

Measure the user-visible metric first. Core Web Vitals are LCP (loading), INP
(interaction) and CLS (layout stability). Field data reflects real devices and
networks; lab data explains a cause. Report percentiles and the sample window.

| Symptom | Measure | Typical cause |
| --- | --- | --- |
| Slow first paint | LCP breakdown, TTFB, waterfall | Server latency, blocking CSS, large hero |
| Laggy input | INP, long tasks, event timing | Main-thread work, heavy hydration |
| Layout jumps | CLS, shift attribution | Images without dimensions |
| Memory grows | Heap snapshots, allocation timeline | Listeners, caches, detached DOM |

Long tasks over 50 ms delay input and paint. Find them with the Performance
panel or `PerformanceObserver` for `longtask`, then chunk the work, move it to a
worker, or remove it. Wrapping a long task in `setTimeout` does not shorten it.

Bundle work is architectural. Inspect what is shipped (`vite build --debug`,
`webpack --analyze`, `source-map-explorer`), find duplicate versions, and split
at route or interaction boundaries. Tree shaking needs ESM and honest
`sideEffects` metadata; a barrel that re-exports everything can defeat it.

Profile with `node --cpu-prof`, `--heap-prof`, `--trace-gc` or `--inspect`; open
`.cpuprofile` in Chrome DevTools or speedscope. Use `perf` on Linux for native
stacks and off-CPU time; a JavaScript-only profile cannot explain an addon, TLS
or the filesystem.

Leaks in practice: a listener per request, a module-level `Map` cache, a timer
holding a closure, detached DOM, or a global metrics array. Reproduce under
load, compare retained objects, and fix the retention, not the heap limit.

## WebAssembly boundaries

Wasm runs in the same agent with separate linear memory. It cannot touch the
DOM, network or filesystem; every capability is an import supplied by the host.
Fetch the module, check `response.ok`, then call
`WebAssembly.instantiateStreaming(response, imports)`; pass a host-created
`WebAssembly.Memory` when the module needs a large or growable heap.

`instantiateStreaming` requires `Content-Type: application/wasm`; a wrong MIME
type fails before compilation. A trap surfaces as a JavaScript `RuntimeError`;
it does not corrupt the JS heap, but host state the module was mutating is now
inconsistent, so treat the operation as failed.

Boundary cost is dominated by data movement. A few scalars are cheap; copying a
large string or array per call is not. Batch calls, keep buffers alive and use
shared memory when both sides operate on the same bytes. WASI targets
server-side modules with capability-based filesystem and clock access; a browser
module using `env.fetch` is not a WASI module. Record the target and imports.

## Platform notes

| Concern | Browser | Node.js |
| --- | --- | --- |
| Globals | DOM, storage, `fetch` | `process`, `Buffer`, `node:*` |
| Loading | URL, MIME type, CORS | Filesystem, `exports` |
| Signals | None | `SIGINT`/`SIGTERM` (Windows differs) |
| Security | Same-origin, CSP, permissions | User, filesystem permissions |

Windows accepts both separators, is case-insensitive by default and reserves
names such as `CON`; Linux is case-sensitive. Use `node:path` and `URL`, never
string concatenation. PowerShell quoting, `$LASTEXITCODE` and separators differ
from Bash; test the shell you claim to support. A container with a read-only
filesystem, non-root user and memory limit exposes assumptions about temp files,
ports and heap sizing. A serverless platform may freeze the process between
requests, so timers and in-memory queues are not durable.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Health check times out at moderate CPU | Synchronous work or recursive microtasks | Worker, chunking, remove recursion |
| RSS rises, `heapUsed` flat | Native buffers, addon leak | Track `arrayBuffers`/`external` |
| `instanceof` fails across packages | Dual-package hazard | ESM-only, CJS wrapper, shared symbol |
| Hydration warning and re-render | Nondeterministic render, invalid nesting | Move time/random/browser branches out |
| Process exits after a request | Unhandled rejection | Await or catch every promise |
| `SharedArrayBuffer` undefined | Page not cross-origin isolated | COOP/COEP headers |
| `ERR_REQUIRE_ESM` | CJS requires ESM-only package | Dynamic `import()`, upgrade, or compatible entry |
| Timer callbacks late under load | Event loop blocked | Measure loop delay, reduce task size |
| Type-check passes, import fails at runtime | Resolver differs from Node | `NodeNext`, test the built artifact |

## Verification

```bash
node --check dist/server.js
npx tsc --noEmit
node --test
node --cpu-prof --cpu-prof-dir=profiles dist/server.js
```

For a browser build, load the production artifact, check the console for
hydration and CSP errors, record a performance trace of the changed
interaction, and inspect module MIME types and cache headers. This host has no
browser harness for this page, so those checks are documented, not executed.

The event-loop example and the concurrency limiter were executed on Node
24.21.0; the limiter returned results with peak concurrency 3. The type snippets
compile under `tsc --strict` (TypeScript 5). Browser checks were not run, and a
green type-check is not runtime evidence.

## Sources

- Node.js event loop: <https://nodejs.org/en/learn/asynchronous-work/event-loop-timers-and-nexttick>
- MDN execution model: <https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Execution_model>
- V8 fast properties: <https://v8.dev/blog/fast-properties>
- V8 Orinoco GC: <https://v8.dev/blog/trash-talk>
- TypeScript types from types: <https://www.typescriptlang.org/docs/handbook/2/types-from-types.html>
- TypeScript project references: <https://www.typescriptlang.org/docs/handbook/project-references.html>
- web.dev Core Web Vitals: <https://web.dev/articles/vitals>
- Node.js `worker_threads`: <https://nodejs.org/api/worker_threads.html>

## Related

- `references/application-types/web/advanced-web.md` — full-stack request, rendering, auth and deployment architecture.
- `references/languages/families/advanced-multi-language.md` — WebAssembly, native addons and process boundaries.
- `references/languages/families/javascript-typescript.md` — setup, publishing and runtime selection.
- `references/engineering/performance/performance.md` — measurement discipline shared across languages.
