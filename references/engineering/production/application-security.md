---
title: "Production application security: threat models, authorization and abuse-case verification"
topic: "engineering/production/application-security"
scope: "Turn a threat model into executable abuse-case tests, with emphasis on authentication, object-level authorization, sessions, input/output handling, secrets and controlled local security testing"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://owasp.org/www-project-application-security-verification-standard/
  - https://owasp.org/www-project-top-ten/
  - https://cheatsheetseries.owasp.org/
  - https://pages.nist.gov/800-63-4/sp800-63b.html
  - https://csrc.nist.gov/projects/ssdf
  - https://cwe.mitre.org/top25/
  - https://www.rfc-editor.org/rfc/rfc9110
  - https://www.rfc-editor.org/rfc/rfc9700
related:
  - references/engineering/security/advanced-security.md
  - references/engineering/production/supply-chain-security.md
  - references/engineering/security/quality-security.md
  - references/engineering/production/telemetry-stack.md
---

# Production application security

Most application breaches are not exotic cryptography failures. They are a
missing authorization check, a session that never rotates, a parser that trusts
its input, a secret in a log, or a dependency nobody patched. The architecture
controls that prevent these classes are covered in
`references/engineering/security/advanced-security.md`. This page owns the **verification layer**:
how to turn a threat model into tests that fail against a deliberately vulnerable
build and pass against the fixed one.

The distinction matters. A design document that says "authorize every object"
is not evidence that object 42 belonging to tenant B cannot be read by tenant A.
A scanner reporting no findings is not evidence that the abuse case is blocked.
The deliverable here is a reproducible test mapping from threat to control to
observed behavior, plus the operational checks that keep the control from
drifting after release.

This page is defensive guidance for applications you own or are explicitly
authorized to test. Use deliberately vulnerable local fixtures only. Do not send
exploit traffic to a system without written authorization, and do not test
third-party services through a shared account.

## When to use this page

- A service handles authentication, sessions, personal data, payments, files or
  multi-tenant resources.
- A new route, bulk endpoint, export, search or admin action is being added.
- A security review produced findings but no regression tests.
- A dependency or framework upgrade changes cookie, CORS, parser or template
  behavior.
- You need to distinguish "security documentation exists" from "the abuse case
  was executed against the application."
- A lab or evaluation claims application-security coverage and you need to
  inspect what was actually tested.

## When not to use this page

- The system is not yet running and the design is still being chosen. Start with
  the threat model and `references/engineering/security/advanced-security.md`; tests come after the
  trust boundaries are named.
- The issue is infrastructure IAM, network policy or host hardening. This page
  covers the application boundary; use the platform security references.
- The task is supply-chain provenance, artifact signing or SBOM verification.
  Use `references/engineering/production/supply-chain-security.md`.
- You are responding to an active breach. Preserve evidence, involve the
  security incident process and legal/privacy owners; a test suite is not an
  incident-response plan.

## Contents

[Threat-to-test](#1-the-threat-to-test-contract) · [Threat model](#2-threat-modelling-that-produces-tests) · [Authentication](#3-authentication-and-session-verification) · [Authorization](#4-authorization-and-object-level-access) · [Authorization matrix](#5-the-authorization-regression-matrix) · [API](#6-secure-api-behavior) · [Input/output](#7-input-validation-and-output-encoding) · [Secrets](#8-secrets-and-secure-configuration) · [Testing](#9-security-testing-layers) · [Remediation](#10-vulnerability-remediation-and-secure-updates) · [Evidence](#11-production-verification-and-evidence) · [Failure cases](#failure-cases) · [Validation](#validation-checklist) · [Sources](#sources)

## Workflow

1. **Draw the data flow.** Browser/client, edge, application, workers, database,
   object store, third-party APIs; mark every trust boundary.
2. **Name assets and actors.** What is worth stealing or changing, and who can
   reach the boundary with what capability?
3. **Write abuse cases.** For each boundary and asset, the shortest path to harm;
   use STRIDE as a completeness prompt.
4. **Map each abuse case to a control and a test.** A row without a test is a
   design intention, not verified behavior.
5. **Build a deliberately vulnerable fixture.** Exploit it locally, record the
   failing behavior, then fix the control and keep both tests.
6. **Run the authorization matrix.** Role × resource × action, including
   anonymous, cross-tenant, bulk, search, export and indirect references.
7. **Verify secrets, sessions, configuration and headers.** Not only the happy
   login path.
8. **Record evidence and residual risk.** Name the command, environment,
   request/response and what was not tested.

## 1. The threat-to-test contract

A security claim needs four parts:

| Part | Example | Evidence |
| --- | --- | --- |
| Threat | Tenant A reads tenant B's invoice | Threat-model row |
| Control | Query scoped by authenticated tenant; 404 on no row | Code location and policy |
| Abuse test | Login as A, request B's invoice ID | Test name and observed status |
| Residual risk | Shared cache key does not include tenant | Explicit limitation |

If the control is "validate input," it is too vague to test. Name the parser,
the accepted grammar, the limits and the failure response. If the test asserts
only that a 403 page contains the word "forbidden," it does not prove the object
was not read, cached or leaked through timing.

A useful test suite has three layers:

1. **Control tests** prove the security function in isolation (password
   verifier, policy decision, canonical path check).
2. **Abuse-case tests** drive the real application through HTTP or the real
   service boundary as an attacker would.
3. **Regression tests** keep the abuse case closed after refactors and dependency
   upgrades.

Unit tests alone are insufficient because authorization bugs often live in the
composition: middleware order, route matching, query construction or response
serialization. Test the assembled application.

## 2. Threat modelling that produces tests

Start with a data-flow diagram, not a spreadsheet. A compact textual diagram is
enough:

```text
[anonymous browser]
      │ HTTPS
      ▼
[edge: TLS, rate limit, authn]
      │ principal + request
      ▼
[application: route → policy → handler]
      │ tenant-scoped query
      ▼
[(database)]        [object store]        [third-party API]
      ▲                    ▲                     ▲
      └──── worker / export / webhook / admin ───┘
```

For each boundary, ask:

- What data or authority crosses it?
- Who can initiate the crossing, and what do they control?
- What happens if the caller lies about identity, tenant, role, object ID,
  content type, size or redirect target?
- What is the worst outcome if the control fails silently?
- Which log, metric or audit event would reveal the failure?

### Worked model: multi-tenant invoice service

| Asset | Boundary | Threat (STRIDE) | Abuse case | Control | Test |
| --- | --- | --- | --- | --- | --- |
| Invoice content | App → DB | Information disclosure | Change `invoice_id` to another tenant's | Tenant predicate in query, 404 | Cross-tenant GET returns 404 |
| Invoice PDF | App → object store | Information disclosure | Guess a signed URL or object key | Short-lived signed URL bound to tenant | Expired/foreign URL denied |
| Session | Browser → edge | Spoofing | Steal cookie via XSS or fixate session | HttpOnly/Secure/SameSite, rotate on login | Cookie flags and ID rotation asserted |
| Admin action | User → app | Elevation | POST admin route with user token | Server-side role check, deny by default | User gets 403; admin succeeds |
| Search | App → DB | Information disclosure | Search returns other tenant's rows | Tenant scope before pagination | Result set contains only own rows |
| Export | App → worker | Information disclosure / DoS | Export job reads all tenants or unbounded rows | Tenant-scoped job, row/time limit | Foreign tenant absent; limit enforced |
| Webhook | Third party → app | Tampering / spoofing | Replay or forge a callback | Signature, timestamp, idempotency key | Forged/replayed callback rejected |
| Upload | Browser → parser | DoS / elevation | Zip bomb, traversal, executable content | Size/ratio limits, path canonicalization, type policy | Malicious archive rejected before extract |

The model is complete enough to test when every high-impact row has a control,
an owner and a test. A row that says "use encryption" without a key owner and a
rotation test is not complete.

### STRIDE prompts

| Letter | Ask | Typical application tests |
| --- | --- | --- |
| Spoofing | Can the caller claim another identity? | Forged/expired token, session fixation, weak reset |
| Tampering | Can data or code be changed in transit/at rest? | Signature bypass, mass assignment, unsigned webhook |
| Repudiation | Can an action be denied later? | Audit event missing actor/object/result |
| Information disclosure | Can data cross a tenant or role boundary? | IDOR, export, search, cache, error message |
| Denial of service | Can one caller exhaust a shared resource? | Unbounded pagination, archive bomb, login cost |
| Elevation of privilege | Can a lower role perform a higher action? | Admin route, role parameter, policy gap |

## 3. Authentication and session verification

Authentication answers "who is acting"; it must be tested separately from
authorization.

### Passwords and credentials

- Store passwords with Argon2id, scrypt or bcrypt, a per-user salt and a
  calibrated cost. Test that the stored value is not the password and that the
  verifier rejects a wrong password.
- Enforce length and breached-password checks; do not impose composition rules
  that push users toward predictable substitutions. NIST SP 800-63B is the
  current guidance to check against.
- Return a uniform response and comparable timing for unknown user and wrong
  password; rate-limit by account and source without creating a trivial
  account-lockout denial of service.
- Reset tokens must be single-use, high-entropy, time-bounded and invalidated
  after use or password change. Test replay and expiry.

### Sessions

| Property | Expected | Test |
| --- | --- | --- |
| Cookie flags | `HttpOnly`, `Secure`, `SameSite=Lax/Strict` | Inspect `Set-Cookie` over HTTPS |
| Session ID | CSPRNG, at least 128 bits | Entropy/length check; no predictable sequence |
| Rotation | New ID on login and privilege change | Compare pre/post-login IDs |
| Logout | Server-side revocation, not only cookie clear | Reuse old cookie; must fail |
| Timeouts | Idle and absolute limits | Advance clock or use short configured TTL |
| Fixation | Attacker-supplied ID not adopted | Set known ID, login, verify replacement |
| CSRF | Token or strict origin check for cookie writes | Cross-origin form request rejected |

A JWT is signed, not encrypted. Validate the signature with the issuer's keys,
then `iss`, `aud`, `exp`, `nbf` and the expected algorithm. Never let the token
choose its own algorithm or trust a `role` claim that the issuer does not own.

For OIDC/OAuth, use authorization code with PKCE, exact redirect matching,
`state` and `nonce`; reject implicit flow and wildcard redirects. Test a
mismatched redirect URI and a replayed authorization code.

## 4. Authorization and object-level access

Authorization is where business logic becomes security. Centralize the decision
and enforce it at the data boundary.

Rules:

1. **Deny by default.** Every route, method and object requires an explicit
   allow.
2. **Derive identity and tenant from the authenticated principal.** Never from a
   request body, query parameter, header or client-supplied role.
3. **Scope the query.** Put `tenant_id`/`owner_id` in the SQL/ORM predicate, not
   in a post-fetch filter. A row loaded then discarded can still leak existence,
   timing and cache state.
4. **Apply the same policy to list, detail, update, delete, search, count,
   export, bulk and metadata endpoints.** IDOR often survives on the endpoint
   nobody tested.
5. **Check the object after resolution.** A policy that only checks "user is
   authenticated" is authentication, not authorization.
6. **Return 404 when existence is sensitive.** Be consistent; a 403 for a foreign
   object confirms it exists.
7. **Log the decision.** Principal, action, object class, result and policy
   version; not the object's sensitive contents.

```python
# Wrong: authorization after loading, and only for the detail route.
invoice = db.get_invoice(invoice_id)
if invoice.tenant_id != principal.tenant_id:
    return 403

# Right: tenant is part of the query, and the same helper is used everywhere.
invoice = db.query(
    "SELECT ... FROM invoices WHERE id = %s AND tenant_id = %s",
    (invoice_id, principal.tenant_id),
)
if invoice is None:
    return 404
```

For relationship-based access, test transitive shares, revoked shares, expired
links and nested resources. For policy engines, test the policy bundle version
and the deny path, not only the allow path.

## 5. The authorization regression matrix

Build a matrix before writing handlers. Every cell is an expected outcome and a
test ID. At minimum include anonymous, two tenants, a lower role, an admin and a
service account.

### Roles and resources

| Principal | Own invoice | Other tenant invoice | Own admin action | Other tenant export | Public health |
| --- | --- | --- | --- | --- | --- |
| Anonymous | 401 | 401 | 401 | 401 | 200 |
| User A | 200 | 404 | 403 | 404 | 200 |
| User B | 200 (own) | 404 | 403 | 404 | 200 |
| Support (read-only) | 200 | 403* | 403 | 403 | 200 |
| Admin | 200 | 200 | 200 | 200 | 200 |
| Service account | scoped only | 404 | 403 | 403 | 200 |

`*` Choose 403 or 404 consistently based on whether existence is sensitive; the
important property is that the body and side effects do not contain foreign
data.

### Actions per resource

| Action | Object check | Collection check | Bulk/export check |
| --- | --- | --- | --- |
| Read | tenant + id | tenant predicate | every row, not only first page |
| Create | tenant from principal | n/a | no client-supplied owner |
| Update | tenant + id + allowed fields | n/a | per-object decision |
| Delete | tenant + id | n/a | per-object decision |
| Search | tenant predicate before query | no cross-tenant counts | export honors same filter |
| Metadata/count | tenant predicate | no existence leak | aggregate cannot reveal foreign rows |

Test negative cases explicitly:

- change the path ID to a foreign object;
- change a body `tenant_id`/`owner_id` to a foreign value;
- add a foreign ID to a bulk request;
- request page 2 of a search with a foreign filter;
- call the export job with a foreign object ID;
- use an old share link after revocation;
- call the admin route with a user token and a forged role header.

A matrix that only tests the UI is incomplete. Use the HTTP API directly, with
real authentication, and assert status, body and side effects (database row,
object-store access, audit event).

## 6. Secure API behavior

| Concern | Control | Abuse test |
| --- | --- | --- |
| Content type | Reject unexpected media types; parse only declared format | Send `text/plain` or mismatched JSON |
| Mass assignment | Allowlist writable fields | Add `role`, `tenant_id`, `is_admin` to update body |
| Pagination | Bounded page size; stable cursor | Request huge `limit` or negative offset |
| Rate limits | Per principal and per costly operation | Burst login/search/export |
| Idempotency | Key scoped to principal and operation | Replay create with same/different body |
| Errors | Stable code, no stack trace or SQL | Trigger validation and server errors |
| CORS | Explicit origins; credentials only when required | Foreign origin preflight and credentialed request |
| HTTP methods | Deny unsupported methods; no state change on GET | GET logout/delete; TRACE/OPTIONS behavior |
| Webhooks | Signature, timestamp, replay window | Forge, replay, tamper body |
| File upload | Size/type/contents limits; separate origin | Polyglot, archive bomb, traversal filename |

CORS is a browser read policy, not authentication. An API that returns data to
any origin with `Access-Control-Allow-Origin: *` and no credentials can still be
read by a malicious page if it relies on network location or a cookie that the
browser attaches. Do not confuse "the browser blocked the read" with "the server
authorized the request."

## 7. Input validation and output encoding

Validate at the boundary where data becomes trusted; encode at the boundary
where data enters a different grammar.

| Class | Wrong | Right | Test |
| --- | --- | --- | --- |
| SQL | String concatenation | Bound parameters | Payload returns no extra rows |
| Command | Shell string | Argument vector, no shell | Metacharacters remain literal |
| Path | `root + user_path` | Resolve, canonicalize, prefix check | `../`, absolute, symlink rejected |
| HTML | Raw interpolation | Context-aware autoescape | `<script>` rendered as text |
| Attribute/URL | Unvalidated scheme | Allowlist `https`, encode | `javascript:` rejected |
| JSON | Untyped object graph | Schema, size/depth limits | Oversized/nested payload rejected |
| Template | User input as template | Input as data | Template syntax not evaluated |
| SSRF | Fetch any URL | Scheme allowlist, DNS/IP deny, no redirects | Metadata/private IP blocked |
| Archive | Extract all | Entry/ratio/size limits, no traversal | Zip bomb/traversal rejected |
| Log | Raw newlines/secrets | Structured fields, redaction | Forged line/secret absent |

Limits must be enforced before parsing: body size, header size, nesting depth,
array length, decompression ratio, entry count and execution time. A parser that
allocates the bomb before checking its size is already vulnerable.

For XSS, escape for the exact context (HTML text, attribute, JavaScript, CSS,
URL). Prefer frameworks with autoescape and a Content Security Policy with
nonces or hashes. Serve user uploads from a separate origin with a safe content
type and `Content-Disposition: attachment` where appropriate.

For SSRF, resolve the hostname, reject private/link-local/loopback/metadata
addresses after resolution, disable or revalidate redirects, and restrict
schemes. A blocklist of hostname strings is bypassable through DNS rebinding and
alternate IP encodings.

## 8. Secrets and secure configuration

Secrets are credentials, keys, tokens and connection strings. Classify by blast
radius and store accordingly.

- Inject at runtime from a secret manager, OS keychain or platform secret store.
- Never commit secrets, bake them into images, put them in frontend bundles, or
  print them in CI logs.
- Use short-lived credentials/workload identity where available; rotate static
  keys on a schedule and immediately on suspicion.
- Separate secrets by environment and purpose; staging must not open production.
- Redact at the producer: authorization headers, cookies, passwords, tokens,
  private keys and sensitive request bodies never enter logs or traces.
- Scan the working tree and history; deleting a line does not remove it from
  history, forks or build caches.
- Test that production startup fails closed when a required secret is missing or
  a development default is used.

Secure configuration checklist:

- debug mode off; detailed errors not returned to clients;
- TLS verified for outbound calls; no `verify=False` in production;
- secure cookie flags and a strong session secret;
- admin/metrics/debug endpoints on an internal interface or authenticated;
- non-root container, read-only filesystem where practical, dropped capabilities;
- dependency lockfile installed; no install scripts from untrusted packages;
- security headers: CSP, `X-Content-Type-Options`, frame ancestors, HSTS where
  appropriate;
- audit logging enabled for authentication, authorization and admin actions.

## 9. Security testing layers

| Layer | What it proves | What it misses | Example |
| --- | --- | --- | --- |
| Unit | The control function behaves | Composition and routing | Password verifier rejects wrong hash |
| Integration/abuse | The assembled app enforces the policy | Production config and scale | User A gets 404 for B's invoice |
| Contract | API shape and error semantics | Business-logic authorization | Schema rejects unknown fields |
| DAST | Running instance exposes common flaws | Authz logic, multi-step flows | Crawler sees missing headers |
| SAST | Code patterns and taint paths | Runtime configuration | Query built by concatenation |
| Dependency/secret scan | Known bad components/credentials | Reachability and novel flaws | Advisory match |
| Pen test | Adversarial sample of real paths | Every path and future change | Tester finds IDOR in export |

A mature suite combines them, but the abuse-case tests are the non-negotiable
core for authorization. Scanners cannot know that invoice 42 belongs to tenant
B.

Use a deliberately vulnerable local application to prove the tests can fail:
run the exploit against the vulnerable mode, record the bad response, then run
the same test against the secure mode and record the denial. A test that passes
against both modes is not testing the control.

## 10. Vulnerability remediation and secure updates

Remediation is a lifecycle:

1. **Intake.** Private channel, advisory, scanner, report or bug bounty.
2. **Triage.** Confirm affected versions and reachability; score impact in this
   deployment, not only the scanner's CVSS.
3. **Contain.** Disable the route/feature, rotate exposed credentials, block the
   exploit path.
4. **Fix.** Change the root cause; add an abuse-case regression test; backport to
   supported lines.
5. **Verify.** Reproduce the old behavior against the fix; test adjacent routes
   and bulk/export paths.
6. **Disclose.** Affected/fixed versions, workaround, credit; coordinate with
   upstream and legal/privacy where required.
7. **Learn.** Add a lint rule, test, dependency policy or review question.

Secure updates are part of application security: verify signed artifacts and
metadata before execution, enforce version monotonicity, stage rollouts and keep
a tested rollback. The signing and provenance details are in
`references/engineering/production/supply-chain-security.md`; do not claim an update is
secure because it uses HTTPS.

## 11. Production verification and evidence

A security report should include:

| Claim | Evidence |
| --- | --- |
| Threat model exists | Asset/boundary/abuse table with owners and tests |
| Authn works | Login, MFA/passkey, reset, lockout, session rotation tests |
| Object authorization works | Cross-tenant matrix with request/response and side effects |
| Session hardened | Cookie flags, fixation, logout, timeout, CSRF tests |
| Input/output safe | Parser limit, injection, XSS, SSRF, traversal tests |
| Secrets handled | Scan result, startup fail-closed test, redacted log assertion |
| Dependency risk known | Lockfile, audit result, SBOM, triage record |
| Fix verified | Exploit fails on fixed build, regression test retained |
| Residual risk | Named untested platforms, flows and threat rows |

Run the abuse tests against a real running instance where possible. A Flask or
Express test client exercises routing and middleware but not the actual TLS
termination, proxy headers, cookie domain or WAF behavior. If those are in the
trust boundary, test them in staging with production-like configuration. Do not
claim production verification from an in-process test client.

## Failure cases

| Failure | Symptom | Root cause | Correction |
| --- | --- | --- | --- |
| Authn confused with authz | Any logged-in user reads any object | Only "is authenticated" checked | Object/tenant policy on every route |
| IDOR on bulk/export | Detail is safe; export leaks | Policy applied per item only on detail | Same scope in every query and job |
| Client-supplied tenant | User changes `tenant_id` in body | Trusting request data for authority | Derive from principal; ignore client owner |
| Session fixation | Attacker's cookie remains valid after login | ID not rotated | Regenerate session on login/privilege change |
| Cookie not HttpOnly | XSS steals session | Missing flag | Set flags and test headers |
| CSRF on cookie write | Cross-site form changes state | No token/origin check | Anti-CSRF token or strict origin validation |
| SQL injection | Input changes query result | Concatenated SQL | Bound parameters, least-privilege DB role |
| Stored XSS | Script executes for other users | Raw HTML interpolation | Contextual escaping, CSP, sanitization |
| SSRF to metadata | Server fetches internal endpoint | Any URL accepted | Scheme/IP allowlist after DNS resolution |
| Secret in logs | Token appears in telemetry | Logging whole request/headers | Redact at producer; test serializer |
| Debug endpoint public | Stack/config exposed | Debug mode or route enabled in prod | Disable, authenticate, network-restrict |
| Scanner-only assurance | No findings, but logic flaw remains | No abuse-case tests | Threat-to-test matrix and manual authz tests |
| Test passes vulnerable build | Regression test never fails | Test asserts only 200/generic page | Assert denial and no side effect |

## Validation checklist

- [ ] Data-flow diagram names every trust boundary and asset.
- [ ] Every high-impact STRIDE row has a control, owner and test.
- [ ] Authentication, reset, MFA/passkey and session rotation are tested.
- [ ] Cookies have HttpOnly/Secure/SameSite; logout revokes server state.
- [ ] Authorization is deny-by-default and tenant-scoped in the query.
- [ ] Cross-tenant matrix covers read, write, delete, search, count, bulk and export.
- [ ] Client-supplied roles/tenant IDs/owner fields are ignored or rejected.
- [ ] CSRF, CORS, SSRF, injection, XSS and parser limits have abuse tests.
- [ ] Secrets are injected, not committed; logs redact them.
- [ ] Secure configuration fails closed when required values are missing.
- [ ] Abuse tests run against a real instance for boundary behavior.
- [ ] Dependency audit, SBOM and remediation record exist where applicable.
- [ ] Regression tests fail on the vulnerable build and pass on the fixed build.
- [ ] Residual risk and untested platforms are stated, not implied away.

## Sources

- OWASP Application Security Verification Standard (ASVS): verifiable
  application security requirements.
  <https://owasp.org/www-project-application-security-verification-standard/>
- OWASP Top 10: broken access control, injection, authentication and related
  risk categories.
  <https://owasp.org/www-project-top-ten/>
- OWASP Cheat Sheet Series: authorization, session, CSRF, SSRF, input validation
  and secrets guidance.
  <https://cheatsheetseries.owasp.org/>
- NIST SP 800-63B: digital identity guidelines, authenticator and password
  requirements.
  <https://pages.nist.gov/800-63-4/sp800-63b.html>
- NIST Secure Software Development Framework (SSDF).
  <https://csrc.nist.gov/projects/ssdf>
- CWE Top 25: most dangerous software weaknesses.
  <https://cwe.mitre.org/top25/>
- RFC 9110, HTTP semantics: methods, status codes and safe/idempotent behavior.
  <https://www.rfc-editor.org/rfc/rfc9110>
- RFC 9700, Best Current Practice for OAuth 2.0 Security.
  <https://www.rfc-editor.org/rfc/rfc9700>
