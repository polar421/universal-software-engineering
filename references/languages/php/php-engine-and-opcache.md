---
title: "PHP engine and OPcache: Zend opcodes, request lifecycle and JIT"
topic: "languages/php/php-engine-and-opcache"
scope: "How PHP compiles to Zend opcodes, executes in the Zend VM, caches bytecode in OPcache, uses FPM workers and JIT, and keeps extensions and shared memory safe"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.php.net/manual/en/
  - https://php.github.io/php-src/introduction/high-level-overview.html
  - https://github.com/php/php-src/blob/master/Zend/README.md
  - https://www.php.net/manual/en/book.opcache.php
  - https://www.php.net/manual/en/opcache.configuration.php
  - https://wiki.php.net/rfc/jit
  - https://github.com/php/php-src/blob/master/ext/opcache/jit/README.md
related:
  - references/languages/php/php.md
  - references/languages/families/php-ruby.md
  - references/application-types/web/backend.md
  - references/engineering/performance/advanced-performance.md
---

# PHP engine and OPcache

A PHP request is compiled and executed by the Zend engine inside a worker
process. The compiler turns source into opcodes, the virtual machine executes
those opcodes, and OPcache can keep the compiled opcodes in shared memory so the
next request skips parsing and compilation. PHP-FPM reuses worker processes,
while the request-scoped runtime resets most application state between requests.

This page owns the engine, opcode cache and request-execution layers. Read
`references/languages/php/php.md` for Composer, frameworks, application
structure and deployment practice. Read this page when performance, stale code,
shared memory, FPM capacity or a native extension needs an explanation below the
framework.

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

- A deploy changes files but the old code continues to run.
- OPcache hit rate, memory or restart behaviour is unclear.
- You are deciding whether JIT, preloading or a larger FPM pool will help.
- A long-running worker retains state between jobs.
- A native extension crashes or leaks in a reused worker.
- You need to inspect opcodes or the actual OPcache configuration.

## The model

### Compile, cache, execute

The high-level path is:

```text
web server
  -> PHP-FPM worker
  -> front controller
  -> lexer/parser -> AST
  -> compiler -> opcodes
  -> OPcache shared memory (optional reuse)
  -> Zend VM
  -> response
  -> request shutdown
```

The compiler traverses the AST and emits Zend opcodes. The VM executes them with
a stack of temporary values and a set of compiled variables. OPcache stores the
compiled script bytecode in shared memory, so a later request can skip reading,
parsing and compiling the source. OPcache does not cache the response and does
not make application state shared.

The engine is request-oriented. At request shutdown, request-bound memory,
symbol tables and most resources are released. The worker process remains, so
persistent resources, static caches and extensions can survive. A long-running
CLI worker or a persistent runtime changes this model and must reset state
explicitly.

### Zvals, refcounts and copy-on-write

PHP values are represented by `zval` structures. A `zval` can hold a scalar
directly or point to a refcounted structure such as a string, array or object.
Assignment usually increments a reference count rather than copying the whole
value; mutation triggers copy-on-write when the value is shared.

This explains common behaviour:

- Passing a large array by value does not immediately copy it, but a write can
  trigger a copy.
- References (`&`) change the value model and can create surprising aliases.
- Objects have handle semantics; copying an object variable copies the handle,
  not the object.
- A native extension must respect refcounts and cannot assume a `zval` remains
  valid after a request or a GC cycle.

### OPcache shared memory

OPcache has a fixed shared-memory region for cached scripts, interned strings,
opcode arrays and related metadata. Its capacity is bounded by configuration.
When the cache is full, it stops accepting new scripts or evicts entries
according to its policy; it does not grow without limit.

Key settings are version-sensitive, but the categories are stable:

| Category | Settings | Consequence |
| --- | --- | --- |
| Enablement | `opcache.enable`, `opcache.enable_cli` | Web and CLI are separate decisions |
| Memory | `opcache.memory_consumption` | Too small causes misses or eviction |
| File count | `opcache.max_accelerated_files` | Too small excludes scripts |
| Validation | `opcache.validate_timestamps`, `opcache.revalidate_freq` | Checks source changes at a cost |
| Interned strings | `opcache.interned_strings_buffer` | Shared string storage |
| Preloading | `opcache.preload`, `opcache.preload_user` | Loads code at startup |
| JIT | `opcache.jit`, `opcache.jit_buffer_size` | Native code generation |

Do not copy defaults from a blog post. Read `php -i` and the manual for the
installed PHP version. A production image with immutable releases often
disables timestamp validation and reloads FPM on deploy; a development machine
should do the opposite so edits take effect.

### JIT is not a general speed switch

OPcache JIT compiles hot opcodes to native code. The JIT implementation is part
of OPcache and uses an intermediate representation before generating machine
code. It is most relevant to CPU-bound PHP code; a request dominated by
database, network or filesystem I/O will not become faster because the
interpreter is skipped.

JIT also interacts with the deployment model:

- Generated code occupies a separate buffer.
- A process restart discards the generated code and warms it again.
- JIT settings and defaults change across PHP versions.
- Not every opcode or control-flow shape is profitable to compile.
- A JIT bug can be a correctness issue, not only a performance issue.

Measure a real workload with and without JIT. Do not enable it because it sounds
faster.

### FPM workers and request isolation

PHP-FPM maintains a pool of worker processes. Each worker handles one request at
a time. `pm.max_children` bounds concurrency; `pm.max_requests` recycles a worker
after a number of requests. The worker count must fit memory and the database's
connection capacity, not just CPU count.

A worker is not a fresh process for every request. Static variables, persistent
database connections, OPcache and extension state can survive. A request that
leaves a transaction open, a global lock held or a static cache unbounded can
poison the next request in the same worker.

## Working knowledge

### Discover the actual configuration

```bash
php -v
php -m
php -i | grep -E 'opcache|JIT|memory_limit|realpath_cache'
php-fpm -t
php-fpm -tt 2>&1 | head
```

The exact output depends on the SAPI, installed extensions and pool
configuration. `php -i` from the CLI does not necessarily show the FPM pool's
settings; inspect the FPM configuration and the effective values in the running
pool.

### Inspect OPcache

```bash
php -d opcache.enable_cli=1 -r 'var_dump(opcache_get_status(false));'
php -d opcache.enable_cli=1 -r 'print_r(opcache_get_configuration());'
```

`opcache_get_status(false)` avoids returning the full script list. Use the
status to check whether the cache is enabled, how much memory is used, whether
the cache is full, and whether the expected scripts are cached. The exact keys
are version-sensitive; inspect the array rather than depending on a fixed shape.

Useful operations:

```php
opcache_invalidate('/srv/app/public/index.php', true);
opcache_reset();
opcache_compile_file('/srv/app/src/bootstrap.php');
```

`opcache_invalidate` is for a targeted change. `opcache_reset` clears the whole
cache and should be rare. `opcache_compile_file` can warm a file, but it does not
execute the application or prove that the file is reachable.

### Deploy with immutable releases

A reliable pattern is:

```text
/srv/app/releases/2026-12-13-a/
/srv/app/releases/2026-12-13-b/
/srv/app/current -> releases/2026-12-13-b
```

1. Build dependencies with `composer install --no-dev` and an optimized
   autoloader.
2. Switch the symlink atomically.
3. Reload or restart FPM so OPcache and preloaded code use the new release.
4. Keep the previous release until health checks pass.

If `opcache.validate_timestamps=0`, editing a file in place does not refresh the
cache. An atomic release plus FPM reload avoids a half-old, half-new code view.

### Preloading

`opcache.preload` loads a PHP file at startup; that file can require or compile
other files. Preloading moves compilation cost out of requests, but it also:

- Increases shared memory use.
- Couples the preloaded code to the FPM master's startup.
- Requires a restart to change.
- Can fail the pool if a preloaded file is missing or incompatible.

Preload a stable framework or class map, not application code that changes on
every request. Measure memory and startup before expanding the preload set.

### Long-running workers

Queue workers, Octane, Swoole and RoadRunner keep a process alive across jobs or
requests. They do not get a fresh request scope automatically. Before using one:

- Reset request-bound services and static caches between jobs.
- Close or validate stale database connections.
- Bound memory and restart the worker on a known limit.
- Make jobs idempotent because delivery can repeat.
- Do not assume OPcache invalidation resets in-memory application state.

A long-running worker turns request-scoped assumptions into leaks. Audit
singletons, globals and static properties before moving a framework to a
persistent runtime.

## Testing and debugging

- Run the tests with the same PHP version and extensions as production.
- Test the FPM pool with the actual web server, socket and timeout settings.
- Check `php -l` on changed files and the framework's route/config cache.
- Compare `opcache_get_status` before and after a deploy.
- Exercise a request that touches the database, a file upload and a failed job.
- Reproduce stale-code bugs by editing a file with timestamp validation off.
- For a 502/504, inspect the web server, FPM pool and application logs together.
- Use Xdebug or a profiler only in a controlled environment; it changes timing
  and memory use.

```bash
composer install --no-dev --prefer-dist --optimize-autoloader
php -l public/index.php
php -d opcache.enable_cli=1 -r 'var_dump(opcache_get_status(false)["opcache_enabled"]);'
```

No PHP request or FPM pool was executed for this page. Treat the commands as
procedures to run on the target.

## Security

- Keep `phpinfo()`, `composer.json`, `.env`, `.git` and upload directories out
  of the web root.
- OPcache shared memory contains compiled code and interned strings. Protect the
  service account and do not expose status endpoints publicly.
- Preloaded files execute at FPM startup. Treat the preload list as code
  execution and review it with the release.
- `opcache.validate_timestamps=0` is safe only with an atomic deploy and a
  deliberate FPM reload. Otherwise an attacker who can write a file may have
  that code cached or executed.
- A PHP extension runs in the worker process with native privileges. Validate
  inputs at the extension boundary and keep the extension patched.
- JIT generates executable code. Do not disable OS memory protections to make a
  JIT work; fix the platform configuration.
- Use prepared statements, contextual output escaping, secure session settings
  and an explicit upload policy. The engine does not make application data
  trusted.

## Performance

Measure the request path before changing engine settings.

- OPcache removes parse and compile cost. Check hit rate and cache fullness
  before increasing memory.
- A full cache or too few accelerated files causes misses that look like
  intermittent slowness.
- Preloading reduces bootstrap cost but increases shared memory and startup
  coupling.
- JIT helps CPU-bound code; it does not fix slow SQL, N+1 queries or network
  waits.
- FPM capacity is bounded by memory per worker and database connections. More
  workers can make the database slower.
- `realpath_cache_size` and `realpath_cache_ttl` affect filesystem lookups in
  large frameworks; measure before tuning.
- A long-running worker needs its own memory and GC measurements.

There is no universal OPcache or JIT configuration. Record the PHP version,
SAPI, code path, workload and before/after measurement.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Old code still runs after deploy | OPcache timestamp validation disabled or FPM not reloaded | Use atomic releases and reload FPM; invalidate only for targeted changes |
| Cache full or hit rate falls | `memory_consumption` or `max_accelerated_files` too small | Measure script count and memory; size with headroom |
| 502 from the web server | FPM down, wrong socket or pool exhausted | Check FPM service, socket and pool logs; fix capacity |
| 504 at the gateway | Request exceeded upstream timeout | Move work to a queue; fix slow dependency; align timeouts |
| JIT enabled but no speedup | Workload is I/O-bound or JIT is not warming | Measure CPU-bound paths; disable JIT if it does not help |
| Worker memory grows across jobs | Static cache, global state or extension leak | Bound caches, reset state, restart workers; find the retention |
| Preload fails at startup | Missing file or incompatible code | Fix the preload list; test in staging; reload FPM |
| Request sees another request's data | Persistent runtime with shared mutable state | Reset request scope; remove globals and static caches |

## Verification

This page is documentation-only. No PHP request, FPM pool, OPcache instance or
JIT build was exercised for this batch. To verify a deployment:

1. Record the PHP version, SAPI, extensions and effective OPcache/FPM config.
2. Build the release with Composer and run the test suite.
3. Serve it through the real web server and pool.
4. Exercise a database request, an upload, a session login and a failed job.
5. Check OPcache status, hit rate, memory and restart behaviour.
6. Compare a CPU-bound endpoint with JIT off and on, using the same workload.
7. Confirm the deployed release is the code the worker executes.

A clean `php -l` and a warm CLI cache do not prove that the FPM workers serve the
new release.

## Sources

- PHP manual: <https://www.php.net/manual/en/>
- PHP internals high-level overview: <https://php.github.io/php-src/introduction/high-level-overview.html>
- Zend engine README: <https://github.com/php/php-src/blob/master/Zend/README.md>
- OPcache manual: <https://www.php.net/manual/en/book.opcache.php>
- OPcache configuration: <https://www.php.net/manual/en/opcache.configuration.php>
- PHP JIT RFC: <https://wiki.php.net/rfc/jit>
- OPcache JIT implementation notes: <https://github.com/php/php-src/blob/master/ext/opcache/jit/README.md>

## Related

- `references/languages/php/php.md` — request lifecycle, Composer, frameworks,
  security, testing and deployment.
- `references/languages/families/php-ruby.md` — shared PHP/Ruby process model
  and Linux deployment.
- `references/application-types/web/backend.md` — API design, authentication,
  sessions, rate limits and service operations.
- `references/engineering/performance/advanced-performance.md` — profiling,
  measurement and regression discipline.
