---
title: "Haskell: lazy evaluation, type classes and production GHC"
topic: "languages/haskell/haskell"
scope: "How Haskell's purity, laziness, type classes, monads and GHC toolchain change application design and production operations"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.haskell.org/onlinereport/haskell2010/
  - https://ghc.gitlab.haskell.org/ghc/doc/users_guide/
  - https://cabal.readthedocs.io/en/stable/
  - https://docs.haskellstack.org/en/stable/
  - https://hackage.haskell.org/package/stm
  - https://hackage.haskell.org/package/async
related:
  - references/languages/families/functional.md
  - references/languages/catalog/language-catalog.md
  - references/application-types/backend-services/apis-and-networking.md
  - references/engineering/testing/testing.md
---

# Haskell: lazy evaluation, type classes and production GHC

Haskell is a statically typed, pure functional language with lazy evaluation by
default. Those two choices explain most of its strengths and most of its
operational surprises: composition is cheap and expressive, but evaluation
order is demand-driven, and space behaviour can differ sharply from a strict
language. GHC adds type classes, extensions, a threaded runtime, profiling and
a mature package ecosystem.

This page covers the language and toolchain decisions that affect services,
CLIs, compilers and data tools. It does not replace the Haskell 2010 report for
the standard or the GHC User's Guide for an extension's exact semantics.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- Starting a Haskell service, CLI, compiler or data pipeline and choosing a
  build tool and runtime configuration.
- A lazy pipeline uses too much memory, a strict fold fixes one case but not
  another, or a thread leaks a thunk.
- A type-class instance is ambiguous, an orphan instance changes behaviour, or
  an extension makes code harder to port.
- You need to call C, expose a stable library boundary or run concurrent work
  with STM or async.
- You are reviewing a production binary for partial functions, lazy I/O,
  unbounded queues, missing strictness or build reproducibility.

## The model

### Purity, thunks and demand

A Haskell expression is evaluated when its value is demanded. The runtime
represents an unevaluated expression as a thunk. Sharing a thunk can avoid
repeated work; retaining one can retain the data it closes over. A space leak is
usually a live thunk or a lazy accumulator, not an allocation bug in the
collector.

```haskell
-- Lazy accumulator: the chain of additions can retain the input.
sumLazy :: [Int] -> Int
sumLazy = foldl (+) 0

-- Strict accumulator: each step forces the intermediate Int.
sumStrict :: [Int] -> Int
sumStrict = foldl' (+) 0
```

`foldl'` from `Data.List` is strict in the accumulator, not in the list
elements. Use strict fields (`!Int`), `seq`, `deepseq` or strict container
operations when the retained structure is the problem. Do not make everything
strict by reflex: laziness enables short-circuiting, infinite structures and
cheap composition when consumption is bounded.

### Types, classes and instances

Algebraic data types model alternatives; records model products; pattern
matching makes both total when every constructor is handled. Type classes
provide ad-hoc polymorphism. A class dictionary is passed implicitly, so an
instance is a runtime and compile-time contract, not a namespace trick.

```haskell
data Payment
  = Card { lastFour :: String, expiry :: String }
  | Bank { iban :: String }
  | Cash
  deriving (Eq, Show)

class Describe a where
  describe :: a -> String

instance Describe Payment where
  describe (Card four exp) = "card ending " <> four <> ", expires " <> exp
  describe (Bank iban)     = "bank transfer ending " <> drop (length iban - 4) iban
  describe Cash            = "cash"
```

Avoid orphan instances: an instance declared outside both the type and the
class makes behaviour depend on imports and can conflict in a large dependency
graph. Use a newtype wrapper when two instances are genuinely needed. Use
`deriving` for mechanical instances and write manual instances only when the
law or the representation requires it.

### Effects, monads and failure

`IO` is the boundary for effects. `Maybe` represents absence; `Either e` carries
an expected failure; exceptions are for defects or for an application boundary
that has a handler. Transformers and effect libraries are useful when the
composition is stable, but a small application often reads better with explicit
functions and a few concrete monads.

```haskell
data ValidationError = InvalidPort String | InvalidHost String
  deriving (Eq, Show)

parsePort :: String -> Either ValidationError Int
parsePort raw =
  case reads raw of
    [(port, "")] | port >= 1 && port <= 65535 -> Right port
    _ -> Left (InvalidPort raw)
```

Do not use `head`, `tail`, `fromJust` or incomplete patterns on input that can
be empty. Prefer total functions and explicit errors. `error` is suitable for a
programming defect, not for a user-supplied invalid value.

### Concurrency: threads, STM and async

GHC's runtime schedules lightweight Haskell threads across capabilities. The
threaded runtime (`-threaded`) is required for parallel execution with multiple
capabilities; `+RTS -N` chooses the number of capabilities.

STM gives composable atomic transactions over `TVar`s. A transaction retries
when it observes a conflict; it must not perform arbitrary I/O. `async` provides
structured helpers for running and cancelling concurrent actions.

```haskell
import Control.Concurrent.STM
import Control.Concurrent.Async (concurrently)

newCounter :: IO (TVar Int)
newCounter = newTVarIO 0

increment :: TVar Int -> IO ()
increment ref = atomically $ modifyTVar' ref (+ 1)

runBoth :: IO a -> IO b -> IO (a, b)
runBoth = concurrently
```

Bounded queues and explicit cancellation are more important than the choice of
abstraction. An unbounded `TQueue` fed faster than it is drained is a memory
leak with a friendly API.

### The compiler pipeline

GHC parses and renames source, typechecks it, desugars it through Core, applies
optimisations, and emits native code or bytecode. The intermediate Core language
is the place where inlining, specialization, fusion and strictness analysis
happen. This is why `-O2` changes both runtime and compile time, and why a
profile of an unoptimised build can mislead.

`{-# LANGUAGE #-}` pragmas enable extensions per module. Put them at the top of
the file, keep the set small and prefer a documented language edition where the
project supports it. An extension that changes parsing or type inference can
spread through a codebase even when it is used in one module.

## Working knowledge

### Project layout with Cabal

```text
acme-service/
├── acme-service.cabal
├── cabal.project
├── app/Main.hs
├── src/Acme/Service.hs
├── test/Spec.hs
└── README.md
```

A minimal executable stanza:

```cabal
cabal-version: 3.0
name: acme-service
version: 0.1.0.0
build-type: Simple

executable acme-service
  main-is: Main.hs
  hs-source-dirs: app
  build-depends: base, text
  default-language: Haskell2010
  ghc-options: -Wall -threaded -rtsopts
```

`cabal build` resolves dependencies from Hackage and the local package set.
`cabal test` builds and runs the test suite. `cabal run acme-service -- --help`
passes arguments after `--`. Use a `cabal.project.freeze` file when a release
must be reproduced; a solver plan that changes between builds is not a
reproducible release.

Stack is an alternative project driver. It installs a selected GHC and resolves
a snapshot, then invokes Cabal's library. Choose one project driver per
repository. Committing both a `stack.yaml` and a hand-maintained Cabal freeze
without a documented policy creates two sources of truth.

```bash
cabal update
cabal build all
cabal test all
cabal run acme-service -- --help
cabal freeze
stack build
stack test
```

Run only the commands for the driver the repository uses. The commands are not
interchangeable evidence: a Stack build does not prove the Cabal freeze, and a
local build does not prove the release artifact.

### Text, bytes and file paths

`String` is a linked list of `Char`; it is convenient for small values and a
poor default for large input. Use `Text` for human text, `ByteString` for raw
bytes and streaming libraries for data that does not fit in memory. Decode at
the boundary with an explicit encoding and handle invalid bytes.

```haskell
{-# LANGUAGE OverloadedStrings #-}
import qualified Data.Text.IO as T

main :: IO ()
main = T.putStrLn "hello, text"
```

Use `System.FilePath` for path composition instead of string concatenation.
Do not assume `/` on Windows or that a path is valid UTF-8. Open files in binary
mode when the bytes are not text.

### FFI and stable boundaries

The foreign function interface calls C through the runtime. A `safe` call may
block and lets other Haskell threads run; an `unsafe` call is cheaper but must
not block for long. Marshalling, memory ownership and callbacks need a written
contract.

```haskell
{-# LANGUAGE ForeignFunctionInterface #-}
import Foreign.C.Types

foreign import ccall unsafe "math.h sin" c_sin :: CDouble -> CDouble

main :: IO ()
main = print (c_sin 1.0)
```

The example is illustrative and was not compiled. A real binding needs the
correct header, linker flags, calling convention and error path. Never expose a
raw Haskell heap pointer to C without a documented lifetime and finalizer.

### Services and application structure

A service usually has a small `main` that parses configuration, acquires
resources, starts the server and installs shutdown handlers. Keep the domain
pure and pass a clock, random source and repository as arguments. Use a
structured logging library and one request id. For HTTP, choose a maintained
server library and test the actual handler with the real router; a WAI
application is not a deployment.

`warp` is a common server engine; `servant` describes typed APIs; `yesod` is a
larger framework. The choice changes routing and testing, not the need for
timeouts, body limits, authentication and graceful shutdown.

## Testing and debugging

Use example tests for behaviour and properties for invariants. `tasty`,
`tasty-hunit` and `tasty-quickcheck` compose in one runner; `HUnit` and
`QuickCheck` can be used directly.

```haskell
import Test.Tasty
import Test.Tasty.HUnit

tests :: TestTree
tests = testCase "rejects port zero" $
  parsePort "0" @?= Left (InvalidPort "0")
```

Property tests are valuable for parsers, serializers and arithmetic. A property
that only checks `decode . encode == id` can pass on a lossy schema; add
round-trip cases for invalid and boundary values.

```bash
cabal test all --test-show-details=direct
cabal repl
ghci app/Main.hs
```

In GHCi, use `:info`, `:type`, `:set -fbreak-on-exception`, `:trace` and
`:history` for a first look. For a running program, build with profiling and
event logging, then inspect the heap:

```bash
cabal build --enable-profiling
./acme-service +RTS -N -s -p -RTS
./acme-service +RTS -N -s -hy -RTS
```

The exact output depends on the GHC version and the workload. `-p` produces a
time profile only in a profiling build; `-hy` produces a heap profile. Neither
is a benchmark, and a short run does not show steady-state allocation.

## Security

- Treat deserialization as code and data input. Do not use `Show`/`Read` as a
  wire format or `unsafePerformIO` to hide a side effect in a pure API.
- Never use `unsafeCoerce`, `Obj.magic`-style tricks or a raw pointer to bypass
  a type boundary without a proof and a test.
- Pin and review dependencies from Hackage; a package can run arbitrary code at
  build time through a custom `Setup.hs`.
- Keep secrets out of source, logs and exception messages. Redact headers,
  connection strings and tokens at the logger.
- Set request body limits, timeouts and concurrency bounds at the server edge.
  A lazy request body can retain more memory than its declared length suggests.
- Use `cryptonite` or another maintained library for cryptography. Do not build
  a protocol from primitives in application code.
- Check file paths and archive extraction for traversal. Decode text explicitly;
  invalid UTF-8 is a normal input, not an exception to ignore.

## Performance

Haskell performance is usually allocation, strictness and scheduling:

| Symptom | Likely cause | Check |
| --- | --- | --- |
| RSS grows with input | Lazy accumulator, retained thunk or unbounded queue | Heap profile with `-hy`; force intermediate values |
| CPU high with low allocation | Inefficient list traversal or repeated `length` | Time profile; rewrite as a single strict fold |
| Slow startup | Large top-level structure or excessive specialization | Measure initialisation separately; avoid eager global work |
| Poor multicore use | Missing `-threaded` or one capability | Run with `+RTS -N`; check runtime stats |
| Long compile after a small change | Inlining and specialization across modules | Measure module builds; add `{-# NOINLINE #-}` only with evidence |
| Memory spike during decode | Whole-file `ByteString` or strict `Text` conversion | Stream and chunk; set a maximum size |

Use `Text`/`ByteString` instead of `String` on hot paths. Avoid `foldl` for
numeric accumulation; use `foldl'` or a strict container. `Vector` and
`unordered-containers` often beat lists and `Map` for random access. Add strict
fields to long-lived records when a thunk can retain a large closure.

Compile release binaries with `-O2` and the runtime flags the application needs,
then test that binary. GHC's optimizer can change space behaviour as well as
speed; a benchmark of `runghc` or GHCi is not evidence about the release build.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `Prelude.head: empty list` | Partial function on an empty input | Pattern match or use a total function with an explicit error |
| Process killed for memory | Lazy accumulator or unbounded queue | Make the accumulator strict; bound the queue; stream |
| `BlockedIndefinitelyOnMVar` | A thread waits on a lock or MVar that no live thread can fill | Audit lock order and shutdown; use timeout or STM |
| `No instance for ...` | Missing import, ambiguous instance or an orphan conflict | Bring the narrow instance into scope or use a newtype |
| `Could not deduce` after an extension change | Extension changes defaulting or parsing | Isolate the extension; add an explicit type signature |
| Build works locally, binary fails elsewhere | Dynamic libraries, data files or GHC version mismatch | Test the packaged artifact in a clean environment |
| Profiling changes the bug | Optimisation or strictness differs | Reproduce with the release flags; profile the closest build |
| Package solver picks a new plan | Unfrozen dependencies | Commit a freeze file and rebuild in CI |

## Verification

```bash
ghc --version
cabal --version
cabal build all
cabal test all
cabal run acme-service -- --help
cabal check
```

For a service, start the built binary with production-like configuration, request
a health endpoint and send one real request. Confirm the process exits cleanly on
SIGTERM and does not keep background threads alive. For a library, build the
sdist and install it in a fresh project. For FFI, run the C compiler and linker
with the exact flags the package declares; a GHCi session alone is not proof.

No Haskell example on this page was compiled or executed. The commands and code
are research notes for the version the project resolves.

## Sources

- Haskell 2010 Language Report: <https://www.haskell.org/onlinereport/haskell2010/>
- GHC User's Guide: <https://ghc.gitlab.haskell.org/ghc/doc/users_guide/>
- Cabal User Guide: <https://cabal.readthedocs.io/en/stable/>
- Stack documentation: <https://docs.haskellstack.org/en/stable/>
- `stm` package: <https://hackage.haskell.org/package/stm>
- `async` package: <https://hackage.haskell.org/package/async>

## Related

- `references/languages/families/functional.md` — Haskell among the functional
  languages and the shared comparison.
- `references/languages/catalog/language-catalog.md` — where Haskell sits in the
  wider language catalog.
- `references/application-types/backend-services/apis-and-networking.md` —
  service boundaries, HTTP and deployment.
- `references/engineering/testing/testing.md` — test levels, properties and
  evidence limits.
