---
title: "API evolution: compatible change, deprecation and retirement"
topic: "engineering/repository/api-evolution"
scope: "How to change a live API without breaking independent consumers, including compatibility rules, versioning, contract tests, deprecation, rollout and removal"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.rfc-editor.org/rfc/rfc9110
  - https://www.rfc-editor.org/rfc/rfc8594
  - https://www.rfc-editor.org/rfc/rfc9745
  - https://www.rfc-editor.org/rfc/rfc9457
  - https://spec.openapis.org/oas/v3.1.1.html
  - https://google.aip.dev/180
  - https://docs.stripe.com/api/versioning
  - https://docs.pact.io/
related:
  - references/application-types/backend-services/apis-and-networking.md
  - references/engineering/architecture/advanced-architecture.md
  - references/engineering/testing/testing.md
  - references/engineering/architecture/advanced-modernization.md
  - templates/code-review.md
---

# API evolution

An API is a contract with software you cannot deploy. That is the whole
difference between changing an internal function and changing an API: the caller
may be a mobile app version you cannot force-update, a partner integration on a
release cycle measured in quarters, a customer script nobody has inventoried, or
another service whose deployment is owned by a different team.

This page is about evolving that contract safely. HTTP semantics, error shapes,
pagination mechanics and idempotency implementation are covered in
`references/application-types/backend-services/apis-and-networking.md`. Read that page to design the
endpoint. Read this page to change it after consumers exist.

## Contents

- [When to use this page](#when-to-use-this-page)
- [When not to use this page](#when-not-to-use-this-page)
- [Workflow](#workflow)
- [Decision tables](#decision-tables)
- [Worked example: add a field and cursor pagination, then retire v1](#worked-example-add-a-field-and-cursor-pagination-then-retire-v1)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Adding, renaming, removing or retyping a field, parameter, resource or endpoint.
- Changing validation, defaults, sorting, pagination or error behaviour.
- Introducing a new API version or retiring an old one.
- Publishing a partner, public or long-lived internal API.
- A client upgrade is blocked and the server wants to move on.
- A semantic change is proposed that keeps the JSON shape identical.

## When not to use this page

- Designing a brand-new API with no consumers: start with
  `references/application-types/backend-services/apis-and-networking.md` and a contract-first schema.
- An internal function used by one deployable: ordinary refactoring and tests.
- A private admin endpoint with no external consumers and a coordinated deploy;
  still document the contract, but the deprecation ceremony can be lighter.
- A bug fix that restores documented behaviour. That is not an API change; say so
  explicitly, add a regression test and communicate it if clients depended on the
  bug.

## Workflow

### 1. Inventory consumers before designing the change

You cannot assess compatibility against an unknown consumer set. Build evidence:

| Evidence | What it tells you | Limits |
| --- | --- | --- |
| Gateway/access logs | Client IDs, user agents, versions, endpoint usage | Misleading user agents; cached calls |
| API keys / OAuth clients | Named integrations and owners | Shared keys hide callers |
| SDK release telemetry | Installed versions and upgrade rates | Only instrumented SDKs |
| Contract tests / Pact broker | Known consumer expectations | Only registered consumers |
| Support and partner list | Human-owned integrations | Misses scripts and undocumented use |
| Database/queue events | Internal consumers of the same contract | Not external clients |

Record usage per endpoint and per client version. A deprecation with no usage
telemetry is a guess. If you cannot identify consumers, assume the contract is
public and choose the most conservative path.

### 2. Write the compatibility policy

The policy decides arguments before they happen:

- What counts as a breaking change (table below).
- Which versioning scheme is used and how long versions are supported.
- Minimum deprecation window for public, partner and internal APIs.
- Who approves a breaking change and who can grant an exception.
- How consumers are notified and how removal is verified.
- What happens to old versions during a security incident.

Publish the policy. A deprecation window that exists only in a team's memory will
be negotiated during the incident, under pressure, with the wrong outcome.

### 3. Classify the change

| Change | Classification | Why |
| --- | --- | --- |
| Add an optional response field | Compatible | Clients that ignore unknown fields are unaffected |
| Add an optional request parameter with a safe default | Compatible | Existing requests keep their meaning |
| Add a new endpoint or resource | Compatible | No existing request changes |
| Add a new error code | Conditional | Clients that branch exhaustively may fail |
| Add an enum value | Conditional | Exhaustive switches and validators can reject it |
| Loosen validation | Conditional | May admit data downstream code did not expect |
| Raise a limit or default page size | Conditional | Changes cost, latency and response size |
| Change a default sort order | Breaking in practice | Same shape, different semantics and pagination |
| Rename or remove a field | Breaking | Old clients lose data |
| Change a field type or units | Breaking | Silent misinterpretation |
| Make an optional field required | Breaking | Existing requests become invalid |
| Tighten validation | Breaking | Previously accepted requests now fail |
| Change a status code or error code | Breaking | Client branching and retries change |
| Change authentication or scopes | Breaking | Existing credentials stop working |
| Change pagination semantics | Breaking | Clients skip or duplicate records |

The most dangerous changes are the ones that keep the schema identical. Changing
`amount` from cents to decimal units, `created_at` from local time to UTC,
rounding half-up to half-even, or `null` to `absent` will pass a schema diff and
break every client that reads the value.

### 4. Design the contract, not just the handler

Write the change into the contract first: OpenAPI, protobuf, GraphQL schema or
the equivalent. Then check:

- field meaning, units, timezone, precision and nullability;
- required versus optional, and the default when absent;
- error codes and the error media type (RFC 9457 problem details is one option);
- pagination cursor semantics and stability under inserts/deletes;
- idempotency requirements for retried writes;
- concurrency control (`ETag`/`If-Match`) for lost-update protection;
- maximum page size, request body size, query complexity and timeouts;
- cache variation (`Vary`, version headers, content negotiation);
- authorization behaviour for absent versus forbidden resources.

If the contract cannot express the change without ambiguity, the design is not
ready. "The field is sometimes null" is not a contract; say when and why.

### 5. Implement additively and keep the old shape

For a compatible change, the old response must remain byte-compatible where
clients depend on it. Share the domain computation, not the serializer: a v2
field leaking into a v1 response is a breaking change even if it looks harmless.

```python
def invoice_payload_v1(invoice: Invoice) -> dict:
    return {
        "id": invoice.id,
        "status": invoice.status,
        "total_cents": invoice.total_cents,
    }

def invoice_payload_v2(invoice: Invoice) -> dict:
    payload = invoice_payload_v1(invoice)
    payload["balance_cents"] = invoice.balance_cents
    payload["currency"] = invoice.currency
    return payload
```

For a breaking change, run both shapes in parallel: old endpoint/version stays
served, new one is added, and a compatibility adapter translates where the
domain is shared. Do not mutate the old serializer to call the new one unless the
output is proven identical by contract tests.

### 6. Prove compatibility with tests, not intent

Use at least two kinds of evidence:

1. **Consumer contract tests.** Known clients run their expectations against the
   new server. Consumer-driven contracts (for example Pact) catch assumptions the
   provider forgot. Generated SDK tests catch schema drift.
2. **Provider compatibility checks.** Schema diff tools (`oasdiff`, `buf breaking`)
   fail CI on removed fields, changed types, reused protobuf numbers or changed
   requiredness. These tools catch structural breaks, not semantic ones.

Add a test that parses the new response with the old client model and asserts the
old fields still mean the same thing. For JSON clients, ignore-unknown-fields is a
compatibility requirement; document it and test it.

```python
def test_v2_is_readable_by_v1_client(client):
    response = client.get("/v2/invoices/inv_42")
    assert response.status_code == 200
    old_view = V1Invoice.from_json(response.json())  # ignores unknown fields
    assert old_view.total_cents == 1200
    assert old_view.status == "open"
```

### 7. Roll out with observation

- Deploy the additive server change before asking clients to use it.
- Dark-launch or canary the new version/endpoint; compare error rate and latency.
- Log the version and consumer for every request, without logging secrets or
  personal data.
- Watch for clients that break on unknown fields, larger payloads or new enum
  values.
- Keep the previous server artifact deployable; rollback must not require a
  database restore.

A server rollback can be impossible once clients have written data in a new
shape. Expand/contract applies to APIs too: accept both request shapes during the
window, and keep old readers working until the new shape is established.

### 8. Deprecate with a date and a migration path

Deprecation is a communication and evidence process, not a header alone.

| Step | Action | Evidence |
| --- | --- | --- |
| Announce | Docs, changelog, direct notice to known consumers | Message sent, date |
| Mark | `Deprecation` and `Sunset` headers, docs banner | Header present on responses |
| Guide | Migration examples, mapping table, sandbox | Guide published |
| Measure | Usage by client/version per endpoint | Dashboard or query |
| Remind | Staged notices as the date approaches | Notice log |
| Remove | Return `410 Gone` or the documented retirement response | Contract test |

`Sunset` (RFC 8594) gives the date; `Deprecation` (RFC 9745) marks the resource;
a `Link` with `rel="deprecation"` points to the migration guide. Use actual
timestamps, not "soon".

```http
HTTP/1.1 200 OK
Deprecation: @1767225600
Sunset: Fri, 01 Jan 2027 00:00:00 GMT
Link: <https://docs.example.com/api/v1-deprecation>; rel="deprecation"; type="text/html"
```

Do not break unauthenticated or low-traffic clients silently at the deadline.
If a consumer cannot migrate, the decision is to extend support or accept the
breakage explicitly; both are product decisions with owners.

### 9. Retire and verify

Before removing an endpoint or version:

- confirm usage is zero or the remaining consumers have accepted the change;
- keep a retirement response and documentation for a defined period;
- remove the route, serializers, tests and feature flags in a separate change;
- archive the contract and a sample response for audit;
- update SDKs, examples and status page;
- verify that the old path now returns the documented retirement response, not an
  accidental 404 or 500.

A retired endpoint returning `404 Not Found` is ambiguous: the resource may never
have existed or may have been removed. If the API documents `410 Gone`, keep it.
Never leave a retired endpoint silently proxying to a new one with different
semantics.

### 10. Review the change as a contract

Use `templates/code-review.md` and add API-specific questions:

- Does the diff change any published field, type, default, unit or error code?
- Do old clients still parse the response?
- Is the new field optional, and is its default documented?
- Does pagination remain stable under concurrent inserts?
- Is the write idempotent under retry?
- Are limits and timeouts bounded?
- Is the version/deprecation metadata present?
- Was the compatibility check run in CI?

## Decision tables

### Versioning strategy

| Strategy | Example | Strengths | Weaknesses | Choose when |
| --- | --- | --- | --- | --- |
| URI version | `/v1/invoices` | Obvious, cacheable, easy routing | URL churn; version in every link | Public APIs with major, infrequent breaks |
| Header version | `API-Version: 2026-01-15` | Stable URLs; date-based evolution | Invisible in logs/URLs; proxy/cache care | Vendor APIs with frequent compatible changes |
| Media type | `application/vnd.acme.v2+json` | Semantically precise | Tooling/proxy support varies | Content-negotiated APIs with strong HTTP clients |
| Query parameter | `?version=2` | Easy to add | Pollutes resource identity; caching | Legacy or internal APIs; avoid for new public APIs |
| No version, additive only | Same URL | Simplest for clients | Cannot make a breaking change; needs discipline | Internal APIs with coordinated deploys |

Pick one scheme and document how it interacts with caching, auth and generated
clients. Do not run two schemes accidentally.

### Public, partner and internal

| Audience | Coordination | Deprecation window | Contract evidence |
| --- | --- | --- | --- |
| Public | None | Long (often 12+ months) | Usage telemetry, docs, SDKs, support |
| Partner | Contractual | Negotiated, usually 6-12 months | Named contacts, integration tests |
| Internal service | Deploy coordination | Short, but still explicit | Consumer list and deploy order |
| Same-process module | Same release | Compile-time | Type checker and tests |

Internal does not mean "no contract"; independently deployed services still need
compatibility. It means you can shorten the window because you can coordinate.

### Pagination

| Method | Stability | Cost | Use when |
| --- | --- | --- | --- |
| Offset/limit | Unstable under inserts/deletes | Deep pages get slow | Small, static admin datasets |
| Cursor/keyset | Stable with a total order | Opaque cursor; no random page access | Feeds, exports, large mutable collections |
| Snapshot/time-bounded | Stable for the snapshot | Storage/cleanup cost | Reports needing a consistent view |

Document the ordering key, tie-breaker and cursor opacity. A cursor that exposes
a raw primary key invites clients to construct invalid cursors; sign or encode it
if tampering matters.

## Worked example: add a field and cursor pagination, then retire v1

An invoices API has a v1 list endpoint using offset pagination:

```http
GET /v1/invoices?page=2&per_page=50
```

Response:

```json
{
  "items": [
    {"id": "inv_42", "status": "open", "total_cents": 1200}
  ],
  "page": 2,
  "per_page": 50,
  "total": 137
}
```

The product needs an account balance on each invoice and stable pagination for an
export client. Removing `page`/`total` would break existing clients, so v2 adds
fields and a cursor while v1 remains frozen.

### 1. Contract first

```yaml
# openapi.yaml (excerpt)
paths:
  /v2/invoices:
    get:
      parameters:
        - name: limit
          in: query
          schema: { type: integer, minimum: 1, maximum: 200, default: 50 }
        - name: cursor
          in: query
          schema: { type: string }
      responses:
        "200":
          content:
            application/json:
              schema:
                type: object
                required: [items]
                properties:
                  items:
                    type: array
                    items:
                      type: object
                      required: [id, status, total_cents, balance_cents]
                      properties:
                        id: { type: string }
                        status: { type: string }
                        total_cents: { type: integer }
                        balance_cents: { type: integer }
                        currency: { type: string }
                  next_cursor:
                    type: [string, "null"]
```

`balance_cents` is additive; `page` and `total` are not present in v2 because
they are incompatible with cursor semantics. No v1 field changes.

### 2. Shared domain, separate serializers

```python
from base64 import urlsafe_b64decode, urlsafe_b64encode
import json

def encode_cursor(created_at: str, invoice_id: str) -> str:
    raw = json.dumps({"t": created_at, "id": invoice_id}, separators=(",", ":")).encode()
    return urlsafe_b64encode(raw).decode()

def decode_cursor(value: str | None):
    if value is None:
        return None
    try:
        data = json.loads(urlsafe_b64decode(value.encode()))
        return (data["t"], data["id"])
    except (ValueError, KeyError, TypeError) as exc:
        raise BadRequest("invalid_cursor") from exc

def list_invoices(cursor, limit):
    after = decode_cursor(cursor)
    rows = repository.list_invoices_after(after, limit + 1)  # ORDER BY created_at, id
    has_more = len(rows) > limit
    rows = rows[:limit]
    next_cursor = encode_cursor(rows[-1].created_at, rows[-1].id) if has_more else None
    return rows, next_cursor
```

The ordering key `(created_at, id)` must be unique and indexed. A cursor based on
`created_at` alone skips or duplicates invoices with the same timestamp.

```python
def handle_list_v2(request):
    limit = parse_limit(request.query.get("limit"), default=50, maximum=200)
    rows, next_cursor = list_invoices(request.query.get("cursor"), limit)
    return 200, {"items": [invoice_payload_v2(row) for row in rows],
                 "next_cursor": next_cursor}

def handle_list_v1(request):
    # Frozen implementation. Do not derive it from v2's cursor response.
    page = parse_positive_int(request.query.get("page"), default=1)
    per_page = min(parse_positive_int(request.query.get("per_page"), default=50), 100)
    rows, total = repository.list_invoices_page(page, per_page)
    return 200, {"items": [invoice_payload_v1(row) for row in rows],
                 "page": page, "per_page": per_page, "total": total}
```

### 3. Compatibility tests

```python
def test_v1_contract_is_unchanged(client):
    body = client.get("/v1/invoices?page=1&per_page=1").json()
    assert set(body) == {"items", "page", "per_page", "total"}
    assert set(body["items"][0]) == {"id", "status", "total_cents"}

def test_v2_old_client_ignores_new_fields(client):
    body = client.get("/v2/invoices?limit=1").json()
    old_view = V1Invoice.from_json(body["items"][0])  # ignores unknown fields
    assert old_view.total_cents >= 0
    assert old_view.status in {"open", "paid", "void"}

def test_cursor_pagination_is_stable_when_rows_are_inserted(client, repository):
    first = client.get("/v2/invoices?limit=2").json()
    repository.insert_new_invoice()
    second = client.get(f"/v2/invoices?limit=2&cursor={first['next_cursor']}").json()
    assert {row["id"] for row in first["items"]} & {row["id"] for row in second["items"]} == set()
```

The cursor test must insert a row that sorts before the cursor's position and
still verify no duplicate. Testing only sequential pages misses the failure mode.

### 4. Deprecate v1

```http
HTTP/1.1 200 OK
Deprecation: @1767225600
Sunset: Fri, 01 Jan 2027 00:00:00 GMT
Link: <https://docs.example.com/api/v1-deprecation>; rel="deprecation"; type="text/html"
```

Announce the date, publish a mapping guide (`page`/`total` to cursor; `total_cents`
unchanged), and add a dashboard by API key and client version. Send reminders at
90, 30 and 7 days. If usage remains, decide explicitly whether to extend or
break; do not let the date pass silently.

### 5. Retire and verify

On the sunset date, return the documented `410 Gone` for `/v1/invoices`, keep the
response for a defined period, then remove the route and its fixtures. Update the
OpenAPI document, SDKs and examples in the same release; a docs page that still
shows v1 is a support incident waiting to happen.

## Failure cases

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| Old client crashes on a new response | Added enum value or changed field type | Add values only under an unknown-tolerant contract; version the break |
| Same JSON, wrong numbers | Units, timezone, rounding or precision changed silently | Version the semantic change; document units; contract tests |
| Missing field treated as null | Optional changed from absent to null (or vice versa) | Define nullability; keep the old shape; test both |
| Clients skip/duplicate records | Offset pagination under concurrent inserts | Cursor/keyset on a unique total order |
| Duplicate charges on retry | POST not idempotent | `Idempotency-Key` with stored response and body fingerprint |
| Timeouts on large exports | Unbounded page size or synchronous generation | Cap limits; async job with status resource |
| Deprecation misses a consumer | No usage telemetry; unknown API keys | Per-client metrics before announcing; conservative window |
| Removal returns confusing errors | Retired path falls through to 404/500 | Documented `410 Gone` and retirement response |
| Cache serves wrong version | `Vary`/cache key ignores version header | Include version/media type in cache key; test through proxy |
| Rollback breaks clients | New write shape cannot be read by old server | Expand/contract; dual read/write during rollout |
| v2 fields appear in v1 | Shared serializer evolved | Separate serializers; freeze v1 contract tests |

## Validation checklist

- [ ] Consumer inventory and per-version usage exist before the change.
- [ ] The change is classified as compatible, conditional or breaking in writing.
- [ ] The published contract (OpenAPI/proto/GraphQL) is updated first.
- [ ] Old clients parse the new response in an automated test.
- [ ] Schema diff/breaking-change lint runs in CI.
- [ ] Semantic properties (units, timezone, precision, ordering, nullability) are
      documented and tested, not only field names.
- [ ] Pagination is stable under inserts/deletes and has a bounded page size.
- [ ] Retried writes are idempotent or explicitly documented as unsafe.
- [ ] Errors use the documented media type and stable codes.
- [ ] The new path was canaried and compared with the old one.
- [ ] Deprecation has a date, owner, migration guide and measured usage.
- [ ] Retirement returns the documented response and was verified after deploy.
- [ ] Rollback keeps both request and response shapes readable.

## Sources

- RFC 9110, HTTP Semantics: https://www.rfc-editor.org/rfc/rfc9110
- RFC 8594, The Sunset HTTP Header Field: https://www.rfc-editor.org/rfc/rfc8594
- RFC 9745, The Deprecation HTTP Response Header Field: https://www.rfc-editor.org/rfc/rfc9745
- RFC 9457, Problem Details for HTTP APIs: https://www.rfc-editor.org/rfc/rfc9457
- OpenAPI Specification 3.1.1: https://spec.openapis.org/oas/v3.1.1.html
- Google API Improvement Proposal 180, backwards compatibility: https://google.aip.dev/180
- Stripe API versioning: https://docs.stripe.com/api/versioning
- Pact contract testing: https://docs.pact.io/

## Related

- `references/application-types/backend-services/apis-and-networking.md` — HTTP semantics, REST design,
  errors, pagination and idempotency mechanics.
- `references/engineering/architecture/advanced-architecture.md` — service boundaries and contract
  ownership.
- `references/engineering/testing/testing.md` — contract tests and test strategy.
- `references/engineering/architecture/advanced-modernization.md` — API changes during a migration.
- `templates/code-review.md` — review checklist for a contract change.
