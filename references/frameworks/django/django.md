---
title: "Django: ORM, migrations and production boundaries"
topic: "frameworks/django/django"
scope: "How Django's request lifecycle, ORM, migration graph, auth and admin behave in production, and where async, security and deployment boundaries must be explicit"
status: researched
last_verified: 2026-12-13
confidence: medium
sources:
  - https://docs.djangoproject.com/en/stable/
  - https://docs.djangoproject.com/en/stable/topics/db/models/
  - https://docs.djangoproject.com/en/stable/topics/migrations/
  - https://docs.djangoproject.com/en/stable/topics/async/
  - https://docs.djangoproject.com/en/stable/topics/security/
related:
  - references/application-types/web/backend.md
  - references/engineering/databases/databases.md
  - references/engineering/security/quality-security.md
---

# Django

Django is a full-stack web framework built around a request pipeline, an object-relational mapper, a migration system and reusable applications. Its value is not that it removes architecture decisions; it is that it gives a conventional place to put them. The expensive failures come from treating the ORM as a database, letting a migration become an outage, or hiding a synchronous call inside an asynchronous server.

## When to use this page

- Starting or restructuring a Django project with more than one app.
- Designing models, relationships, constraints and migrations that must survive a live database.
- Deciding between a synchronous WSGI deployment and an ASGI deployment.
- Hardening authentication, sessions, the admin or file uploads.
- Read `references/application-types/web/backend.md` for framework-neutral API, auth and deployment concerns. Read `references/engineering/databases/databases.md` for query planning and isolation theory rather than Django-specific mechanics.

## The model

A Django deployment has several boundaries that must be understood separately. Run it behind a reverse proxy that owns TLS, request limits and static assets, and run migrations as a release step rather than in a request handler.

```text
HTTP client
  -> reverse proxy / TLS / request limits
  -> WSGI or ASGI server
  -> middleware chain
  -> URL resolver -> view
  -> forms/serializers -> domain/service code
  -> ORM -> connection -> database
  -> template/response serialization
```

| Layer | What it owns | Common mistake |
| --- | --- | --- |
| Settings | Process-wide configuration and installed components | Treating settings as per-request state |
| URLconf | Mapping from path to view | Assuming proxy path rewriting is transparent |
| Middleware | Cross-cutting request/response behaviour | Doing slow I/O on every request |
| View | HTTP translation and orchestration | Holding a transaction across a network call |
| Model/QuerySet | Persistence shape and query construction | Hiding query cost behind a property |
| Migration | Versioned schema and data change | Editing an applied migration |
| App registry | Model and configuration discovery | Import cycles at startup |

Django's ORM is a unit-of-work layer, not a database. A `QuerySet` is lazy: constructing it does not execute SQL. Iteration, slicing with a limit, aggregation, `exists()` and similar operations trigger evaluation. Each evaluation can be a separate round trip. `select_related` joins foreign-key and one-to-one relationships; `prefetch_related` performs separate queries for many-to-many and reverse relationships. The right choice depends on the cardinality and the query plan, not on a habit.

Transactions are explicit. `transaction.atomic()` creates a savepoint or transaction boundary depending on nesting. A transaction should contain the database work that must be atomic, not password hashing, HTTP calls, email delivery or file uploads. Long transactions hold locks, grow the write-ahead log and increase deadlock risk.

Migrations are a directed acyclic graph, not a folder of SQL scripts. Each migration declares dependencies; the migration executor applies the graph in order. A migration that has been applied in a shared environment is historical input. Changing it creates a different history for environments that already ran it. Schema changes that must be reversible need a forward operation and a deliberate reverse operation, not a guess.

## Working knowledge

### Project layout

```text
project/
  manage.py
  config/
    settings/base.py
    settings/dev.py
    settings/prod.py
    urls.py
    asgi.py
    wsgi.py
  apps/
    customers/
      models.py
      services.py
      selectors.py
      views.py
      urls.py
      migrations/
      tests/
    orders/
      models.py
      services.py
      migrations/
      tests/
```

Keep settings importable and environment-driven. Put secrets in the environment or a secret manager, not in a committed settings module. Split settings by deployment concern, then import a base module explicitly so a missing production setting fails at startup rather than at the first request.

### Models and constraints

Put invariants in the database where the database can enforce them: nullability, uniqueness, foreign-key actions and check constraints. Application validation improves messages; it does not replace a unique index under concurrency.

```python
from django.db import models


class Order(models.Model):
    customer = models.ForeignKey(
        "customers.Customer",
        on_delete=models.PROTECT,
        related_name="orders",
    )
    status = models.CharField(max_length=32)
    total_cents = models.BigIntegerField()
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        constraints = [
            models.CheckConstraint(
                condition=models.Q(total_cents__gte=0),
                name="order_total_non_negative",
            ),
        ]
        indexes = [
            models.Index(fields=["customer", "created_at"]),
        ]
```

This snippet is illustrative and was not executed in this batch. Check the keyword names against the Django version resolved by the project; the constraint API has changed across releases.

Use `PROTECT` or `RESTRICT` when deleting a parent must not silently remove financial or audit records; use `CASCADE` only when the child has no independent meaning. A foreign key is also an index, so add a composite index only for a real query pattern.

### Query discipline

```python
orders = (
    Order.objects.filter(customer_id=customer_id)
    .select_related("customer")
    .order_by("-created_at")[:50]
)
```

Check the generated SQL in development and the query count in tests. Avoid accessing a related object inside a loop without a plan. Avoid `len(queryset)` when only existence matters; use `exists()`. Use `only()` and `defer()` carefully: they reduce transferred columns but can create extra queries when deferred fields are touched later.

### Migrations

```bash
python manage.py makemigrations
python manage.py migrate
```

Review generated SQL before applying a migration to a shared database. For a live system, separate schema expansion from data backfill and from contract:

1. Add a nullable column or new table; deploy code that can write both shapes.
2. Backfill in bounded batches with idempotent jobs.
3. Switch reads and writes after verification.
4. Remove the old shape only after rollback is no longer required.

A data migration is code and needs a test. Use `apps.get_model()` for historical models and make the migration idempotent and restartable; do not put an unbounded table scan inside a deployment window.

### Views, auth and admin

Django's auth system provides users, groups, permissions, sessions and password hashing. It does not provide your authorization policy. Check object-level permission on every access, not only at the route. A staff-only admin is not a security boundary for sensitive data; protect the admin path, require strong authentication, restrict network access where possible and avoid registering models that expose secrets or bulk destructive actions.

For browser sessions, keep CSRF protection enabled. For token APIs, choose an explicit authentication scheme and do not mix cookie and bearer assumptions accidentally. Set secure cookie flags and HTTPS redirects in production. Validate upload size, content type and storage path; never build a filesystem path directly from a user-supplied filename.

### Async boundaries

ASGI allows asynchronous views and middleware. It does not make synchronous database or library code asynchronous. In an async view, call synchronous blocking work through `sync_to_async` or move it to a worker; do not block the event loop. Django's async ORM methods are asynchronous interfaces, but the underlying database driver and connection behaviour still matter. Keep transactions short and avoid sharing a connection across concurrent tasks without understanding the framework's guarantees.

## Testing and debugging

- Use Django's test runner or pytest-django with a dedicated test database.
- `TestCase` wraps each test in a transaction and rolls it back; `TransactionTestCase` is needed when the code under test depends on real commits, such as `on_commit` callbacks or database constraints that defer to commit.
- Test the HTTP contract through the test client and test service functions directly. Do not mock the ORM when the bug is a query or constraint.
- Use `override_settings` for configuration branches, but do not let tests depend on production secrets.
- Add a query-count assertion around a hot endpoint. A passing response with twenty queries is still a performance regression.
- For a migration, test from the previous schema shape with representative data, then apply the migration and assert the new invariants.
- Reproduce production-only failures with the same database engine, isolation level and proxy configuration. SQLite is not PostgreSQL.

## Security

Django ships protections for CSRF, SQL injection through the ORM, template escaping and clickjacking, but only when used correctly. Review these boundaries:

| Risk | Control |
| --- | --- |
| Secret key or database password committed | Environment/secret store; rotate on exposure |
| `DEBUG` enabled in production | Fail startup or deployment check; never serve debug pages publicly |
| Host header poisoning | Set `ALLOWED_HOSTS`; validate proxy headers |
| CSRF on cookie-authenticated writes | Keep CSRF middleware and tokens; do not exempt broadly |
| XSS through template output | Keep autoescaping; use `safe` only for trusted, sanitized content |
| SQL injection through raw SQL | Parameterize; never interpolate identifiers or values |
| Object-level authorization missing | Check ownership and permission in the service layer |
| Admin exposure | Restrict path/network, strong auth, least privilege, audit |
| Upload path traversal | Generate storage names; validate type and size; store outside the web root |
| SSRF from user-supplied URLs | Allowlist schemes/hosts; block link-local and metadata addresses |

Run `python manage.py check --deploy` as one input, not as proof of security. It checks configuration, not your authorization logic.

## Performance

Measure the endpoint, the query count and the database plan. Common wins are removing N+1 queries, adding the right composite index, reducing serialized payload, caching a genuinely expensive read and moving work out of the request. Do not add a cache before you know the invalidation rule. Do not use `select_related` on a large one-to-many relationship; it multiplies rows. Do not hold a transaction open while calling a remote service.

Pool connections at the database or proxy layer, size Django workers against CPU, memory and database connection limits, and measure queueing instead of assuming more workers help.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Page issues hundreds of queries | Related objects accessed in a loop | Add `select_related`/`prefetch_related`; assert query count |
| Migration works locally, blocks production | Table rewrite or lock under load | Use expand/contract, online-safe operations, bounded backfill |
| `IntegrityError` only under concurrency | Application-only uniqueness check | Add a database unique constraint and handle the conflict |
| Async endpoint latency collapses | Blocking ORM or HTTP call on the event loop | Use `sync_to_async`/worker; keep async path non-blocking |
| Transaction seems not to roll back | Exception caught inside `atomic()` or work outside the block | Let the exception escape the atomic block; include all writes |
| Admin exposes sensitive data | Model registered without review | Remove or restrict fields/actions; separate internal tooling |

## Verification

This page is documentation-only. No Django project, migration, server or test was executed for this batch. When implementing it, verify in the target environment:

```bash
python manage.py check
python manage.py check --deploy
python manage.py showmigrations
python manage.py test
```

Also observe one real request through the proxy, record the query count for the hot path, apply the migration to a disposable copy of production data, and test the rollback or forward-fix path. Do not call the deployment verified until the app starts with production settings and serves a request through the real server and database engine.

## Sources

- Django documentation, including the model, migration, async, security and deployment guides: <https://docs.djangoproject.com/en/stable/>
- Django model reference and constraints: <https://docs.djangoproject.com/en/stable/topics/db/models/>
- Django migrations: <https://docs.djangoproject.com/en/stable/topics/migrations/>
- Django asynchronous support: <https://docs.djangoproject.com/en/stable/topics/async/>
- Django security topics: <https://docs.djangoproject.com/en/stable/topics/security/>

All source URLs returned HTTP 200 when checked on 2026-12-13. Documentation describes behaviour by release; resolve the project's Django version before relying on an API detail.

## Related

- `references/application-types/web/backend.md` — framework-neutral request, auth, failure and deployment rules.
- `references/engineering/databases/databases.md` — schema, index, transaction and query-plan fundamentals.
- `references/engineering/security/quality-security.md` — threat modelling and security review beyond Django's built-ins.
