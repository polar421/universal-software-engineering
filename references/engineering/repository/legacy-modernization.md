---
title: "Legacy modernization: repository-scale, behaviour-preserving change"
topic: "engineering/repository/legacy-modernization"
scope: "How to refactor, remediate and migrate a legacy repository in reversible slices, including dependency breaking, large-refactor sequencing, dual running, cutover and ownership"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://martinfowler.com/bliki/StranglerFigApplication.html
  - https://martinfowler.com/bliki/BranchByAbstraction.html
  - https://martinfowler.com/bliki/ParallelChange.html
  - https://martinfowler.com/bliki/CharacterizationTest.html
  - https://refactoring.com/catalog/
  - https://google.github.io/eng-practices/review/developer/small-cls.html
  - https://www.industriallogic.com/blog/the-mikado-method/
related:
  - references/engineering/architecture/advanced-modernization.md
  - references/engineering/architecture/advanced-architecture.md
  - references/engineering/method/repository-analysis.md
  - references/engineering/testing/testing.md
  - templates/implementation-plan.md
---

# Legacy modernization

Legacy is not "old code". It is code whose behaviour the organisation depends on
but cannot confidently change. A repository becomes legacy when its tests no
longer describe its contract, its original authors have moved on, or a platform
it needs is no longer supported. Age is a symptom; loss of changeability is the
condition.

This page is the repository-scale execution guide. The mechanism catalogue lives
in `references/engineering/architecture/advanced-modernization.md`: seam types, the preservation contract,
framework-specific upgrade notes, language migrations and the M0-M6 milestones.
Read that page for *what* a seam or parity harness is. Read this page when you
must plan the work across a real repository, several teams and a release
calendar, and when "just refactor it" is not an actionable instruction.

## Contents

- [When to use this page](#when-to-use-this-page)
- [When not to use this page](#when-not-to-use-this-page)
- [Definitions that must stay separate](#definitions-that-must-stay-separate)
- [Workflow](#workflow)
- [Decision tables](#decision-tables)
- [Worked example: a legacy billing handler behind an adapter](#worked-example-a-legacy-billing-handler-behind-an-adapter)
- [Large-refactor sequencing example](#large-refactor-sequencing-example)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A framework, runtime or library is end-of-life and must be replaced.
- A business-critical module cannot be changed without fear of silent breakage.
- A large refactor has been proposed, or repeatedly started and abandoned.
- A monolith needs to be split, a UI toolkit replaced, or a library swapped
  without a big-bang rewrite.
- Two implementations must run side by side during a transition.
- A migration needs a rollback story that a release manager will accept.

## When not to use this page

- A local defect with a clear cause: fix it and add a regression test.
- A small, well-tested module with no compatibility surface: ordinary
  refactoring and code review are enough.
- The only motivation is fashion, resume-driven development, or a new language
  with no measured constraint. See the "not worth doing" list in
  `references/engineering/architecture/advanced-modernization.md`.
- The system is small enough to rewrite and its behaviour is fully specified.
  A rewrite can be cheaper than a migration; make that a product decision with a
  parity plan, not an engineering accident.

## Definitions that must stay separate

| Activity | Changes structure | Changes behaviour | Typical proof |
| --- | --- | --- | --- |
| Refactor | Yes | No | Existing tests stay green; diff is mechanical |
| Remediation | Sometimes | Yes, deliberately | New regression test and an owner-approved behaviour change |
| Modernization | Yes | Intended to preserve contract; may add capability | Differential/parity tests plus acceptance tests |
| Migration | Platform or framework changes | Contract preserved | Old and new run side by side; cutover and rollback |
| Rewrite | Everything | Contract renegotiated | Specification, parallel run, staged replacement |

Teams get into trouble by mixing these in one branch. A rename hides a bug fix;
a framework upgrade hides a schema change; a refactor accidentally changes
rounding. Keep one axis of change per commit where practical, and label the
axis in the commit message and pull request.

## Workflow

### 1. Write the decision and the preservation contract

Start with a one-page decision record: what is being replaced, why now, what
stays, what may change, who owns the outcome, and what would make the team stop.
Then fill the preservation contract from `references/engineering/architecture/advanced-modernization.md`
with concrete evidence: captured requests, golden files, supported client
versions, performance envelope and compatibility window.

A contract with no owner is a wish. Name the product owner who can accept a
behaviour change and the engineer who can trigger rollback. If nobody can make
those two decisions, the migration is not ready to start.

### 2. Establish the repository baseline

Before creating a branch, record what "working" means on this machine and in
CI. Use `templates/project-analysis.md` and capture:

- commit, branch, dirty files and generated files;
- build, unit, integration, lint and packaging commands, with current results;
- runtime versions and lockfiles;
- supported platforms and client versions;
- known failures, skipped tests and flaky tests;
- performance and error-rate baselines for the paths being changed.

A migration that starts from a red build cannot distinguish its own breakage
from pre-existing breakage. Fix the build first, or record the failure as an
explicit exclusion with an owner. Do not "fix" a failing test by deleting it.

### 3. Map the dependency and ownership graph

Read the repository as a system, not a folder tree. Identify:

- entry points: HTTP handlers, CLI commands, workers, scheduled jobs, library
  exports;
- modules with high fan-in (changing them affects many callers);
- cycles and hidden coupling through globals, service locators, reflection,
  dynamic imports, database triggers or shared files;
- generated and vendored code that must not be hand-edited;
- data ownership: which module writes each table, file or queue;
- code owners, on-call rotation and release approvers.

Use `references/engineering/method/repository-analysis.md` for the full reconnaissance
procedure. The output here is narrower: the dependency order in which slices can
move and the people who must approve each boundary.

### 4. Build the characterisation harness before the new code

The harness must be able to fail. Write a test that deliberately changes one
legacy output and confirm the harness reports it. A parity suite created after
the new implementation tends to encode the new behaviour and calls that
"correct".

Cover four layers, in increasing cost:

1. **Golden outputs** for pure functions, serializers, reports and exports.
2. **Contract tests** at the boundary the migration replaces (HTTP status and
   body, CLI exit code and stdout, file format, event schema).
3. **Differential tests** that run old and new on the same input in one process
   and compare normalised results.
4. **Shadow runs** that replay recorded production traffic to the new path
   without serving its response and without writing to the primary store.

Normalise timestamps, request IDs, hostnames, absolute paths, unordered maps and
floating-point noise. Pin the normaliser's rules in the test code so a future
maintainer can see what was intentionally ignored.

### 5. Choose the smallest dependency-breaking move

The seam catalogue is in the advanced page. This table is about the code-level
move that makes a seam possible when the legacy code has none.

| Constraint in the legacy code | Move | Result | Watch out for |
| --- | --- | --- | --- |
| Hard-coded constructor or singleton | Extract and override; inject factory | Caller can supply a fake/new implementation | Static initialisers still run |
| Free function calls a global or clock | Wrap the call in a small function; inject it | Deterministic tests | Hidden second call site |
| Logic entangled with I/O | Sprout a pure function; call it from the old path | Testable core without moving I/O | Two sources of truth during transition |
| Duplicate branches with tiny differences | Parameterise, then extract | One behaviour with explicit options | Differences that were accidental bugs |
| Whole module depends on old library types | Adapter at the module boundary; translate types | Old and new implementations coexist | Leaky types in public signatures |
| Caller constructs legacy object directly | Facade or branch by abstraction | Switch by flag/config | Flag read in too many places |
| Cross-process or cross-language boundary | Process/FFI boundary with a narrow protocol | Independent deploy and rollback | Serialization and error mapping |
| Untested UI behaviour | Golden master at the widget/window boundary | Structural comparison | Focus, DPI and accessibility regressions |

Prefer a move that is mechanical and reviewable. If a "small" seam requires
touching thirty call sites, it is a refactor plus a migration; split it.

### 6. Sequence a large refactor with a dependency graph, not a file list

Large refactors fail when they are planned as a list of files rather than a
graph of dependencies. Sequence work so each step leaves the repository
buildable and each slice is independently reversible.

1. **Stabilise the boundary.** Add tests and observability around the code that
   will move. Do not start with the hardest module.
2. **Move leaves first.** Extract pure utilities, parsers, formatters and
   validators before the orchestration that calls them.
3. **Break cycles deliberately.** Introduce an interface at one side of the
   cycle, or move the shared concept into a new module. A cycle broken by a
   global is not broken.
4. **Use preparatory refactoring.** Make the change easy, then make the easy
   change. A rename, a parameter object or an extracted function is not the
   migration; it is the runway.
5. **Use the Mikado method for unknown graphs.** Try the change; when it breaks,
   record the prerequisite; revert; solve prerequisites bottom-up. Keep the
   graph in the task notes so the team does not rediscover it.
6. **Land vertical slices.** A slice should cross the layers it needs and
   produce an observable result, rather than changing every repository, service
   and controller in separate long-lived branches.

For each step, record: files, dependency reason, verification command, rollback
action and owner. A step whose rollback is "revert the whole branch" is too big.

### 7. Run old and new in parallel

Dual running is the core safety mechanism. Choose one of these modes and state
its limits:

| Mode | What it proves | What it does not prove |
| --- | --- | --- |
| Differential test | Both implementations agree on the fixture corpus | Production data shape and load |
| Shadow read | New read path agrees on replayed real data | Write behaviour |
| Shadow write to a copy | New write path produces equivalent state | Contention and side effects |
| Canary percentage | New path works for a small real cohort | Rare inputs and long-tail clients |
| Full dual run | Both paths operate on all traffic | Cost, duplicate side effects |

Never shadow-write to the primary datastore. Use a copy, a transaction that is
rolled back, or an isolated schema. If the new path sends email, charges a card
or publishes an event, shadowing is not read-only; disable side effects or use a
sandbox.

### 8. Cut over behind one switch

The switch belongs at the outermost boundary that can select an implementation,
not scattered through the code. A configuration flag, a routing rule at the
gateway, or a build target are all valid; `if new_billing` in twenty functions is
not.

Cutover gates should be measurable:

- parity mismatch rate below an agreed threshold on real traffic;
- error rate and latency within the old path's budget;
- no increase in support tickets for the affected workflow;
- rollback exercised on a staging environment;
- on-call knows the switch name and how to flip it.

Rollback must not require a rebuild or a data restore for a code-only change. If
the new path wrote data the old path cannot read, rollback is a data migration,
not a flag flip; design the schema so both can read during the window.

### 9. Remove the old path on a date, not on a feeling

Set the removal date when the migration starts. Before deleting:

- confirm no traffic reaches the old path;
- confirm no client depends on an artifact produced only by it;
- export or archive data needed for audit;
- remove the flag, adapter and dead configuration in a separate change;
- update runbooks, architecture diagrams and on-call docs;
- record the decision and the residual risk in an ADR.

A permanent compatibility shim is a second system to maintain. The window is a
risk trade-off; make it explicit and close it.

### 10. Plan for ownership and team constraints

Most migrations are constrained by people, not code.

| Constraint | Symptom | Response |
| --- | --- | --- |
| No owner for legacy module | Reviews stall; nobody can approve behaviour | Assign a custodian before starting; pair with original author if available |
| Team split across old and new | Two roadmaps; neither finishes | One migration owner with authority over both paths |
| Freeze windows | Long gaps between slices | Design slices that fit the window; keep the tree releasable |
| Contractors own the old system | Knowledge leaves with them | Record behaviour and runbooks; make knowledge transfer a deliverable |
| Separate platform team | Queueing and priority inversion | Agree interface and SLA early; put the seam in the owning team's backlog |
| Compliance/audit approval | Cutover blocked late | Bring risk/compliance into the preservation contract at step 1 |

Do not plan a migration that requires a team to maintain two systems
indefinitely without staffing for both. The dual-running period has a cost;
budget it.

## Decision tables

### Refactor, remediate, migrate or rewrite

| Question | If yes | If no |
| --- | --- | --- |
| Is the current stack supported and secure? | Prefer refactor/remediate | Plan migration or replacement |
| Is the behaviour understood and tested at the boundary? | Incremental migration is viable | Build characterisation first, or constrain scope |
| Is the problem one layer with a clean seam? | Replace that layer | A rewrite is being smuggled in |
| Is the system small and fully specified? | Rewrite may be rational | Do not rewrite a large undocumented system |
| Is there a measured constraint (latency, memory, platform)? | Migration has a success metric | Question whether the migration is worth doing |
| Can old and new run side by side? | Strangler/dual run | Big-bang cutover; treat as high-risk release |

### Cutover strategy

| Strategy | Use when | Rollback | Main risk |
| --- | --- | --- | --- |
| Flag per request | Both implementations deployed; low data coupling | Flip flag | Flag logic sprawl |
| Canary cohort | User/account segmentation is possible | Route cohort back | Cohort not representative |
| Blue/green | Whole service can run twice | Switch traffic back | Shared database writes |
| Shadow then switch | Read-heavy, replayable traffic | Keep old serving | Shadow diverges from production |
| Big bang | Small, offline, reversible via backup | Restore previous release | No early warning |

## Worked example: a legacy billing handler behind an adapter

The legacy application is a Python HTTP service. Billing arithmetic, tax and
invoice rendering live in one handler that reads a global database connection,
formats money with floats, and raises strings. A framework upgrade is planned,
but the business cannot pause invoicing.

### Step 1: Capture the current contract

```python
# tests/characterization/test_billing_golden.py
import json
from legacy.billing import handle_create_invoice

def test_legacy_contract_is_pinned(normalise):
    request = {
        "customer_id": "cus_42",
        "lines": [{"sku": "seat", "quantity": 3, "unit_cents": 1200}],
        "currency": "EUR",
        "country": "DE",
    }
    response = handle_create_invoice(request, db=FIXTURE_DB)
    golden = json.loads((GOLDEN / "invoice_de.json").read_text())
    assert normalise(response) == golden
```

The golden file includes the status code, headers that matter (`Content-Type`,
`Location`), the body, and the row written to the database. The normaliser
replaces the generated invoice ID and timestamp. The test is intentionally
characterising the legacy float output; if that output is wrong, the correction
is a separate, owner-approved change.

### Step 2: Introduce a port without changing the handler

```python
# billing/port.py
from dataclasses import dataclass
from typing import Protocol

@dataclass(frozen=True)
class InvoiceRequest:
    customer_id: str
    lines: tuple[Line, ...]
    currency: str
    country: str

class BillingService(Protocol):
    def create_invoice(self, request: InvoiceRequest) -> Invoice: ...

class LegacyBillingAdapter:
    def __init__(self, legacy_handler, db):
        self._handler = legacy_handler
        self._db = db

    def create_invoice(self, request: InvoiceRequest) -> Invoice:
        raw = self._handler(request.to_legacy_dict(), db=self._db)
        return Invoice.from_legacy_response(raw)
```

The HTTP handler now depends on `BillingService`, not on the legacy function.
The adapter translates types at the boundary, so legacy dictionaries and floats
do not leak into the new domain.

### Step 3: Add the modern implementation and a differential test

```python
# billing/modern.py
class ModernBilling:
    def __init__(self, repository, tax_policy, clock):
        self._repository = repository
        self._tax_policy = tax_policy
        self._clock = clock

    def create_invoice(self, request: InvoiceRequest) -> Invoice:
        subtotal = sum(
            (line.unit_cents * line.quantity for line in request.lines),
            start=0,
        )
        tax = self._tax_policy.calculate(
            subtotal_cents=subtotal,
            country=request.country,
            at=self._clock.now(),
        )
        total = subtotal + tax
        invoice = Invoice(
            id=self._repository.next_id(),
            customer_id=request.customer_id,
            lines=request.lines,
            subtotal_cents=subtotal,
            tax_cents=tax,
            total_cents=total,
            currency=request.currency,
            created_at=self._clock.now(),
        )
        self._repository.save(invoice)
        return invoice
```

```python
# tests/parity/test_billing_parity.py
import pytest

@pytest.mark.parametrize("fixture", invoice_fixtures())
def test_old_and_new_agree(fixture, legacy_billing, modern_billing):
    old = legacy_billing.create_invoice(fixture.request)
    new = modern_billing.create_invoice(fixture.request)
    assert new.customer_id == old.customer_id
    assert new.lines == old.lines
    assert new.subtotal_cents == old.subtotal_cents
    assert new.tax_cents == old.tax_cents
    assert new.total_cents == old.total_cents
    assert new.currency == old.currency
    assert new.status == old.status
```

The fixtures must include zero quantities, rounding boundaries, exempt
customers, reverse-charge countries, duplicate line items and a currency with
zero minor units. A parity suite built only from happy paths proves very little.

### Step 4: Route by flag at the edge

```python
# web/billing_routes.py
def create_invoice(request):
    payload = parse_invoice_request(request)
    service = modern_billing if flags.enabled(
        "billing.modern", account=payload.customer_id
    ) else legacy_billing
    invoice = service.create_invoice(payload)
    return render_invoice(invoice, request_id=request.id)
```

```yaml
# rollout/billing.yaml
billing.modern:
  default: false
  cohorts:
    - name: internal
      match: account.domain == "example.internal"
      value: true
    - name: canary
      match: account.id in canary_accounts
      value: true
  kill_switch: true
  owner: billing-team
  rollback: disable flag; no deploy required
```

The flag is read once at the route. The two services share the rendered response
shape, so the HTTP contract does not diverge while the implementation changes.

### Step 5: Shadow, canary, then switch

For two weeks, shadow-read a sample of production invoice reads through the
modern service and compare totals. Shadow-write to a copy of the database and
compare rows. Then enable the canary cohort, watch error rate, latency and
mismatch count, and expand by account. Keep the legacy path warm until the
removal date.

A failed canary is a flag flip back. A failed schema change is not; this is why
the new service writes through a repository that can produce both old and new
row shapes during the compatibility window.

### Step 6: Remove the old path

After the agreed window: disable the flag, delete the legacy adapter and handler,
remove the old golden fixtures that no longer describe a supported path, and keep
the parity tests only if they still test a supported compatibility guarantee.
Archive one old and one new output per release for audit, not the entire corpus.

## Large-refactor sequencing example

A reporting module mixes SQL, formatting and CSV export. The goal is to move it
behind a service without changing reports.

| Step | Change | Verification | Reversible |
| --- | --- | --- | --- |
| 1 | Golden CSV/PDF for 40 real report definitions | Harness fails on a seeded diff | Tests only |
| 2 | Extract `format_report(rows, spec)` as a pure function | Golden outputs unchanged | Revert function move |
| 3 | Extract query builder; keep SQL strings equivalent | Snapshot query plans/rows on fixture DB | Revert module |
| 4 | Introduce `ReportService` port; old implementation adapts | Existing handlers unchanged | Remove adapter |
| 5 | Implement one report on new path | Differential test + canary | Flag |
| 6 | Move reports in dependency order | Per-report parity | Per-report flag |
| 7 | Remove old query/formatter | No callers; telemetry zero | Window closed |

The refactor is deliberately boring. The interesting part is the evidence at
each row.

## Failure cases

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| Parity suite passes but users see differences | Fixtures are synthetic; production shapes missing | Add recorded real inputs and shadow comparison |
| Migration branch lives for months | Slice too large; no deployable steps | Cut a vertical slice; land behind a flag |
| Rollback takes hours | Schema changed incompatibly or old build deleted | Expand/contract; keep previous artifact and reader |
| Old and new drift during dual run | Two sources of truth for tax, config or IDs | One owner for shared rules; compare continuously |
| Refactor commit contains a bug fix | Axes mixed | Separate commits; add regression test for the fix |
| New code is cleaner but slower | No performance baseline; per-item boundary calls | Measure same workload; batch the boundary |
| Team cannot review the diff | Mass rename/reformat mixed with logic | Mechanical commit first; review generated diff separately |
| Nobody can approve behaviour changes | No product owner in the loop | Assign decision rights before step 1 |
| Migration "done" but old code remains forever | No removal date or owner | Schedule cleanup; track flag usage; delete on date |
| Vendor library has no replacement | Migration plan assumed an equivalent | Change scope: retain, wrap, or renegotiate the constraint |

## Validation checklist

- [ ] A written preservation contract names the owner and the allowed changes.
- [ ] Baseline build, tests, lint and package results are recorded.
- [ ] The characterisation harness fails when legacy behaviour is changed.
- [ ] Differential tests cover boundaries, not only happy paths.
- [ ] Old and new are selectable at one boundary, not scattered flags.
- [ ] Shadow runs do not write to the primary store or trigger side effects.
- [ ] Every slice is independently deployable and reversible.
- [ ] Cutover gates are measurable (mismatch, error rate, latency, support).
- [ ] Rollback was exercised, not just documented.
- [ ] The old path has a removal date, owner and post-removal verification.
- [ ] The diff separates mechanical refactors from behaviour changes.
- [ ] Performance and security changes have their own verification and rollback.

## Sources

- Martin Fowler, Strangler Fig Application: https://martinfowler.com/bliki/StranglerFigApplication.html
- Martin Fowler, Branch by Abstraction: https://martinfowler.com/bliki/BranchByAbstraction.html
- Martin Fowler, Parallel Change: https://martinfowler.com/bliki/ParallelChange.html
- Martin Fowler, Characterization Test: https://martinfowler.com/bliki/CharacterizationTest.html
- Refactoring catalog: https://refactoring.com/catalog/
- Google Engineering Practices, small CLs: https://google.github.io/eng-practices/review/developer/small-cls.html
- Industrial Logic, the Mikado Method: https://www.industriallogic.com/blog/the-mikado-method/

## Related

- `references/engineering/architecture/advanced-modernization.md` — seam catalogue, preservation contract,
  framework upgrades and M0-M6 milestones.
- `references/engineering/architecture/advanced-architecture.md` — choosing the target structure.
- `references/engineering/method/repository-analysis.md` — reading the repository first.
- `references/engineering/testing/testing.md` — characterisation, golden and contract tests.
- `templates/implementation-plan.md` — per-step verification and rollback plan.
