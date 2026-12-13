---
title: "Functional languages: Haskell, OCaml, Clojure, F# and the wider family"
topic: "languages/families/functional"
scope: "Toolchains, project layouts and practical trade-offs for functional programming languages"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.haskell.org/documentation/
  - https://cabal.readthedocs.io/
  - https://ocaml.org/docs
  - https://dune.readthedocs.io/en/stable/
  - https://sml-family.org/
  - https://clojure.org/reference/documentation
  - https://www.sbcl.org/
  - https://docs.racket-lang.org/
  - https://guide.elm-lang.org/
  - https://www.purescript.org/
  - https://learn.microsoft.com/en-us/dotnet/fsharp/
  - https://rescript-lang.org/docs
  - https://gleam.run/documentation/
  - https://www.roc-lang.org/
related:
  - references/languages/families/systems-niche.md
  - references/engineering/method/architecture-selection.md
  - references/languages/csharp/csharp-dotnet.md
  - references/languages/families/javascript-typescript.md
---

# Functional languages

Functional languages are not one thing. They share a preference for immutable
data, expressions over statements, and functions as values, but they differ in
evaluation strategy, type system, runtime and ecosystem. The practical question
is rarely "should this be functional?" and almost always "which of these
runtime and toolchain trade-offs fits this product, team and deployment?"

## Contents

- [When to use this page](#when-to-use-this-page)
- [What the family actually shares](#what-the-family-actually-shares)
- [Comparison at a glance](#comparison-at-a-glance)
- [Haskell](#haskell)
- [OCaml](#ocaml)
- [Standard ML](#standard-ml)
- [Clojure](#clojure)
- [Common Lisp](#common-lisp)
- [Scheme and Racket](#scheme-and-racket)
- [Elm](#elm)
- [PureScript](#purescript)
- [F#](#f)
- [Reason and ReScript](#reason-and-rescript)
- [Gleam](#gleam)
- [Roc](#roc)
- [Erlang and Elixir](#erlang-and-elixir)
- [Dependent types, effects and content-addressed code](#dependent-types-effects-and-content-addressed-code)
- [Interop with mainstream systems](#interop-with-mainstream-systems)
- [Choosing, honestly](#choosing-honestly)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- You are choosing a functional language for a service, CLI, compiler or
  data-processing job and need to know what the toolchain costs.
- You have inherited a Haskell, OCaml, Clojure, F# or Elm codebase and need to
  build, test and debug it.
- You want one specific idea — algebraic data types, exhaustive matching,
  immutable data, a strong module system — without rewriting everything.
- You need to interoperate with C, the JVM, .NET, Erlang/BEAM or JavaScript.
- For object-oriented architecture decisions, read
  `references/engineering/method/architecture-selection.md`; for F# on .NET specifically,
  `references/languages/csharp/csharp-dotnet.md` covers the runtime.

## What the family actually shares

| Idea | What it buys | What it costs |
| --- | --- | --- |
| Immutable data by default | Reasoning, safe sharing, easier concurrency | Allocation pressure; need persistent data structures |
| Algebraic data types + pattern matching | Illegal states unrepresentable; exhaustive handling | Learning curve; refactoring touches many matches |
| Functions as values | Composition, small reusable pieces | Indirection in traces; performance if overused |
| Expression-oriented syntax | Fewer temporary variables and statements | Unfamiliar debugging for imperative programmers |
| Strong static types (most) | Refactor confidence, machine-checked invariants | Type-level design work before the first feature |
| REPL-driven development | Fast feedback, incremental exploration | Production/build parity can drift |

Two axes matter more than the label: **evaluation** (strict vs lazy) and
**runtime** (native, JVM, .NET, BEAM, JavaScript). Lazy evaluation changes space
behaviour; the runtime decides deployment, libraries and interop.

## Comparison at a glance

| Language | Evaluation | Types | Primary runtime | Package manager | Typical use |
| --- | --- | --- | --- | --- | --- |
| Haskell | Lazy by default | Static, inferred, typeclasses | Native (GHC) | cabal, stack | Compilers, parsers, finance, research |
| OCaml | Strict | Static, inferred, modules/functors | Native, bytecode, JS | opam + dune | Compilers, trading, static analysis, web (small) |
| Standard ML | Strict | Static, inferred, modules | Native (MLton, SML/NJ) | per-implementation | Teaching, compiler research |
| Clojure | Strict | Dynamic, optional specs | JVM, JS, CLR (historically) | deps.edn, Leiningen | Data services, scripting on JVM |
| Common Lisp | Strict | Dynamic | Native (SBCL and others) | Quicklisp/ASDF | Symbolic AI, DSLs, long-lived systems |
| Scheme/Racket | Strict | Dynamic (typed variants) | Native, JVM (some) | raco, eggs | Teaching, DSLs, language research |
| Elm | Strict | Static, inferred | JavaScript | elm | Browser UIs |
| PureScript | Strict | Static, inferred, typeclasses | JavaScript | spago | Browser and Node apps needing stronger types |
| F# | Strict | Static, inferred | .NET (also JS via Fable) | NuGet/dotnet | .NET services, data science, domain modelling |
| Reason/ReScript | Strict | Static, inferred | JavaScript (ReScript), OCaml (Reason) | npm (ReScript) | React front ends, JS libraries |
| Gleam | Strict | Static, inferred | BEAM and JavaScript | gleam | Concurrent services, full-stack small apps |
| Roc | Strict | Static, inferred | Native (early) | roc | Early adopters, experiments |

"Strict" here means function arguments are evaluated before the call. Haskell's
laziness is its defining feature and its most common source of operational
surprises.

## Haskell

Install with GHCup, which manages GHC, cabal and HLS together:

```bash
curl --proto '=https' --tlsv1.2 -sSf https://get-ghcup.haskell.org | sh
ghcup install ghc recommended
ghcup install cabal recommended
ghcup install hls
ghc --version
cabal --version
```

A cabal project:

```text
myapp/
├── myapp.cabal
├── cabal.project
├── src/
│   └── MyApp.hs
├── test/
│   └── Spec.hs
└── app/
    └── Main.hs
```

```cabal
cabal-version:      3.0
name:               myapp
version:            0.1.0.0
build-type:         Simple

library
  hs-source-dirs:   src
  exposed-modules:  MyApp
  build-depends:    base >=4.14 && <5, text
  default-language: Haskell2010
  ghc-options:      -Wall

executable myapp
  main-is:          Main.hs
  hs-source-dirs:   app
  build-depends:    base, myapp
  default-language: Haskell2010
  ghc-options:      -Wall -rtsopts

test-suite myapp-test
  type:             exitcode-stdio-1.0
  main-is:          Spec.hs
  hs-source-dirs:   test
  build-depends:    base, myapp, hspec
  default-language: Haskell2010
```

```bash
cabal build
cabal run myapp
cabal repl lib:myapp
cabal test
cabal haddock
```

`stack` remains common in older projects: `stack new`, `stack build`,
`stack test`, `stack ghci`. Do not mix cabal and stack in one project without a
reason; they resolve dependencies differently and produce different build plans.

**Laziness.** Expressions are thunks until demanded. This enables infinite
structures and elegant composition, and causes space leaks when a chain of
thunks accumulates. Diagnose with:

```bash
cabal build --enable-profiling
cabal run myapp -- +RTS -p -RTS   # writes myapp.prof
```

Look for functions with high "inherited" allocation. Fixes are strictness
annotations (`!field`, `seq`, `deepseq`), strict folds (`foldl'`), and making
accumulator types strict. `-Wall` plus `-Wincomplete-patterns` catches many
correctness bugs; `-Wunused-imports` keeps modules honest.

**STM.** Software transactional memory is a first-class concurrency tool:

```haskell
import Control.Concurrent.STM

transfer :: TVar Int -> TVar Int -> Int -> STM ()
transfer from to amount = do
  a <- readTVar from
  if a < amount
    then retry
    else do
      writeTVar from (a - amount)
      modifyTVar' to (+ amount)
```

`atomically (transfer a b 10)` either commits both writes or retries. This
removes lock-ordering bugs but not all blocking: a transaction that retries
forever can starve, and STM does not make external I/O transactional.

Testing: Hspec or tasty for unit tests, QuickCheck or Hedgehog for properties.
A property that only checks "does not crash" is weak; assert invariants such as
`reverse . reverse == id` and generate edge cases.

## OCaml

```bash
opam init
opam switch create myproject ocaml-base-compiler   # or a specific version
eval $(opam env)
opam install dune alcotest
```

A dune project:

```text
myapp/
├── dune-project
├── bin/
│   ├── dune
│   └── main.ml
├── lib/
│   ├── dune
│   └── core.ml
└── test/
    ├── dune
    └── test_core.ml
```

```lisp
; dune-project
(lang dune 3.0)
(name myapp)
```

```lisp
; bin/dune
(executable
 (name main)
 (libraries myapp))
```

```bash
dune build
dune exec bin/main.exe
dune test
dune utop lib
```

OCaml's module system is the feature most other languages lack: signatures,
structures and functors let you parameterise code over implementations without
classes. It is powerful and has a learning cost. The compiler's error messages
are terse; `dune build --display short` and Merlin/HLS in the editor help.

OCaml 5 added effect handlers, enabling user-level concurrency libraries
without changing the runtime. The ecosystem is smaller than Haskell's, but the
core toolchain is fast and stable. `js_of_ocaml` compiles to JavaScript;
MirageOS builds unikernels. For services, `dream` and `httpaf`/`eio` are common
choices; verify current maintenance before committing.

## Standard ML

SML is the cleanest small functional language: immutable by default, modules and
functors, no typeclasses. Implementations differ in what they ship:

```bash
# SML/NJ (interactive)
sml

# MLton (whole-program optimizing compiler)
mlton program.sml
./program
```

There is no dominant package manager, which is the main practical limitation.
Use SML for teaching, language experiments and compilers where its module
system is the point, not for a product that needs a large library ecosystem.

## Clojure

Clojure runs on the JVM and treats immutable persistent data structures as the
default. The REPL is the development environment, not a debugging afterthought.

```clojure
;; deps.edn
{:paths ["src" "resources"]
 :deps {org.clojure/clojure {:mvn/version "1.12.0"}
        ring/ring-core {:mvn/version "1.12.2"}}
 :aliases
 {:test {:extra-paths ["test"]
         ;; Add the test-runner dependency your project uses here.
         :main-opts ["-m" "cognitect.test-runner"]}}}
```

```bash
clj -M:test
clj -M -e '(println (map inc [1 2 3]))'
```

State is explicit: `atom` for independent state, `ref` with `dosync` for
coordinated changes, `agent` for asynchronous updates, and `future`/`promise`
for concurrency. Prefer functions over macros; macros are compile-time and
compose badly with tooling. `clojure.spec` or Malli validates data at
boundaries. Babashka runs Clojure-like scripts with fast startup and is a good
fit for build and automation tasks where the JVM start cost is unacceptable.

Leiningen projects (`project.clj`) are still common. Do not convert a working
Leiningen build to `deps.edn` as a side effect of a feature change.

## Common Lisp

SBCL is the usual free implementation:

```bash
sbcl --version
sbcl --script script.lisp
sbcl --eval '(require :asdf)' --eval '(asdf:load-system :my-system)'
```

Libraries come from Quicklisp, loaded through ASDF system definitions.
Conditions and restarts are the distinctive error model: a condition signals a
problem, and a restart offers a recovery strategy that a handler can invoke.
That is more expressive than exceptions and harder to learn from mainstream
code. CLOS provides multiple dispatch and is used pervasively.

Common Lisp is practical for long-lived symbolic systems and DSLs, and rare in
new product development. Treat the ecosystem as stable but small.

## Scheme and Racket

Racket is the practical Scheme: a package manager (`raco pkg install`), a large
standard library, typed and untyped dialects, and `#lang` for defining new
languages. It is excellent for DSLs, teaching and language research.

```bash
raco pkg install --auto gregor
racket hello.rkt
raco test .
```

Guile embeds Scheme in C applications and is the extension language for several
GNU projects. Chicken compiles Scheme to C. If you need Scheme inside a host
program, Guile's C API is the path; if you need a general-purpose Scheme, Racket
is the better-supported choice.

## Elm

Elm compiles to JavaScript and enforces purity at the language level: no
side effects outside the runtime's commands and subscriptions.

```bash
elm init
elm make src/Main.elm --output=dist/main.js
elm-test
```

The architecture is a loop: `init`, `update`, `view`, with messages as a closed
union type. JavaScript interop goes through ports, which keeps the boundary
explicit. Elm's package ecosystem is small and its release cadence is slow; do
not choose it assuming a rich component library. Choose it for a small,
long-lived front end where the guarantee of no runtime exceptions from the UI
logic is worth more than library breadth.

## PureScript

PureScript is a Haskell-like language targeting JavaScript. It has typeclasses,
row types, and a strong FFI story.

```bash
spago init
spago build
spago test
spago run
```

The compiler emits readable JavaScript and the ecosystem is npm-based. Bundle
size and tooling complexity are higher than plain TypeScript; the payoff is a
much stronger type system and better composition for complex front-end logic.
For ordinary CRUD, TypeScript is usually the cheaper choice.

## F#

F# is a first-class .NET language: same runtime, same libraries, same tooling.

```bash
dotnet new console -lang "F#"
dotnet run
dotnet fsi                 # interactive
dotnet test
```

```fsharp
type Shape =
    | Circle of radius: float
    | Rectangle of width: float * height: float

let area shape =
    match shape with
    | Circle radius -> System.Math.PI * radius * radius
    | Rectangle (width, height) -> width * height
```

F# adds discriminated unions, pattern matching, computation expressions,
units of measure and type providers. It interoperates with C# and the whole
NuGet ecosystem, so it is the functional language with the lowest adoption
cost in a .NET shop. ASP.NET Core with Giraffe or Saturn, and `FSharp.Data` for
typed data access, are common. The tooling is good, but some C#-first
templates and analyzers assume C#.

## Reason and ReScript

ReScript is the actively maintained JavaScript-targeting member of the family.
It has a fast compiler, JSX support and a standard library (`belt`), and it
compiles to plain JavaScript that can be consumed by any bundler.

```json
{
  "name": "my-app",
  "version": "0.1.0",
  "scripts": { "build": "rescript build -with-deps", "watch": "rescript build -w" },
  "devDependencies": { "rescript": "^11.0.0" }
}
```

```bash
npm install
npx rescript build
```

Reason is the OCaml syntax variant; the ecosystem split between Reason and
ReScript is a real adoption risk. Check which one the libraries you need
support before starting. For React code, ReScript is pleasant; for a general
front end, TypeScript has more contributors and components.

## Gleam

Gleam is statically typed, compiles to Erlang/BEAM and JavaScript, and
deliberately omits typeclasses in favour of explicit functions. It interoperates
with Erlang and Elixir libraries.

```bash
gleam new myapp
cd myapp
gleam run
gleam test
gleam build --target javascript
```

Its concurrency model is the BEAM's: lightweight processes, message passing,
supervision. That makes it a good fit for networked services that want static
types and OTP's fault tolerance. The ecosystem is young; check that the
libraries you need exist for your target before committing.

## Roc

Roc is an early-stage language with a distinctive "platforms" model: the
application supplies pure logic, and a platform supplies effects and the
runtime. It has a fast compiler and a friendly error style, but the ecosystem
and tooling are not yet at production depth.

```bash
roc build app.roc
roc run app.roc
roc test
```

The CLI is still evolving; run `roc --help` and check the current examples
before relying on a flag.

Treat Roc as an experiment unless you are prepared to track a changing language
and fill library gaps yourself.

## Erlang and Elixir

Erlang and Elixir are the two languages of the BEAM virtual machine. They are
not functional in the Haskell sense — both are dynamically typed, impure and
built around processes — but they share the family's preference for immutable
values, pattern matching and composition over inheritance, and they are the
practical answer when the requirement is fault tolerance rather than proof.

**The runtime is the point.** BEAM runs millions of lightweight processes, each
with its own small heap and garbage collection, scheduled pre-emptively across
cores. Processes share nothing and communicate by copying messages. A crash is
isolated to the process; a supervisor restarts it according to a declared
strategy. This is what makes "let it crash" a design method rather than a
slogan: failures are expected, contained and observed instead of hidden behind
defensive code.

**OTP is the standard library that matters.** `GenServer` (state + message
handling), `Supervisor` (restart trees), `Application` (startup and shutdown),
`:ets` (concurrent in-memory tables) and `Task`/`Agent` cover most service
shapes. Learn OTP before reaching for a framework; the supervision tree is the
architecture.

```erlang
%% Erlang: a minimal gen_server callback module
-module(counter).
-behaviour(gen_server).
-export([start_link/0, increment/0, get/0]).
-export([init/1, handle_call/3, handle_cast/2]).

start_link() -> gen_server:start_link({local, ?MODULE}, ?MODULE, 0, []).
increment() -> gen_server:cast(?MODULE, increment).
get() -> gen_server:call(?MODULE, get).

init(N) -> {ok, N}.
handle_call(get, _From, N) -> {reply, N, N};
handle_cast(increment, N) -> {noreply, N + 1}.
```

```elixir
# Elixir: the same shape, plus a supervisor
children = [{Counter, 0}]
{:ok, _pid} = Supervisor.start_link(children, strategy: :one_for_one)
Counter.increment()
```

| Concern | Erlang | Elixir |
| --- | --- | --- |
| Build tool | `rebar3` | `mix` |
| Package registry | Hex (via rebar3) | Hex |
| Test framework | EUnit, Common Test | ExUnit |
| Web framework | Cowboy, Nitrogen | Phoenix, LiveView |
| Database access | Epgsql, mysql-otp | Ecto |
| Release | `rebar3 release` | `mix release` |
| Shell | `erl` / `rebar3 shell` | `iex -S mix` |

Commands you will actually run:

```bash
# Erlang
rebar3 new release my_service
rebar3 compile
rebar3 eunit
rebar3 release

# Elixir
mix new my_service --sup
mix deps.get
mix test
mix format --check-formatted
mix credo --strict          # if Credo is a dependency
mix release
```

**Deployment.** A `mix release` produces a self-contained directory with the
BEAM, your code and configuration. Run it under systemd (or a container) as a
non-root user; set `RELEASE_COOKIE` from a secret store if distribution is
enabled, and set `PHX_SERVER=true` for a Phoenix release that should serve HTTP.
Hot code upgrades are possible and rarely worth the operational complexity;
rolling restarts are the normal path.

**Where the BEAM is a poor fit.** Numerical computing and ML (no mature tensor
ecosystem comparable to Python's), GUI applications, hard real-time work, and
small command-line tools where a 20 MB release is disproportionate. NIFs written
in C run in the VM process; a segfault there takes down the whole node, so keep
the native surface small and isolated.

**Verification.** `elixir --version`, `erl -version`, `mix test`, then run the
release and kill a worker process: the supervisor must restart it and the
service must stay available. That recovery behaviour, not the test count, is the
property you are buying.

## Dependent types, effects and content-addressed code

Beyond the mainstream functional languages is a group whose type systems or
runtime models change what can be proved about a program. They are not
interchangeable with Haskell or F#; they solve narrower problems and usually
carry a steeper learning curve.

### Idris 2

Idris 2 is a dependently typed language with quantitative type theory (QTT),
so types can track both values and usage (linearity). It compiles via Chez
Scheme by default and can target JavaScript and other backends.

```idris
data Vect : Nat -> Type -> Type where
  Nil  : Vect Z a
  (::) : a -> Vect n a -> Vect (S n) a

append : Vect n a -> Vect m a -> Vect (n + m) a
append [] ys = ys
append (x :: xs) ys = x :: append xs ys
```

Install with a package manager or the Idris 2 bootstrap; build a package with
`idris2 --build my.ipkg`. Use it for verified data structures, protocol models
and research, not for a CRUD service with a deadline.

### Agda

Agda is a dependently typed programming language and proof assistant. It is
used for formalised mathematics, programming-language theory and verified
algorithms; the Emacs mode is the most mature interaction path.

```agda
data Nat : Set where
  zero : Nat
  suc  : Nat -> Nat

_+_ : Nat -> Nat -> Nat
zero  + n = n
suc m + n = suc (m + n)
```

Run `agda File.agda` to typecheck. Compilation to Haskell/JavaScript exists but
is secondary. Proofs are the point; expect to spend time on termination and
coverage checking.

### Rocq (formerly Coq)

Rocq is a proof assistant and functional language used for verified software,
compilers and mathematics. The 2025 rename from Coq to Rocq is recent; many
packages, commands and tutorials still use the Coq name.

```coq
Require Import Arith.

Theorem add_0_r : forall n : nat, n + 0 = n.
Proof.
  induction n; simpl; auto.
Qed.
```

Use `coqtop`/`coqc` for the Coq toolchain or the Rocq equivalents provided by
your installation. Program extraction can emit OCaml, Haskell or Scheme, but
extracted code still needs testing at the boundary.

### Lean 4

Lean 4 is both a theorem prover and a programming language, with a fast
elaborator, metaprogramming and the Mathlib library. It is increasingly used for
verified mathematics and software experiments.

```lean
def fib : Nat -> Nat
  | 0 => 0
  | 1 => 1
  | n + 2 => fib (n + 1) + fib n

#eval fib 10
```

Install with `elan`, create a project with `lake new myproject`, build with
`lake build`. Mathlib is large; pin its version with the project's
`lake-manifest.json`.

### Koka

Koka is a functional language with effect types and Perceus reference counting.
The compiler can emit C, JavaScript and WebAssembly, making it useful for
portable libraries and research on effects.

```koka
fun greet(name : string) : console () {
  println("hello " ^ name)
}

fun main() {
  greet("world")
}
```

Build with `koka --compile hello.kk` (or the current compiler's documented
flags). Effect declarations describe what a function may do; the runtime uses
reference counting rather than a tracing GC.

### Eff and effect handlers

Eff is an OCaml library/language for algebraic effects and handlers. It is a
research tool for structuring effects rather than a general application
framework. OCaml 5's native effect handlers are the production-relevant
mechanism; libraries such as Eio build concurrency on them. Treat handler
semantics (resumption, one-shot vs multi-shot) as part of the API contract.

### Unison

Unison is a content-addressed language: code is identified by a hash of its
AST and dependencies, and the Unison Codebase Manager (UCM) stores it in a
database rather than files. This enables distributed code sharing and painless
refactoring, at the cost of a different workflow.

```unison
greet : Text ->{IO} ()
greet name = printLine ("hello " ++ name)

main : '{IO, Exception} ()
main = do greet "world"
```

Start `ucm`, create a project, `add` definitions and `run main`. Do not expect
normal file-based Git review of every definition; UCM's history is the source of
truth.

### Grain

Grain is a functional language that compiles to WebAssembly, with a syntax
influenced by OCaml/Reason and a focus on smaller Wasm output. It is young;
check the current CLI and standard library before adopting it.

```grain
let greet = name => print("hello " ++ name)
greet("world")
```

Compile/run with the `grain` CLI. The browser/Node host boundary is explicit:
Wasm cannot access the DOM directly, so JavaScript glue is still required.

### Choosing among them

| Need | Language | Cost |
| --- | --- | --- |
| Machine-checked proofs about a program | Idris 2, Agda, Rocq, Lean | Proof engineering; small talent pool |
| Effects tracked in the type system | Koka, Eff/OCaml 5 | Fewer libraries; unfamiliar semantics |
| Content-addressed distributed code | Unison | Non-standard workflow and tooling |
| Small Wasm-first functional app | Grain | Young ecosystem |
| Production functional service | F#, Scala, Elixir, Haskell, OCaml | Mainstream trade-offs discussed above |

Dependent types are not a substitute for requirements. A proved theorem about
the wrong specification is still wrong.

## Interop with mainstream systems

| Host | Mechanism | Caveat |
| --- | --- | --- |
| C | FFI with `extern "C"`/`foreign import` | Ownership and memory lifetime must be documented; GC and native threads interact badly if misused |
| JVM | Clojure interop, Java calls | Startup cost; reflection at boundaries; type erasure |
| .NET | F# is a .NET language | Some libraries assume C# idioms; nullability annotations vary |
| JavaScript | Elm ports, PureScript FFI, ReScript/Gleam output | Bundle size, async boundary, no shared mutable state |
| BEAM | Gleam/Elixir interop | Different type systems; convert at the boundary |
| OCaml/Haskell | C ABI, or generated bindings | Build complexity; ABI stability is your responsibility |

The safe pattern is a thin, typed boundary with explicit error mapping and one
owner for resources. Do not let a lazy Haskell thunk escape into a C callback,
and do not let a JavaScript promise be treated as a synchronous value.

## Choosing, honestly

| Constraint | Reasonable choice | Why not the obvious alternative |
| --- | --- | --- |
| .NET shop wants stronger domain modelling | F# | Haskell/OCaml add a second runtime and toolchain |
| Browser UI, small team, correctness focus | TypeScript with strict settings, or Elm for a small app | PureScript/ReScript add tooling for marginal benefit on CRUD |
| Compiler, interpreter or static analysis | OCaml or Haskell | Both have mature parser/compiler libraries; pick by team familiarity |
| JVM data service with REPL workflow | Clojure | Scala is also viable but heavier; Kotlin is more conventional |
| BEAM service with static types | Gleam | Elixir has the ecosystem; Gleam trades library breadth for types |
| Teaching or language research | Racket or SML | Production concerns are different from pedagogical clarity |
| Existing Haskell codebase | Stay on GHC/cabal or stack as configured | Migrating build tools mid-feature adds risk without user value |

Functional programming is a poor fit when the dominant constraint is a large
existing imperative codebase, a platform SDK that only has an object-oriented
API, or a team that will not maintain the abstraction. None of those are
language defects; they are project constraints, and they decide more outcomes
than elegance does.

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | GHCup for GHC, opam for OCaml; distro packages lag; static linking is common for deployment. |
| Windows | GHCup and opam support Windows; MSYS2 may be needed for native dependencies. |
| Cross-compilation | GHC cross-compilers are specialised; OCaml bytecode is portable; JVM/.NET targets run anywhere. |
| Packaging | `cabal sdist`, opam packages, `escript`, jars or NuGet for hosted runtimes. |
| Security | Unsafe FFI and `unsafePerformIO` need review; dependency trust; lazy thunks retain memory. |
| Debugging | GHCi and profiling, OCaml debugger, JVM tooling for Clojure and Scala. |

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Haskell process grows without bound | Lazy thunk accumulation, often in a fold or state accumulator | Profile with `-p`, add strictness, use `foldl'`, `deepseq` at boundaries |
| Haskell builds take minutes for small changes | No incremental build, or Template Haskell heavy modules | Check cabal store reuse, split modules, avoid unnecessary TH |
| OCaml "unbound module" after adding a library | `dune` file not updated, or opam switch not active | Add to `(libraries ...)`, run `eval $(opam env)` |
| Clojure app slow to start | JVM startup plus AOT absence | Use `-X`/AOT for CLI, or Babashka for scripts |
| Clojure memory growth | Retaining head of a lazy sequence, or unbounded caches | Realise with `doall`/`into`, bound caches, inspect with jcmd |
| F# type inference error at a distance | Missing annotation after overloaded call | Add parameter/return types at the boundary |
| Elm app cannot call a JS library | No ports defined | Add `port module`, subscribe on the JS side |
| Gleam library missing for target | Ecosystem gap | Check Hex packages for BEAM/JS; write a thin FFI shim |

## Verification

```bash
# Haskell
cabal build && cabal test
ghc -Wall -Werror src/Main.hs -o /tmp/app
hlint src

# OCaml
dune build @all && dune runtest
opam list --installed

# Clojure
clj -M:test
clojure -M -e '(println (clojure-version))'

# Common Lisp
sbcl --non-interactive --eval '(asdf:load-system :my-system)'

# Racket
raco test .

# Elm / PureScript / ReScript / Gleam
elm-test
spago test
npx rescript build
gleam test
```

The meaningful check is behavioural: run the built artifact against a real
input, not only the test suite. For lazy languages, also run a memory-bounded
workload; a program that passes tests can still exhaust memory on a large
input because it never forced a value.

## Sources

- Haskell documentation, GHC User's Guide, cabal documentation.
- OCaml documentation and Dune documentation.
- SML Family documentation (SML/NJ and MLton).
- Clojure reference and deps.edn guide; SBCL manual; Racket documentation.
- Elm guide, PureScript documentation, F# documentation, ReScript manual.
- Gleam documentation and Roc documentation.

## Related

- `references/languages/families/systems-niche.md` — Ada, Zig, D, Odin and other
  non-mainstream compiled languages.
- `references/engineering/method/architecture-selection.md` — choosing a programming model
  from project forces rather than fashion.
- `references/languages/csharp/csharp-dotnet.md` — the .NET runtime F# shares.
- `references/languages/families/javascript-typescript.md` — the JavaScript runtime Elm,
  PureScript, ReScript and Gleam target.
