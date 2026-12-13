---
title: ".NET ecosystem: runtime, languages, frameworks and deployment"
topic: "libraries/dotnet/dotnet"
scope: "How the .NET platform fits together across C#, F#, VB.NET, C++/CLI and PowerShell, and how to choose, build, test and ship an application"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://learn.microsoft.com/dotnet/core/
  - https://learn.microsoft.com/dotnet/standard/managed-execution-process
  - https://learn.microsoft.com/dotnet/core/deploying/native-aot/
  - https://learn.microsoft.com/aspnet/core/fundamentals/minimal-apis
  - https://learn.microsoft.com/dotnet/standard/native-interop/pinvoke
  - https://dotnet.microsoft.com/platform/support/policy/dotnet-core
related:
  - references/languages/csharp/csharp-dotnet.md
  - references/platforms/windows/application-frameworks.md
  - references/platforms/cross-platform/build-and-test-matrix.md
---

# .NET ecosystem

.NET is one runtime platform with several languages, several application frameworks and a build system that treats all of them as MSBuild projects. The runtime, SDK and frameworks version independently enough that "which .NET?" is rarely a complete question: a WPF app, an ASP.NET Core service, a MAUI mobile app and a Native AOT CLI share a compiler and package ecosystem but not their deployment model. Use this page to choose the runtime line, language and framework, then publish and operate the result. Language mechanics, async and EF Core live in `references/languages/csharp/csharp-dotnet.md`; Windows UI trade-offs live in `references/platforms/windows/application-frameworks.md`.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The platform model](#the-platform-model)
- [Runtime lines and support](#runtime-lines-and-support)
- [Languages](#languages)
- [SDK, MSBuild, NuGet and Roslyn](#sdk-msbuild-nuget-and-roslyn)
- [A complete console project](#a-complete-console-project)
- [A minimal ASP.NET Core service](#a-minimal-aspnet-core-service)
- [Framework selection](#framework-selection)
- [Desktop and cross-platform UI](#desktop-and-cross-platform-ui)
- [Testing and diagnostics](#testing-and-diagnostics)
- [Publishing and deployment](#publishing-and-deployment)
- [Linux and Windows differences](#linux-and-windows-differences)
- [Native and managed interoperability](#native-and-managed-interoperability)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Starting a new .NET application and choosing between ASP.NET Core, Blazor, WPF, WinForms, WinUI 3, MAUI, Avalonia, a worker or a console executable.
- Choosing between C#, F#, VB.NET, C++/CLI and PowerShell for a component.
- Deciding whether to publish framework-dependent, self-contained, trimmed, ReadyToRun, single-file or Native AOT.
- Keeping a mixed Linux/Windows .NET estate buildable and supportable.
- Diagnosing a publish that fails only on the target machine, or a native dependency that cannot be found at runtime.

## The platform model

A .NET application is an **assembly** containing IL, metadata and a manifest. The `dotnet` host reads `.runtimeconfig.json` and `.deps.json`, selects a runtime, and starts the CLR. The CLR loads assemblies, verifies metadata, JIT-compiles methods on first use and manages memory with a generational tracing collector. Tiered compilation initially emits quick code, then replaces hot methods with optimized versions; dynamic PGO can use profile data from earlier tiers.

| Layer | Responsibility | Consequence |
| --- | --- | --- |
| CLR / CoreCLR | Loading, JIT, GC, exceptions, threading | Runtime version is part of the deployment contract |
| BCL | `System.*` libraries | Most application code depends on the shared framework |
| SDK | Compiler, MSBuild, NuGet, templates, analyzers | Build machines need the SDK; servers usually need only the runtime |
| ASP.NET Core shared framework | HTTP server, routing, DI, logging, auth | Web apps can publish against the shared framework |
| Windows Desktop shared framework | WPF and WinForms | Windows-only deployment |
| Workloads | MAUI, Android, iOS, WASM and target packs | Installed separately from the base SDK |

Modern .NET has no AppDomains; plugins and isolated component trees use `AssemblyLoadContext`. Native AOT removes the JIT and runtime code generation, so `Assembly.LoadFile`, `Reflection.Emit` and libraries that depend on them stop working. That is a deployment-model decision, not a compiler optimization flag. The GC is generational: gen0 is cheap and frequent; gen2 and the Large Object Heap cost more. Server GC creates per-core heaps and suits throughput-oriented services; workstation GC suits desktop and small tools. `DOTNET_gcServer`, `DOTNET_GCHeapHardLimit` and `DOTNET_TieredPGO` are runtime configuration in the service unit or container, not code changes.

## Runtime lines and support

The support policy is the first constraint. As checked on 2026-12-05:

| Line | Type | Status | Practical use |
| --- | --- | --- | --- |
| .NET 10 | LTS | Supported until November 2028 | Default for new production services and desktop apps |
| .NET 11 | STS, released 2026-11-10 | Supported until November 2028 | Adopt when a required feature or framework version needs it |
| .NET 8 | LTS | Ended November 2026; out of support | Existing applications need an upgrade plan |
| .NET Framework 4.8.1 | Windows component | Tied to the Windows lifecycle | Maintain Windows-only legacy apps; not cross-platform |
| Mono | Runtime lineage | Not the main runtime for modern .NET | Unity and some embedded/mobile scenarios; check the product's policy |

Do not infer support from the fact that an SDK still installs. Check the lifecycle page, the target framework and the runtime actually present on the deployment host. A machine can have several SDKs and runtimes side by side; `dotnet --info`, `dotnet --list-sdks` and `dotnet --list-runtimes` report what is really available.

Pin the SDK with `global.json`:

```json
{ "sdk": { "version": "10.0.100", "rollForward": "latestFeature" } }
```

`latestPatch` refuses a newer feature band, `latestFeature` accepts it, and `latestMajor` can silently change compiler and analyzer behaviour. Pick deliberately and use the same policy in CI and on developer machines.

## Languages

| Language | Compiler / tooling | Best fit | Important limits |
| --- | --- | --- | --- |
| C# | Roslyn, `dotnet` SDK | Services, desktop, CLI, libraries, games | Largest ecosystem; language version follows SDK unless pinned |
| F# | F# compiler, `dotnet` SDK | Data transforms, domain modelling, scripting, functional services | Smaller hiring pool and library surface; interop is good but not invisible |
| VB.NET | Roslyn, `dotnet` SDK | Maintaining line-of-business .NET code, simple Windows tools | Conservative language evolution; not a strategic cross-platform UI choice |
| C++/CLI | MSVC only | Bridging native C++ libraries into managed Windows code | Windows/MSVC only, not cross-platform, unsupported by Native AOT |
| PowerShell | `pwsh` on .NET | Automation, deployment, operational tooling | Not a general application UI language; Windows PowerShell 5.1 uses .NET Framework |
| F# Interactive | `dotnet fsi` | Exploration, scripts, data preparation | Not a deployment target by itself |

C# is the default when the team has no reason to choose otherwise: tooling, ASP.NET Core integration and desktop support are deepest. Choose F# when the domain is naturally immutable data and transformations, or the team already has F# expertise; do not choose it merely to be different. VB.NET is a maintenance language here, not a recommendation for a new product. C++/CLI is a bridge: keep the native library native and expose a small managed surface rather than writing new application logic in it. PowerShell is ecosystem glue; treat scripts as code, pin module versions, use `Set-StrictMode`, avoid `Invoke-Expression`, sign where policy requires it, and test on both PowerShell 7 and Windows PowerShell 5.1 if both are used.

## SDK, MSBuild, NuGet and Roslyn

The SDK supplies MSBuild targets, the NuGet client, templates, analyzers, the test host and publishing toolchains. Install the SDK on build agents; install only the runtime on production hosts unless they also build. MSBuild evaluates project files and targets. SDK-style projects import common targets implicitly:

```xml
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>net10.0</TargetFramework>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
    <TreatWarningsAsErrors>true</TreatWarningsAsErrors>
  </PropertyGroup>
</Project>
```

Keep shared settings in `Directory.Build.props` and package versions in `Directory.Packages.props` with central package management; a project then declares `<PackageReference Include="..." />` without a version. NuGet restore is part of the build. For reproducible CI, enable a lock file and restore in locked mode:

```xml
<PropertyGroup>
  <RestorePackagesWithLockFile>true</RestorePackagesWithLockFile>
</PropertyGroup>
```

```bash
dotnet restore --locked-mode
dotnet list package --vulnerable --include-transitive
```

Package source mapping prevents a package from being restored from an unexpected feed. Credentials belong in user-level NuGet configuration or a credential provider, never in a repository `NuGet.config`. Roslyn is the C#/VB compiler platform: it exposes syntax and semantic APIs and runs analyzers and source generators during the build. Source generators are how `System.Text.Json` produces serializers without runtime reflection, which is also what makes trimming and Native AOT practical. Enable analyzers, treat warnings as errors in CI, and suppress a warning only with a written reason.

## A complete console project

Keep the executable thin and the logic testable:

```text
Acme.Cli/
  src/Acme.Cli/Acme.Cli.csproj
  src/Acme.Cli/Program.cs
  src/Acme.Core/Acme.Core.csproj
  src/Acme.Core/Greeter.cs
  tests/Acme.Core.Tests/Acme.Core.Tests.csproj
  Directory.Build.props
  Acme.sln
```

```csharp
// src/Acme.Core/Greeter.cs
namespace Acme.Core;

public static class Greeter
{
    public static string Format(string name) =>
        string.IsNullOrWhiteSpace(name)
            ? throw new ArgumentException("name is required", nameof(name))
            : $"Hello, {name.Trim()}!";
}
```

```csharp
// src/Acme.Cli/Program.cs
using Acme.Core;

try
{
    var name = args.Length > 0 ? args[0] : "world";
    Console.WriteLine(Greeter.Format(name));
    return 0;
}
catch (ArgumentException ex)
{
    Console.Error.WriteLine(ex.Message);
    return 2;
}
```

```bash
dotnet new sln -n Acme
dotnet new console -n Acme.Cli -o src/Acme.Cli -f net10.0
dotnet new classlib -n Acme.Core -o src/Acme.Core -f net10.0
dotnet new xunit -n Acme.Core.Tests -o tests/Acme.Core.Tests -f net10.0
dotnet sln add src/Acme.Cli src/Acme.Core tests/Acme.Core.Tests
dotnet add src/Acme.Cli reference src/Acme.Core
dotnet add tests/Acme.Core.Tests reference src/Acme.Core
dotnet build -warnaserror
dotnet test
dotnet run --project src/Acme.Cli -- Ada
dotnet publish src/Acme.Cli -c Release -o artifacts/cli
```

The publish output is framework-dependent by default and needs a compatible runtime on the target. For a self-contained build add `-r linux-x64 --self-contained true`; for a single file set `PublishSingleFile=true`. Do not call an artifact "portable" until it has run on a clean machine of each target platform.

## A minimal ASP.NET Core service

ASP.NET Core is the application framework for HTTP services, minimal APIs, MVC, SignalR, gRPC and Blazor. A minimal API supports dependency injection, validation, OpenAPI and authentication, and is the AOT-friendlier web style.

```csharp
// Program.cs in a Microsoft.NET.Sdk.Web project
var builder = WebApplication.CreateBuilder(args);
builder.Services.AddProblemDetails();
var app = builder.Build();

app.MapGet("/health", () => Results.Ok(new { status = "ok" }));
app.MapGet("/orders/{id:guid}", (Guid id) =>
    id == Guid.Empty
        ? Results.BadRequest(new { error = "id is required" })
        : Results.Ok(new { id, status = "pending" }));

app.Run();

// Exposes the generated Program type to WebApplicationFactory in tests.
public partial class Program { }
```

```xml
<Project Sdk="Microsoft.NET.Sdk.Web">
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
  </PropertyGroup>
</Project>
```

```bash
dotnet new web -n Acme.Api -o src/Acme.Api -f net10.0
dotnet run --project src/Acme.Api --urls http://127.0.0.1:5080
curl -i http://127.0.0.1:5080/health
```

For integration tests, reference the API from an xUnit project and use `WebApplicationFactory<Program>`; `Microsoft.AspNetCore.Mvc.Testing` supplies the in-memory host. The `public partial class Program` declaration is required because top-level statements generate an internal `Program`. Use MVC instead of minimal APIs when the application needs controllers, filters, model-binding conventions and Razor views at scale; do not mix both styles in one feature without a reason, because routing and validation behaviour differ.

## Framework selection

| Requirement | Framework | Targets | Notes |
| --- | --- | --- | --- |
| HTTP/JSON API, small surface, AOT-friendly | ASP.NET Core minimal APIs | Linux, Windows, macOS | Partial AOT support; test the published artifact |
| Large server-rendered web app | ASP.NET Core MVC / Razor Pages | Linux, Windows, macOS | Mature conventions; MVC is not AOT-compatible |
| C# UI in browser and server | Blazor Web App | Server + WebAssembly | Blazor Server is not AOT-compatible; WASM AOT is a separate build |
| Windows-only rich desktop | WPF | Windows | Mature XAML/MVVM; not cross-platform, not Native AOT |
| Windows-only internal tool | WinForms | Windows | Fastest data-entry path; designer-centric; not cross-platform |
| Modern Windows shell integration | WinUI 3 / Windows App SDK | Windows 10 1809+ | Packaged or unpackaged; runtime dependency; AOT limited |
| Android, iOS, macOS, Windows from one UI | .NET MAUI | Mobile + desktop | Workloads required; Linux desktop is not a MAUI target |
| Windows, Linux, macOS desktop from .NET | Avalonia | Desktop | Third-party, XAML-like, Skia rendering; verify support policy |
| Background worker or queue consumer | Worker Service | Linux, Windows, containers | Generic host; Windows Service integration is additive |
| CLI, batch job, small tool | Console | Linux, Windows, macOS | Best Native AOT candidate |
| Native C++ library on Windows | C++/CLI bridge | Windows | MSVC only; do not make it the architecture |

The table is a starting point, not a compatibility guarantee. Check the support matrix for the exact framework version and target OS; "runs on Linux" and "supported on Linux" are different claims for desktop frameworks.

## Desktop and cross-platform UI

WPF and WinForms are Windows-only and ship in the Windows Desktop shared framework. WPF suits complex data-bound desktop applications with XAML, styling and MVVM; WinForms is pragmatic for internal tools and old Windows ports. Both have mature accessibility and shell integration, and both constrain you to Windows. WinUI 3 is the current first-party XAML stack delivered by the Windows App SDK; the runtime is a deployment dependency, and packaged (MSIX) versus unpackaged apps have different update, identity and file-association behaviour, so decide before building the installer.

.NET MAUI targets Android, iOS, macOS and Windows from one project. It is not a Linux desktop framework, and its controls map to platform controls, so platform-specific behaviour still needs testing. Avalonia is the usual cross-platform .NET desktop alternative when Linux is first-class; it is independently maintained, so evaluate cadence and support as you would any third-party dependency. Keep UI-independent logic in a plain library: a view model that references `Window`, `Dispatcher` or platform APIs cannot be tested or reused, and platform services belong behind interfaces with one implementation per target.

## Testing and diagnostics

`dotnet test` runs test projects built with xUnit, NUnit or MSTest; all three are supported, so use what the repository already uses. Unit tests cover pure logic; integration tests use `WebApplicationFactory<Program>` and a real database or container; snapshot tests are useful for serializers and generated output but must be reviewed. `dotnet test --collect:"XPlat Code Coverage"` produces data, not a correctness claim. Tests must be deterministic: inject a clock, seed random data, isolate the filesystem, and give each test its own schema or container.

.NET exposes EventPipe, `EventSource`, `Meter` and `ActivitySource`. Install the diagnostic tools and use them against a running process:

```bash
dotnet tool install -g dotnet-counters
dotnet tool install -g dotnet-trace
dotnet tool install -g dotnet-dump
dotnet-counters monitor --process-id <pid>
dotnet-trace collect --process-id <pid> --duration 00:00:10
dotnet-dump collect --process-id <pid>
dotnet-dump analyze <dump-file>
```

`dotnet-counters` is first-level health (CPU, GC, exceptions, thread pool, request rate). `dotnet-trace` captures CPU and event data. `dotnet-dump` captures a managed dump for deadlocks, leaking graphs and unhandled exceptions; `dotnet-gcdump` is a lighter heap snapshot. Native AOT has separate debugging and profiling limits, so read its diagnostics guidance before promising support. Instrument with OpenTelemetry or the built-in `Meter`/`ActivitySource` APIs and correlate logs, metrics and traces by request identity; a stack trace without that identity is rarely enough.

## Publishing and deployment

| Model | Command or property | Use when | Cost |
| --- | --- | --- | --- |
| Framework-dependent | `dotnet publish -c Release` | Runtime is managed on the host | Requires matching runtime |
| Self-contained | `-r <rid> --self-contained true` | Host cannot install .NET | Larger output; native dependencies still matter |
| Single-file | `PublishSingleFile=true` | Distribute one executable | Extraction/loading trade-offs; native libraries need attention |
| Trimmed | `PublishTrimmed=true` | Self-contained size matters | Reflection/dynamic code can break |
| ReadyToRun | `PublishReadyToRun=true` | Faster startup without AOT | Larger IL + native images; not AOT |
| Native AOT | `PublishAot=true`, `dotnet publish -r <rid> -c Release` | CLI/server with strict startup/memory goals | No JIT, dynamic loading or `Reflection.Emit`; trimming required |

Native AOT produces a self-contained native binary, requires the platform C/C++ toolchain, and is supported only for specific platform/architecture combinations. It cannot use C++/CLI or built-in COM on Windows, and ASP.NET Core support is partial: minimal APIs are supported with limits, MVC and Blazor Server are not. Always publish and run the AOT artifact in CI; a successful `dotnet build` does not prove AOT compatibility. Trimming/AOT failures are usually reflection failures found at runtime: fix them with source-generated serializers, explicit registrations, `DynamicDependency` or libraries declaring `IsAotCompatible`; do not suppress the analyzer without testing the published binary.

For containers, use a multi-stage build:

```dockerfile
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY . .
RUN dotnet publish src/Acme.Api/Acme.Api.csproj -c Release -o /app/publish /p:UseAppHost=false

FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS runtime
WORKDIR /app
COPY --from=build /app/publish .
USER app
ENTRYPOINT ["dotnet", "Acme.Api.dll"]
```

Use the ASP.NET Core runtime image for web apps and the base runtime image for console/worker apps. Pin the image tag to the supported line and scan it. A framework-dependent container is usually smaller and easier to patch than a self-contained one; AOT trades size for runtime independence. Publish on the target OS or a matching container: do not assume a Linux host can produce a working Windows AOT binary.

## Linux and Windows differences

On Linux, install ICU for culture-aware globalization or set `InvariantGlobalization=true` and accept its semantic changes. Paths are case-sensitive, executable bits matter, and native libraries follow loader rules; use `ldd` and the runtime diagnostics instead of assuming a Windows DLL search order. Services normally run under systemd with an explicit working directory, user, restart policy and environment file. On Windows, services use the Service Control Manager, event logging and the registry; `AddWindowsService()` integrates the generic host, but permissions and startup paths still matter. WinUI/WPF have per-monitor DPI and packaging requirements a console build does not exercise; Authenticode and MSI/MSIX are separate delivery steps covered in `references/platforms/windows/packaging-distribution.md`.

Cross-platform code should use `Path.Combine`, `Environment.GetFolderPath`, `OperatingSystem.IsWindows()` and explicit newline handling. Do not branch on the current directory or hard-code `/` or `\`. Publish a separate RID for each target; do not copy a Linux-published native dependency tree to Windows and call it cross-platform.

## Native and managed interoperability

P/Invoke calls a C ABI from managed code. Declare the smallest possible surface, use blittable types where possible, and make ownership explicit:

```csharp
using System.Runtime.InteropServices;

internal static partial class Native
{
    [LibraryImport("acme_native", EntryPoint = "acme_add")]
    internal static partial int Add(int left, int right);

    [LibraryImport("acme_native", EntryPoint = "acme_free")]
    internal static partial void Free(IntPtr value);
}
```

`LibraryImport` is source-generated and preferred for new code where supported; `DllImport` remains common in existing code. Use `SafeHandle` for native resources, keep delegate instances alive for the lifetime of a callback registration, and never let a managed exception unwind through a native frame. Convert errors at the boundary: return an error code, then throw after returning to managed code. COM is Windows-only and unavailable under Native AOT; use it for existing Windows components, not as a cross-platform abstraction. C++/CLI is also Windows/MSVC-only and blocks AOT. For cross-platform native code, prefer a C ABI; for Rust, `cbindgen` plus a `cdylib`/`staticlib` is usually simpler than C++/CLI.

## Failure modes

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| `You must install .NET` on target | Framework-dependent publish without matching runtime | Install the runtime or publish self-contained |
| `DllNotFoundException` on one OS | Native library missing from RID output or wrong architecture | Publish per RID, inspect output, run `ldd`/Dependencies |
| Works in Debug, fails after publish | Trimming or AOT removed reflection metadata | Enable analyzers, use source generation, test the artifact |
| `NotSupportedException` under AOT | Dynamic loading, `Reflection.Emit`, C++/CLI or unsupported framework feature | Remove the dynamic path or use runtime-dependent deployment |
| JSON properties empty after trimming | Reflection-based serializer metadata trimmed | Use `JsonSerializerContext` source generation |
| Service starts manually but not as Windows service | Wrong working directory, account permissions or missing integration | Use `AddWindowsService`, log startup errors, test under service account |
| Culture sort/casing differs on Linux | ICU missing or invariant mode enabled | Install ICU or make and test the invariant choice |
| Plugin fails after upgrade | ALC version conflict or missing dependency | Isolate the plugin ALC, pin contracts, test unload |
| NuGet restore differs between machines | Floating versions or multiple feeds | Central versions, lock file, source mapping |

## Verification

The examples here are documentation-oriented and were not built for this page. Verify a real project with the commands it actually uses:

```bash
dotnet --info
dotnet restore --locked-mode
dotnet build -warnaserror
dotnet test
dotnet publish -c Release -o artifacts/publish
dotnet list package --vulnerable --include-transitive
```

Then run the published artifact, not just the SDK build:

```bash
./artifacts/publish/Acme.Cli Ada
```

For a web service, start it on a fixed loopback URL and check the status code, content type and one error path. For Native AOT, repeat the run from the AOT publish directory on a machine without the SDK. For Windows, test the installer, service account and DPI behaviour on Windows; a Linux build is not evidence for any of them. Record the SDK version, runtime version, RID, publish properties and test result. "Builds on my machine" is not a deployment verification.

## Sources

- Microsoft Learn, .NET documentation: <https://learn.microsoft.com/dotnet/core/>
- Microsoft Learn, Managed execution process: <https://learn.microsoft.com/dotnet/standard/managed-execution-process>
- Microsoft Learn, Native AOT deployment: <https://learn.microsoft.com/dotnet/core/deploying/native-aot/>
- Microsoft Learn, Minimal APIs: <https://learn.microsoft.com/aspnet/core/fundamentals/minimal-apis>
- Microsoft Learn, P/Invoke: <https://learn.microsoft.com/dotnet/standard/native-interop/pinvoke>
- .NET support policy: <https://dotnet.microsoft.com/platform/support/policy/dotnet-core>

## Related

- `references/languages/csharp/csharp-dotnet.md` for C# language mechanics, async, EF Core and project conventions.
- `references/platforms/windows/application-frameworks.md` for the Windows UI decision in depth, including WinUI 3, WPF, WinForms and Avalonia.
- `references/platforms/cross-platform/build-and-test-matrix.md` for RID matrices, cross-compilation limits and release validation.
