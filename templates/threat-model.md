---
title: "Template: threat model and authorization matrix"
topic: "templates/threat-model"
scope: "A STRIDE-oriented threat model with trust boundaries, abuse cases and object-level authorization tests"
status: verified
last_verified: 2026-12-05
confidence: high
sources: []
related:
  - references/engineering/production/application-security.md
  - references/engineering/production/supply-chain-security.md
---

# Threat model and authorization matrix

## System and scope

| Field | Value |
| --- | --- |
| System / version | |
| In scope | |
| Out of scope | |
| Data assets and classification | |
| Actors and trust levels | |
| Owner / date | |

## Data flow and trust boundaries

List each boundary where data or authority changes hands.

| ID | From | To | Data / authority | Authentication | Authorization | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| B1 | Browser | API edge | Session cookie, JSON | | | |
| B2 | API | Database | Queries, tenant ID | | | |
| B3 | API | Object storage | Signed URL | | | |
| B4 | CI | Registry | Build artifact | | | |

## STRIDE worksheet

| Category | Threat | Asset / boundary | Likelihood | Impact | Mitigation | Test |
| --- | --- | --- | :---: | :---: | --- | --- |
| Spoofing | Stolen session or forged token | B1 | | | | |
| Tampering | Client changes tenant or price | B1/B2 | | | | |
| Repudiation | No audit trail for admin action | B2 | | | | |
| Information disclosure | IDOR exposes another user's object | B2/B3 | | | | |
| Denial of service | Unbounded query or upload | B1/B2 | | | | |
| Elevation of privilege | Header or role confusion | B1 | | | | |

## Authorization matrix

Every row is a request that must be tested in both allowed and denied form.

| Principal | Action | Object scope | Allowed? | Enforcement point | Regression test |
| --- | --- | --- | :---: | --- | --- |
| anonymous | read public object | public | yes | route policy | |
| user A | read user B object | other tenant | no | query scoped by subject | |
| user A | update own object | own tenant | yes | handler + query | |
| support | read tenant object | assigned tenant | yes | role + tenant claim | |
| admin | delete tenant | any | yes | privileged route + audit | |

Rules to verify:

- Authentication is not authorization; every object access is scoped by the
  authenticated subject or an explicit membership check.
- Tenant, owner and role come from the server-side session, never a request body,
  query parameter or client header.
- Denials return 403/404 without leaking the object's existence.
- Admin and support paths have separate tests and audit logging.
- The session cookie is HttpOnly, Secure in production, SameSite-appropriate and
  rotated on privilege change.

## Abuse cases and controls

| Abuse case | Control | Verification |
| --- | --- | --- |
| IDOR / BOLA | Object query includes owner/tenant | Two-account integration test |
| Mass assignment | Allow-list fields | Payload with `role`/`tenant_id` rejected |
| Injection | Parameterized query | Payload string stored as data |
| XSS | Contextual output encoding | Script payload rendered inert |
| SSRF | Destination allow-list | Internal metadata address blocked |
| CSRF | SameSite + token/origin check | Cross-origin mutation rejected |
| Secret leak | Env/secret store, scanning | Repository and image scan clean |
| Dependency compromise | Lockfile, SBOM, signing | Signature/provenance verified |

## Outputs

- Ranked risks with owner and due date.
- Tests added for each denied path.
- Residual risks accepted explicitly.
- Link to the SBOM, advisory triage and signing evidence.
