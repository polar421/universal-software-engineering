---
title: "Security, privacy and quality reference index"
topic: "engineering/security/index"
scope: "Map Phase 15 security material to application, infrastructure, privacy, AI, quality and incident-response tasks"
status: researched
last_verified: 2026-12-07
confidence: high
sources:
  - https://owasp.org/
  - https://csrc.nist.gov/
  - https://slsa.dev/
  - https://modelcontextprotocol.io/
related:
  - references/engineering/security/quality-security.md
  - references/engineering/production/application-security.md
  - references/engineering/production/supply-chain-security.md
  - references/engineering/ai/agentic-ai-systems.md
---

# Security, privacy and quality

This index routes Phase 15 material. It does not replace the deeper existing
pages; it points to the page that owns each question and to the executable labs
where a claim can be checked.

## How to use this material

Start with the task, not with a checklist. Read the page that owns the trust
boundary you are changing, then open the lab whose fixture resembles the failure
you need to reproduce. A page explains a mechanism; a lab records a local run.
Neither substitutes for reading the code and data flow in front of you.

For a change that crosses several boundaries, read in this order:

1. `application-security.md` for identity, session, authorization, input and
   response handling.
2. `infrastructure-and-supply-chain-security.md` for the process, filesystem,
   artifact and dependency boundary that carries the application.
3. `privacy-engineering.md` when personal or secret data enters logs, backups,
   exports or temporary files.
4. `ai-agent-security.md` when a model, retrieved document or tool result can
   influence an action.
5. `software-quality-and-adversarial-testing.md` to choose the test shape that
   would actually catch the defect.
6. `incident-response-and-recovery.md` when the question is what to do after a
   control failed.

## What is execution-backed here

The Phase 15 suite contains 81 named checks over controlled local fixtures. The
HTTP, SQLite, filesystem, process, crypto, MCP and incident steps run against
loopback services and temporary directories; the C path uses Clang libFuzzer with
ASan/UBSan. The evidence is recorded in `evaluations/phase-15/runs/` with a
command, environment, exit status, assertions, source hash and limitation per
check.

The reference pages themselves are documentation. A statement in a page is not
an execution result. Where a page describes an implementation-specific behavior,
it names the lab or source that observed it; general principles are marked as
such.

## Boundaries

- No page here is a production security certification or a guarantee that a
  system is vulnerability-free.
- The local fixtures use synthetic accounts, canaries and data. They do not test
  an external host, a real identity provider, a live registry or a production
  deployment.
- TLS, OIDC, MFA, remote MCP OAuth, hosted CI, independent build hosts and
  multi-tenant isolation are outside the executed set. The labs state those
  limits rather than implying coverage.
- A scanner, SBOM, hash or local signature is evidence about what was checked; it
  is not proof of trustworthiness or independent publisher identity.

## Related material

- Existing security material: `references/engineering/security/quality-security.md`,
  `references/engineering/security/advanced-security.md`, `references/engineering/production/application-security.md`,
  `references/engineering/production/supply-chain-security.md` and
  `references/platforms/linux/linux-first-linux-filesystem-security.md`.
- Agent and MCP material: `references/engineering/ai/agentic-ai-systems.md`.
- Task ledger and reports: `evaluations/phase-15/tasks.json`,
  `reports/phase-15-final-report.md`, `reports/phase-15-evaluation-results.md`.

## Pages

| Question | Page |
| --- | --- |
| Threat model, trust boundaries, authn/authz, sessions, CSRF, injection, uploads, SSRF, errors, rate limits, headers | [application-security.md](application-security.md) |
| Linux path/process confinement, secrets, TLS, containers, builds, dependencies, SBOM, signing, reproducibility, backup protection | [infrastructure-and-supply-chain-security.md](infrastructure-and-supply-chain-security.md) |
| Minimization, classification, PII, logging, retention, export/deletion, backups, diagnostics | [privacy-engineering.md](privacy-engineering.md) |
| Prompt injection, tool permissions, MCP auth, argument validation, approvals, checkpoints, cross-agent trust, budgets | [ai-agent-security.md](ai-agent-security.md) |
| Static/dynamic analysis, fuzzing, property/mutation/differential tests, boundaries, corpora, contracts, reproducible builds, review | [software-quality-and-adversarial-testing.md](software-quality-and-adversarial-testing.md) |
| Detection, evidence, containment, rotation, verified restore, postmortem, regression | [incident-response-and-recovery.md](incident-response-and-recovery.md) |
| Existing broad security checklist and vulnerability handling | [../quality/security.md](quality-security.md) |
| Existing production application security and supply chain | [../production/application-security.md](../production/application-security.md), [../production/supply-chain-security.md](../production/supply-chain-security.md) |
| Existing Linux filesystem/service hardening | [../linux-first/linux-filesystem-security.md](../../platforms/linux/linux-first-linux-filesystem-security.md) |
| Existing agentic AI architecture | [../ai/agentic-ai-systems.md](../ai/agentic-ai-systems.md) |

## Labs and evidence

| Lab | Executable group | What it demonstrates |
| --- | --- | --- |
| `secure-web-application` | `secure-web-application` | SQL injection reproduction/fix, passwords, sessions, CSRF, validation, output encoding, uploads, rate limit, generic errors, audit, dashboard |
| `api-authentication-and-authorization` | `api-authentication-and-authorization` | Opaque tokens, expiry, revocation, RBAC, object-level read/list, validation, errors, CSRF exchange |
| `filesystem-and-process-security` | `filesystem-and-process-security` | Descriptor path confinement, symlinks, temp modes, argv, env, timeout, rlimits, cleanup |
| `secrets-and-privacy-engineering` | `secrets-and-privacy-engineering` | Redaction, structured logs, PII, retention, export/delete, encrypted backup/restore, tamper, checkpoints |
| `software-supply-chain-security` | `software-supply-chain-security` | Pinning, hashes, SBOM, signatures, local provenance, reproducible ZIP, advisories, licenses |
| `ai-agent-and-mcp-security` | `ai-agent-and-mcp-security` | Direct/indirect injection, permissions, schemas, approvals, checkpoints, claims, budgets, real MCP auth |
| `fuzzing-and-adversarial-quality` | `fuzzing-and-adversarial-quality` | libFuzzer+ASan/UBSan, corpus, properties, mutation, five-language differential, boundaries, JS encoding |
| `security-incident-and-recovery` | `security-incident-and-recovery` | Detection, evidence, containment, verified restore, rotation, postmortem, regression |

Run one group:

```bash
python3 evaluations/phase-15/verify/run_suite.py --group=secure-web-application
```

Run all and write evidence:

```bash
python3 evaluations/phase-15/verify/run_suite.py --write
```

Run a lab contract through the repository runner:

```bash
node scripts/run-labs.mjs --filter=filesystem-and-process-security --merge
```

## Evidence classes

- **Executed:** a command ran, with recorded exit status, assertions, environment,
  source hash, evidence path and limitation. See `evaluations/phase-15/runs/checks.json`.
- **Documented:** a reference or lab README explains a concept; it is not counted
  as execution. See the `documented` entries in `evaluations/phase-15/tasks.json`.
- **Static/compiled:** the code was inspected or built, but the runtime behavior
  was not exercised.
- **Local:** the run happened on this Linux host in a temporary fixture. It is
  not hosted CI, a clean-context reviewer, a production environment or an
  external penetration test.
- **Audit:** a separate review of the implementation and evidence. It can find
  gaps but does not make the system certified.

## Non-claims

Phase 15 does **not** claim:

- external penetration testing or a production security certification;
- absence of vulnerabilities in the workbench, application or dependencies;
- that a local RSA key or hash proves an independently trusted publisher;
- clean-context agent execution;
- TLS, secure-cookie, hosted identity-provider or multi-tenant production
  validation;
- Go coverage (the `go` toolchain was unavailable; five other languages were
  executed);
- that a passing suite or a clean fuzz run proves security.

The final report, capability matrix and audit reports record the precise scope
and residual risks.
