---
title: "Complete index: every corpus page, category and verification state"
topic: "skill/index"
scope: "Hierarchical catalog of the 289-page corpus with category, status, confidence and verification date"
status: verified
last_verified: 2026-12-13
confidence: high
sources: []
related:
  - SKILL.md
  - manifest.yaml
  - references/README.md
---

# Complete index

Every corpus page, grouped by category and folder. The category pages and catalogs are navigation; they are counted separately in the
[dashboard](DASHBOARD.md) and [manifest](manifest.yaml).

| Status | Meaning | Pages |
| --- | --- | --- |
| verified | Structure, links and executable examples checked | 64 |
| researched | Written against linked documentation; examples not executed end to end | 225 |
| needs-review | Version-sensitive, contested or incomplete | 0 |
| draft | Named gaps | 0 |

Total corpus pages: **289**. Navigation pages: **8**.

Batch 1 added 44 pages and batch 2 added 40 pages on 2026-12-13. The gap
analysis, selected pages and overlap boundaries are in
[research/gap-analysis-batch-2.md](research/gap-analysis-batch-2.md) and
[RESEARCH_COVERAGE_MAP.md](RESEARCH_COVERAGE_MAP.md).

## Languages

### assembly

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/assembly/assembly.md](references/languages/assembly/assembly.md) | x86-64 and AArch64 assembly work: registers, calling conventions, assembler/linker flow, C interop, SIMD, debugging and security boundaries | researched | 2026-12-13 |

### bash

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/bash/bash.md](references/languages/bash/bash.md) | Bash as a command language: quoting and expansion, arrays, exit status, pipelines, traps, strict-mode limits, portability, testing and security | researched | 2026-12-13 |

### c

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/c/c.md](references/languages/c/c.md) | C compilation and linking, object and memory model, undefined behaviour, toolchains, sanitizers, ABI and cross-platform packaging | researched | 2026-12-04 |

### catalog

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/catalog/language-catalog.md](references/languages/catalog/language-catalog.md) | Searchable catalog of 214 language, dialect and DSL entries, with toolchains, corpus coverage and the procedure for adding a language page | researched | 2026-12-13 |

### cpp

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/cpp/advanced-c-cpp.md](references/languages/cpp/advanced-c-cpp.md) | Production C and C++ engineering: object lifetime, allocators, templates, coroutines, atomics, ABI stability, CMake architecture, linking, performance and sanitizer-driven debugging | researched | 2026-12-05 |
| [references/languages/cpp/cpp.md](references/languages/cpp/cpp.md) | Modern C++ object model, ownership, templates, STL, build systems, ABI, concurrency and cross-platform toolchains | researched | 2026-12-04 |

### crystal

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/crystal/crystal.md](references/languages/crystal/crystal.md) | Crystal application work: type inference, nilability, fibers and channels, C bindings, Shards, testing, packaging and performance | researched | 2026-12-13 |

### csharp

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/csharp/advanced-dotnet.md](references/languages/csharp/advanced-dotnet.md) | How the CLR, GC, JIT, async machinery, DI host, interop and publishing models actually behave in production .NET applications | researched | 2026-12-05 |
| [references/languages/csharp/csharp-dotnet.md](references/languages/csharp/csharp-dotnet.md) | How .NET executes code, how to structure and build C# projects, and how to ship services and desktop apps on Linux and Windows | researched | 2026-12-04 |

### dart

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/dart/dart-vm-and-compiler.md](references/languages/dart/dart-vm-and-compiler.md) | How Dart source becomes Kernel, JIT or AOT code, and how isolates, the collector, snapshots and dart:ffi behave at runtime | researched | 2026-12-13 |
| [references/languages/dart/dart.md](references/languages/dart/dart.md) | Dart null safety, isolates, async, pub, AOT and JIT builds, Flutter integration and testing | researched | 2026-12-13 |

### elixir

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/elixir/elixir.md](references/languages/elixir/elixir.md) | Elixir processes, supervision, OTP, Mix, Phoenix, releases and observability | researched | 2026-12-13 |

### erlang

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/erlang/erlang.md](references/languages/erlang/erlang.md) | Erlang processes, OTP behaviours, distribution, rebar3, releases and upgrade limits | researched | 2026-12-13 |

### families

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/families/advanced-java-kotlin.md](references/languages/families/advanced-java-kotlin.md) | How the JVM compiles, loads, collects and schedules Java and Kotlin code, and how to diagnose and deploy production systems on it | researched | 2026-12-05 |
| [references/languages/families/advanced-javascript-typescript.md](references/languages/families/advanced-javascript-typescript.md) | Production JavaScript/TypeScript engineering: event loop, V8 behaviour, workers, modules, advanced types, frontend/backend architecture and WebAssembly boundaries | researched | 2026-12-05 |
| [references/languages/families/advanced-multi-language.md](references/languages/families/advanced-multi-language.md) | How to split responsibility across languages, choose a boundary mechanism, preserve ownership and errors, coordinate builds and debug a mixed-runtime application | researched | 2026-12-05 |
| [references/languages/families/advanced-other-languages.md](references/languages/families/advanced-other-languages.md) | Production runtime models, concurrency, memory and deployment concerns for languages that have practical coverage but no Level 4 page of their own | researched | 2026-12-05 |
| [references/languages/families/blockchain.md](references/languages/families/blockchain.md) | Developing and auditing contracts in Solidity, Vyper, Move and Cairo: toolchains, testing, security invariants and deployment | researched | 2026-12-04 |
| [references/languages/families/data-scientific.md](references/languages/families/data-scientific.md) | Working knowledge of R, Julia, MATLAB/Octave, SAS, Stata and Wolfram Language: toolchains, reproducibility, performance and interoperability | researched | 2026-12-05 |
| [references/languages/families/embedded-hardware.md](references/languages/families/embedded-hardware.md) | Bare-metal and RTOS C/C++/Rust, MicroPython and CircuitPython, Verilog/SystemVerilog and VHDL workflows | researched | 2026-12-05 |
| [references/languages/families/enterprise-maintenance.md](references/languages/families/enterprise-maintenance.md) | How to maintain, test, integrate and migrate long-lived enterprise applications on IBM i, z/OS, SAP, Salesforce, MUMPS, Progress, PowerBuilder, ColdFusion and Classic ASP | researched | 2026-12-05 |
| [references/languages/families/functional.md](references/languages/families/functional.md) | Toolchains, project layouts and practical trade-offs for functional programming languages | researched | 2026-12-05 |
| [references/languages/families/gpu-and-accelerator.md](references/languages/families/gpu-and-accelerator.md) | How accelerator programming models differ, how to build and debug a kernel, and when to use CUDA, HIP, SYCL, OpenCL, ISPC, eBPF or a shading language | researched | 2026-12-05 |
| [references/languages/families/html-css-wasm.md](references/languages/families/html-css-wasm.md) | The declarative and compiled languages of the web platform, and where each is the right tool | researched | 2026-12-04 |
| [references/languages/families/interoperability.md](references/languages/families/interoperability.md) | How to choose and implement boundaries between C, C++, Rust, Python, JVM, .NET, WebAssembly and process-level services without corrupting memory or ownership. | researched | 2026-12-05 |
| [references/languages/families/java-kotlin.md](references/languages/families/java-kotlin.md) | How the JVM executes code, how to build and package Java and Kotlin projects, and where the two languages diverge in practice | researched | 2026-12-04 |
| [references/languages/families/javascript-typescript.md](references/languages/families/javascript-typescript.md) | How JS/TS executes across browser, Node, Deno and Bun, how to configure TypeScript honestly, and how to build and publish packages | researched | 2026-12-04 |
| [references/languages/families/jvm-scala-groovy.md](references/languages/families/jvm-scala-groovy.md) | When Scala or Groovy is the right JVM language, how their toolchains work, and how to keep their flexibility from becoming a maintenance cost | researched | 2026-12-04 |
| [references/languages/families/legacy-emerging.md](references/languages/families/legacy-emerging.md) | How to work with long-lived niche languages and judge whether an emerging language is ready | researched | 2026-12-04 |
| [references/languages/families/php-ruby.md](references/languages/families/php-ruby.md) | How modern PHP and Ruby projects are built, tested, served and deployed on Linux and Windows | researched | 2026-12-04 |
| [references/languages/families/query-languages.md](references/languages/families/query-languages.md) | Cross-engine SQL comparison and graph, document and semantic query languages; the SQL language page owns SQL mechanics | researched | 2026-12-05 |
| [references/languages/families/scripting.md](references/languages/families/scripting.md) | Comparison of shell and scripting languages for automation; the Bash page owns Bash language mechanics | researched | 2026-12-04 |
| [references/languages/families/swift-objective-c.md](references/languages/families/swift-objective-c.md) | Swift toolchain, language model, Apple UI frameworks, Objective-C interop and app distribution | researched | 2026-12-04 |
| [references/languages/families/systems-frontier.md](references/languages/families/systems-frontier.md) | How the newer and research systems languages differ from C, C++, Rust and Zig, what their toolchains actually provide, and when they are safe to use | researched | 2026-12-05 |
| [references/languages/families/systems-niche.md](references/languages/families/systems-niche.md) | Zig, D, Odin, Nim, V, Crystal, Carbon, Ada/SPARK, modern Fortran and assembly: fit, toolchain and production readiness | researched | 2026-12-04 |

### fsharp

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/fsharp/fsharp.md](references/languages/fsharp/fsharp.md) | F# records, discriminated unions, async and task code, type providers, ASP.NET Core services and .NET tooling | researched | 2026-12-13 |

### go

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/go/advanced-go.md](references/languages/go/advanced-go.md) | Go runtime internals and production engineering: GMP scheduling, goroutine lifetime, channels, GC, interfaces, profiling, network services and cross-compilation | researched | 2026-12-05 |
| [references/languages/go/go.md](references/languages/go/go.md) | Go toolchain, modules, goroutines, channels, context, testing, profiling, cgo and cross-compilation | researched | 2026-12-04 |

### haskell

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/haskell/haskell.md](references/languages/haskell/haskell.md) | How Haskell's purity, laziness, type classes, monads and GHC toolchain change application design and production operations | researched | 2026-12-13 |

### java

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/java/java.md](references/languages/java/java.md) | Java toolchain, generics and exceptions, virtual threads, JVM deployment, testing and native interop | researched | 2026-12-13 |

### javascript

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/javascript/javascript.md](references/languages/javascript/javascript.md) | JavaScript event loop, modules, prototypes, async control flow, browser and server runtime targets, supply chain and testing | researched | 2026-12-13 |

### julia

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/julia/julia-compiler-and-runtime.md](references/languages/julia/julia-compiler-and-runtime.md) | How Julia lowers and specializes methods, infers types, emits LLVM, caches precompiled code and manages memory and tasks | researched | 2026-12-13 |
| [references/languages/julia/julia.md](references/languages/julia/julia.md) | Julia multiple dispatch, type system, arrays, Project.toml, JIT, profiling and deployment | researched | 2026-12-13 |

### kotlin

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/kotlin/kotlin-compiler-and-ir.md](references/languages/kotlin/kotlin-compiler-and-ir.md) | How the Kotlin compiler analyses source with FIR, lowers it through IR, handles value classes and multiplatform actualisation, and targets JVM, JS, Wasm and Native | researched | 2026-12-13 |
| [references/languages/kotlin/kotlin.md](references/languages/kotlin/kotlin.md) | Kotlin null safety, coroutines and Flow, KMP boundaries, Gradle, Android and server practice, and testing | researched | 2026-12-13 |

### lua

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/lua/lua-vm-and-gc.md](references/languages/lua/lua-vm-and-gc.md) | How the Lua 5.4 register VM, value representation, garbage collector, coroutines and C API behave, and how LuaJIT differs | researched | 2026-12-13 |
| [references/languages/lua/lua.md](references/languages/lua/lua.md) | Lua tables and metatables, C API embedding, LuaJIT, sandboxing and game or tool integration | researched | 2026-12-13 |

### nim

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/nim/nim.md](references/languages/nim/nim.md) | Nim application and systems work: ARC/ORC memory, macros, C interop, nimble, cross-compilation, testing and security | researched | 2026-12-13 |

### ocaml

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/ocaml/ocaml.md](references/languages/ocaml/ocaml.md) | OCaml module design, variants, effects, opam/dune workflow, C interop and production application practice | researched | 2026-12-13 |

### php

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/php/php-engine-and-opcache.md](references/languages/php/php-engine-and-opcache.md) | How PHP compiles to Zend opcodes, executes in the Zend VM, caches bytecode in OPcache, uses FPM workers and JIT, and keeps extensions and shared memory safe | researched | 2026-12-13 |
| [references/languages/php/php.md](references/languages/php/php.md) | PHP request lifecycle, Composer and PSR standards, PHP-FPM, Laravel and Symfony structure, security, testing and deployment | researched | 2026-12-13 |

### powershell

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/powershell/powershell.md](references/languages/powershell/powershell.md) | PowerShell 7 automation: object pipeline, cmdlets, modules, remoting, DSC boundaries, security, testing and performance | researched | 2026-12-13 |

### python

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/python/advanced-python.md](references/languages/python/advanced-python.md) | How CPython executes, allocates and runs concurrently, and how to design extensions, profiling and packaging for production | researched | 2026-12-05 |
| [references/languages/python/python.md](references/languages/python/python.md) | How Python projects are structured, packaged, typed and shipped, and where the interpreter model changes the design | researched | 2026-12-04 |

### r

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/r/r.md](references/languages/r/r.md) | R vector and data-frame semantics, S3 classes, factors, CRAN/renv reproducibility, Rcpp, Shiny and performance | researched | 2026-12-13 |

### ruby

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/ruby/ruby-vm-and-gc.md](references/languages/ruby/ruby-vm-and-gc.md) | How CRuby compiles and executes YARV bytecode, manages objects and garbage collection, schedules threads and fibers, and keeps C extensions safe | researched | 2026-12-13 |
| [references/languages/ruby/ruby.md](references/languages/ruby/ruby.md) | Ruby object model, Bundler, Rails structure, concurrency, native extensions, packaging and deployment | researched | 2026-12-13 |

### rust

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/rust/advanced-rust.md](references/languages/rust/advanced-rust.md) | How Rust behaves in complex applications: advanced lifetimes and traits, async runtime internals, atomics and unsafe, FFI and plugin ABIs, and measured performance | researched | 2026-12-05 |
| [references/languages/rust/rust-async-and-ffi.md](references/languages/rust/rust-async-and-ffi.md) | How Tokio-based async works, how to cross a C or C++ boundary safely, and how to profile, fuzz and audit the result | researched | 2026-12-04 |
| [references/languages/rust/rust-gui.md](references/languages/rust/rust-gui.md) | How to choose a Rust desktop UI stack, with working examples, platform behaviour, packaging and accessibility trade-offs | researched | 2026-12-05 |
| [references/languages/rust/rust.md](references/languages/rust/rust.md) | How to set up, structure, build, test and ship Rust on Linux and Windows without fighting the language model | researched | 2026-12-04 |

### scala

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/scala/scala-compiler-and-tasty.md](references/languages/scala/scala-compiler-and-tasty.md) | How Scala 3 compiles source through typer and erasure, why TASTy exists, and how inline, macros, plugins and incremental builds behave | researched | 2026-12-13 |
| [references/languages/scala/scala.md](references/languages/scala/scala.md) | Scala type system, givens, collections, sbt, JVM interop, Scala.js and Scala Native, and testing | researched | 2026-12-13 |

### sql

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/sql/sql.md](references/languages/sql/sql.md) | SQL as an application data language: types and NULL, constraints, joins and windows, isolation, migrations, dialect boundaries, testing and plan reading | researched | 2026-12-13 |

### swift

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/swift/swift-runtime-and-abi.md](references/languages/swift/swift-runtime-and-abi.md) | How Swift lowers source to SIL and native code, represents values and protocols, manages ARC, and preserves binary interfaces across compiler and module boundaries | researched | 2026-12-13 |
| [references/languages/swift/swift.md](references/languages/swift/swift.md) | Swift ARC and optionals, structured concurrency, SwiftPM, Apple packaging and C interop | researched | 2026-12-13 |

### typescript

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/typescript/typescript.md](references/languages/typescript/typescript.md) | TypeScript structural typing, narrowing, generics, strict configuration, emit and runtime boundaries, declaration files and testing | researched | 2026-12-13 |

### zig

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/languages/zig/zig.md](references/languages/zig/zig.md) | Zig comptime, explicit allocators, error unions, build.zig, C interop, cross-compilation and testing | researched | 2026-12-13 |

## Frameworks

### angular

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/angular/angular.md](references/frameworks/angular/angular.md) | How Angular applications are structured and delivered: components, signals, dependency injection, routing, forms, SSR, testing, security and build constraints | researched | 2026-12-13 |

### aspnet-core

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/aspnet-core/aspnet-core.md](references/frameworks/aspnet-core/aspnet-core.md) | How ASP.NET Core applications are composed and operated: generic host, middleware order, dependency injection, APIs, data access, authentication, testing and publishing | researched | 2026-12-13 |

### axum

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/axum/axum.md](references/frameworks/axum/axum.md) | How Axum composes routes, extractors, state, errors and Tower middleware on Tokio, and how to test and operate the resulting service | researched | 2026-12-13 |

### django

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/django/django.md](references/frameworks/django/django.md) | How Django's request lifecycle, ORM, migration graph, auth and admin behave in production, and where async, security and deployment boundaries must be explicit | researched | 2026-12-13 |

### electron

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/electron/electron.md](references/frameworks/electron/electron.md) | How Electron splits a desktop application into main, renderer and preload contexts, and how to design IPC, lifecycle, security, testing and packaging around that boundary | researched | 2026-12-13 |

### fastapi

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/fastapi/fastapi.md](references/frameworks/fastapi/fastapi.md) | How FastAPI request handling, dependency injection, Pydantic contracts, async boundaries, security, testing and deployment fit together | researched | 2026-12-13 |

### flutter

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/flutter/flutter.md](references/frameworks/flutter/flutter.md) | How Flutter builds and updates a widget tree, where application state belongs, how isolates and platform channels work, and how to test and ship mobile and desktop targets | researched | 2026-12-13 |

### godot

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/godot/godot.md](references/frameworks/godot/godot.md) | How Godot 4 structures a game through scenes, nodes, resources and signals, and how to handle physics, multiplayer, testing, performance and export | researched | 2026-12-13 |

### laravel

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/laravel/laravel.md](references/frameworks/laravel/laravel.md) | How Laravel applications are composed and operated: request lifecycle, service container, Eloquent, migrations, queues, events, authentication, testing, security and Octane | researched | 2026-12-13 |

### nestjs

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/nestjs/nestjs.md](references/frameworks/nestjs/nestjs.md) | How NestJS applications are composed: modules, dependency injection, controllers, guards, interceptors, pipes, data access, microservices, testing and deployment | researched | 2026-12-13 |

### nextjs

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/nextjs/nextjs.md](references/frameworks/nextjs/nextjs.md) | How Next.js App Router rendering, server and client components, caching, deployment and security interact in production applications | researched | 2026-12-13 |

### qt

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/qt/qt.md](references/frameworks/qt/qt.md) | How Qt 6 combines QObject ownership, signals and slots, model/view, QML, threads and CMake deployment into maintainable desktop applications | researched | 2026-12-13 |

### react

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/react/react.md](references/frameworks/react/react.md) | How to structure React applications around rendering, state ownership, data fetching, server/client boundaries, testing and measured performance | researched | 2026-12-13 |

### spring-boot

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/spring-boot/spring-boot.md](references/frameworks/spring-boot/spring-boot.md) | How Spring Boot wires an application context, auto-configures infrastructure, handles web and data work, and exposes a production surface that can be secured and tested | researched | 2026-12-13 |

### svelte

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/svelte/svelte.md](references/frameworks/svelte/svelte.md) | How Svelte's compiler model, runes, SvelteKit routing and load functions, server rendering and adapters affect application design | researched | 2026-12-13 |

### tauri

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/tauri/tauri.md](references/frameworks/tauri/tauri.md) | How Tauri splits a desktop application between a Rust host and a system webview, and how to design IPC, capabilities, builds, updates and security around that boundary | researched | 2026-12-13 |

### unity

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/unity/unity.md](references/frameworks/unity/unity.md) | How Unity structures a game through GameObjects, components, scenes and ScriptableObjects, and how to handle lifecycle, Addressables, Jobs/Burst, netcode, testing and player builds | researched | 2026-12-13 |

### vue

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/frameworks/vue/vue.md](references/frameworks/vue/vue.md) | How Vue reactivity, single-file components, state, routing, server rendering and testing fit together in a maintainable application | researched | 2026-12-13 |

## Libraries

### cpp

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/libraries/cpp/opencv.md](references/libraries/cpp/opencv.md) | How OpenCV's Mat model, image and video pipelines, DNN module, threading, builds and deployment fit production computer-vision applications | researched | 2026-12-13 |
| [references/libraries/cpp/openssl.md](references/libraries/cpp/openssl.md) | How to use OpenSSL 3.x libssl and libcrypto safely: context ownership, certificate and hostname verification, error handling, providers, testing and performance | researched | 2026-12-13 |
| [references/libraries/cpp/sdl2.md](references/libraries/cpp/sdl2.md) | How to use SDL2 as a portable window, input, audio and platform layer, and how to handle its main-thread, subsystem and resource rules | researched | 2026-12-13 |

### dotnet

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/libraries/dotnet/dotnet.md](references/libraries/dotnet/dotnet.md) | How the .NET platform fits together across C#, F#, VB.NET, C++/CLI and PowerShell, and how to choose, build, test and ship an application | researched | 2026-12-05 |
| [references/libraries/dotnet/entity-framework-core.md](references/libraries/dotnet/entity-framework-core.md) | How EF Core maps .NET objects to relational data: DbContext lifetime, tracking, LINQ translation, transactions, concurrency, migrations and testing | researched | 2026-12-13 |

### javascript

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/libraries/javascript/react-query.md](references/libraries/javascript/react-query.md) | How to model server state with TanStack Query: query keys, freshness, invalidation, mutations, optimistic updates, SSR and tests | researched | 2026-12-13 |
| [references/libraries/javascript/threejs.md](references/libraries/javascript/threejs.md) | How to structure a Three.js application: scene graph, renderer, materials, assets, animation, performance, testing and explicit GPU resource disposal | researched | 2026-12-13 |
| [references/libraries/javascript/zod.md](references/libraries/javascript/zod.md) | How Zod validates untrusted TypeScript data, infers static types, composes schemas, reports errors and stays separate from domain and transport models | researched | 2026-12-13 |

### jvm

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/libraries/jvm/jvm.md](references/libraries/jvm/jvm.md) | How the JVM executes code, how Java, Kotlin, Scala, Groovy and other JVM languages differ, and how to build, diagnose, package and deploy JVM applications | researched | 2026-12-05 |

### python

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/libraries/python/httpx.md](references/libraries/python/httpx.md) | How to use HTTPX clients safely: connection pools, timeouts, redirects, streaming, TLS, retries, ASGI testing and outbound request security | researched | 2026-12-13 |
| [references/libraries/python/numpy.md](references/libraries/python/numpy.md) | How NumPy represents dense numeric data, when to use it, and how to avoid silent copies, dtype errors, memory blowups and unreliable performance claims | researched | 2026-12-13 |
| [references/libraries/python/pandas.md](references/libraries/python/pandas.md) | How Pandas represents labelled tabular data, how index alignment and dtype choices change results, and how to build testable, memory-aware data workflows | researched | 2026-12-13 |
| [references/libraries/python/pydantic.md](references/libraries/python/pydantic.md) | How Pydantic models validate untrusted data, define settings, serialise outputs and stay separate from domain and persistence models | researched | 2026-12-13 |
| [references/libraries/python/sqlalchemy.md](references/libraries/python/sqlalchemy.md) | How SQLAlchemy Core and ORM manage connections, sessions, identity, transactions, loading strategies and async database access | researched | 2026-12-13 |

### rust

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/libraries/rust/reqwest.md](references/libraries/rust/reqwest.md) | How to use reqwest for bounded HTTP calls: client reuse, connection pools, timeouts, redirects, TLS, streaming, errors and test servers | researched | 2026-12-13 |
| [references/libraries/rust/serde.md](references/libraries/rust/serde.md) | How Serde's data model and derive macros map Rust types to wire formats, and how to handle attributes, zero-copy borrowing, errors and schema change without silent corruption | researched | 2026-12-13 |
| [references/libraries/rust/sqlx.md](references/libraries/rust/sqlx.md) | How to use SQLx for checked SQL, connection pooling, transactions, migrations, async boundaries, offline builds and production failure handling | researched | 2026-12-13 |
| [references/libraries/rust/tokio.md](references/libraries/rust/tokio.md) | How Tokio schedules tasks, moves blocking work, carries messages, cancels futures and shuts a service down without losing or duplicating work | researched | 2026-12-13 |

## Platforms

### cross-platform

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/platforms/cross-platform/build-and-test-matrix.md](references/platforms/cross-platform/build-and-test-matrix.md) | Cross-compile, package and test Linux, Windows and macOS artifacts from one project, with CI matrices and per-platform release validation | researched | 2026-12-04 |
| [references/platforms/cross-platform/strategy-and-abstraction.md](references/platforms/cross-platform/strategy-and-abstraction.md) | Architectures for Linux and Windows applications, conditional compilation, and the platform seams that must be isolated and tested per OS | researched | 2026-12-04 |

### embedded-cloud

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/platforms/embedded-cloud/embedded-and-cloud.md](references/platforms/embedded-cloud/embedded-and-cloud.md) | Choosing and building for the two extremes: constrained devices with cross toolchains, and cloud runtimes from VM to serverless | researched | 2026-12-04 |

### linux

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/platforms/linux/advanced-linux-integration.md](references/platforms/linux/advanced-linux-integration.md) | How Linux desktop applications actually integrate with the session: toolkit mechanics, Wayland and X11 protocols, D-Bus, portals, tray, notifications, shortcuts, PipeWire, GPU buffers, accessibility and sandbox permissions | researched | 2026-12-05 |
| [references/platforms/linux/desktop-frameworks.md](references/platforms/linux/desktop-frameworks.md) | Compare GTK4, Qt 6, Kirigami, Iced, egui, Slint, Tauri, Electron, Flutter and Avalonia for Linux desktop work, with setup commands and Wayland constraints | researched | 2026-12-04 |
| [references/platforms/linux/desktop-integration.md](references/platforms/linux/desktop-integration.md) | Desktop entries, icons, MIME types, notifications, tray, D-Bus, portals, shortcuts, clipboard, drag and drop, settings and single-instance behaviour on Linux desktops | researched | 2026-12-04 |
| [references/platforms/linux/desktop.md](references/platforms/linux/desktop.md) | KDE Plasma, GNOME, XFCE and Cinnamon behaviour, Wayland protocol support, portals, theming, HiDPI, shortcuts and shell configuration | researched | 2026-12-04 |
| [references/platforms/linux/distributions.md](references/platforms/linux/distributions.md) | Package managers, development toolchains, release models and cross-distro build strategy for Arch, CachyOS, Debian, Ubuntu, Fedora, openSUSE, NixOS, Alpine and Gentoo | researched | 2026-12-04 |
| [references/platforms/linux/gpu-portability.md](references/platforms/linux/gpu-portability.md) | How to inventory a Linux GPU from sysfs and DRM, classify NVIDIA/AMD/Intel correctly, initialize EGL surfaceless, verify offscreen rendering on hardware and llvmpipe, and keep detection, API initialization, rendering and presentation as separate claims | verified | 2026-12-05 |
| [references/platforms/linux/gpu-presentation-and-readback.md](references/platforms/linux/gpu-presentation-and-readback.md) | How to prove each GPU claim separately — hardware detected, API initialized, frame rendered, pixels read back, frame presented by a compositor, benchmark measured — and why an offscreen framebuffer, a software ICD or a screenshot is not a presented frame | verified | 2026-12-06 |
| [references/platforms/linux/infrastructure-index.md](references/platforms/linux/infrastructure-index.md) | Route Phase 9 infrastructure work across booted VMs, GPU vendor portability, Docker/Podman parity, real brokers, executed CI provenance, local PKI, secure updates, the evidence model and technical-debt dispositions | verified | 2026-12-05 |
| [references/platforms/linux/linux-first-index.md](references/platforms/linux/linux-first-index.md) | Linux as the primary build and verification host, with Windows and macOS compatibility engineering that never pretends a cross-build or compatibility layer is a native run | verified | 2026-12-05 |
| [references/platforms/linux/linux-first-linux-abi-libraries.md](references/platforms/linux/linux-first-linux-abi-libraries.md) | glibc and musl baselines, symbol versions, sonames, RPATH/RUNPATH, pkg-config, ELF inspection and portable native dependency strategy | verified | 2026-12-05 |
| [references/platforms/linux/linux-first-linux-debugging-profiling.md](references/platforms/linux/linux-first-linux-debugging-profiling.md) | GDB, core dumps, perf, sysprof, sanitizers, strace and valgrind availability, profiling interpretation and evidence limits | verified | 2026-12-05 |
| [references/platforms/linux/linux-first-linux-desktop-runtime.md](references/platforms/linux/linux-first-linux-desktop-runtime.md) | Session and service lifecycles, Wayland/X11 differences, KDE and GNOME integration, portals, and evidence that separates unit validation from a running desktop service | verified | 2026-12-05 |
| [references/platforms/linux/linux-first-linux-filesystem-security.md](references/platforms/linux/linux-first-linux-filesystem-security.md) | Path and file semantics, ACLs, capabilities, user namespaces, bubblewrap and Flatpak confinement, with executable checks and explicit limits | verified | 2026-12-05 |
| [references/platforms/linux/linux-first-linux-hardware-gpu.md](references/platforms/linux/linux-first-linux-hardware-gpu.md) | DRM/KMS, udev, Mesa, Vulkan/OpenGL, Wayland buffers, headless versus hardware rendering, and hardware evidence that cannot be inferred from a successful window | verified | 2026-12-05 |
| [references/platforms/linux/linux-first-linux-native-testing.md](references/platforms/linux/linux-first-linux-native-testing.md) | Build and runtime compatibility across rolling Arch/CachyOS and stable Debian/Ubuntu/Fedora, including host-versus-container evidence and reproducible test matrices | verified | 2026-12-05 |
| [references/platforms/linux/linux-first-linux-networking-ipc.md](references/platforms/linux/linux-first-linux-networking-ipc.md) | Unix and IP sockets, D-Bus, pipes, shared memory, systemd socket activation, peer credentials, namespaces and permission boundaries | verified | 2026-12-05 |
| [references/platforms/linux/linux-first-linux-packaging.md](references/platforms/linux/linux-first-linux-packaging.md) | Choosing a Linux package format, building real artifacts on CachyOS, validating payloads, and separating a manifest check from an installed package | verified | 2026-12-05 |
| [references/platforms/linux/linux.md](references/platforms/linux/linux.md) | How the Linux system model works and which commands diagnose permissions, services, display, audio, libraries and resources | researched | 2026-12-04 |
| [references/platforms/linux/packaging.md](references/platforms/linux/packaging.md) | Build and ship AppImage, Flatpak, Snap, deb, RPM, Arch packages, Nix and portable tarballs, with signing, updates and clean-system testing | researched | 2026-12-05 |
| [references/platforms/linux/production-ci-cd-linux.md](references/platforms/linux/production-ci-cd-linux.md) | Design and execute a Linux-first CI/CD pipeline with local runners, GitHub Actions, GitLab CI and Jenkins, reproducible builds, caching, artifacts, signing, security checks, deployment validation and rollback automation | verified | 2026-12-05 |
| [references/platforms/linux/production-deployment-infrastructure.md](references/platforms/linux/production-deployment-infrastructure.md) | Build and operate a local Linux deployment with Docker or Podman, Compose, Nginx or Caddy, TLS, secrets, health checks, blue/green and canary traffic, rollback, resource limits, log rotation and persistent storage | verified | 2026-12-05 |
| [references/platforms/linux/production-desktop-integration.md](references/platforms/linux/production-desktop-integration.md) | Build and verify a complete Linux desktop application across GTK4 or Qt6, KDE Plasma and GNOME conventions, D-Bus, Wayland/XWayland, portals, notifications, clipboard, shortcuts, tray, desktop entries and icons | verified | 2026-12-05 |
| [references/platforms/linux/production-distro-compatibility.md](references/platforms/linux/production-distro-compatibility.md) | A practical compatibility matrix for package dependencies, glibc and ABI, filesystem behaviour, systemd, permissions, desktop integration and runtime diagnostics across five Linux distributions | verified | 2026-12-05 |
| [references/platforms/linux/production-gpu-presentation.md](references/platforms/linux/production-gpu-presentation.md) | Diagnose NVIDIA, AMD and Intel graphics through DRM, GBM, Mesa, EGL, OpenGL and Vulkan, separate detection from initialization and rendering, and verify actual frame presentation without inventing benchmarks | verified | 2026-12-05 |
| [references/platforms/linux/production-index.md](references/platforms/linux/production-index.md) | Route Linux packaging, distribution, desktop, GPU, deployment, reliability, performance, CI/CD and release work, with a thirteen-dimension evidence ladder and explicit execution boundaries | verified | 2026-12-05 |
| [references/platforms/linux/production-packaging-lifecycle.md](references/platforms/linux/production-packaging-lifecycle.md) | A complete Linux packaging contract for AppImage, Flatpak, DEB, RPM and Arch artifacts, including disposable install tests, signed repositories, permissions, desktop integration and rollback | verified | 2026-12-05 |
| [references/platforms/linux/production-performance-profiling.md](references/platforms/linux/production-performance-profiling.md) | Investigate CPU, memory, I/O, network, startup, contention and leaks with perf, GDB, sanitizers, Valgrind, heaptrack, strace, ltrace and bpftrace, and prove an optimization with reproducible before-and-after measurements | verified | 2026-12-05 |
| [references/platforms/linux/production-release-operations.md](references/platforms/linux/production-release-operations.md) | Ship and maintain Linux software with a production-readiness review, versioning, artifact provenance, signing, staged rollout, observability, incident response, backup drills and a maintenance contract | verified | 2026-12-05 |
| [references/platforms/linux/production-reliability-recovery.md](references/platforms/linux/production-reliability-recovery.md) | Run and recover stateful Linux services: PostgreSQL backup and PITR, replication and failover, Redis persistence, NATS and RabbitMQ delivery semantics, Kafka consumer recovery, migration rollback and queue monitoring | verified | 2026-12-05 |

### macos

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/platforms/macos/macos-compatibility.md](references/platforms/macos/macos-compatibility.md) | Darwin/XNU, Apple Silicon and Intel, Mach-O, frameworks, APFS behavior, bundle layout, hardened runtime, signing and notarization concepts | researched | 2026-12-05 |
| [references/platforms/macos/macos-cross-inspection.md](references/platforms/macos/macos-cross-inspection.md) | What can be cross-built from Linux, how to inspect Mach-O and bundles, universal binaries, explicit macOS runner jobs and the boundary between inspection and a native run | researched | 2026-12-05 |

### macos-bsd-chromeos

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md](references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md) | Platform rules that differ from Linux and Windows: macOS bundles, signing and permissions, BSD packaging and sandboxing, ChromeOS Linux containers | researched | 2026-12-04 |

### windows

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/platforms/windows/advanced-windows-integration.md](references/platforms/windows/advanced-windows-integration.md) | How to build Windows applications that integrate with the shell, run in the background, cross process boundaries and respect Windows security boundaries | researched | 2026-12-05 |
| [references/platforms/windows/application-frameworks.md](references/platforms/windows/application-frameworks.md) | Choosing and building Windows desktop apps across Win32, WinUI 3, WPF, WinForms, MAUI, Avalonia, Qt, Electron, Tauri and Flutter | researched | 2026-12-04 |
| [references/platforms/windows/packaging-distribution.md](references/platforms/windows/packaging-distribution.md) | Turning a Windows build into an installable, signed, updatable product: MSIX, MSI, EXE installers, package managers and Store delivery | researched | 2026-12-04 |
| [references/platforms/windows/windows-compatibility.md](references/platforms/windows/windows-compatibility.md) | Win32/Win64 concepts, MSVC and MinGW toolchains, PE binaries, paths and filesystems, services, DLL loading, PowerShell and automated checks without claiming native Windows execution | researched | 2026-12-05 |
| [references/platforms/windows/windows-cross-build.md](references/platforms/windows/windows-cross-build.md) | Cross-compiling PE artifacts from Linux, MinGW and Go examples, Wine as a compatibility layer, hosted Windows runners, automated checks and honest evidence labels | researched | 2026-12-05 |
| [references/platforms/windows/windows.md](references/platforms/windows/windows.md) | How Windows actually works under an application: Win32 objects, registry, services, DLLs, COM, permissions, and the shell/CLI surface | researched | 2026-12-04 |

### wsl-containers

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/platforms/wsl-containers/wsl-and-containers.md](references/platforms/wsl-containers/wsl-and-containers.md) | How WSL 1/2 work, how to configure them for development, and how to build, run and secure containers with Docker and Podman | researched | 2026-12-04 |

## Application types

### automation

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/automation/automation-tools.md](references/application-types/automation/automation-tools.md) | How to design scheduled and event-driven automation with explicit run state, idempotency, secrets, observability and recoverable failure | researched | 2026-12-13 |

### backend-services

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/backend-services/apis-and-networking.md](references/application-types/backend-services/apis-and-networking.md) | How HTTP, gRPC, GraphQL and realtime APIs work, and how to design, secure and operate the network edge | researched | 2026-12-04 |
| [references/application-types/backend-services/distributed-systems.md](references/application-types/backend-services/distributed-systems.md) | How to design services that survive partial failure, duplicate delivery, clock skew and inconsistency | researched | 2026-12-04 |

### catalog

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/catalog/application-catalog.md](references/application-types/catalog/application-catalog.md) | How each major application category differs in runtime surface, lifecycle, architecture, platform APIs, packaging and testing, with a decision matrix into the deep references | researched | 2026-12-13 |

### cli

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/cli/cli-applications.md](references/application-types/cli/cli-applications.md) | How to design, implement, test, package and distribute command-line tools that behave correctly in scripts, terminals and CI | researched | 2026-12-05 |

### communication

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/communication/communication-applications.md](references/application-types/communication/communication-applications.md) | How to design chat, email, presence, push, voice/video and federated communication products with explicit delivery, ordering, identity and abuse boundaries | researched | 2026-12-13 |

### database-applications

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/database-applications/database-applications.md](references/application-types/database-applications/database-applications.md) | How to design a database client application around metadata, streaming results, explicit transactions, credential safety and honest testing | researched | 2026-12-13 |

### desktop

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/desktop/advanced-desktop.md](references/application-types/desktop/advanced-desktop.md) | How to structure a long-lived desktop application across GTK, Qt, Rust-native, webview, .NET and Flutter toolkits: windows, state, background work, settings, capabilities, packaging and update paths | researched | 2026-12-05 |

### developer-tools

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/developer-tools/developer-tools.md](references/application-types/developer-tools/developer-tools.md) | How to build developer tools around LSP, DAP, editor extensions, indexing, sandboxing, packaging and testing | researched | 2026-12-13 |

### discord

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/discord/discord-clients-and-plugins.md](references/application-types/discord/discord-clients-and-plugins.md) | How to build official Discord bots, apps and plugin architectures with the Gateway, OAuth2, slash commands, rate limits, sandboxing and platform policy boundaries | researched | 2026-12-13 |

### embedded

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/embedded/embedded-applications.md](references/application-types/embedded/embedded-applications.md) | How to structure embedded application firmware across bare metal and RTOS targets, with hardware abstraction, task design, watchdog, power, secure update and on-target verification | researched | 2026-12-13 |

### game-mods

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/game-mods/game-mods.md](references/application-types/game-mods/game-mods.md) | How to design and ship game mods with official modding APIs, loaders, content pipelines, scripting sandboxes, version compatibility and anti-cheat boundaries | researched | 2026-12-13 |

### games

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/games/advanced-graphics.md](references/application-types/games/advanced-graphics.md) | How a GPU executes work, how explicit APIs manage memory and hazards, how to pace frames, and how to measure and debug a renderer in production | researched | 2026-12-05 |
| [references/application-types/games/engine-catalog.md](references/application-types/games/engine-catalog.md) | Practical comparison of Godot, Unity, Unreal, Bevy, Fyrox, Macroquad, raylib, SDL, MonoGame, Stride, Defold, GameMaker, LibGDX and Cocos for real projects | researched | 2026-12-05 |
| [references/application-types/games/game-development.md](references/application-types/games/game-development.md) | Frame loops, game architecture, physics, assets, netcode, engine choice and platform packaging for real-time games | researched | 2026-12-04 |
| [references/application-types/games/graphics-apis.md](references/application-types/games/graphics-apis.md) | GPU pipeline model, API selection, shaders, synchronisation, presentation and graphics debugging | researched | 2026-12-04 |

### graphql

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/graphql/graphql-services.md](references/application-types/graphql/graphql-services.md) | How to design and operate a GraphQL service with a stable schema, bounded query cost, resolver-level authorization and testable contracts | researched | 2026-12-13 |

### media

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/media/advanced-multimedia.md](references/application-types/media/advanced-multimedia.md) | How to design, build, debug and verify audio, video and image pipelines with FFmpeg, GStreamer, PipeWire and platform media stacks | researched | 2026-12-05 |
| [references/application-types/media/media-and-system-applications.md](references/application-types/media/media-and-system-applications.md) | Engineering audio/video, imaging, file-management, monitoring, security, virtualization and audio-plugin applications, with pipeline models, platform APIs, packaging and test limits | researched | 2026-12-05 |

### mobile

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/mobile/advanced-mobile.md](references/application-types/mobile/advanced-mobile.md) | How to architect Android and iOS applications around platform lifecycle, offline sync, native modules and store release constraints | researched | 2026-12-05 |
| [references/application-types/mobile/android.md](references/application-types/mobile/android.md) | How to set up, structure, build, test, package and ship Android applications with Kotlin, Java, native code and cross-platform toolkits | researched | 2026-12-05 |
| [references/application-types/mobile/apple.md](references/application-types/mobile/apple.md) | How to structure, build, test, sign and ship iOS and macOS applications with Swift, SwiftUI, UIKit, Objective-C and cross-platform toolkits | researched | 2026-12-05 |
| [references/application-types/mobile/mobile.md](references/application-types/mobile/mobile.md) | How to build, test, sign and ship mobile apps natively and with cross-platform toolkits | researched | 2026-12-04 |

### plugins

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/plugins/advanced-plugins.md](references/application-types/plugins/advanced-plugins.md) | How to design, implement, secure, version and operate plugin systems across native, .NET, WebAssembly and script hosts | researched | 2026-12-05 |
| [references/application-types/plugins/browser-extensions-and-plugins.md](references/application-types/plugins/browser-extensions-and-plugins.md) | How to design, secure, test and distribute browser extensions, editor extensions, native messaging hosts and in-application plugin systems | researched | 2026-12-05 |

### synchronization

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/synchronization/synchronization-tools.md](references/application-types/synchronization/synchronization-tools.md) | How to design file synchronization, backup and restore products with explicit change detection, chunking, conflict policy, encryption and resumable transfer | researched | 2026-12-13 |

### web

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/application-types/web/advanced-web.md](references/application-types/web/advanced-web.md) | How to design, secure, test and operate a complete web application across frontend, backend, data and deployment boundaries | researched | 2026-12-13 |
| [references/application-types/web/backend.md](references/application-types/web/backend.md) | How to structure, secure, operate and deploy the server side of a web application across major ecosystems | researched | 2026-12-04 |
| [references/application-types/web/component-languages.md](references/application-types/web/component-languages.md) | How JSX/TSX, Vue SFC, Svelte, Astro, MDX, AssemblyScript, WGSL and compile-to-JavaScript languages are compiled, typed, tested and integrated into a web build | researched | 2026-12-05 |
| [references/application-types/web/frameworks.md](references/application-types/web/frameworks.md) | How the major frontend and full-stack frameworks differ, and which one fits a given product constraint | researched | 2026-12-04 |
| [references/application-types/web/frontend.md](references/application-types/web/frontend.md) | How browsers render, how to structure frontend code, and how to make interfaces fast, accessible and secure | researched | 2026-12-04 |
| [references/application-types/web/real-time-web-applications.md](references/application-types/web/real-time-web-applications.md) | How to design live web features with WebSocket or server-sent events: connection lifecycle, subscriptions, presence, fan-out, backpressure, resume and live operations | researched | 2026-12-13 |

## Engineering

### advanced

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/advanced/index.md](references/engineering/advanced/index.md) | How to use the advanced references, what coverage levels mean, and which page owns which production concern | verified | 2026-12-05 |

### ai

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/ai/agentic-ai-systems.md](references/engineering/ai/agentic-ai-systems.md) | Engineering local and hosted AI systems that call tools, retrieve evidence, persist state, coordinate workers and survive adversarial input, with honest measurement of model and application capability | verified | 2026-12-07 |
| [references/engineering/ai/ml-and-inference.md](references/engineering/ai/ml-and-inference.md) | Evaluation, training, acceleration, model export, serving and on-device inference for real applications | researched | 2026-12-04 |

### algorithms

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/algorithms/algorithms-and-data-structures.md](references/engineering/algorithms/algorithms-and-data-structures.md) | How to choose data structures and algorithms from operation mix, memory layout and measured workload instead of asymptotic notation alone | researched | 2026-12-13 |

### architecture

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/architecture/advanced-architecture.md](references/engineering/architecture/advanced-architecture.md) | How 22 application architectures work, when they are justified, what they cost, and how to migrate between them without a rewrite | researched | 2026-12-05 |
| [references/engineering/architecture/advanced-modernization.md](references/engineering/architecture/advanced-modernization.md) | How to upgrade frameworks, migrate languages and replace UI or data layers in existing applications without losing behaviour, with parity evidence and rollback | researched | 2026-12-05 |
| [references/engineering/architecture/application-lifecycle.md](references/engineering/architecture/application-lifecycle.md) | How to design one lifecycle model across desktop, mobile, web and service applications: startup, readiness, suspension, shutdown, update and crash recovery | researched | 2026-12-13 |

### autonomy

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/autonomy/debugging-and-rca.md](references/engineering/autonomy/debugging-and-rca.md) | How to reproduce a defect, collect evidence, isolate a cause, distinguish it from the symptom, fix it and prove the fix with a regression test | verified | 2026-12-06 |
| [references/engineering/autonomy/delivery-and-release.md](references/engineering/autonomy/delivery-and-release.md) | How to build reproducibly, validate artefacts, version and document a release, test install/upgrade/uninstall, and state platform and signing limits honestly | verified | 2026-12-06 |
| [references/engineering/autonomy/implementation.md](references/engineering/autonomy/implementation.md) | How to implement features across modules, change APIs and schemas safely, add tests alongside code, and record which language ecosystems were executed versus documented | verified | 2026-12-06 |
| [references/engineering/autonomy/index.md](references/engineering/autonomy/index.md) | How the Phase 11 pages fit together, what the six labs actually executed, and how to read autonomous capability without inflating documentation into proof | verified | 2026-12-06 |
| [references/engineering/autonomy/large-repositories.md](references/engineering/autonomy/large-repositories.md) | How to search efficiently, build symbol and dependency maps, select context, analyse change impact, split parallel work and integrate independent changes safely | verified | 2026-12-06 |
| [references/engineering/autonomy/repository-intelligence.md](references/engineering/autonomy/repository-intelligence.md) | How to inventory languages, builds, entry points, packages, dependencies, tests, configuration and risk from source evidence, and how to separate verified facts from assumptions | verified | 2026-12-06 |
| [references/engineering/autonomy/requirements-and-planning.md](references/engineering/autonomy/requirements-and-planning.md) | How to separate required behaviour from optional improvement, expose ambiguity, write acceptance criteria, analyse impact and produce a plan whose completion can be checked | verified | 2026-12-06 |
| [references/engineering/autonomy/review-and-self-correction.md](references/engineering/autonomy/review-and-self-correction.md) | How to review an agent's own change for correctness, security, maintainability, performance, compatibility and test quality, classify findings and verify corrections | verified | 2026-12-06 |
| [references/engineering/autonomy/testing-engineering.md](references/engineering/autonomy/testing-engineering.md) | How to select unit, integration, end-to-end, property, mutation, fuzz, contract and performance tests, and how to state what each test does and does not prove | verified | 2026-12-06 |
| [references/engineering/autonomy/validation-and-generalization.md](references/engineering/autonomy/validation-and-generalization.md) | Clean-context evaluation, blind task authoring, multi-language implementation evidence, repository generalization, advanced debugging and testing, delivery proof and the limits of each claim | verified | 2026-12-06 |

### cloud

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/cloud/cloud-architecture.md](references/engineering/cloud/cloud-architecture.md) | How to choose cloud workload shapes and design identity, network, data, resilience, cost controls and migration paths without treating a provider catalogue as architecture | researched | 2026-12-13 |

### cryptography

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/cryptography/cryptography-engineering.md](references/engineering/cryptography/cryptography-engineering.md) | How to select vetted cryptographic primitives and manage keys, nonces, protocols and migrations without inventing cryptography | researched | 2026-12-13 |

### databases

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/databases/advanced-databases.md](references/engineering/databases/advanced-databases.md) | How storage engines, query planners, isolation, replication and distribution behave under production load, and how to operate them safely | researched | 2026-12-05 |
| [references/engineering/databases/data-engineering.md](references/engineering/databases/data-engineering.md) | Batch and streaming pipelines, storage formats, transformation, orchestration, quality, schema evolution and governance | researched | 2026-12-04 |
| [references/engineering/databases/databases.md](references/engineering/databases/databases.md) | Relational schema design, indexing, query plans, isolation, migrations, pooling, backups and choosing among database engines | researched | 2026-12-04 |
| [references/engineering/databases/distributed-databases.md](references/engineering/databases/distributed-databases.md) | How PostgreSQL 17 primary/standby replication actually works, how to measure lag, gate commits on quorum, promote without split-brain, restore to a point in time, route writes with a protocol check and coordinate migrations | verified | 2026-12-06 |

### debugging

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/debugging/advanced-debugging.md](references/engineering/debugging/advanced-debugging.md) | How to investigate races, memory corruption, deadlocks, ABI and dependency failures, rendering and platform bugs, and prove the fix addresses the cause | researched | 2026-12-05 |
| [references/engineering/debugging/debugging.md](references/engineering/debugging/debugging.md) | A repeatable diagnostic method with the tools for native, managed, GUI and distributed failures | researched | 2026-12-04 |

### deployment

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/deployment/advanced-build-release.md](references/engineering/deployment/advanced-build-release.md) | Designing multi-language build graphs, reproducible artifacts, cross toolchains, signing, release gates and rollback for Linux and Windows | researched | 2026-12-05 |
| [references/engineering/deployment/ci-cd-and-release.md](references/engineering/deployment/ci-cd-and-release.md) | Designing build and test pipelines, multi-platform matrices, secret handling, signing, release automation and rollback | researched | 2026-12-04 |
| [references/engineering/deployment/ci-provenance.md](references/engineering/deployment/ci-provenance.md) | How to execute a real GitHub Actions workflow locally with act, prove artifact and cache behaviour, gate releases on failing tests, and bind an artifact to signed in-toto/SLSA-shaped provenance without claiming a hosted runner | verified | 2026-12-05 |
| [references/engineering/deployment/container-runtime-parity.md](references/engineering/deployment/container-runtime-parity.md) | What actually differs between rootful Docker and rootless Podman for reproducible builds, OCI archives, limits, healthchecks, volumes, bridge DNS, registry digests, cosign signing and Compose, with the observed differences from one host | verified | 2026-12-05 |
| [references/engineering/deployment/hosted-ci-provenance.md](references/engineering/deployment/hosted-ci-provenance.md) | How to obtain and verify evidence from a real hosted runner instead of a local emulator: manual dispatch, least privilege, SHA-pinned actions, deterministic tar, artifact download and re-hash, and the limits of a single run | verified | 2026-12-06 |
| [references/engineering/deployment/packaging-and-updates.md](references/engineering/deployment/packaging-and-updates.md) | Cross-platform packaging channel selection, versioning, signing, auto-update design and lifecycle policy | researched | 2026-12-04 |
| [references/engineering/deployment/secure-updates.md](references/engineering/deployment/secure-updates.md) | How to design and verify a signed update path: manifest binding, digest pinning, rollback and freeze attacks, TUF-style role separation, key rotation and revocation, verification order, staged rollout and failure handling, with the boundaries of the local lab evidence | verified | 2026-12-05 |

### design

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/design/accessibility-i18n.md](references/engineering/design/accessibility-i18n.md) | WCAG 2.2 conformance, keyboard and screen-reader support, desktop accessibility APIs, ICU messages, bidi, locale data and translation workflow | researched | 2026-12-04 |
| [references/engineering/design/application-configuration-and-secrets.md](references/engineering/design/application-configuration-and-secrets.md) | How to design validated application configuration and a secret lifecycle across desktop, web, service and container deployments, including precedence, reload, keyrings and rotation | researched | 2026-12-13 |
| [references/engineering/design/application-state-management.md](references/engineering/design/application-state-management.md) | How to decide where application state lives, which copy is authoritative, when it is persisted, and how UI, domain, server and local state stay consistent across app types | researched | 2026-12-13 |
| [references/engineering/design/ui-ux.md](references/engineering/design/ui-ux.md) | Interface architecture, visual systems, states, theming, HiDPI and adapting one product across desktop platforms | researched | 2026-12-04 |

### method

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/method/architecture-selection.md](references/engineering/method/architecture-selection.md) | How to choose paradigms, boundaries and patterns from constraints, and how to record and evolve the decision | researched | 2026-12-05 |
| [references/engineering/method/engineering-workflow.md](references/engineering/method/engineering-workflow.md) | The end-to-end procedure for substantial engineering work, including permissions, verification, release, upgrade, recovery and reporting | researched | 2026-12-13 |
| [references/engineering/method/evidence-and-reporting.md](references/engineering/method/evidence-and-reporting.md) | How to grade claims, verify versions and write documentation and reports that stay true | researched | 2026-12-04 |
| [references/engineering/method/evidence-at-scale.md](references/engineering/method/evidence-at-scale.md) | A precise definition of every Phase 10 evidence dimension, the step tag that credits it, the claim it supports, the claim it does not support, and the common substitutions that produce false confidence | verified | 2026-12-06 |
| [references/engineering/method/evidence-model.md](references/engineering/method/evidence-model.md) | How Phase 9 separates documented, static, compiled, unit, integration, runtime, native, container, VM, real-service, hardware, rendering, presentation, hosted-runner and audited evidence, and how a passing tagged step—not prose—credits a dimension | verified | 2026-12-05 |
| [references/engineering/method/new-project-workflow.md](references/engineering/method/new-project-workflow.md) | The end-to-end procedure for a new project: requirements, architecture, stack choice, scaffold, dependencies, first tests, packaging and the release gate | researched | 2026-12-13 |
| [references/engineering/method/repository-analysis.md](references/engineering/method/repository-analysis.md) | A repeatable method for mapping an unfamiliar repository, its build, entry points, data flow and history | researched | 2026-12-04 |

### networking

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/networking/advanced-networking.md](references/engineering/networking/advanced-networking.md) | How application traffic behaves across TCP, QUIC, TLS, DNS, HTTP/2 and HTTP/3, and how to design, observe and debug systems that survive network failure | researched | 2026-12-05 |
| [references/engineering/networking/broker-clusters.md](references/engineering/networking/broker-clusters.md) | How four broker families replicate and elect leaders, what each delivery guarantee actually means, how to measure failover and loss, and which failures a single-host three-container cluster cannot reproduce | verified | 2026-12-06 |
| [references/engineering/networking/messaging-brokers.md](references/engineering/networking/messaging-brokers.md) | How four real brokers differ in acknowledgement, consumer groups, lag, retries, dead letters, persistence, ordering and backpressure, with observed single-node evidence and the production properties that were not tested | verified | 2026-12-05 |
| [references/engineering/networking/network-reliability.md](references/engineering/networking/network-reliability.md) | How to distinguish a dead backend, a link partition, a slow proxy and an exhausted client pool; how retries, backoff, circuit breakers, token buckets and timeouts interact; and what a single-host container network can and cannot prove about real networks | verified | 2026-12-06 |

### operations

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/operations/observability-and-incidents.md](references/engineering/operations/observability-and-incidents.md) | How to wire an OpenTelemetry, Prometheus, Loki and Jaeger stack, define an SLI and error budget, alert on burn rate, run a multi-service failure exercise and write a timeline and root-cause analysis without inventing evidence | verified | 2026-12-06 |
| [references/engineering/operations/reliability-engineering.md](references/engineering/operations/reliability-engineering.md) | How to design and verify failure handling: fault-injection experiments with a hypothesis and abort condition, backup restore tests, RTO/RPO measurement, graceful degradation, rolling upgrades, canary gates, load and soak tests, resource isolation and cleanup | verified | 2026-12-06 |
| [references/engineering/operations/scale-index.md](references/engineering/operations/scale-index.md) | Route Phase 10 work across distributed PostgreSQL, broker clusters, network reliability, observability and incidents, reliability engineering, GPU presentation, hosted CI provenance and the eighteen-dimension evidence model | verified | 2026-12-06 |

### performance

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/performance/advanced-performance.md](references/engineering/performance/advanced-performance.md) | How to measure, diagnose and improve CPU, memory, GPU, I/O, startup, battery and build performance without trading away correctness or quality | researched | 2026-12-05 |
| [references/engineering/performance/application-caching.md](references/engineering/performance/application-caching.md) | How to design cache layers across browser, CDN, service, process and local storage: keys, scope, freshness, invalidation, stampede control and security | researched | 2026-12-13 |
| [references/engineering/performance/performance.md](references/engineering/performance/performance.md) | How to profile CPU, memory, GPU, I/O and startup time on Linux and Windows, and how to prove an optimisation worked | researched | 2026-12-04 |

### production

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/production/alerting-incident-response.md](references/engineering/production/alerting-incident-response.md) | Turn SLIs and error budgets into actionable alerts, route and run an incident, diagnose from telemetry, and close the loop with a blameless postmortem | researched | 2026-12-05 |
| [references/engineering/production/application-security.md](references/engineering/production/application-security.md) | Turn a threat model into executable abuse-case tests, with emphasis on authentication, object-level authorization, sessions, input/output handling, secrets and controlled local security testing | researched | 2026-12-05 |
| [references/engineering/production/build-artifacts-provenance.md](references/engineering/production/build-artifacts-provenance.md) | Produce identifiable, reproducible and verifiable build artifacts; bind source, builder, SBOM and provenance to a digest; sign and verify before promotion | researched | 2026-12-05 |
| [references/engineering/production/ci-cd-platforms.md](references/engineering/production/ci-cd-platforms.md) | Choose, structure, secure and migrate a CI/CD platform; understand runner and executor models, provider syntax, caching, matrices, secrets and the boundary between local evidence and hosted execution | researched | 2026-12-05 |
| [references/engineering/production/cross-platform-delivery.md](references/engineering/production/cross-platform-delivery.md) | Ship and support Linux, Windows and macOS software by distinguishing host, target and runner, recording native execution evidence, and refusing to turn cross-compilation or a container into a platform claim | researched | 2026-12-05 |
| [references/engineering/production/database-production.md](references/engineering/production/database-production.md) | Operate PostgreSQL, SQLite and Redis under real workloads: index and plan analysis, transaction isolation, pooling, migrations, backup/restore, replication, integrity, observability and capacity | researched | 2026-12-05 |
| [references/engineering/production/deployment-strategies.md](references/engineering/production/deployment-strategies.md) | Run a reversible deployment: production-like staging, health and readiness, rolling, blue/green and canary traffic, feature flags, observability gates, rollback versus roll-forward, and honest evidence boundaries | researched | 2026-12-05 |
| [references/engineering/production/distributed-systems.md](references/engineering/production/distributed-systems.md) | Choose service boundaries and transports, run queues and streams, and design idempotent, retryable, backpressured and observable interactions that survive partial failure | researched | 2026-12-05 |
| [references/engineering/production/enterprise-maintenance.md](references/engineering/production/enterprise-maintenance.md) | Run a long-lived software estate: prioritise debt, govern architecture, manage dependency and API lifecycles, plan multi-stage modernisation, schedule maintenance and price change risk | researched | 2026-12-05 |
| [references/engineering/production/index.md](references/engineering/production/index.md) | How to use the Phase 6 production layer: route from a delivery, observability, security, distributed-system, database or maintenance task to the owning page, and read the evidence without confusing a configuration file with an executed service | researched | 2026-12-05 |
| [references/engineering/production/supply-chain-security.md](references/engineering/production/supply-chain-security.md) | Produce, verify and retain release supply-chain evidence: vulnerability triage, SBOMs, artifact signatures, provenance attestations, reproducible builds and compromised-package response | researched | 2026-12-05 |
| [references/engineering/production/telemetry-stack.md](references/engineering/production/telemetry-stack.md) | Build and verify a working telemetry pipeline from application SDK to collector, metrics, logs, traces and dashboards, and distinguish a queried backend from a configuration file | researched | 2026-12-05 |

### project-lifecycle

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/project-lifecycle/ai-project-execution.md](references/engineering/project-lifecycle/ai-project-execution.md) | Extending the Phase 14 agent architecture with a project manager that plans, orders work, identifies blockers, reports progress, requests approval and cannot declare completion without verification evidence | verified | 2026-12-07 |
| [references/engineering/project-lifecycle/application-and-security.md](references/engineering/project-lifecycle/application-and-security.md) | Architecture, persistent schema, API, user interface, validation, Phase 15 security controls, tests, reproducible packaging, installation, backup and restore of the integrated Phase 16 application | verified | 2026-12-07 |
| [references/engineering/project-lifecycle/autonomous-execution.md](references/engineering/project-lifecycle/autonomous-execution.md) | Durable project state, dependency-aware task execution, evidence-gated completion, checkpoints, process termination, recovery, interrupted writes and replanning | verified | 2026-12-07 |
| [references/engineering/project-lifecycle/cicd-engineering.md](references/engineering/project-lifecycle/cicd-engineering.md) | Pipeline stages, real local runners, build and test automation, static and security checks, caching, parallel jobs, retries, approval gates, failure reporting and reproducibility | verified | 2026-12-07 |
| [references/engineering/project-lifecycle/cross-platform-delivery.md](references/engineering/project-lifecycle/cross-platform-delivery.md) | Managing Linux, Windows, macOS, Android and web targets with an explicit matrix separating native execution, cross-compilation, static analysis, documentation-only coverage and unverified behaviour | verified | 2026-12-07 |
| [references/engineering/project-lifecycle/deployment-and-operations.md](references/engineering/project-lifecycle/deployment-and-operations.md) | Configuration and environment separation, service lifecycle, health and readiness, blue/green, canary, rolling updates, database migrations, backup and restore, configuration rollback and failure recovery on local Linux | verified | 2026-12-07 |
| [references/engineering/project-lifecycle/index.md](references/engineering/project-lifecycle/index.md) | Index of the Phase 16 references for requirements, repository and issue management, autonomous execution, CI/CD, release, deployment, observability, maintenance, cross-platform delivery, AI project management and the integrated application | verified | 2026-12-07 |
| [references/engineering/project-lifecycle/maintenance-and-dependencies.md](references/engineering/project-lifecycle/maintenance-and-dependencies.md) | Dependency inventory, outdated and vulnerable detection with evidence, licences, runtime compatibility, abandonment classification, upgrade planning, upgrade testing with rollback and technical-debt tracking | verified | 2026-12-07 |
| [references/engineering/project-lifecycle/observability-and-operations.md](references/engineering/project-lifecycle/observability-and-operations.md) | Structured logs, metrics, tracing concepts, health and readiness, SLIs, SLOs, error budgets, alert rules, incident records and dashboards, with a demonstrated failure detection | verified | 2026-12-07 |
| [references/engineering/project-lifecycle/project-planning.md](references/engineering/project-lifecycle/project-planning.md) | Turning a software requirement into a specification, acceptance criteria, dependency graph, milestones, risk register, estimates and a verification plan that can be executed and checked | verified | 2026-12-07 |
| [references/engineering/project-lifecycle/release-engineering.md](references/engineering/project-lifecycle/release-engineering.md) | Semantic versioning, release candidates, changelogs, deterministic artifacts, hashing, local signing and verification, manifests, SBOM, install, upgrade, failed upgrade, rollback and archival | verified | 2026-12-07 |
| [references/engineering/project-lifecycle/repository-and-issues.md](references/engineering/project-lifecycle/repository-and-issues.md) | Repository discovery, real local Git operations, issue classification, duplicate detection, dependency ordering, assignment, review policy and release-blocking detection | verified | 2026-12-07 |

### project-management

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/project-management/documentation-and-project-management.md](references/engineering/project-management/documentation-and-project-management.md) | Reading unfamiliar codebases, building plans and task breakdowns, commit and changelog conventions, ADRs and documentation formats | researched | 2026-12-04 |
| [references/engineering/project-management/infrastructure-technical-debt.md](references/engineering/project-management/infrastructure-technical-debt.md) | Which accepted Phase 8 debts Phase 9 resolved with executable evidence, which are only partially closed, and which remain open, with the regression mechanism that keeps the resolution honest | verified | 2026-12-05 |

### repository

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/repository/api-evolution.md](references/engineering/repository/api-evolution.md) | How to change a live API without breaking independent consumers, including compatibility rules, versioning, contract tests, deprecation, rollout and removal | researched | 2026-12-05 |
| [references/engineering/repository/change-workflow.md](references/engineering/repository/change-workflow.md) | A 12-step procedure for changing an existing repository safely, from baseline and branch isolation through targeted tests, diff review, commit hygiene and handover | researched | 2026-12-05 |
| [references/engineering/repository/ci-cd-release.md](references/engineering/repository/ci-cd-release.md) | Design a pipeline that produces immutable evidence, promote the same artifact through environments, deploy with a safe strategy, and rehearse rollback instead of improvising it | researched | 2026-12-05 |
| [references/engineering/repository/concurrency-memory.md](references/engineering/repository/concurrency-memory.md) | A cross-language procedure for designing shared-state code and diagnosing races, deadlocks, leaks and retention growth with evidence | researched | 2026-12-05 |
| [references/engineering/repository/dependency-engineering.md](references/engineering/repository/dependency-engineering.md) | How to inventory, resolve, upgrade, audit and patch third-party dependencies without breaking builds or hiding supply-chain risk | researched | 2026-12-05 |
| [references/engineering/repository/index.md](references/engineering/repository/index.md) | How to use the Phase 5 repository-engineering layer, which page owns which concern, and how documented guidance differs from executed and audited evidence | verified | 2026-12-05 |
| [references/engineering/repository/legacy-modernization.md](references/engineering/repository/legacy-modernization.md) | How to refactor, remediate and migrate a legacy repository in reversible slices, including dependency breaking, large-refactor sequencing, dual running, cutover and ownership | researched | 2026-12-05 |
| [references/engineering/repository/observability-reliability.md](references/engineering/repository/observability-reliability.md) | Instrument a repository so logs, metrics and traces answer operational questions, then use SLIs, error budgets, alerts and postmortems to run it | researched | 2026-12-05 |
| [references/engineering/repository/performance-engineering.md](references/engineering/repository/performance-engineering.md) | Run a repository-level performance programme: define the workload, baseline and profile, prove parity, optimize in cost order, and install regression and capacity gates | researched | 2026-12-05 |
| [references/engineering/repository/real-world-repository-and-application-engineering.md](references/engineering/repository/real-world-repository-and-application-engineering.md) | How to enter a pinned existing repository, define and verify a substantial change, and build complete desktop, web, backend and mobile applications with honest evidence | verified | 2026-12-07 |
| [references/engineering/repository/repository-analysis.md](references/engineering/repository/repository-analysis.md) | A time-boxed reconnaissance procedure that produces a baseline, risk map, test map and implementation point before an unfamiliar repository is edited | researched | 2026-12-05 |
| [references/engineering/repository/schema-migrations.md](references/engineering/repository/schema-migrations.md) | How to change a live database schema and the code that uses it without downtime, data loss or an untested rollback | researched | 2026-12-05 |
| [references/engineering/repository/service-architecture.md](references/engineering/repository/service-architecture.md) | How to choose between a monolith, a modular monolith and services, then extract or evolve one without creating a distributed monolith | researched | 2026-12-05 |
| [references/engineering/repository/technical-debt.md](references/engineering/repository/technical-debt.md) | How to inventory, score, prioritise and fund technical debt as a portfolio, with evidence-based interest, capacity budgets, a three-horizon roadmap and honest exit criteria | researched | 2026-12-05 |
| [references/engineering/repository/testing-architecture.md](references/engineering/repository/testing-architecture.md) | Design a test portfolio around repository risk, make regression evidence reproducible, govern flaky tests, and report separate evidence classes instead of a single green badge | researched | 2026-12-05 |

### reverse-engineering

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/reverse-engineering/reverse-engineering.md](references/engineering/reverse-engineering/reverse-engineering.md) | How to inspect binaries lawfully and reproducibly for interoperability, maintenance and defensive analysis, while separating observation from inference | researched | 2026-12-13 |

### security

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/security/advanced-security.md](references/engineering/security/advanced-security.md) | How to turn a threat model into architecture, authentication, authorization, supply-chain and update controls, and how to review a change before it ships | researched | 2026-12-05 |
| [references/engineering/security/ai-agent-security.md](references/engineering/security/ai-agent-security.md) | Treating model output as untrusted, direct and indirect prompt injection, tool permission and argument enforcement, MCP authorization, approvals, budgets, checkpoints and cross-agent isolation | researched | 2026-12-07 |
| [references/engineering/security/application-security.md](references/engineering/security/application-security.md) | Threat modelling, identity and session lifecycle, authorization, injection and request handling, uploads, errors, rate limits and secure defaults | researched | 2026-12-07 |
| [references/engineering/security/incident-response-and-recovery.md](references/engineering/security/incident-response-and-recovery.md) | Detecting a controlled compromise, preserving evidence, containing a process, restoring a verified backup, rotating credentials, proving integrity and preventing recurrence | researched | 2026-12-07 |
| [references/engineering/security/index.md](references/engineering/security/index.md) | Map Phase 15 security material to application, infrastructure, privacy, AI, quality and incident-response tasks | researched | 2026-12-07 |
| [references/engineering/security/infrastructure-and-supply-chain-security.md](references/engineering/security/infrastructure-and-supply-chain-security.md) | Linux filesystem and process isolation, secret handling, TLS and service identity, containers, build pipelines, dependencies, SBOMs, signing, reproducibility and verified recovery | researched | 2026-12-07 |
| [references/engineering/security/pki-tls-lifecycle.md](references/engineering/security/pki-tls-lifecycle.md) | How to build a disposable root/intermediate PKI, issue SAN-correct leaves, prove seven trust failures, enforce a CRL, rotate with overlap and sign a release, and which production PKI properties remain untested | verified | 2026-12-05 |
| [references/engineering/security/privacy-engineering.md](references/engineering/security/privacy-engineering.md) | Data minimization and classification, PII detection, logging without secrets, retention, export/deletion, encrypted backups, diagnostics and secure temporary storage | researched | 2026-12-07 |
| [references/engineering/security/quality-security.md](references/engineering/security/quality-security.md) | How to threat-model, write defensively, protect secrets and dependencies, and review changes for security risk | researched | 2026-12-04 |
| [references/engineering/security/software-quality-and-adversarial-testing.md](references/engineering/security/software-quality-and-adversarial-testing.md) | Choosing and running static analysis, dynamic analysis, fuzzing, property-based tests, mutation testing, differential testing, boundary tests, regression corpora, contract/reliability checks and reproducible builds | researched | 2026-12-07 |

### testing

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/testing/booted-vm-testing.md](references/engineering/testing/booted-vm-testing.md) | How to boot disposable Debian, Ubuntu, Fedora and Arch VMs with pinned cloud images, run package and systemd lifecycles over SSH, prove ABI compatibility and reboot persistence, and diagnose failures without confusing a VM with a container | verified | 2026-12-05 |
| [references/engineering/testing/testing.md](references/engineering/testing/testing.md) | How to choose test levels, write deterministic tests, and prove a fix without fooling yourself | researched | 2026-12-04 |

### tooling

| Page | Answers | Status | Checked |
| --- | --- | --- | --- |
| [references/engineering/tooling/build-systems.md](references/engineering/tooling/build-systems.md) | How build systems model dependencies, and how to configure, speed up and reproduce builds across platforms | researched | 2026-12-05 |
| [references/engineering/tooling/compilers-and-linking.md](references/engineering/tooling/compilers-and-linking.md) | Compilation stages, object formats, static and dynamic linking, LTO/PGO, debug info and link errors | researched | 2026-12-04 |
| [references/engineering/tooling/editors-and-toolchains.md](references/engineering/tooling/editors-and-toolchains.md) | Configuring VS Code, Visual Studio, JetBrains, Neovim and Qt Creator with working LSP, DAP and build integration | researched | 2026-12-04 |
| [references/engineering/tooling/runtimes-and-compilers.md](references/engineering/tooling/runtimes-and-compilers.md) | How to identify, install and integrate the compiler or runtime behind a language, including JavaScript runtimes, JVM/CLR, Python implementations, native compilers and language tooling | researched | 2026-12-05 |
