---
title: "C# and .NET: runtime, build, async, services and desktop"
topic: "languages/csharp/csharp-dotnet"
scope: "How .NET executes code, how to structure and build C# projects, and how to ship services and desktop apps on Linux and Windows"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://learn.microsoft.com/dotnet/
  - https://learn.microsoft.com/dotnet/csharp/
  - https://learn.microsoft.com/dotnet/core/
  - https://learn.microsoft.com/aspnet/core/
  - https://learn.microsoft.com/ef/core/
  - https://dotnet.microsoft.com/platform/support/policy/dotnet-core
related:
  - references/languages/families/java-kotlin.md
  - references/languages/families/javascript-typescript.md
  - references/platforms/windows/application-frameworks.md
  - references/platforms/cross-platform/strategy-and-abstraction.md
---

# C# and .NET

.NET is a managed runtime with a mature toolchain, a large standard library and
first-class support for web services, background workers, command-line tools and
Windows desktop applications. It is also genuinely cross-platform: the same
assembly runs on Linux, Windows and macOS, provided the code does not reach for
platform-specific APIs. The practical questions are which target framework to
choose, how to keep async code honest, and how to publish an artifact that runs
on a machine without the SDK.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The execution model](#the-execution-model)
- [Toolchain and SDK selection](#toolchain-and-sdk-selection)
- [Project and solution layout](#project-and-solution-layout)
- [Language features that change design](#language-features-that-change-design)
- [Async, cancellation and concurrency](#async-cancellation-and-concurrency)
- [Dependency injection and hosting](#dependency-injection-and-hosting)
- [Data access with EF Core](#data-access-with-ef-core)
- [Visual Basic .NET](#visual-basic-net)
- [Desktop applications](#desktop-applications)
- [Build, publish and package](#build-publish-and-package)
- [Linux and Windows differences](#linux-and-windows-differences)
- [Testing, diagnostics and performance](#testing-diagnostics-and-performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Building or maintaining an ASP.NET Core API, worker service or CLI in C#.
- Choosing between WPF, WinForms, WinUI 3, Avalonia and a web UI for a Windows
  desktop product.
- Diagnosing async deadlocks, thread-pool starvation, GC pauses or a publish
  that works on the development machine but not on the target.
- Porting a .NET service to Linux, or deciding whether a library is portable.
- For the Windows API surface itself read `references/platforms/windows/windows.md`;
  for UI framework comparison read `references/platforms/windows/application-frameworks.md`.

## The execution model

C# compiles to Common Intermediate Language (IL) inside an assembly. At run
time the CLR loads the assembly, verifies metadata, JIT-compiles methods on
first use, and manages objects with a tracing garbage collector. Publishing
options change which parts of that pipeline remain:

| Publish mode | What ships | Startup | Notes |
| --- | --- | --- | --- |
| Framework-dependent | IL + deps, needs installed runtime | JIT warm-up | Smallest artifact; runtime must match major version |
| Self-contained | IL + runtime for one RID | JIT warm-up | No runtime install; larger; still needs native deps |
| ReadyToRun | IL + precompiled native code | Faster cold start | Still JITs some paths; size grows |
| Native AOT | Native executable, no JIT | Fastest cold start, low memory | No dynamic loading/reflection-heavy libraries; platform toolchain needed |
| Single-file | Bundled executable | Extraction or direct load | Convenience, not a size or startup strategy by itself |

The GC is generational: gen0 collections are cheap and frequent, gen2 and the
Large Object Heap (LOH, objects of 85,000 bytes or more) are expensive. Server
GC uses one heap and one GC thread per core and is the right default for
throughput-oriented services; workstation GC suits desktop apps. `DOTNET_gcServer`,
`DOTNET_GCHeapHardLimit` and `DOTNET_TieredPGO` are runtime configuration, not
code changes, and belong in the service unit or container environment.

Value types live inline (structs, primitives, `Span<T>`), reference types live
on the heap. `struct` copies on assignment; a large mutable struct passed by
value is a performance bug, and a struct with reference-type fields is not
automatically allocation-free. `readonly struct` and `in` parameters make the
intent explicit.

## Toolchain and SDK selection

Install the SDK, not just the runtime; the SDK contains the compiler, MSBuild,
NuGet and the templates.

```bash
# Arch / CachyOS / Manjaro
sudo pacman -S dotnet-sdk

# Fedora
sudo dnf install dotnet-sdk-10.0

# Debian / Ubuntu (Microsoft package feed recommended; distribution packages lag)
sudo apt install dotnet-sdk-10.0

# Windows (PowerShell)
winget install Microsoft.DotNet.SDK.10

# Any platform, user-local, no root
curl -sSL https://dot.net/v1/dotnet-install.sh | bash -s -- --channel 10.0
```

The `dotnet-install` script and the package names above are versioned; confirm
the current LTS line on the .NET support policy before pinning a build image.
As of 2026-12-04 the supported lines are .NET 10 (LTS) and .NET 11 (STS).

Check what is actually installed and which SDK a repository requires:

```bash
dotnet --info
dotnet --list-sdks
dotnet --list-runtimes
cat global.json
```

`global.json` pins the SDK feature band for a repository:

```json
{
  "sdk": {
    "version": "10.0.100",
    "rollForward": "latestFeature"
  }
}
```

`rollForward` values matter in CI: `latestPatch` refuses a newer feature band,
`latestFeature` accepts it, `latestMajor` accepts the next major line and can
silently change compiler behaviour. Pin deliberately and record the choice.

## Project and solution layout

A conventional multi-project solution separates executable entry points from
libraries that hold logic, so tests can reference the logic without starting a
host:

```text
src/
  Acme.Api/                 Program.cs, endpoints, appsettings*.json
  Acme.Domain/              entities, value objects, domain services
  Acme.Infrastructure/      EF Core, external clients, file storage
  Acme.Worker/              background service
tests/
  Acme.Domain.Tests/
  Acme.Api.IntegrationTests/
Directory.Build.props       shared properties (nullable, LangVersion, analyzers)
Directory.Packages.props    central package versions
NuGet.config                feeds and credentials (never commit secrets)
global.json                 SDK pin
Acme.sln
```

Keep shared build settings in `Directory.Build.props` rather than copying them
into every `.csproj`:

```xml
<Project>
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
    <TreatWarningsAsErrors>true</TreatWarningsAsErrors>
    <InvariantGlobalization>false</InvariantGlobalization>
  </PropertyGroup>
</Project>
```

`InvariantGlobalization=true` removes ICU data and makes the app smaller, but it
also changes string comparison, casing and culture formatting. Set it only when
the application genuinely does not need culture-aware behaviour; otherwise a
Linux container without ICU installed will fail at startup or sort incorrectly.

NuGet versions belong in `Directory.Packages.props` with
`ManagePackageVersionsCentrally` so that projects declare `<PackageReference
Include="..." />` without versions. A version conflict then surfaces as one
edit, not fifteen.

## Language features that change design

**Nullable reference types** are compiler annotations, not runtime checks.
`string?` documents that null is possible; the compiler warns on unchecked
dereference. Warnings disappear at runtime, and reflection or deserialisation
can still produce null. Enable `<Nullable>enable</Nullable>` and fix warnings
rather than suppressing them.

**Records** give value equality and concise immutable data:

```csharp
public sealed record Money(decimal Amount, string Currency)
{
    public Money Add(Money other) =>
        other.Currency == Currency
            ? this with { Amount = Amount + other.Amount }
            : throw new InvalidOperationException("currency mismatch");
}
```

**Pattern matching** keeps branching close to the shape of the data:

```csharp
static decimal Fee(Order order) => order switch
{
    { Total: < 10m } => 0m,
    { Total: < 100m, Expedited: true } => 4.99m,
    { Total: < 100m } => 2.50m,
    _ => 0m
};
```

**`Span<T>` and `Memory<T>`** avoid allocations when parsing or slicing buffers.
They are `ref struct`s: they cannot cross an `await`, be stored in a field of a
class, or be used in a lambda that outlives the stack frame. That restriction is
the safety guarantee, not an inconvenience to work around.

**Source generators** run at compile time and emit code. They are how
`System.Text.Json` source generation, regex generation and many mapper libraries
avoid reflection. Source-generated JSON is also what makes trimming and Native
AOT viable for serialisation-heavy services.

## Async, cancellation and concurrency

`async`/`await` is a state machine over `Task`/`ValueTask`. Async does not create
a thread; it releases the current thread while I/O is outstanding. The common
failures are therefore about blocking that thread anyway.

```csharp
// Correct: async all the way, with cancellation and a bounded wait.
public async Task<Weather> GetAsync(string city, CancellationToken ct)
{
    using var timeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
    timeout.CancelAfter(TimeSpan.FromSeconds(5));
    return await _client.GetFromJsonAsync<Weather>(
        $"/weather/{Uri.EscapeDataString(city)}", timeout.Token)
        ?? throw new InvalidOperationException("empty response");
}
```

Rules that prevent most incidents:

- Do not call `.Result` or `.Wait()` on an async operation in a request path.
  Under a synchronization context it deadlocks; under the thread pool it burns a
  thread per wait and can starve the pool.
- Use `async void` only for event handlers. It cannot be awaited and exceptions
  escape to the synchronization context.
- Pass `CancellationToken` through every layer. A token that stops at the
  controller does not cancel the database query.
- Prefer `Task.WhenAll` for independent I/O, and `Parallel.ForEachAsync` with
  `MaxDegreeOfParallelism` for bounded CPU or I/O fan-out. Unbounded
  `Task.Run` loops are a denial-of-service against your own process.
- Never `lock` across an `await`. Use `SemaphoreSlim.WaitAsync`, or an async
  queue/channel.
- `ValueTask` is for hot paths that usually complete synchronously; await it
  once, and do not store it or await it twice.

For CPU-bound work in a service, `Task.Run` moves work to the pool but does not
add capacity. Measure queue length and throughput; scale out or use a dedicated
worker rather than spawning tasks per request.

## Dependency injection and hosting

The generic host owns configuration, logging, lifetime and the DI container.
Register services with an explicit lifetime:

| Lifetime | Meaning | Typical use |
| --- | --- | --- |
| Singleton | One instance per process | Configuration, caches, connection pools |
| Scoped | One instance per request/scope | `DbContext`, request state |
| Transient | New instance per resolution | Cheap stateless services |

Capturing a scoped service in a singleton is the classic .NET DI bug: the
singleton keeps the first scope's `DbContext` alive forever, and concurrent
requests share it. The container validates scopes when
`ValidateScopes = true` and `ValidateOnBuild = true` are set in development.

A minimal API with validation, typed results and Problem Details:

```csharp
var builder = WebApplication.CreateBuilder(args);
builder.Services.AddProblemDetails();
builder.Services.AddSingleton<IOrderStore, InMemoryOrderStore>();

var app = builder.Build();
app.UseExceptionHandler();

app.MapPost("/orders", (CreateOrder request, IOrderStore store) =>
{
    if (request.Quantity <= 0)
        return Results.ValidationProblem(new Dictionary<string, string[]>
        {
            ["quantity"] = ["must be positive"]
        });
    var order = store.Add(request);
    return Results.Created($"/orders/{order.Id}", order);
});

app.Run();
```

Configuration precedence is command line, environment variables, user secrets,
`appsettings.{Environment}.json`, then `appsettings.json`. Environment variable
names use `__` for nesting (`ConnectionStrings__Orders`). Secrets do not belong
in `appsettings.json`; use user secrets in development, the platform secret
store in production.

## Data access with EF Core

EF Core is an ORM with a query translator, change tracker and migration tool.
Use it when the domain model is relational and the team values productivity;
use Dapper or raw ADO.NET for set-based reporting queries where SQL is clearer.

```bash
dotnet tool install --global dotnet-ef
dotnet ef migrations add InitialCreate --project src/Acme.Infrastructure
dotnet ef database update --project src/Acme.Infrastructure
```

The query shape decides the SQL. `Include` produces joins; `Select` into a DTO
produces only the needed columns. `AsNoTracking()` avoids snapshotting entities
that will never be updated. N+1 queries appear when a loop touches a navigation
property that was not loaded; enable sensitive logging in development to see the
actual SQL, then disable it.

Migrations are code. Review the generated SQL for destructive changes, back up
before applying, and run them as a deliberate deployment step rather than on
application startup in a multi-replica service. Two replicas racing to migrate
the same database is an outage waiting for a deploy.

## Visual Basic .NET

VB.NET is a supported .NET language, not a legacy runtime: it compiles to the
same IL, uses the same libraries and can reference the same NuGet packages as
C#. It remains common in Windows line-of-business applications and in code
written before C# became the default. The strategic question is not whether it
runs — it does — but whether new code should be written in it.

- **Toolchain.** `dotnet new console -lang VB`, `.vbproj` projects, and the same
  `dotnet build` / `dotnet test` commands. Visual Studio has the richest VB
  designer support; the CLI and VS Code work for libraries and services.
- **Language differences that bite.** VB is case-insensitive, uses `AndAlso` /
  `OrElse` for short-circuit logic, `Nothing` for null, and `()` for both array
  and index syntax. `Option Strict On` and `Option Explicit On` should be set
  project-wide; without them, implicit narrowing conversions and undeclared
  variables turn compile-time errors into runtime surprises.
- **Error handling.** Structured `Try ... Catch ... Finally` is the modern form.
  Legacy `On Error Resume Next` swallows failures and makes root-cause analysis
  nearly impossible; do not add it to new code.
- **Interop.** A VB project can reference C# projects and vice versa. Keep the
  public surface in one language where possible; cross-language `Friend`
  visibility and naming conventions do not translate cleanly.
- **`Microsoft.VisualBasic` namespace.** Helpful for legacy helpers (`Strings`,
  `FileSystem`), but it encourages file I/O with ambient permissions and
  culture-dependent string behaviour. Prefer `System.IO` and explicit culture in
  new code.
- **Migration.** Do not rewrite a working VB application for purity. Extract
  domain logic into a library with tests, migrate module by module, and keep the
  behaviour identical; a language rewrite is a product risk, not a cleanup.

```vb
Option Strict On
Option Explicit On

Module Program
    Sub Main()
        Dim total As Integer = 0
        For Each value In {1, 2, 3}
            total += value
        Next
        Console.WriteLine($"total={total}")
    End Sub
End Module
```

`dotnet build` is the verification; a successful build with `Option Strict On`
is also a meaningful type check. Runtime behaviour still needs a test.

## Desktop applications

| Framework | Platform | Model | Choose when |
| --- | --- | --- | --- |
| WPF | Windows | XAML + MVVM, retained mode | Long-lived Windows business app, rich data binding |
| WinForms | Windows | Designer + code-behind | Internal tools, fast delivery, legacy maintenance |
| WinUI 3 / Windows App SDK | Windows 10/11 | XAML, Fluent, packaged or unpackaged | Modern Windows look, Store distribution |
| Avalonia | Linux, Windows, macOS | XAML-like, skia-rendered | One .NET UI across desktop platforms |
| .NET MAUI | Mobile + desktop | XAML | Mobile-first app with desktop as a secondary target |
| Blazor Hybrid / WebView | All | Web UI in a native shell | Team already has web UI skills |

WPF and WinForms do not run on Linux. `System.Drawing.Common` is Windows-only
on modern .NET; use SkiaSharp, ImageSharp or platform APIs for cross-platform
image work. For a Linux desktop .NET app, Avalonia or a GTK binding is the
realistic route; read `references/platforms/linux/desktop-frameworks.md`.

## Build, publish and package

```bash
dotnet restore
dotnet build -c Release --no-restore
dotnet test -c Release --no-build
dotnet publish src/Acme.Api -c Release -r linux-x64 --self-contained true \
  -p:PublishSingleFile=true -p:PublishTrimmed=true -o out/linux-x64
dotnet publish src/Acme.Api -c Release -r win-x64 --self-contained true \
  -p:PublishAot=true -o out/win-x64
```

`PublishTrimmed` removes unreferenced code and can break reflection-based
libraries at runtime; test the trimmed artifact, not just the build. Native AOT
requires a C toolchain (clang on Linux, Visual Studio C++ workload on Windows),
does not support all libraries, and makes startup fast for CLI tools and
serverless functions. Do not apply it to a plugin host that loads assemblies at
runtime.

For NuGet libraries, `dotnet pack -c Release` produces the `.nupkg`; set
`PackageId`, `Version`, `Description`, `RepositoryUrl` and a licence expression.
Symbol packages (`.snupkg`) make production stack traces readable.

## Linux and Windows differences

| Area | Linux | Windows |
| --- | --- | --- |
| Paths | Case-sensitive; `/` separator; no drive letters | Case-insensitive by default; `\`; drive letters and UNC paths |
| Line endings | `\n` | `\r\n` in many editors; git `core.autocrlf` matters |
| Signals | `SIGTERM` triggers `IHostApplicationLifetime` | Console close events; services use the SCM |
| Services | systemd unit, `Restart=on-failure` | Windows Service via `UseWindowsService` or SCM wrapper |
| File watching | inotify limits (`fs.inotify.max_user_watches`) | ReadDirectoryChangesW; different event coalescing |
| Native deps | `libicu`, `libssl`, `zlib`; match distro | VC++ runtime or self-contained |
| Case sensitivity bugs | `File.Exists("Config.json")` fails for `config.json` | Often hidden until deployment |
| Globalisation | ICU must be installed unless invariant mode | ICU bundled with Windows |

Use `Path.Combine`/`Path.Join`, `Environment.GetFolderPath` and
`AppContext.BaseDirectory` rather than string concatenation. Normalise and
compare paths with `StringComparison.Ordinal` on Linux and
`OrdinalIgnoreCase` on Windows — or use `FileInfo`/`Path.GetFullPath` and accept
the platform's rules instead of guessing.

## Testing, diagnostics and performance

Use xUnit (or NUnit/MSTest) with `WebApplicationFactory<T>` for in-process API
tests, Testcontainers for real PostgreSQL/Redis dependencies, and
`Microsoft.Extensions.TimeProvider.Testing` for clock control. Avoid mocking
`DbContext`; use the in-memory provider only for trivial tests, and a real
container for anything involving SQL semantics.

Diagnostics are out-of-process tools:

```bash
dotnet-counters monitor -p <pid> --counters System.Runtime,Microsoft.AspNetCore.Hosting
dotnet-trace collect -p <pid> --duration 00:00:20
dotnet-dump collect -p <pid>
dotnet-stack report -p <pid>
```

`dotnet-counters` shows CPU, GC heap, exception rate and thread-pool queue
length. A rising thread-pool queue with low CPU usually means blocking calls,
not insufficient CPU. `dotnet-trace` produces a speedscope/Chromium trace for
CPU and allocation analysis. Benchmark micro-optimisations with BenchmarkDotNet
in Release mode, never with `Stopwatch` around a first JITted call.

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | .NET runtime or self-contained publish (`-r linux-x64`); native dependencies and systemd for services. |
| Windows | MSIX/WinUI 3 or WPF; Windows App SDK runtime; registry and ACL APIs behind platform code. |
| Cross-compilation | `dotnet publish -r <rid>` produces target-specific output, but WinUI/WPF cannot be built off Windows. |
| Packaging | MSIX or MSI for desktop, NuGet for libraries, single-file/trimmed/AOT for CLIs. |
| Security | Nullable reference types, Data Protection API, secret stores, trimming/AOT compatibility review. |
| Debugging | Visual Studio debugger, `dotnet-dump`, `dotnet-trace`, `dotnet-counters`. |

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Request hangs, thread pool grows | `.Result`/`.Wait()` on async under a sync context or exhausted pool | Make the chain async; remove blocking waits |
| `InvalidOperationException: A second operation started on this context` | `DbContext` shared across concurrent requests | Scoped lifetime; one context per unit of work |
| Works locally, `ICU`/globalisation error on Linux container | Missing ICU package or invariant mode mismatch | Install `libicu` or set `InvariantGlobalization` deliberately |
| `FileNotFoundException` for a config file on Linux only | Case mismatch | Fix the name; use consistent casing in the repository |
| Trimmed/AOT build fails at runtime with missing metadata | Reflection over trimmed types | Add source-generated serialisers, `DynamicDependency`, or stop trimming that library |
| `NU1107` version conflict | Direct and transitive versions disagree | Central package management; align versions; inspect `dotnet list package --include-transitive` |
| Slow startup in containers | JIT, ReadyToRun absent, many assemblies | ReadyToRun or AOT, reduce DI graph, enable tiered compilation defaults |
| Service exits on `SIGTERM` without draining | No graceful shutdown handling | `HostOptions.ShutdownTimeout`, stop accepting, drain in-flight work |

## Verification

```bash
dotnet build -c Release
dotnet test -c Release --no-build --logger "console;verbosity=normal"
dotnet publish -c Release -r linux-x64 --self-contained -o /tmp/app
/tmp/app/Acme.Api --urls http://127.0.0.1:5080 &
curl -fsS http://127.0.0.1:5080/health
```

For a published artifact, run it on a machine or container without the SDK and
without the matching runtime if it is self-contained. Check the health endpoint,
one real request, and shutdown behaviour (`SIGTERM`, then confirm the process
exits and the port is released). A successful `dotnet build` is not evidence
that the published, trimmed artifact starts.

## Sources

- .NET documentation: <https://learn.microsoft.com/dotnet/>
- C# language reference: <https://learn.microsoft.com/dotnet/csharp/>
- .NET support policy (LTS/STS dates): <https://dotnet.microsoft.com/platform/support/policy/dotnet-core>
- ASP.NET Core: <https://learn.microsoft.com/aspnet/core/>
- EF Core: <https://learn.microsoft.com/ef/core/>
- NuGet: <https://learn.microsoft.com/nuget/>

Version note: .NET 10 is the LTS line and .NET 11 the STS line as of
2026-12-04; confirm the current patch and end-of-support dates on the policy
page before pinning an image or a `global.json`.

## Related

- `references/platforms/windows/application-frameworks.md` — WPF, WinUI 3, WinForms and
  Windows App SDK in context, including packaging and shell integration.
- `references/platforms/linux/linux.md` — systemd units, permissions and
  native library packaging for Linux services.
- `references/languages/families/java-kotlin.md` — the other large managed runtime, for
  teams choosing between JVM and .NET.
- `references/engineering/testing/testing.md` — test strategy beyond the framework-specific
  commands on this page.
