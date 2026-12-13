---
title: "Security engineering at architecture depth"
topic: "engineering/security/advanced-security"
scope: "How to turn a threat model into architecture, authentication, authorization, supply-chain and update controls, and how to review a change before it ships"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://owasp.org/www-project-application-security-verification-standard/
  - https://cheatsheetseries.owasp.org/
  - https://theupdateframework.io/
  - https://slsa.dev/
  - https://www.cisa.gov/sbom
  - https://www.rfc-editor.org/rfc/rfc8446
  - https://learn.microsoft.com/en-us/windows/win32/secauthz/appcontainer-isolation
  - https://www.kernel.org/doc/html/latest/userspace-api/seccomp_filter.html
related:
  - references/engineering/networking/advanced-networking.md
  - references/engineering/security/quality-security.md
  - references/engineering/testing/testing.md
  - references/engineering/deployment/packaging-and-updates.md
---

# Advanced security engineering

Security is not a checklist applied at the end; it is the set of decisions that
determine what an attacker can reach after one control fails. This page works
from threat model to architecture, then through the controls that carry most of
the risk in real applications: identity, authorization, secrets, IPC, input
handling, dependencies, signing, sandboxing and updates.

It is defensive guidance for systems you own or are authorized to test. The
introductory checklist is `references/engineering/security/quality-security.md`; this page explains
how to make the controls hold together, and how to review a change before it
creates a new path through them.

## Contents

[When to use](#when-to-use-this-page) · [Threat modelling](#threat-modelling) · [Worked model](#a-worked-threat-model) · [Architecture](#from-threats-to-architecture) · [Authentication](#authentication) · [Authorization](#authorization) · [Sessions](#sessions-and-csrf) · [Secrets](#secrets) · [Cryptography](#cryptography-and-keys) · [IPC](#secure-ipc) · [Input and output](#input-and-output) · [Memory safety](#memory-safety) · [Supply chain](#supply-chain) · [Signing and updates](#signing-and-updates) · [Sandboxing](#sandboxing-and-privilege-separation) · [Secure storage](#secure-storage) · [Logging](#logging-and-privacy) · [Vulnerabilities](#vulnerability-management) · [Testing](#security-testing) · [Review](#pre-change-review) · [Checklist](#secure-by-default-checklist) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

A threat model is useful only if it changes a design decision. The review
questions near the end are the minimum gate before a risky change.

## When to use this page

- Designing a new service, desktop app, installer, plugin host or update path.
- A change touches authentication, authorization, secrets, crypto, files,
  subprocesses, IPC or dependency resolution.
- You are reviewing someone else's change and need to know what to look for.
- A vulnerability report or dependency advisory needs triage.
- You need to explain why a control exists, not just add it.

Read `references/engineering/networking/advanced-networking.md` for transport behaviour and
`references/engineering/security/quality-security.md` for the per-class checklist.

## Threat modelling

A threat model is a short, falsifiable description of what you are protecting
and from whom. It is useful only if it changes a design decision.

1. **Assets.** Credentials, session tokens, keys, personal data, payment data,
   business records, availability, integrity of audit logs, user trust.
2. **Actors and capabilities.** Anonymous internet, authenticated user, another
   tenant, administrator, insider, local process, stolen laptop, compromised
   dependency, malicious plugin, physical access.
3. **Entry points.** Routes, CLI arguments, files, archives, deep links, IPC,
   environment variables, database rows, model output, webhooks.
4. **Trust boundaries.** Where data or authority crosses from a less trusted
   domain to a more trusted one. Draw them; most mistakes happen at a boundary
   nobody named.
5. **Abuse cases.** For each actor and asset, the shortest path to harm. Rank by
   impact and likelihood, not by novelty.

STRIDE is a completeness prompt, not a methodology: Spoofing, Tampering,
Repudiation, Information disclosure, Denial of service, Elevation of privilege.
For each element crossing a boundary, ask which of the six applies and what
control makes the abuse case fail.

## A worked threat model

A desktop note application with an optional sync service. The example is small
enough to finish and realistic enough to expose the usual mistakes.

| Asset | Where it lives | Why it matters |
| --- | --- | --- |
| Note content | Local database, sync payloads, server storage | Private user data |
| Session token | OS keychain, memory | Grants access to all notes |
| Sync signing key | Server KMS | Integrity of every client update |
| Update channel | CDN + manifest | Code execution on every client |

| Boundary | From | To | Data crossing |
| --- | --- | --- | --- |
| B1 | Internet | Sync API | Credentials, notes, pagination cursors |
| B2 | Sync API | Database | Tenant-scoped rows |
| B3 | Update CDN | Client updater | Manifest, binary, signature |
| B4 | Note file/import | Parser | Untrusted structured data |
| B5 | Plugin/extension | Host process | Commands, file paths, network requests |

| Threat | STRIDE | Abuse case | Control that must exist |
| --- | --- | --- | --- |
| Token theft | Spoofing | Malware reads a plaintext token from disk | OS keychain, short-lived tokens, device revocation |
| Cross-tenant read | Information disclosure | Change `note_id` in a request | Tenant scope in the query, authorization on every object |
| Note tampering in transit | Tampering | Proxy modifies sync payload | TLS verification, server-side authorization, signatures where needed |
| Forged update | Tampering / elevation | Compromised CDN serves a malicious binary | Signed manifest with threshold keys, version monotonicity |
| Import bomb | Denial of service | Archive expands to gigabytes | Size, entry-count and decompression-ratio limits |
| Plugin escape | Elevation | Plugin reads arbitrary files | Capability-scoped API, separate process, sandbox |
| Log leak | Information disclosure | Note text written to crash logs | Structured logging with redaction and retention |

The model is done when each row has an owner, a control and a test. A row with
"use encryption" and no key owner is not a control.

## From threats to architecture

| Principle | Architectural expression | What it prevents |
| --- | --- | --- |
| Least privilege | Each process, token and role has only the permissions it needs | One compromised component owning everything |
| Complete mediation | Every access goes through one policy decision point | Bypass paths around checks |
| Secure defaults | New resources are private, new listeners are loopback, new tokens are short-lived | Accidental exposure |
| Fail closed | A failed policy, signature or parse denies access | Errors becoming authorization bypasses |
| Defence in depth | Validation at the edge and again at the effect boundary | A single missed check |
| Blast-radius reduction | Separate tenants, processes, keys and networks | One bug becoming a full breach |
| Minimise attack surface | Fewer endpoints, parsers, ports, dependencies and privileges | Exploitable code that did not need to exist |
| Separate policy from mechanism | Authorization service or policy file, not scattered `if` statements | Inconsistent rules |
| Assume breach | Audit, anomaly detection, rotation, segmentation | Silent persistence |

**Zero trust is a boundary statement, not a product.** It means no network
location is implicitly trusted: authenticate and authorize every request, even
inside the cluster. It does not mean every request needs a new handshake; it
means identity and policy travel with the request.

## Authentication

Authentication establishes who is acting. It is separate from authorization,
which decides what they may do.

**Passwords.** Store Argon2id (preferred), scrypt or bcrypt with a per-user salt
and a calibrated cost: roughly 100–500 ms per verification on the deployment
hardware, within the memory budget for concurrent logins. Record the parameters
with the hash so they can be upgraded on next login. Never use a fast hash;
enforce a minimum length, check breached-password lists, rate-limit attempts and
return a uniform response for unknown user and wrong password.

**MFA and passkeys.** TOTP is a shared secret with a time window; protect the
seed like a password. WebAuthn/passkeys bind a credential to an origin and rely
on a hardware or platform authenticator; verify the challenge, origin, RP ID and
user-verification policy, and decide deliberately whether attestation is
required. Recovery codes are credentials: hash them at rest and invalidate them
after use.

**OIDC and OAuth 2.0.** Use authorization code with PKCE for browser and native
clients. Validate `state` and `nonce`, require exact redirect-URI matching, and
exchange the code at the token endpoint over TLS. Do not use the implicit flow.
For service-to-service, prefer short-lived client credentials or workload
identity over static keys. A device-code flow is appropriate for constrained
devices but needs user-code phishing defences.

**Sessions versus tokens.** A server-side session can be revoked immediately and
keeps credentials off the client; it needs shared session storage. A signed
token scales without a lookup but cannot be revoked before expiry unless you
maintain a denylist or use short lifetimes with refresh rotation. A JWT is
signed, not encrypted: never put secrets in the claims. Validate the signature
against the issuer's published keys, then `iss`, `aud`, `exp`, `nbf` and the
expected algorithm; never let the token choose its own algorithm.

## Authorization

Authorization is the highest-yield place to look for real vulnerabilities,
because it is business logic rather than a library call.

| Model | Decision inputs | Fits | Watch |
| --- | --- | --- | --- |
| RBAC | Role assignments | Coarse organisational roles | Role explosion, stale grants |
| ABAC | Attributes of subject, resource, action, context | Policy with conditions (tenant, time, classification) | Attribute trust and freshness |
| ReBAC | Relationships in a graph | Sharing, teams, nested folders | Graph traversal cost, cycle handling |
| Policy engine | External policy (OPA, Cedar-style) | Many services, auditable rules | Policy deployment and testing |

Rules that hold across models:

- Deny by default; require an explicit allow for every route and object.
- Enforce at a policy enforcement point on the server, close to the data. A
  check in the UI is a usability feature, not a control.
- Scope the query by tenant/owner in SQL, not after loading. Loading another
  tenant's row and then discarding it still leaks timing and existence.
- Do not trust client-supplied roles, prices, ids, flags or tenant ids. Derive
  them from the authenticated principal and server state.
- Treat read, export, search, count and metadata endpoints as authorization
  surfaces, and test horizontal, vertical and cross-tenant access through
  pagination and bulk endpoints.
- Log authorization decisions for sensitive actions, with the policy version.

```sql
-- The tenant predicate belongs in the query, not in a post-fetch filter.
SELECT id, title, updated_at
FROM notes
WHERE tenant_id = $1 AND id = $2 AND deleted_at IS NULL;
```

If the query returns no row, return 404 rather than 403 when existence itself is
sensitive. Be consistent: the same policy must apply to list, detail, update,
delete and export.

## Sessions and CSRF

- Generate session identifiers with a CSPRNG, at least 128 bits, and store only
  a hash server-side if the store is shared.
- Cookies: `HttpOnly`, `Secure`, `SameSite=Lax` or `Strict` by default, `Path`
  as narrow as possible, and `__Host-` prefix where the deployment allows it.
- Rotate the session on login, privilege change and password change; invalidate
  all sessions on logout and on credential compromise.
- Set absolute and idle timeouts. A session that lives forever is a stolen
  laptop with permanent access.
- CSRF: `SameSite` helps but is not sufficient for all flows. For cookie-based
  writes, require a per-session anti-CSRF token or verify `Origin`/`Referer`
  against an allowlist. CORS is a browser read policy, not authorization.
- Do not put tokens in URLs, query strings, referrers or logs.
- Logout must revoke server-side state, not only clear the cookie.

## Secrets

Classify secrets by blast radius: signing keys, database credentials, third-party
API keys, per-user tokens, encryption keys. They need different storage and
rotation.

- Keep secrets in a secret manager, OS keychain or KMS; inject at runtime.
- Never commit them, bake them into images, put them in frontend bundles or
  mobile binaries, or print them in CI logs.
- Use short-lived credentials and workload identity where the platform supports
  it; static long-lived keys are a last resort.
- Rotate on a schedule and immediately on suspicion. Rotation must be rehearsed;
  an untested rotation is an outage plan.
- Separate secrets by environment and purpose. A staging key must not open
  production data.
- Redact secrets in logs, crash reports, telemetry and error messages.
- Scan the repository and its history for accidental commits; a deleted line
  remains in history and in forks.

## Cryptography and keys

- Use vetted libraries and platform APIs. Do not design a cipher, a protocol or
  a custom KDF.
- Symmetric encryption: AES-GCM or ChaCha20-Poly1305 (AEAD). Never ECB. Never
  reuse a nonce with the same key; prefer a library that generates nonces.
- Hashing: SHA-256/512 for integrity, Argon2id/scrypt/bcrypt for passwords,
  HKDF for deriving subkeys from a high-entropy secret.
- Randomness: the OS CSPRNG (`getrandom`, `/dev/urandom`, `BCryptGenRandom`,
  `SecRandomCopyBytes`). Never a seeded general-purpose PRNG.
- TLS: verify certificates and hostnames; do not disable verification to make a
  test pass. Pin public keys only with a rotation and backup plan.
- Compare MACs and tokens in constant time where timing is observable.
- Key management: separate keys by purpose and environment, store them in an
  HSM/KMS/keychain, define rotation and destruction, and record who can use
  them. Encryption without a key-ownership story is obfuscation.
- Plan for cryptographic migration. Store an algorithm identifier with ciphertext
  so re-encryption is possible, and keep a documented path to post-quantum
  hybrids where the library supports them; verify current library support rather
  than assuming a suite name.

## Secure IPC

Local IPC often bypasses the network security model and is forgotten in reviews.

- **Unix domain sockets**: set filesystem permissions on the socket, verify peer
  credentials (`SO_PEERCRED` on Linux, `getpeereid` on BSD/macOS), and validate
  every message. A socket in a world-writable directory is an open door.
- **Windows named pipes**: set a security descriptor that limits who can create
  and connect; do not rely on the default DACL. Validate the client's token when
  impersonation is used, and never impersonate without dropping privileges
  afterwards.
- **D-Bus**: ship a policy file that allows only the intended sender, interface
  and method. A session bus service that exposes privileged methods to every
  session process is a local privilege-escalation path.
- **Localhost HTTP**: bind to loopback, require an unguessable token or origin
  check, and defend against DNS rebinding by validating the `Host` header. A
  local API with no auth is reachable by any process and often by a browser.
- **Browser extensions**: use the minimum host permissions, validate messages
  from content scripts, and never `eval` data from the page. Native messaging
  hosts must validate the extension origin.
- **Plugin and script boundaries**: treat plugin input as untrusted, define a
  capability API, and isolate the plugin process or interpreter. See
  `references/engineering/advanced/index.md` for the plugin route.

## Input and output

Validation belongs at the boundary where data becomes trusted; encoding belongs
at the boundary where data becomes a different grammar.

| Class | Wrong | Right |
| --- | --- | --- |
| SQL | String-built query | Bound parameters |
| Command | Shell string with user data | Argument vector, no shell |
| Path | `root + user_path` | Resolve, canonicalise, verify prefix, reject symlinks as needed |
| HTML | Raw interpolation | Context-aware escaping or a templating engine with autoescape |
| HTML attribute/URL | Unvalidated `javascript:` URL | Scheme allowlist and attribute encoding |
| JSON/deserialisation | Untrusted object graph | Schema validation, data-only types, size limits |
| Template | User input as template source | User input as context data |
| Log | Raw newlines and secrets | Structured fields, control-character stripping, redaction |
| SSRF | Fetch any user URL | Scheme allowlist, DNS/IP deny list, no blind redirects |
| Archive | Extract all entries | Reject traversal, symlinks, absolute paths, bombs |

Rules:

- Allowlist shape, type, length, range and encoding; reject rather than coerce.
- Enforce body, header, nesting, array and decompression limits before parsing.
- Canonicalise paths and Unicode before comparison. On Windows account for
  case-insensitivity, alternate data streams, junctions and UNC paths.
- Set a Content Security Policy with nonces or hashes for scripts; avoid
  `unsafe-inline`. Serve user uploads from a separate origin or with
  `Content-Disposition: attachment` and a strict content type.
- Escape for the exact context (HTML text, attribute, JavaScript, CSS, URL), not
  a generic "sanitise" pass.
- Return generic errors to clients and keep details in correlated server logs.

## Memory safety

Memory-unsafe languages remain a major source of exploitable defects. The goal
is not only to write careful code but to make classes of defect impossible or
detectable.

- Prefer memory-safe languages for new parsing, networking and file-handling
  code where the ecosystem allows it.
- In C and C++, use bounds-checked containers, `std::span`, RAII and explicit
  ownership; compile with warnings-as-errors, stack protector, `_FORTIFY_SOURCE`,
  RELRO and CFI where the toolchain supports them.
- In Rust, keep `unsafe` blocks small, document their invariants, run Miri on
  tests, and deny unsafe code in crates that do not need it.
- Fuzz parsers and protocol decoders with ASan/UBSan; a parser without a fuzz
  target is an untested attack surface.
- Treat integer overflow, signedness and allocation-size multiplication as
  security bugs, not style issues.
- Use OS mitigations (ASLR, DEP, CFG/CET, seccomp) as defence in depth, not as a
  substitute for correct code.

## Supply chain

Your dependency graph is code you ship and an attack path you inherit.

- Commit lockfiles and install from them in CI. A build that resolves fresh
  versions is not the build you tested.
- Review new dependencies: maintainer history, release cadence, licence,
  transitive weight, native code, install scripts and build-time network access.
  Prefer fewer dependencies; a small utility can carry a large tree.
- Run vulnerability audits (`cargo audit`, `npm audit`, `pip-audit`,
  `govulncheck`, `dotnet list package --vulnerable`) and triage reachability.
- Generate an SBOM (CycloneDX or SPDX) per release and keep it with the artifact.
- Verify provenance where available (SLSA-style attestations) and prefer
  reproducible or hermetic builds.
- Defend against dependency confusion and typosquatting: scope internal
  packages, pin the registry, verify names and ownership, and use a private
  proxy with allowlists.
- Pin CI actions by commit SHA, restrict who can change workflows, and use
  environment protection and OIDC instead of long-lived cloud keys.
- Treat build scripts and post-install hooks as code execution. Disable them
  where the ecosystem allows, or run the build in an isolated environment.
- A dependency compromise is an incident: rotate credentials the build could
  reach, rebuild from a known-good lockfile, and audit published artifacts.

## Signing and updates

An updater is a remote code execution channel by design. It needs the strongest
controls in the product.

- Sign artifacts and metadata; verify before executing. On Windows use
  Authenticode with timestamping; on Linux sign packages and repository
  metadata; on macOS use codesign and notarisation.
- Use a update framework with separate roles (root, targets, snapshot,
  timestamp), threshold signatures and expiry, rather than one signing key for
  everything. TUF-style metadata provides rollback, freeze and mix-and-match
  protection.
- Enforce version monotonicity to prevent downgrade attacks, and keep a local
  record of the highest version seen.
- Stage rollouts by cohort, with telemetry, a kill switch and a rollback path.
  A bad update at 100% is an outage; at 1% it is a signal.
- Protect signing keys in an HSM or hardware token, require multiple people for
  release signing, and have a key-compromise procedure.
- Never update from a mutable URL without integrity verification, and never
  disable signature checks for "enterprise convenience".
- Verify the update path end to end, including a failed signature, a replayed
  older manifest and an interrupted download.

## Sandboxing and privilege separation

| Platform | Mechanisms | Use for |
| --- | --- | --- |
| Linux | seccomp-bpf, namespaces, capabilities, `no_new_privs`, Landlock, SELinux/AppArmor, systemd sandboxing | Untrusted parsers, plugins, network-facing services |
| Windows | AppContainer, restricted tokens, job objects, integrity levels, Arbitrary Code Guard, Child Process | Renderers, plugins, document converters |
| macOS | App Sandbox entitlements, hardened runtime, TCC, XPC services | App Store apps, helper services |
| Android | App sandbox, permissions, scoped storage, Keystore, network security config | Mobile clients |
| iOS | App sandbox, entitlements, Keychain, data protection classes | Mobile clients |
| Cross-platform desktop | Flatpak/Snap portals, separate helper process, WASM plugin runtime | Sandboxed desktop apps and plugins |

Rules:

- Split privileged and unprivileged work into separate processes. The privileged
  process should parse as little untrusted data as possible.
- Drop capabilities and privileges immediately after startup; never run a
  network-facing service as root.
- Give the sandbox the minimum filesystem, network and device access. Use portals
  and brokered APIs instead of broad paths.
- Treat a sandbox as one layer: validate inside it too, and assume an escape is
  possible when designing blast radius.
- Log and alert on sandbox denials; they are early signals of misuse or bugs.

## Secure storage

- Linux: Secret Service (GNOME Keyring/KWallet) via libsecret; file permissions
  `0600`; never a plaintext config in the home directory.
- Windows: Credential Manager or DPAPI for user-bound secrets; ACL-protected
  files for machine secrets; never the registry as a secret store.
- macOS: Keychain with an appropriate accessibility class.
- Android: Keystore-backed encryption, not `SharedPreferences` plaintext.
- iOS: Keychain with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` or a
  stricter class for sensitive tokens.
- Databases: encrypt at rest where the threat model includes disk theft, but
  remember that the application can still read the data; field-level encryption
  needs a key hierarchy and rotation plan.

## Logging and privacy

- Logs are a data store with a breach risk. Minimise, redact, restrict and
  expire.
- Never log passwords, tokens, cookies, full card numbers, private keys or
  complete request bodies. Hash or truncate identifiers where correlation is
  enough.
- Use structured logs with a request id and trace id; keep message text stable
  and put variable data in fields.
- Strip control characters to prevent log injection and forged lines.
- Set retention by purpose and jurisdiction; support export and deletion.
- Restrict log access to those who need it, and audit that access.
- Crash reports and telemetry are logs: scrub memory dumps and paths before
  upload.

## Vulnerability management

1. **Identify.** Dependency advisories, fuzzing, SAST/DAST, pen tests, bug
   bounty, user reports, vendor notices.
2. **Triage.** Confirm affected versions and reachability; assign severity by
   impact and exploitability in your deployment, not by the scanner's label.
3. **Contain.** Disable the feature, rotate credentials, block the route, or
   apply a virtual patch.
4. **Fix.** Change the root cause, add a regression test, and backport to
   supported lines.
5. **Verify.** Reproduce the old behaviour against the fix; check the exploit
   path, not only the unit test.
6. **Disclose.** Publish an advisory with affected and fixed versions,
   workarounds and credit, coordinated with the reporter and upstream.
7. **Learn.** Add a guard: lint rule, test, dependency policy, review question.

Keep a security contact, a private reporting channel and a response target. A
vulnerability report that lands in a public issue tracker is already disclosed.

## Security testing

- **Threat-model tests.** One fail-closed test per abuse case: cross-tenant
  read, forged token, replayed webhook, traversal, oversized archive.
- **Authorization matrix.** Every role × resource × action, including anonymous
  and cross-tenant.
- **SAST and DAST.** Run both, triage findings rather than suppressing them, and
  exercise a running instance with authentication and state; scanners miss
  business-logic flaws.
- **Fuzzing and property tests.** Parsers, decoders, protocol handlers, update
  metadata and importers; assert idempotency and access-control invariants.
- **Dependency and secret scanning** on every change and on a schedule.
- **Penetration testing.** Scope it, provide credentials and architecture, track
  remediation. A pen test is a sample, not a certificate.

## Pre-change review

Run this before proposing a major change to an existing project. It is short on
purpose; a review that cannot be finished is not a gate.

1. What new trust boundary does this change create or move?
2. What can an unauthenticated attacker reach after it? An authenticated user?
   Another tenant?
3. Where are the new inputs parsed, and what limits apply before parsing?
4. Which authorization check covers each new read, write, export and search?
5. Does it add a secret, key, token, permission or network listener? Who owns
   rotation and revocation?
6. Does it add a dependency, build script, plugin or native library? What can it
   execute at build or run time?
7. What is logged, and could it contain credentials or personal data?
8. If the change fails, does it fail closed or open?
9. What is the rollback path, and does rollback leave data or permissions in a
   safe state?
10. Which test demonstrates the control, and what would an attacker try first?

If a question has no answer, the design is not ready. Do not compensate with
more validation in one place; fix the boundary.

## Secure-by-default checklist

- [ ] New resources are private and require explicit sharing.
- [ ] New listeners bind loopback unless remote access is the requirement.
- [ ] Tokens and sessions are short-lived, revocable and stored securely.
- [ ] Every object access is authorized server-side and tenant-scoped in the
      query.
- [ ] Inputs have size, type and shape limits before parsing.
- [ ] Output is encoded for its context; CSP is enforced.
- [ ] Secrets are injected, not committed; logs redact them.
- [ ] Dependencies are locked, reviewed and scanned; CI actions are pinned.
- [ ] Updates are signed, version-monotonic and staged.
- [ ] Privileged work runs in a separate, least-privilege process.
- [ ] Errors do not disclose internals; security events are audited.
- [ ] A test covers each new control and its failure path.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Cross-tenant data appears in an export | Authorization applied to detail but not bulk/export | Central policy, tenant predicate in every query |
| Forged JWT accepted | Signature not verified, or algorithm taken from the token | Verify with issuer keys, pin the expected algorithm |
| Update installs an older signed build | No version monotonicity | Record highest version, reject downgrade |
| Plugin reads arbitrary files | Host passes paths without a capability check | Capability API, sandbox, path validation |
| Crash report contains note text | Unscrubbed memory/telemetry | Redaction at capture, retention policy |
| Local API reachable from a website | No `Host`/origin check, no token | Loopback bind, unguessable token, DNS-rebinding defence |
| Secrets in CI logs | `set -x` or verbose client logging | Masking, log-level discipline, rotate |
| Dependency compromise | Unpinned install script or typosquat | Lockfile, allowlist, isolated build, provenance |
| Password database leaked and cracked | Fast hash or reused salt | Argon2id with calibrated cost, rotate on breach |
| Sandbox escape reaches user files | Broad home-directory access | Portal-based file access, least privilege |

## Verification

Security claims need adversarial checks, not only a successful build:

1. Run the authorization matrix against a running instance, including anonymous,
   cross-tenant and lower-role requests.
2. Replay a webhook, an idempotency key and an expired token; confirm rejection
   without duplicate effects.
3. Submit oversized, malformed and traversal inputs to every parser and import
   path; confirm limits and fail-closed behaviour.
4. Verify forged and downgraded update manifests are rejected before execution.
5. Inspect the artifact for secrets, debug symbols, source maps and unexpected
   permissions; confirm logs and crash reports are clean.
6. Confirm CI installs the committed lockfile, an SBOM exists, and the local IPC
   path rejects an unprivileged peer.
7. Review the diff against the pre-change questions and record residual risk.

A control that has not been tested against its abuse case is an assumption. State
which checks ran and which platform could not be tested; a Linux test is not
evidence for Windows ACL behaviour.

## Sources

- OWASP ASVS, https://owasp.org/www-project-application-security-verification-standard/
- OWASP Cheat Sheet Series, https://cheatsheetseries.owasp.org/
- The Update Framework, https://theupdateframework.io/
- SLSA, https://slsa.dev/
- CISA SBOM, https://www.cisa.gov/sbom
- RFC 8446, TLS 1.3, https://www.rfc-editor.org/rfc/rfc8446
- Windows AppContainer isolation, https://learn.microsoft.com/en-us/windows/win32/secauthz/appcontainer-isolation
- Linux seccomp filter, https://www.kernel.org/doc/html/latest/userspace-api/seccomp_filter.html

## Related

- `references/engineering/networking/advanced-networking.md` for TLS, DNS and transport failure.
- `references/engineering/security/quality-security.md` for the per-class application checklist.
- `references/engineering/testing/testing.md` for security regression and fuzz testing.
- `references/engineering/deployment/packaging-and-updates.md` for signed delivery and rollback.
