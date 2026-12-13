---
title: "F#: functional-first .NET application engineering"
topic: "languages/fsharp/fsharp"
scope: "F# records, discriminated unions, async and task code, type providers, ASP.NET Core services and .NET tooling"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://learn.microsoft.com/en-us/dotnet/fsharp/
  - https://learn.microsoft.com/en-us/dotnet/fsharp/language-reference/records
  - https://learn.microsoft.com/en-us/dotnet/fsharp/language-reference/discriminated-unions
  - https://learn.microsoft.com/en-us/dotnet/fsharp/tutorials/async
  - https://learn.microsoft.com/en-us/dotnet/fsharp/tutorials/type-providers/
  - https://learn.microsoft.com/en-us/dotnet/core/testing/unit-testing-fsharp-with-xunit
related:
  - references/languages/families/functional.md
  - references/libraries/dotnet/dotnet.md
  - references/application-types/web/backend.md
  - references/engineering/testing/testing.md
---

# F#: functional-first .NET application engineering

F# is a functional-first language on .NET. It gives concise records and
discriminated unions, exhaustive pattern matching, type inference, asynchronous
workflows, units of measure and access to the whole .NET library and runtime.
That combination is valuable for data processing, services, tooling and domain
models where illegal states should be hard to represent.

This page covers the language decisions that change an application: data
modelling, effects, project structure, interop and release. It does not replace
the F# language reference or the .NET runtime documentation.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- Starting an F# service, CLI, data tool or library and choosing project and
  dependency structure.
- A record or union model has become ambiguous, or pattern matches are not
  exhaustive.
- You need to decide between F# `Async<_>` and .NET `Task<_>` at an API boundary.
- You are consuming a C# library, exposing F# to C#, or using a type provider
  against an external schema.
- You are reviewing an F# application for blocking async calls, null leaks,
  unbounded parallelism or unsafe interop.

## The model

### Records, unions and exhaustive matching

Records group named values. Discriminated unions represent alternatives with
different payloads. Together they let the type describe valid states instead of
using strings, nullable fields and comments.

```fsharp
type Payment =
    | Card of lastFour: string * expiry: string
    | Bank of iban: string
    | Cash

type Customer =
    { Id: int
      Name: string
      Email: string option }

let describe payment =
    match payment with
    | Card (lastFour, expiry) -> $"card {lastFour}, expires {expiry}"
    | Bank iban -> $"bank ending {iban.Substring(iban.Length - 4)}"
    | Cash -> "cash"
```

Adding a union case makes every incomplete match visible. Do not add a wildcard
case to silence the compiler unless the value is genuinely open and owned by
another system. A wildcard on a closed domain hides the next required change.

`option` is the normal absence type. Do not use `null` for an F# value that may
be absent; use `Option.toObj` or an explicit interop boundary when a .NET API
requires null.

### Immutability and copy-and-update

Records are immutable by default. Copy-and-update creates a new value with
selected fields changed; the old value remains valid.

```fsharp
let rename name customer =
    { customer with Name = name }
```

This is cheap for small records but not a universal performance strategy.
Repeatedly copying a large tree or array can allocate more than a carefully
scoped mutable structure. Use `[<Struct>]` for small value types and mutable
collections only inside a measured hot path.

### Async, task and cancellation

F# has two common asynchronous models:

| Model | Type | Best use |
| --- | --- | --- |
| F# async workflow | `Async<'T>` | Composable F# code, explicit cancellation propagation, tail calls |
| .NET task | `Task<'T>` | C# and .NET library interop, ASP.NET Core request paths |

`task { ... }` creates a .NET task; `async { ... }` creates an F# async
computation. Do not mix them casually inside one layer. Convert at a deliberate
boundary with the supported helpers rather than calling `.Result` or
`.Wait()` on a task.

```fsharp
open System.Net.Http

let fetch (client: HttpClient) url =
    task {
        use! response = client.GetAsync(url)
        response.EnsureSuccessStatusCode() |> ignore
        return! response.Content.ReadAsStringAsync()
    }
```

`use!` disposes the response after the asynchronous operation. A cancellation
token should be passed through the whole operation; a token checked only at the
start does not cancel a blocked read.

### Type inference and units of measure

F# infers types from usage, but public functions should have explicit signatures
when the inference would depend on an implementation detail. Units of measure
prevent mixing metres, seconds and bytes at compile time.

```fsharp
[<Measure>] type m
[<Measure>] type s

let speed (distance: float<m>) (time: float<s>) : float<m/s> =
    distance / time
```

Units are erased at runtime. They protect arithmetic in the typed core, not
data read from JSON, a database or a user form. Validate and attach units at the
boundary.

### Computation expressions

Computation expressions provide syntax for a builder: `async`, `task`, `seq`,
`option` and query expressions are built in or supplied by libraries. A custom
builder should have a small, documented set of operations and laws. Do not build
one to make ordinary code look functional; the control flow must remain
debuggable.

### Compilation order

F# compiles files in the order listed in the `.fsproj`. A type must be defined
before a file that uses it. That is a design constraint, not an inconvenience:
it exposes dependency direction early. Keep domain files first, then
application services, then adapters and the executable entry point.

## Working knowledge

### Project layout

```text
Acme.Service/
├── Acme.Service.fsproj
├── Domain.fs
├── Application.fs
├── Http.fs
├── Program.fs
├── appsettings.json
└── tests/Acme.Service.Tests.fsproj
```

A minimal console project:

```xml
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>net10.0</TargetFramework>
  </PropertyGroup>
  <ItemGroup>
    <Compile Include="Domain.fs" />
    <Compile Include="Application.fs" />
    <Compile Include="Program.fs" />
  </ItemGroup>
</Project>
```

Create a project with the SDK template, then keep the compile order explicit:

```bash
dotnet new console -lang "F#" -o Acme.Service
dotnet new xunit -lang "F#" -o Acme.Service.Tests
dotnet add Acme.Service.Tests reference Acme.Service
dotnet build
dotnet test
dotnet run --project Acme.Service -- --help
```

The target framework must match the installed SDK and the deployment runtime.
Do not copy a target framework from an example without checking the project's
supported .NET line.

### A small validated domain

```fsharp
type Port = private Port of int

module Port =
    let create value =
        if value >= 1 && value <= 65535 then Ok (Port value)
        else Error $"invalid port: {value}"

    let value (Port port) = port

type Config =
    { Host: string
      Port: Port }
```

The private constructor forces callers through `create`. A public union case
would let any integer become a port and make validation optional. Pattern
matching remains available inside the module and to code that has a `Port`.

### ASP.NET Core boundary

F# can use ASP.NET Core directly. Keep HTTP concerns in one adapter and return
domain results from application functions. A minimal host has a builder,
middleware, endpoints and a shutdown path; the exact API surface depends on the
ASP.NET Core version.

```fsharp
open Microsoft.AspNetCore.Builder
open Microsoft.Extensions.Hosting

let builder = WebApplication.CreateBuilder(args)
let app = builder.Build()

app.MapGet("/health", fun () -> "ok") |> ignore
app.Run()
```

This is illustrative and was not executed. In a real service, add request
limits, timeouts, authentication, authorization, structured logging and a
health check that reports dependency state. Validate the request before it
reaches the domain; do not rely on the client's TypeScript or C# types.

### Interop with C# and .NET

F# consumes C# libraries directly, but the following boundaries need attention:

- C# null is not F# `option`. Convert at the boundary and test the null case.
- C# delegates and expression trees can require explicit types that F# would
  otherwise infer differently.
- F# unions and records compile to CLR types; public APIs exposed to C# should
  be documented or wrapped in a C#-friendly facade.
- `Async<'T>` and `Task<'T>` are different types. Convert deliberately and do
  not block a thread-pool thread with `.Result`.

For a library, test the consumer from a small C# project. A passing F# test does
not prove that a C# caller can use the public surface without friction.

### Type providers

Type providers generate types from an external schema at compile time: CSV,
JSON, SQL, XML, OpenAPI or a research data source. They remove hand-written
mapping code, but they also make the build depend on the schema and the
provider's tooling.

Use a provider when the schema is stable and available in the build
environment. Do not use one to hide a remote service outage or to embed
credentials in a project file. For a production data contract, generate code in
a controlled step, commit the generated artifact or pin the schema, and test the
generated types against a fixture.

## Testing and debugging

Use xUnit, NUnit or FsUnit for example tests; FsCheck for property tests. Test
pure domain functions without a host, and test the HTTP/database boundary with
the real serializer and a disposable database.

```fsharp
open Xunit

[<Fact>]
let ``Port.create rejects zero`` () =
    match Port.create 0 with
    | Error message -> Assert.Equal("invalid port: 0", message)
    | Ok _ -> failwith "expected an error"
```

```bash
dotnet test
dotnet test --filter FullyQualifiedName~Port
dotnet test --collect:"XPlat Code Coverage"
dotnet format --verify-no-changes
```

`dotnet test` builds the test project and runs the configured runner. A test
that passes against an in-memory fake does not prove the database query or the
HTTP contract. Add one integration test per boundary that has caused a real
defect.

Debugging:

- `dotnet run` for a local process; attach the debugger to the built assembly.
- `dotnet trace` and `dotnet-counters` for runtime tracing and metrics.
- `dotnet-dump` for a crash or hang; collect before restarting the process.
- `Microsoft.Extensions.Logging` with structured properties, not string
  concatenation.
- For async hangs, inspect task state and synchronization context; do not add
  `.Result` to "fix" a deadlock.

## Security

- Treat type-provider inputs and generated schemas as build inputs. A remote
  schema can change the compiled API or make a build non-reproducible.
- Do not put connection strings, tokens or keys in source, `.fsproj` or logs.
  Use user secrets for development and a managed secret store for deployment.
- Validate every external value at the boundary. A private union constructor is
  useful only when all construction paths use it.
- Avoid `Assembly.Load` and dynamic compilation on untrusted input. Do not
  deserialize arbitrary .NET types with a serializer that permits type names.
- Use the platform's cryptographic APIs and authenticated encryption. Do not
  write a custom protocol from primitives.
- Set request body limits, timeouts and concurrency limits in ASP.NET Core.
  Unbounded parallel `Async.Parallel` calls can exhaust a downstream service.
- Keep dependencies patched and review transitive packages. A NuGet package can
  run build tasks and post-install scripts.

## Performance

F# performance is .NET performance plus allocation and async choices:

| Symptom | Likely cause | Check |
| --- | --- | --- |
| High allocation in a hot loop | Records, closures or `option` boxing | `dotnet-counters`; use structs/arrays only with measurement |
| Thread-pool starvation | Blocking calls on async paths | `dotnet-trace`; remove `.Result`/`.Wait()` |
| Slow startup | Large type-provider generation or eager module work | Measure process start; move optional work after startup |
| High GC pause | Large object graph or excessive copying | GC counters; reduce retention |
| Poor throughput | One request per thread or unbounded parallel work | Bound concurrency; use async I/O |
| Large publish output | Unused dependencies, debug symbols or runtime pack | Inspect the publish folder; configure trimming only with tests |

`[<Struct>]` records and unions can avoid heap allocation for small values, but
they copy on assignment and can be slower for large payloads. `Span<'T>` and
`Memory<'T>` help in measured parsing code; do not expose them across async
boundaries where the underlying buffer may be reused.

For web services, measure p95/p99 latency, throughput and GC pauses under a
realistic workload. A microbenchmark of a pure function does not predict a
service that waits on a database.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `FS0039` after adding a type | File order in `.fsproj` puts the consumer before the definition | Move the file later in the compile list |
| Match warning after adding a union case | Wildcard case hides the new alternative | Remove the wildcard; handle every case |
| Request deadlocks | `.Result` or `.Wait()` on async code in a synchronization context | Await asynchronously through the whole call chain |
| NullReferenceException from C# | C# null crossed into F# without conversion | Convert to `option` at the boundary and test it |
| Build needs a remote schema | Type provider resolves at compile time | Pin or vendor the schema; isolate generation |
| `dotnet test` passes, deployed app fails | Missing runtime, configuration or native dependency | Test the published artifact in a clean environment |
| High memory after load | Unbounded `Async.Parallel` or retained cache | Bound concurrency; add eviction and measure |
| NuGet restore differs | Floating versions or an unstable feed | Pin versions; commit the lock file where supported |

## Verification

```bash
dotnet --info
dotnet restore
dotnet build -c Release
dotnet test -c Release
dotnet publish -c Release -o artifacts/publish
dotnet artifacts/publish/Acme.Service.dll --help
```

Then start the published service with production-like configuration and call a
health endpoint and one real endpoint. Stop it and confirm a clean shutdown. For
a library, create a separate consumer project against the NuGet package or
project reference and compile it. For a type provider, build once with the real
schema and once from a clean checkout to expose hidden local state.

No F# example on this page was compiled or executed. The code is illustrative
for the .NET SDK and ASP.NET Core line the project resolves.

## Sources

- F# documentation: <https://learn.microsoft.com/en-us/dotnet/fsharp/>
- Records: <https://learn.microsoft.com/en-us/dotnet/fsharp/language-reference/records>
- Discriminated unions: <https://learn.microsoft.com/en-us/dotnet/fsharp/language-reference/discriminated-unions>
- Async and task programming: <https://learn.microsoft.com/en-us/dotnet/fsharp/tutorials/async>
- Type providers: <https://learn.microsoft.com/en-us/dotnet/fsharp/tutorials/type-providers/>
- F# unit testing with xUnit: <https://learn.microsoft.com/en-us/dotnet/core/testing/unit-testing-fsharp-with-xunit>

## Related

- `references/languages/families/functional.md` — F# among the functional
  languages and the shared comparison.
- `references/libraries/dotnet/dotnet.md` — .NET runtime, libraries, packaging
  and deployment.
- `references/application-types/web/backend.md` — backend service structure,
  auth, validation and operations.
- `references/engineering/testing/testing.md` — test levels and evidence.
