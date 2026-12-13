---
title: "Application security: trust boundaries, authentication, authorization and safe request handling"
topic: "engineering/security/application-security"
scope: "Threat modelling, identity and session lifecycle, authorization, injection and request handling, uploads, errors, rate limits and secure defaults"
status: researched
last_verified: 2026-12-07
confidence: high
sources:
  - https://owasp.org/www-project-top-ten/
  - https://owasp.org/www-project-application-security-verification-standard/
  - https://cwe.mitre.org/
  - https://cheatsheetseries.owasp.org/
related:
  - references/engineering/security/quality-security.md
  - references/engineering/production/application-security.md
  - references/engineering/security/infrastructure-and-supply-chain-security.md
  - references/engineering/security/privacy-engineering.md
  - labs/secure-web-application/README.md
  - labs/api-authentication-and-authorization/README.md
---

# Application security

Application security is the discipline of keeping a program's behavior inside
the set of behaviors its owner intended, even when an attacker controls the
inputs, the network, a file, a dependency or a model response. It is not a list
of headers to add at the end. It is a set of boundaries with an owner, a
validation rule and a test for the failure case.

This page distinguishes **established principles** (for example: authorize every
object access on the server) from **implementation choices** (for example: this
repository uses PBKDF2-HMAC-SHA256 with 210,000 iterations for a local
single-user exercise). The principles outlive the code. The parameters and
libraries must be checked against the deployed version and threat model.

## 1. Start with assets, actors and boundaries

Write down what must not happen before choosing a control:

- **Assets:** credentials, sessions, personal data, authorization decisions,
  audit records, business records, signing keys, backups.
- **Actors:** anonymous visitor, authenticated user, administrator, operator,
  dependency, build runner, model or agent, attacker.
- **Trust boundaries:** browser to server, server to database, service to
  service, application to filesystem, process to subprocess, application to
  MCP server or model, build to artifact registry.
- **Entry points:** HTTP routes, headers, cookies, uploaded files, URL
  parameters, JSON bodies, environment variables, queue messages, retrieved
  documents, tool results.
- **Exit points:** HTML, JSON, logs, error pages, downloads, audit exports,
  outbound HTTP, subprocess arguments, backups.

A useful threat model names a boundary, the attacker capability at that boundary,
the control, and the evidence that the control works. "Use HTTPS" is not a
complete control; "the session cookie is Secure and HttpOnly, the server rejects
plain HTTP at the proxy, and a test asserts both attributes" is.

### Fail closed

When identity, authorization, parsing or integrity cannot be established, deny
the operation. Do not fall back to a default user, a debug bypass, a wildcard
permission or an unsigned artifact. A permissive fallback is a vulnerability
even when it is convenient for local development; make the development path
explicit and keep it out of production configuration.

## 2. Authentication is not authorization

Authentication answers "who is making this request?" Authorization answers
"may this principal perform this action on this object?" They fail separately.

### Password storage

Established principles:

- Store an adaptive, salted password hash, never plaintext or a fast general
  hash such as SHA-256 alone.
- Use a unique random salt per password and a documented cost parameter.
- Verify in constant time where the library exposes that option.
- Rehash on login when the cost or algorithm changes.
- Apply a minimum length and reject known-breached passwords where a suitable
  local corpus or service exists. Do not impose composition rules that push
  users toward predictable substitutions.
- Rate-limit and monitor authentication attempts without revealing whether an
  account exists.

The Phase 15 fixture uses PBKDF2-HMAC-SHA256 with 210,000 iterations, a random
16-byte salt and a 12-character minimum. That is a deliberate local choice and
not a claim that PBKDF2 is always preferable to Argon2id or scrypt. The suite
asserts that the encoded value does not contain the plaintext, two encodings of
the same password differ, a wrong password fails, and a short password is
rejected. Those assertions test behavior; they do not measure resistance to a
GPU cracking campaign.

### Session lifecycle

A session is a capability. Treat it like a secret:

- Generate an opaque, high-entropy identifier; do not put user attributes or
  roles in a cookie and trust them without a server-side lookup.
- Set `HttpOnly`, `Secure` (under TLS), and an appropriate `SameSite` value.
- Rotate the identifier after login and privilege change; invalidate it on
  logout, password change and administrative revocation.
- Give it an idle and absolute expiry. Check expiry on the server, not only in
  the browser.
- Store session state so that revocation is immediate for the deployment. A
  signed stateless token cannot be un-issued without a revocation list or short
  lifetime.
- Bind cookies to a narrow path and domain; avoid a parent-domain cookie that a
  sibling application can overwrite.

The local application uses a server-side session table with an HMAC-hashed token,
a pre-authentication cookie for CSRF, a ten-minute idle lifetime and explicit
logout. It does not claim TLS, Secure-cookie enforcement, an external identity
provider or distributed session revocation. Those are deployment concerns, not
properties magically supplied by the code.

### API tokens

For machine clients, prefer opaque random tokens stored as hashes, with an
explicit scope, owner, issue time, expiry and revocation state. A JWT is useful
when a verifier cannot reach the issuer, but it changes the revocation problem:
short lifetimes and a revocation service become part of the design. Never put a
long-lived bearer token in a URL, a log or a browser local-storage key when a
server-side session would do.

The Phase 15 API issues `p15t_...` opaque tokens, stores only SHA-256 digests,
supports expiry and immediate revocation, and requires a session plus CSRF token
to mint one. The suite explicitly requests another user's document and expects
`404`, not `403`, to avoid confirming that the object exists.

## 3. Authorization belongs on the server and on every object

Role-based access control is only the first half. A role check on a route does
not prove that the current user owns the object named in the path.

Enforce:

1. **Route permission:** does the principal's role allow this operation?
2. **Object ownership/tenant:** does this row belong to the principal, or to a
   tenant the principal may access?
3. **Field-level permission:** may the principal see or change this field?
4. **State permission:** is the object in a state where this transition is
   legal?

A common defect is an API that checks `role == "user"` but looks up
`/documents/{id}` without `WHERE owner_id = ?`. The test must use two real
accounts, create a resource as A, request it as B, and assert a non-enumerating
failure. A unit test with a mocked repository cannot prove the SQL predicate.

Administrative roles deserve separate scrutiny: an admin endpoint should be
explicitly registered, audited and rate-limited. "Admin" is not a substitute for
object-level checks when administrators can act on tenants or across accounts.

## 4. CSRF, CORS and browser-origin assumptions

Cookies are ambient authority: the browser attaches them to a request even when
the request was initiated by another origin. CSRF defenses work by making the
attacker unable to produce a value the server requires.

- Use a server-side, per-session CSRF token in a hidden form field or a custom
  header for state-changing requests.
- Reject state changes on `GET`/`HEAD`; make them idempotent or read-only.
- Check `Origin`/`Referer` as defense in depth, not as the only control when a
  token is practical.
- Set `SameSite=Lax` or `Strict` appropriately; `SameSite=None` requires
  `Secure` and widens exposure.
- Do not weaken CORS to `*` with credentials. A permissive CORS policy can turn
  a browser into the confused deputy.

The local application requires a CSRF token for form posts and token exchange,
and rejects a valid session without it with `403`. The test proves the server
behavior; it does not drive a real cross-site browser attack.

## 5. Input validation and output encoding are different jobs

Validate input against an explicit allowlist at the boundary:

- Reject unknown fields when the schema is closed.
- Bound body size, string length, array length and numeric range before doing
  expensive work.
- Parse once into a typed representation; do not re-parse or regex-validate the
  same value at several layers with different rules.
- Normalize only where the domain has a canonical form; normalization can hide
  or create ambiguity (Unicode, case, trailing dots, percent encoding).
- Treat file names, URLs, headers, JSON, form fields, CSV and XML as hostile.

Encode output for its destination:

| Destination | Encoding |
| --- | --- |
| HTML text | HTML entity encoding |
| HTML attribute | Attribute encoding, quoted attributes |
| JavaScript string | JavaScript string encoding, not HTML encoding |
| URL component | Percent-encoding with the correct component rules |
| SQL value | Bound parameter, never string interpolation |
| Shell argument | argv array, never a shell string |
| Log field | Structured JSON, then redact sensitive values |

Injection prevention is contextual. `html.escape` is correct for HTML text and
wrong for a SQL identifier or a shell command. Parameterized SQL protects values,
not table or column names; those must be selected from a fixed allowlist.

The local reproduction test runs a deliberately interpolated SQLite query with
`' OR '1'='1` and observes a bypass, then calls the fixed authenticator and
observes `INVALID_CREDENTIALS`. The fixed renderer escapes a stored script tag,
and the test checks both the escaped output and the CSP header.

## 6. Files and uploads

File handling has two separate problems: the *name/path* and the *content*.

Path controls:

- Reject absolute paths, parent components, empty components, alternate
  separators and NUL bytes.
- Do not rely on string filtering alone. Open relative to a directory
  descriptor with `O_NOFOLLOW`, walk each component with `O_DIRECTORY`, and
  verify the resulting descriptor resolves below the canonical root.
- Create new files with `O_CREAT|O_EXCL` and mode `0600`; do not follow a
  pre-existing symlink.
- Store uploads outside the web root under a generated name; keep the original
  name only as metadata, encoded on display.

Content controls:

- Bound the byte count before reading the whole body.
- Check the file type by parsing content, not only by trusting the extension or
  `Content-Type`.
- Treat images, archives and documents as parser attack surfaces; process them
  in a sandbox with resource limits and without network access.
- Never execute uploaded content. If a preview is required, render it in an
  isolated origin or convert it to a safe format.
- Scan for malware only with a maintained engine; a passing scan is not proof of
  safety.

The local upload route accepts only `.txt` and `.png`, limits the body to 64 KiB,
creates a per-owner directory with mode `0700`, writes the file with mode `0600`
and serves a download by id rather than by caller-supplied path. The test sends
`../evil.txt` and `page.html` and expects `400`, then verifies the stored file's
mode and bytes.

## 7. SSRF and outbound requests

Server-side request forgery arises when an application fetches a URL supplied by
a user. Defenses:

- Prefer an allowlist of destinations and schemes.
- Resolve DNS and reject loopback, link-local, private, multicast and
  metadata-service addresses; repeat the check after redirects, and pin the
  resolved address for the connection.
- Disable redirects or revalidate every hop.
- Apply timeouts, response-size limits and a dedicated egress identity.
- Do not forward arbitrary headers, especially `Authorization`, `Cookie` or
  cloud metadata headers.
- Isolate the fetcher from the application's network and credentials.

A blocklist of strings such as `127.0.0.1` is insufficient: decimal, octal,
IPv6-mapped, DNS rebinding and redirect forms exist. Validate the resolved
address and the actual socket destination, not just the URL text.

## 8. Errors, logs and rate limits

Error responses should be useful to the operator and useless to the attacker:

- Return a stable machine code and a short message.
- Do not include stack traces, SQL, file paths, secrets, internal hostnames or
  dependency versions in a client response.
- Log the correlation id and the internal detail on the server, with sensitive
  fields redacted.
- Distinguish authentication failure (`401`), authorization failure (`403`),
  missing object (`404`) and validation failure (`400`) deliberately.
- For object access, returning `404` instead of `403` can avoid confirming
  existence, but document the choice; some APIs need a different disclosure
  policy.

Rate limiting should protect the expensive and sensitive paths first: login,
token issuance, password reset, search, export, upload and admin actions. Key
the limiter by the appropriate identity plus network signal, and use a
distributed store when multiple instances serve the same account. A local
in-process counter protects one process only.

Audit logging is not the same as application logging. Record who did what to
which object, when, from where, with what outcome, and redact secrets and
personal data. Protect the audit trail from modification and make its retention
explicit. A log line that contains a password reset token has turned the log into
a credential store.

## 9. Security headers and browser defaults

Useful defaults for an HTML application:

- `Content-Security-Policy` with a restrictive `default-src`, explicit script
  and style sources, and no unsafe inline/eval unless required and justified.
- `X-Content-Type-Options: nosniff`.
- `Referrer-Policy: no-referrer` or a deliberate stricter policy.
- `X-Frame-Options: DENY` and/or `frame-ancestors 'none'`.
- `Strict-Transport-Security` only after HTTPS is correctly deployed, with a
  considered max-age and includeSubDomains decision.
- `Permissions-Policy` for features the application does not need.
- `Cache-Control: no-store` for authenticated HTML and API responses that carry
  personal data.

Headers are defense in depth, not a substitute for output encoding. A CSP that
allows `unsafe-inline` does not stop a stored XSS payload in an attribute.
Cookies should be `HttpOnly`, `Secure` under TLS and scoped narrowly.

## 10. Secure defaults and configuration

- Bind development servers to loopback, not every interface.
- Generate secrets at runtime from a cryptographic source; never ship a default
  signing key or an empty admin password.
- Make the secure path the default; require an explicit, loud opt-out for a
  local debug mode.
- Validate configuration at startup. Refuse to start with production mode and a
  missing secret, a wildcard CORS origin or a plaintext admin credential.
- Keep secrets out of source, build artifacts, images and client bundles.
- Use separate credentials per environment and rotate them after exposure.

## 11. Review checklist

For a change that crosses a trust boundary, ask:

- What is the asset and who is allowed to reach it?
- Where is the boundary, and which component enforces the rule?
- Is the identity established by a server-side lookup or trusted from input?
- Is every object query scoped to the authenticated principal or tenant?
- Are all values parameterized/encoded for their destination?
- Are sizes, depths, counts and durations bounded before expensive work?
- Can an error, log, metric label or trace leak a secret or personal data?
- Does the test fail against the vulnerable version and pass against the fix?
- What does the test *not* cover (TLS, browser behavior, external services,
  load, a real identity provider)?

## 12. What the Phase 15 local implementation does and does not prove

Run:

```bash
python3 evaluations/phase-15/verify/run_suite.py --group=secure-web-application
python3 evaluations/phase-15/verify/run_suite.py --group=api-authentication-and-authorization
```

The suite executes 22 checks over HTTP and directly exercises authentication,
sessions, CSRF, validation, escaping, uploads, rate limiting, generic errors,
audit redaction, API tokens, expiry, revocation, RBAC, object-level reads and
lists, and CSRF-protected token exchange. It does **not** prove TLS
configuration, Secure-cookie behavior, resistance to a real browser XSS exploit,
distributed rate limiting, production identity federation, malware scanning or
absence of other vulnerabilities. The app binds to loopback and uses synthetic
accounts and data.
