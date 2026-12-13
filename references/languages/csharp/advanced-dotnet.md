---
title: "Advanced .NET: runtime, concurrency, interop and deployment"
topic: "languages/csharp/advanced-dotnet"
scope: "How the CLR, GC, JIT, async machinery, DI host, interop and publishing models actually behave in production .NET applications"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://learn.microsoft.com/dotnet/standard/managed-execution-process
  - https://learn.microsoft.com/dotnet/standard/garbage-collection/
  - https://learn.microsoft.com/dotnet/core/runtime-config/garbage-collector
  - https://learn.microsoft.com/dotnet/csharp/asynchronous-programming/
  - https://learn.microsoft.com/dotnet/core/deploying/native-aot/
  - https://learn.microsoft.com/dotnet/standard/native-interop/pinvoke
  - https://learn.microsoft.com/aspnet/core/fundamentals/middleware/
  - https://learn.microsoft.com/dotnet/core/diagnostics/
related:
  - references/languages/cpp/advanced-c-cpp.md
  - references/languages/families/advanced-multi-language.md
  - references/libraries/dotnet/dotnet.md
  - references/engineering/performance/performance.md
---

# Advanced .NET

This page is for .NET systems whose problems survive a rebuild: a service that stalls under load, a desktop app that freezes on one dispatcher call, a Native AOT publish that loses metadata, a GC that pauses at the wrong moment, or a plugin that loads two versions of the same assembly. It assumes the project already builds; project layout, SDK selection and framework choice belong to `references/libraries/dotnet/dotnet.md` and `references/languages/csharp/csharp-dotnet.md`.

**Coverage: Level 4 (specialist mastery)** for the CLR, GC, JIT, async, interop and deployment models. Windows-only surfaces (WPF, WinUI, COM) are documented at Level 3 depth here and are not executable on this Linux host.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Execution model](#execution-model)
- [Garbage collection](#garbage-collection)
- [Async and threading](#async-and-threading)
- [Reflection and source generation](#reflection-and-source-generation)
- [Dependency injection and hosting](#dependency-injection-and-hosting)
- [Native interoperability](#native-interoperability)
- [Unsafe code, Span and Memory](#unsafe-code-span-and-memory)
- [ASP.NET Core internals](#aspnet-core-internals)
- [Desktop architecture](#desktop-architecture)
- [Cross-platform deployment](#cross-platform-deployment)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Diagnosing thread-pool starvation, async deadlocks, GC pauses or container OOM.
- Choosing between framework-dependent, self-contained, trimmed, ReadyToRun and Native AOT publishing for a real constraint.
- Designing a plugin host or interop boundary where assembly identity, `SafeHandle` ownership and exception propagation matter.
- Reviewing an ASP.NET Core service's scope lifetimes, Kestrel limits or shutdown before it takes traffic.
- Read the ecosystem page instead when the question is which template, UI framework or runtime line to choose.

## Execution model

An assembly carries IL, metadata and a manifest. The default `AssemblyLoadContext` resolves dependencies through `.deps.json` and the runtime's probing rules. A plugin that must load a different dependency version uses a collectible context. `Unload()` only requests collection; the context is collected after every managed reference to its types, assemblies, threads, timers and event subscriptions is gone. Communicate through contract types loaded in the default context, or the plugin's copy of a contract is a different type. `AssemblyDependencyResolver` is the supported way to map a plugin's `.deps.json` to its dependency paths.

```csharp
var context = new AssemblyLoadContext("plugin-a", isCollectible: true);
context.Resolving += (alc, name) =>
    alc.LoadFromAssemblyPath(Path.Combine(pluginDirectory, $"{name.Name}.dll"));
var assembly = context.LoadFromAssemblyPath(Path.Combine(pluginDirectory, "Plugin.dll"));
// Unload is cooperative: keep no managed references into this context.
context.Unload();
```

A managed reference points to an object whose header holds a method-table pointer and a sync-block index; instance fields follow. Reference fields are pointers, value fields are inline. `[StructLayout(LayoutKind.Sequential)]` constrains interop layout but does not make a non-blittable type blittable. `bool` is one managed byte but four bytes in Win32 `BOOL`; `char` is UTF-16; `long` is eight bytes everywhere supported. Every marshalled conversion is a place where ownership can be lost.

The JIT compiles each method on first call. Tiered compilation emits quick, instrumented Tier 0 code, then recompiles hot methods at Tier 1; on-stack replacement moves a long-running loop to optimised code without returning to its caller. Dynamic PGO uses Tier 0 instrumentation to guide Tier 1. These are runtime defaults, controlled by `DOTNET_TieredCompilation`, `DOTNET_TC_QuickJitForLoops` and `DOTNET_TieredPGO`, not language semantics.

| Model | Ships | Startup | Dynamic loading | Constraint |
| --- | --- | --- | --- | --- |
| Framework-dependent | IL + deps | JIT warm-up | Yes | Target needs a matching runtime |
| Self-contained | IL + runtime | JIT warm-up | Yes | Larger, per-RID artifact |
| ReadyToRun | IL + precompiled images | Faster cold start | Yes | RID-specific; some paths still JIT |
| Single-file | Bundled app | Extraction or direct load | Yes | Native libraries need handling |
| Native AOT | Native executable | Fast, predictable | No | No `Reflection.Emit`; trimming mandatory |

ReadyToRun is a startup optimisation, not a size or safety optimisation. Native AOT removes the JIT: `Assembly.LoadFile`, `Reflection.Emit`, runtime expression compilation and libraries that depend on them are unsupported. Reflection over types the trimmer can see may work; reflection over names discovered at runtime generally does not unless metadata is preserved explicitly. AOT needs the platform C toolchain and is supported only for documented OS/architecture pairs.

```xml
<PropertyGroup>
  <PublishAot>true</PublishAot>
  <InvariantGlobalization>true</InvariantGlobalization>
</PropertyGroup>
```

`InvariantGlobalization` is a behavioural change, not a size flag: culture-aware comparison, casing and formatting become invariant. Do not enable it for user-facing dates, name sorting or locale-specific numbers unless the product accepts that.

## Garbage collection

The GC is generational, tracing and compacting. New objects go to gen0; survivors are promoted to gen1 and gen2. Gen0 is frequent and cheap; gen2 is expensive and may run on a background thread. Objects of 85,000 bytes or more go to the Large Object Heap, collected with gen2 and not compacted by default. Pinned objects go to the Pinned Object Heap so pinning does not fragment the normal heap. Server GC creates one heap and GC thread per core; workstation GC is the default for standalone apps. The runtime reads cgroup limits where they are available, but an explicit `DOTNET_GCHeapHardLimit` or `DOTNET_GCHeapHardLimitPercent` makes the ceiling testable with `GC.GetGCMemoryInfo()`.

| Setting | Effect | Change it when |
| --- | --- | --- |
| `ServerGarbageCollection` | Per-core heaps, throughput over latency | Throughput service with adequate memory |
| `ConcurrentGarbageCollection` | Background gen2 work | Only if a latency budget demands otherwise |
| `DOTNET_GCHeapHardLimit` | Hard heap ceiling | Container with a memory limit |
| `DOTNET_GCConserveMemory` | More aggressive collection | Memory-constrained host, at CPU cost |
| `GCSettings.LatencyMode` | `SustainedLowLatency` avoids full blocking gen2 | Short interactive critical sections |
| `GC.TryStartNoGCRegion` | Suppresses GC in a bounded region | Audio/render loop with proven allocation bounds |

```csharp
var info = GC.GetGCMemoryInfo();
Console.WriteLine($"heap={info.HeapSizeBytes} fragmented={info.FragmentedBytes} " +
                  $"gen0={GC.CollectionCount(0)} gen2={GC.CollectionCount(2)}");

if (GC.TryStartNoGCRegion(64 * 1024 * 1024))
{
    try { /* allocation-bounded critical section */ }
    finally { GC.EndNoGCRegion(); }
}
```

Most "GC problems" are allocation problems. Measure with `GC.GetTotalAllocatedBytes`, `dotnet-counters` (`System.Runtime`) and an allocation trace before changing collector settings. Prefer `Span<T>` and `stackalloc` for short buffers; rent large buffers from `ArrayPool<T>.Shared` and return them in `finally`. Avoid LINQ closures and intermediate collections in per-request hot paths. Do not call `GC.Collect()` in request handling. LOH churn usually means stop buffering whole payloads and stream instead. An unbounded `ConcurrentDictionary` cache is a leak with a friendly name; give every cache a size and eviction policy.

| Symptom | Likely cause | Action |
| --- | --- | --- |
| High CPU, frequent short gen0 pauses | Per-request temporary allocations | Allocation trace; remove closures/LINQ; pool buffers |
| Long gen2 pauses | Large live set or LOH churn | Reduce retention and buffer size; check server GC and latency mode |
| Heap grows at stable traffic | Cache or event-subscription leak | `dotnet-gcdump`; inspect roots; bound the cache |
| OOM in a container | Heap ceiling not visible to the runtime | Set `DOTNET_GCHeapHardLimit`; measure live set |
| UI stutter | Workstation GC plus blocking the UI thread | Move work off the dispatcher before tuning GC |

## Async and threading

The compiler turns an `async` method into a state machine implementing `IAsyncStateMachine`. On the first incomplete await it captures the awaiter, suspends and returns a `Task` or `ValueTask`; completion resumes through the continuation. No thread is created by `async`. `SynchronizationContext` is captured at each await unless `ConfigureAwait(false)` is used. UI frameworks install one that resumes on the UI thread; ASP.NET Core does not, so `ConfigureAwait(false)` is unnecessary there but harmless. A library that must work under a UI context should use it on every await that does not need the context; a UI event handler must not.

`ValueTask` avoids an allocation when the operation usually completes synchronously. Await it exactly once, never read `.Result` before completion, and call `.AsTask()` if it must be awaited twice. `async void` is legal only for event handlers; it cannot be awaited and its exceptions go to the synchronization context, where they may terminate the process. `CancellationToken` is cooperative: it signals, it does not abort a thread. Pass it into every I/O call, link it with `CreateLinkedTokenSource` for timeouts, and check it between CPU-bound chunks.

```csharp
using System.Threading.Channels;

public sealed record Job(int Id, string Payload);

public sealed class JobQueue
{
    private readonly Channel<Job> _channel = Channel.CreateBounded<Job>(
        new BoundedChannelOptions(256)
        {
            FullMode = BoundedChannelFullMode.Wait,
            SingleReader = false,
            SingleWriter = false
        });

    public ValueTask EnqueueAsync(Job job, CancellationToken ct) =>
        _channel.Writer.WriteAsync(job, ct);

    public IAsyncEnumerable<Job> ReadAllAsync(CancellationToken ct) =>
        _channel.Reader.ReadAllAsync(ct);
}
```

A bounded channel is backpressure. An unbounded channel is an out-of-memory bug with a queue interface. `BoundedChannelFullMode.Wait` slows the producer; `DropOldest` silently loses work and must be a product decision. `IAsyncEnumerable<T>` streams with natural pull-based backpressure.

`TaskScheduler.Default` schedules continuations on the thread pool, which is optimised for short work items. The classic production failure is sync-over-async: `.Result`, `.Wait()` or `GetAwaiter().GetResult()` in a request path. Under a synchronization context it deadlocks; without one it blocks a pool thread per call until the pool starves and latency climbs while CPU stays low. `ThreadPool.SetMinThreads` masks starvation by injecting threads faster; it does not fix the blocking call, and it raises memory and context switching. Use it only as a measured, temporary mitigation. The durable fixes are async all the way, bounded concurrency, or a dedicated thread for genuinely long blocking work (`TaskCreationOptions.LongRunning`).

```csharp
await Parallel.ForEachAsync(urls, new ParallelOptions
{
    MaxDegreeOfParallelism = 8,
    CancellationToken = ct
}, async (url, token) =>
{
    using var response = await _client.GetAsync(url, token);
    response.EnsureSuccessStatusCode();
});
```

`Parallel.ForEachAsync` bounds concurrency without creating one task per item; `SemaphoreSlim.WaitAsync` does the same for a hand-rolled loop. `ConcurrentDictionary`, `ConcurrentQueue` and `Channel<T>` are the safe shared structures. A `Dictionary` under `lock` is fine only for a short critical section that never awaits; never `lock` across an await because the continuation may run on another thread. Timers overlap if the callback outlasts the period; use `PeriodicTimer` in a single loop when overlap is unacceptable, and stop the timer during shutdown.

## Reflection and source generation

Reflection is invisible to the trimmer. `Type.GetType(name)`, `Activator.CreateInstance`, `MethodInfo.Invoke` and `MakeGenericType` can fail in a trimmed or AOT build because metadata or generated code was removed. Make the dependency visible with source-generated serializers, explicit registrations, `[DynamicDependency]` or `[DynamicallyAccessedMembers]` on the parameter that flows into reflection. `RequiresUnreferencedCode` produces IL2026 at call sites; `RequiresDynamicCode` produces IL3050. Suppressing either without testing the published artifact moves the failure to the customer. `MetadataLoadContext` inspects assemblies without executing them and is safe in an analyzer or plugin scanner.

```csharp
[RequiresUnreferencedCode("Reflects over application types by name.")]
public static object Create(string typeName) =>
    Activator.CreateInstance(Type.GetType(typeName, throwOnError: true)!)!;
```

Source generators emit C# during compilation. An incremental generator declares its inputs so Roslyn can cache the pipeline:

```csharp
[Generator]
public sealed class DescribeGenerator : IIncrementalGenerator
{
    public void Initialize(IncrementalGeneratorInitializationContext context)
    {
        var types = context.SyntaxProvider.ForAttributeWithMetadataName(
            "Acme.DescribeAttribute",
            static (node, _) => node is TypeDeclarationSyntax,
            static (ctx, _) => (INamedTypeSymbol)ctx.TargetSymbol);

        context.RegisterSourceOutput(types, static (spc, symbol) =>
            spc.AddSource($"{symbol.Name}.Describe.g.cs",
                $"// generated for {symbol.ToDisplayString()}\n"));
    }
}
```

Generators must be deterministic, perform no I/O, read no clock, and emit diagnostics rather than throw. Analyzers are separate Roslyn components (`DiagnosticAnalyzer` plus optional `CodeFixProvider`); they run in the compiler process and must be fast, cancellation-aware and free of state that leaks between compilations. Package both with `Microsoft.CodeAnalysis.CSharp` as a private asset so the compiler assembly does not ship to consumers.

## Dependency injection and hosting

The generic host owns configuration, logging, hosted services, the root provider and shutdown. Lifetimes are the contract: a singleton lives for the process; a scoped service lives for a request or explicit scope; a transient is created per resolution. A captive dependency is a scoped service held by a singleton. It looks harmless until the singleton keeps the first request's `DbContext` alive and every concurrent request shares it. Enable `ValidateScopes` and `ValidateOnBuild` outside production, and create an explicit scope for background work that needs scoped services.

```csharp
using System.ComponentModel.DataAnnotations;

public sealed class SmtpOptions
{
    public const string Section = "Smtp";
    [Required, Url] public string Endpoint { get; init; } = "";
    [Range(1, 100)] public int MaxRetries { get; init; } = 3;
}

builder.Services.AddOptions<SmtpOptions>()
    .Bind(builder.Configuration.GetSection(SmtpOptions.Section))
    .ValidateDataAnnotations()
    .ValidateOnStart();
```

`IOptions<T>` is a singleton snapshot; `IOptionsSnapshot<T>` is scoped and re-reads per scope; `IOptionsMonitor<T>` is a singleton that raises change notifications. `ValidateOnStart` turns bad configuration into a startup failure instead of a null endpoint discovered by the first customer. Put long-running work in `BackgroundService.ExecuteAsync` (an `IHostedService`), not `StartAsync`, because the host waits for `StartAsync` before reporting readiness. Observe the stopping token, catch per-item exceptions so one bad job does not kill the loop, and let shutdown cancel it. A foreground `new Thread(...)` with `IsBackground = false` keeps the process alive after the host stops.

## Native interoperability

P/Invoke calls a C ABI. `LibraryImport` is the source-generated form and is preferred for new code; `DllImport` remains valid and common but uses runtime marshalling, whereas `LibraryImport` emits marshalling code at compile time, which is friendlier to trimming and AOT. Declare the smallest surface, use blittable types where possible, and make ownership explicit.

```csharp
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

internal static partial class NativeMethods
{
    [LibraryImport("libc", EntryPoint = "getpid")]
    internal static partial int GetPid();

    [LibraryImport("acme_native", EntryPoint = "acme_hash",
        StringMarshalling = StringMarshalling.Utf8)]
    internal static partial ulong Hash(string value);

    [LibraryImport("acme_native", EntryPoint = "acme_buffer_free")]
    internal static partial int BufferFree(IntPtr buffer);
}

internal sealed class SafeNativeBuffer : SafeHandleZeroOrMinusOneIsInvalid
{
    public SafeNativeBuffer() : base(ownsHandle: true) { }
    protected override bool ReleaseHandle() => NativeMethods.BufferFree(handle) == 0;
}
```

`LibraryImport` requires a `partial` containing type and method; some marshalling shapes require `<AllowUnsafeBlocks>true</AllowUnsafeBlocks>`. A `SafeHandle` ensures the native resource is released exactly once, including during finalisation and unwinding; a raw `IntPtr` leaves that to every caller. Strings cross as UTF-8 or UTF-16 by explicit choice, and the native allocator that produced a buffer must be the one that frees it. A callback delegate must stay alive for as long as native code may call it: store it in a field or a `GCHandle`, because a local can be collected while the native function pointer remains. Never let a managed exception unwind through a native frame; catch at the boundary, return an error code or result struct, and throw after returning to managed code. Set `SetLastError = true` and read `Marshal.GetLastWin32Error()` immediately.

COM interop is Windows-only in modern .NET and unavailable under Native AOT; `ComWrappers` is the AOT-friendly custom-marshalling path. C++/CLI is Windows/MSVC-only and also blocks AOT. For cross-platform native code, expose a C ABI and call it from C#; see `references/languages/families/advanced-multi-language.md` for ownership and build coordination on the other side.

## Unsafe code, Span and Memory

`Span<T>` and `ReadOnlySpan<T>` are `ref struct`s: stack-only views over memory. They cannot be boxed, stored in a class field, captured by an async method or used across an await. `Memory<T>` is the heap-friendly counterpart for async and long-lived buffers. `stackalloc` avoids the heap but grows the stack, so never place it in an unbounded loop.

```csharp
public static bool TryParsePort(ReadOnlySpan<byte> input, out int port)
{
    port = 0;
    if (input.Length is 0 or > 5) return false;
    foreach (var b in input)
    {
        if (b < (byte)'0' || b > (byte)'9') return false;
        port = (port * 10) + (b - (byte)'0');
    }
    return port is > 0 and <= 65535;
}
```

`fixed` pins a managed array for the duration of a block; long pinning fragments the heap and defeats compaction. `Unsafe.As`, `Unsafe.SizeOf` and `MemoryMarshal.Cast` are for proven layout-compatible reinterpretation, not for bypassing type safety. `unsafe` is an auditing boundary: keep it in a small library, enable `AllowUnsafeBlocks` only there, test it, and document the invariant that makes each block sound.

## ASP.NET Core internals

The middleware pipeline is an ordered chain of `Func<RequestDelegate, RequestDelegate>`. Order is behaviour: exception handling, HSTS/HTTPS, static files, routing, authentication, authorization, endpoints. A component that writes a response must not call `next`. Endpoint routing attaches metadata (authorization, CORS, rate limiting, output caching) to a matched endpoint; minimal APIs and MVC share routing but not filters or model binding, so do not assume an MVC filter runs for a minimal endpoint.

```csharp
var builder = WebApplication.CreateBuilder(args);
builder.Services.AddProblemDetails();
builder.Services.AddHealthChecks();

var app = builder.Build();
app.UseExceptionHandler();
app.Use(async (context, next) =>
{
    context.Response.Headers.CacheControl = "no-store";
    await next(context);
});
app.MapGet("/health", () => Results.Ok(new { status = "ok" }));
app.MapGet("/items/{id:int}", (int id) => id <= 0
    ? Results.ValidationProblem(new Dictionary<string, string[]> { ["id"] = ["must be positive"] })
    : Results.Ok(new { id }));
app.Run();
```

`HttpContext.RequestServices` is a per-request scope. Resolving a scoped service from `app.Services` either returns a captive singleton or throws when scope validation is on. `IHttpClientFactory` pools handlers and rotates them on a default two-minute lifetime so DNS changes are observed; a singleton-captured `HttpClient` misses rotation, and a new client per call exhausts sockets.

Kestrel limits are part of the API contract. `MaxRequestBodySize` defaults to 30,000,000 bytes, `MaxRequestHeaderCount` to 100, `RequestHeadersTimeout` to 30 seconds and `KeepAliveTimeout` to 130 seconds. Raise a limit because a product requirement demands it, not to make a 413 disappear. HTTP/2 and HTTP/3 have separate deployment requirements (TLS/ALPN, QUIC/MsQuic); enabling HTTP/3 without a working QUIC stack produces a listener that never serves traffic.

Shutdown stops accepting, signals `IHostApplicationLifetime.ApplicationStopping`, waits for in-flight requests up to the configured timeout, then stops hosted services. Set an explicit timeout, honour cancellation in `ExecuteAsync`, and test that the process exits and releases the port.

## Desktop architecture

WPF, WinUI 3 and Avalonia all have one UI thread with a dispatcher. `Dispatcher.InvokeAsync`, `DispatcherQueue.TryEnqueue` and `Dispatcher.UIThread.Post` marshal work onto it. Blocking that thread with `.Result`, `Thread.Sleep` or a synchronous file read freezes the window and can trigger "not responding". Do I/O asynchronously and return to the dispatcher only to mutate bound state.

Keep view models free of `Window`, `Dispatcher` and platform APIs; put those behind interfaces. `INotifyPropertyChanged`, `ObservableCollection<T>` and commands are sufficient MVVM primitives. WPF binding failures are silent by default, so enable binding trace output in development. Mutate an `ObservableCollection<T>` only on the dispatcher; UI collections are not thread-safe. WPF and WinForms are Windows-only, WinUI 3 needs the Windows App SDK runtime, and Avalonia is the practical cross-platform .NET UI when Linux is first-class but is independently maintained. Packaging is a platform project, not a publish flag; see `references/application-types/desktop/advanced-desktop.md` and `references/platforms/windows/packaging-distribution.md`.

## Cross-platform deployment

`dotnet publish` resolves a runtime identifier and a deployment model. The RID selects the runtime pack, native libraries and apphost, so `linux-x64`, `linux-arm64`, `win-x64`, `win-arm64` and `osx-arm64` are different artifacts that must be built and tested as such.

```bash
dotnet publish src/Acme.Api -c Release -o out/fdd
dotnet publish src/Acme.Cli -c Release -r linux-x64 --self-contained true \
  -p:PublishSingleFile=true -p:PublishTrimmed=true -o out/linux-x64
dotnet publish src/Acme.Cli -c Release -r win-x64 -p:PublishAot=true -o out/win-x64
```

Native AOT needs the target platform's linker. A `win-x64` AOT publish from Linux is not a supported substitute for building on Windows, even when the command is accepted.

On Linux, install ICU for culture-aware behaviour (`libicu-dev` on Debian family, `icu` on Arch), OpenSSL for TLS and fontconfig for desktop text. In a minimal container, either install ICU or set `InvariantGlobalization=true` and test the semantic consequences. Paths are case-sensitive: a config file referenced as `Config.json` will not load when the file is `config.json`. On Windows, MSIX gives identity, clean install/uninstall and update hooks; unpackaged apps need their own installer and updater. WinUI and WPF have per-monitor DPI and accessibility requirements a console test never exercises. Native AOT output depends on the platform C runtime and must be tested on a clean Windows machine, not only cross-published from Linux.

Containers should run as non-root, pin the runtime image tag, set `ASPNETCORE_URLS` explicitly, and set a heap limit matching the orchestrator limit. A read-only root filesystem needs writable temp and data paths mounted deliberately. `DOTNET_RUNNING_IN_CONTAINER` changes some defaults; it is not a substitute for explicit configuration.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Requests stall, CPU low, pool queue grows | Sync-over-async (`.Result`, `.Wait()`) | Make the chain async; do not raise min threads first |
| UI freezes on one action | Blocking the dispatcher thread | Async I/O; marshal only state updates |
| Memory grows to container OOM | Heap limit invisible or unbounded cache | Set heap hard limit; gcdump; add eviction |
| Gen2 pauses spike after a feature | LOH churn or large retained graphs | Stream instead of buffer; pool buffers; inspect roots |
| `NotSupportedException` only under AOT | `Reflection.Emit`, dynamic load, unsupported library | Remove the dynamic path or publish runtime-dependent |
| Empty JSON/missing method after trimming | Reflection metadata trimmed | Source-generated serializer; `DynamicDependency`; test the artifact |
| `DllNotFoundException` on Linux | Native library absent from RID output or wrong arch | Publish per RID; `ldd`; check loader path |
| `BadImageFormatException` | 32/64-bit or ARM/x64 mismatch | Match RID and native dependency architecture |
| Plugin types not assignable after upgrade | Contract loaded in another ALC | Put contracts in the default context; use `AssemblyDependencyResolver` |
| Second EF operation throws | `DbContext` shared across concurrent requests | Scoped lifetime; one context per unit of work |
| 413 on a legitimate upload | Kestrel `MaxRequestBodySize` | Raise deliberately and document the new limit |
| Process ignores SIGTERM | Foreground thread or non-cancellable loop | Background threads; honour the stopping token |

## Verification

The C# patterns here (channel queue, options validation, `LibraryImport` declarations, `Span` parser and minimal-API pipeline) were compiled together in a `net10.0` web project with SDK 10.0.114 under `-warnaserror`, with zero warnings. The Roslyn generator sketch needs `Microsoft.CodeAnalysis` and was not compiled. CLR and publishing claims are documented behaviour; the honest verification is on the artifact you will ship.

```bash
dotnet --info                                   # SDK, runtimes, RID
dotnet build -c Release -warnaserror
dotnet test -c Release --no-build
dotnet publish -c Release -r linux-x64 --self-contained true -o /tmp/acme
file /tmp/acme/Acme.Cli                         # ELF and architecture
ldd /tmp/acme/Acme.Cli | grep "not found"       # must print nothing
DOTNET_GCHeapHardLimit=0x10000000 /tmp/acme/Acme.Cli --self-test
```

For a service, start it on loopback, check `/health` and one error path, then send `SIGTERM` and confirm a clean exit. For Native AOT, run the published binary without the SDK and exercise the reflection-dependent path. For Windows, run the packaged or unpackaged artifact, the installer and the service under the intended account on Windows; a Linux build is not evidence for any of those. On a live process, `dotnet-counters monitor -p <pid> --counters System.Runtime,Microsoft.AspNetCore.Hosting` distinguishes pool starvation (queue rising, CPU low) from retention (heap rising at stable traffic). State which counter moved before proposing a fix.

## Sources

- Microsoft Learn, Managed execution process: <https://learn.microsoft.com/dotnet/standard/managed-execution-process>
- Microsoft Learn, Garbage collection fundamentals: <https://learn.microsoft.com/dotnet/standard/garbage-collection/>
- Microsoft Learn, GC runtime configuration: <https://learn.microsoft.com/dotnet/core/runtime-config/garbage-collector>
- Microsoft Learn, Asynchronous programming: <https://learn.microsoft.com/dotnet/csharp/asynchronous-programming/>
- Microsoft Learn, Native AOT deployment: <https://learn.microsoft.com/dotnet/core/deploying/native-aot/>
- Microsoft Learn, P/Invoke and marshalling: <https://learn.microsoft.com/dotnet/standard/native-interop/pinvoke>
- Microsoft Learn, ASP.NET Core middleware: <https://learn.microsoft.com/aspnet/core/fundamentals/middleware/>
- Microsoft Learn, .NET diagnostics tools: <https://learn.microsoft.com/dotnet/core/diagnostics/>

## Related

- `references/languages/cpp/advanced-c-cpp.md` for the native side of the ABI, allocator ownership and C++ ABI constraints.
- `references/languages/families/advanced-multi-language.md` for choosing P/Invoke, C++/CLI, COM or a sidecar between .NET and another runtime.
- `references/libraries/dotnet/dotnet.md` for runtime lines, templates, UI framework selection and support policy.
- `references/engineering/performance/performance.md` for benchmarking method and avoiding micro-optimisation without a baseline.
