---
title: "Language index: capability, toolchain, platform and coverage"
topic: "indexes/languages"
scope: "Searchable index from language to primary uses, application types, platforms, runtime/compiler, build tooling, official docs, corpus page and research status"
status: verified
last_verified: 2026-12-05
confidence: high
sources: []
related:
  - references/languages/catalog/language-catalog.md
  - indexes/frameworks.md
---

# Language index

Use this table when a task names a language or when choosing one for an
application type. `Page` is where the corpus actually discusses it; `Status`
says whether that is a dedicated reference, a family page or a catalog summary.
No row is a claim that the language is suitable for every use listed.

Legend: **D** dedicated reference · **F** family reference with substantial
section · **C** catalog summary only · date is the last corpus check.

## Systems, compiled and native

| Language | Primary uses / app types | Platforms | Compiler / runtime | Build / package | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| C | OS, firmware, libraries, CLI, FFI | Linux, Windows, macOS, embedded | gcc, clang, MSVC | Make, CMake, Meson | [docs](https://en.cppreference.com/w/c) | `references/languages/c/c.md` | D 2026-12-05 |
| C++ | games, desktop, HPC, services, native libs | Linux, Windows, macOS | gcc, clang, MSVC | CMake, Meson, Bazel | [docs](https://isocpp.org/) | `references/languages/cpp/cpp.md` | D 2026-12-05 |
| Rust | CLI, services, GUI, embedded, native libs | Linux, Windows, macOS, embedded | rustc, cargo | Cargo | [docs](https://doc.rust-lang.org/) | `references/languages/rust/rust.md` | D 2026-12-05 |
| Zig | systems, cross-compilation, C interop | Linux, Windows, macOS | zig | build.zig, zig cc | [docs](https://ziglang.org/documentation/) | `references/languages/families/systems-niche.md` | F 2026-12-05 |
| D | systems, tooling, native apps | Linux, Windows, macOS | dmd, ldc, gdc | dub | [docs](https://dlang.org/) | `references/languages/families/systems-niche.md` | F 2026-12-05 |
| Odin | games, tools, systems | Linux, Windows, macOS | odin | build driver | [docs](https://odin-lang.org/docs/) | `references/languages/families/systems-niche.md` | F 2026-12-05 |
| Nim | CLI, services, desktop, systems | Linux, Windows, macOS | nim | nimble | [docs](https://nim-lang.org/documentation.html) | `references/languages/families/systems-niche.md` | F 2026-12-05 |
| V | small native apps, tools | Linux, Windows, macOS | v | vpm | [docs](https://docs.vlang.io/) | `references/languages/families/systems-niche.md` | F 2026-12-05 |
| Crystal | Ruby-like compiled services/CLI | Linux, macOS | crystal | shards | [docs](https://crystal-lang.org/docs/) | `references/languages/families/systems-niche.md` | F 2026-12-05 |
| Carbon | C++ migration research | Linux (experimental) | Carbon toolchain | Bazel | [docs](https://docs.carbon-lang.dev/) | `references/languages/families/systems-frontier.md` | F 2026-12-05 |
| Vale | memory-model research | Linux/macOS (varies) | Vale/LLVM | source build | [docs](https://vale.dev/) | `references/languages/families/systems-frontier.md` | F 2026-12-05 |
| Jai | game/systems (private beta) | Windows/Linux beta | private | private | [primer](https://github.com/BSVino/JaiPrimer) | `references/languages/families/systems-frontier.md` | F 2026-12-05 |
| Hylo | value-semantics research | Linux/macOS | Swift/LLVM | source build | [docs](https://www.hylo-lang.org/) | `references/languages/families/systems-frontier.md` | F 2026-12-05 |
| Hare | Unix CLI/daemons | Linux/BSD | harec/hare | hare build | [docs](https://harelang.org/documentation/) | `references/languages/families/systems-frontier.md` | F 2026-12-05 |
| C3 | native CLI/tools/games | Linux, Windows, macOS | c3c/LLVM | c3c | [docs](https://c3-lang.org/) | `references/languages/families/systems-frontier.md` | F 2026-12-05 |
| Pony | actor services, simulations | Linux, macOS (verify Windows) | ponyc/LLVM | ponyc | [docs](https://www.ponylang.io/learn/) | `references/languages/families/systems-frontier.md` | F 2026-12-05 |
| Modula-2 | legacy systems, teaching | GCC platforms | gm2 | Make | [docs](https://www.nongnu.org/gm2/) | `references/languages/families/systems-frontier.md` | F 2026-12-05 |
| Modula-3 | legacy systems | Linux, Windows | CM3 | CM3 build | [docs](https://github.com/modula3/cm3) | `references/languages/families/systems-frontier.md` | F 2026-12-05 |
| Oberon / Component Pascal | teaching, legacy components | Linux, Windows | obnc, BlackBox | obnc/BlackBox | [docs](https://www.projectoberon.net/) | `references/languages/families/systems-frontier.md` | F 2026-12-05 |
| ATS | verified systems components | Linux, macOS | ATS2/ATS3 | atscc | [docs](https://ats-lang.github.io/) | `references/languages/families/systems-frontier.md` | F 2026-12-05 |
| Chapel | HPC, parallel numerical | Linux clusters | chpl | chpl, Spack | [docs](https://chapel-lang.org/docs/) | `references/languages/families/systems-frontier.md` | F 2026-12-05 |
| Terra | staged code generation | Linux, macOS | Terra/LLVM | terra | [docs](https://terralang.org/) | `references/languages/families/systems-frontier.md` | F 2026-12-05 |
| ISPC | CPU SIMD kernels | Linux, Windows, macOS | ispc/LLVM | ispc | [docs](https://ispc.github.io/) | `references/languages/families/gpu-and-accelerator.md` | F 2026-12-05 |
| Ada / SPARK | safety-critical, aerospace, rail | Linux, Windows, embedded | GNAT, gprbuild | GPRbuild | [docs](https://www.adacore.com/documentation) | `references/languages/families/systems-niche.md` | F 2026-12-05 |
| Fortran | numerical HPC, climate, physics | Linux, Windows, macOS | gfortran, ifx, flang | CMake, Make | [docs](https://fortran-lang.org/) | `references/languages/families/systems-niche.md` | F 2026-12-05 |
| Assembly | boot, intrinsics, reverse engineering | per-ISA | gas, nasm, llvm-mc | Make/CMake | [docs](https://sourceware.org/binutils/docs/as/) | `references/languages/families/systems-niche.md` | F 2026-12-05 |

## JVM, .NET and managed platforms

| Language | Primary uses / app types | Platforms | Compiler / runtime | Build / package | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Java | services, Android, data, desktop | JVM (all OS) | javac, JVM | Gradle, Maven | [docs](https://dev.java/learn/) | `references/libraries/jvm/jvm.md` | D 2026-12-05 |
| Kotlin | Android, services, multiplatform | JVM, Android, native, JS | kotlinc | Gradle | [docs](https://kotlinlang.org/docs/) | `references/languages/families/java-kotlin.md` | D 2026-12-05 |
| Scala | data, distributed, FP services | JVM, JS, native | scalac | sbt, Scala CLI, Mill | [docs](https://docs.scala-lang.org/) | `references/languages/families/jvm-scala-groovy.md` | F 2026-12-05 |
| Groovy | Gradle, scripting, JVM services | JVM | groovyc | Gradle, Grails | [docs](https://groovy-lang.org/documentation.html) | `references/languages/families/jvm-scala-groovy.md` | F 2026-12-05 |
| Clojure | data services, REPL-driven apps | JVM, JS, CLR | Clojure runtime | deps.edn, Leiningen | [docs](https://clojure.org/reference/documentation) | `references/languages/families/functional.md` | F 2026-12-05 |
| JRuby / Jython | Ruby/Python on JVM, Java interop | JVM | JRuby, Jython | Maven/Gradle, gem/pip | [docs](https://www.jruby.org/) | `references/libraries/jvm/jvm.md` | F 2026-12-05 |
| Frege / Eta | Haskell-like JVM languages | JVM | Frege, Eta | Gradle/Maven | [docs](https://github.com/Frege/frege) | `references/libraries/jvm/jvm.md` | C 2026-12-05 |
| C# | services, desktop, games, CLI | Linux, Windows, macOS | Roslyn, CLR | dotnet, MSBuild, NuGet | [docs](https://learn.microsoft.com/dotnet/csharp/) | `references/libraries/dotnet/dotnet.md` | D 2026-12-05 |
| F# | functional .NET, data, services | Linux, Windows, macOS | F# compiler, CLR | dotnet, MSBuild | [docs](https://learn.microsoft.com/dotnet/fsharp/) | `references/libraries/dotnet/dotnet.md` | F 2026-12-05 |
| Visual Basic .NET (VB.NET) | line-of-business .NET | Windows, Linux | VB compiler, CLR | dotnet, MSBuild | [docs](https://learn.microsoft.com/dotnet/visual-basic/) | `references/libraries/dotnet/dotnet.md` | F 2026-12-05 |
| Visual Basic 6 | legacy Windows desktop/COM | Windows (legacy) | VB6 IDE/runtime | VB6 IDE/MSI | [docs](https://learn.microsoft.com/previous-versions/visualstudio/visual-basic-6/visual-basic-6.0-documentation) | `references/languages/families/legacy-emerging.md` | F 2026-12-05 |
| C++/CLI | native/managed interop on Windows | Windows | MSVC/CLR | MSBuild | [docs](https://learn.microsoft.com/cpp/dotnet/dotnet-programming-with-cpp-cli-visual-cpp) | `references/libraries/dotnet/dotnet.md` | F 2026-12-05 |
| PowerShell | automation, Windows/Linux ops | Linux, Windows, macOS | pwsh | PSGallery, modules | [docs](https://learn.microsoft.com/powershell/) | `references/languages/families/scripting.md` | F 2026-12-05 |
| Delphi / Object Pascal | Windows/Linux desktop, LOB | Windows, Linux, macOS | Delphi, FPC | MSBuild, Lazarus | [docs](https://docwiki.embarcadero.com/RADStudio/) | `references/languages/families/legacy-emerging.md` | F 2026-12-05 |
| Swift | Apple apps, server | macOS, iOS, Linux | swiftc | SwiftPM, Xcode | [docs](https://www.swift.org/documentation/) | `references/application-types/mobile/apple.md` | D 2026-12-05 |
| Objective-C | Apple legacy, interop | macOS, iOS | clang | Xcode, CocoaPods | [docs](https://developer.apple.com/documentation/objectivec) | `references/languages/families/swift-objective-c.md` | F 2026-12-05 |

## General application, scripting and automation

| Language | Primary uses / app types | Platforms | Compiler / runtime | Build / package | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Python | automation, web, data, AI, CLI | Linux, Windows, macOS | CPython, PyPy | uv, pip, poetry | [docs](https://docs.python.org/3/) | `references/languages/python/python.md` | D 2026-12-05 |
| Go | services, CLI, network daemons | Linux, Windows, macOS | gc | Go modules | [docs](https://go.dev/doc/) | `references/languages/go/go.md` | D 2026-12-05 |
| Ruby | Rails, scripting, DSLs | Linux, Windows, macOS | MRI, JRuby, TruffleRuby | Bundler, gem | [docs](https://www.ruby-lang.org/en/documentation/) | `references/languages/families/php-ruby.md` | F 2026-12-05 |
| PHP | web backends, CMS, CLI | Linux, Windows, macOS | PHP-FPM, CLI | Composer | [docs](https://www.php.net/docs.php) | `references/languages/families/php-ruby.md` | F 2026-12-05 |
| Dart | Flutter, web, server | mobile, web, desktop | Dart VM, AOT | pub, Flutter | [docs](https://dart.dev/guides) | `references/application-types/mobile/mobile.md` | F 2026-12-05 |
| Lua | embedding, game scripting, Neovim | Linux, Windows, macOS | Lua, LuaJIT | LuaRocks | [docs](https://www.lua.org/docs.html) | `references/languages/families/scripting.md` | F 2026-12-05 |
| Perl | text processing, ops, legacy | Linux, Windows, macOS | perl | cpanm | [docs](https://perldoc.perl.org/) | `references/languages/families/scripting.md` | F 2026-12-05 |
| Raku | text, concurrency, Perl successor | Linux, macOS, Windows | Rakudo | zef | [docs](https://docs.raku.org/) | `references/languages/families/scripting.md` | C 2026-12-05 |
| Tcl | EDA, test automation, embedding | Linux, Windows, macOS | tclsh | teacup | [docs](https://www.tcl.tk/doc/) | `references/languages/families/scripting.md` | F 2026-12-05 |
| Bash | Linux automation, CI | Linux, macOS, WSL | bash | distro packages | [docs](https://www.gnu.org/software/bash/manual/) | `references/application-types/cli/cli-applications.md` | F 2026-12-05 |
| Fish | interactive shell, scripting | Linux, macOS | fish | fisher | [docs](https://fishshell.com/docs/current/) | `references/languages/families/scripting.md` | F 2026-12-05 |
| Zsh | interactive shell, scripting | Linux, macOS | zsh | distro/plugin managers | [docs](https://zsh.sourceforge.io/Doc/) | `references/languages/families/scripting.md` | F 2026-12-05 |
| AWK | field/text processing | POSIX systems | gawk, mawk, awk | distro packages | [docs](https://www.gnu.org/software/gawk/manual/) | `references/languages/families/scripting.md` | F 2026-12-05 |
| Nushell | structured-data shell | Linux, Windows, macOS | nu | cargo/distro | [docs](https://www.nushell.sh/book/) | `references/languages/families/scripting.md` | C 2026-12-05 |
| xonsh | Python-powered shell | Linux, Windows, macOS | xonsh | pip | [docs](https://xon.sh/) | `references/languages/families/scripting.md` | C 2026-12-05 |
| Elvish | shell with structured values | Linux, macOS | elvish | source/distro | [docs](https://elv.sh/) | `references/languages/families/scripting.md` | C 2026-12-05 |
| AutoHotkey | Windows desktop automation | Windows | AutoHotkey v2 | compiled script | [docs](https://www.autohotkey.com/docs/v2/) | `references/languages/families/scripting.md` | F 2026-12-05 |
| AppleScript / JXA | macOS automation | macOS | osascript | script bundles | [docs](https://developer.apple.com/library/archive/documentation/AppleScript/) | `references/languages/families/scripting.md` | C 2026-12-05 |
| BeanShell | JVM scripting, legacy | JVM | BeanShell | jar | [docs](https://beanshell.github.io/) | `references/libraries/jvm/jvm.md` | C 2026-12-05 |

## Web, component and compile-to-JS

| Language | Primary uses / app types | Platforms | Compiler / runtime | Build / package | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| JavaScript | web, Node, extensions, CLI | browser, Node, Deno, Bun | V8/JSC/SpiderMonkey | npm, pnpm, Vite | [docs](https://developer.mozilla.org/docs/Web/JavaScript) | `references/languages/families/javascript-typescript.md` | D 2026-12-05 |
| TypeScript | typed web/Node apps, extensions | browser, Node, Bun | tsc, bundlers | npm, Vite | [docs](https://www.typescriptlang.org/docs/) | `references/languages/families/javascript-typescript.md` | D 2026-12-05 |
| HTML | documents, web UI | browser | browser parser | validators | [docs](https://developer.mozilla.org/docs/Web/HTML) | `references/languages/families/html-css-wasm.md` | F 2026-12-05 |
| CSS | web layout/presentation | browser | browser engine | PostCSS, Lightning CSS | [docs](https://developer.mozilla.org/docs/Web/CSS) | `references/languages/families/html-css-wasm.md` | F 2026-12-05 |
| WebAssembly | portable compiled modules | browser, server, edge | wasm runtimes | wasm-bindgen, Emscripten, WASI SDK | [docs](https://webassembly.org/) | `references/languages/families/html-css-wasm.md` | F 2026-12-05 |
| AssemblyScript | TypeScript-like Wasm | browser, Node | asc | npm | [docs](https://www.assemblyscript.org/) | `references/application-types/web/component-languages.md` | F 2026-12-05 |
| JSX / TSX | component UI | browser, SSR | Babel/esbuild/SWC/tsc | framework bundler | [docs](https://react.dev/learn/writing-markup-with-jsx) | `references/application-types/web/component-languages.md` | F 2026-12-05 |
| Vue SFC | component UI | browser, SSR | Vue compiler | Vite | [docs](https://vuejs.org/guide/scaling-up/sfc.html) | `references/application-types/web/component-languages.md` | F 2026-12-05 |
| Svelte | compiled UI | browser, SSR | Svelte compiler | Vite | [docs](https://svelte.dev/docs/svelte/overview) | `references/application-types/web/component-languages.md` | F 2026-12-05 |
| Astro components | content sites, islands | static/SSR | Astro compiler | Astro | [docs](https://docs.astro.build/) | `references/application-types/web/component-languages.md` | F 2026-12-05 |
| MDX | content with components | static/SSR | MDX compiler | framework integration | [docs](https://mdxjs.com/docs/) | `references/application-types/web/component-languages.md` | F 2026-12-05 |
| Elm | browser UI | browser | Elm compiler | elm | [docs](https://guide.elm-lang.org/) | `references/languages/families/functional.md` | F 2026-12-05 |
| PureScript | typed frontend | browser, Node | purs | spago | [docs](https://book.purescript.org/) | `references/languages/families/functional.md` | F 2026-12-05 |
| ReScript | typed JS/React | browser, Node | rescript | npm | [docs](https://rescript-lang.org/docs) | `references/languages/families/functional.md` | F 2026-12-05 |
| Reason | OCaml syntax for JS/native | browser, native | OCaml/dune, esy | npm/opam | [docs](https://reasonml.github.io/docs/en/what-and-why) | `references/languages/families/functional.md` | F 2026-12-05 |
| WGSL | WebGPU shaders | browser | Tint/Naga | WGSL tooling | [docs](https://www.w3.org/TR/WGSL/) | `references/languages/families/gpu-and-accelerator.md` | F 2026-12-05 |

## Functional, logic and proof

| Language | Primary uses / app types | Platforms | Compiler / runtime | Build / package | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Haskell | compilers, finance, services | Linux, Windows, macOS | GHC | cabal, stack | [docs](https://www.haskell.org/documentation/) | `references/languages/families/functional.md` | F 2026-12-05 |
| OCaml | compilers, finance, tooling | Linux, Windows, macOS | ocamlopt | opam, dune | [docs](https://ocaml.org/docs/) | `references/languages/families/functional.md` | F 2026-12-05 |
| Standard ML | teaching, compilers, verification | Linux, Windows, macOS | MLton, SML/NJ | Make/sml | [docs](https://sml-family.org/) | `references/languages/families/functional.md` | F 2026-12-05 |
| Common Lisp | symbolic AI, DSLs | Linux, Windows, macOS | SBCL | ASDF, Quicklisp | [docs](https://common-lisp.net/documentation) | `references/languages/families/functional.md` | F 2026-12-05 |
| Scheme / Racket | teaching, interpreters, DSLs | Linux, Windows, macOS | Guile, Chez, Racket | raco | [docs](https://docs.racket-lang.org/) | `references/languages/families/functional.md` | F 2026-12-05 |
| Erlang | telecom, messaging, fault tolerance | Linux, Windows, macOS | BEAM | rebar3 | [docs](https://www.erlang.org/docs) | `references/languages/families/functional.md` | F 2026-12-05 |
| Elixir | Phoenix, realtime, distributed | Linux, Windows, macOS | BEAM | mix, Hex | [docs](https://elixir-lang.org/docs.html) | `references/languages/families/functional.md` | F 2026-12-05 |
| Gleam | typed BEAM/JS services | BEAM, JS | Gleam compiler | gleam, Hex | [docs](https://gleam.run/documentation/) | `references/languages/families/functional.md` | F 2026-12-05 |
| Roc | functional apps (early) | Linux, macOS | roc | roc | [docs](https://www.roc-lang.org/) | `references/languages/families/functional.md` | F 2026-12-05 |
| Idris 2 | dependent types, verified code | Linux, macOS | Idris 2 | idris2 | [docs](https://idris2.readthedocs.io/) | `references/languages/families/functional.md` | F 2026-12-05 |
| Agda | proofs, verified algorithms | Linux, macOS, Windows | Agda | cabal/opam | [docs](https://agda.readthedocs.io/) | `references/languages/families/functional.md` | F 2026-12-05 |
| Rocq / Coq | proofs, verified software | Linux, Windows, macOS | Rocq/Coq | opam, make | [docs](https://rocq-prover.org/) | `references/languages/families/functional.md` | F 2026-12-05 |
| Lean 4 | proofs, verified math/software | Linux, Windows, macOS | Lean | elan, lake | [docs](https://lean-lang.org/documentation/) | `references/languages/families/functional.md` | F 2026-12-05 |
| Koka | effect-typed libraries | Linux, Windows, macOS | Koka | koka | [docs](https://koka-lang.github.io/koka/doc/) | `references/languages/families/functional.md` | F 2026-12-05 |
| Unison | content-addressed distributed code | Linux, macOS | UCM | UCM | [docs](https://www.unison-lang.org/docs/) | `references/languages/families/functional.md` | F 2026-12-05 |
| Grain | Wasm-first functional apps | browser, Node | Grain | grain | [docs](https://grain-lang.org/docs/) | `references/languages/families/functional.md` | F 2026-12-05 |
| Prolog | logic, rules engines | Linux, Windows, macOS | SWI-Prolog | swipl packs | [docs](https://www.swi-prolog.org/pldoc/) | `references/languages/catalog/language-catalog.md` | C 2026-12-05 |

## Scientific, data and array

| Language | Primary uses / app types | Platforms | Compiler / runtime | Build / package | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| R | statistics, bioinformatics, reporting | Linux, Windows, macOS | R | renv, CRAN | [docs](https://cran.r-project.org/manuals.html) | `references/languages/families/data-scientific.md` | F 2026-12-05 |
| Julia | numerical computing, simulation | Linux, Windows, macOS | Julia/JIT | Pkg | [docs](https://docs.julialang.org/) | `references/languages/families/data-scientific.md` | F 2026-12-05 |
| MATLAB | engineering, control, signal | Linux, Windows, macOS | MATLAB | toolbox/add-ons | [docs](https://www.mathworks.com/help/matlab/) | `references/languages/families/data-scientific.md` | F 2026-12-05 |
| GNU Octave | MATLAB-compatible analysis | Linux, Windows, macOS | Octave | pkg | [docs](https://docs.octave.org/) | `references/languages/families/data-scientific.md` | F 2026-12-05 |
| SAS | regulated statistics | Linux, Windows | SAS | SAS libraries | [docs](https://documentation.sas.com/) | `references/languages/families/data-scientific.md` | F 2026-12-05 |
| Stata | econometrics, surveys | Linux, Windows, macOS | Stata | ado packages | [docs](https://www.stata.com/manuals/) | `references/languages/families/data-scientific.md` | F 2026-12-05 |
| Wolfram Language | symbolic math, modelling | Linux, Windows, macOS | Wolfram Engine | paclets | [docs](https://reference.wolfram.com/language/) | `references/languages/families/data-scientific.md` | F 2026-12-05 |
| Scilab | numerical engineering | Linux, Windows, macOS | Scilab | atoms | [docs](https://www.scilab.org/) | `references/languages/families/data-scientific.md` | C 2026-12-05 |
| GNU Data Language | IDL-compatible analysis | Linux, Windows, macOS | GDL | distro | [docs](https://gnudatalanguage.github.io/) | `references/languages/families/data-scientific.md` | C 2026-12-05 |
| Maple | symbolic mathematics | Linux, Windows, macOS | Maple | packages | [docs](https://www.maplesoft.com/support/help/) | `references/languages/families/data-scientific.md` | C 2026-12-05 |
| Mojo | AI kernels, Python-adjacent | Linux, macOS | Mojo | magic/pixi | [docs](https://docs.modular.com/mojo/) | `references/languages/families/legacy-emerging.md` | F 2026-12-05 |

## Query, graph and observability

| Language | Primary uses / app types | Platforms | Engine / runtime | Tooling | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| SQL | relational apps, analytics | all databases | database engine | psql, sqlcmd, sqlite3 | [docs](https://www.postgresql.org/docs/) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| PL/pgSQL | PostgreSQL procedures | PostgreSQL | PostgreSQL | psql | [docs](https://www.postgresql.org/docs/current/plpgsql.html) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| PL/SQL | Oracle procedures | Oracle | Oracle DB | SQL*Plus/SQLcl | [docs](https://docs.oracle.com/en/database/oracle/oracle-database/) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| T-SQL | SQL Server procedures | SQL Server/Azure SQL | SQL Server | sqlcmd/SSMS | [docs](https://learn.microsoft.com/sql/t-sql/) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| SQLite SQL | embedded storage | all OS | SQLite | sqlite3 | [docs](https://sqlite.org/lang.html) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| DuckDB SQL | analytical local/lake | all OS | DuckDB | duckdb CLI | [docs](https://duckdb.org/docs/) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| GraphQL | API query language | server/client | GraphQL runtime | Apollo, graphql-js | [docs](https://graphql.org/learn/) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| SPARQL | RDF/linked data | server | RDF store | Jena, Blazegraph | [docs](https://www.w3.org/TR/sparql11-query/) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| Cypher | property graph | Neo4j | Neo4j | Browser/cypher-shell | [docs](https://neo4j.com/docs/cypher-manual/current/) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| Gremlin | property graph traversal | TinkerPop | TinkerPop | gremlin console | [docs](https://tinkerpop.apache.org/docs/current/reference/) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| MongoDB query | document data | MongoDB | MongoDB | mongosh | [docs](https://www.mongodb.com/docs/manual/tutorial/query-documents/) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| SurrealQL | document/graph | SurrealDB | SurrealDB | surreal CLI | [docs](https://surrealdb.com/docs/surrealql) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| PartiQL | semi-structured SQL | AWS services | service-specific | AWS CLI/console | [docs](https://partiql.org/) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| InfluxQL / Flux | time series | InfluxDB | InfluxDB | influx CLI | [docs](https://docs.influxdata.com/) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| PromQL | metrics | Prometheus-compatible | Prometheus | promtool | [docs](https://prometheus.io/docs/prometheus/latest/querying/basics/) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| LogQL | logs | Loki | Loki | logcli | [docs](https://grafana.com/docs/loki/latest/query/) | `references/languages/families/query-languages.md` | F 2026-12-05 |
| KQL | Azure telemetry | Azure Data Explorer/Sentinel | Kusto | Kusto Explorer | [docs](https://learn.microsoft.com/azure/data-explorer/kusto/query/) | `references/languages/families/query-languages.md` | F 2026-12-05 |

## Embedded, hardware, GPU and shaders

| Language | Primary uses / app types | Platforms | Compiler / runtime | Tooling | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Embedded C/C++ | firmware, drivers, RTOS | MCU/SoC | arm-none-eabi-gcc, clang | CMake, vendor SDK | [docs](https://interrupt.memfault.com/) | `references/languages/families/embedded-hardware.md` | F 2026-12-05 |
| Embedded Rust | memory-safe firmware | MCU | rustc targets | probe-rs, embassy | [docs](https://docs.rust-embedded.org/book/) | `references/languages/families/embedded-hardware.md` | F 2026-12-05 |
| MicroPython | microcontroller scripting | MCU | MicroPython | mpremote | [docs](https://docs.micropython.org/) | `references/languages/families/embedded-hardware.md` | F 2026-12-05 |
| CircuitPython | education/prototyping | MCU | CircuitPython | circup | [docs](https://docs.circuitpython.org/) | `references/languages/families/embedded-hardware.md` | F 2026-12-05 |
| Verilog / SystemVerilog | digital design, verification | FPGA/ASIC | iverilog, Verilator, vendor | Yosys, simulators | [docs](https://www.verilog.com/) | `references/languages/families/embedded-hardware.md` | F 2026-12-05 |
| VHDL | FPGA/ASIC | FPGA/ASIC | GHDL, vendor | Yosys, Vivado | [docs](https://ghdl.github.io/ghdl/) | `references/languages/families/embedded-hardware.md` | F 2026-12-05 |
| Chisel | generated HDL (Scala) | FPGA/ASIC | Scala, firtool | sbt/Mill | [docs](https://www.chisel-lang.org/) | `references/languages/families/embedded-hardware.md` | F 2026-12-05 |
| Bluespec | rule-based HDL | FPGA/ASIC | bsc | bsc | [docs](https://bluespec.com/) | `references/languages/families/embedded-hardware.md` | F 2026-12-05 |
| SpinalHDL | generated HDL (Scala) | FPGA/ASIC | Scala | sbt | [docs](https://spinalhdl.github.io/SpinalDoc-RTD/) | `references/languages/families/embedded-hardware.md` | F 2026-12-05 |
| eBPF C | tracing, networking, security | Linux | clang BPF target | libbpf, bpftool | [docs](https://docs.ebpf.io/) | `references/languages/families/gpu-and-accelerator.md` | F 2026-12-05 |
| CUDA C++ | NVIDIA GPU compute | Linux, Windows | nvcc | CUDA toolkit, Nsight | [docs](https://docs.nvidia.com/cuda/) | `references/languages/families/gpu-and-accelerator.md` | F 2026-12-05 |
| HIP | AMD/NVIDIA GPU compute | Linux, Windows | hipcc | ROCm | [docs](https://rocm.docs.amd.com/projects/HIP/) | `references/languages/families/gpu-and-accelerator.md` | F 2026-12-05 |
| SYCL | portable C++ accelerators | Linux, Windows | DPC++/AdaptiveCpp | oneAPI/CMake | [docs](https://registry.khronos.org/SYCL/) | `references/languages/families/gpu-and-accelerator.md` | F 2026-12-05 |
| OpenCL C | portable device compute | Linux, Windows, macOS | vendor runtime | OpenCL SDK | [docs](https://registry.khronos.org/OpenCL/) | `references/languages/families/gpu-and-accelerator.md` | F 2026-12-05 |
| GLSL / HLSL / WGSL / MSL (Metal) | shaders | GPU/browser | driver, dxc, Tint/Naga, Xcode | graphics debuggers | [docs](https://registry.khronos.org/OpenGL/specs/gl/GLSLangSpec.4.60.pdf) | `references/languages/families/gpu-and-accelerator.md` | F 2026-12-05 |
| ShaderLab (Unity) | shader wrapper | Unity platforms | Unity shader compiler | Unity editor | [docs](https://docs.unity3d.com/Manual/SL-Shader.html) | `references/languages/families/gpu-and-accelerator.md` | F 2026-12-05 |
| Slang | portable shaders | GPU | slangc | Slang | [docs](https://shader-slang.com/) | `references/languages/families/gpu-and-accelerator.md` | F 2026-12-05 |

## Enterprise, legacy and industry

| Language | Primary uses / app types | Platforms | Compiler / runtime | Tooling | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| COBOL | banking, insurance, government batch | z/OS, Linux, Windows | GnuCOBOL, IBM Enterprise COBOL | JCL, CICS, GnuCOBOL | [docs](https://gnucobol.sourceforge.io/) | `references/languages/families/legacy-emerging.md` | F 2026-12-05 |
| RPG | IBM i business apps | IBM i | ILE RPG | RDi, ACS | [docs](https://www.ibm.com/docs/en/i) | `references/languages/families/enterprise-maintenance.md` | F 2026-12-05 |
| PL/I | z/OS enterprise batch/online | z/OS | Enterprise PL/I | JCL, CICS | [docs](https://www.ibm.com/docs/en/zos) | `references/languages/families/enterprise-maintenance.md` | F 2026-12-05 |
| ABAP | SAP business systems | SAP NetWeaver/S/4HANA | ABAP runtime | ADT, abapGit, ATC | [docs](https://help.sap.com/docs/abap-cloud) | `references/languages/families/enterprise-maintenance.md` | F 2026-12-05 |
| Apex | Salesforce apps | Salesforce | Apex runtime | Salesforce DX | [docs](https://developer.salesforce.com/docs/atlas.en-us.apexcode.meta/apexcode/) | `references/languages/families/enterprise-maintenance.md` | F 2026-12-05 |
| MUMPS / M | healthcare, finance hierarchical DB | Linux, Windows, proprietary | IRIS, YottaDB | vendor tooling | [docs](https://docs.intersystems.com/) | `references/languages/families/enterprise-maintenance.md` | F 2026-12-05 |
| Visual FoxPro | Windows LOB database apps | Windows (legacy) | VFP 9 runtime | VFP IDE/ODBC | [docs](https://learn.microsoft.com/previous-versions/visualstudio/foxpro/) | `references/languages/families/enterprise-maintenance.md` | F 2026-12-05 |
| Progress OpenEdge ABL | business apps, Progress DB | Linux, Windows | OpenEdge | PASOE, Developer Studio | [docs](https://documentation.progress.com/) | `references/languages/families/enterprise-maintenance.md` | F 2026-12-05 |
| PowerBuilder | Windows data-window apps | Windows | Appeon PowerBuilder | PowerBuilder IDE | [docs](https://docs.appeon.com/) | `references/languages/families/enterprise-maintenance.md` | F 2026-12-05 |
| ColdFusion / CFML | web apps | Linux, Windows | Adobe CF, Lucee | CommandBox | [docs](https://helpx.adobe.com/coldfusion/home.html) | `references/languages/families/enterprise-maintenance.md` | F 2026-12-05 |
| Classic ASP | legacy IIS web apps | Windows/IIS | VBScript/JScript | IIS | [docs](https://learn.microsoft.com/previous-versions/iis/6.0-sdk/) | `references/languages/families/enterprise-maintenance.md` | F 2026-12-05 |
| Smalltalk | image-based OO, legacy apps | Linux, Windows, macOS | Pharo, GemStone, VAST | Pharo Launcher | [docs](https://pharo.org/documentation) | `references/languages/families/legacy-emerging.md` | F 2026-12-05 |
| APL / J / K / Q | array programming, finance | Linux, Windows | Dyalog, J, kdb+ | vendor IDEs | [docs](https://www.dyalog.com/) | `references/languages/families/legacy-emerging.md` | F 2026-12-05 |
| Forth | firmware, boot, control | embedded | gforth, vendor | gforth | [docs](https://forth-standard.org/) | `references/languages/families/legacy-emerging.md` | F 2026-12-05 |

## How to use this index

- A dedicated page covers mechanism, toolchain, platform notes and failure modes.
- A family page covers the language with several siblings; read its section and
  the linked comparison.
- A catalog row is a signpost, not deep coverage. Promote it only with real
  mechanism, examples and verification.
- Platform entries describe where the language/runtime is commonly supported, not
  a guarantee for every library. Verify the target toolchain before committing.
- Status dates indicate the last corpus review, not the language's release date.
