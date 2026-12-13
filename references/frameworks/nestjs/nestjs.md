---
title: "NestJS: modules, providers, request pipelines and service boundaries"
topic: "frameworks/nestjs/nestjs"
scope: "How NestJS applications are composed: modules, dependency injection, controllers, guards, interceptors, pipes, data access, microservices, testing and deployment"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://docs.nestjs.com/modules
  - https://docs.nestjs.com/providers
  - https://docs.nestjs.com/controllers
  - https://docs.nestjs.com/guards
  - https://docs.nestjs.com/interceptors
  - https://docs.nestjs.com/microservices
  - https://docs.nestjs.com/techniques/database
  - https://docs.nestjs.com/fundamentals/testing
related:
  - references/languages/typescript/typescript.md
  - references/application-types/backend-services/apis-and-networking.md
  - references/frameworks/fastapi/fastapi.md
  - references/engineering/architecture/advanced-architecture.md
---

# NestJS

NestJS is a TypeScript server framework built around modules, dependency
injection and a request pipeline. It does not replace the HTTP server, database
driver or message broker; it gives them a structure. That structure is useful
when an API has several feature areas and a team needs explicit boundaries. It
is overhead when the service is one endpoint with one dependency.

Use this page for framework mechanics and application structure. API protocol
selection, distributed failure and deployment are owned by the backend pages.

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

- Starting a NestJS API or splitting a growing controller/service tangle.
- Designing module boundaries and provider scope.
- Adding authentication, authorization, validation or response shaping.
- Choosing between HTTP, GraphQL and message-based transports.
- Diagnosing circular dependencies, request-scoped providers or memory growth.
- Writing unit, integration and end-to-end tests around the framework.

Read `references/application-types/backend-services/apis-and-networking.md`
for API contracts and failures. Read
`references/engineering/architecture/advanced-architecture.md` before turning
modules into network services.

## The model

A NestJS application is a dependency graph plus a transport adapter. The root
module imports feature modules. Each module declares controllers, providers and
imports. The injector resolves constructor dependencies, then the transport
adapter maps an incoming request to a controller method.

```text
main.ts
  └── NestFactory.create(AppModule)
       └── AppModule
            ├── imports: DatabaseModule, AuthModule, OrdersModule
            ├── controllers: HealthController
            └── providers: AppService, APP_GUARD, APP_INTERCEPTOR
                 └── OrdersModule
                      ├── controllers: OrdersController
                      ├── providers: OrdersService, OrdersRepository
                      └── exports: OrdersService
```

The request pipeline runs in a defined order:

```text
request
  -> middleware
  -> guards
  -> interceptors (before)
  -> pipes (transform/validate)
  -> controller handler
  -> service / repository
  -> interceptors (after)
  -> exception filters
response
```

Middleware is the closest to the underlying HTTP adapter. Guards decide whether
the route may run. Interceptors wrap the handler and can transform streams,
measure time or add context. Pipes transform or validate arguments. Exception
filters convert thrown errors into transport responses. Put a concern in the
narrowest stage that can enforce it.

## Working knowledge

### Project layout

```text
src/
├── main.ts
├── app.module.ts
├── common/ (filters, guards, interceptors)
├── config/configuration.ts
├── database/ (module, client)
└── modules/
    ├── auth/
    │   ├── auth.module.ts
    │   ├── auth.controller.ts
    │   ├── auth.service.ts
    │   └── jwt.strategy.ts
    └── orders/
        ├── orders.module.ts
        ├── orders.controller.ts
        ├── orders.service.ts
        ├── orders.repository.ts
        └── dto/create-order.dto.ts
```

A feature module should own its controller, service, persistence adapter and
DTOs. `common` holds cross-cutting infrastructure, not business rules. Export
only what another module needs; a module that exports everything has no boundary.

### Module and provider

```ts
// orders.module.ts (illustrative; not executed)
import { Module } from '@nestjs/common';
import { OrdersController } from './orders.controller';
import { OrdersService } from './orders.service';
import { OrdersRepository } from './orders.repository';

@Module({
  controllers: [OrdersController],
  providers: [OrdersService, OrdersRepository],
  exports: [OrdersService],
})
export class OrdersModule {}
```

```ts
// orders.service.ts (illustrative; not executed)
import { Injectable, NotFoundException } from '@nestjs/common';
import { OrdersRepository } from './orders.repository';

@Injectable()
export class OrdersService {
  constructor(private readonly orders: OrdersRepository) {}

  async findOne(id: string) {
    const order = await this.orders.findById(id);
    if (!order) throw new NotFoundException(`Order ${id} not found`);
    return order;
  }
}
```

Constructor injection is explicit and testable. Avoid pulling dependencies from
the injector inside methods; that hides the graph and breaks simple test setup.

### Provider scope

The default provider is a singleton for the application lifetime. Request scope
creates one instance per request and bubbles scope up the dependency chain. Use
it only when the provider genuinely holds request state, such as a tenant
context or a per-request transaction. A request-scoped provider used deep in the
graph makes its consumers request-scoped too, which increases allocation and
can surprise code that assumed a singleton.

```ts
// illustrative; not executed
@Injectable({ scope: Scope.REQUEST })
export class RequestContext {
  constructor(@Inject(REQUEST) private readonly request: Request) {}
}
```

For most request data, pass an explicit argument from the controller or use an
`AsyncLocalStorage` adapter deliberately. Do not turn every service into a
request-scoped service to avoid passing a parameter.

### Controllers and DTOs

```ts
// orders.controller.ts (illustrative; not executed)
import { Body, Controller, Get, Param, Post, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { CreateOrderDto } from './dto/create-order.dto';
import { OrdersService } from './orders.service';

@Controller('orders')
@UseGuards(JwtAuthGuard)
export class OrdersController {
  constructor(private readonly orders: OrdersService) {}

  @Get(':id')
  findOne(@Param('id') id: string) {
    return this.orders.findOne(id);
  }

  @Post()
  create(@Body() input: CreateOrderDto) {
    return this.orders.create(input);
  }
}
```

Controllers should translate transport into an application call and back. Put
pricing, permissions and invariants in services or the domain layer, not in the
controller. Return DTOs or explicit response shapes; do not leak ORM entities
with lazy relations and internal columns.

### Validation and transformation

Enable a global validation pipe with whitelist and transformation where the
project uses class-validator DTOs:

```ts
// main.ts (illustrative; not executed)
app.useGlobalPipes(new ValidationPipe({
  whitelist: true,
  forbidNonWhitelisted: true,
  transform: true,
}));
```

Validation at the boundary rejects malformed input, but it does not replace
domain invariants or database constraints. Unknown fields should be rejected,
not silently stripped, when clients depend on a strict contract. Keep DTOs
transport-specific; a shared domain type with optional fields for every caller
becomes impossible to reason about.

### Guards and authorization

A guard implements `canActivate` and returns a boolean, promise or observable.
It runs before the handler and can read route metadata through `Reflector`.

```ts
// illustrative; not executed
@Injectable()
export class RolesGuard implements CanActivate {
  constructor(private readonly reflector: Reflector) {}

  canActivate(context: ExecutionContext): boolean {
    const roles = this.reflector.getAllAndOverride<string[]>('roles', [
      context.getHandler(),
      context.getClass(),
    ]);
    if (!roles?.length) return true;
    const user = context.switchToHttp().getRequest().user;
    return roles.some((role) => user?.roles?.includes(role));
  }
}
```

Guards are not a substitute for object-level authorization. A role may allow
`orders:read`, but the service must still verify that the order belongs to the
tenant or user. Test the negative case: a valid user requesting another tenant's
record must receive 404 or 403, not data.

### Interceptors and errors

Interceptors are useful for request ids, logging, timing, response envelopes and
stream transformation. They should not contain domain logic. Exception filters
map known errors to stable HTTP responses; unknown errors should be logged with
a request id and returned without stack traces.

```ts
// illustrative; not executed
@Catch()
export class AllExceptionsFilter implements ExceptionFilter {
  catch(error: unknown, host: ArgumentsHost) {
    const response = host.switchToHttp().getResponse();
    const status = error instanceof HttpException ? error.getStatus() : 500;
    response.status(status).json({
      error: { code: status === 500 ? 'internal_error' : 'request_failed' },
    });
  }
}
```

### Data access and transactions

Nest does not own the database. TypeORM, Prisma, Drizzle or a driver-specific
module are adapters. Keep the repository boundary explicit if the domain must
not depend on the ORM. Use one transaction per use case, pass the transaction
context through the repository, and never hold a transaction open across an
HTTP call or message publish.

For PostgreSQL, the same rules as any service apply: pool size bounded by the
database, statement timeouts, parameterised queries and a migration process
that runs before new code depends on the schema.

### Microservices and transports

Nest supports TCP, Redis, NATS, RabbitMQ, Kafka and gRPC through
`@nestjs/microservices`. The framework gives message patterns and lifecycle; it
does not make delivery exactly-once. Consumers must deduplicate, handle retries
and define a dead-letter path. A message handler is a service boundary, not a
controller with a different decorator.

Keep HTTP and message handlers thin. Share application services where the
behaviour is truly the same; do not share a transport DTO that carries fields
only one transport needs.

## Testing and debugging

| Level | Tool | What it proves |
| --- | --- | --- |
| Unit | Jest/Vitest with a testing module | Service logic with fake repositories |
| Module | `Test.createTestingModule` | DI graph and provider wiring |
| HTTP integration | Supertest against a Nest app | Routing, guards, pipes, filters and status codes |
| Contract | Schema or consumer test | Client and server agree on payload and errors |
| End-to-end | Real database and broker where possible | Migrations, transactions and message flow |

```ts
// orders.service.spec.ts (illustrative; not executed)
const module = await Test.createTestingModule({
  providers: [
    OrdersService,
    { provide: OrdersRepository, useValue: { findById: jest.fn() } },
  ],
}).compile();

const service = module.get(OrdersService);
```

Override only the dependency under test. A test that mocks the service and then
asserts the controller calls it proves almost nothing about the endpoint. Use a
real HTTP test for route ordering, guard metadata and validation.

Circular dependencies usually mean two modules own one concept. Prefer moving
the shared contract to a third module or using an event over `forwardRef`. If
`forwardRef` is spreading, the boundary is wrong.

## Security

- Authenticate at the edge and attach a verified principal. Do not trust a
  user id, tenant id or role supplied in the request body.
- Enforce object-level authorization in the service/query, not only in a guard.
- Use a global validation pipe and reject unknown fields on strict endpoints.
- Configure CORS with exact origins if credentials are used. Do not reflect any
  origin.
- Add Helmet or equivalent headers, request size limits, timeouts and rate
  limits at the HTTP boundary.
- Keep secrets in the platform secret store, not in `ConfigModule` defaults or
  the repository. Validate required configuration at startup.
- Do not return stack traces, SQL errors or internal identifiers in production.
- Apply least privilege to database and broker credentials. A service that only
  reads orders should not own the whole schema.

## Performance

- Keep the provider graph mostly singleton. Request scope is a correctness tool,
  not a default.
- Bound database pools and query concurrency. A large Node process can exhaust
  PostgreSQL connections faster than it saturates CPU.
- Cache stable reads at the application or HTTP layer with explicit invalidation.
  Do not cache authorized responses by URL alone.
- Stream large responses and file transfers; do not buffer them in memory.
- Move CPU-heavy work to a worker or separate service. The event loop is shared
  by every request in the process.
- Measure event-loop delay, p95 latency, query time and heap growth. A request
  that is fast on average can still block a health check.

## Failure modes

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| `Nest can't resolve dependencies` | Provider not in the active module or not exported | Import/export the provider or move it to a shared module |
| Circular dependency warning | Two modules own each other's concept | Extract a contract module or use an event |
| Request-scoped service everywhere | One request-state provider bubbles scope | Pass explicit context or isolate the request adapter |
| Validation returns 400 for valid input | DTO transform or whitelist removed a field | Fix the DTO and transform rules; test the contract |
| Guard allows cross-tenant access | Role check without object ownership | Authorize in the query/service and test tenant isolation |
| 500 leaks internals | No exception filter or production logging policy | Map known errors; log request id; hide details |
| Queue consumer duplicates effects | At-least-once delivery without idempotency | Deduplicate by message id or business key |
| Memory grows under load | Unbounded cache, listener leak or request-scoped graph | Profile heap; bound caches; remove listeners |
| Graceful shutdown drops work | No shutdown hooks or drain | Enable hooks; stop accepting; drain jobs; close pools |

## Verification

```bash
npm ci
npm run lint
npm test -- --runInBand
npm run test:e2e
npm run build
```

These commands are illustrative and were not executed here. After deployment,
check `/health` and `/ready`, send an unauthenticated request, a cross-tenant
request, an invalid DTO and a duplicate message. Read the logs for request id,
status, latency and error code. A green unit suite does not prove the transport,
database or broker path works.

## Sources

- NestJS, *Modules*: https://docs.nestjs.com/modules
- NestJS, *Providers*: https://docs.nestjs.com/providers
- NestJS, *Controllers*: https://docs.nestjs.com/controllers
- NestJS, *Guards*: https://docs.nestjs.com/guards
- NestJS, *Interceptors*: https://docs.nestjs.com/interceptors
- NestJS, *Microservices*: https://docs.nestjs.com/microservices
- NestJS, *Database*: https://docs.nestjs.com/techniques/database
- NestJS, *Testing*: https://docs.nestjs.com/fundamentals/testing

## Related

- `references/languages/typescript/typescript.md` — TypeScript strictness, emit and declaration boundaries.
- `references/application-types/backend-services/apis-and-networking.md` — API contracts and failure handling.
- `references/frameworks/fastapi/fastapi.md` — compare a typed Python ASGI framework.
- `references/engineering/architecture/advanced-architecture.md` — module, service and event boundaries.
