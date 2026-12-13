---
title: "Language Catalog: 210+ Languages and How Coverage Works"
topic: "languages/catalog/language-catalog"
scope: "Searchable catalog of actively used, niche and legacy languages, with toolchains, corpus coverage and the procedure for adding a language page"
status: researched
last_verified: 2026-12-04
confidence: medium
sources:
  - https://www.tiobe.com/tiobe-index/
  - https://survey.stackoverflow.co/
  - https://spectrum.ieee.org/top-programming-languages
related:
  - references/languages/families/systems-niche.md
  - references/languages/families/functional.md
  - references/languages/families/legacy-emerging.md
---

# Language Catalog

This is the long tail of the corpus. Languages with dedicated pages are listed
first in each category; the rest are catalog summaries that name the language,
what it is used for, the toolchain you would install, and where to read more.
A row here is not a claim of deep coverage. It is a signpost, and an honest one.

## Contents

- When to use this page
- Coverage labels
- Systems, performance and compiled languages
- JVM, .NET and managed runtimes
- Web, scripting and automation
- Functional and logic languages
- Data, scientific and numerical
- Embedded, HDL and hardware description
- Blockchain and smart contracts
- Query and data-access languages
- Configuration, build and interface-definition languages
- Enterprise, legacy and line-of-business
- Games, graphics and shaders
- Education, visual and esoteric languages
- Choosing a language by constraint
- Adding a language to this corpus
- Deliberate limits
- Sources
- Related

## When to use this page

- A project, job posting or codebase names a language you have not worked in.
- Choosing between languages for a new component.
- Deciding whether a language deserves a dedicated reference page.
- Finding the official documentation for an unfamiliar ecosystem.
- Auditing coverage of this corpus.

For selection by constraint (platform, runtime, team, performance) read
`references/engineering/method/architecture-selection.md` and the platform pages, not this
list alone.

## Coverage labels

| Label | Meaning |
| --- | --- |
| Dedicated page | A full reference in this corpus: mechanism, toolchain, platform notes, failure modes, verification |
| Family page | Covered inside a grouped page with several languages of the same family |
| Catalog summary | Named here with a one-line orientation; no deep coverage yet |
| Deliberately excluded | Mentioned only to explain why it is not covered (esolangs, dead products) |

A language earns a dedicated page when at least three of these hold: it is used
for production work; it has a distinct toolchain or build model; it has
platform-specific packaging or interop rules; its memory or concurrency model
changes design decisions; the corpus receives repeated questions about it.

## Systems, performance and compiled languages

| Language | Primary use | Toolchain | Coverage |
| --- | --- | --- | --- |
| C | Operating systems, embedded, libraries, FFI | gcc, clang, MSVC, CMake | Dedicated: `c.md` |
| C++ | Systems, games, desktop, HPC, finance | gcc, clang, MSVC, CMake | Dedicated: `cpp.md` |
| Rust | Safe systems, CLIs, services, GUI, embedded | rustup, cargo | Dedicated: `rust.md`, `rust-async-and-ffi.md`, `rust-gui.md` |
| Go | Services, CLIs, network daemons | go toolchain, modules | Dedicated: `go.md` |
| Zig | Systems, cross-compilation, C interop | zig build | Dedicated: `systems-niche.md` |
| D | Systems, tooling, native apps | dmd, ldc, gdc, dub | Dedicated: `systems-niche.md` |
| Odin | Systems, games, tooling | odin, vendored collections | Dedicated: `systems-niche.md` |
| Nim | Systems, CLIs, apps | nim, nimble | Dedicated: `systems-niche.md` |
| V | Small compiled apps, experiments | v | Dedicated: `systems-niche.md` |
| Crystal | Ruby-like compiled services | crystal, shards | Dedicated: `systems-niche.md` |
| Carbon | C++ successor experiment | experimental toolchain | Dedicated: `systems-niche.md` |
| Ada | Safety-critical, defence, aerospace | GNAT, gprbuild | Dedicated: `systems-niche.md` |
| SPARK | Formally verified Ada | GNATprove | Dedicated: `systems-niche.md` |
| Fortran | Numerical HPC, climate, physics | gfortran, ifx, CMake | Dedicated: `systems-niche.md` |
| Assembly | Boot code, intrinsics, reverse engineering | gas, nasm, llvm-mc | Dedicated: `systems-niche.md` |
| Pascal | Teaching, legacy desktop | Free Pascal, Delphi | Dedicated: `legacy-emerging.md` |
| Delphi / Object Pascal | Windows desktop, business apps | Delphi, Lazarus | Dedicated: `legacy-emerging.md` |
| Mojo | AI kernels, Python-adjacent systems | mojo, pixi | Dedicated: `legacy-emerging.md` |
| Vale | Systems with generational references (experimental) | experimental | Dedicated: `legacy-emerging.md` |
| Hylo | Systems with mutable value semantics (experimental) | experimental | Catalog summary |
| Hare | Small systems language | hare, build driver | Catalog summary |
| Jai | Game and systems development (private beta) | private toolchain | Catalog summary |
| Beef | Game and real-time development | Beef IDE | Catalog summary |
| ATS | Proof-oriented systems programming | ATS2 | Catalog summary |
| Vala | GNOME desktop applications | valac, Meson | Catalog summary |
| FreeBASIC | BASIC-compatible compiled apps | fbc | Catalog summary |
| C++/CLI | .NET interop for native C++ | MSVC | Catalog summary |

## JVM, .NET and managed runtimes

| Language | Primary use | Toolchain | Coverage |
| --- | --- | --- | --- |
| Java | Enterprise services, Android, big data | JDK, Gradle, Maven | Dedicated: `java-kotlin.md` |
| Kotlin | Android, JVM services, multiplatform | kotlinc, Gradle | Dedicated: `java-kotlin.md` |
| Scala | Data engineering, distributed systems, FP on JVM | sbt, Scala CLI, Mill | Dedicated: `jvm-scala-groovy.md` |
| Groovy | Gradle build logic, scripting on JVM, Spock | Gradle, groovy | Dedicated: `jvm-scala-groovy.md` |
| C# | Windows apps, services, Unity, cross-platform | .NET SDK, MSBuild | Dedicated: `csharp-dotnet.md` |
| F# | Functional .NET, data processing | .NET SDK, Ionide | Dedicated: `functional.md` |
| Visual Basic .NET | Line-of-business .NET apps | .NET SDK, Visual Studio | Dedicated: `csharp-dotnet.md` |
| Clojure | Data pipelines, services, REPL-driven work | Clojure CLI, Leiningen | Dedicated: `functional.md` |
| PowerShell | Windows automation, cross-platform ops | pwsh | Dedicated: `scripting.md` |
| Ceylon | JVM language (legacy) | ceylon | Catalog summary |
| Fantom | JVM/.NET language (legacy) | fantom | Catalog summary |
| Gosu | JVM language for insurance platforms | Gosu toolchain | Catalog summary |
| Xtend | JVM language that compiles to Java | Eclipse Xtend | Catalog summary |

## Web, scripting and automation

| Language | Primary use | Toolchain | Coverage |
| --- | --- | --- | --- |
| JavaScript | Browsers, Node, tooling | Node, Bun, Deno, bundlers | Dedicated: `javascript-typescript.md` |
| TypeScript | Typed web and Node applications | tsc, bundlers, Node | Dedicated: `javascript-typescript.md` |
| HTML | Document structure and web UI | browser, validators | Dedicated: `html-css-wasm.md` |
| CSS | Web layout and presentation | browser, PostCSS, Tailwind | Dedicated: `html-css-wasm.md` |
| WebAssembly (WAT) | Portable compiled modules | wat2wasm, wasm-tools | Dedicated: `html-css-wasm.md` |
| Python | Automation, data, backend, AI | CPython, uv, pip | Dedicated: `python.md` |
| PHP | Web backends, CMS, Laravel | php, Composer | Dedicated: `php-ruby.md` |
| Ruby | Web backends, automation, DSLs | ruby, Bundler | Dedicated: `php-ruby.md` |
| Perl | Text processing, legacy systems, ops | perl, cpanm | Dedicated: `scripting.md` |
| Raku | Text, concurrency, Perl successor | rakudo, zef | Dedicated: `scripting.md` |
| Lua | Embedding, game scripting, Neovim | lua, LuaJIT, luarocks | Dedicated: `scripting.md` |
| Bash | Linux automation, CI scripts | bash | Dedicated: `scripting.md` |
| Zsh | Interactive shell, scripting | zsh | Dedicated: `scripting.md` |
| Fish | Interactive shell, scripting | fish | Dedicated: `scripting.md` |
| KornShell | POSIX-adjacent enterprise scripting | ksh | Catalog summary |
| AWK | Line-oriented text processing | awk, gawk, mawk | Dedicated: `scripting.md` |
| Tcl | Embedding, test automation, EDA | tclsh, Expect | Dedicated: `scripting.md` |
| AutoHotkey | Windows desktop automation | AutoHotkey v2 | Dedicated: `scripting.md` |
| AutoIt | Windows automation and small GUIs | AutoIt | Catalog summary |
| AppleScript | macOS automation | osascript | Catalog summary |
| Emacs Lisp | Editor extension and tooling | Emacs | Catalog summary |
| VBScript | Legacy Windows scripting | cscript, wscript | Catalog summary |
| Haxe | Cross-platform apps and games | haxe, haxelib | Catalog summary |
| CoffeeScript | JavaScript transpiler (legacy) | coffeescript | Catalog summary |
| ActionScript | Flash platform (legacy) | dead platform | Catalog summary |
| Dart | Flutter apps, web, server | dart, flutter | Dedicated: `mobile/mobile.md` |
| Elm | Browser UIs with strong guarantees | elm | Dedicated: `functional.md` |
| PureScript | Frontend FP compiling to JS | spago, purs | Dedicated: `functional.md` |
| ReScript | Typed JS alternative | rescript | Dedicated: `functional.md` |
| Reason | OCaml syntax for JS/native | esy, dune | Dedicated: `functional.md` |

## Functional and logic languages

| Language | Primary use | Toolchain | Coverage |
| --- | --- | --- | --- |
| Haskell | Compilers, finance, correctness-heavy services | GHC, cabal, stack | Dedicated: `functional.md` |
| OCaml | Compilers, finance, systems tooling | opam, dune | Dedicated: `functional.md` |
| Standard ML | Teaching, compilers, verification | MLton, SML/NJ | Dedicated: `functional.md` |
| Common Lisp | Symbolic AI, DSLs, interactive development | SBCL, ASDF, Quicklisp | Dedicated: `functional.md` |
| Scheme | Teaching, interpreters, extensions | Guile, Chez, Racket | Dedicated: `functional.md` |
| Racket | Language-oriented programming, teaching | raco | Dedicated: `functional.md` |
| Erlang | Fault-tolerant telecom and messaging | rebar3, OTP | Dedicated: `functional.md` |
| Elixir | Phoenix web apps, real-time systems | mix, Hex | Dedicated: `functional.md` |
| Gleam | Typed BEAM services | gleam, rebar3 | Dedicated: `functional.md` |
| Roc | Fast functional apps (emerging) | roc | Dedicated: `functional.md` |
| Idris | Dependent types, research | idris2 | Dedicated: `functional.md` |
| Agda | Proof assistants, research | agda | Dedicated: `functional.md` |
| Rocq (Coq) | Formal verification | rocq, opam | Dedicated: `functional.md` |
| Lean | Mathematics and verification | elan, lake | Dedicated: `functional.md` |
| Unison | Distributed, content-addressed code | ucm | Catalog summary |
| Koka | Effect-typed research language | koka | Catalog summary |
| Miranda | Lazy functional (legacy) | miranda | Catalog summary |
| Clean | Lazy functional with uniqueness types | clean | Catalog summary |
| Curry | Functional-logic integration | pakcs | Catalog summary |
| Prolog | Logic programming, rules engines | SWI-Prolog, SICStus | Catalog summary |
| Mercury | Typed logic programming | mmc | Catalog summary |
| Datalog | Query and analysis rules | Souffle, differential-datalog | Catalog summary |

## Data, scientific and numerical

| Language | Primary use | Toolchain | Coverage |
| --- | --- | --- | --- |
| R | Statistics, tabular analysis, graphics | R, renv | Dedicated: `data-scientific.md` |
| Julia | Numerical computing, simulation | juliaup, Pkg | Dedicated: `data-scientific.md` |
| MATLAB | Engineering, control, signal processing | MATLAB, toolboxes | Dedicated: `data-scientific.md` |
| Octave | Open-source MATLAB-compatible analysis | octave, packages | Dedicated: `data-scientific.md` |
| SAS | Clinical, regulated analytics | SAS Foundation | Dedicated: `data-scientific.md` |
| Stata | Econometrics, survey analysis | Stata, ado packages | Dedicated: `data-scientific.md` |
| Wolfram Language | Symbolic math, modelling, notebooks | Wolfram Engine | Dedicated: `data-scientific.md` |
| SPSS syntax | Social science statistics | SPSS | Catalog summary |
| APL | Array programming, finance | Dyalog APL | Catalog summary |
| J | Array programming | jconsole | Catalog summary |
| Q / kdb+ | Tick data, high-frequency analytics | q, kdb+ | Catalog summary |
| IDL | Astronomy and remote sensing | IDL | Catalog summary |
| GAMS | Optimisation modelling | GAMS | Catalog summary |
| AMPL | Mathematical programming | AMPL, solvers | Catalog summary |
| Modelica | Physical system modelling | OpenModelica, Dymola | Catalog summary |
| Simulink | Control and signal models | MATLAB Simulink | Catalog summary |
| LabVIEW | Instrumentation and test automation | LabVIEW | Catalog summary |
| DAX | Power BI measures | Power BI, Tabular Editor | Catalog summary |

## Embedded, HDL and hardware description

| Language | Primary use | Toolchain | Coverage |
| --- | --- | --- | --- |
| Embedded C | Microcontroller firmware | arm-none-eabi-gcc, vendor SDKs | Dedicated: `embedded-hardware.md` |
| Embedded C++ | Firmware with abstractions | arm-none-eabi-g++, vendor SDKs | Dedicated: `embedded-hardware.md` |
| Embedded Rust | Memory-safe firmware | rustup targets, probe-rs | Dedicated: `embedded-hardware.md` |
| MicroPython | Python on microcontrollers | mpremote, board firmware | Dedicated: `embedded-hardware.md` |
| CircuitPython | Education and prototyping | circup, board firmware | Dedicated: `embedded-hardware.md` |
| Verilog | Digital design and simulation | Icarus, Verilator, vendor tools | Dedicated: `embedded-hardware.md` |
| SystemVerilog | Verification and synthesis | Verilator, VCS, Questa | Dedicated: `embedded-hardware.md` |
| VHDL | FPGA and ASIC design | GHDL, Vivado, Quartus | Dedicated: `embedded-hardware.md` |
| Chisel | Hardware construction in Scala | sbt, firtool | Catalog summary |
| Amaranth | HDL in Python | amaranth, yosys | Catalog summary |
| Bluespec | Rule-based hardware design | bsc | Catalog summary |
| SystemC | Transaction-level modelling in C++ | SystemC, CMake | Catalog summary |
| PSL | Assertion language for hardware | vendor tools | Catalog summary |
| Device Tree | Hardware description for Linux | dtc | Catalog summary |

## Blockchain and smart contracts

| Language | Primary use | Toolchain | Coverage |
| --- | --- | --- | --- |
| Solidity | EVM contracts | solc, Foundry, Hardhat | Dedicated: `blockchain.md` |
| Vyper | EVM contracts with restricted semantics | vyper | Dedicated: `blockchain.md` |
| Move | Resource-safe chain contracts | Aptos CLI, Sui CLI | Dedicated: `blockchain.md` |
| Cairo | Starknet provable contracts | scarb, snforge | Dedicated: `blockchain.md` |
| Motoko | Internet Computer canisters | dfx | Catalog summary |
| Clarity | Stacks contracts | clarinet | Catalog summary |
| Michelson | Tezos contracts | octez, LIGO | Catalog summary |
| ink! | Rust contracts on Substrate | cargo-contract | Catalog summary |
| Aiken | Cardano contracts | aikup | Catalog summary |
| Plutus | Cardano contracts in Haskell | cabal, plutus-tx | Catalog summary |
| Scilla | Zilliqa contracts | scilla | Catalog summary |
| LIGO | Tezos high-level contracts | ligo | Catalog summary |

## Query and data-access languages

| Language | Primary use | Toolchain | Coverage |
| --- | --- | --- | --- |
| SQL | Relational queries and DDL | any RDBMS client | Dedicated: `query-languages.md` |
| T-SQL | SQL Server programming | sqlcmd, SSMS | Dedicated: `query-languages.md` |
| PL/SQL | Oracle stored programs | SQL*Plus, SQL Developer | Dedicated: `query-languages.md` |
| PL/pgSQL | PostgreSQL stored programs | psql | Dedicated: `query-languages.md` |
| GraphQL | Typed API queries | graphql-js, Apollo, GraphiQL | Dedicated: `query-languages.md` |
| SPARQL | RDF and linked-data queries | Apache Jena, Blazegraph | Dedicated: `query-languages.md` |
| Cypher | Property-graph queries | Neo4j, Memgraph | Dedicated: `query-languages.md` |
| Gremlin | Graph traversal | TinkerPop | Catalog summary |
| MongoDB query language | Document queries and aggregation | mongosh | Dedicated: `query-languages.md` |
| XQuery | XML query and transformation | BaseX, Saxon | Catalog summary |
| JSONPath | JSON selection | jq, jsonpath libraries | Catalog summary |
| JMESPath | Cloud API JSON selection | aws cli, jmespath | Catalog summary |
| PromQL | Metrics queries | Prometheus | Catalog summary |
| LogQL | Log queries | Loki | Catalog summary |
| KQL | Log and telemetry queries | Azure Data Explorer, Sentinel | Catalog summary |
| Flux | Time-series queries | InfluxDB | Catalog summary |
| MDX | OLAP cube queries | SSAS, Mondrian | Catalog summary |
| N1QL | JSON queries on Couchbase | Couchbase | Catalog summary |

## Configuration, build and interface-definition languages

| Language | Primary use | Toolchain | Coverage |
| --- | --- | --- | --- |
| YAML | Configuration and CI definitions | parsers, linters | Catalog summary |
| TOML | Application configuration | parsers | Catalog summary |
| JSON | Data interchange | parsers, JSON Schema | Catalog summary |
| XML | Documents, legacy configuration, XSD | parsers, XSLT | Catalog summary |
| HCL | Terraform and infrastructure | terraform, tofu | Catalog summary |
| Nix | Reproducible builds and system config | nix, flakes | Catalog summary |
| Dhall | Typed configuration | dhall | Catalog summary |
| CUE | Typed configuration and validation | cue | Catalog summary |
| Jsonnet | Templated JSON configuration | jsonnet | Catalog summary |
| Starlark | Build and automation configuration | Bazel, Buck2 | Catalog summary |
| Make | Build orchestration | GNU make, BSD make | Dedicated: `tooling/build-systems.md` |
| CMake language | C/C++ build configuration | cmake, ninja | Dedicated: `tooling/build-systems.md` |
| Meson DSL | Build configuration | meson, ninja | Dedicated: `tooling/build-systems.md` |
| Gradle Kotlin DSL | JVM/Android build configuration | Gradle | Dedicated: `tooling/build-systems.md` |
| Protocol Buffers IDL | Service and message schemas | protoc, buf | Catalog summary |
| Thrift IDL | RPC schemas | thrift | Catalog summary |
| Smithy | API modelling | smithy | Catalog summary |
| OpenAPI | HTTP API description | generators, validators | Catalog summary |

## Enterprise, legacy and line-of-business

| Language | Primary use | Toolchain | Coverage |
| --- | --- | --- | --- |
| COBOL | Banking, insurance, government batch | GnuCOBOL, IBM Enterprise COBOL | Dedicated: `legacy-emerging.md` |
| ABAP | SAP business logic | SAP NetWeaver, ABAP Workbench | Catalog summary |
| RPG | IBM i business applications | IBM Rational Developer | Catalog summary |
| PL/I | Legacy enterprise and mainframe | IBM Enterprise PL/I | Catalog summary |
| JCL | Mainframe job control | z/OS JES | Catalog summary |
| Natural | Software AG business applications | Natural, Adabas | Catalog summary |
| MUMPS / M | Healthcare systems | InterSystems IRIS, YottaDB | Catalog summary |
| Smalltalk | Live object systems, legacy finance | Pharo, VisualWorks | Catalog summary |
| PowerBuilder | Client-server business apps | PowerBuilder | Catalog summary |
| Visual Basic (classic) | Legacy Windows applications | VB6 IDE | Catalog summary |
| FoxPro / Visual FoxPro | Legacy data-centric desktop apps | VFP | Catalog summary |
| Clarion | Business database applications | Clarion | Catalog summary |
| Progress ABL | ERP and business applications | OpenEdge | Catalog summary |
| DataFlex | Business applications | DataFlex | Catalog summary |
| Harbour / xBase | Clipper-compatible business apps | Harbour | Catalog summary |
| 4th Dimension | macOS/Windows business apps | 4D | Catalog summary |
| SQLWindows / Gupta | Legacy enterprise clients | OpenText Gupta | Catalog summary |
| LabWindows/CVI | Test and measurement | NI LabWindows/CVI | Catalog summary |

## Games, graphics and shaders

| Language | Primary use | Toolchain | Coverage |
| --- | --- | --- | --- |
| GDScript | Godot game logic | Godot editor | Dedicated: `games/game-development.md` |
| C# (Unity) | Unity game logic | Unity, .NET | Dedicated: `games/game-development.md` |
| C++ (Unreal) | Unreal gameplay and engine | Unreal Build Tool | Dedicated: `games/game-development.md` |
| Blueprints | Unreal visual scripting | Unreal editor | Catalog summary |
| GLSL | OpenGL/Vulkan shaders | glslang, driver compiler | Dedicated: `games/graphics-apis.md` |
| HLSL | Direct3D shaders | dxc, fxc | Dedicated: `games/graphics-apis.md` |
| WGSL | WebGPU shaders | browser WebGPU, naga | Dedicated: `games/graphics-apis.md` |
| Metal Shading Language | Apple GPU shaders | Xcode Metal compiler | Dedicated: `games/graphics-apis.md` |
| CUDA | NVIDIA GPU compute | nvcc, Nsight | Dedicated: `ai/ml-and-inference.md` |
| OpenCL C | Portable GPU/accelerator compute | OpenCL ICD, clang | Catalog summary |
| Unity ShaderLab | Unity shader authoring | Unity editor | Catalog summary |
| Godot shading language | Godot shaders | Godot editor | Catalog summary |
| Processing | Creative coding and teaching | Processing IDE | Catalog summary |

## Education, visual and esoteric languages

| Language | Primary use | Toolchain | Coverage |
| --- | --- | --- | --- |
| Scratch | Teaching programming to children | Scratch editor | Catalog summary |
| Blockly | Visual programming in web apps | Blockly library | Catalog summary |
| Logo | Teaching through turtle graphics | various implementations | Catalog summary |
| BASIC | Teaching and legacy microcomputers | various interpreters | Catalog summary |
| Piet | Esoteric, art | esolang interpreters | Deliberately excluded |
| Brainfuck | Esoteric, minimal | esolang interpreters | Deliberately excluded |
| Befunge | Esoteric, two-dimensional | esolang interpreters | Deliberately excluded |
| Shakespeare | Esoteric, natural-language-like | esolang interpreters | Deliberately excluded |
| Whitespace | Esoteric, invisible syntax | esolang interpreters | Deliberately excluded |

## Choosing a language by constraint

| Constraint | Shortlist | Reason |
| --- | --- | --- |
| Ship a native binary on Linux and Windows | Rust, Go, C++, Zig | Predictable runtime, strong cross-compilation |
| Maximum native performance with manual control | C++, Rust, C, Fortran | Mature optimisers, SIMD, GPU interop |
| Windows desktop business application | C#, C++, Delphi | Native tooling, mature UI frameworks |
| Linux desktop application with GNOME look | C, Rust, Python, Vala with GTK4 | libadwaita is the platform HIG |
| Cross-platform desktop with one UI codebase | C#, Dart, TypeScript, Rust | Avalonia, Flutter, Tauri, Electron |
| Data analysis and statistics | R, Python, Julia | Libraries and community |
| Web frontend | TypeScript, JavaScript, Elm, ReScript | Browser is the runtime |
| Web backend | Go, Java, Kotlin, C#, TypeScript, Python, PHP, Ruby | Framework maturity and hiring |
| Fault-tolerant concurrent services | Erlang, Elixir, Go, Rust | Runtime or type-level concurrency safety |
| Embedded firmware | C, C++, Rust, Ada | Toolchain and hardware vendor support |
| Formal verification | SPARK, F*, Rocq, Lean, Dafny | Proof tools and semantics |
| Smart contracts | Solidity, Vyper, Move, Cairo | Chain support decides |
| Scripting an existing system | Python, Lua, Bash, PowerShell, Tcl | Embedding and platform reach |

## Adding a language to this corpus

1. Apply the three-of-five test above. If it fails, add a catalog row and stop.
2. Create `references/languages/<name>.md` with the standard frontmatter and
   the section template in `research/authoring-guide.md`.
3. Verify the toolchain on at least one platform, ideally two. Record commands
   that actually ran; label the rest as documented.
4. Include: install, project layout, dependency management, build, test, format,
   lint, error handling, memory model, concurrency, FFI, Linux notes, Windows
   notes, cross-compilation, packaging, common mistakes, official docs.
5. Add the route to `SKILL.md`, the row to `indexes/languages.md`, and update
   this catalog's coverage label from summary to dedicated.
6. Run `node scripts/build-index.mjs && node scripts/validate.mjs`.
7. Record any version claim in `research/version-ledger.md` with a date.

A dedicated page that copies the official tutorial is worse than a catalog row.
The value is in the mechanism, the platform traps and the verification steps.

## Deliberate limits

- This catalog names more than 210 languages. There are thousands, including
  domain-specific languages, internal company languages and historical systems.
  It is not exhaustive and does not claim to be.
- Rows marked catalog summary are one-line orientations. Do not treat them as
  evidence that the corpus understands the ecosystem deeply.
- Esoteric languages are listed to explain their absence: they are not suitable
  for production work and are not covered.
- Version numbers are deliberately absent. Language ecosystems change; check the
  official site or the resolved toolchain in the project.
- Popularity rankings (TIOBE, Stack Overflow surveys) are signals about hiring
  and library availability, not measures of technical quality. Do not choose a
  language for a constraint because it ranks highly.

## Sources

- TIOBE index (popularity signal): <https://www.tiobe.com/tiobe-index/>
- Stack Overflow Developer Survey: <https://survey.stackoverflow.co/>
- IEEE Spectrum language ranking: <https://spectrum.ieee.org/top-programming-languages>
- Official documentation for each language is linked from its dedicated page or
  named in the toolchain column; this catalog does not duplicate those URLs.

## Related

- `references/languages/families/systems-niche.md` — Zig, D, Odin, Nim, V, Crystal, Carbon, Ada, Fortran, Assembly.
- `references/languages/families/functional.md` — Haskell, OCaml, Erlang/Elixir, Lisp family, proof assistants.
- `references/languages/families/legacy-emerging.md` — COBOL, Delphi, Smalltalk, Mojo and emerging languages.
- `references/engineering/method/architecture-selection.md` — choosing a stack from constraints and team reality.
