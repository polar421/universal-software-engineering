---
title: "PHP and Ruby: web languages, packaging and deployment"
topic: "languages/families/php-ruby"
scope: "How modern PHP and Ruby projects are built, tested, served and deployed on Linux and Windows"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://www.php.net/manual/en/
  - https://getcomposer.org/doc/
  - https://laravel.com/docs
  - https://symfony.com/doc/current/
  - https://www.php.net/manual/en/install.fpm.php
  - https://www.ruby-lang.org/en/documentation/
  - https://bundler.io/docs.html
  - https://guides.rubyonrails.org/
  - https://rspec.info/documentation/
  - https://github.com/sidekiq/sidekiq/wiki
  - https://puma.io/
related:
  - references/languages/python/python.md
  - references/application-types/web/backend.md
  - references/application-types/web/frameworks.md
  - references/engineering/security/quality-security.md
---

# PHP and Ruby

PHP and Ruby both built their reputations on server-rendered web applications,
and both remain productive for that work. They differ in almost everything
else: PHP is a request-scoped language with a shared-nothing execution model,
while Ruby is a general-purpose object language whose dominant framework runs a
long-lived process. That difference drives deployment, concurrency, state and
failure behaviour, so treat "PHP or Ruby" as a question about runtime shape as
much as about syntax.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Two runtimes, two deployment shapes](#two-runtimes-two-deployment-shapes)
- [PHP: the language model](#php-the-language-model)
- [Composer and autoloading](#composer-and-autoloading)
- [Framework structure: Laravel and Symfony](#framework-structure-laravel-and-symfony)
- [Serving PHP](#serving-php)
- [Caching, OPcache and JIT](#caching-opcache-and-jit)
- [PHP quality tooling](#php-quality-tooling)
- [Ruby: language and Bundler](#ruby-language-and-bundler)
- [Rails: conventions and the parts that bite](#rails-conventions-and-the-parts-that-bite)
- [Background work and serving Ruby](#background-work-and-serving-ruby)
- [Ruby quality tooling](#ruby-quality-tooling)
- [Packaging and distribution](#packaging-and-distribution)
- [Linux and Windows notes](#linux-and-windows-notes)
- [Failure modes](#failure-modes)
- [Security notes](#security-notes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- You are starting or maintaining a Laravel, Symfony, Rails or plain PHP/Ruby
  service and need the build, serve and deploy path.
- A PHP application is slow, returns 502s, or behaves differently after a
  deploy; the cause is usually FPM, OPcache or autoloader configuration.
- A Rails process leaks memory, blocks on a slow query, or loses jobs.
- You need to package a CLI written in PHP or Ruby, or ship either runtime in a
  container.
- For language-agnostic API and framework selection, read
  `references/application-types/web/backend.md` and `references/application-types/web/frameworks.md` instead.

## Two runtimes, two deployment shapes

| Property | PHP | Ruby |
| --- | --- | --- |
| Execution unit | One request per worker process | Long-lived application process |
| In-memory state between requests | None by default | Process state persists; must be treated carefully |
| Concurrency model | Process pool (FPM), event loop extensions, or async runtimes | Threads, fibers, or multiple processes |
| Typical server | nginx or Apache in front of PHP-FPM | Puma, Unicorn, Passenger behind nginx |
| Dependency install | Composer, vendor/ committed or built | Bundler, gems installed into a path or image |
| Hot deploy | New release directory + symlink switch | Restart workers (phased restart) |
| Common failure | Pool exhaustion, OPcache stale after deploy | Memory growth, thread starvation, job backlog |

The practical consequence: PHP scaling is mostly "add workers and keep the
request cheap", Ruby scaling is mostly "control process memory and concurrency,
and keep slow work out of the request".

## PHP: the language model

Modern PHP is a typed, object-capable language, not the loose script of older
tutorials. Features that change how code should be written:

- Scalar, union and intersection type declarations on parameters, returns and
  properties. Use `declare(strict_types=1);` at the top of every file; without
  it, scalar coercion happens silently.
- Enums (`enum Status: string`) for closed sets, instead of class constants.
- `readonly` properties and readonly classes for value objects.
- Constructor property promotion to remove boilerplate.
- `match` for exhaustive expression matching; `switch` remains loose.
- Named arguments for calls with many booleans.
- Attributes for metadata that frameworks read via reflection.
- First-class callable syntax `strlen(...)` instead of string callables.

```php
<?php
declare(strict_types=1);

enum Status: string
{
    case Draft = 'draft';
    case Published = 'published';
}

final readonly class Article
{
    public function __construct(
        public string $title,
        public Status $status = Status::Draft,
    ) {}
}

$article = new Article(title: 'Deploys', status: Status::Published);
echo $article->status->value; // published
```

PHP's request lifecycle resets userland state after each request. Static
properties, globals and singletons therefore live only for that request, which
is why PHP applications rarely suffer from cross-request data races and why
in-process caches must be backed by Redis, APCu or the filesystem to survive.

## Composer and autoloading

Composer resolves dependencies and generates an autoloader. Commit
`composer.lock` for applications; libraries may omit it. The lockfile is only
as good as the platform it was generated on: `composer install` fails when the
lock contains packages incompatible with the running PHP version or missing
extensions.

```json
{
  "name": "acme/api",
  "type": "project",
  "require": {
    "php": "^8.2",
    "ext-json": "*",
    "monolog/monolog": "^3.0"
  },
  "require-dev": {
    "phpunit/phpunit": "^11.0",
    "phpstan/phpstan": "^2.0"
  },
  "autoload": {
    "psr-4": { "Acme\\Api\\": "src/" }
  },
  "autoload-dev": {
    "psr-4": { "Acme\\Api\\Tests\\": "tests/" }
  },
  "config": {
    "sort-packages": true,
    "platform": { "php": "8.3.0" }
  },
  "scripts": {
    "test": "phpunit",
    "analyse": "phpstan analyse src --level=8"
  }
}
```

Commands that matter in CI and production:

```bash
composer validate --strict
composer install --no-dev --prefer-dist --optimize-autoloader --no-interaction
composer audit                     # known advisories in installed packages
composer bump                      # raise lower bounds before a release
composer dump-autoload -o --classmap-authoritative   # production autoloader
```

`--classmap-authoritative` tells the autoloader never to hit the filesystem for
unknown classes. It is fast and correct only if the classmap is complete, so
regenerate it after adding files. `composer install` in a container must run
with the same PHP version and extensions as production, or the platform check
will reject the lock.

## Framework structure: Laravel and Symfony

Both frameworks reward convention, but their conventions differ.

| Concern | Laravel | Symfony |
| --- | --- | --- |
| Entry point | `public/index.php` | `public/index.php` |
| Routing | `routes/web.php`, `routes/api.php` | `config/routes.yaml` or attributes |
| Controllers | `app/Http/Controllers` | `src/Controller` |
| Business logic | Service classes, actions, jobs | Services in `src/`, autowired |
| Configuration | `.env` + `config/*.php` | `.env` + `config/packages/*.yaml` |
| Console | `php artisan` | `bin/console` |
| Database | Eloquent models + migrations | Doctrine entities + migrations |
| Tests | PHPUnit/Pest, `tests/Feature` | PHPUnit, `tests/` |

Laravel's Eloquent is an active-record ORM; Symfony's Doctrine is a data-mapper
ORM. The distinction matters for large domains: active record keeps queries
close to models and tends to leak persistence into business logic; data mapper
separates entities from the entity manager but adds mapping overhead and
detached-entity rules.

Useful commands:

```bash
php artisan route:list
php artisan migrate --pretend          # print SQL without applying it
php artisan db:seed --class=DemoSeeder
php artisan config:cache && php artisan route:cache && php artisan view:cache
php artisan optimize:clear             # after changing env or config locally

bin/console debug:router
bin/console doctrine:migrations:status
bin/console cache:clear
bin/console about
```

`config:cache` in Laravel freezes configuration. Any code that calls `env()`
outside `config/` will then read `null`. Read configuration through
`config('services.x')`, never directly from `env()` in application code.

## Serving PHP

Three common shapes:

| Shape | How it works | Use when |
| --- | --- | --- |
| PHP-FPM + nginx/Apache | Web server proxies to a pool of PHP workers | Standard production deployment |
| mod_php | PHP embedded in Apache | Legacy or very small deployments |
| FrankenPHP / RoadRunner / Swoole | Long-lived PHP worker, often with a Go or C server | You need worker mode, HTTP/2/3 or lower per-request overhead |

A minimal nginx location block for FPM:

```nginx
server {
    listen 80;
    server_name app.example.test;
    root /srv/app/current/public;

    index index.php;
    location / {
        try_files $uri $uri/ /index.php?$query_string;
    }

    location ~ \.php$ {
        include fastcgi_params;
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
        fastcgi_pass unix:/run/php/php-fpm.sock;
        fastcgi_read_timeout 30s;
    }

    location ~ /\.(?!well-known) { deny all; }
}
```

The socket path is distribution- and version-specific; discover it with
`php-fpm -t` (test configuration) or from the pool file.
Mixing up `root` and the `public/` subdirectory is the most common cause of a
"File not found" response from FPM while the static site works.

FPM pool sizing: each worker is a process with its own memory. Set
`pm = dynamic`, `pm.max_children` from available RAM divided by measured
per-request peak RSS, and `pm.max_requests` to recycle workers that leak. A
pool that is too small produces 502s under load; one that is too large swaps.

## Caching, OPcache and JIT

PHP compiles each file per request unless OPcache is enabled. In production,
enable it and size it above the total size of the application's PHP files:

```ini
; /etc/php/conf.d/99-opcache.ini (path is distribution-specific)
opcache.enable=1
opcache.enable_cli=0
opcache.memory_consumption=256
opcache.max_accelerated_files=20000
opcache.validate_timestamps=0
opcache.save_comments=1
opcache.jit=off
```

`validate_timestamps=0` means new code is invisible until FPM is reloaded. That
is desirable in production (no stat calls, no mixed old/new files) and wrong in
development. After a deploy, run `systemctl reload php-fpm` or send `USR2` to
the master process; a full restart drops in-flight requests.

JIT is not a general web speedup. It helps CPU-bound code with long-running
loops; typical request/response workloads are dominated by I/O and framework
overhead. Benchmark before enabling it, and remember that `opcache.jit` values
changed meaning across PHP 8.x releases — read the manual for the exact version.

## PHP quality tooling

```bash
phpunit --testsuite unit            # or vendor/bin/phpunit
phpstan analyse src --level=8       # static analysis; start lower and ratchet
psalm --show-info=false
php-cs-fixer fix --dry-run --diff
phpcs --standard=PSR12 src
php -l src/File.php                 # syntax check only
```

For debugging, Xdebug's step debugger is the interactive option; for profiling,
Xdebug's profiler or Blackfire produce callgrind or proprietary traces. Do not
leave Xdebug enabled in production: it changes performance and can expose
stack traces.

## Ruby: language and Bundler

Ruby is dynamically typed, everything is an object, and blocks are the primary
iteration construct. Gems are packaged with a gemspec; applications declare
dependencies in a `Gemfile` and resolve them into `Gemfile.lock`.

```ruby
# Gemfile
source "https://rubygems.org"

ruby ">= 3.2"

gem "rails", "~> 7.1"
gem "pg", "~> 1.5"
gem "puma", "~> 6.0"
gem "sidekiq", "~> 7.0"

group :development, :test do
  gem "rspec-rails"
  gem "rubocop", require: false
end
```

```bash
bundle config set --local path vendor/bundle
bundle install
bundle lock --add-platform x86_64-linux aarch64-linux
bundle exec rspec
bundle exec rubocop
bundle outdated
bundle audit check --update
```

`bundle lock --add-platform` matters when developers on macOS or Windows and
servers on Linux share one lockfile: native gems resolve to different platform
variants, and a missing platform is a deploy-time failure rather than a
development-time one.

A library ships a gemspec:

```ruby
# my_gem.gemspec
require_relative "lib/my_gem/version"

Gem::Specification.new do |spec|
  spec.name = "my_gem"
  spec.version = MyGem::VERSION
  spec.summary = "Does one thing"
  spec.required_ruby_version = ">= 3.2"
  spec.files = Dir["lib/**/*.rb", "README.md", "LICENSE"]
  spec.require_paths = ["lib"]
end
```

## Rails: conventions and the parts that bite

A Rails application is a set of conventions over a fixed directory layout:
`app/models`, `app/controllers`, `app/views`, `app/jobs`, `config/routes.rb`,
`db/migrate`, `spec/` or `test/`. The framework assumes plural table names,
`id` primary keys, `created_at`/`updated_at` timestamps and foreign keys named
`<model>_id`.

Commands:

```bash
bin/rails routes
bin/rails db:migrate:status
bin/rails db:migrate
bin/rails db:prepare            # create + migrate + seed if needed
bin/rails runner 'puts User.count'
bin/rails credentials:edit
```

Migration pitfalls that cause production incidents:

- **Irreversible migrations.** `change` cannot always infer `down`. Write
  `up`/`down` when dropping columns, changing types or transforming data.
- **Long locks.** Adding an index or a column with a default on a large table
  can lock writes. Use concurrent index creation and background migrations
  where the database supports them.
- **Schema and code deployed together.** Deploy code that tolerates both the old
  and new schema, migrate, then remove the old path. A migration that requires
  new code and code that requires the new schema cannot ship atomically.
- **`db:prepare` on production.** It is convenient and dangerous if it seeds or
  creates a database unexpectedly. Use explicit migrate tasks in production.

Strong parameters are not optional: `params.require(:user).permit(:name)` is the
boundary that prevents mass assignment. `permit!` disables it.

## Background work and serving Ruby

Puma runs threads inside a process; Sidekiq runs jobs in separate processes
backed by Redis. Both need explicit sizing.

```ruby
# config/puma.rb
workers Integer(ENV.fetch("WEB_CONCURRENCY", 2))
threads_count = Integer(ENV.fetch("RAILS_MAX_THREADS", 5))
threads threads_count, threads_count
preload_app!
port ENV.fetch("PORT", 3000)
environment ENV.fetch("RAILS_ENV", "development")
```

Rules that prevent most Ruby production failures:

- Database pool size must be at least `threads × workers` per process, plus
  Sidekiq concurrency. A smaller pool raises `ConnectionTimeoutError` under
  load even when the database is healthy.
- Sidekiq jobs must be idempotent. A job can run twice after a crash or a
  retry; charge twice, send twice, or delete twice is a bug.
- Do not hold large objects in class variables or constants. They survive
  requests and inflate RSS until the process is recycled.
- Set `RAILS_MAX_THREADS` deliberately; the default is not a capacity plan.

## Ruby quality tooling

```bash
bundle exec rspec spec/models --format documentation
bundle exec rubocop --parallel
bundle exec brakeman --no-pager          # Rails security static analysis
bundle exec rbspy record --pid <pid>     # sampling profiler, no restart
bundle exec derailed exec perf:mem       # memory report for Rails
```

`rbspy` and `stackprof` answer "where is the time going" without instrumenting
the application. `derailed` benchmarks boots and memory. For a leaking process,
compare RSS after N requests with a fixed request corpus, then inspect retained
object counts.

## Packaging and distribution

| Artifact | PHP | Ruby |
| --- | --- | --- |
| Application | Container image or release tarball + `vendor/` | Container image or release tarball + bundled gems |
| CLI | Phar archive, Composer global package | Gem, or `bundle exec` wrapper |
| Version pin | `composer.lock`, `platform` config | `Gemfile.lock`, `.ruby-version` |
| Native extensions | `ext-*` requirements, build tools in image | Compile at `bundle install`; cache the result |
| Windows | PHP binary + extensions; no FPM, use built-in server or FrankenPHP | RubyInstaller; native gems need DevKit |

For containers, build dependencies in one stage and copy only the runtime
artifacts into the final image. A PHP image needs the FPM binary, the app, and
the generated autoloader; a Ruby image needs the interpreter, the bundle and the
application. Neither should contain the compiler toolchain unless a runtime gem
or extension genuinely compiles at boot.

## Linux and Windows notes

**Linux.** Install PHP from the distribution or a maintained repository
(`php8.x-fpm`, `php8.x-cli`, `php8.x-mysql` on Debian/Ubuntu; `php-fpm` and
`php-*` on Fedora/Arch). Install Ruby with the distribution package, `rbenv`,
`asdf` or `mise`; avoid mixing a system Ruby with a user-installed gem path.
Service management: `systemctl reload php-fpm`, `systemctl restart puma` only
if you are not using a phased restart.

**Windows.** PHP runs as a CLI and under IIS via FastCGI; FPM is not available
natively. Use IIS FastCGI, FrankenPHP, or develop inside WSL and deploy to
Linux. RubyInstaller bundles the DevKit needed for native gems; paths with
spaces and backslashes break shell-outs, and file notification differs from
Linux, so file-watching reloaders need polling. Line endings in shell scripts,
`.env` parsers and test fixtures are a recurring source of failures — keep the
repository on LF and configure Git accordingly.

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | Distro packages or version managers (asdf/mise); PHP-FPM or Puma under systemd; native extensions compile. |
| Windows | PHP and RubyInstaller builds; native gems/extensions need DevKit/MSVC; no fork-based servers. |
| Cross-compilation | Interpreted code is portable; native extensions and executables are per-platform. |
| Packaging | Composer or gems, release tarball, container image; asset compilation for Rails. |
| Security | SQL injection, mass assignment, `eval`, secret storage, dependency audit. |
| Debugging | Xdebug or `byebug`, logs, `rails console`, OPcache preload checks. |

## Failure modes

| Symptom | Likely cause | Check and fix |
| --- | --- | --- |
| 502 Bad Gateway from nginx | FPM pool exhausted, crashed, or wrong socket | `systemctl status php-fpm`, `php-fpm -t`, pool error log; raise `pm.max_children` or fix the crash |
| "File not found" from FPM | `SCRIPT_FILENAME`/`root` mismatch, or app not under `public/` | Compare `root` with the actual front controller path |
| Old code after deploy | OPcache `validate_timestamps=0` without reload | Reload FPM as part of the deploy |
| New code half-applied | Release symlink switched while workers were mid-request | Deploy to a new directory, switch symlink, then reload |
| `env()` returns null | Configuration cached | Move reads into `config/`, clear and rebuild the cache |
| Composer install fails on platform | Lock generated with other PHP/extensions | Use `composer install` with production platform; set `config.platform` |
| Autoloader class not found in production | `--classmap-authoritative` with stale classmap | Regenerate with `composer dump-autoload -o --classmap-authoritative` |
| Rails `ConnectionTimeoutError` | DB pool smaller than threads + workers | Raise `pool`, verify with `ActiveRecord::Base.connection_pool.stat` |
| Ruby process RSS grows | Retained objects, large constants, memory fragmentation | Measure with rbspy/derailed, fix retention, add phased restart as a guard |
| Sidekiq queue grows | Worker concurrency too low, jobs slow, or a poison job retrying | Inspect retry set and queue latency; add workers, fix idempotency, move poison jobs to a dead set |

## Security notes

- Never interpolate request data into SQL. Use prepared statements; both
  Eloquent and Doctrine parameterise by default, but raw queries do not.
- Escape output by context. Blade escapes `{{ }}`; `{!! !!}` does not. ERB
  escapes only with `h` or Rails' `sanitize`; know which one you are using.
- Mass assignment: use `$fillable`/`$guarded` in Laravel and strong parameters
  in Rails. A single `permit!` or `guarded = []` can expose an admin flag.
- File uploads: validate MIME type from content, store outside the web root,
  generate names, and never execute uploaded files.
- Secrets belong in the environment or a secret manager, not in `.env` files
  committed to the repository. Both ecosystems ship `.env.example` files for a
  reason.
- Deserialization of untrusted data is dangerous in both languages. Avoid
  `unserialize()` on request data; avoid `Marshal.load` entirely.
- Dependency risk is real: run `composer audit` and `bundle audit` in CI, and
  pin the runtime version.

## Verification

```bash
php -v && php -m | sort                 # runtime and extensions actually loaded
php -l path/to/file.php                 # syntax of one file
composer validate --strict
composer audit
vendor/bin/phpunit
php-fpm -t                               # validate pool configuration
php -i | grep -E 'opcache.enable|memory_limit|upload_max_filesize'

ruby -v && bundle -v
bundle check                            # all gems installed for this lock
bundle exec rspec
bundle exec rubocop --format simple
bin/rails db:migrate:status
bin/rails runner 'puts ActiveRecord::Base.connection_pool.stat'
```

For a deployment, the verification is not "the pipeline is green": request the
health endpoint, exercise one authenticated flow, confirm the new release is
the one serving (`/health` returning a build id is the cheapest way), and check
the error rate for the first minutes. A PHP or Ruby application can boot
successfully and still fail every request because of a bad autoload path or a
missing environment variable.

## Sources

- PHP manual: language reference, FPM configuration, OPcache and security.
- Composer documentation: autoloading, platform requirements, scripts.
- Laravel and Symfony documentation: directory structure, console, caching.
- Ruby documentation and Bundler documentation: gems, lockfiles, platforms.
- Rails Guides: migrations, Active Record, background jobs, security.
- RSpec, Sidekiq and Puma documentation.

## Related

- `references/application-types/web/backend.md` — framework-agnostic request handling, auth and
  deployment concerns.
- `references/application-types/web/frameworks.md` — choosing between Laravel, Rails and other
  server frameworks.
- `references/engineering/security/quality-security.md` — injection, session and secret handling in
  depth.
- `references/languages/python/python.md` — the same deployment questions for a
  different managed runtime.
