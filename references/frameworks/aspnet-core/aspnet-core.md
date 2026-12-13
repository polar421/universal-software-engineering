---
title: "ASP.NET Core: host, middleware, dependency injection and delivery"
topic: "frameworks/aspnet-core/aspnet-core"
scope: "How ASP.NET Core applications are composed and operated: generic host, middleware order, dependency injection, APIs, data access, authentication, testing and publishing"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://learn.microsoft.com/aspnet/core/fundamentals/
  - https://learn.microsoft.com/aspnet/core/fundamentals/middleware/
  - https://learn.microsoft.com/aspnet/core/fundamentals/dependency-injection
  - https://learn.microsoft.com/aspnet/core/fundamentals/minimal-apis
  - https://learn.microsoft.com/aspnet/core/security/
  - https://learn.microsoft.com/aspnet/core/test/
  - https://learn.microsoft.com/aspnet/core/host-and-deploy/
  - https://learn.microsoft.com/ef/core/
related:
  - references/languages/csharp/csharp-dotnet.md
  - references/languages/csharp/advanced-dotnet.md
  - references/application-types/web/backend.md
  - references/libraries/dotnet/dotnet.md
---

# ASP.NET Core

ASP.NET Core is a cross-platform web framework built on the .NET generic host.
It provides configuration, logging, dependency injection, a middleware pipeline,
HTTP endpoints, authentication and integration with the rest of .NET. The
framework is modular: a minimal API and a full MVC application share the same
host and pipeline, but have different structure and testing costs.

Use this page for framework architecture and delivery. C# language design and
CLR behaviour belong to the C# pages; API contract and distributed-system
choices belong to the backend pages.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Starting an ASP.NET Core API, web app or background service.
- Choosing minimal APIs or MVC controllers.
- Designing middleware order, dependency lifetimes and configuration.
- Adding authentication, authorization, data access or background work.
- Diagnosing 401/403 confusion, captive dependencies or startup failures.
- Publishing a framework-dependent, self-contained, trimmed or AOT build.

Read `references/languages/csharp/advanced-dotnet.md` for CLR, GC and async
mechanics. Read `references/application-types/web/advanced-web.md` for the full
web request path, caching and deployment boundaries.

## The model

ASP.NET Core starts a generic host. The host loads configuration, builds the
service provider, starts hosted services and runs the server. The request
pipeline is a sequence of middleware delegates. Each delegate can act before and
after the next one; the order is the application's control flow.

```text
WebApplication.CreateBuilder
  ├── configuration: appsettings + environment + secrets + env vars
  ├── logging
  ├── services: DI registrations
  └── host
       └── WebApplication
            ├── middleware 1
            │    ├── middleware 2
            │    │    └── endpoint: minimal API / controller
            │    └── response work
            └── response
```

The endpoint is selected by routing, but routing is itself middleware. The
effective order is usually: exception handling, HSTS/HTTPS redirection, static
files, routing, CORS, authentication, authorization, endpoints. A middleware
placed on the wrong side of authentication cannot see the user. A terminal
middleware placed before routing prevents endpoints from running.

Configuration is a layered key/value system, not a class with magic. The last
provider wins. Environment variables commonly override JSON files; user secrets
and the platform secret store are development and runtime inputs, not committed
files. Bind a section to a typed options object and validate it at startup.

## Working knowledge

### Minimal API layout

```text
src/Orders.Api/
├── Program.cs
├── appsettings.json
├── appsettings.Development.json
├── Features/
│   └── Orders/
│       ├── OrdersEndpoints.cs
│       ├── OrdersService.cs
│       └── OrdersDbContext.cs
└── Orders.Api.csproj
```

```csharp
// Program.cs (illustrative; not executed)
var builder = WebApplication.CreateBuilder(args);

builder.Services.AddProblemDetails();
builder.Services.AddOpenApi();
builder.Services.AddDbContext<OrdersDbContext>(options =>
    options.UseNpgsql(builder.Configuration.GetConnectionString("Orders")));
builder.Services.AddScoped<OrdersService>();
builder.Services.AddHealthChecks();

var app = builder.Build();

app.UseExceptionHandler();
app.UseHttpsRedirection();
app.UseAuthentication();
app.UseAuthorization();

app.MapGet("/orders/{id:guid}", async (
    Guid id,
    OrdersService orders,
    CancellationToken ct) =>
{
    var order = await orders.FindAsync(id, ct);
    return order is null ? Results.NotFound() : Results.Ok(order);
});

app.MapHealthChecks("/health");
app.Run();
```

A minimal API is not a small MVC application. It has filters, route groups,
typed results and endpoint metadata, but no controllers. Use it when the
endpoint surface is small and the team values a compact pipeline. Use controllers
when model binding, filters, API conventions or a large existing MVC codebase
make the structure pay for itself.

### Controllers

```csharp
// illustrative; not executed
[ApiController]
[Route("api/[controller]")]
public sealed class OrdersController(OrdersService orders) : ControllerBase
{
    [HttpGet("{id:guid}")]
    public async Task<ActionResult<OrderDto>> Get(Guid id, CancellationToken ct)
    {
        var order = await orders.FindAsync(id, ct);
        return order is null ? NotFound() : Ok(order);
    }

    [HttpPost]
    public async Task<ActionResult<OrderDto>> Create(
        CreateOrderRequest request,
        CancellationToken ct)
    {
        var order = await orders.CreateAsync(request, ct);
        return CreatedAtAction(nameof(Get), new { id = order.Id }, order);
    }
}
```

`[ApiController]` enables automatic model-state responses and binding
conventions. It does not make every input valid. Use data annotations or a
validator for shape, then enforce business invariants in the service and
database.

### Dependency injection and lifetimes

| Lifetime | Use for | Common mistake |
| --- | --- | --- |
| Singleton | Stateless configuration, caches, factories | Capturing a scoped service or `DbContext` |
| Scoped | Per-request work, `DbContext`, unit of work | Sharing a scoped service across requests |
| Transient | Small stateless helpers | Using it for expensive objects created per call |

A singleton that depends on a scoped service is a captive dependency. The
container validates this in development when scope validation is enabled. Do
not disable validation to silence the error; fix the lifetime or inject a
factory.

```csharp
// illustrative; not executed
builder.Services.AddOptions<PaymentOptions>()
    .Bind(builder.Configuration.GetSection("Payments"))
    .Validate(o => !string.IsNullOrWhiteSpace(o.ApiKey), "Payments:ApiKey is required")
    .ValidateOnStart();
```

Validate required configuration at startup. A service that starts and fails on
the first request is harder to operate than one that refuses to start with a
clear error.

### Middleware and errors

```csharp
// illustrative; not executed
app.Use(async (context, next) =>
{
    try
    {
        await next(context);
    }
    catch (Exception ex)
    {
        var logger = context.RequestServices.GetRequiredService<ILogger<Program>>();
        logger.LogError(ex, "Unhandled request failure {TraceId}", context.TraceIdentifier);
        throw;
    }
});
```

Use the built-in exception handler or a custom middleware with a stable problem
response. Do not catch every exception and return 200. Do not expose stack
traces, SQL text or internal hostnames. Preserve the trace id in logs and the
response so support can connect them.

### Data access and migrations

Register `DbContext` as scoped and keep one unit of work per request or use case.
Use `AsNoTracking()` for read-only queries, project directly to DTOs when large
entities are not needed, and avoid lazy loading in request paths unless the
query shape is understood. `SaveChanges` is not a transaction boundary by
itself; multiple saves can leave partial state unless wrapped.

Migrations are schema code. Run them as a controlled deployment step, not from
every instance racing at startup. Use expand/contract for live systems: add
nullable columns, backfill, dual-write, switch reads, then remove old fields.

### Authentication and authorization

Authentication establishes identity. Authorization decides whether the
identity may perform the action. In ASP.NET Core, `UseAuthentication` must run
before `UseAuthorization`, and both must run before endpoints that require them.

- Prefer framework authentication handlers and OpenID Connect over custom token
  parsing.
- Policies express requirements; roles are only one input. Check resource
  ownership in the handler or query.
- APIs that accept bearer tokens should validate issuer, audience, lifetime and
  signing key. Do not turn off validation to make a local token work.
- Cookie authentication needs CSRF protection for state-changing requests.
- CORS is a browser policy, not authorization. Do not use it as a security
  boundary.

### Background work

`IHostedService` and `BackgroundService` run with the host. They must handle
cancellation, log failures and avoid capturing scoped services. For durable jobs,
use a queue or scheduler with retries and idempotency; an in-process timer is
lost on restart and duplicated across replicas.

### Hosting and publishing

```bash
dotnet restore
dotnet build -c Release
dotnet test
dotnet publish src/Orders.Api -c Release -o ./artifacts/api
```

These commands are illustrative and were not executed here. Publish modes:

| Mode | Trade-off |
| --- | --- |
| Framework-dependent | Smallest artifact; target host must have the runtime |
| Self-contained | Larger; includes the runtime; easier version isolation |
| Trimmed | Smaller; reflection and dynamic code may break |
| Native AOT | Fast startup and small memory; limited reflection, dynamic loading and some libraries |

Test the published artifact, not only `dotnet run`. Container images need the
correct runtime/ASP.NET Core base image, non-root user, health check and graceful
shutdown settings.

## Testing and debugging

| Level | Tool | What it proves |
| --- | --- | --- |
| Unit | xUnit/NUnit/MSTest | Pure logic and services |
| Integration | `WebApplicationFactory<Program>` | Middleware, routing, DI, filters and serialization |
| Database | Testcontainers or a disposable database | Migrations, queries, constraints and transactions |
| Contract | OpenAPI/schema or consumer test | Client and server agree on shape and status |
| Load | k6, Bombardier or the project's tool | Capacity and tail latency under realistic load |

`WebApplicationFactory` starts the app in memory. Override configuration and
services with `WithWebHostBuilder`. A test that replaces the database with an
in-memory provider can prove routing but not SQL translation, constraints or
transaction behaviour. Use a real engine for database integration.

Common debugging: inspect the `DeveloperExceptionPage` only in development;
read structured logs with the trace id; check middleware order; verify the
connection string source; and confirm the environment name. A 401 before the
endpoint usually means authentication failed, while 403 means it succeeded but
authorization denied.

## Security

- Use HTTPS and HSTS outside local development. Forwarded headers need explicit
  trusted-proxy configuration.
- Validate issuer, audience and signing keys for tokens. Keep clock skew small.
- Apply authorization policies at the endpoint and resource level. Test
  cross-tenant access.
- Protect state-changing cookie endpoints with antiforgery tokens.
- Use parameterized EF Core queries or explicit parameters. Never concatenate
  user input into SQL.
- Store secrets in the platform secret store or a managed identity, not in
  `appsettings.json` or source control.
- Configure CORS with named origins and only the methods/headers required.
- Set request body limits, timeouts and rate limits at the edge and in the app.
- Keep framework and NuGet packages patched; review transitive dependencies.

## Performance

- Keep the request path asynchronous. Do not block on `.Result` or `.Wait()`.
- Pool `DbContext` per request; do not keep one for the process lifetime.
- Bound the database connection pool and set command timeouts.
- Use response compression, output caching and HTTP caching deliberately.
- Avoid loading large entity graphs; project only required columns.
- Use `CancellationToken` through the request path so disconnects stop work.
- Measure p95/p99 latency, allocation rate, GC pauses, thread-pool starvation
  and database time. A fast local `dotnet run` is not a capacity result.
- Native AOT and trimming improve startup and size but can break reflection-based
  serializers and libraries. Measure and test the published mode.

## Failure modes

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| App starts but every endpoint is 404 | Routing or endpoint mapping missing/wrong order | Map endpoints after routing; check `UseRouting`/`Map*` |
| 401 on a valid token | Authority, audience or key mismatch | Inspect authentication logs; validate the token configuration |
| 403 for the right user | Policy or resource ownership denies | Check policy requirements and object-level authorization |
| `Cannot consume scoped service` | Singleton captures scoped dependency | Fix lifetime or inject a factory |
| Startup fails only in production | Missing secret or config key | Validate options at startup; check provider precedence |
| Migrations race across replicas | Every instance migrates at boot | Run one migration job before rollout |
| Memory grows after load | Static cache or captured request state | Bound caches; remove static event handlers |
| Publish works but app fails | Missing runtime or trimmed reflection | Test the published artifact; publish self-contained or adjust trimming |
| Health check passes while API fails | Health check only checks process liveness | Add dependency and readiness checks |

## Verification

```bash
dotnet restore
dotnet build -c Release
dotnet test
dotnet publish src/Orders.Api -c Release -o ./artifacts/api
```

Then run the published artifact with production-like configuration and check:
startup validation, HTTPS redirect, unauthenticated 401, authenticated 200,
cross-tenant 403/404, invalid body 400, database migration state, health and
readiness, graceful shutdown and a load test at the target concurrency. A green
unit suite does not prove middleware order, authentication or hosting.

## Sources

- Microsoft Learn, *ASP.NET Core fundamentals*: https://learn.microsoft.com/aspnet/core/fundamentals/
- Microsoft Learn, *Middleware*: https://learn.microsoft.com/aspnet/core/fundamentals/middleware/
- Microsoft Learn, *Dependency injection*: https://learn.microsoft.com/aspnet/core/fundamentals/dependency-injection
- Microsoft Learn, *Minimal APIs*: https://learn.microsoft.com/aspnet/core/fundamentals/minimal-apis
- Microsoft Learn, *ASP.NET Core security*: https://learn.microsoft.com/aspnet/core/security/
- Microsoft Learn, *Testing*: https://learn.microsoft.com/aspnet/core/test/
- Microsoft Learn, *Host and deploy*: https://learn.microsoft.com/aspnet/core/host-and-deploy/
- Microsoft Learn, *EF Core*: https://learn.microsoft.com/ef/core/

## Related

- `references/languages/csharp/csharp-dotnet.md` — C# and .NET project structure and shipping.
- `references/languages/csharp/advanced-dotnet.md` — CLR, GC, async and hosting internals.
- `references/application-types/web/backend.md` — backend architecture and framework comparison.
- `references/libraries/dotnet/dotnet.md` — .NET library ecosystem and platform collections.
