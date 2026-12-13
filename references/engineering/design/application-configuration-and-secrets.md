---
title: "Application configuration and secrets: schema, precedence and rotation"
topic: "engineering/design/application-configuration-and-secrets"
scope: "How to design validated application configuration and a secret lifecycle across desktop, web, service and container deployments, including precedence, reload, keyrings and rotation"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://12factor.net/config
  - https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html
  - https://learn.microsoft.com/en-us/dotnet/core/extensions/configuration
  - https://specifications.freedesktop.org/basedir-spec/latest/
  - https://csrc.nist.gov/pubs/sp/800/57/pt1/r5/final
related:
  - references/application-types/desktop/advanced-desktop.md
  - references/application-types/web/advanced-web.md
  - references/engineering/deployment/packaging-and-updates.md
  - references/engineering/security/application-security.md
---

# Application configuration and secrets

Configuration is the part of an application that changes between deployments,
users or runs without changing the code. Secrets are configuration with a
security boundary: a database password, signing key, API token or encryption
key. Treating both as an unstructured bag of environment variables produces
three common failures: an application starts with an invalid value, a secret is
printed in a diagnostic, or a rotation leaves half the processes on the old
credential.

This page owns the cross-application contract: schema, precedence, validation,
reload, secret storage and rotation. Platform mechanics stay with their owners.
Desktop settings widgets and file migration are in
`references/application-types/desktop/advanced-desktop.md`; request-path
environment and deployment behaviour are in
`references/application-types/web/advanced-web.md`; install and release channels
are in `references/engineering/deployment/packaging-and-updates.md`.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Platform notes](#platform-notes)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Adding a new setting, environment variable, feature flag or secret provider.
- An application works locally but fails after packaging or deployment.
- Configuration values are read from several places and the winner is unclear.
- A secret has leaked into logs, a crash report, an image layer or a repository.
- A key rotation is planned, or a credential must be revoked quickly.
- A settings change should apply without a restart, but the failure path is not designed.

## The model

Configuration has three axes: **where the value comes from**, **when it is read**
and **who may see it**.

```text
defaults
  -> packaged configuration
  -> machine or deployment configuration
  -> user configuration
  -> environment
  -> command line
  -> validated runtime configuration
  -> application services
```

The order is a decision, not a universal law. The useful rule is that a more
specific, more local, more temporary source overrides a broader one. Write the
order down and test it. A command-line flag that silently loses to an
environment variable is a support incident waiting to happen.

Separate these categories:

| Category | Example | Changes without deploy? | Secret? |
| --- | --- | --- | --- |
| Build-time constant | Product name, protocol version | No | No |
| Packaged default | Default port, default theme | No | No |
| Deployment config | Database host, replica count, log level | Yes | Sometimes |
| User preference | Theme, editor width, recent files | At runtime | No |
| Feature flag | Enable new checkout, kill switch | At runtime | No |
| Secret | Database password, signing key, API token | Yes, with rotation | Yes |

Do not put a feature flag in the same store as a secret, and do not let a user
preference override a security control. Tenant isolation, authentication mode
and update-signing keys are not preferences.

### Configuration is a schema

A typed, validated configuration object is the boundary between text and code.
The schema states:

- the key name and type;
- whether it is required or has a default;
- the allowed range or enum;
- the source that may set it;
- whether it is reloadable;
- whether it is sensitive;
- the migration rule for an older shape.

Validate once at startup, before opening listeners or accepting input. Fail
closed on a missing required value or an invalid range. Do not let a malformed
value fall through to a default that changes security behaviour.

### Secrets are references, not values

A secret can be delivered as a file, an environment variable, a keyring entry or
a short-lived token from a secret manager. The application should hold a
reference and resolve it at the last responsible moment. A resolved secret must
not appear in:

- logs, traces, metrics labels or error messages;
- crash dumps, command lines, process titles or shell history;
- container image layers or build caches;
- client bundles, source maps or public configuration;
- test fixtures committed to the repository.

The OWASP Secrets Management Cheat Sheet recommends rotation based on privilege,
exposure and provider lease policy, not a decorative calendar. Use automated
rotation where the backing service supports it, and prefer dual-credential
rotation with a bounded overlap when both credentials can be valid.

## Working knowledge

### One example configuration

```toml
# config.toml - application configuration, no secrets
schema_version = 2
environment = "production"

[server]
bind = "127.0.0.1:8080"
request_timeout_ms = 10000
shutdown_grace_ms = 20000

[database]
host = "db.internal"
port = 5432
name = "app"
sslmode = "verify-full"
# The password is a reference, not a value.
password_ref = "secret://app/prod/database"

[features]
new_checkout = false
```

The matching environment contract can use a fixed prefix:

```text
APP_SERVER__BIND=127.0.0.1:8080
APP_DATABASE__HOST=db.internal
APP_DATABASE__PASSWORD_REF=secret://app/prod/database
APP_FEATURES__NEW_CHECKOUT=true
```

The exact separator and name mapping depend on the configuration library.
Document the mapping instead of making operators guess. For .NET, the
environment-variable provider is one source among several, and the host builder's
order defines precedence; command-line values normally win over environment
values. For a custom loader, make the same order explicit in code and in the
operator documentation.

### Schema validation

A minimal validation contract:

```text
if schema_version is missing: reject with "config schema_version is required"
if schema_version > supported: reject with "config written by newer version"
if bind is not a loopback or approved interface for this environment: reject
if request_timeout_ms <= 0 or > 60000: reject
if database.sslmode not in {disable, require, verify-ca, verify-full}: reject
if production and sslmode == disable: reject
if secret reference cannot be resolved: fail startup, do not use an empty string
```

Validation error messages should name the key, the source and the expected
range, but never the value. An error such as `invalid token: abc123` leaks the
credential into the log.

### Precedence and profiles

Write a precedence test, not only a document:

| Source | Typical use | Must not do |
| --- | --- | --- |
| Compiled defaults | Safe baseline | Hide a missing production value |
| Packaged file | Non-secret defaults | Contain deployment credentials |
| Deployment file or config service | Environment-specific values | Drift from the schema |
| Environment | Container and CI overrides | Become an undocumented second schema |
| Command line | One-off debugging and automation | Expose secrets in process listings |
| User settings | Per-user preferences | Override tenant, auth or update policy |

Profiles are a convenience, not a substitute for explicit values. A `production`
profile that silently inherits a `development` default is dangerous. Either make
the production file complete or make the application require every security-
relevant key.

### File locations and permissions

Use the platform's user-specific directories, not the install directory:

| Platform | Configuration | Durable data | Cache |
| --- | --- | --- | --- |
| Linux/XDG | `$XDG_CONFIG_HOME/app` or `~/.config/app` | `$XDG_DATA_HOME/app` or `~/.local/share/app` | `$XDG_CACHE_HOME/app` or `~/.cache/app` |
| macOS | `~/Library/Application Support/app` | Same application-support area | `~/Library/Caches/app` |
| Windows | `%APPDATA%\app` | `%LOCALAPPDATA%\app` | `%LOCALAPPDATA%\app\Cache` |

On Linux, the XDG Base Directory Specification defines the defaults and the
search order. Do not write next to the binary: a packaged application is often
read-only, and multiple users may share the install.

```bash
install -d -m 700 "$HOME/.config/example"
install -m 600 config.toml "$HOME/.config/example/config.toml"
umask 077
```

Atomic replacement prevents a crash from leaving a half-written file:

```text
write config.toml.tmp, fsync file, fsync directory, rename to config.toml
```

Keep the previous good file until the new one has been parsed and validated. If
the new file is invalid, keep running on the old configuration and report the
error; do not delete the only working copy.

### Secret storage

| Store | Good for | Limits |
| --- | --- | --- |
| OS keyring or secret service | Desktop user secrets, tokens | May be unavailable on headless or locked sessions |
| Secret manager | Service credentials, rotation, audit | Network dependency; needs bootstrap auth |
| Encrypted file with a key from keyring | Offline desktop data | Key recovery and backup are hard |
| Kubernetes Secret | Delivery into a pod | Base64 is not encryption; use encryption at rest and RBAC |
| Environment variable | Short-lived deployment config | Visible to child processes and some diagnostics |

A secret reference is resolved through a provider interface:

```text
SecretProvider.resolve(ref) -> SecretValue
SecretValue.use(callback)    -> result
SecretValue.drop()           -> zero or release where the runtime permits
```

Zeroisation is not guaranteed in managed runtimes. Minimise lifetime and copies
instead of claiming that a string was erased. Never log the resolved value, and
redact known keys at the logger boundary.

### Rotation

A safe rotation has four phases:

1. **Create** the new credential with the same or narrower privileges.
2. **Distribute** it to all consumers and confirm they can use it.
3. **Switch** traffic or operations, observing success per consumer.
4. **Revoke** the old credential after the overlap window.

For a database password, support two valid credentials during the overlap. For a
signing key, publish a key id and keep the old public key for verification until
all tokens or artifacts signed with it have expired. For an API token, use a
provider that supports overlapping tokens or a short lease.

A rotation that updates a file but leaves the old value cached in memory is not a
rotation. The OWASP guidance calls out this exact gap: a sidecar or agent can
deliver a new secret file while the application still uses the old value. Use a
reload hook, a restart with connection draining, or a provider client that
refreshes and reconnects.

### Reload and feature flags

Hot reload is safe only when the new configuration can be validated and swapped
atomically. A reload should:

1. read all sources into a candidate object;
2. validate the complete candidate;
3. compare with the active object;
4. apply only reloadable fields;
5. publish an event or metric;
6. keep the old object on failure.

Fields that cannot reload safely need a restart: listener addresses, TLS
identity, database driver, migration target and process-wide limits that would
invalidate live work. State that in the schema.

Feature flags are temporary control surfaces. Give each flag an owner, a
creation date, a default, a kill-switch behaviour, an expiry and a removal task.
Evaluate flags on the server where the decision affects authorization, pricing,
data visibility or security. A client-side flag is a UI hint, not a security
control.

## Platform notes

- **Desktop:** use the native settings store or one versioned file under the
  user config directory. Store secrets in the OS keyring. Show the effective
  value and the source when a user reports that a setting "does not stick".
- **Web:** server configuration belongs on the server. Only `PUBLIC_` values may
  enter the client bundle. Environment variables in a static build are baked at
  build time, not read at runtime.
- **Containers:** mount configuration as files where possible, set read-only
  mounts, and do not bake secrets into layers. A secret mounted as a file can be
  rotated without rebuilding the image.
- **Windows services:** the service account may have a different profile and
  keyring from the interactive user. Test secret access under the service
  identity, not only in a developer terminal.
- **CI:** mask secrets, avoid `set -x` around commands that consume them, and
  scope tokens to the shortest useful lifetime.

## Testing and debugging

Test the configuration boundary, not just the happy path:

| Test | Expected result |
| --- | --- |
| Missing required key | Startup fails with the key name and source |
| Invalid type or range | Startup fails before opening the listener |
| Unknown key | Rejected or warned, depending on the documented policy |
| Newer schema version | Read-only or refuse to start; never truncate |
| Secret reference missing | Fail closed; no empty default |
| Secret in log | Redaction test fails the build |
| Precedence matrix | Every source combination produces the documented winner |
| Reload with invalid candidate | Active configuration remains unchanged |
| Rotation overlap | Both credentials work until the old one is revoked |
| Old credential after revoke | Authentication fails and the failure is observable |

Useful checks:

```bash
# Show effective non-secret configuration without printing secrets.
env | grep '^APP_' | sed 's/=.*/=<set>/'

# Check file permissions.
stat -c '%a %U:%G %n' "$HOME/.config/example/config.toml"

# Validate a TOML file with a parser, not with grep.
python3 -c 'import tomllib,sys; tomllib.load(open(sys.argv[1],"rb"))' config.toml

# Confirm a container did not bake a secret into an image layer.
docker history --no-trunc example:latest | grep -i 'password\|token\|secret' || true
```

Do not run a command that prints the secret to prove it exists. Check the
reference, the permission and a boolean "resolved" status instead.

## Security

- Apply least privilege to configuration sources and secret readers. A web
  process usually needs read access, not write access, to its secret.
- Validate configuration that controls URLs, file paths, commands, TLS modes,
  CORS origins and redirect targets. Configuration is input.
- Do not accept a secret through a command-line argument; process listings and
  shell history expose it.
- Redact at the logger, not at each call site. A new field must be safe by
  default.
- Encrypt backups and crash dumps that may contain configuration or memory.
- Audit reads and rotations. OWASP recommends recording the requesting identity,
  target secret, approval and outcome.
- Revoke immediately on suspected exposure; rotation without revocation leaves
  the old credential valid.

## Performance

- Parse and validate once; do not re-read files on every request.
- Fetch secrets during startup, not in a hot path. If a short-lived token must be
  refreshed, cache it until near expiry and refresh with a single-flight lock.
- A secret-manager outage should fail startup or use a bounded cached credential,
  not add an unbounded timeout to every request.
- Hot reload should not block request handling. Build and validate the candidate
  off-thread, then swap a pointer under a short lock.
- Watch file descriptors and memory during repeated reloads; a leaked watcher or
  connection pool is a slow failure.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Works locally, fails in package | Reads config relative to the working directory | Use the platform user-config directory |
| Setting changes but app ignores it | Cached value or wrong precedence | Expose the effective source; reload or restart explicitly |
| Secret appears in logs | Error formatter prints the config object | Redact by key at the logger; test it |
| Old password still works after rotation | Old credential not revoked or connection pool reused | Dual-credential window, then revoke and recycle pools |
| App starts with empty token | Missing secret treated as empty string | Fail closed on unresolved required secrets |
| Newer config truncated | No schema-version check | Read-only mode or clear refusal |
| Reload leaves mixed state | Fields applied one at a time | Validate candidate and swap atomically |
| Feature flag becomes permanent | No owner or expiry | Flag registry with removal task |

## Verification

A configuration change is ready when the following are demonstrated:

1. The schema parser accepts a known-good file and rejects missing, malformed and
   unknown-version inputs with safe messages.
2. The precedence matrix passes for every source combination the product
   supports.
3. The packaged application reads from the documented per-user locations, and
   the file mode is no broader than the platform requires.
4. A secret reference resolves without printing the value; an unavailable
   provider fails closed.
5. A rotation test proves the new credential works, the old one is revoked after
   the overlap, and running processes reconnect or restart.
6. A log-redaction test proves a deliberately injected secret does not reach the
   log sink.

Record which platform and secret backend were actually tested. A unit test with
a fake provider does not prove the OS keyring, Kubernetes mount or cloud secret
manager works in the packaged application.

## Sources

- The Twelve-Factor App, *III. Config*: <https://12factor.net/config>
- OWASP Cheat Sheet Series, *Secrets Management*: <https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html>
- Microsoft Learn, *Configuration in .NET*: <https://learn.microsoft.com/en-us/dotnet/core/extensions/configuration>
- XDG Base Directory Specification: <https://specifications.freedesktop.org/basedir-spec/latest/>
- NIST, *SP 800-57 Part 1 Rev. 5, Recommendation for Key Management*: <https://csrc.nist.gov/pubs/sp/800/57/pt1/r5/final>

## Related

- `references/application-types/desktop/advanced-desktop.md` — settings UI,
  schema migration, keyring use and desktop packaging.
- `references/application-types/web/advanced-web.md` — server environment,
  deployment configuration and secret boundaries in the request path.
- `references/engineering/deployment/packaging-and-updates.md` — release
  channels, update signing and rollout configuration.
- `references/engineering/security/application-security.md` — threat modelling,
  input validation, auth and secure defaults.
