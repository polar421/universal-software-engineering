---
title: "PHP: request lifecycle, Composer and production deployment"
topic: "languages/php/php"
scope: "PHP request lifecycle, Composer and PSR standards, PHP-FPM, Laravel and Symfony structure, security, testing and deployment"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.php.net/manual/en/
  - https://getcomposer.org/doc/
  - https://www.php-fig.org/psr/
  - https://laravel.com/docs
  - https://symfony.com/doc/current/
related:
  - references/languages/families/php-ruby.md
  - references/application-types/web/backend.md
  - references/engineering/security/quality-security.md
---

# PHP

PHP is a request-scoped language built for web delivery. A web server hands a request to a PHP process, the script runs
from entry point to response, and most state disappears at the end of the request. That model is simple and fast to
operate, but it changes how you handle persistence, background work, connection pooling, configuration and failure
recovery. Modern PHP is Composer-based, PSR-standardised and often built with Laravel or Symfony. This page covers the
production mechanics that decide whether a PHP service is reliable. Shared PHP and Ruby deployment basics are in
`references/languages/families/php-ruby.md`.

## When to use this page

- Setting up or debugging PHP-FPM, Nginx and a front controller.
- Deciding what belongs in a request, a queue worker, a CLI command or a
  long-running process.
- Reviewing Composer dependencies, autoloading or a lockfile change.
- Structuring a Laravel or Symfony application without hiding domain logic in
  controllers.
- Hardening uploads, sessions, SQL access or template output.
- For generic backend architecture, read
  `references/application-types/web/backend.md`.

## The model

A traditional PHP request starts at a web-server rewrite rule, enters a front controller (`public/index.php`),
bootstraps the framework, dispatches a route, produces a response, and shuts down. PHP-FPM maintains a pool of worker
processes; each worker handles one request at a time. The worker is reused, but the application state is not
automatically reset unless the runtime or framework does so.

This creates a useful discipline: request data is local, and global state is a liability. It also creates traps:

- A static cache or singleton survives across requests in the same worker.
- An open database connection can be reused, but a transaction left open can
  poison the next request.
- `register_shutdown_function`, destructors and output buffers run at different
  points; a fatal error can skip normal cleanup.
- Long-running CLI workers (queue consumers, Octane/Swoole/RoadRunner) do not
  reset state per request unless the runtime explicitly does.

Composer provides dependency resolution and PSR-4 autoloading. PSR standards cover autoloading, interfaces, logging,
HTTP messages, caching and coding style. They are interoperability contracts, not a guarantee that two implementations
behave identically.

## Working knowledge

### Project layout

The web root is `public/`; `src/`, `config/`, `templates/` and `tests/` stay outside it. The front controller is the only
PHP file the server executes directly. Composer's PSR-4 map connects `Acme\` to `src/`, so the directory layout and
autoloading cannot drift.

```json
{
  "require": { "php": "<resolved>", "ext-pdo": "*" },
  "autoload": { "psr-4": { "Acme\\": "src/" } },
  "autoload-dev": { "psr-4": { "Acme\\Tests\\": "tests/" } }
}
```

Commit `composer.lock` for applications and run `composer validate --strict` before a release.

### Request lifecycle and PHP-FPM

```bash
php -v
php -m
php -i | grep -E 'memory_limit|upload_max_filesize|post_max_size|opcache'
php-fpm -t
```

A typical Nginx location sends `.php` requests to PHP-FPM:

```nginx
location ~ \.php$ {
    include fastcgi_params;
    fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
    fastcgi_pass unix:/run/php/php-fpm.sock;
}
```

Do not expose `phpinfo()`, `composer.json`, `.env`, `.git` or upload directories. Set `cgi.fix_pathinfo=0` in the PHP
configuration and let the web server reject non-existent scripts. The exact socket path and service name are
distribution-dependent; verify them with the active FPM pool configuration.

PHP-FPM pool settings (`pm`, `pm.max_children`, `pm.max_requests`) are capacity controls. `pm.max_children` must be
sized from memory per worker and the database's connection limit, not from CPU alone. A worker that leaks memory is
recycled by `pm.max_requests`, but that is a mitigation; find the leak.

### Composer and PSR boundaries

```bash
composer install --no-dev --prefer-dist --optimize-autoloader
composer dump-autoload --optimize --strict-psr
composer audit
composer outdated --direct
```

`composer install` uses the lockfile and is the deployment command. `composer update` changes the lockfile and belongs
in a controlled dependency change, not in a production deploy. `--no-dev` excludes development packages;
`--optimize-autoloader` generates a class map. `--strict-psr` fails on autoloading standard violations.

Composer plugins and scripts execute code during install. Review `allow-plugins` and avoid running untrusted scripts in
CI or production. A package can declare a `post-install-cmd`; a compromised package is a code execution path.

### Laravel and Symfony structure

Laravel favours convention: Eloquent models, service container, facades, form requests, policies, jobs and events.
Symfony favours explicit configuration: services, autowiring, voters, Messenger, Doctrine and bundles. Neither replaces
domain boundaries.

A workable structure for either:

- **HTTP layer.** Controllers and request validation only. No business rules in
  a controller.
- **Application layer.** Use cases that coordinate repositories, transactions
  and domain objects.
- **Domain layer.** Value objects and rules with no framework dependency.
- **Infrastructure.** Database, queue, mail, storage and external APIs behind
  interfaces.
- **Configuration.** Typed config objects validated at boot, not array lookups
  scattered through the code.

In Laravel, avoid facades in domain code; inject the underlying contract. In Symfony, avoid making every service public
or injecting the container. A framework is a delivery mechanism, not the architecture.

### Queues, scheduled work and long-running workers

Email, PDF generation, image processing and external API calls belong in a queue, not in the request path. A queue job
must be idempotent: delivery can be at least once, and a worker can die after the side effect but before
acknowledgement. Store a unique operation key and make the handler safe to repeat.

```bash
php artisan queue:work --tries=3 --timeout=60
php bin/console messenger:consume async --time-limit=3600
```

Workers are long-running. Reset state between jobs, close stale connections, bound memory, and let the process exit
before the orchestrator's kill timeout. A cron entry that starts a new worker every minute can overlap with the previous
one; use a lock or a scheduler designed for overlap control.

## Testing and debugging

- Unit-test domain rules without booting the framework.
- Use the framework's HTTP test client for routing, middleware and validation.
- Use a real database for migrations, constraints and transaction behaviour; an
  in-memory SQLite substitute does not prove PostgreSQL or MySQL semantics.
- Test queue jobs twice with the same idempotency key.
- Test file uploads with size, MIME and path traversal cases.
- Run static analysis (PHPStan or Psalm) at a level the project can sustain.
- Use Xdebug or a profiler in development only; never expose a debugger to the
  network.

```bash
composer test
vendor/bin/phpunit
vendor/bin/phpstan analyse
php -l path/to/file.php
```

For a production incident, check the web server error log, FPM slow log, PHP error log and application log together. A
502 usually means FPM is down or the socket is wrong; a 504 means the upstream timed out; a 500 can be a PHP fatal error
hidden by `display_errors=Off`.

## Security

PHP's request-scoped model makes some bugs easier to contain, not absent:

- **SQL injection.** Use prepared statements with bound parameters. Never build
  SQL with string interpolation, even for an `ORDER BY`; use an allow-list.
- **XSS.** Escape at output with the template engine's contextual escaping. Do
  not store pre-escaped HTML and render it with `{!! !!}` or `|raw`.
- **File uploads.** Validate size, extension, MIME and content; store outside the
  web root with a generated name; never trust the client filename.
- **Deserialization.** Do not `unserialize()` untrusted data. Prefer JSON with a
  schema and explicit validation.
- **Sessions.** Use `HttpOnly`, `Secure` and an appropriate `SameSite` policy;
  regenerate the session ID on login; store sessions in a shared, protected
  backend behind a load balancer.
- **Mass assignment.** Use explicit allow-lists or DTOs; do not pass a request
  array directly to a model.
- **Secrets.** Keep `.env` outside version control and outside the web root.
  Clear configuration caches after a secret rotation.
- **Dependencies.** Run `composer audit` and review new packages, especially
  those with install scripts or native extensions.

## Performance

OPcache is the first lever: enable it, size `opcache.memory_consumption` and `opcache.max_accelerated_files` from the
application, and disable timestamp validation in immutable production deployments. Preloading can help a large framework
but must be measured. The second lever is the query plan: use `EXPLAIN`, remove N+1 queries, index foreign keys and add
pagination. The third is the request path: move slow external calls to queues, cache only with a defined invalidation
strategy, and avoid loading large collections into memory. Measure with a production-like PHP version, OPcache settings
and database, not a development server.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| 502 from the web server | FPM not running, wrong socket or pool exhausted | Check FPM service, socket path and pool logs; raise capacity only after measuring |
| 504 at the gateway | Upstream request exceeded the timeout | Move work to a queue; fix the slow dependency; align timeouts |
| White page or 500 with no detail | Fatal error hidden by `display_errors=Off` | Read the PHP/FPM error log; keep display errors off in production |
| Changes deploy but old code runs | OPcache timestamp validation disabled without restart | Restart/reload FPM or use a release directory and atomic symlink |
| Session lost across servers | Local file sessions on multiple nodes | Use a shared session store and consistent cookie settings |
| Queue job runs twice | At-least-once delivery and non-idempotent handler | Add an idempotency key and make the side effect repeatable |
| Memory grows in a worker | Static cache or leak across jobs | Bound caches; recycle workers; find the retention with a profiler |

## Verification

This page is documentation-only. No PHP code was executed for this batch. To verify a real deployment, build the release
with `composer install --no-dev`, run the framework's tests and static analysis, then serve it through the actual web
server and FPM pool. Exercise a request that touches the database, a file upload, a failed job and a session login.
Confirm OPcache is active with `opcache_get_status()`, confirm FPM restarts pick up new code, and test the queue
worker's idempotency by delivering the same job twice.

## Sources

- PHP manual: <https://www.php.net/manual/en/>
- Composer documentation: <https://getcomposer.org/doc/>
- PHP-FIG PSR standards: <https://www.php-fig.org/psr/>
- Laravel documentation: <https://laravel.com/docs>
- Symfony documentation: <https://symfony.com/doc/current/>

## Related

- `references/languages/families/php-ruby.md` — shared PHP/Ruby packaging,
  process model and Linux deployment basics.
- `references/application-types/web/backend.md` — API design, authentication,
  sessions, rate limits and service operations.
- `references/engineering/security/quality-security.md` — threat modelling,
  input handling, secrets and dependency review.
