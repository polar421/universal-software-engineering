---
title: "The project operations center application"
topic: "engineering/project-lifecycle/application-and-security"
scope: "Architecture, persistent schema, API, user interface, validation, Phase 15 security controls, tests, reproducible packaging, installation, backup and restore of the integrated Phase 16 application"
status: verified
last_verified: 2026-12-07
confidence: high
sources: []
related:
  - references/engineering/project-lifecycle/index.md
  - references/engineering/project-lifecycle/autonomous-execution.md
  - references/engineering/project-lifecycle/cicd-engineering.md
  - applications/project-operations-center/README.md
  - evaluations/phase-16/tasks.json
---

# The project operations center application

The integrated application is where the Phase 16 capabilities meet a user. It
is a local Linux service with a persistent SQLite database, a real HTTP API and
a browser interface, built with the Python standard library only.

## Architecture

```text
browser (HTML/CSS/JS)
        |
        | same-origin HTTP, session cookie
        v
server.py  (ThreadingHTTPServer)
  |-- router and static files
  |-- API handlers and validation
  |-- session and CSRF checks
  |-- operations (projects, tasks, evidence, releases, maintenance)
  v
SQLite database (WAL) + evidence directory
```

No web framework, ORM or JavaScript build step is used. That keeps the
installation small and the security surface inspectable, at the cost of writing
routing and validation by hand.

## Data model

| Table | Key content |
| --- | --- |
| `projects` | name, description, objective, status, created_at |
| `requirements` | project, identifier, kind, priority, text, acceptance |
| `tasks` | project, title, status, estimate, dependency count |
| `task_deps` | task → dependency |
| `milestones` | name, exit criteria, status |
| `risks` | likelihood, impact, score, mitigation |
| `checkpoints` | task, state hash, completed, remaining, timestamp |
| `test_runs` | name, command, exit code, output |
| `releases` | version, artifact, sha256, signature, status |
| `maintenance` | package, pinned, latest, severity, licence, status |
| `audit` | actor, action, target, detail, timestamp |

Foreign keys are enabled and `ON DELETE CASCADE` removes dependent rows. The
schema is created at first start and migrated with additive steps. The
application does not share its database with the evaluation workbench.

## API

The API is JSON over HTTP:

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/api/health` | liveness and database check |
| GET | `/api/state` | projects, counts, recent activity |
| POST | `/api/projects` | create a project |
| POST | `/api/projects/{id}/requirements` | add a requirement |
| POST | `/api/projects/{id}/tasks` | add a task with dependencies |
| POST | `/api/projects/{id}/plan` | generate a dependency-aware plan |
| POST | `/api/projects/{id}/checkpoint` | persist a checkpoint |
| POST | `/api/projects/{id}/resume` | reconcile and resume |
| POST | `/api/projects/{id}/test-runs` | record a command result |
| POST | `/api/projects/{id}/risks` | add a risk |
| POST | `/api/projects/{id}/milestones` | add a milestone |
| POST | `/api/projects/{id}/releases` | record and verify an artifact |
| POST | `/api/projects/{id}/maintenance` | record a dependency finding |
| GET | `/api/projects/{id}/audit` | audit history |

Errors are JSON with a stable code and a human message:
`INVALID_JSON`, `VALIDATION_ERROR`, `NOT_FOUND`, `CONFLICT`, `FORBIDDEN`,
`UNSUPPORTED_MEDIA_TYPE`. A failed request does not partially apply.

## Validation

Every write validates:

- content type is JSON (or a form for the session endpoint);
- body size is bounded;
- required fields are present and strings are trimmed;
- lengths and enums are bounded;
- identifiers are positive integers and refer to existing rows;
- dependency graphs are acyclic;
- versions match the semantic-version parser;
- hashes are 64 hex characters;
- a task cannot be marked complete without a test run.

Validation errors name the field. The test suite covers a missing field, a
wrong type, an unknown id, a cycle, an oversized body and a malformed version
(`T16-077`).

## Security controls

Phase 15 controls are applied, not merely referenced:

- **Same-origin**: state-changing requests must carry the session cookie and an
  `Origin`/`Referer` matching the host, or no origin (non-browser client).
- **Sessions**: random 32-byte tokens, `HttpOnly`, `SameSite=Strict`,
  `Secure` when TLS is terminated in front; expiry and logout.
- **CSRF**: the session token is bound to a per-session CSRF token returned by
  `/api/session`; mutations require the header.
- **Authorization**: every project endpoint checks that the session's workspace
  owns the project. The local build has a single operator workspace, so this is
  ownership scoping, not multi-tenant isolation.
- **Input handling**: no SQL string concatenation; bound parameters only.
- **Output**: JSON encoding, no HTML interpolation of user content in the API;
  the UI renders with `textContent`.
- **Headers**: `Content-Security-Policy: default-src 'self'`, `X-Content-Type-
  Options: nosniff`, `Referrer-Policy: no-referrer`, `X-Frame-Options: DENY`.
- **Rate limiting**: per-session write budget with a `429` response.
- **Secret handling**: no secret in the database, logs or responses.
- **Errors**: no stack trace or filesystem path in a response.

`T16-078` exercises the unauthenticated, cross-origin, CSRF-missing, oversized
and traversal cases. It is a local control set, not a certification.

## User interface

One page, three regions:

- a project list and creation form;
- a project workspace with requirements, tasks, milestones, risks and status;
- a right column with checkpoints, test runs, releases, maintenance and audit.

The interface is intentionally plain: semantic HTML, a stylesheet, and a small
script that fetches the API and renders with DOM APIs. It shows the environment
and a "local demo" label so a screenshot cannot be mistaken for a production
system. Destructive actions require a confirmation.

The interface was rendered in the local Chromium preview and its DOM was
inspected during development. The automated test is an HTTP/API test; it does
not drive a browser (`D16-020`). Visual claims are limited to what was seen on
this host.

## Tests

`applications/project-operations-center/run-tests.sh` starts the server on a
test port with a temporary database and runs 44 checks:

- health, state and static assets;
- session and CSRF;
- project, requirement, task and dependency creation;
- cycle rejection and validation failures;
- checkpoint write and resume;
- test-run completion and evidence;
- release hash verification and mismatch rejection;
- maintenance findings;
- audit history;
- authorization, origin and rate-limit failures;
- backup/restore round trip.

The tests use only the standard library and a real HTTP server. The suite runs
in a temporary directory and removes it.

## Reproducible packaging

`package.py` builds a `tar.gz` with sorted entries, fixed mtime and owner,
fixed modes and a `.sha256` sidecar. `T16-081` builds twice and compares the
hashes. The package includes the server, static files, tests, packaging and
backup tools, the workbench and fixtures under `vendor/phase-16`, and the
README. It excludes databases, logs, caches and secrets.

A reproducible package proves the archive construction is deterministic. It
does not prove the source is trusted or that the runtime is reproducible.

## Installation

```bash
python3 package.py
tar -xzf dist/project-operations-center-2.6.0.tar.gz -C /tmp/poc
cd /tmp/poc/project-operations-center-2.6.0
python3 server.py --port 8789 --db /tmp/poc/data.db
curl -fsS http://127.0.0.1:8789/api/health
```

The installer does not require root, a network or a package manager. A real
deployment would add a service unit, a dedicated user, a data directory with
restrictive permissions and a TLS terminator.

## Backup and restore

`tools/backup.py` uses the SQLite online backup API, runs `PRAGMA
integrity_check`, writes a manifest with the database hash and refuses an
archive member with an absolute path or `..`. Restore requires an empty target
directory, verifies the manifest and integrity, and only then moves the
database into place. `T16-084` performs a backup, corrupts the live database,
restores and checks a known project.

Backups must live outside the application directory and be tested. The tool
does not encrypt the backup; protect it with filesystem permissions or an
encrypted volume.

## Operations

- health: `GET /api/health` checks the database with `SELECT 1`;
- logs: one line per request with method, path, status and duration, no body;
- shutdown: `SIGTERM` stops accepting, finishes in-flight requests and closes
  the database;
- data directory: configurable, default `./data`;
- migration: additive and idempotent at startup.

No metrics endpoint, tracing or paging integration is included. The workbench's
observability module demonstrates those concepts separately.

## Limitations

- Single operator, single host, loopback HTTP.
- No TLS termination, OIDC login or multi-tenant isolation.
- No browser automation in the test suite (`D16-020`).
- The workbench is vendored for packaging; it is not a second copy of the
  evaluation evidence.
- No container image or service manager unit.
- Backup is unencrypted and local.
