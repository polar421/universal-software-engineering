---
title: "Laravel: lifecycle, container, Eloquent and production delivery"
topic: "frameworks/laravel/laravel"
scope: "How Laravel applications are composed and operated: request lifecycle, service container, Eloquent, migrations, queues, events, authentication, testing, security and Octane"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://laravel.com/docs/container
  - https://laravel.com/docs/lifecycle
  - https://laravel.com/docs/eloquent
  - https://laravel.com/docs/migrations
  - https://laravel.com/docs/queues
  - https://laravel.com/docs/authentication
  - https://laravel.com/docs/octane
  - https://laravel.com/docs/testing
related:
  - references/languages/php/php.md
  - references/application-types/web/backend.md
  - references/application-types/web/advanced-web.md
  - references/engineering/databases/databases.md
---

# Laravel

Laravel is a full-stack PHP framework with a service container, routing,
middleware, an ActiveRecord ORM, migrations, queues, events, authentication and
a testing layer. It optimises for convention and fast delivery. That is useful
when the product is a conventional web application; it becomes dangerous when
conventions hide query shape, request state or background work.

This page owns framework mechanics and production delivery. PHP language
behaviour belongs to the PHP page; browser, API and deployment boundaries belong
to the web pages.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Starting a Laravel application or deciding whether it fits the product.
- Designing controllers, form requests, policies and domain services.
- Debugging Eloquent N+1 queries, mass-assignment errors or transaction bugs.
- Adding queues, events, scheduled work or a long-running Octane worker.
- Preparing a release with migrations, caches, workers and rollback.
- Reviewing authorization, validation, storage and secret handling.

Read `references/application-types/web/advanced-web.md` for the full web request
path and deployment concerns. Read `references/languages/php/php.md` for PHP
request lifecycle, Composer and PHP-FPM.

## The model

A Laravel web request enters through `public/index.php`, loads the Composer
autoloader and boots the application. The HTTP kernel builds the request,
passes it through global and route middleware, dispatches to a route or
controller, and sends the response. The service container resolves classes and
their dependencies along the way.

```text
public/index.php
  -> bootstrap/app.php
  -> HTTP kernel
       -> global middleware
       -> router
            -> route middleware
            -> controller / closure
                 -> form request validation
                 -> policy / gate
                 -> service / action
                 -> Eloquent / query builder
       -> response
  -> terminate middleware
```

The container is not only dependency injection. It is the place where framework
bindings, singletons and contextual implementations live. A singleton survives
one request in PHP-FPM and every request in Octane, which changes the safety
rules.

Eloquent is an ActiveRecord layer. A model is both a domain object and a query
builder entry point. That is convenient for CRUD and risky for complex domains:
relationships can trigger hidden queries, and saving a model can fire observers
and events with side effects.

## Working knowledge

### Project layout

```text
app/
├── Actions/
│   └── CreateOrder.php
├── Http/
│   ├── Controllers/OrderController.php
│   ├── Requests/StoreOrderRequest.php
│   ├── Middleware/
│   └── Resources/OrderResource.php
├── Models/
│   ├── Order.php
│   └── Customer.php
├── Policies/OrderPolicy.php
├── Providers/AppServiceProvider.php
└── Services/
bootstrap/app.php
config/
database/
├── migrations/
├── factories/
└── seeders/
routes/
├── web.php
├── api.php
└── console.php
```

Laravel does not require a domain layer. Add `Actions` or `Services` when a
controller would otherwise orchestrate several writes, external calls or
authorization decisions. Do not create a service for every model; that is
indirection without a boundary.

### Routes, controllers and form requests

```php
// routes/api.php (illustrative; not executed)
use App\Http\Controllers\OrderController;

Route::middleware('auth:sanctum')->group(function () {
    Route::get('/orders/{order}', [OrderController::class, 'show']);
    Route::post('/orders', [OrderController::class, 'store']);
});
```

```php
// app/Http/Requests/StoreOrderRequest.php (illustrative; not executed)
public function authorize(): bool
{
    return $this->user()->can('create', Order::class);
}

public function rules(): array
{
    return [
        'customer_id' => ['required', 'integer', 'exists:customers,id'],
        'items' => ['required', 'array', 'min:1'],
        'items.*.sku' => ['required', 'string', 'max:64'],
        'items.*.quantity' => ['required', 'integer', 'min:1', 'max:100'],
    ];
}
```

A form request handles shape validation and a coarse authorization check. It
does not prove that every item belongs to the customer or that stock is
available. Put those invariants in the action or domain service, inside a
transaction, and enforce the critical ones with database constraints.

### Service container and bindings

```php
// app/Providers/AppServiceProvider.php (illustrative; not executed)
public function register(): void
{
    $this->app->singleton(PaymentGateway::class, fn ($app) =>
        new StripeGateway($app['config']->get('services.stripe.secret'))
    );

    $this->app->bind(InvoiceRenderer::class, PdfInvoiceRenderer::class);
}
```

Use the container for infrastructure and explicit composition. Do not use
`app()` as a service locator in domain code. Constructor injection keeps the
dependency graph visible and makes tests straightforward.

`scoped` bindings are reset between requests in long-running workers. A plain
singleton is not. Under Octane, any singleton that stores request data, user
identity or a database connection can leak between requests.

### Eloquent and query shape

```php
// illustrative; not executed
$orders = Order::query()
    ->with(['customer:id,name', 'items:id,order_id,sku,quantity'])
    ->where('status', 'paid')
    ->orderByDesc('created_at')
    ->paginate(50);
```

- Use `with()` to eager-load relationships used by the response. An N+1 query
  is invisible in a small fixture and obvious under a query log.
- Select only needed columns, but keep the keys required by relationships.
- Avoid lazy loading in request paths. Enable strict lazy-loading prevention in
  non-production environments to expose accidental queries.
- Use `chunkById` or cursors for large exports; `get()` loads the whole result.
- Keep raw SQL parameterised. `DB::select('... where id = ?', [$id])` is safe;
  string interpolation is not.
- Use database constraints for uniqueness and foreign keys. Eloquent validation
  alone loses races.

### Transactions and concurrency

```php
// illustrative; not executed
return DB::transaction(function () use ($request) {
    $order = Order::create([...]);
    foreach ($request->items as $item) {
        $order->items()->create([...]);
    }
    return $order;
}, attempts: 3);
```

Keep transactions short and free of HTTP calls, mail sends and queue publishes
that can block. For reliable external effects, write an outbox row in the same
transaction and let a worker publish it. `lockForUpdate()` is appropriate only
when the query and isolation level make the lock meaningful; it is not a general
fix for lost updates.

### Queues and events

```php
// illustrative; not executed
ProcessOrder::dispatch($order->id)->onQueue('orders');

Event::dispatch(new OrderPaid($order->id));
```

Jobs are at-least-once by default. Make them idempotent with a business key or
a processed-jobs table. Set `tries`, `backoff` and `timeout` deliberately. A job
that times out after an external side effect can run again; use the provider's
idempotency key where available. Failed jobs need an alert and a replay plan,
not only a `failed_jobs` table.

Queued listeners are still jobs. Avoid dispatching an event inside a transaction
unless the listener is explicitly after-commit; otherwise a worker can read
uncommitted state that later rolls back.

### Authentication and authorization

Laravel offers session authentication for first-party web apps and Sanctum for
SPA/mobile tokens. Use policies and gates for resource authorization. A route
middleware such as `auth` proves only that a user is present; it does not prove
that the user owns the order.

```php
// illustrative; not executed
public function show(Order $order): OrderResource
{
    $this->authorize('view', $order);
    return new OrderResource($order->load('items'));
}
```

Return 404 rather than 403 when revealing the existence of another tenant's
record would leak information. Test cross-tenant access explicitly.

### Migrations and deployment

```bash
composer install --no-dev --optimize-autoloader
php artisan migrate --force
php artisan config:cache
php artisan route:cache
php artisan view:cache
php artisan queue:restart
```

These commands are illustrative and were not executed here. Run migrations once
as a controlled release step, not from every web replica. Use expand/contract
for live schemas. Queue workers must be restarted after code changes so they load
new code; a supervisor or container orchestrator should keep them alive.

`config:cache` means `env()` calls outside config files can return null. Read
configuration through `config()` after caching. Clear caches during deployment
in the correct order, and do not cache routes that use closures if the framework
cannot serialize them.

### Octane

Octane keeps the application in memory between requests. It removes bootstrap
cost but changes lifetime assumptions:

- Do not store request, user or tenant data in singletons.
- Reset scoped bindings and static state between requests.
- Close or reset database connections when the worker recycles.
- Audit packages and global middleware for static caches.
- Test with the same Octane server and worker count used in production.

A normal PHP-FPM deployment isolates requests by process. Octane does not. Code
that was safe under FPM can leak data under Octane.

## Testing and debugging

| Level | Tool | What it proves |
| --- | --- | --- |
| Unit | PHPUnit/Pest | Actions, value objects and pure logic |
| Feature | Laravel HTTP tests | Routing, middleware, validation, auth and responses |
| Database | `RefreshDatabase` and a real test database | Migrations, constraints and queries |
| Queue/event | `Queue::fake`, `Event::fake` | Dispatch shape, not worker execution |
| Browser | Dusk or Playwright | The rendered flow and JavaScript behaviour |

```php
// illustrative; not executed
public function test_user_cannot_view_another_tenants_order(): void
{
    $order = Order::factory()->for($otherTenant)->create();
    $this->actingAs($user)
        ->getJson("/api/orders/{$order->id}")
        ->assertNotFound();
}
```

Fakes prove that code dispatched a job or event. They do not prove the worker
handles retries, duplicates or a real queue. Add one integration test with a
real broker or a disposable queue for critical flows.

Debugging tools: Laravel's query log, Telescope in local environments, Xdebug,
OPcache status and the queue failed-job table. Do not leave Telescope or debug
mode enabled in production.

## Security

- Keep `APP_DEBUG=false` in production. Debug pages expose environment and
  source details.
- Use Blade escaping by default. `{!! !!}` is an explicit raw-HTML decision;
  sanitise user HTML with a maintained allowlist.
- Use mass-assignment protection (`$fillable` or `$guarded`) and validate every
  write. Never pass `$request->all()` into a model.
- Use CSRF protection for session-authenticated state changes. API token routes
  need a different threat model.
- Parameterise queries. Eloquent bindings are safe; raw string interpolation is
  not.
- Store secrets in the environment or a secret manager, not in the repository.
  Do not cache secrets into generated config that is world-readable.
- Restrict file uploads by size, type, storage location and execution policy.
  Store outside the public root unless the file is intentionally public.
- Sign URLs for temporary access, and expire them. Do not rely on an unguessable
  path as authorization.
- Rate-limit login, password reset, exports and expensive endpoints.

## Performance

- Enable OPcache in production and size `opcache.memory_consumption` for the
  application. Verify with `opcache_get_status()`.
- Cache config, routes and views during deployment; clear old caches on release.
- Eager-load relationships used by the response. Log slow queries and count
  queries per request.
- Add indexes for filters, joins and ordering. `EXPLAIN` the real query.
- Paginate; do not return an unbounded collection.
- Move email, thumbnails, imports and webhooks to queues.
- Use `chunkById` for large data jobs and stream file responses.
- Under Octane, measure worker memory and recycle before leaks become outages.
- Cache stable reads with a deliberate key and invalidation path. Do not cache
  authenticated responses without a user/tenant key.

## Failure modes

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| `MassAssignmentException` | Model has no fillable/guarded policy | Define explicit fillable fields; validate input |
| N+1 queries | Relationship lazy-loaded in a loop | Eager-load with `with()`; enable prevention locally |
| `419 Page Expired` | CSRF token missing or session mismatch | Send token; check session cookie and domain |
| Config values null after deploy | `env()` used outside config with cached config | Read through `config()`; rebuild config cache |
| Queue job runs twice | At-least-once delivery and retry | Idempotency key; deduplicate; safe side effects |
| Octane leaks user data | Singleton holds request/user state | Use scoped bindings; reset static state |
| Migration locks a large table | Destructive or blocking DDL in peak traffic | Expand/contract; online schema change; maintenance window |
| Storage files 404 after deploy | `storage:link` or permissions missing | Create link; set ownership; check web server config |
| Queue workers run old code | Workers not restarted after release | Restart workers as part of deployment |

## Verification

```bash
php artisan about
php artisan route:list
php artisan migrate:status
php artisan test
composer audit
```

These commands are illustrative and were not executed here. In a deployed
environment, check: login/logout, CSRF rejection, cross-tenant 404, validation
error shape, a queued job with retry, a failed job alert, migration status,
cached config, OPcache enabled, queue worker restart, and a slow query plan. A
passing feature suite does not prove queue delivery, Octane isolation or
production caching.

## Sources

- Laravel, *Service container*: https://laravel.com/docs/container
- Laravel, *Request lifecycle*: https://laravel.com/docs/lifecycle
- Laravel, *Eloquent ORM*: https://laravel.com/docs/eloquent
- Laravel, *Migrations*: https://laravel.com/docs/migrations
- Laravel, *Queues*: https://laravel.com/docs/queues
- Laravel, *Events*: https://laravel.com/docs/events
- Laravel, *Authentication*: https://laravel.com/docs/authentication
- Laravel, *Octane*: https://laravel.com/docs/octane
- Laravel, *Testing*: https://laravel.com/docs/testing

## Related

- `references/languages/php/php.md` — PHP request lifecycle, Composer and PHP-FPM.
- `references/application-types/web/backend.md` — backend architecture and framework comparison.
- `references/application-types/web/advanced-web.md` — full-stack web boundaries, auth and caching.
- `references/engineering/databases/databases.md` — schema, indexes, transactions and migrations.
