---
title: "Elixir: BEAM processes, OTP and Phoenix delivery"
topic: "languages/elixir/elixir"
scope: "Elixir processes, supervision, OTP, Mix, Phoenix, releases and observability"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://elixir-lang.org/docs.html
  - https://hexdocs.pm/elixir/GenServer.html
  - https://hexdocs.pm/mix/Mix.Tasks.Release.html
  - https://hexdocs.pm/phoenix/overview.html
related:
  - references/languages/families/functional.md
  - references/application-types/web/backend.md
  - references/application-types/backend-services/distributed-systems.md
---

# Elixir: BEAM processes, OTP and Phoenix delivery

Elixir is a dynamic, functional language on the BEAM virtual machine. Its
practical advantage is not a clever type system or raw single-core speed; it is
a programming model in which failure, concurrency and long-running state have
first-class runtime support. Processes are cheap and isolated, supervision trees
define restart policy, and OTP supplies the behaviours that most services
reimplement badly. Phoenix adds a web stack, but OTP is the architecture.

This page covers the language and runtime decisions that matter for a
production service. The BEAM comparison with Erlang, Haskell and other
functional languages is in `references/languages/families/functional.md`.
Backend framing is in `references/application-types/web/backend.md`, and
distributed-system failure semantics are in
`references/application-types/backend-services/distributed-systems.md`.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- You are starting an Elixir service and need to choose the supervision tree,
  process boundaries and application configuration before writing endpoints.
- A GenServer has a growing mailbox, a blocking callback or a restart loop that
  takes the service down.
- You need to package a Mix application as a release and run it without Mix,
  source code or a build toolchain on the target.
- A Phoenix application needs a clear split between web processes, domain
  processes and background jobs.
- You are reviewing an Elixir change for process leaks, unbounded concurrency,
  secret exposure or unsafe distribution.

## The model

### Processes are the unit of isolation

A BEAM process is not an OS thread. It has a private heap, a mailbox, a
reduction budget and a scheduler slot. Creating one is cheap enough that
per-connection and per-entity processes are normal. Processes share nothing
except immutable terms and explicit ETS tables. Communication copies a message
into the receiver's mailbox.

```elixir
defmodule Counter do
  use GenServer

  def start_link(initial), do: GenServer.start_link(__MODULE__, initial)
  def increment(pid), do: GenServer.cast(pid, :increment)
  def value(pid), do: GenServer.call(pid, :value)

  @impl true
  def init(initial), do: {:ok, initial}

  @impl true
  def handle_cast(:increment, count), do: {:noreply, count + 1}

  @impl true
  def handle_call(:value, _from, count), do: {:reply, count, count}
end
```

The process boundary is also the failure boundary. An unhandled exception in a
process kills that process, not the VM. A supervisor observes the exit and
applies its restart strategy. "Let it crash" is safe only when the process has
a supervisor, a bounded restart policy and a caller that can tolerate the
temporary loss of that process.

### Supervision trees are the architecture

A supervisor starts children in order, monitors them and restarts them
according to `:one_for_one`, `:rest_for_one` or `:one_for_all`. Restart
intensity and period bound the damage: too many restarts in a short window make
the supervisor give up and terminate its own subtree.

```elixir
children = [
  {Counter, 0},
  {Registry, keys: :unique, name: MyApp.Registry},
  {Task.Supervisor, name: MyApp.TaskSupervisor}
]

{:ok, _sup} = Supervisor.start_link(children,
  strategy: :one_for_one,
  max_restarts: 5,
  max_seconds: 10
)
```

Draw the tree before writing modules. Which process owns the database
connection? Which owns a websocket? Which owns a cache? A process that owns
state should have one clear writer. A process that performs a slow external
call should not be the same process that serializes all requests for an entity.

### GenServer callbacks and backpressure

`handle_call` is synchronous from the caller's perspective; `handle_cast` is
asynchronous; `handle_continue` runs after `init/1` returns and is useful for
non-blocking startup work. A callback must not block the scheduler for a long
time. A `GenServer.call` has a timeout; a caller that times out may still leave
the request in the server's mailbox, so retries can duplicate work.

Use `Task.Supervisor` for bounded concurrent work rather than spawning an
unbounded process per request. Use `Task.async_stream` with `max_concurrency`
and a timeout when processing a collection. Use a pool such as `Finch` for HTTP
connection reuse rather than opening a socket per call.

### Immutability, pattern matching and errors

Elixir data is immutable. "Updating" a map returns a new map; persistent data
structures make this cheaper than copying the whole value. Pattern matching is
used for destructuring and control flow, and function clauses dispatch on
shape and guards.

```elixir
defmodule Ports do
  def parse(raw) when is_binary(raw) do
    case Integer.parse(raw) do
      {port, ""} when port in 1..65_535 -> {:ok, port}
      _ -> {:error, :invalid_port}
    end
  end

  def parse(_), do: {:error, :not_a_string}
end
```

Use tagged tuples for expected failure (`{:ok, value}` / `{:error, reason}`) and
let unexpected exceptions crash the process. Do not rescue every exception at
the top of a GenServer; that hides programming errors and prevents supervision
from doing its job. Rescue only where the failure is expected and the process
can continue with a defined state.

## Working knowledge

### Mix project shape

`mix new` creates a library or an application; `--sup` adds an application
supervisor. A typical service separates web, domain, data and release
configuration.

```text
my_app/
  config/config.exs
  config/runtime.exs
  lib/my_app/application.ex
  lib/my_app/domain/
  lib/my_app_web/
  priv/repo/migrations/
  test/
  mix.exs
  mix.lock
```

```bash
mix new my_app --sup
mix deps.get
mix compile --warnings-as-errors
mix format --check-formatted
mix test
mix ecto.create
mix ecto.migrate
```

`mix.lock` belongs in version control for an application. Dependency versions
in `mix.exs` are constraints; the lockfile records the resolved graph. Review a
lockfile diff for new transitive packages and unexpected source changes.

### Configuration and releases

`config/config.exs` is evaluated at build time. `config/runtime.exs` is
evaluated when the release boots and is the right place for environment-
dependent values such as database URLs, listen addresses and secrets. Do not
bake a production password into a compile-time config file.

```elixir
# config/runtime.exs
import Config

if config_env() == :prod do
  config :my_app, MyApp.Repo,
    url: System.fetch_env!("DATABASE_URL"),
    pool_size: String.to_integer(System.get_env("POOL_SIZE", "10"))

  config :my_app, MyAppWeb.Endpoint,
    http: [port: String.to_integer(System.get_env("PORT", "4000"))],
    secret_key_base: System.fetch_env!("SECRET_KEY_BASE")
end
```

`System.fetch_env!/1` fails at boot when a required value is missing. That is
better than starting with `nil` and failing on the first request. Keep secrets
out of `config/config.exs`, logs and release tarballs.

`mix release` produces a self-contained directory with the BEAM, your
applications and a boot script. The target does not need Mix or Elixir
installed. Run the release in the foreground during a deployment check, then
under systemd or a container as a non-root user.

```bash
MIX_ENV=prod mix release
_build/prod/rel/my_app/bin/my_app start
_build/prod/rel/my_app/bin/my_app remote
```

A release uses a release cookie for distribution. Treat the cookie as a
credential: set it from a secret store, restrict network access to the
distribution ports, and do not enable distribution when the application does
not need it.

### Phoenix request path

Phoenix separates endpoints, routers, controllers, contexts and views or
components. A request passes through the endpoint, plug pipeline, router,
controller/context and response. LiveView adds a stateful websocket process per
connected client; that process is a real BEAM process with its own mailbox and
must be designed accordingly.

Keep domain logic out of controllers. A controller should authenticate,
validate parameters, call a context function and render a result. A context
owns the business transaction and the Repo calls. This makes the domain
testable without HTTP and prevents the web layer from becoming the schema.

Phoenix provides CSRF protection for browser forms, parameter parsing limits,
session cookies and security headers through plugs. Verify the generated
configuration rather than assuming every protection is enabled. For APIs,
choose token or session authentication deliberately; do not copy browser
session settings into a machine-to-machine API.

### Observability and operations

At minimum, expose:

- VM liveness and readiness that do not depend on a saturated dependency.
- Scheduler utilisation, run queue length and process count.
- Mailbox length for critical GenServers.
- Ecto query time, pool checkout time and queue depth.
- HTTP latency and error rate by route.
- Background job queue depth, retries and dead letters.

`:telemetry` events are the standard instrumentation boundary for libraries.
Emit measurements with bounded metadata; do not put user identifiers or raw
payloads in metric labels. `Logger` metadata can carry request IDs, but it must
not carry secrets.

```elixir
start = System.monotonic_time()
:telemetry.execute(
  [:my_app, :request, :stop],
  %{duration: System.monotonic_time() - start},
  %{route: route, status: status}
)
```

For a live node, `:observer.start()` and `:erlang.process_info(pid,
:message_queue_len)` are development diagnostics. Do not expose a remote shell
or EPMD to an untrusted network.

## Testing and debugging

ExUnit is the standard test framework. Tests can run asynchronously when they
do not share global state. Use `start_supervised!/1` so the test owns the
process lifecycle and cleans it up even when an assertion fails.

```elixir
defmodule CounterTest do
  use ExUnit.Case, async: true

  test "increments independently" do
    pid = start_supervised!({Counter, 0})
    Counter.increment(pid)
    assert Counter.value(pid) == 1
  end
end
```

Test the supervision behaviour, not only the happy path: kill a child and
assert that it restarts; make a dependency fail and assert that the caller gets
a bounded error; fill a queue and assert that backpressure or rejection happens.
For database code, use the Ecto SQL sandbox and test the transaction boundary,
not only the returned struct.

```bash
mix test
mix test --trace
mix test test/my_app/counter_test.exs:12
mix credo --strict
mix dialyzer
```

Credo and Dialyzer are optional dependencies; their presence and configuration
belong to the project. A clean compile is not a runtime test, and a passing
unit test does not prove that a release boots with production configuration.

## Security

- Validate all external parameters with changesets or an explicit parser. Do
  not pass maps directly from `params` into a context function.
- Use parameterized Ecto queries. Do not interpolate user input into `where`
  fragments or raw SQL.
- Keep `SECRET_KEY_BASE`, database passwords and release cookies out of source
  and logs. Rotate a secret by deploying both values during an overlap window,
  then removing the old one.
- Set request body limits and timeouts. A Phoenix endpoint that accepts an
  unbounded upload can exhaust memory before your application sees the request.
- Protect the distribution cookie and EPMD. A node with distribution enabled
  and a weak cookie is a remote-code-execution surface.
- Treat LiveView events as untrusted input. Authorize every event against the
  current user and the resource, not only at mount time.
- Keep NIFs small and trusted. A segfault in a NIF takes down the entire VM, not
  just one process.

## Performance

BEAM performance is usually a question of process design, message volume and
memory, not micro-optimizing a function. Start with measurements:

```elixir
:erlang.system_info(:schedulers_online)
:erlang.system_info(:process_count)
:erlang.memory(:total)
```

- Avoid unbounded process creation per request. Use a supervised pool or
  `Task.async_stream` with `max_concurrency`.
- Keep messages small. Large binaries are reference-counted above a threshold,
  but a sub-binary can retain the parent binary; copy the slice when it must
  outlive the original.
- Use ETS for shared read-heavy state, with a clear owner and access policy. ETS
  is not a database and does not survive a node restart unless you persist it.
- Do not perform blocking I/O in a GenServer that serializes a hot path. Move it
  to a Task or a separate process and keep the GenServer's state transition
  small.
- Measure scheduler utilization and run-queue length under load. A CPU-bound
  NIF or a busy loop can starve every process on a scheduler.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Memory grows while CPU is flat | A GenServer mailbox or ETS table is growing without a bound | Add a queue limit, reject or shed load, and monitor `message_queue_len` |
| Supervisor gives up and the application stops | Restart intensity exceeded by a persistent failure | Fix the root cause; use a backoff or a circuit breaker, not an infinite restart loop |
| Release boots with `nil` configuration | A required environment variable was read at runtime but not set | Use `System.fetch_env!/1` and fail at boot with a clear message |
| Works in `mix phx.server`, fails in a release | Compile-time config or a missing runtime config file | Move environment-dependent values to `config/runtime.exs` and test the release |
| Requests time out but the server is alive | Pool exhaustion, a blocked GenServer or a slow dependency | Inspect pool checkout time, mailbox length and downstream latency |
| Duplicate side effects after a timeout | The caller retried while the original request was still queued | Use idempotency keys and a bounded retry policy; do not assume `GenServer.call` cancels the work |
| Distribution is reachable from an untrusted network | EPMD and the release cookie were exposed | Disable distribution or firewall it; rotate the cookie and restrict node names |
| LiveView update is slow for many clients | Expensive work runs in each LiveView process | Move shared work to a bounded process or cache; send only the diff each client needs |

## Verification

This batch is documentation-only. No Elixir code on this page was compiled or
executed, and no latency or throughput number was measured. Run the following
against the Elixir/OTP version and deployment target you actually use:

```bash
elixir --version
mix deps.get
mix compile --warnings-as-errors
mix format --check-formatted
mix test
MIX_ENV=prod mix release
_build/prod/rel/my_app/bin/my_app start
```

Then exercise the failure paths: kill a supervised child and confirm it
restarts; stop a dependency and confirm the health check fails without a restart
loop; start the release with a missing required environment variable and confirm
it exits with a useful error. A successful `mix test` does not prove release
boot, Phoenix endpoint behaviour or distribution security.

## Sources

- Elixir documentation: <https://elixir-lang.org/docs.html>
- `GenServer`: <https://hexdocs.pm/elixir/GenServer.html>
- Mix releases: <https://hexdocs.pm/mix/Mix.Tasks.Release.html>
- Phoenix overview: <https://hexdocs.pm/phoenix/overview.html>

## Related

- `references/languages/families/functional.md` — Elixir and Erlang in the
  wider functional family, including the BEAM runtime model.
- `references/application-types/web/backend.md` — backend structure, auth,
  sessions and deployment across ecosystems.
- `references/application-types/backend-services/distributed-systems.md` —
  retries, idempotency, consensus and partition behaviour.
