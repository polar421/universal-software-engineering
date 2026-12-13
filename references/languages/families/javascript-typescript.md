---
title: "JavaScript and TypeScript: runtimes, modules, types and tooling"
topic: "languages/families/javascript-typescript"
scope: "How JS/TS executes across browser, Node, Deno and Bun, how to configure TypeScript honestly, and how to build and publish packages"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://tc39.es/ecma262/
  - https://developer.mozilla.org/en-US/docs/Web/JavaScript
  - https://www.typescriptlang.org/docs/handbook/intro.html
  - https://nodejs.org/docs/latest/api/
  - https://docs.npmjs.com/
  - https://vitest.dev/guide/
related:
  - references/application-types/web/frontend.md
  - references/application-types/web/backend.md
  - references/engineering/tooling/build-systems.md
  - references/languages/csharp/csharp-dotnet.md
---

# JavaScript and TypeScript

JavaScript is the only language that runs natively in every browser, and it now
runs on servers, edge functions, desktop shells and embedded runtimes. That reach
is also the source of most confusion: the same syntax has different globals,
different module rules, different performance characteristics and different
failure modes depending on where it executes. TypeScript adds a compile-time
type system on top, but it erases at runtime, so it prevents some bugs and none
of the ones caused by untrusted data, missing validation or a wrong runtime
assumption.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Runtime targets](#runtime-targets)
- [Modules and resolution](#modules-and-resolution)
- [The event loop](#the-event-loop)
- [TypeScript configuration](#typescript-configuration)
- [The type system in practice](#the-type-system-in-practice)
- [Async patterns and failure handling](#async-patterns-and-failure-handling)
- [Node-specific work](#node-specific-work)
- [Dependencies and package management](#dependencies-and-package-management)
- [Building and bundling](#building-and-bundling)
- [Testing, linting and formatting](#testing-linting-and-formatting)
- [Performance](#performance)
- [Publishing packages and CLIs](#publishing-packages-and-clis)
- [Browser-specific notes](#browser-specific-notes)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Setting up a TypeScript project, a library or a CLI that must run on more than
  one runtime.
- Debugging `ERR_REQUIRE_ESM`, `Cannot use import statement outside a module`,
  or a package that works in the browser but not in Node (or the reverse).
- Tightening `tsconfig.json` without drowning in errors or breaking the build.
- Choosing between bundling and shipping plain modules for a server or library.
- Diagnosing event-loop starvation, memory growth or slow startup in Node.
- For framework selection read `references/application-types/web/frameworks.md`; for browser UI
  and rendering read `references/application-types/web/frontend.md`.

## Runtime targets

| Runtime | Version model | Globals | Strength | Watch out |
| --- | --- | --- | --- | --- |
| Browser | Evergreen, feature-detected | DOM, `fetch`, `WebSocket`, storage | Universal reach, no install | Bundle size, CORS, storage limits, permission prompts |
| Node.js | LTS lines, currently 26 LTS (2026) | `process`, `Buffer`, `node:*` | Ecosystem, long-term support | CJS/ESM split, native addons, permission model |
| Deno | Rolling stable | Web APIs plus `Deno.*` | Secure defaults, TypeScript first-class | Smaller package ecosystem, permission grants |
| Bun | Rolling stable | Node-compatible plus `Bun.*` | Fast startup, built-in test/bundler | Compatibility gaps in native modules and edge APIs |
| Edge/serverless | Vendor runtime | Web APIs subset | Low latency, global distribution | No filesystem, cold starts, execution limits |

Write to the intersection when you can: `fetch`, `URL`, `TextEncoder`,
`AbortController`, `crypto.getRandomValues`, `structuredClone` and standard
streams exist in browsers and modern server runtimes. Node-only modules
(`node:fs`, `node:child_process`) must be isolated behind an adapter if the same
code is bundled for the browser.

Check what the target actually provides instead of trusting a version number:

```bash
node -p "process.version + ' ' + process.versions.v8"
node -p "typeof fetch + ' ' + typeof structuredClone"
```

## Modules and resolution

ECMAScript modules (ESM) use `import`/`export`; CommonJS (CJS) uses
`require`/`module.exports`. ESM is the standard; CJS remains widespread in Node
packages. The two have different loading semantics: ESM is asynchronous,
statically analysed and live-binding; CJS is synchronous and copies values.

```json
{
  "name": "acme",
  "version": "1.0.0",
  "type": "module",
  "exports": {
    ".": {
      "types": "./dist/index.d.ts",
      "import": "./dist/index.js",
      "require": "./dist/index.cjs"
    },
    "./package.json": "./package.json"
  },
  "main": "./dist/index.cjs",
  "module": "./dist/index.js",
  "types": "./dist/index.d.ts",
  "files": ["dist"]
}
```

The `exports` field is the modern contract: it restricts what consumers may
import and provides per-condition entry points. Older tools use `main`/`module`.
A package that exposes both ESM and CJS can be imported from either, but loading
both in one process creates the **dual package hazard**: two copies of module
state, two singleton instances, two class identities. Prefer ESM-only for new
packages, or ensure the CJS build is a thin wrapper around the ESM implementation
rather than a second compilation.

Common failures:

- `ERR_REQUIRE_ESM`: a CJS file requires an ESM-only package. Use dynamic
  `await import()` or upgrade the consumer.
- `Cannot use import statement outside a module`: ESM syntax in a file Node
  treats as CJS. Add `"type": "module"` or rename to `.mjs`.
- Extensionless imports work in bundlers and fail in native ESM; include `.js`
  in relative specifiers when targeting Node ESM.
- `__dirname` and `__filename` do not exist in ESM; derive them from
  `import.meta.url` with `fileURLToPath`.

## The event loop

JavaScript runs one call stack per agent. Asynchronous work is queued and run by
the event loop. In Node the loop has phases (timers, pending callbacks, poll,
check, close) and drains microtasks between phases. In browsers, tasks and
microtasks have similar priority rules, with rendering scheduled between tasks.

Practical consequences:

- A long synchronous loop blocks timers, I/O callbacks and rendering. Break work
  into chunks, use a worker, or move it to a native module.
- `Promise.then` callbacks are microtasks and run before the next timer, even if
  the timer was scheduled first.
- `queueMicrotask` and `process.nextTick` (Node) can starve I/O if used
  recursively.
- `await` yields to the microtask queue, not to the renderer. A chain of awaited
  promises can still delay a paint.

## TypeScript configuration

`tsc --init` writes a baseline; the flags below are the ones that change
correctness. `strict` is a bundle of checks, not a single check.

```json
{
  "compilerOptions": {
    "target": "ES2023",
    "lib": ["ES2023", "DOM"],
    "module": "NodeNext",
    "moduleResolution": "NodeNext",
    "strict": true,
    "noUncheckedIndexedAccess": true,
    "exactOptionalPropertyTypes": true,
    "noImplicitOverride": true,
    "noFallthroughCasesInSwitch": true,
    "verbatimModuleSyntax": true,
    "isolatedModules": true,
    "skipLibCheck": true,
    "declaration": true,
    "sourceMap": true,
    "outDir": "dist",
    "rootDir": "src"
  },
  "include": ["src"]
}
```

| Flag | What it prevents | Cost |
| --- | --- | --- |
| `strict` | Implicit `any`, unchecked nulls, unsound function variance, uninitialised properties | More annotations at boundaries |
| `noUncheckedIndexedAccess` | Treating `arr[i]` as always defined | Many `undefined` checks in loops |
| `exactOptionalPropertyTypes` | Assigning `undefined` to an optional property that should be absent | Some library types need adjustment |
| `verbatimModuleSyntax` | Type-only imports emitted as runtime imports | Requires `import type` discipline |
| `isolatedModules` | Constructs that cannot be transpiled file-by-file | `const enum` and some re-exports |
| `skipLibCheck` | Errors inside `.d.ts` files you do not own | Hides real declaration conflicts |

`moduleResolution` must match the runtime or bundler: `NodeNext` for Node ESM,
`Bundler` for Vite/webpack-style resolution, `Node10` only for legacy CJS. A
mismatch produces code that type-checks and fails at runtime. For a library,
emit declarations and test that consumers can resolve them under
`"moduleResolution": "NodeNext"`.

Use project references for large repositories (`composite: true`, `references`),
so `tsc -b` builds only changed projects. Without references, a monorepo rebuilds
everything and CI time grows with the repository.

## The type system in practice

TypeScript is structurally typed: compatibility is based on shape, not declared
inheritance. That is flexible and occasionally surprising.

```ts
type User = { id: string; email: string };

function send(to: { email: string }): void { /* ... */ }

const user: User = { id: "1", email: "a@example.com" };
send(user);                    // ok: structural compatibility
send({ email: "a@b.c", extra: 1 }); // error: excess property check on literal
```

Key rules:

- `any` disables checking and spreads. Prefer `unknown` at boundaries, then
  narrow with a type guard or a schema parser.
- `as` is an assertion, not a conversion. A cast that is wrong produces runtime
  errors with no compiler warning.
- Arrays are covariant in TypeScript (`Dog[]` assignable to `Animal[]`), which
  is unsound for writes. `readonly Animal[]` is the safe parameter type when you
  only read.
- Discriminated unions plus exhaustive `switch` give the compiler a chance to
  catch a missed case; add a `never` check in the default branch.
- `satisfies` checks a value against a type without widening it, which preserves
  literal types for configuration objects.
- `interface` and `type` are mostly interchangeable; declaration merging makes
  `interface` preferable for public extension points, `type` for unions and
  mapped types.

```ts
type Result<T> =
  | { ok: true; value: T }
  | { ok: false; error: Error };

function unwrap<T>(result: Result<T>): T {
  if (!result.ok) throw result.error;
  return result.value;
}

const config = {
  retries: 3,
  endpoint: "https://api.example.com",
} satisfies { retries: number; endpoint: string };
```

Types disappear at runtime. If a value crosses a network, file or `JSON.parse`
boundary, validate it with a schema (Zod, Valibot, ArkType, or hand-written
guards) before treating it as the declared type.

## Async patterns and failure handling

```ts
const results = await Promise.allSettled(urls.map((url) => fetchJson(url)));
for (const result of results) {
  if (result.status === "rejected") log.warn(result.reason);
}
```

- `Promise.all` rejects on the first failure but does not cancel the others;
  they keep running, and their rejections may become unhandled.
- `Promise.allSettled` is the right default for independent work where partial
  success is acceptable.
- `Promise.race` does not cancel the loser. Use `AbortController` to actually
  stop the work.
- Unhandled rejections terminate modern Node by default. Add a process-level
  handler that logs and exits deliberately, not one that swallows errors.
- Limit concurrency explicitly; `Promise.all` over 10,000 URLs opens 10,000
  sockets. A small worker pool or `p-limit`-style semaphore is the fix.

Always pass an `AbortSignal` with a timeout to outbound requests:

```ts
const signal = AbortSignal.timeout(5_000);
const response = await fetch(url, { signal });
if (!response.ok) throw new Error(`HTTP ${response.status}`);
```

## Node-specific work

```ts
import { readFile } from "node:fs/promises";
import { execFile } from "node:child_process";
import { promisify } from "node:util";

const run = promisify(execFile);
const pkg = JSON.parse(await readFile(new URL("../package.json", import.meta.url), "utf8"));
const { stdout } = await run("git", ["rev-parse", "HEAD"]);
```

- Use `node:` prefixed imports; they are unambiguous and cannot be shadowed by
  an npm package.
- Prefer `execFile`/`spawn` with an argument array over `exec` with a shell
  string. `exec` interpolates user input into a shell command.
- `worker_threads` for CPU work that would block the event loop; pass data via
  `postMessage`, not shared mutable objects, unless you deliberately use
  `SharedArrayBuffer`.
- Streams need backpressure handling: `pipeline()` from `node:stream/promises`
  propagates errors and destroys the streams; manual `.on("data")` does not.
- `process.env` values are strings or undefined; validate and parse them at
  startup, and never log secrets.

## Dependencies and package management

| Manager | Lockfile | Strength |
| --- | --- | --- |
| npm | `package-lock.json` | Default, broad compatibility, workspaces |
| pnpm | `pnpm-lock.yaml` | Content-addressed store, strict node_modules, fast |
| yarn (Berry) | `yarn.lock` | Plug'n'Play or node_modules linker, workspaces |

Use `npm ci` (or `pnpm install --frozen-lockfile`) in CI. `npm install` may
update the lockfile and resolve newer versions than the tested set.

Semver ranges in libraries (`^1.2.3`) allow minor and patch updates; a breaking
change must bump the major version. In applications, pin exact versions or use
a lockfile. `peerDependencies` express compatibility with a host package (React,
a CLI framework) and are not installed automatically in npm 7+; a missing peer
is a runtime failure waiting to happen.

Audit dependencies before adding them: maintenance activity, download volume,
licence, install scripts (`postinstall` runs arbitrary code), and transitive
size. `npm audit` reports known advisories but is not a substitute for reviewing
what the package does.

## Building and bundling

| Tool | Use | Notes |
| --- | --- | --- |
| `tsc` | Type-check and emit JS for Node/libraries | No bundling, preserves module structure |
| Vite | Browser apps and libraries | Dev server with HMR, Rollup production build |
| esbuild | Fast transpile/bundle, CLI tools | Very fast, fewer advanced optimisations |
| Rollup | Libraries, fine-grained output control | Good tree-shaking, plugin ecosystem |
| webpack | Existing apps, complex asset graphs | Powerful but configuration-heavy |

For a Node service, do not bundle by default. `node` resolves `node_modules`
efficiently, native modules and dynamic requires keep working, and stack traces
point at real files. Bundle when deploying to a platform that expects one file,
or when startup latency and cold-start size dominate.

For a browser app, bundle for the browser: resolve bare specifiers, split
vendor code, hash filenames for caching, and set a target that matches the
browsers you support. A source map uploaded to the error tracker is what makes a
minified stack trace usable; do not ship source maps publicly unless you intend
to.

Type-check separately from bundling. Vite and esbuild strip types without
checking them; if `tsc --noEmit` is not in CI, type errors reach production.

## Testing, linting and formatting

Vitest is the common choice for Vite projects, Jest for older codebases, and
`node:test` for zero-dependency Node packages. Playwright or Cypress for browser
end-to-end tests; Testing Library for component behaviour.

```bash
npx vitest run --coverage
npx tsc --noEmit
npx eslint .
npx prettier --check .
```

ESLint flat config (`eslint.config.js`) is the current format; legacy
`.eslintrc` still works but mixing them is a common source of "config not
applied". Use `typescript-eslint` for type-aware rules, and keep the rule set
small enough that every warning is actionable. Prettier owns formatting; ESLint
owns correctness. Running both on the same concern produces conflicts.

## Performance

JavaScript engines optimise predictable code. The biggest wins are architectural,
not micro-syntax:

- Avoid blocking the event loop with large JSON parsing, synchronous crypto,
  regex backtracking or giant template rendering.
- Keep object shapes stable. Adding properties conditionally or deleting them
  forces dictionary-mode objects and slower property access.
- Use arrays of one element type where possible; mixed arrays and holes degrade
  element-kind optimisations.
- Stream large files and responses instead of buffering them; memory is the
  usual cause of a Node process dying under load.
- Find leaks with heap snapshots: listeners added per request, unbounded Maps,
  closures retained by timers, and caches without eviction are the usual
  suspects.

```bash
node --cpu-prof --heap-prof -e "require('./dist/server.js')"
node --inspect dist/server.js        # then open chrome://inspect
node --trace-gc dist/server.js
```

Measure startup separately from request throughput. A CLI that imports the whole
AWS SDK to read one environment variable feels broken; lazy-load heavy modules
at the call site.

## Publishing packages and CLIs

```json
{
  "name": "@acme/tool",
  "version": "1.2.0",
  "type": "module",
  "bin": { "acme": "./dist/cli.js" },
  "files": ["dist", "README.md", "LICENSE"],
  "engines": { "node": ">=20" },
  "sideEffects": false,
  "exports": { ".": "./dist/index.js" }
}
```

- `files` limits what is published; without it, the whole repository (including
  tests and secrets) can end up in the tarball. Check with `npm pack --dry-run`.
- A CLI needs a shebang (`#!/usr/bin/env node`) and executable permissions in
  the published tarball. npm creates `.cmd` shims on Windows, so do not assume a
  Unix path.
- Publish with provenance (`npm publish --provenance`) from CI so consumers can
  verify which repository and workflow produced the artifact.
- Treat the version as a contract. Removing an export, changing a type in a
  breaking way, or raising the minimum Node version are major changes.

## Browser-specific notes

- `fetch` does not reject on 4xx/5xx; check `response.ok`.
- CORS is enforced by the browser, not the server; a `fetch` failure in the
  console may be a preflight or missing `Access-Control-Allow-Origin`, not a
  network outage.
- `localStorage` is synchronous and string-only; it blocks the main thread and
  is not a database. IndexedDB is asynchronous and appropriate for larger data.
- ES modules in the browser require correct MIME types (`text/javascript`) and
  paths; a 404 for a module often appears as a vague import error.
- Web Workers have no DOM access and communicate by messages; transferring large
  buffers instead of cloning them matters.

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | Node 26 LTS or Bun/Deno; case-sensitive paths; native addons rebuild per ABI. |
| Windows | Node 26 LTS; case-insensitive paths and `\` separators; native addons need build tools. |
| Cross-compilation | Bundled JS is portable; native addons need per-platform prebuilds; Node SEA packages per target. |
| Packaging | npm publish, bundled CLI, Electron/Tauri for desktop; lockfile committed. |
| Security | XSS/CSP, prototype pollution, `npm audit`, `--ignore-scripts`, dependency pinning. |
| Debugging | `node --inspect`, Chrome DevTools, source maps, `--trace-warnings`. |

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `ERR_REQUIRE_ESM` | CJS consumer of an ESM-only package | Dynamic `import()`, upgrade consumer, or provide a CJS build |
| Type-checks, crashes on `undefined` | Untrusted data treated as a declared type | Validate at the boundary; enable `noUncheckedIndexedAccess` |
| Works in dev, 404 in production | Absolute asset paths or missing base URL | Configure the bundler `base`, verify built output |
| `JavaScript heap out of memory` | Unbounded buffering, leak, or huge bundle parse | Stream, find retained objects, raise limit only temporarily |
| Event loop blocked, health check times out | Sync CPU work on the main thread | Worker thread, chunking, or a separate service |
| `Cannot find module` after build | `exports` map missing a subpath, or `dist` not published | Fix `exports`/`files`; test `npm pack` output |
| Windows CLI fails | Shebang/executable assumptions or path separators | Use `path`, test on Windows, rely on npm bin shims |
| Different dependency tree in CI | `npm install` instead of `npm ci` | Use the lockfile in CI |

## Verification

```bash
npm ci
npx tsc --noEmit
npx vitest run
npm pack --dry-run
node dist/cli.js --help
```

For a published package, install the packed tarball into a fresh directory and
import it from both an ESM and a CJS consumer if both are supported:

```bash
npm pack
mkdir /tmp/consumer && cd /tmp/consumer && npm init -y
npm install /path/to/acme-tool-1.2.0.tgz
node -e "import('@acme/tool').then(m => console.log(Object.keys(m)))"
```

A green type-check is not evidence that the runtime entry point resolves. Test
the artifact, not the source tree.

## Sources

- ECMAScript language specification: <https://tc39.es/ecma262/>
- MDN JavaScript reference: <https://developer.mozilla.org/en-US/docs/Web/JavaScript>
- TypeScript handbook: <https://www.typescriptlang.org/docs/handbook/intro.html>
- Node.js API documentation: <https://nodejs.org/docs/latest/api/>
- npm documentation: <https://docs.npmjs.com/>
- Vitest: <https://vitest.dev/guide/>

Version note: Node.js 26 is the active LTS line as of 2026-12-04 (26.14.0,
"Lithium"), with Node 24 in maintenance. TypeScript, bundlers and frameworks
release frequently; check `node -v`, `npx tsc -v` and the lockfile rather than
assuming the versions in an example.

## Related

- `references/application-types/web/frontend.md` — browser architecture, rendering, accessibility
  and asset strategy for the code this page discusses.
- `references/application-types/web/backend.md` — server frameworks, auth and deployment for
  Node-based services.
- `references/engineering/tooling/build-systems.md` — monorepo and task-runner choices
  around npm/pnpm workspaces and Turborepo/Nx.
- `references/engineering/testing/testing.md` — test pyramid, browser end-to-end testing and
  flaky-test policy.
