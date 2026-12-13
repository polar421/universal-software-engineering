---
title: "Pydantic: validation, settings and serialization boundaries"
topic: "libraries/python/pydantic"
scope: "How Pydantic models validate untrusted data, define settings, serialise outputs and stay separate from domain and persistence models"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://docs.pydantic.dev/latest/
  - https://docs.pydantic.dev/latest/concepts/models/
  - https://docs.pydantic.dev/latest/concepts/serialization/
  - https://docs.pydantic.dev/latest/concepts/performance/
related:
  - references/application-types/web/backend.md
  - references/languages/python/python.md
  - references/engineering/security/quality-security.md
---

# Pydantic

Pydantic turns Python type annotations into runtime validation and
serialisation. That makes it useful at a trust boundary: an HTTP request, a
message payload, a configuration file, or a row loaded from a database. It is
not a domain model, an ORM, or a substitute for authorisation. The practical
skill is keeping the validated transport shape separate from the domain object
and the persisted row, then converting deliberately. This page covers that
boundary; general Python packaging and runtime behaviour remain in
`references/languages/python/python.md`.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)

## When to use this page

- Defining request, response, event, or configuration shapes in a Python
  service.
- Deciding whether a value should be coerced, rejected, or normalised.
- Diagnosing a validation error, a field that silently accepts the wrong type,
  or an output that exposes too much data.
- Migrating code between Pydantic majors, or separating `BaseSettings` from the
  core package.
- Reviewing a service for mass assignment, secret leakage, or expensive
  validation on a hot path.

Read `references/application-types/web/backend.md` for the request lifecycle and
`references/engineering/security/quality-security.md` for threat modelling.

## The model

A Pydantic model is a class whose annotated attributes define a schema. At
validation time, Pydantic reads the input, checks required fields, applies type
coercion or strict checks, runs field and model validators, and produces a model
instance. At serialisation time, it walks the model and produces Python data or
JSON-compatible data. Nested models, lists, dictionaries, unions, and custom
types participate in the same process.

```text
untrusted input
      |
      v
model_validate / constructor
      |
      +--> required-field checks
      +--> type resolution and coercion (lax or strict)
      +--> field validators
      +--> model validators
      |
      v
validated model instance
      |
      +--> domain conversion (explicit)
      +--> model_dump / model_dump_json
```

The lax mode is convenient at a boundary but can hide a contract mismatch: a
string `"1"` may become an integer, and a numeric string may become a float.
Strict mode rejects more of these conversions, but it also changes how JSON
numbers and dates are handled. Choose per boundary, not by global preference, and
test the exact inputs the client sends.

`extra` controls unknown fields. The default ignores them. Ignoring is sometimes
right for forward compatibility, but it can hide a client typo or a mass-
assignment attempt. A write model should usually forbid extras; a read model may
ignore fields it does not need.

### Validation, conversion, and business rules

Pydantic validates shape and local constraints. It does not know whether a user
may read the row, whether a SKU exists, or whether a state transition is legal.
Those are domain rules and belong in a service or domain function after the
boundary model has been validated.

| Concern | Pydantic | Domain/service |
| --- | --- | --- |
| Required field | Yes | No |
| Type and range | Yes | Maybe re-check invariants |
| Email format | Yes, with a suitable type | Deliverability and uniqueness still need checking |
| Tenant ownership | No | Yes, in the query and policy |
| State transition | No | Yes |
| Secret redaction | Partial (`SecretStr`) | Logging and response review |

## Working knowledge

Keep schemas near the transport layer, not mixed into ORM entities:

```text
app/
  api/routes/orders.py
  schemas/
    order.py             request and response models
    common.py            shared constrained types
  domain/
    orders.py            business rules and state transitions
  models/
    order.py             SQLAlchemy models
  core/
    config.py            pydantic-settings configuration
tests/
  test_order_schemas.py
```

A write model with explicit constraints and post-validation:

```python
from pydantic import BaseModel, ConfigDict, Field, model_validator


class OrderLineIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    sku: str = Field(min_length=1, max_length=64)
    quantity: int = Field(ge=1, le=100)
    unit_price_cents: int = Field(ge=0)


class OrderIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    customer_id: str = Field(min_length=1, max_length=64)
    lines: list[OrderLineIn] = Field(min_length=1, max_length=200)

    @model_validator(mode="after")
    def total_quantity_is_bounded(self):
        if sum(line.quantity for line in self.lines) > 500:
            raise ValueError("order exceeds 500 units")
        return self
```

This is illustrative and was not executed in this batch. The model rejects
unexpected fields and enforces local limits. It does not check that the customer
exists, that the caller owns the customer, or that the prices match the catalogue;
those checks belong in the service against authoritative data.

A validator that normalises a value should be explicit about whether it mutates
or returns a new value:

```python
from pydantic import field_validator


class UserIn(BaseModel):
    email: str

    @field_validator("email")
    @classmethod
    def normalise_email(cls, value: str) -> str:
        value = value.strip().lower()
        if "@" not in value:
            raise ValueError("invalid email")
        return value
```

Do not use a validator to perform network or database I/O. Validation should be
fast, deterministic, and free of side effects; a validator that calls a service
makes retries, tests, and error handling much harder.

### Serialisation and response models

Use a separate read model to control what leaves the process:

```python
from pydantic import BaseModel, ConfigDict


class UserRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    email: str
    display_name: str
```

`from_attributes=True` allows construction from an object with matching
attributes, such as an ORM row. It does not filter the database query or enforce
authorisation. If the read model omits a password hash, the hash is not
serialised, but it may still have been loaded into memory; select only the
columns needed and review logs.

`model_dump()` returns Python values. `model_dump(mode="json")` returns
JSON-compatible values such as strings for datetimes. `model_dump_json()` writes
JSON directly. Choose the mode that matches the consumer; passing Python
datetimes to a JSON encoder that does not understand them is a runtime error, not
a validation error.

### Settings

Settings are configuration, not request data. In current Pydantic, settings live
in the separate `pydantic-settings` package rather than the core model API. Load
environment variables and `.env` files through `BaseSettings`, validate them at
startup, and fail fast with a message that does not print secret values.

```python
from pydantic import SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    database_url: str
    session_secret: SecretStr
    debug: bool = False


settings = Settings()
```

`SecretStr` hides the value in `repr` and ordinary string conversion, but the
real value is still available through `get_secret_value()` and can leak if code
logs it. Treat it as a guardrail, not a guarantee.

## Testing and debugging

Test the schema as a contract: valid minimal input, valid maximal input, missing
fields, unknown fields, wrong types, boundary values, nested errors, and
serialisation output. Assert the error locations and types that clients depend
on, not the full human-readable message, which may change. Use property-based
tests for parsers where the input space is large.

Debugging checklist:

- Print `model_fields` and the JSON schema to see what the model actually
  declares, not what a type checker inferred.
- Validate a raw dictionary with `model_validate` to separate transport parsing
  from object construction.
- Check whether a validator runs on defaults; default values are not always
  validated unless configured.
- Compare the client payload with the generated OpenAPI schema.
- Reproduce with the same Pydantic major and settings as production.

## Security

- Forbid unknown fields on write models unless forward compatibility is a real
  requirement. Ignoring extras can mask client bugs and mass-assignment attempts.
- Never pass a validated request model directly into an ORM constructor if the
  model contains fields the caller must not set, such as role, tenant, or price.
- Keep authorisation outside Pydantic. A valid model is not an authorised
  request.
- Use `SecretStr` for secrets and review every log, exception handler, and
  serialisation path that could expose the real value.
- Limit input size, nesting depth, and collection length. Validation is work, and
  an unbounded recursive payload can consume memory or stack.
- Do not enable arbitrary types or unpickling of untrusted data. Validation of a
  Python object is not a sandbox.
- Review error responses. Detailed validation errors can reveal internal field
  names and schema structure; return a stable public error shape.

## Performance

- Measure the validation cost on realistic payloads. A schema that validates
  thousands of nested rows per request can dominate latency.
- Reuse compiled models and `TypeAdapter` instances instead of rebuilding
  schemas in a loop.
- Prefer a narrower model at a hot boundary over validating a large object and
  discarding most of it.
- Do not call `model_construct` on untrusted input; it skips validation by
  design. Use it only for trusted, already-validated data and document why.
- Avoid expensive custom validators that parse the same value repeatedly.
- Validate once at the boundary and pass typed data inward. Re-validating the
  same object at every layer adds cost without adding trust.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| A string is silently accepted as an integer | Lax coercion at the boundary | Use strict mode for that field or an explicit parser |
| Unknown JSON fields disappear | Default `extra` behaviour ignores them | Set `extra="forbid"` on write models |
| A default value bypasses validation | Defaults are not validated unless configured | Enable default validation or validate in a model validator |
| Password hash appears in a response | Returning an ORM object or a model that includes the field | Define a read model with only public fields |
| `dict()` or `parse_obj()` fails after an upgrade | Pydantic major API change | Use the current `model_dump` and `model_validate` APIs; check the migration guide |
| Settings cannot import `BaseSettings` | Settings moved to `pydantic-settings` | Install and import from the settings package |
| Datetime serialisation fails in JSON | Python values passed to a JSON encoder | Use `mode="json"` or `model_dump_json()` |
| Validation becomes slow under load | Large nested payloads or expensive validators | Bound the input, simplify the schema, profile the endpoint |

## Verification

This batch is documentation-only. No Pydantic model was installed, imported, or
tested. On the target project, resolve the installed Pydantic and
`pydantic-settings` versions from the lockfile, then run the project's checks:

```bash
python -m pytest
python -m pip check
```

Exercise the actual HTTP or message boundary with valid, invalid, unknown-field,
oversized, and nested payloads. Inspect the generated JSON schema and the error
response clients receive. Check that a secret field does not appear in logs or
serialised output. A passing schema test does not prove that authorisation or
domain invariants hold.

## Sources

- Pydantic documentation: https://docs.pydantic.dev/latest/
- Pydantic documentation, *Models*: https://docs.pydantic.dev/latest/concepts/models/
- Pydantic documentation, *Serialization*: https://docs.pydantic.dev/latest/concepts/serialization/
- Pydantic documentation, *Performance*: https://docs.pydantic.dev/latest/concepts/performance/

## Related

- `references/application-types/web/backend.md` covers request handling,
  authentication, authorisation, transactions, and deployment.
- `references/languages/python/python.md` covers packaging, typing, concurrency,
  and Python runtime behaviour.
- `references/engineering/security/quality-security.md` covers threat modelling,
  input handling, secrets, and security review.
