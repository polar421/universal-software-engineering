---
title: "Frontier systems languages: Carbon, Vale, Jai, Hylo, Hare, C3, Pony, Modula and ATS"
topic: "languages/families/systems-frontier"
scope: "How the newer and research systems languages differ from C, C++, Rust and Zig, what their toolchains actually provide, and when they are safe to use"
status: researched
last_verified: 2026-12-05
confidence: medium
sources:
  - https://docs.carbon-lang.dev/
  - https://vale.dev/
  - https://harelang.org/
  - https://c3-lang.org/
  - https://www.ponylang.io/
  - https://chapel-lang.org/
  - https://terralang.org/
related:
  - references/languages/families/systems-niche.md
  - references/languages/c/c.md
  - references/languages/rust/rust.md
---

# Frontier systems languages

The systems-language space is not a queue of C++ replacements waiting to be
adopted. It contains production options (Chapel, Pony in niche roles), languages
with real compilers and small ecosystems (Hare, C3), vendor research projects
(Carbon, Hylo, Vale), a private beta (Jai), and historical languages that still
run critical code (Modula-2/3, Oberon, Component Pascal). The engineering
question is not “which is newest” but “which compiler, debugger, package set and
platform support exist for this product”.

Dedicated coverage of Zig, D, Odin, Nim, V, Crystal, Ada/SPARK and Fortran is in
`references/languages/families/systems-niche.md`; this page covers the remainder.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Readiness labels](#readiness-labels)
- [Carbon](#carbon)
- [Vale](#vale)
- [Jai](#jai)
- [Hylo](#hylo)
- [Hare](#hare)
- [C3](#c3)
- [Pony](#pony)
- [Modula-2 and Modula-3](#modula-2-and-modula-3)
- [Oberon and Component Pascal](#oberon-and-component-pascal)
- [ATS](#ats)
- [Chapel](#chapel)
- [Terra](#terra)
- [ISPC](#ispc)
- [Comparison](#comparison)
- [Adoption rules](#adoption-rules)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A repository or job posting names one of these languages.
- Evaluating a new systems language for a component with a long maintenance life.
- Researching memory models, effects or formal verification.
- Porting a prototype or academic project into production.
- Deciding whether a language is ready for a team, not just for a demo.

For mainstream choices read `references/languages/rust/rust.md`, `c.md`, `cpp.md` and
`systems-niche.md`. For build/link mechanics read
`references/engineering/tooling/compilers-and-linking.md`.

## Readiness labels

| Label | Meaning | Production use |
| --- | --- | --- |
| Production-capable | Stable compiler, releases, packaging, active users | May adopt with normal risk assessment |
| Niche production | Works, but small ecosystem or limited platforms | Adopt only with in-house expertise |
| Experimental | Research compiler, unstable APIs, no compatibility promise | Prototype/research only |
| Private/closed | No public toolchain or licence | Not an option for most teams |
| Historical | Compiler and code exist, little active development | Maintain, do not start new work |

“Production-capable” is not an endorsement. A language can be stable and still be
wrong for a team that cannot hire for it or debug its runtime at 03:00.

## Carbon

Carbon is a Google-led experimental successor to C++ designed for migration and
C++ interoperability. It is not a drop-in C++ compiler and has no production
support promise.

- **Model:** value types, generics, classes, explicit `impl`, C++ interop via a
  bridge; aims to reuse C++ libraries rather than rewrite them.
- **Toolchain:** Bazel-based build from the Carbon repository; the online
  toolchain explorer is useful for syntax experiments.
- **Use today:** language research, evaluating migration strategy, contributing
  to the design.
- **Do not:** ship a product on it or promise C++ ABI compatibility you have not
  tested.
- **Watch:** syntax and standard-library APIs change; snippets from blog posts
  age quickly.

## Vale

Vale is an experimental systems language built around generational references
and ownership without a tracing GC. It targets memory safety with C-like control
and has a small community.

- **Model:** ownership and borrowing with “generational references” intended to
  make use-after-free detectable; regions and constraints.
- **Toolchain:** build from source; no broad package-manager availability.
- **Use today:** research into memory models, prototypes, language design.
- **Do not:** assume a stable ABI, a mature debugger or a production package
  ecosystem.
- **Watch:** the language has changed substantially across design iterations;
  verify every API against the current repository.

## Jai

Jai is Jonathan Blow's closed-beta systems/game language. It is known for
compile-time code execution, a built-in build system and a data-oriented
workflow, but it is not publicly downloadable.

- **Model:** imperative systems language with powerful compile-time execution,
  structs, polymorphic procedures and no mandatory GC.
- **Toolchain:** private beta; no public licence or release channel. Treat any
  “Jai tutorial” as describing a specific beta build.
- **Use today:** not a practical option unless you are in the beta.
- **Do not:** plan a product or hiring pipeline around unavailable tooling.
- **Watch:** community claims about features may be outdated or NDA-limited.

## Hylo

Hylo (formerly Val) is an experimental language exploring mutable value semantics
and ownership without a borrow checker in the Rust sense. Its compiler is
implemented in Swift.

- **Model:** values, `subscript`/`let`/`inout` access, projections, strong
  compile-time aliasing rules; aims for safety and performance.
- **Toolchain:** build the compiler from the Hylo repository with a Swift
  toolchain; no stable package ecosystem.
- **Use today:** research and language experiments.
- **Do not:** assume source or ABI stability, or broad platform support.
- **Watch:** the project renamed from Val; old links and syntax may not apply.

## Hare

Hare is a small, statically typed systems language with a C-like model, manual
memory management and a standard library designed for Linux/Unix. Its compiler
and tooling are intentionally minimal.

- **Model:** no hidden allocations, explicit error handling via tagged unions
  (`!` and `?`), slices, modules; no generics or classes.
- **Toolchain:** `hare`/`harec` built from source or distribution packages;
  `hare build`, `hare run`, `hare test`.
- **Platforms:** Linux and some BSDs; Windows support is not a first-class target.
- **Use today:** small Linux daemons, CLI tools and systems experiments where a
  tiny language and C interop are attractive.
- **Do not:** expect a large crate ecosystem, Windows parity or stable ABI
  guarantees across compiler versions.
- **Watch:** the standard library and language are still evolving; pin the
  compiler version in CI.

```hare
use fmt;
use os;

export fn main() void = {
    fmt::println("hello from Hare")!;
    os::exit(0);
};
```

Build with `hare build -o hello .` and test with `hare test`. The `!` propagates
an error; `?` is the error-union operator. There is no garbage collector, so
ownership of allocations is explicit.

## C3

C3 is a C-like language with modules, slices, generics, `defer`, optionals and
LLVM-based compilation. It aims to be a pragmatic evolution of C rather than a
new paradigm.

- **Model:** value types, modules, compile-time reflection, error handling with
  optional results, contracts; C ABI interop.
- **Toolchain:** `c3c` release binaries; `c3c compile`, `c3c run`, `c3c test`.
- **Platforms:** Linux, Windows, macOS; cross-compilation supported by the
  compiler.
- **Use today:** small native tools and games where C interop and a modern
  standard library matter.
- **Do not:** assume C++-level ecosystem or long-term ABI stability; the
  language is still pre-1.0 in practice.
- **Watch:** breaking changes between compiler releases; read the release notes.

## Pony

Pony is an actor-model language with a capability-safe type system and a
garbage collector that never stops the world. It compiles with LLVM.

- **Model:** actors communicate by asynchronous messages; reference capabilities
  (`iso`, `val`, `ref`, `box`, `trn`, `tag`) make data races a type error;
  causal messaging and backpressure are part of the runtime.
- **Toolchain:** `ponyc` packages/Docker images; `ponyc` then run the binary;
  `pony test` via the standard library test framework.
- **Platforms:** Linux, macOS, Windows support has varied; verify the current
  target matrix before committing.
- **Use today:** message-passing services, simulations and concurrency-heavy
  tools where the actor model fits.
- **Do not:** expect a mainstream package ecosystem or easy hiring.
- **Watch:** actor memory retention, message ordering assumptions and runtime
  scheduler tuning.

## Modula-2 and Modula-3

Modula-2 is a Pascal-lineage systems language with modules, separate
definition/implementation files and strong type checking. GNU Modula-2 (`gm2`)
is part of GCC and can target the same platforms as GCC.

```modula2
MODULE Hello;
IMPORT STextIO;
BEGIN
  STextIO.WriteString("hello from Modula-2");
  STextIO.WriteLn;
END Hello.
```

Build with `gm2 -o hello hello.mod` where GNU Modula-2 is installed. The language
is stable and small; the ecosystem is mostly legacy and academic. Modula-3 added
objects, exceptions, threads and garbage collection; CM3 is the main surviving
implementation, and new production use is rare.

- **Use today:** maintaining existing Modula code, teaching modules and strong
  typing, writing tiny native tools with GCC.
- **Do not:** start a new product expecting a modern package manager, IDE support
  or a hiring pool.
- **Watch:** dialect differences (PIM vs ISO Modula-2), library availability and
  compiler-specific extensions.

## Oberon and Component Pascal

Oberon is Wirth's minimal systems language, closely tied to the Oberon System.
Oberon-07 is the current small dialect; `obnc` compiles Oberon-07 to C. Component
Pascal is a commercial descendant used by the BlackBox Component Builder, a
Windows component framework.

- **Use today:** teaching, language history, small trustworthy tools, maintaining
  BlackBox applications.
- **Toolchain:** `obnc` for Oberon-07; BlackBox for Component Pascal on Windows.
- **Do not:** assume cross-platform GUI support, modern package management or
  active security maintenance.
- **Watch:** the Oberon System is not a general-purpose OS for production; keep
  generated C and runtime dependencies auditable.

## ATS

ATS is a statically typed language combining dependent types, linear types and
C-level memory control. ATS2/ATS3 compile via C; the type system can prove
properties but has a steep learning curve.

- **Model:** datatypes, proofs, views, linear resources, templates; can call C
  directly.
- **Toolchain:** ATS2 (`patsopt`/`atscc`) or ATS3 (`patsopt`), built from source
  or packaged in some distributions.
- **Use today:** verified systems components, research, safety-critical
  experiments where proofs are worth the cost.
- **Do not:** expect a large library ecosystem, quick onboarding or mainstream
  tooling.
- **Watch:** proof obligations can dominate development time; separate the
  verified core from the rest of the product.

## Chapel

Chapel is a parallel programming language for productive high-performance
computing. It supports data-parallel arrays, task parallelism, locales and
multi-locale execution on clusters.

```chapel
config const n = 1024;
var x: [1..n] real;
forall i in x.domain do
  x[i] = i:real;
writeln(+ reduce x);
```

Install from the Chapel releases, Spack or a distribution package; compile with
`chpl --fast axpy.chpl -o axpy`. The `--fast` flag enables optimisations and
disables some checks; use it for performance runs, not for initial correctness.

- **Use today:** HPC prototypes, array-heavy simulations, teaching parallel
  programming, replacing MPI+OpenMP glue where the ecosystem fits.
- **Do not:** assume broad library support or easy integration with every GPU
  backend; vendor toolchains and cluster modules matter.
- **Watch:** locale/oversubscription settings, `--fast` semantics and
  communication cost in multi-locale runs.

## Terra

Terra is a low-level language embedded in Lua, designed for metaprogramming and
generating high-performance code. Lua scripts generate Terra functions at compile
time; LLVM compiles them.

- **Model:** Terra functions with explicit types and LLVM JIT/AOT; Lua for
  staging and code generation; C ABI interop.
- **Toolchain:** build Terra from source against LLVM and LuaJIT; `terra` REPL
  and `terralang` build integration.
- **Use today:** research, DSLs, numerical code generation, performance
  experiments.
- **Do not:** expect a stable package ecosystem, Windows-first tooling or
  mainstream debugging.
- **Watch:** LLVM version coupling, JIT/AOT differences and generated-code
  debuggability.

## ISPC

ISPC is an SPMD language for CPU SIMD. It is covered in detail in
`references/languages/families/gpu-and-accelerator.md`; the short version is that it
compiles a C-like `foreach` program to vector instructions and is useful when a
scalar C/C++ loop is the bottleneck and a GPU port is not justified.

## Comparison

| Language | Memory model | Compiler | Platforms | Readiness | Best honest use |
| --- | --- | --- | --- | --- | --- |
| Carbon | Manual/ownership, C++ interop | Bazel/LLVM | Linux (experimental) | Experimental | C++ migration research |
| Vale | Generational references | LLVM | Linux/macOS (varies) | Experimental | Memory-model research |
| Jai | Manual, compile-time | Private | Windows/Linux (beta) | Private | Not publicly available |
| Hylo | Mutable value semantics | Swift/LLVM | Linux/macOS | Experimental | Aliasing/value research |
| Hare | Manual | Hare compiler | Linux/BSD | Niche production | Small Unix tools |
| C3 | Manual, defer/optionals | LLVM | Linux/Windows/macOS | Niche production | C-like native tools |
| Pony | Actor + GC, capabilities | LLVM | Linux/macOS (verify Windows) | Niche production | Message-passing services |
| Modula-2 | Manual | GNU Modula-2 | GCC platforms | Historical | Maintenance/teaching |
| Modula-3 | GC | CM3 | Linux/Windows | Historical | Legacy maintenance |
| Oberon | Manual/GC variants | obnc/BlackBox | Linux/Windows | Historical | Teaching/maintenance |
| Component Pascal | GC | BlackBox | Windows | Historical | BlackBox maintenance |
| ATS | Linear/dependent types | ATS2/3 → C | Linux/macOS | Research | Verified components |
| Chapel | Global/local memory | Chapel compiler | Linux clusters | Production-capable (HPC) | Parallel numerical code |
| Terra | Manual/LLVM | Terra | Linux/macOS | Research | Staged code generation |
| ISPC | Manual/SPMD | ISPC/LLVM | Linux/Windows/macOS | Production-capable | CPU SIMD kernels |

## Adoption rules

Adopt a frontier language only when all of these hold:

1. The compiler has reproducible releases and a licence you can live with.
2. The target platforms are actually supported, including the debugger and
   profiler you need.
3. You can build and test it in CI without a snowflake machine.
4. At least two team members can maintain it, or the component is isolated enough
   to replace.
5. The interoperability boundary is explicit and tested.
6. You have a migration or exit plan for when the project stalls.

For a one-off tool, the bar can be lower. For a product with a five-year support
window, “the compiler exists” is not enough.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Build breaks after compiler update | Pre-1.0 language/API churn | Pin compiler; read release notes; test upgrades |
| No debugger support | Immature DWARF/tooling | Budget for printf/LLVM tools or choose another language |
| C interop crashes | ABI/ownership mismatch | Use the documented C ABI; test struct layout |
| Package missing for target | Small ecosystem | Vendor source; avoid depending on unmaintained libraries |
| Proof work dominates | Dependent types used everywhere | Isolate verified core; use simpler types elsewhere |
| Multi-locale performance poor | Communication dominates | Measure locales/oversubscription; restructure data |

## Verification

1. Compile and run a small program with the documented compiler version.
2. Build on every target platform, including the debugger/profiler path.
3. Test the C ABI boundary with a known C harness.
4. Run the language's test framework and a sanitizer where available.
5. Read the licence and support policy before adopting.

No example on this page was compiled on this host. It has no Hare, C3, Pony,
Chapel, Terra or ATS toolchain; the snippets are documented starting points.

## Sources

- Carbon language documentation.
- Vale documentation and repository.
- Hare language site and standard library.
- C3 language documentation.
- Pony language documentation.
- GNU Modula-2 and CM3 project pages.
- Oberon/obnc and BlackBox documentation.
- ATS documentation.
- Chapel documentation.
- Terra language documentation.
- ISPC documentation.

## Related

- `references/languages/families/systems-niche.md` for Zig, D, Odin, Nim, V, Crystal, Ada and Fortran.
- `references/languages/c/c.md` for the ABI and memory model these languages interoperate with.
- `references/engineering/testing/testing.md` for proving a new toolchain is reliable in CI.
