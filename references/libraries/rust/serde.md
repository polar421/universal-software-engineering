---
title: "Serde: data model, formats and schema evolution"
topic: "libraries/rust/serde"
scope: "How Serde's data model and derive macros map Rust types to wire formats, and how to handle attributes, zero-copy borrowing, errors and schema change without silent corruption"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://serde.rs/
  - https://serde.rs/derive.html
  - https://serde.rs/attributes.html
  - https://serde.rs/data-model.html
  - https://serde.rs/error-handling.html
related:
  - references/languages/rust/rust.md
  - references/languages/families/interoperability.md
  - references/application-types/backend-services/apis-and-networking.md
---

# Serde

Serde is a serialization framework, not a format. It defines a data model and traits that formats implement, then derives implementations for Rust types. The same struct can travel as JSON, YAML, TOML, CBOR or a compact binary format, but those formats do not have the same capabilities. Treating them as interchangeable is how a schema change becomes a production incident.

## When to use this page

- Designing request, response, configuration or message types.
- Choosing attributes for naming, defaults, tagging or unknown fields.
- Deciding whether to borrow from input or allocate owned data.
- Evolving a wire schema without breaking old readers.
- Diagnosing parse errors, missing fields or silent data loss.
- Read `references/languages/rust/rust.md` for ownership and error basics; read `references/languages/families/interoperability.md` when the other side is not Rust.

## The model

Serde translates between Rust values and an abstract data model:

```text
Rust type
  <- Serialize / Deserialize ->
Serde data model
  <- Serializer / Deserializer ->
format (JSON, YAML, CBOR, ...)
```

The data model has booleans, signed and unsigned integers, floats, characters, strings, byte arrays, options, units, sequences, maps, structs and enums. A format may not support every shape. JSON has no native byte type or non-string map key; a binary format may not preserve human-readable field names. A serializer can reject a shape the Rust type allows.

| Trait or type | Role | Boundary |
| --- | --- | --- |
| `Serialize` | Turns a value into the data model | Must not perform unbounded work |
| `Deserialize` | Builds a value from the data model | Must validate and bound input |
| `Serializer` | Format-specific encoder | Owns escaping and representation |
| `Deserializer` | Format-specific decoder | Owns tokenization and limits |
| `serde_json::Value` | Dynamic JSON tree | Convenient but allocates and loses type information |
| `#[serde(...)]` | Changes the mapping | Changes the wire contract |

Derive macros generate implementations, but they are not a schema. The wire contract is the combination of field names, tags, defaults, nullability and format behaviour. Write it down or test it with fixtures.

## Working knowledge

### Project layout

```text
service/
  Cargo.toml
  src/
    lib.rs
    wire/
      mod.rs
      v1.rs
    domain/
  tests/
    fixtures/
      user.v1.json
```

Keep wire types in a versioned module and convert them into domain types at the boundary. Store representative payloads as fixtures so an old reader can be tested against a new producer. Do not let a database entity or an internal enum become the public wire shape by accident.

### Basic types and attributes

```rust
use serde::{Deserialize, Serialize};

#[derive(Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct CreateUser {
    user_name: String,
    #[serde(default)]
    display_name: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    phone: Option<String>,
}
```

This is illustrative and was not compiled for this batch. `rename_all` changes the external names; it does not change the Rust field names. `default` makes a missing field use `Default::default()`, which is useful for additive evolution but can hide a producer bug. `skip_serializing_if` changes output shape; readers must already tolerate absence.

Common attributes have different meanings:

| Attribute | Effect | Risk |
| --- | --- | --- |
| `rename` | Changes one external name | Breaks readers if changed without migration |
| `rename_all` | Changes all names by convention | Inconsistent with hand-written clients |
| `default` | Supplies a missing value | Hides an omitted required field |
| `skip` | Omits a field in both directions | Data loss if used accidentally |
| `skip_serializing_if` | Omits a field conditionally | Readers must treat it as optional |
| `flatten` | Merges fields into the parent map | Changes unknown-field and duplicate-key behaviour |
| `deny_unknown_fields` | Rejects fields not declared | Breaks forward-compatible additive changes |
| `tag` / `content` | Selects enum representation | Wire shape differs by representation |

`deny_unknown_fields` is a compatibility decision, not a security default. It catches typos but prevents a newer producer from adding a field. Use it for strict internal contracts where both sides deploy together, not for a public API that must evolve.

### Enums and wire shape

```rust
#[derive(Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
enum Event {
    Created { id: u64 },
    Deleted { id: u64 },
}
```

Externally tagged, internally tagged, adjacently tagged and untagged enums produce different JSON. Pick one representation, document it and test it. Untagged enums try variants in order and can produce confusing errors when two shapes overlap. Internally tagged enums cannot represent every variant shape, especially tuple variants. Check the Serde documentation for the representation the project uses.

### Borrowing and zero-copy

```rust
use std::borrow::Cow;

#[derive(Deserialize)]
struct Message<'a> {
    #[serde(borrow)]
    name: Cow<'a, str>,
    body: String,
}
```

Borrowing avoids allocating when the input lives long enough and the format can lend its bytes. JSON strings may require unescaping, so borrowing is not always possible. `Cow` lets a field borrow when it can and own when it must. Do not add lifetimes to every type to chase a micro-optimization; measure allocations first.

A borrowed value cannot outlive the input buffer. If the parsed value is stored in a long-lived structure, use owned strings or copy at the boundary. Do not use `unsafe` to extend a borrow.

### Errors and validation

Serde errors describe a syntax or type mismatch, not your domain rules. Deserialize into a transport type, then validate ranges, lengths, referential relationships and authorization. Return a stable public error that does not expose a file path, SQL fragment or internal field name.

`serde::de::Error::custom` can add context, but do not put secrets in the message. For a line/column error, preserve the format's location information in logs. For a field-level error, identify the field path without dumping the entire payload.

### Schema evolution

Safe additive evolution usually means:

1. Add an optional field or a field with a documented default.
2. Deploy readers that tolerate absence before producers emit it.
3. Keep old field names readable during a transition.
4. Remove a field only after all producers and stored records are migrated.
5. Version the message when the meaning changes, not only the shape.

A version field is useful when old and new semantics coexist. It is not a substitute for compatibility tests. Do not reinterpret an existing field with a new meaning; add a new field. Do not change an enum tag without a migration.

## Testing and debugging

- Round-trip every wire type through each format the service actually uses.
- Keep golden fixtures for old and new payloads; assert both parse and serialize as expected.
- Test missing, null, duplicate, unknown and wrongly typed fields. Behaviour differs by format.
- Property-test arbitrary values for invariants such as “decode(encode(x)) == x” where equality is meaningful.
- Fuzz the deserializer with bounded input to find panics or excessive allocation.
- Test large payloads and deeply nested structures against the format's limits.
- When a field is silently missing, check `skip`, `default`, rename and the serializer's `Option` handling before changing the struct.

## Security

| Risk | Control |
| --- | --- |
| Memory exhaustion from huge input | Enforce byte, depth and collection limits before parsing |
| Duplicate keys with ambiguous meaning | Reject or define precedence at the format layer |
| Unknown fields accepted silently | Decide per contract; log or reject where appropriate |
| Secrets in error messages | Return stable errors; redact payloads |
| Custom `Deserialize` doing I/O | Keep deserialization pure and bounded |
| Number precision loss | Use strings or exact types for identifiers and money |
| Untrusted YAML tags or aliases | Use a safe parser configuration; avoid arbitrary object construction |
| Schema change breaks consumers | Compatibility fixtures and staged rollout |

Serde itself does not execute arbitrary code during deserialization, but a custom implementation can. Review hand-written `Deserialize` code with the same care as any parser. Format-specific features such as YAML tags, anchors or binary extensions need separate threat analysis.

## Performance

Measure parse time, allocation count, peak memory and output size for the real payload. `serde_json::to_writer` avoids an intermediate `String`; `from_slice` avoids a UTF-8 validation pass that `from_str` performs. Borrowing can reduce allocations, but only when the format supports it. `Value` is convenient for dynamic data and expensive for large, hot paths.

Do not choose a binary format only because it sounds faster. Measure the whole path: serialization, network, storage and debuggability. A compact format can make production incidents harder to inspect.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `missing field` after deploy | New required field added | Add default or deploy readers first |
| Unknown field rejected | `deny_unknown_fields` on an evolving contract | Remove it or version the contract |
| Field silently absent | `skip_serializing_if` or `skip` | Check attributes; assert the wire fixture |
| Enum parse fails | Wrong tagging representation | Document and test the exact shape |
| Borrowed value does not compile | Input lifetime shorter than struct | Own the field or shorten the borrow |
| Large payload OOM | No size or depth limit | Bound input before deserialization |
| ID changes value | JSON number precision | Encode IDs as strings |

## Verification

This page is documentation-only. No Rust type, serializer or test was executed for this batch. When implementing it, run `cargo test` and add compatibility fixtures for every supported format. Parse an old payload with the new reader and a new payload with the old reader where forward compatibility is claimed. Record the format, library version and observed error for malformed input. A successful round trip in one format does not prove another format behaves the same.

## Sources

- Serde documentation: <https://serde.rs/>
- Derive macros: <https://serde.rs/derive.html>
- Attributes: <https://serde.rs/attributes.html>
- Data model: <https://serde.rs/data-model.html>
- Error handling: <https://serde.rs/error-handling.html>

All source URLs returned HTTP 200 when checked on 2026-12-13. Format crates have their own limits and behaviours; resolve their versions from `Cargo.lock`.

## Related

- `references/languages/rust/rust.md` — ownership, traits, errors and Cargo workflow.
- `references/languages/families/interoperability.md` — schema and type boundaries with non-Rust systems.
- `references/application-types/backend-services/apis-and-networking.md` — API contracts, versioning and error semantics.
