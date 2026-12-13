---
title: "TypeScript: structural types, strictness and the runtime boundary"
topic: "languages/typescript/typescript"
scope: "TypeScript structural typing, narrowing, generics, strict configuration, emit and runtime boundaries, declaration files and testing"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.typescriptlang.org/docs/handbook/intro.html
  - https://www.typescriptlang.org/tsconfig/
  - https://www.typescriptlang.org/docs/handbook/declaration-files/introduction.html
  - https://developer.mozilla.org/en-US/docs/Web/JavaScript
related:
  - references/languages/families/javascript-typescript.md
  - references/application-types/web/frontend.md
  - references/application-types/web/component-languages.md
---

# TypeScript

TypeScript adds a static type layer to JavaScript and erases it during emit. That single design decision explains both
its power and its limits: it can catch shape and nullability mistakes across a large codebase, but it cannot validate a
JSON payload at runtime, make a third-party API honest, or protect a value that entered through an `any` cast. This page
covers structural typing, narrowing, generics, strict configuration, the emit boundary and declaration files. Runtime
installation and bundler choices live in `references/languages/families/javascript-typescript.md`.

## When to use this page

- Designing a typed API used by several packages or teams.
- Deciding whether a type is a compile-time claim, a runtime guard, or both.
- Fixing unsafe `any`, double casts or declarations that lie about a dependency.
- Tightening `tsconfig` without drowning an existing project in errors.
- Publishing a package that JavaScript and TypeScript consumers can use.
- For JSX/Vue/Svelte component type boundaries, read
  `references/application-types/web/component-languages.md`.

## The model

TypeScript is **structurally typed**. A value is assignable to a type when its members are compatible; its declared
class or interface name does not matter. This makes it easy to accept plain objects and to mock dependencies, but it
also means two unrelated types with the same shape are interchangeable, and a type with extra properties is still
assignable in many positions.

The compiler has two distinct jobs:

1. **Check** the program against the type annotations and inferred types.
2. **Emit** JavaScript by erasing types, with optional downlevel transforms.

Types do not exist at runtime. `interface`, `type`, `as`, `satisfies`, `declare` and generic parameters disappear. A
runtime check must inspect actual values. This is why a typed HTTP client still needs response validation, and why
`JSON.parse` returns `any` rather than a typed object.

Narrowing is control-flow analysis. The compiler tracks checks such as `typeof`, `instanceof`, `in`, discriminant
properties, truthiness and equality, and gives the value a narrower type inside the guarded branch. Narrowing works best
when types are discriminated unions rather than deep optional trees.

Generics are compile-time parameters with constraints. They preserve relationships between inputs and outputs, but they
do not create runtime polymorphism. A generic function is one JavaScript function; type arguments are erased. Variance
is inferred from usage, not declared, and method parameters are checked bivariantly in some compatibility positions
unless `strictFunctionTypes` changes the rule for function types.

## Working knowledge

### Project layout

Use `package.json`, `tsconfig.json`, `src/`, `test/` and a `dist/` output. The exact `module`, `target` and
`moduleResolution` values must match the runtime and bundler; the configuration below is illustrative, not a universal
default. Use `tsc --showConfig` to see the effective config after inheritance and CLI flags.

```json
{
  "compilerOptions": {
    "strict": true,
    "noUncheckedIndexedAccess": true,
    "module": "NodeNext",
    "moduleResolution": "NodeNext",
    "declaration": true,
    "outDir": "dist",
    "rootDir": "src"
  }
}
```

### Structural typing and excess properties

```ts
type Point = { x: number; y: number };
function plot(point: Point): void { console.log(point.x, point.y); }
const labelled = { x: 1, y: 2, label: "origin" };
plot(labelled); // allowed: extra properties are structurally compatible
plot({ x: 1, y: 2, label: "origin" }); // excess property check rejects label
```

Excess property checks apply to object literals, not variables. They are a helpful lint, not a guarantee that an object
has only the declared fields. If extra fields matter, validate at the boundary and construct a new object with only the
allowed fields.

### Discriminated unions and exhaustive checks

```ts
type Result<T> =
  | { ok: true; value: T }
  | { ok: false; error: string };

function unwrap<T>(result: Result<T>): T {
  if (result.ok) return result.value;
  throw new Error(result.error);
}

type Shape =
  | { kind: "circle"; radius: number }
  | { kind: "square"; side: number };

function area(shape: Shape): number {
  switch (shape.kind) {
    case "circle": return Math.PI * shape.radius ** 2;
    case "square": return shape.side ** 2;
    default: {
      const never: never = shape;
      return never;
    }
  }
}
```

The `never` assignment is an exhaustiveness check. When a new variant is added, the compiler reports the unhandled case.
Prefer this to a stringly-typed status field with optional payloads.

### Generics and constraints

```ts
function pluck<T, K extends keyof T>(items: T[], key: K): T[K][] {
  return items.map((item) => item[key]);
}

const names = pluck([{ id: 1, name: "Ada" }], "name"); // string[]
```

Constraints express what the function needs, not what the caller happens to have. Avoid `any` in a constraint; it
disables the relationship you are trying to preserve. Avoid a generic parameter that appears only once in the signature;
it usually adds noise rather than safety.

### Strictness without a flag day

Turning on `strict` in a mature codebase can produce thousands of errors. A practical sequence:

1. Enable `noImplicitAny` and fix or annotate each escape hatch.
2. Enable `strictNullChecks`; make absence explicit at boundaries.
3. Enable `strictFunctionTypes` and `strictBindCallApply`; fix callback shapes.
4. Add `noUncheckedIndexedAccess` and `exactOptionalPropertyTypes`; handle lookups and distinguish missing from `undefined`.
5. Keep `skipLibCheck` only as a temporary dependency workaround, never to hide your own declaration errors.

Do not "fix" errors with a cascade of `as unknown as T`. Each double cast is a claim that you know more than the
compiler. Replace it with a runtime guard, a correct generic, or a boundary adapter.

### The runtime boundary

```ts
type Order = { id: string; totalCents: number };

function isOrder(value: unknown): value is Order {
  if (typeof value !== "object" || value === null) return false;
  const candidate = value as Record<string, unknown>;
  const total = candidate.totalCents;
  return typeof candidate.id === "string" &&
    typeof total === "number" &&
    Number.isSafeInteger(total) && total >= 0;
}

const parsed: unknown = JSON.parse(text);
if (!isOrder(parsed)) throw new Error("invalid order");
```

A type predicate is still a runtime function; it must be correct. For complex payloads, use a schema library and infer
the static type from the schema so the validator and the type cannot drift. `satisfies` checks that a value conforms
without widening its inferred type; it is useful for configuration objects and lookup tables.

### Declaration files and publishing

```ts
// src/index.ts
export type { Order } from "./domain/order.js";
export { createOrder } from "./domain/order.js";
```

Generate declarations with `declaration: true` and publish the `.d.ts` files next to the JavaScript they describe. The
`types` field or the `exports` map must point at them. Test the package from a separate consumer with `moduleResolution`
set to the mode your users will use.

For an untyped JavaScript dependency, write a local declaration that covers only the API you call. Do not declare the
whole library from memory. If the runtime shape is uncertain, validate it at the boundary rather than asserting a type.

## Testing and debugging

- Type-check the tests as well as the source; a test that uses `any` to call the
  production API does not verify its contract.
- Use `tsd`, `expect-type` or the compiler's own assertions for public type
  tests when a library's types are part of its API.
- Test runtime validation separately from static types; a passing `tsc` says
  nothing about a malformed JSON response.
- Use source maps for debugging, but do not ship secrets in them. A source map
  can expose original source to anyone who can download it.
- `tsc --noEmit` is the fast contract check; the bundler is a separate build.
- When a type error appears only in CI, compare the TypeScript version, the
  effective config and the dependency declaration files.

```bash
npx tsc --noEmit
npx tsc --showConfig
npm test
```

## Security

TypeScript types are not a security boundary. Validate authorization on the server, not by checking a client-side type.
Do not trust a `role: "admin"` field because it is typed; verify the session and the permission. Avoid `eval`, `new
Function` and dynamic `import()` of user-controlled paths. Sanitize HTML at the rendering boundary, not by casting a
string to a branded type.

## Performance

Type checking is a build-time cost; it does not affect runtime speed. Very large unions, deeply recursive conditional
types and declaration merging can make the compiler slow. Measure with `tsc --extendedDiagnostics` before restructuring
types. At runtime, the emitted JavaScript is what matters: avoid unnecessary transpilation helpers, keep bundle
boundaries deliberate, and do not assume a type annotation optimises anything.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Runtime `undefined` despite a non-null type | API response or JSON was asserted, not validated | Add a runtime guard or schema at the boundary |
| `any` spreads through the codebase | Untyped dependency or explicit cast | Add a narrow declaration and validate the value |
| `never` exhaustiveness check fails | A union variant is unhandled | Add the case or fix the discriminant |

## Verification

This page is documentation-only. No TypeScript program was compiled or executed for this batch. To verify a real
project, run `tsc --noEmit` with the project's resolved compiler and config, then build and run the emitted JavaScript
in its actual runtime. Test a malformed payload against the runtime validator, publish the package to a local registry
and consume it from a separate project, and inspect the emitted declarations. A successful type check is not evidence
that the runtime data has the declared shape.

## Sources

- TypeScript handbook: <https://www.typescriptlang.org/docs/handbook/intro.html>
- TSConfig reference: <https://www.typescriptlang.org/tsconfig/>
- Declaration files: <https://www.typescriptlang.org/docs/handbook/declaration-files/introduction.html>
- MDN JavaScript reference: <https://developer.mozilla.org/en-US/docs/Web/JavaScript>

## Related

- `references/languages/families/javascript-typescript.md` — runtime targets,
  TypeScript installation, bundling and package publishing.
- `references/application-types/web/frontend.md` — browser architecture,
  rendering, accessibility and asset delivery.
- `references/application-types/web/component-languages.md` — JSX/TSX, Vue
  SFCs, Svelte and other component-language boundaries.
