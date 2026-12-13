---
title: "Security engineering: threats, controls and review"
topic: "engineering/security/quality-security"
scope: "How to threat-model, write defensively, protect secrets and dependencies, and review changes for security risk"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://owasp.org/www-project-top-ten/
  - https://owasp.org/www-project-application-security-verification-standard/
  - https://cwe.mitre.org/
  - https://slsa.dev/
  - https://www.cisa.gov/sbom
related:
  - references/application-types/web/backend.md
  - references/engineering/deployment/packaging-and-updates.md
  - references/engineering/testing/testing.md
  - references/platforms/linux/linux.md
---

# Security engineering

Security is a property of the whole system: code, dependencies, build, delivery,
configuration and operations. This page is defensive guidance for systems you
own or are authorized to test. It focuses on the mistakes that are common in
application code and the review habits that catch them early.

## When to use this page

- A change touches authentication, authorization, parsing, files, subprocesses,
  crypto, secrets or updates.
- Designing a new service, API, desktop app or installer.
- Reviewing a dependency or a supply-chain decision.
- Preparing a threat model or a security review.
- Handling a vulnerability report.

Platform-specific controls: `operating-systems/linux.md` (namespaces,
capabilities, LSMs/SELinux/AppArmor) and `operating-systems/windows.md` (ACLs,
tokens, AppContainer, mitigations). Delivery: `delivery/packaging-and-updates.md`.

## Contents

1. Threat modelling
2. Trust boundaries and input
3. Injection classes
4. Authentication
5. Authorization
6. Cryptography
7. Secrets
8. Files, paths and archives
9. Processes, IPC and sandboxing
10. Dependencies and supply chain
11. Updates and code signing
12. Logging, privacy and errors
13. Platform controls
14. Review checklist
15. Vulnerability handling

## 1. Threat modelling

A lightweight model beats a binder of diagrams:

1. **Assets**: credentials, personal data, payment data, keys, availability,
   integrity of records.
2. **Actors**: anonymous internet, authenticated user, admin, insider,
   compromised dependency, local attacker.
3. **Entry points**: HTTP routes, CLI args, file uploads, IPC, URLs, deep links,
   environment variables, database content, model output.
4. **Trust boundaries**: where data crosses from less trusted to more trusted.
5. **Abuse cases**: what an attacker with each capability would try.

STRIDE is a useful checklist: Spoofing, Tampering, Repudiation, Information
disclosure, Denial of service, Elevation of privilege.

Prioritise by impact × likelihood. A theoretical attack requiring physical access
to an unlocked server is lower priority than an unauthenticated endpoint that
returns other users' invoices.

## 2. Trust boundaries and input

Everything crossing a boundary is untrusted until validated:

- Network payloads, headers, query strings, cookies.
- Files, filenames, archive entries, symlinks, MIME metadata.
- Environment variables and configuration files.
- Command-line arguments and IPC messages.
- Database rows written by other components or users.
- Third-party API responses and model output.
- Clipboard, drag-and-drop and deep links.

Validate on the trusted side of the boundary:

- Allowlist expected shape, type, length, range and encoding.
- Reject rather than silently coerce.
- Canonicalise paths before comparison; resolve `..`, symlinks and Unicode
  normalisation.
- Enforce limits (body size, nesting depth, array length, decompression ratio).
- Never rely on client-side validation.

## 3. Injection classes

**SQL/NoSQL**: parameterise. String concatenation is the vulnerability.

```python
# Wrong
cursor.execute(f"SELECT * FROM users WHERE email = '{email}'")
# Right
cursor.execute("SELECT * FROM users WHERE email = %s", (email,))
```

ORM query builders can still be unsafe if raw fragments interpolate input.

**Command injection**: avoid a shell; pass an argument vector.

```rust
// Wrong: shell interprets metacharacters
Command::new("sh").arg("-c").arg(format!("convert {} out.png", user_path));
// Right: no shell
Command::new("convert").arg(user_path).arg("out.png");
```

If a shell is unavoidable, quote for that shell and validate against an
allowlist. Do not concatenate user data into a command string.

**Path traversal**: resolve against a fixed root and verify the result stays
inside it. Reject absolute paths, `..`, NUL bytes and platform separators.
Beware symlinks and Windows short names/UNC paths.

**Template injection**: do not compile user input as a template. Pass data as
context, not as template source.

**Deserialization**: do not deserialize untrusted data into objects with
side-effecting constructors. Prefer data-only formats (JSON) with explicit
schemas; for binary formats, use safe parsers and size limits.

**LDAP/XPath/header/log injection**: same principle — separate code from data,
encode for the target grammar, and strip control characters from logs.

**SSRF**: when fetching a user-supplied URL, restrict schemes, resolve DNS and
block private/link-local/metadata ranges, and do not follow redirects blindly.

## 4. Authentication

- Password storage: Argon2id (preferred), scrypt or bcrypt with per-user salt
  and appropriate cost. Never MD5/SHA-1/SHA-256 alone.
- Enforce a minimum length and check against breached-password lists; do not
  impose composition rules that encourage predictable passwords.
- Rate-limit login, registration and reset. Use a uniform response for unknown
  user vs wrong password.
- Sessions: random ids (≥128 bits), `HttpOnly`, `Secure`, `SameSite`, rotation
  on login and privilege change, server-side revocation.
- MFA: TOTP or WebAuthn/passkeys; recovery codes stored hashed.
- JWTs: verify signature, `iss`, `aud`, `exp`, `nbf`; reject `none`; do not use
  the token's own `alg` to select a key; keep lifetimes short and rotate keys.
- OAuth 2.0 / OpenID Connect (OIDC): authorization code + PKCE, exact redirect URI matching, `state`
  and `nonce`, no tokens in URLs or logs.
- Account recovery is part of authentication; weak reset flows bypass strong
  login.

## 5. Authorization

- Deny by default; require an explicit policy for every route and object.
- Check on the server for every access, including reads and exports.
- Scope queries by owner/tenant in SQL, not after loading.
- Do not trust client-supplied roles, prices, ids or flags.
- Avoid insecure direct object references: use unguessable ids where
  appropriate, but never rely on obscurity instead of a check.
- Separate admin actions and require stronger authentication for them.
- Test horizontal (same role, other user), vertical (lower role) and
  cross-tenant access.

## 6. Cryptography

- Use vetted libraries and platform APIs; do not invent ciphers or protocols.
- Symmetric encryption: AES-GCM or ChaCha20-Poly1305 (AEAD). Never ECB; never
  reuse a nonce with the same key.
- Hashing: SHA-256/512 for integrity, Argon2id/scrypt/bcrypt for passwords,
  HKDF for key derivation.
- Randomness: `getrandom`/`/dev/urandom`/`BCryptGenRandom`/`SecRandomCopyBytes`;
  never `rand()` for security.
- TLS: verify certificates and hostnames; do not disable verification to "make
  it work". Pin only with a rotation plan.
- Compare secrets in constant time where timing matters (`subtle`/`hmac`
  comparison).
- Key management: rotation, separation by purpose, storage in OS keystore/HSM/
  KMS, never in source or images.

## 7. Secrets

- Keep secrets in a secret manager or OS keychain, injected at runtime.
- Never commit `.env`, keys, tokens or certificates; add ignore rules before
  the first commit and scan history if one leaks.
- Never log secrets, Authorization headers, cookies or full request bodies.
- Do not put secrets in frontend bundles, mobile apps or public CI logs;
  anything shipped to a client is public.
- Rotate on exposure; assume a leaked secret is compromised.
- Use short-lived credentials (OIDC federation, instance roles) over static
  keys where possible.

## 8. Files, paths and archives

- Create temp files with secure APIs (`mkstemp`, `tempfile`, `GetTempFileName`),
  not predictable names in shared directories.
- Set restrictive permissions (0600/0700) on files containing sensitive data.
- When extracting archives, reject absolute paths, `..`, symlinks escaping the
  root, and excessive size/entry count (zip bombs).
- Validate uploads by content sniffing, not extension alone; store outside the
  web root and serve with an explicit content type and `Content-Disposition`.
- Avoid TOCTOU races: open once and operate on the descriptor/handle.
- On Windows, handle alternate data streams, junctions and case-insensitivity;
  on Linux, consider mount namespaces and `O_NOFOLLOW`.

## 9. Processes, IPC and sandboxing

- Drop privileges early; use the least privilege that works.
- Linux: capabilities instead of root, seccomp filters, namespaces, AppArmor or
  SELinux profiles, `no_new_privs`.
- Windows: restricted tokens, AppContainer, job objects, integrity levels,
  mitigation policies (ASLR, DEP, CFG, CET where available).
- Desktop sandboxes (Flatpak/Snap/App Store) restrict filesystem, network and
  device access; use portals instead of fighting the sandbox.
- IPC: authenticate peers (SO_PEERCRED, named pipe ACLs, D-Bus policy), validate
  message shape, and do not expose privileged operations to unprivileged
  callers.
- Never pass untrusted data to `eval`, `exec`, dynamic library loading or
  plugin code without isolation.

## 10. Dependencies and supply chain

- Lock dependencies and install from the lockfile in CI (`npm ci`, `cargo
  --locked`, `pip install --require-hashes`, `go mod verify`).
- Review new dependencies: maintainer, release cadence, licence, transitive
  weight, native code, install scripts.
- Run audits (`cargo audit`, `npm audit`, `pip-audit`, `govulncheck`,
  `dotnet list package --vulnerable`) and triage, do not just count.
- Generate an SBOM (CycloneDX or SPDX) and keep it with the release.
- Prefer builds with provenance (SLSA) and verify artifacts where available.
- Watch for typosquatting and dependency confusion: scope internal packages,
  pin registries, and verify package names.
- CI secrets are high-value: restrict who can change workflows, use
  environment protection and OIDC, and pin third-party actions by commit SHA.

## 11. Updates and code signing

- Ship updates over TLS from an authenticated source; verify signatures before
  applying.
- Sign binaries and packages (Authenticode on Windows, GPG/rpm/deb signatures,
  Apple codesign/notarisation). Protect signing keys; use hardware tokens/HSMs.
- Use a staged rollout with a kill switch and a rollback path.
- Never auto-update from a mutable URL without integrity verification.
- Keep an update metadata file signed; verify version monotonicity to prevent
  downgrade attacks.

## 12. Logging, privacy and errors

- Logs are sensitive: no passwords, tokens, full card numbers, or personal data
  beyond what is necessary.
- Return generic errors to clients; keep details in server logs with a
  correlation id.
- Do not expose stack traces, SQL, file paths or framework versions in
  production responses.
- Set retention and access controls; logs are a breach target.
- Honour data deletion and export requirements; know where data is replicated.

## 13. Platform controls

| Platform | Controls to use |
| --- | --- |
| Linux | File permissions/ACLs, capabilities, seccomp, namespaces, LSM, systemd sandboxing (`ProtectSystem`, `PrivateTmp`, `NoNewPrivileges`) |
| Windows | ACLs, integrity levels, UAC, AppContainer, Credential Manager/DPAPI, Code Integrity, Exploit Protection |
| macOS | TCC permissions, sandbox entitlements, hardened runtime, notarisation, Keychain |
| Android | Permissions, scoped storage, keystore, network security config, Play integrity |
| iOS | Keychain, entitlements, App Transport Security, data protection classes |

Use the platform's mechanism instead of reimplementing it.

## 14. Review checklist

- [ ] Every entry point validates input and enforces size limits.
- [ ] Queries are parameterised; no shell interpolation.
- [ ] Authorization checked server-side for every object and action.
- [ ] Sessions/tokens have sensible lifetime, storage and revocation.
- [ ] Secrets are not in code, logs, images or client bundles.
- [ ] Crypto uses vetted primitives and correct modes.
- [ ] File paths are canonicalised and confined; archives are bounded.
- [ ] Errors do not leak internals.
- [ ] Dependencies are locked, audited and reviewed.
- [ ] Update path is signed and rollback is possible.
- [ ] New permissions/capabilities are justified and minimal.
- [ ] A test covers the security-relevant behaviour.

## 15. Vulnerability handling

1. Reproduce and scope the issue; do not speculate publicly.
2. Contain: disable the feature, rotate credentials, block the route.
3. Fix the root cause, add a regression test, and backport if supported.
4. Notify affected users and the maintainer/coordinator as appropriate.
5. Publish an advisory with affected versions, fixed versions and workarounds.
6. Review why the issue was possible and add a guard (lint rule, test, review
   item).

Do not test vulnerabilities against systems you do not own or lack written
authorization to test.

## Sources

- OWASP Top Ten, https://owasp.org/www-project-top-ten/
- OWASP ASVS, https://owasp.org/www-project-application-security-verification-standard/
- MITRE CWE, https://cwe.mitre.org/
- SLSA, https://slsa.dev/
- CISA SBOM, https://www.cisa.gov/sbom

## Related

- `references/application-types/web/backend.md` for application-level auth and validation.
- `references/engineering/deployment/packaging-and-updates.md` for signed delivery.
- `references/engineering/testing/testing.md` for security regression tests.
- `references/platforms/windows/windows.md` for Windows security primitives.
