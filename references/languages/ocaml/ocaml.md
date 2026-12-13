---
title: "OCaml: modules, functors and native application engineering"
topic: "languages/ocaml/ocaml"
scope: "OCaml module design, variants, effects, opam/dune workflow, C interop and production application practice"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://ocaml.org/manual
  - https://ocaml.org/docs/modules
  - https://ocaml.org/docs/functors
  - https://opam.ocaml.org/doc/Usage.html
  - https://dune.readthedocs.io/
  - https://ocaml.org/manual/intfc.html
related:
  - references/languages/families/functional.md
  - references/languages/catalog/language-catalog.md
  - references/application-types/cli/cli-applications.md
  - references/engineering/testing/testing.md
---

# OCaml: modules, functors and native application engineering

OCaml combines a strong static type system, algebraic data types, a sophisticated
module system and native-code compilation. It is used for compilers, developer
tools, financial systems, network services and embedded language runtimes. The
module system is not decoration: signatures hide representation, functors build
parameterised components, and `.mli` files are the contract that keeps a large
codebase changeable.

This page covers the decisions that matter in a real OCaml project. The OCaml
manual owns the language definition; opam and Dune own installation and build
mechanics; the C interface chapter owns the foreign-function contract.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- Starting an OCaml CLI, service, compiler or library and choosing a project
  layout.
- A module boundary leaks representation, a functor is hard to instantiate, or a
  signature does not expose what callers need.
- You are moving between OCaml 4 and OCaml 5 effect or runtime behaviour.
- You need to call C, expose an OCaml library to another language or ship a
  native binary.
- You are reviewing a codebase for `Obj.magic`, unchecked `Marshal`, global
  mutable state or exception-driven control flow.

## The model

### Compilation units and modules

Every `.ml` file is a module; every `.mli` file is its interface. The compiler
checks the implementation against the signature. A signature can hide a type's
representation, which is how OCaml enforces abstraction without a class system.

```ocaml
(* counter.mli *)
type t

val create : unit -> t
val increment : t -> int
val value : t -> int
```

```ocaml
(* counter.ml *)
type t = { mutable count : int }

let create () = { count = 0 }
let increment t = t.count <- t.count + 1; t.count
let value t = t.count
```

The interface exposes operations, not the record. Callers cannot construct an
invalid counter or depend on its mutable field. Keep `.mli` files deliberate:
an accidental interface becomes a compatibility promise.

### Variants, records and exhaustive matching

Variant types model alternatives; records model named products. Pattern matching
must be exhaustive in a well-designed codebase. The compiler warns on a missing
case; treat a non-exhaustive match on an open or extensible type as a design
smell, not a warning to silence.

```ocaml
type payment =
  | Card of { last_four : string; expiry : string }
  | Bank of string
  | Cash

let describe = function
  | Card { last_four; expiry } -> Printf.sprintf "card %s exp %s" last_four expiry
  | Bank iban -> "bank " ^ String.sub iban (String.length iban - 4) 4
  | Cash -> "cash"
```

Use `result` for expected failures and exceptions for defects or boundary
handling.

### Functors and module signatures

A functor is a module parameterised by another module. It is the OCaml way to
build a reusable implementation over an abstract ordered type, a logger, a clock
or a storage interface.

```ocaml
module type ORDERED = sig
  type t
  val compare : t -> t -> int
end

module MakeSet (Ord : ORDERED) = struct
  type elt = Ord.t
  type t = elt list
  let empty = []
  let add x set = if List.mem x set then set else x :: set
  let mem = List.mem
end
```

Functors are generative when they create new abstract types, and applicative
when the result is shared for the same arguments. Know which behaviour the
module declaration provides before relying on type equality across two
instantiations. Prefer a small signature over a functor that exposes every
implementation detail; otherwise the parameterisation is only cosmetic.

### Mutation, GC and the runtime

OCaml values are garbage-collected. The minor collector handles young objects;
the major collector handles the long-lived heap. Mutation is normal and local,
but shared mutable state across domains or fibers needs a synchronization plan.
A record with a mutable field is not automatically thread-safe.

OCaml 5 introduced domains for shared-memory parallelism and effects for
delimited control. Domains are not lightweight threads: each domain can run
OCaml code in parallel, and mutable data shared between them needs atomics,
locks or a message boundary. Effects are a runtime mechanism for user-defined
control flow; libraries build schedulers and async runtimes on top.

```ocaml
(* Illustrative only: check the effect API for the installed OCaml line. *)
type _ Effect.t += Yield : unit Effect.t

let yield () = Effect.perform Yield
```

Do not build an application scheduler from raw effects unless the team can test
its cancellation and resource cleanup. Use a maintained runtime for production
async I/O.

### The C boundary

The C interface maps OCaml values to C and back. The hard parts are the GC
boundary, root registration, blocking sections and ownership. A C pointer held
across an allocation can move or become invalid; a callback needs a root and a
lifetime.

```c
/* header for a C function called from OCaml */
#include <caml/mlvalues.h>

value caml_acme_add(value a, value b) {
  return Val_long(Long_val(a) + Long_val(b));
}
```

On the OCaml side, declare the external and keep the stub name exact:

```ocaml
external add : int -> int -> int = "caml_acme_add"
```

This example is illustrative and was not compiled. A real binding needs the
correct includes, `external` name, linking rule, `CAMLparam`/`CAMLlocal` roots
when allocating, and a test that runs the native binary. `caml_enter_blocking_section`
is only appropriate around a call that does not touch OCaml values.

## Working knowledge

### opam and Dune project layout

```text
acme-service/
├── dune-project
├── acme-service.opam
├── bin/dune
├── bin/main.ml
├── lib/dune
├── lib/service.ml
├── lib/service.mli
├── test/dune
└── test/test_service.ml
```

A minimal `dune-project`:

```lisp
(lang dune 3.0)
(name acme_service)
```

A library stanza with a public name:

```lisp
(library
 (name acme_service)
 (public_name acme-service)
 (libraries yojson))
```

A test stanza:

```lisp
(test
 (name test_service)
 (libraries acme_service alcotest))
```

Use `opam switch` to isolate compiler versions and `opam install` to add
dependencies. `dune build`, `dune runtest`, `dune exec` and `dune utop` are the
daily commands. `dune build @all` builds every target; `dune runtest` runs the
test aliases. 
```bash
opam switch create acme 5.2.0
eval "$(opam env --switch=acme)"
opam install dune alcotest yojson
dune build
dune runtest
dune exec bin/main.exe -- --help
```


### Interfaces and dependency direction

Put domain modules in a library, keep executable code in `bin/`, and make the
dependency direction point inward. A service module should not call the CLI
parser directly. A storage module should expose domain operations, not raw SQL
rows.

Use `dune` libraries and `(private_modules ...)` to keep internal modules out
of the public package. If every module is public, a small refactor becomes an
API break for downstream users.

### Errors and resource cleanup

OCaml has exceptions and `result`. Use `Fun.protect` for cleanup, and do not
swallow an exception while leaking a file descriptor or a background task.

```ocaml
let with_input path f =
  let channel = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr channel)
    (fun () -> f channel)
```

For a service, translate domain errors once at the HTTP or CLI boundary. Do not
print an exception with its internal path or secret-bearing argument. Use a
stable error code for clients and a human message for operators.

### Services and HTTP

`Dream` and `Opium` are common HTTP libraries; `Cohttp` provides a lower-level
client/server stack. Choose one and test the actual router. A handler is not
production-ready until it has body limits, timeouts, structured logging,
authentication and graceful shutdown.

A service `main` should:

1. Parse configuration and fail with a clear message.
2. Initialise the logging and telemetry boundary.
3. Open the database or client pool.
4. Start the server on a bounded socket.
5. Install SIGTERM/SIGINT handling and stop accepting new work.
6. Drain or cancel in-flight work, close resources and exit.


### Packaging

`dune build @install` produces the installable artifacts described by the
package. `opam install .` tests the package against the switch. For a native
binary, test the artifact outside the build directory: data files, shared
libraries, runtime paths and the OCaml runtime version all matter.

Static linking is not automatic. If the product requires a self-contained
binary, verify the actual `ldd`/`otool` result and the target OS. A build that
runs in `dune exec` may still fail after installation because a plugin, data
file or shared library was not installed.

## Testing and debugging

`Alcotest` is a small, common test framework. `ppx_expect` and `ppx_inline_test`
support expect tests and inline tests when the project uses Jane Street-style
tooling. Use unit tests for pure modules, integration tests for the database and
HTTP boundary, and one end-to-end smoke test for the packaged binary.

```ocaml
open Alcotest

let test_parse_port () =
  check (result int string) "rejects zero" (Error "invalid port") (parse_port "0")

let () =
  run "acme" [ "port", [ test_case "zero" `Quick test_parse_port ] ]
```

`dune runtest` shows the test alias result. `dune build @runtest` can be used in
CI. For a failing test, run the smallest alias and keep the seed or fixture.

Debugging tools:

```bash
ocamlc -v
dune build --display=short
OCAMLRUNPARAM=b dune exec bin/main.exe
ocamlformat --check .
ocamlc -w +a -warn-error +a -c lib/service.ml
```

`OCAMLRUNPARAM=b` adds a backtrace to an uncaught exception when the binary was
compiled with debug information. 
For performance, use `perf` on Linux, `Instruments` on macOS and the runtime's
GC statistics. `memtrace` can show allocation sites. A native profiler sees the
compiled code; a bytecode run sees different behaviour.

## Security

- Never deserialize untrusted `Marshal` data. It can reconstruct closures and
  internal values; use a schema-bound format with explicit types.
- Treat `Obj.magic`, unsafe casts and hand-written C stubs as trusted-code
  boundaries. A type confusion bug can become memory corruption.
- Pin opam dependencies and review build scripts. A package can run arbitrary
  commands during installation.
- Do not log tokens, connection strings, request bodies or full exception
  arguments. Redact at the logger.
- Validate all input at the HTTP, CLI, file and database boundary. A typed
  variant is not validation if the constructor accepts an impossible value.
- Use maintained cryptography libraries and the platform RNG. Do not implement
  a protocol from primitives in application code.
- For C stubs, check every allocation and root. A missing `CAMLparam` or a stale
  pointer is a crash or a security bug, not a style issue.
- Limit request bodies, decompression ratios and archive expansion. An
  unbounded `input_all` is a memory exhaustion path.

## Performance

OCaml native code is fast and predictable, but allocation and GC still dominate
many workloads:

| Symptom | Likely cause | Check |
| --- | --- | --- |
| High minor GC | Short-lived allocations in a hot loop | Runtime GC stats; reuse buffers |
| Long major GC pauses | Large retained heap or promoted data | Heap statistics; reduce retention |
| Slow service under load | Domain-per-request or blocking I/O in a scheduler | Bounded pool; async runtime |
| Large binary | Debug info, unused libraries or static runtime | Inspect the installed artifact; strip intentionally |
| Poor parallel scaling | Shared mutable state or a global lock | Profile lock contention; partition state |
| Slow startup | Module initialisation or large data loading | Measure before serving; lazy-load optional data |

Use `Bytes`/`Buffer` for mutable byte assembly, `String` for immutable text and
`Bigarray` for large numeric buffers. Avoid repeated `@` and `List.length` in
loops. For hot numeric code, benchmark against a C or Rust kernel before
rewriting; FFI has its own marshalling cost.

The OCaml runtime is single-threaded per domain for OCaml code. Domains give
parallelism, but shared mutable structures need synchronization. Effects and
async runtimes improve concurrency, not CPU parallelism by themselves.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `Unbound module` after adding a file | Dune stanza does not include the library or directory | Add the module to the correct `(libraries ...)` or `(modules ...)` |
| Interface mismatch | `.mli` exposes a type the implementation cannot provide | Change the signature deliberately; do not hide it with `Obj.magic` |
| `Stack_overflow` on a long list | Non-tail recursion | Use an accumulator, `List.rev_map` or an explicit loop |
| Native binary cannot find a library | Dynamic dependency not installed or rpath wrong | Inspect `ldd`/`otool`; bundle or document the dependency |
| Random crash in C stub | Missing GC root, wrong macro or invalid pointer | Re-audit the C interface and run under a debug build |
| `Marshal.from_string` accepts bad data | Untrusted serialized input | Replace with a schema-bound decoder and validate |
| Test passes in bytecode, fails native | Different runtime or C stub linking | Run the native test alias and the packaged binary |
| Build differs between switches | Unpinned compiler or dependencies | Pin the switch and commit the opam lock file |

## Verification

```bash
opam --version
dune --version
dune build @all
dune runtest
dune build @install
opam install . --deps-only --with-test
```

Then install the package into a clean switch and run the installed executable.
For a service, send a real request, check the response and logs, then send
SIGTERM and confirm a clean exit. For a C binding, build and run the native test
on each target platform; an OCaml bytecode test does not exercise the C ABI.

No OCaml example on this page was compiled or executed. The code is
illustrative; verify it against the compiler and library versions the project
resolves.

## Sources

- OCaml manual: <https://ocaml.org/manual>
- Modules guide: <https://ocaml.org/docs/modules>
- Functors guide: <https://ocaml.org/docs/functors>
- opam usage: <https://opam.ocaml.org/doc/Usage.html>
- Dune documentation: <https://dune.readthedocs.io/>
- C interface: <https://ocaml.org/manual/intfc.html>

## Related

- `references/languages/families/functional.md` — OCaml among the functional
  languages and the shared comparison.
- `references/languages/catalog/language-catalog.md` — the wider language map.
- `references/application-types/cli/cli-applications.md` — CLI structure,
  exit codes and distribution.
- `references/engineering/testing/testing.md` — test levels and evidence
  boundaries.
