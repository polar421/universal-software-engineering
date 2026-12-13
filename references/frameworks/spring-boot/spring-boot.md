---
title: "Spring Boot: auto-configuration, data and operations"
topic: "frameworks/spring-boot/spring-boot"
scope: "How Spring Boot wires an application context, auto-configures infrastructure, handles web and data work, and exposes a production surface that can be secured and tested"
status: researched
last_verified: 2026-12-13
confidence: medium
sources:
  - https://docs.spring.io/spring-boot/
  - https://docs.spring.io/spring-boot/reference/using/auto-configuration.html
  - https://docs.spring.io/spring-boot/reference/web/servlet.html
  - https://docs.spring.io/spring-boot/reference/data/sql.html
  - https://docs.spring.io/spring-boot/reference/actuator/index.html
  - https://docs.spring.io/spring-boot/reference/packaging/native-image/introducing-graalvm-native-images.html
related:
  - references/libraries/jvm/jvm.md
  - references/languages/families/java-kotlin.md
  - references/engineering/production/deployment-strategies.md
---

# Spring Boot

Spring Boot is an application framework built around a managed object graph, conditional auto-configuration and production-facing infrastructure. It is fast to start because it infers a lot; it is hard to operate when nobody can explain which inference is active. The useful discipline is to know which beans exist, which conditions created them, and which boundary each one owns.

## When to use this page

- Building or reviewing a Spring Boot service with web, data and security starters.
- Tracking down a bean that exists twice, not at all, or in the wrong profile.
- Choosing between Spring MVC and WebFlux.
- Designing transactions, migrations and connection-pool limits.
- Exposing Actuator safely and preparing a native image or container.
- Read `references/libraries/jvm/jvm.md` for JVM mechanics and deployment; read `references/languages/families/java-kotlin.md` for language-level differences.

## The model

Spring Boot starts an `ApplicationContext`, scans for components, evaluates auto-configuration conditions and starts an embedded server when a web starter is present.

```text
main()
  -> SpringApplication
  -> environment + profiles
  -> component scan
  -> auto-configuration (conditional on classpath, beans, properties)
  -> bean instantiation + dependency injection
  -> embedded server / application runner
  -> Actuator endpoints and lifecycle events
```

| Concept | What it decides | Failure when ignored |
| --- | --- | --- |
| Bean definition | Which object the container creates | Duplicate or missing dependency |
| Scope | How long a bean lives | Shared mutable state or a proxy surprise |
| Conditional auto-configuration | Which infrastructure is added | Hidden datasource, security chain or client |
| Property binding | How configuration reaches code | Silent default used in production |
| Proxy | How transactions, security and async are applied | Self-invocation bypasses the advice |
| Embedded server | How requests enter the app | Thread pool or event loop saturated |

Auto-configuration is not magic. It is a set of conditional configuration classes, usually activated by a starter on the classpath and backed off when the application defines its own bean. Use the condition evaluation report and the Actuator beans endpoint during diagnosis. Define the bean you care about explicitly when the default is not a deliberate choice.

## Working knowledge

### Project layout

```text
service/
  build.gradle
  src/main/java/com/example/service/
    ServiceApplication.java
    config/
    web/
    domain/
    persistence/
  src/main/resources/
    application.yml
    db/migration/
  src/test/java/com/example/service/
```

Keep the main application class at the root of the scanned package. Put configuration classes in a narrow package. Keep web DTOs, domain objects and persistence entities separate when their lifecycles differ; merging them is convenient until a lazy relationship or validation annotation leaks into the API.

### Dependency injection and configuration

```java
@Service
public class OrderService {
    private final OrderRepository orders;
    private final PaymentClient payments;

    public OrderService(OrderRepository orders, PaymentClient payments) {
        this.orders = orders;
        this.payments = payments;
    }
}
```

Prefer constructor injection: dependencies are explicit, fields can be final, and the class is testable without a container. Avoid field injection. A singleton bean must not keep per-request mutable state. If a bean needs request data, pass it as an argument rather than storing it in a field.

```yaml
app:
  payments:
    base-url: ${PAYMENTS_BASE_URL}
    timeout: 2s
```

```java
@ConfigurationProperties("app.payments")
public record PaymentProperties(URI baseUrl, Duration timeout) {}
```

Register the properties type with `@EnableConfigurationProperties` or `@ConfigurationPropertiesScan`. Bind configuration into a typed object, validate it at startup and fail fast when a required value is absent. Do not scatter `@Value` lookups through the code. Never commit production secrets; use environment variables or a secret manager and keep test defaults separate from production defaults.

### Web boundaries

Spring MVC uses a servlet container and a thread per in-flight request. WebFlux uses an event loop and non-blocking I/O. Choose WebFlux only when the whole request path is non-blocking or when streaming demands it. A blocking JDBC call inside a WebFlux handler is worse than a conventional MVC deployment because it consumes an event-loop thread.

Validate request bodies at the edge. Map exceptions in one `@ControllerAdvice` rather than returning different error shapes from each controller. Keep domain exceptions independent of HTTP. For a browser application, check CSRF, session and cookie settings; for a stateless API, disable form login and CSRF only when the authentication model genuinely has no browser session.

### Data and transactions

Spring's `@Transactional` is applied by a proxy. A call from one method to another in the same class does not pass through the proxy, so the annotation can appear to do nothing. Put transactional methods on a separate bean, or use programmatic transactions where the boundary is dynamic.

Keep transactions around database work. Do not call a remote service while holding a transaction. Choose read-only transactions for read paths where the database supports the optimization, and set isolation only when the invariant requires it. More isolation increases contention; it is not a substitute for correct constraints.

Use a migration tool such as Flyway or Liquibase for schema history. Do not let Hibernate create or update production schemas. Review migration locks and backfills for large tables. Watch `spring.jpa.open-in-view`: it can keep a persistence context open during view rendering and hide lazy-loading work. Disable it deliberately and fetch what the response needs.

### Security and operations

Define a `SecurityFilterChain` explicitly. State which routes are public, which require authentication and which require a role or authority. Method security is useful for service-level rules, but it is not a replacement for object-level authorization. Use the framework's password encoder, never a homemade hash. Keep Actuator endpoints on a separate management port or network path where possible; expose only health, metrics and info, and secure the rest.

Actuator health can include database and disk checks. A readiness group should reflect whether the instance can serve traffic; liveness should reflect whether the process is stuck. Do not let an external dependency's transient failure restart every healthy instance.

### Native images

Native images trade startup and memory for build complexity and runtime constraints. Reflection, resources, serialization and dynamic proxies need hints or build-time configuration. Not every library is compatible. Test the native binary with the same integration tests as the JVM build, including TLS, JSON, database and security paths. A successful native compile is not proof that the application behaves the same.

## Testing and debugging

- Use `@SpringBootTest` for the full context, and slices such as `@WebMvcTest` or `@DataJpaTest` for narrow tests. Too many full-context tests make the suite slow and hide boundary problems.
- Test the HTTP contract with `MockMvc` or `WebTestClient`, not by calling controller methods directly.
- Use a real database through Testcontainers or a disposable instance for SQL, migrations and transaction tests. H2 is not a substitute for the production engine.
- Test authorization with an authenticated user who does not own the object, not only with an admin.
- Inspect the condition evaluation report when a bean is missing. Inspect bean definitions and the effective security chain when behaviour differs by profile.
- For native images, run the binary and exercise startup, configuration binding, database, JSON and error handling.

## Security

| Risk | Control |
| --- | --- |
| Actuator exposed publicly | Separate port/network; authenticate; expose minimum endpoints |
| CSRF disabled on cookie sessions | Keep CSRF or use a token-based stateless design |
| Mass assignment | Bind to a request DTO, not a persistence entity |
| SQL injection | Parameterized queries; avoid string-built JPQL/SQL |
| Secrets in `application.yml` | Environment/secret manager; rotate on exposure |
| Overbroad CORS | Allowlist origins; do not combine wildcard with credentials |
| Missing object authorization | Check ownership in the service layer |
| Weak password storage | Framework encoder with a current recommended algorithm |
| Verbose errors | Stable public error; log internal cause with request id |

## Performance

Measure request latency, database time, pool wait, GC and CPU. Common issues are a too-small connection pool, a too-large one overwhelming the database, N+1 JPA queries, open-session-in-view lazy loads, excessive DTO mapping and a WebFlux path that blocks. Tune the pool against database limits, then load-test the real query mix. Do not tune JVM flags before you have a measurement.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| No qualifying bean | Component outside scan root or condition not met | Fix package placement; inspect condition report |
| Two beans of one type | Starter default plus application bean | Mark one primary or exclude the default explicitly |
| `@Transactional` does nothing | Self-invocation or private method | Move to another bean; use a proxy-visible method |
| LazyInitializationException | Entity detached before view rendering | Fetch the needed graph; disable OSIV deliberately |
| Connection pool exhausted | Long transactions or leaked connections | Bound work; close scopes; size pool to database |
| Security rules differ by profile | Multiple chains or ordering | Define one explicit chain; test each profile |
| Native image fails at runtime | Reflection/resource hint missing | Add hints; test the binary, not only the build |
| Actuator leaks internals | Broad endpoint exposure | Restrict endpoints and management network |

## Verification

This page is documentation-only. No Spring Boot application, test, native image or deployment was executed for this batch. When implementing it, run the project's own checks and then observe the real boundaries:

```bash
./gradlew test
./gradlew bootRun
curl -i http://127.0.0.1:8080/actuator/health
```

Use the project's resolved Spring Boot version and build tool; the commands above assume Gradle and the default port. Verify an unauthorized object request, a failed database connection, a migration on a disposable copy and a native binary if one is shipped. A green context test does not prove the production security chain.

## Sources

- Spring Boot reference documentation: <https://docs.spring.io/spring-boot/>
- Auto-configuration and condition evaluation: <https://docs.spring.io/spring-boot/reference/using/auto-configuration.html>
- Servlet web applications: <https://docs.spring.io/spring-boot/reference/web/servlet.html>
- SQL data access: <https://docs.spring.io/spring-boot/reference/data/sql.html>
- Actuator endpoints: <https://docs.spring.io/spring-boot/reference/actuator/index.html>
- Native images: <https://docs.spring.io/spring-boot/reference/packaging/native-image/introducing-graalvm-native-images.html>

All source URLs returned HTTP 200 when checked on 2026-12-13. The reference site tracks the current release; resolve the project's Boot and dependency versions before relying on a property or API.

## Related

- `references/libraries/jvm/jvm.md` — class loading, JIT, GC, packaging and JVM diagnostics.
- `references/languages/families/java-kotlin.md` — Java and Kotlin language mechanics and build choices.
- `references/engineering/production/deployment-strategies.md` — health gates, rollout, canary and rollback.
