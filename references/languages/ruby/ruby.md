---
title: "Ruby: object model, Bundler and Rails delivery"
topic: "languages/ruby/ruby"
scope: "Ruby object model, Bundler, Rails structure, concurrency, native extensions, packaging and deployment"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.ruby-lang.org/en/documentation/
  - https://guides.rubyonrails.org/
  - https://bundler.io/docs.html
  - https://docs.ruby-lang.org/en/master/
related:
  - references/languages/families/php-ruby.md
  - references/application-types/web/backend.md
  - references/engineering/deployment/packaging-and-updates.md
---

# Ruby

Ruby is a dynamic, object-oriented language built around message passing, open classes and expressive libraries. Rails
turns that flexibility into a convention-driven web framework with a mature migration, job and deployment ecosystem. The
language is pleasant to extend and dangerous to extend carelessly: monkey patches, mutable global state and implicit
method lookup can make a large codebase hard to reason about. This page covers the object model, Bundler, Rails
delivery, concurrency and native extensions. Shared PHP/Ruby process and Linux deployment basics are in
`references/languages/families/php-ruby.md`.

## When to use this page

- Debugging method lookup, `method_missing`, module inclusion or a monkey patch.
- Resolving a Bundler conflict or making a Gemfile.lock reproducible in CI.
- Deciding between Puma threads, processes, fibers or a background job system.
- Reviewing a Rails app for callback, N+1 or mass-assignment problems.
- Building or packaging a gem with a native extension.
- For generic backend concerns, read
  `references/application-types/web/backend.md`.

## The model

### Everything is an object, and lookup is dynamic

In Ruby, classes are objects, methods are messages, and almost everything can be reopened. A method call searches the
receiver's singleton class, its class, any included modules (in reverse inclusion order), then superclass ancestors. A
module included later sits closer in the chain than one included earlier. This is why include order matters and why a
monkey patch can silently override framework behaviour.

`method_missing` and `respond_to_missing?` allow dynamic APIs, but they also break static analysis, documentation and
error messages. Use them at a narrow boundary, and always implement `respond_to_missing?` so reflection and framework
checks agree.

### Blocks, procs and lambdas

A block is a closure passed to a method. A `Proc` is a callable object with non-lambda semantics (arity is lenient,
`return` returns from the enclosing method). A lambda has strict arity and its own return scope. Use `yield` for the
common block protocol, `&block` when you need to store or forward it, and a lambda when the callable must behave like a
method.

### Concurrency is not parallelism by default

MRI (the standard implementation) has a global VM lock: only one thread executes Ruby bytecode at a time. Threads still
help with I/O because a blocking call releases the GVL. CPU-bound Ruby does not scale across cores in one process; use
processes (Puma workers,job workers) or a native/FFI extension that releases the GVL. Fibers are cooperative: the
scheduler switches only at yield points, and a fiber that blocks without yielding stalls its thread.

JRuby and TruffleRuby have different concurrency models. Do not assume MRI's GVL behaviour when deploying another
implementation.

## Working knowledge

### Project layout

```text
Gemfile
Gemfile.lock
app/
  controllers/
  models/
  services/
  jobs/
config/
db/migrate/
spec/
  models/
  requests/
```

For a non-Rails library:

```text
acme.gemspec
Gemfile
lib/acme.rb
lib/acme/order.rb
spec/acme/order_spec.rb
```

### Bundler and dependency resolution

```bash
bundle install
bundle update --conservative <gem>
bundle exec ruby -v
bundle exec rspec
bundle exec rake
bundle outdated
bundle audit check --update
```

Commit `Gemfile.lock` for applications. Use `bundle exec` so commands run with the locked versions, not a globally
installed gem. `bundle update` without a gem name can move the entire graph; prefer a targeted, conservative update with
a test run and a changelog review.

Native extensions compile C code during `bundle install`. A missing compiler, headers or system library produces a build
failure that is environment-specific. Record the system packages in the project's setup documentation and CI image. Do
not vendor a precompiled binary for one platform and assume it works on another.

### Rails structure that survives

Rails is MVC plus a large set of conventions. The default structure is a good start; it becomes a problem when
controllers, models and callbacks accumulate business rules.

- **Controllers** parse parameters, authorize, call one application service and
  render a response. Keep them thin.
- **Models** own persistence and local invariants. Do not put email delivery,
  HTTP calls or PDF generation in an ActiveRecord callback.
- **Service objects** coordinate a use case across models and external systems.
- **Query objects** encapsulate complex reads; do not hide every query in a
  scope.
- **Jobs** perform asynchronous side effects and must be idempotent.
- **Policies** own authorization decisions; do not scatter role checks through
  views and controllers.

ActiveRecord callbacks are convenient and easy to misfire. A `after_save` that sends email runs inside the save path,
may run in tests, and can fire again on retry. Prefer an explicit service or an outbox/event after the transaction
commits.

### Transactions and N+1 queries

```ruby
Order.transaction do
  order = Order.create!(customer: customer)
  Inventory.reserve!(order)
end
```

A transaction does not cover external HTTP calls, email or file writes. Keep transactions short, and publish side
effects after commit. For reads, use `includes`/`preload` deliberately and inspect the generated SQL; `includes` can
choose a join or a separate query depending on the association and conditions. Use `strict_loading` or a query-count
test to catch N+1 regressions.

### Concurrency and background work

Puma runs multiple threads per worker process. A typical deployment uses several processes and several threads per
process, bounded by memory and database connections. A job backend (Sidekiq, Solid Queue, GoodJob or another) runs
separate processes; those processes consume memory and connections too.

- Do not share mutable global state across threads without synchronization.
- Do not hold a database connection while waiting on a slow external service.
- Set pool size to match the number of threads and processes, and the database's
  connection limit.
- Make jobs idempotent. A retry can run after the side effect succeeded.
- Use a unique job key for operations that must not duplicate.
- Set a job timeout shorter than the orchestrator's termination grace period.
- For CPU-bound work, use processes or a native extension; more MRI threads will
  not use more cores.

### Native extensions and FFI

A Ruby gem can ship a C extension (`extconf.rb`, `ext/`) or use FFI to call a shared library. Native code is appropriate
for codecs, parsers, numerical work and existing C libraries. It is not a shortcut around a design problem.

- Keep the native boundary small and validate every pointer and length.
- Release the GVL only around long-running native work that does not touch Ruby
  objects.
- Define ownership: who frees the buffer, and what happens if Ruby raises during
  the call.
- Build and test on every target platform; a source gem is not a portable binary.
- Pin the ABI expectations of the linked library and document the system
  dependency.

## Testing and debugging

- RSpec or Minitest according to the project; do not mix both for new tests.
- Test request flows with integration tests, not only model unit tests.
- Use a real database for constraints and transaction behaviour.
- Use `DatabaseCleaner` or transactional tests consistently; mixing strategies
  creates order-dependent failures.
- Test jobs by executing them, including a duplicate delivery.
- For a flaky test, capture the seed and run it repeatedly before changing the
  code.
- Use `binding.irb` or a debugger in development; do not leave it in committed
  code.

```bash
bundle exec rspec
bundle exec rspec spec/models/order_spec.rb
bundle exec rake db:migrate
bin/rails console
```

For a production hang, use the application server's supported thread-dump command or a profiler, inspect the database
locks, and check the job queue. A GVL-bound CPU loop looks different from a blocked I/O
thread; measure before increasing concurrency.

## Security

- **Mass assignment.** Use strong parameters or explicit DTOs; never pass a
  request hash directly to `create`/`update`.
- **SQL injection.** Use parameterised queries; do not interpolate into
  `where`, `order` or `select`. Column and direction must be allow-listed.
- **XSS.** Rails escapes ERB output by default; `html_safe` and `raw` opt out.
  Sanitize user HTML with an allow-list.
- **Deserialization.** Do not `Marshal.load` untrusted data. Prefer JSON and
  validate it.
- **Secrets.** Use Rails credentials or an external secret manager; do not
  commit `master.key` or `.env`.
- **Sessions.** Use a server-side store or a signed/encrypted cookie with a
  rotated secret; set `Secure`, `HttpOnly` and `SameSite`.
- **Authorization.** Authenticate the user and authorize the specific record.
  A signed-in user is not automatically allowed to read another tenant's row.

## Performance

Measure with a production-like database and a warm process. The usual wins are query count, indexes, N+1 removal,
caching with correct invalidation, and moving slow external calls out of the request. Rails boot time matters for CLI
and serverless; a long-running server amortises it. Object allocation matters in hot paths; avoid building large
intermediate arrays and strings. Use a profiler (stackprof, Vernier or the project's APM) rather than guessing.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `undefined method` after adding a module | Include order or wrong namespace | Inspect `ancestors`; include the module at the correct level |
| `Bundle` works locally, CI fails | Missing native build deps or platform mismatch | Install headers/compiler; document platform-specific gems |
| Memory grows in Puma workers | Unbounded cache, retained objects or native leak | Profile retained objects; bound caches; recycle workers as a mitigation |

## Verification

This page is documentation-only. No Ruby code was executed for this batch. To verify, run `bundle install`, the test
suite and the migration on a clean database, then boot the server with the production process model. Exercise a DB
request, a duplicate job and a session login; check N+1 queries, pool saturation, and that the revision and lockfile match.

## Sources

- Ruby documentation: <https://www.ruby-lang.org/en/documentation/>
- Ruby core API: <https://docs.ruby-lang.org/en/master/>
- Rails guides: <https://guides.rubyonrails.org/>
- Bundler documentation: <https://bundler.io/docs.html>

## Related

- `references/languages/families/php-ruby.md` — shared PHP/Ruby web deployment,
  process model and Linux packaging basics.
- `references/application-types/web/backend.md` — backend architecture,
  authentication, API contracts and operations.
- `references/engineering/deployment/packaging-and-updates.md` — release
  packaging, versioning and update strategy around the Ruby artifact.
