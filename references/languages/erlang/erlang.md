---
title: "Erlang: OTP behaviours, distribution and release engineering"
topic: "languages/erlang/erlang"
scope: "Erlang processes, OTP behaviours, distribution, rebar3, releases and upgrade limits"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.erlang.org/doc/system/design_principles.html
  - https://www.erlang.org/doc/system/release_handling.html
  - https://rebar3.org/docs/
  - https://www.erlang.org/doc/
related:
  - references/languages/families/functional.md
  - references/application-types/backend-services/distributed-systems.md
  - references/engineering/operations/reliability-engineering.md
---

# Erlang: OTP behaviours, distribution and release engineering

Erlang is a concurrent, fault-tolerant language built around isolated
processes and message passing. Its standard library, OTP, turns that model into
a discipline: behaviours define the shape of servers, supervisors and
applications, and releases package a running system with a defined boot and
upgrade path. The language is small; the operational model is the difficult
part. This page focuses on the model that survives contact with production:
process ownership, supervision, distribution boundaries and release handling.

The Elixir side of the BEAM is covered in
`references/languages/families/functional.md` and the dedicated Elixir page.
Distributed-system failure semantics are in
`references/application-types/backend-services/distributed-systems.md`;
reliability practices are in
`references/engineering/operations/reliability-engineering.md`.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- You are starting an Erlang/OTP service and need to lay out applications,
  supervision trees and release configuration.
- A gen_server is a bottleneck, its mailbox grows, or a supervisor restarts a
  child until the whole subtree terminates.
- You need to decide whether to use Erlang distribution, how to secure it, and
  what happens during a network partition.
- You are preparing a release and need to know what `rebar3 release` actually
  packages and what a hot upgrade does not solve.
- You are maintaining an existing Erlang system and need a defensible path for
  dependency, OTP and release upgrades.

## The model

### Processes, links and monitors

An Erlang process is a lightweight scheduled entity with a private heap and a
mailbox. It is not an OS thread. Processes communicate by sending immutable
messages; sending is asynchronous, and the sender does not know whether the
receiver exists unless it monitors it.

```erlang
-module(counter).
-behaviour(gen_server).
-export([start_link/1, increment/1, value/1]).
-export([init/1, handle_call/3, handle_cast/2]).

start_link(Initial) ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, Initial, []).

increment(Pid) -> gen_server:cast(Pid, increment).
value(Pid) -> gen_server:call(Pid, value).

init(Initial) -> {ok, Initial}.

handle_call(value, _From, Count) -> {reply, Count, Count}.

handle_cast(increment, Count) -> {noreply, Count + 1}.
```

A link propagates exits between processes; a monitor delivers an exit message
without propagating the exit. Supervisors use links. A process that traps exits
receives `{'EXIT', Pid, Reason}` messages and must handle them explicitly.
Do not trap exits casually: it changes shutdown and supervision behaviour.

The process boundary is the failure boundary. A crash in one process does not
corrupt another process's heap. It can still exhaust shared resources such as
atoms, ETS memory, ports, file descriptors or the scheduler. "Isolated" does
not mean "free".

### OTP behaviours are contracts

OTP defines the generic parts of common process patterns:

| Behaviour | Use for | Callback module supplies |
| --- | --- | --- |
| `gen_server` | Client/server state | `init/1`, `handle_call/3`, `handle_cast/2`, optional terminate |
| `gen_statem` | Explicit state machines | State callbacks and transitions |
| `supervisor` | Restart policy | Child specifications and strategy |
| `application` | System startup/shutdown | `start/2`, `stop/1` |

The compiler checks that a module declaring `-behaviour(gen_server)` exports
the required callbacks and warns about missing ones. Use the behaviour instead
of hand-rolling a receive loop unless the protocol genuinely does not fit.

```erlang
-module(my_sup).
-behaviour(supervisor).
-export([start_link/0, init/1]).

start_link() ->
    supervisor:start_link({local, ?MODULE}, ?MODULE, []).

init([]) ->
    Children = [
        #{id => counter,
          start => {counter, start_link, [0]},
          restart => permanent,
          shutdown => 5000,
          type => worker,
          modules => [counter]}
    ],
    {ok, {#{strategy => one_for_one,
            intensity => 5,
            period => 10}, Children}}.
```

Restart intensity is a safety valve, not a recovery strategy. If a child
cannot start because a required environment variable is missing, restarting it
five times in ten seconds only delays the failure. Fail at boot with a clear
error, or make the child start in a degraded state that the health check
reports.

### Distribution is a network boundary

Erlang nodes can connect over TCP using EPMD for name discovery and a shared
cookie for authentication. Once connected, a remote node can send messages and
call functions on the other node. That is powerful and dangerous: a node with
distribution enabled is not a public API.

```erlang
%% Start nodes with distinct names:
%% erl -name a@host -setcookie "$COOKIE"
%% erl -name b@host -setcookie "$COOKIE"
net_adm:ping('b@host').
nodes().
```

A cookie is a shared secret, not a capability system. Anyone who knows it and
can reach EPMD can attempt to connect. Restrict EPMD and distribution ports to a
trusted network, use a strong cookie from a secret store, and prefer TLS
distribution where the deployment requires encryption in transit. Verify the
exact `-proto_dist` and certificate options against the OTP documentation for
the version you run; they are easy to misconfigure.

A network partition is not a process crash. Both sides may remain alive and
continue serving, while their views of global state diverge. `net_kernel`
monitors can tell you that a node disconnected, but they cannot tell you which
side is correct. Any state that requires consensus needs a consensus protocol
or an external database, not a distributed ETS table and optimism.

### Releases package a system

A release is a complete Erlang system: the runtime, the OTP applications you
selected, your applications, boot scripts and configuration. `rebar3 release`
uses relx to build it. The target machine does not need Erlang installed.

```text
my_service/
  apps/my_service/src/my_service.app.src
  apps/my_service/src/my_service_app.erl
  apps/my_service/src/my_service_sup.erl
  config/sys.config
  config/vm.args
  rebar.config
```

```bash
rebar3 new release my_service
rebar3 compile
rebar3 eunit
rebar3 ct
rebar3 release
_build/default/rel/my_service/bin/my_service foreground
```

Use `foreground` for a deployment smoke test and `console` for an interactive
shell. In production, run the release under systemd or a container as a
non-root user, with a read-only application directory where possible and a
writable directory for runtime data. Configure `-name`/`-sname`, cookie,
scheduler flags, distribution TLS and logging in `vm.args` deliberately.

Hot code upgrade is possible: `release_handler` can install a new release while
the old one runs, using `.appup` instructions and a generated relup. It is also
easy to get wrong. A hot upgrade does not fix changed supervision trees,
incompatible message formats, database migrations or native NIF changes. For
most teams, a rolling restart with drained connections and a tested rollback is
the safer default. Use hot upgrades only when the availability requirement
justifies the rehearsal cost.

## Working knowledge

### Application and supervision design

An OTP application is a unit of startup and shutdown, not necessarily a
microservice. A release can contain several applications. Keep the dependency
graph acyclic: application A may depend on B, but not both ways.

For each stateful process, write down:

- Who creates it and who supervises it?
- What is the single source of truth for its state?
- What happens when a caller times out or disconnects?
- What is the maximum mailbox or queue size?
- What is the restart policy, and what happens after intensity is exceeded?
- How is the process drained during shutdown?

A `gen_server` that serializes every request for a hot entity becomes a
throughput ceiling. Partition state by key into a pool of processes, or use ETS
for read-mostly shared state with a clear writer. Do not add a pool before you
have measured the queue and the scheduler load.

### ETS and shared memory

ETS tables are owned by a process. When the owner dies, the table is deleted
unless an heir is configured. Access is concurrent, but updates to a single key
still serialize. Options such as `read_concurrency` and `write_concurrency` can
help specific workloads; they are not universal speed settings.

```erlang
Tab = ets:new(accounts, [set, public, {read_concurrency, true}]),
ets:insert(Tab, {<<"acme">>, #{plan => pro}}),
[{_, Account}] = ets:lookup(Tab, <<"acme">>),
ets:delete(Tab, <<"acme">>).
```

Do not use ETS as durable storage. If the data must survive a node restart, it
belongs in a database or a persisted log. If the table is a cache, define an
eviction policy and a maximum size; an unbounded ETS table is a memory leak with
fast lookups.

## Testing and debugging

### Testing

EUnit covers unit tests; Common Test covers integration and system tests with
suites, configuration and setup/teardown. Property-based testing with PropEr or
QuickCheck is valuable for parsers and state machines. Test supervision
behaviour explicitly: kill a child, assert the restart, and assert that a
persistent failure terminates the subtree instead of looping forever.

```bash
rebar3 eunit
rebar3 ct
rebar3 shell
```

A unit test that calls a module directly does not exercise the release boot
file, `sys.config`, `vm.args`, distribution or shutdown. Add a release smoke
test that starts the built artifact, checks a health endpoint or a `ping`, and
stops it with the same signal production uses.

## Security

- Treat the distribution cookie as a root-equivalent secret for the cluster.
  Do not commit it, log it or pass it on a command line visible to other users.
- Restrict EPMD and distribution ports with a firewall or network policy. Do
  not expose them to the public internet.
- Prefer TLS distribution when traffic crosses an untrusted network, and verify
  the certificate and node-name checks rather than only enabling encryption.
- Do not create atoms from untrusted input. Atoms are not garbage-collected in
  the same way as ordinary terms; a stream of unique atoms can exhaust the atom
  table and kill the VM.
- Do not call `binary_to_term/1` on untrusted bytes. Decode a bounded, explicit
  format, or use the safe options and still treat the input as hostile.
- Do not build shell commands by concatenating input into `os:cmd/1`. Use a port
  with `{spawn_executable, Path}` and an argument list, and validate the
  executable path.
- Keep NIFs and ports small and trusted. A NIF crash can take down the VM; a
  port crash is a separate process but can still leak resources.
- Audit `rebar.config` and plugins. Build plugins execute code with the build
  user's privileges.

## Performance

Start with scheduler and process measurements, not micro-optimizations:

```erlang
erlang:system_info(schedulers_online).
erlang:system_info(process_count).
erlang:memory(total).
process_info(Pid, message_queue_len).
```

- Keep messages small. Large binaries are reference-counted, but sub-binaries
  can retain the parent; copy the needed slice when it must outlive the source.
- Avoid selective receive with a large mailbox. A `receive` that scans
  thousands of messages is O(n) and can starve the process.
- Use `gen_server:call` timeouts and bounded retries. A timeout does not cancel
  the server's work; design idempotent operations.
- Move long native work to a dirty NIF scheduler or a separate OS process.
  Blocking a normal scheduler thread stalls every process scheduled on it.
- Use ETS for read-heavy shared data, but measure contention and memory. A
  public table with many writers is not automatically faster than a process.
- Measure with `observer`, `msacc`, `fprof` or `eprof` where available. A
  benchmark without a workload and a baseline is not evidence.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Mailbox grows without bound | A producer outpaces a gen_server, or the server blocks on a slow call | Bound the queue, shed load, move slow work to a task or pool, monitor queue length |
| Supervisor terminates the whole subtree | Restart intensity exceeded by a persistent failure | Fix the cause; add boot-time validation; use backoff for transient dependencies |
| Release starts locally but fails on the target | Missing runtime dependency, wrong `sys.config`, cookie or `vm.args` | Test the built release in a clean environment with production-like config |
| Node cannot connect to another node | EPMD, hostname, cookie or firewall mismatch | Check node names, EPMD visibility and cookie source; do not weaken the network boundary |
| Cluster splits and both sides accept writes | Distribution partition with no consensus | Use a consensus-backed store or a single-writer design; monitor node connections |
| VM dies with atom exhaustion | Untrusted input converted to atoms | Keep atoms static; parse untrusted values as binaries |
| Hot upgrade fails halfway | Incompatible `.appup`, changed process state or NIF | Rehearse the upgrade; prefer rolling restart when the state transition is not proven |
| Memory grows in ETS | Unbounded cache or a table with no eviction | Set a size limit and eviction policy; monitor table memory |

## Verification

This batch is documentation-only. No Erlang code on this page was compiled or
executed, and no release, distribution link or benchmark was run. Verify against
the OTP and rebar3 versions you actually deploy:

```bash
erl -version
rebar3 version
rebar3 compile
rebar3 eunit
rebar3 ct
rebar3 release
_build/default/rel/my_service/bin/my_service foreground
```

Then test the release lifecycle: start it with production configuration, call a
health path, send SIGTERM and confirm graceful shutdown, restart it, and repeat
with a missing required setting. For distribution, test from a separate host
with the firewall rules you intend to ship; a successful `net_adm:ping/1` on one
machine does not prove that EPMD and the distribution ports are safely scoped.
For a hot upgrade, use a disposable environment and a rollback plan; do not
treat a generated relup as tested because it built.

## Sources

- OTP design principles: <https://www.erlang.org/doc/system/design_principles.html>
- Release handling: <https://www.erlang.org/doc/system/release_handling.html>
- rebar3 documentation: <https://rebar3.org/docs/>
- Erlang/OTP documentation: <https://www.erlang.org/doc/>

## Related

- `references/languages/families/functional.md` — Erlang and Elixir in the
  functional family, including the BEAM runtime model.
- `references/application-types/backend-services/distributed-systems.md` —
  partitions, retries, idempotency and consensus.
- `references/engineering/operations/reliability-engineering.md` — failure
  injection, recovery and rollback evidence.
