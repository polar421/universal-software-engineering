---
title: "Zod: runtime schemas, type inference and trust boundaries"
topic: "libraries/javascript/zod"
scope: "How Zod validates untrusted TypeScript data, infers static types, composes schemas, reports errors and stays separate from domain and transport models"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://zod.dev/
  - https://zod.dev/basics
  - https://zod.dev/api
  - https://zod.dev/error-formatting
  - https://zod.dev/v4/changelog
related:
  - references/languages/typescript/typescript.md
  - references/application-types/web/backend.md
  - references/libraries/python/pydantic.md
  - references/engineering/security/quality-security.md
---

# Zod

Zod is a TypeScript-first schema library. A schema is both a runtime validator
and the source of a static TypeScript type. That makes it useful at a trust
boundary: an HTTP body, a query string, a message payload, a form, a stored JSON
document or a configuration file. It is not an authorisation system, a domain
model or a database mapper. The useful design is a small schema at the boundary,
an explicit conversion into domain types, and a separate output schema that
controls what leaves the process.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Platform notes](#platform-notes)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Parsing an HTTP request, event, job payload or configuration file whose shape
  is not trusted.
- Deriving a TypeScript type from a runtime schema instead of maintaining two
  definitions.
- Choosing between `z.object`, `z.strictObject` and `z.looseObject`.
- Adding refinements, transforms or discriminated unions without losing clear
  error paths.
- Reviewing a service for over-posting, secret leakage or expensive validation
  on a hot path.
- Deciding whether Zod, a generated JSON Schema, or a hand-written parser is the
  right boundary tool.

Read `references/languages/typescript/typescript.md` for TypeScript type
behaviour and `references/application-types/web/backend.md` for request
handling. This page owns the schema boundary.

## The model

Zod evaluates a schema against an unknown input. Parsing performs three jobs in
order:

1. Check the input shape and declared constraints.
2. Apply transforms or coercion where the schema says to do so.
3. Return a typed, deeply cloned result, or a `ZodError` with issues.

```text
unknown input
     |
     v
schema.parse(input) -----> success: typed deep clone
     |
     +------------------> failure: ZodError.issues
     |
     +-- schema.safeParse(input) -> discriminated result, no exception
     |
     +-- parseAsync / safeParseAsync -> async refinements or transforms
```

A schema is a value, not a decorator on a class. You can compose it with
`extend`, `pick`, `omit`, `partial`, `merge`-style object composition,
`union`, `discriminatedUnion`, `array`, `record` and `tuple`. `z.infer<typeof
Schema>` gives the output type; `z.input<typeof Schema>` gives the input type
when transforms change it.

### Object strictness

Zod 4 makes object policy explicit:

| Constructor | Unknown keys | Use for |
| --- | --- | --- |
| `z.object({...})` | Stripped from the result | Internal data where extra fields are harmless |
| `z.strictObject({...})` | Rejected with an issue | Request bodies and other untrusted write models |
| `z.looseObject({...})` | Passed through | Forward-compatible metadata or extension envelopes |

Stripping is not the same as rejecting. A client that sends `role: "admin"` to
a plain `z.object` may have the field silently removed, which is safe only if
the service also never reads it from the raw input. A strict object makes the
contract visible and turns an unexpected field into a validation failure.

### Refinements and transforms

A refinement answers a yes/no question. `refine` should return a falsy value for
failure; it should not throw. An exception is not converted into a normal
validation issue. Use `superRefine` when one check needs to add several issues,
and set `path` so the caller knows which field failed.

A transform changes the output type. It is not validation by itself, and it
should not silently accept invalid input. If the transformation can fail, add a
validation step before it or add an issue through the transform context. Async
refinements and transforms require `parseAsync` or `safeParseAsync`; using the
synchronous method is a programming error.

### Errors are data

`parse` throws `ZodError`. `safeParse` returns either
`{ success: true, data }` or `{ success: false, error }`. The error contains
`issues`, each with a stable `code`, a `path` and a human message. Build a public
error envelope from the code and path, not from the message text. Messages are
for humans and may change between versions or locales.

## Working knowledge

Keep schemas near the transport boundary and keep domain code independent of
the validation library:

```text
src/
  http/
    orders.route.ts
    orders.schema.ts        request and response schemas
  domain/
    orders.ts               invariants and state transitions
  db/
    orders.repository.ts     persistence mapping
  config/
    env.schema.ts            startup configuration
tests/
  orders.schema.test.ts
```

### A strict write model

```ts
import { z } from "zod";

const OrderLine = z.strictObject({
  sku: z.string().min(1).max(64),
  quantity: z.number().int().min(1).max(100),
});

export const CreateOrder = z.strictObject({
  customerId: z.string().min(1).max(64),
  lines: z.array(OrderLine).min(1).max(200),
  coupon: z.string().max(40).optional(),
});

export type CreateOrder = z.infer<typeof CreateOrder>;
```

This example was not executed in this batch. The schema rejects unknown fields
and bounds every collection. It does not prove that the customer exists, that
the caller owns the customer, that the prices are current, or that the order may
be placed. Those checks belong in a service with authoritative data.

### Parse at the edge, then convert

```ts
import { CreateOrder } from "./orders.schema.js";

export async function createOrderHandler(raw: unknown) {
  const parsed = CreateOrder.safeParse(raw);
  if (!parsed.success) {
    return {
      status: 400,
      body: {
        error: "invalid_request",
        issues: parsed.error.issues.map((issue) => ({
          path: issue.path.join("."),
          code: issue.code,
        })),
      },
    };
  }

  const command = {
    customerId: parsed.data.customerId,
    lines: parsed.data.lines.map((line) => ({
      sku: line.sku,
      quantity: line.quantity,
    })),
    coupon: parsed.data.coupon ?? null,
  };

  return orderService.create(command);
}
```

The conversion is deliberate. It prevents a future field in the request schema
from becoming a domain or persistence field by accident. It also gives one place
to normalise optional values. Do not pass `parsed.data` directly into an ORM
model if the request contains fields the caller must not set.

### Separate input and output schemas

```ts
const OrderRead = z.object({
  id: z.string(),
  status: z.enum(["new", "paid", "shipped", "cancelled"]),
  totalCents: z.number().int().nonnegative(),
  createdAt: z.iso.datetime(),
});

type OrderRead = z.infer<typeof OrderRead>;
```

Output schemas are a second contract. They stop a domain object from leaking a
password hash, internal note, tenant id or database-only field. `z.iso.datetime()`
is a Zod format; confirm the installed major version because format helpers moved
between Zod 3 and Zod 4. Use the current documentation rather than copying an old
snippet.

### Configuration at startup

```ts
const Env = z.object({
  PORT: z.coerce.number().int().min(1).max(65535),
  DATABASE_URL: z.url(),
  LOG_LEVEL: z.enum(["debug", "info", "warn", "error"]).default("info"),
});

const env = Env.parse(process.env);
```

Environment variables are strings. Coercion is appropriate here because the
source type is always text, but a malformed value must fail at startup, not on
the first request. Do not print the parsed object: `DATABASE_URL` may contain a
password.

### Composition

Use `extend` for additive evolution, `pick`/`omit` to derive a narrower public
shape, and `partial` only where every missing field is genuinely optional.
Discriminated unions are better than a union of overlapping objects:

```ts
const Event = z.discriminatedUnion("type", [
  z.object({ type: z.literal("created"), id: z.string() }),
  z.object({ type: z.literal("cancelled"), id: z.string(), reason: z.string() }),
]);
```

Validate the discriminator before branching. A union of permissive objects can
match the wrong branch and strip fields that the handler needed.

### JSON Schema and OpenAPI

Zod can describe many schemas as JSON Schema in current releases, but the mapping
is not automatically identical for every custom refinement or transform. If the
API contract is published as OpenAPI, generate or compare the schema in CI and
keep custom validation out of the published shape unless the generator supports
it. A runtime check that clients cannot see is a hidden contract.

## Platform notes

Zod is pure TypeScript/JavaScript and runs wherever the runtime does: browsers,
Node.js, Bun, Deno, workers and edge runtimes. The constraints are environmental:

- Avoid Node-only APIs in shared schemas used by browser bundles.
- Keep schema modules free of database clients and secrets so they can be
  imported at the edge.
- Bundle size matters in browsers; import only the schemas a client needs, not a
  server-wide barrel file.
- Error messages are not a security boundary. Return stable codes and paths to
  clients, and log details without personal data.

## Testing and debugging

Test schemas as contracts:

- Valid minimal input, valid maximal input and every optional branch.
- Missing required fields, wrong primitive types and `null` where it is not
  allowed.
- Unknown fields against `strictObject`; confirm they are rejected.
- Boundary values for every `min`, `max`, `length` and integer constraint.
- Nested error paths and multiple issues from `superRefine`.
- Transform output types and async parse paths.
- Serialisation of the public output schema, including date and enum formats.

Use table-driven tests and, for parsers with a large input space, property-based
tests with a generator that respects the declared schema. Compare the generated
JSON Schema or OpenAPI document with the runtime schema in CI.

Debugging checklist:

- Inspect `Schema.shape` and `z.toJSONSchema` (where supported) to see the actual
  contract.
- Use `safeParse` so the failure object can be printed without an exception.
- Check whether a transform runs before or after a refinement; order changes the
  value being validated.
- Confirm the installed Zod major version. Zod 4 changed object defaults,
  format helpers and some APIs; a v3 tutorial may compile but behave differently.
- Look for `z.any` or `z.unknown` on a write path. They often mark a boundary
  that was never designed.

## Security

- Reject unknown fields on untrusted write models. Silent stripping can hide a
  client bug, but silent acceptance is worse.
- Allowlist enum values and bounded strings. Do not validate a role or permission
  with `z.string()` and then trust it.
- Bound array, record and string sizes. Validation is work; an unbounded payload
  can consume memory or CPU before the handler sees it.
- Avoid user-controlled regular expressions. A pathological pattern can cause
  catastrophic backtracking; use a fixed pattern or a linear-time parser.
- Do not use Zod to authorise. A valid `{ customerId }` says nothing about
  whether the caller may use that customer. Enforce tenant and ownership checks
  in the query and policy layer.
- Do not merge parsed output into a prototype or use it as an object spread
  directly into a privileged object. Copy the fields you intend to use.
- Keep secrets out of schemas that are bundled for the browser or included in
  generated documentation.
- Treat validation errors as potentially sensitive. They can reveal field names
  and internal structure; return a stable public subset.
- Validate redirect URLs, file paths and outbound request targets with an
  allowlist. A syntactically valid URL can still point at an internal service.

## Performance

- Define schemas at module scope. Rebuilding a schema on every request repeats
  parser construction and allocation.
- Validate once at the boundary. Re-validating the same object in every layer
  adds cost without increasing trust.
- Prefer projection: validate only the fields the operation needs, then fetch
  the rest from authoritative storage.
- Avoid expensive `superRefine` callbacks that run external I/O. Validation
  should be deterministic and fast; do I/O after the schema passes.
- Measure with realistic payloads. A schema that is cheap for a 5-field object
  can be expensive for a 10,000-row import; batch or stream large imports.
- Do not use `.catch()` to hide invalid data unless a documented default is
  genuinely safe. Silent recovery turns a contract error into corrupted state.
- Keep browser bundles small by splitting schemas by route or feature.

## Failure modes

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| Unknown field silently disappears | Plain `z.object` strips extras | Use `z.strictObject` for untrusted write models |
| Type says optional but runtime rejects `undefined` | `.optional()` missing or a transform changed the input type | Check `z.input` and the exact schema chain |
| `parse` throws an unhandled `ZodError` | Handler used the throwing API without a catch | Use `safeParse` at request boundaries |
| Async refinement never runs | Synchronous `parse` used | Use `parseAsync` or `safeParseAsync` |
| Error path is empty or wrong | Refinement did not set `path` | Add `path` to the issue or schema |
| Schema works in tests, fails in production | Different Zod major or different runtime | Pin the version and test the built artifact |
| Validation dominates latency | Large payload, per-request schema construction or expensive refinements | Bound input, hoist schemas, profile |
| A secret appears in an API response | Output schema omitted the field incorrectly or the raw entity was returned | Use a separate read schema and select only public columns |
| Generated OpenAPI does not match runtime | Custom refinement or transform is not representable | Treat it as a documented runtime-only rule or move it to a service check |

## Verification

This page is documentation-only. No Zod schema was installed, imported or
executed in this batch. On the target project, resolve the installed Zod version
from the lockfile and run the project's checks:

```bash
npm test
npm run typecheck
npm run build
```

Then exercise the real boundary: valid, invalid, unknown-field, oversized and
nested payloads; an async transform; a malformed environment value; and a
public response containing no secret fields. Confirm the generated OpenAPI or
JSON Schema matches the runtime schema for the fields clients depend on. A
typecheck alone does not prove that runtime validation is active.

## Sources

- Zod documentation: <https://zod.dev/>
- Zod, *Basic usage*: <https://zod.dev/basics>
- Zod, *Defining schemas*: <https://zod.dev/api>
- Zod, *Formatting errors*: <https://zod.dev/error-formatting>
- Zod 4 migration guide: <https://zod.dev/v4/changelog>

## Related

- `references/languages/typescript/typescript.md` for structural typing,
  narrowing, strict configuration and emit boundaries.
- `references/application-types/web/backend.md` for request handling,
  authentication, authorisation and response design.
- `references/libraries/python/pydantic.md` for the equivalent validation
  boundary in Python and the trade-offs between runtime models.
- `references/engineering/security/quality-security.md` for input handling,
  secret management and threat modelling.
