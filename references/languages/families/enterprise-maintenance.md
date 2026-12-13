---
title: "Enterprise and legacy platform maintenance: RPG, PL/I, ABAP, Apex, MUMPS, ABL, PowerBuilder and CFML"
topic: "languages/families/enterprise-maintenance"
scope: "How to maintain, test, integrate and migrate long-lived enterprise applications on IBM i, z/OS, SAP, Salesforce, MUMPS, Progress, PowerBuilder, ColdFusion and Classic ASP"
status: researched
last_verified: 2026-12-05
confidence: medium
sources:
  - https://www.ibm.com/docs/en/i
  - https://www.ibm.com/docs/en/zos
  - https://help.sap.com/docs/abap-cloud
  - https://developer.salesforce.com/docs/atlas.en-us.apexcode.meta/apexcode/
  - https://docs.intersystems.com/
  - https://documentation.progress.com/
  - https://helpx.adobe.com/coldfusion/home.html
related:
  - references/languages/families/legacy-emerging.md
  - references/engineering/databases/databases.md
  - references/engineering/testing/testing.md
---

# Enterprise and legacy platform maintenance

Legacy systems are not failed modern systems. They encode decades of business
rules, regulatory exceptions and operational knowledge, and many still process
payments, claims, inventory and payroll. The engineering problem is usually
change under constraints: an unsupported runtime, a shrinking hiring pool, no
automated tests, and a migration that cannot pause the business.

This page covers the platforms not detailed in
`references/languages/families/legacy-emerging.md` (which owns COBOL, APL/J/K, Forth,
Smalltalk, Delphi and emerging languages). The maintenance method applies to all
of them.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The maintenance model](#the-maintenance-model)
- [IBM i: RPG and CL](#ibm-i-rpg-and-cl)
- [z/OS: PL/I and JCL](#zos-pli-and-jcl)
- [SAP ABAP](#sap-abap)
- [Salesforce Apex](#salesforce-apex)
- [MUMPS and InterSystems IRIS](#mumps-and-intersystems-iris)
- [Visual FoxPro](#visual-foxpro)
- [Progress OpenEdge ABL](#progress-openedge-abl)
- [PowerBuilder](#powerbuilder)
- [ColdFusion and CFML](#coldfusion-and-cfml)
- [Classic ASP](#classic-asp)
- [Modernising without a rewrite](#modernising-without-a-rewrite)
- [Testing and change control](#testing-and-change-control)
- [Security and compliance](#security-and-compliance)
- [Hiring and knowledge transfer](#hiring-and-knowledge-transfer)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A change request lands in an RPG, PL/I, ABAP, Apex, MUMPS, ABL, PowerBuilder,
  CFML or Classic ASP application.
- Planning a migration or integration around a system nobody on the team wrote.
- Auditing an unsupported runtime for security or compliance risk.
- Extracting data or business rules without breaking the production transaction.
- Deciding whether to keep, wrap, rehost or replace.

For COBOL, APL/J/K, Forth and Smalltalk, read
`references/languages/families/legacy-emerging.md`. For relational design and migrations,
read `references/engineering/databases/databases.md`.

## The maintenance model

Legacy work fails when it starts with a rewrite. Start with an inventory:

| Asset | What to capture |
| --- | --- |
| Source | Programs, copybooks/includes, macros, generated code, build scripts |
| Data | Schemas, files, indexes, record layouts, retention, ownership |
| Jobs | Scheduler entries, dependencies, restart points, SLAs |
| Interfaces | Files, queues, APIs, screens, printers, partner feeds |
| Runtime | OS/compiler/database versions, support status, licences |
| Knowledge | Who can explain each business rule; where it is documented |
| Tests | Existing test data, expected outputs, reconciliation reports |

Then establish a safety net before changing behaviour:

1. Characterise current outputs for a representative input set.
2. Put the source and generated artefacts under version control (including
   copybooks, DDS, JCL, ABAP/CDS, metadata).
3. Build a repeatable compile/package step, even if it wraps the vendor IDE.
4. Add a read-only integration seam (database view, API, extract) before
   replacing a write path.
5. Migrate by business capability, behind a routing switch, with reconciliation.

The dangerous migration is a parallel rewrite with no output comparison. The
safe migration is a strangler sequence with measured parity.

## IBM i: RPG and CL

IBM i runs ILE RPG, CL, Db2 for i, DDS and a large operational toolchain. Modern
RPG is free-format; fixed-format code remains common.

```rpgle
**free
ctl-opt dftactgrp(*no) actgrp(*caller);

dcl-s name varchar(40) inz('world');
dsply ('hello ' + name);
return;
```

Compile with `CRTBNDRPG` (or `CRTRPGMOD` + `CRTPGM`) from a CL session; use
`RDi`/VS Code with the IBM i extension for editing. Key practices:

- Keep copybooks and file definitions under version control; they are source,
  not generated noise.
- Use activation groups deliberately; the default can hide resource lifetime
  bugs.
- Prefer SQL/embedded SQL for new data access, but respect existing native I/O
  and record locks.
- Test with job logs, `DSPPGMREF` and a dedicated library; never test in
  production libraries.
- Modernise interfaces through Db2 views, stored procedures, MQ/HTTP APIs or
  IBM i Access, not by exposing 5250 screens as the integration contract.

RPG's fixed-format column rules and indicator variables are a common source of
subtle bugs. Convert to free-format only with tests, not as a cosmetic rewrite.

## z/OS: PL/I and JCL

PL/I is a large, old language with fixed/free source formats, `%INCLUDE`
macros, `DCL` storage attributes and strong ties to z/OS datasets and JCL.
Enterprise PL/I compilers are vendor products; IBM documentation is the source
of truth for compiler options.

Maintenance practices:

- Treat JCL, PROCs, control cards and copybooks as code. A program change that
  ignores JCL dataset attributes can fail in production.
- Use the compiler's listing and `ATTRIBUTES`/`LIST` options to confirm data
  layouts; binary structures shared with COBOL or assembler must match exactly.
- Test with representative record lengths, EBCDIC/ASCII conversion and
  packed-decimal fields.
- Wrap mainframe transactions behind CICS/IMS or MQ interfaces rather than
  screen-scraping where possible.
- Keep change control aligned with the change-management system; z/OS changes
  often require operator and security review.

PL/I's `ON` conditions and storage classes are powerful and easy to misuse.
Do not “clean up” exception handling without characterisation tests.

## SAP ABAP

ABAP runs inside SAP NetWeaver/ABAP Platform and S/4HANA. Modern ABAP includes
ABAP RESTful Application Programming, CDS views, RAP business objects and ABAP
Unit; classic Dynpro, ALV and BAPI code remains widespread.

```abap
REPORT z_hello.
DATA(name) = 'world'.
WRITE: / |hello { name }|.
```

Practices:

- Use `abapGit` to put objects under Git; transport requests alone are not a
  reviewable history.
- Write ABAP Unit tests for pure logic; separate database access behind
  interfaces so tests do not require production data.
- Respect the SAP clean-core strategy: extensions should use released APIs,
  CDS/RAP and side-by-side extensions where the platform supports them.
- Check custom code against `ABAP Test Cockpit` and security checks before
  upgrades.
- Treat HANA-specific SQL and CDS performance as a design concern; test with
  realistic data volumes.
- Never edit production directly; use the transport landscape and change
  management.

ABAP is not “just Java with different syntax”: the runtime, transport system,
authorisation model and upgrade cadence are SAP-specific.

## Salesforce Apex

Apex is a strongly typed, Java-like language running on Salesforce's multitenant
platform. It is governed by limits: CPU time, SOQL queries, DML rows, callouts
and heap size.

```apex
public with sharing class Greeting {
    public static String greet(String name) {
        return 'hello ' + name;
    }
}
```

Practices:

- Design around governor limits; bulkify triggers and avoid SOQL/DML inside
  loops.
- Use `with sharing`/`without sharing` deliberately; do not default blindly.
- Write unit tests with `@isTest`, assertions and `Test.startTest()`/
  `stopTest()`; coverage alone is not correctness.
- Use Salesforce DX, scratch orgs and source tracking; metadata belongs in
  version control.
- Prefer declarative automation where it fits, but document limits and order of
  execution.
- Treat integrations as async where possible; use Platform Events/Queueable
  with retry and idempotency.
- Review security: CRUD/FLS checks, SOQL injection, guest-user exposure.

Apex code cannot be understood without its metadata and org configuration.

## MUMPS and InterSystems IRIS

MUMPS (M) is a procedural language and hierarchical database whose globals are
persistent sparse arrays. It still runs hospital systems (including VistA),
banking and logistics. InterSystems IRIS/Caché and YottaDB are current
implementations.

```mumps
HELLO ; greeting
    WRITE "hello, world",!
    QUIT
```

Practices:

- Understand globals as the data model: subscript order, collation and $ORDER
  traversal are performance-critical.
- Use the vendor's transaction/locking primitives; naked references and
  indirection are powerful but hard to review.
- Keep routines under version control; use the vendor's export/import and
  journaling.
- Test with realistic global sizes; a loop that works on 100 nodes may not work
  on 100 million.
- Wrap the database behind APIs for new consumers; do not let new code depend on
  undocumented global layouts.
- For VistA, respect the package/namespace and patch process; it is a regulated
  ecosystem.

MUMPS code is terse. Maintainability comes from naming, comments and tests, not
from reformatting into another language.

## Visual FoxPro

Visual FoxPro 9 is a Windows-only, 32-bit database/desktop platform. It is
unsupported by Microsoft but still runs line-of-business apps with DBF tables,
forms, reports and COM automation.

Practices:

- Inventory DBF/CDX/FPT files, DBC containers and COM dependencies.
- Run on a supported Windows version only with a documented risk acceptance;
  isolate the machine and back up data.
- Use ODBC/OLE DB for read-only integrations; avoid concurrent writes from new
  systems without understanding DBF locking.
- Migrate data to a modern database first, then rebuild screens/reports; do not
  attempt a line-by-line port of the UI.
- Keep the runtime installer and licence artefacts archived; they are part of the
  build.

Do not introduce new FoxPro code unless the business accepts the support risk.

## Progress OpenEdge ABL

ABL (Advanced Business Language) runs on OpenEdge, typically with a Progress
database or DataServer. It has procedural and object-oriented features, ProDataSets
and AppServer/PASOE deployment.

Practices:

- Put `.p`, `.cls`, `.i` and `.df` schema files under version control.
- Use the `COMPILE`/`XCODE` build and a dedicated test database; never compile
  into production.
- Understand record locks, transactions and `NO-LOCK`/`EXCLUSIVE-LOCK` semantics
  before changing data access.
- Use PASOE/AppServer services for integration; avoid exposing shared-memory
  procedures directly to new clients.
- Test character client and UTF-8 behaviour when integrating with web systems.

ABL's database and language are tightly coupled; a schema change is a code
change.

## PowerBuilder

PowerBuilder (Appeon) is a Windows data-window-centric application platform. The
DataWindow is the core abstraction; the runtime and PFC libraries carry decades
of behaviour.

Practices:

- Version `.pbl`/`.srw`/`.srf`/`.srd` sources and the project/build files.
- Keep the PowerBuilder version and runtime DLLs pinned; upgrade only with a
  tested plan.
- Test DataWindow SQL against representative data and isolation levels.
- Use .NET DataStore/web APIs for integration where supported rather than
  screen automation.
- Replace reports and data extracts before attempting UI migration; the data
  model is the durable asset.

## ColdFusion and CFML

CFML runs on Adobe ColdFusion or Lucee. It mixes HTML with server-side tags and
script; many applications use frameworks such as ColdBox or FW/1.

```cfml
<cfscript>
  name = "world";
  writeOutput("hello " & name);
</cfscript>
```

Practices:

- Patch the runtime promptly; ColdFusion has a history of serious deserialization
  and file-upload vulnerabilities.
- Disable unused features, restrict file uploads and lock down the administrator
  interface.
- Use `cfqueryparam` for every parameter; never interpolate SQL.
- Encode output with `encodeForHTML`/context-appropriate functions.
- Keep `Application.cfc` settings and datasource credentials out of source
  control; use environment-specific configuration.
- Test on the exact Lucee/Adobe version; tag/script behaviour and supported
  functions differ.

## Classic ASP

Classic ASP is IIS-hosted VBScript/JScript with ADO and COM. It is unsupported
as a development platform but still runs many intranet apps.

Practices:

- Inventory `.asp` files, includes, COM components and IIS configuration.
- Move to a supported IIS/Windows combination only with a compatibility test.
- Parameterise ADO queries; avoid string concatenation and `Request` values in
  SQL.
- Enable detailed errors only in development; production errors can leak paths
  and connection strings.
- Put authentication/authorisation in a central include, not per page.
- Migrate read paths to ASP.NET Core or another supported stack behind a reverse
  proxy; retire write paths last.

## Modernising without a rewrite

Use the strangler sequence:

1. **Stabilise** — supported runtime, backups, monitoring, patched dependencies.
2. **Expose** — read-only APIs/views/extracts over the existing data.
3. **Extract** — move reporting and non-critical workflows to the new stack.
4. **Replace** — migrate one business capability with dual-run reconciliation.
5. **Retire** — remove the old path only after audit and rollback windows.

Prefer a modular monolith or service around the legacy system over a distributed
rewrite. Keep the legacy transaction authoritative until parity is proven.

## Testing and change control

- Characterisation tests: fixed inputs, captured outputs, byte-for-byte
  reconciliation where formats matter.
- Data tests: row counts, checksums, referential integrity, decimal rounding,
  date/time zones and EBCDIC/Unicode conversions.
- Interface tests: files, queues, APIs and screen flows, including failure and
  retry.
- Performance tests with production-scale data; legacy batch windows are often
  the real constraint.
- Change control: peer review, promotion path, rollback artefact, post-deploy
  verification.

A migration without reconciliation is a hope with a project plan.

## Security and compliance

Legacy does not mean exempt. Apply the same threat model:

- Patch the runtime and database; if unsupported, isolate and document the risk.
- Parameterise queries; legacy string concatenation is a common injection path.
- Remove default accounts, restrict admin interfaces and rotate credentials.
- Encrypt data in transit; legacy protocols may need a proxy.
- Audit access and retain logs according to regulation.
- Treat vendor end-of-support dates as risk events, not surprises.

## Hiring and knowledge transfer

- Record business rules as executable tests and short ADRs, not only prose.
- Pair the remaining experts with new maintainers; capture why, not only how.
- Keep a runbook for jobs, restarts and data fixes.
- Avoid a bus factor of one; if only one person can deploy, that is the top risk.
- Do not promise a migration timeline that assumes undocumented rules will be
  discovered on schedule.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Change works in test, fails in batch | JCL/dataset/date differences | Rehearse with production-like JCL and data |
| Report totals differ by cents | Decimal/rounding/encoding | Characterise numeric formats; reconcile |
| Integration corrupts data | Concurrent writes/locking | Single writer or explicit locking protocol |
| Upgrade breaks custom code | Unsupported APIs/clean-core violations | ATC/static checks; staged upgrade |
| Security incident on old runtime | Unpatched server, upload/deserialization | Patch/isolate; disable features; review logs |
| Migration stalls | Rewrite scope too large | Capability slices with parity gates |

## Verification

1. Compile/package in a clean environment with the pinned runtime.
2. Run characterisation tests against captured production-like outputs.
3. Reconcile data after migration, including totals and edge records.
4. Test rollback and restart, not only the happy path.
5. Confirm support status and security patches for every runtime component.

This page is researched from vendor documentation; no IBM i, z/OS, SAP,
Salesforce, IRIS, OpenEdge, PowerBuilder or ColdFusion runtime was available on
this host. Commands and object names must be checked against the installed
version.

## Sources

- IBM i and z/OS documentation.
- SAP ABAP Cloud/ABAP documentation.
- Salesforce Apex Developer Guide.
- InterSystems IRIS documentation.
- Progress OpenEdge documentation.
- Appeon PowerBuilder documentation.
- Adobe ColdFusion and Lucee documentation.
- Microsoft Classic ASP/FoxPro archival documentation.

## Related

- `references/languages/families/legacy-emerging.md` for COBOL, APL/J/K, Forth, Smalltalk and Delphi.
- `references/engineering/databases/databases.md` for schema migration and reconciliation.
- `references/engineering/testing/testing.md` for characterisation and regression testing.
