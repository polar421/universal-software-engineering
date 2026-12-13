---
title: "Maintenance and dependency lifecycle"
topic: "engineering/project-lifecycle/maintenance-and-dependencies"
scope: "Dependency inventory, outdated and vulnerable detection with evidence, licences, runtime compatibility, abandonment classification, upgrade planning, upgrade testing with rollback and technical-debt tracking"
status: verified
last_verified: 2026-12-07
confidence: high
sources: []
related:
  - references/engineering/project-lifecycle/index.md
  - references/engineering/project-lifecycle/release-engineering.md
  - references/engineering/project-lifecycle/cicd-engineering.md
  - labs/maintenance-and-dependency-lifecycle/README.md
  - evaluations/phase-16/tasks.json
---

# Maintenance and dependency lifecycle

Most software spends most of its life after the first release. Maintenance is
the engineering of that period: knowing what you depend on, what changed, what
is unsafe, what no longer builds, and what to do next without breaking users.

## Inventory first

You cannot maintain what you cannot enumerate. An inventory records, for every
direct and transitive dependency:

- name and pinned version;
- source and integrity hash;
- licence;
- declared runtime and platform constraints;
- whether it is direct, transitive or vendored;
- the release date of the pinned version;
- the latest available version and how it was determined.

The workbench uses a pinned local registry fixture and records four
dependencies, their pins, latest versions, licences and release dates
(`T16-061`). No network resolution is performed, and the report says so.

For a real project, generate the inventory from the lockfile, not from a
hand-written list. A lockfile is the contract; a `requirements.txt` with open
ranges is a wish.

## Outdated is not the same as unsafe

Outdated detection compares the pinned version with the latest release using
semantic-version precedence. The fixture reports Flask 2.0.0 → 3.0.0 and
Requests 2.28.0 → 2.31.0 (`T16-062`).

Being outdated is a fact, not a priority. A stable library with no relevant
fixes may be the correct pin. Decide with:

- security advisories affecting the pinned version;
- end-of-life and runtime compatibility;
- the cost of the upgrade and the risk of the new version;
- whether the project uses the changed APIs.

## Vulnerability findings need evidence

A vulnerability claim must name an advisory, the affected range, the fixed
version and the source. The workbench advisories are local fixtures:

| Advisory | Package | Affected | Fixed | Severity |
| --- | --- | --- | --- | --- |
| CVE-2023-30861 | Flask | >=2.0.0,<2.3.2 | 2.3.2 | high |
| CVE-2023-32681 | Requests | >=2.0.0,<2.31.0 | 2.31.0 | medium |

`T16-063` checks the findings and their evidence. The range parser is a small
subset (`==`, `>=`, `<=`, `>`, `<` with commas); it is not a full PEP 440 or
Cargo range implementation. A scanner that reports a CVE without the version
range and the fixed version is not actionable.

Never claim a package is vulnerable because it is old. Never claim it is safe
because no advisory was found: the feed may be incomplete and the environment
is offline.

## Licences

Record the licence of every distributed component, including transitive
dependencies and assets. The workbench maps the four fixture packages to
BSD-3-Clause, Apache-2.0 and MIT (`T16-064`). Licence obligations propagate:
a copyleft dependency can change the distribution terms of the whole product.

A licence field copied from a registry is metadata, not legal advice. For a
release, generate a notices file from the lockfile and review it.

## Runtime compatibility

Compatibility has several axes:

- Python/Node/JDK version (`requires_python` in the fixture);
- operating system and libc;
- architecture;
- optional native extensions;
- peer dependency ranges;
- database or protocol versions.

The workbench checks the declared Python requirement against the local runtime
(`T16-064`). It cannot prove that a wheel has a binary for this platform. A
green compatibility check is a constraint check, not a build.

## Abandonment requires evidence

A package is abandoned only with evidence: an archived repository, a last
release older than a threshold **and** a recorded source for that claim. The
fixture `leftpad` has an archived flag, a 2016 release and a recorded source, so
it is classified `abandoned`. `orphanlib` has an old release but no archive
evidence, so it is `unknown`, with the reason that abandonment cannot be
claimed (`T16-065`).

This is the honest default. An unmaintained-looking package may be complete and
stable; a maintained package may have no release for years. Report `unknown`,
collect evidence, and make a risk decision.

## Upgrade plans

An upgrade plan names the package, from, to, reason, changelog highlights,
breaking changes, code changes and tests. The fixture plan includes:

- Flask 2.0.0 → 3.0.0, with a breaking change (drop Python 3.7);
- Requests 2.28.0 → 2.31.0;
- a code change for the `lib` fixture because 2.0.0 removed `legacy_greet`;
- the test suite and smoke test that must run.

Order matters. Upgrade one dependency at a time when possible; upgrade the
runtime before a library that requires it; separate mechanical changes from
behavioural ones. A plan that says "upgrade everything" is not a plan.

## Testing an upgrade

The workbench applies the pinned `lib` upgrade to a small application:

1. copy `lib` 2.0.0 into the fixture;
2. update the lockfile;
3. run the fixture's tests without the required code change;
4. observe an `ImportError` and roll the dependency back;
5. apply the code change (`legacy_greet` → `greet`);
6. run the tests again and observe a pass.

`T16-067` records both outcomes. This is the important part: an upgrade is not
done when the version changes; it is done when the tests pass and the change is
reversible.

A failed upgrade must leave the project on the previous version. The workbench
restores the dependency directory, the lockfile and the application file. In a
real project, use a branch or a clean checkout; do not rely on string surgery.

## Technical debt

Technical debt is a metaphor for a future cost. Track specific items:

- a debt marker with an owner and an issue;
- a skipped test with a reason and a deadline;
- an outdated dependency with a security impact;
- a duplicated implementation;
- a missing backup or rollback path;
- a manual step that should be automated.

The workbench scans source files for technical-debt markers (`T16-068`). A
count is not a plan; each item needs a decision: fix, schedule, or accept with
a written rationale.

## Maintenance reports

A maintenance report should state:

- inventory and pins;
- outdated and vulnerable findings with evidence;
- licence obligations;
- compatibility results;
- abandonment status and evidence;
- upgrade plan and test results;
- technical debt items;
- the data sources and their limitations.

The workbench report explicitly names the pinned fixture and the absence of
network resolution (`T16-068`). A report that hides its source is not evidence.

## Cadence

- Every build: resolve from the lockfile; fail on an integrity mismatch.
- Weekly: run the vulnerability scan against the current feed.
- Monthly: review outdated dependencies and upgrade one low-risk item.
- Quarterly: review abandonment, licences and runtime end-of-life.
- Every release: regenerate the SBOM and the notices file.
- Every incident: add the dependency or maintenance cause to the debt register.

## Limitations

- Pinned local registry and advisory fixtures; no live feed (`D16-009`,
  `D16-010`).
- Range parsing is a documented subset.
- No network package installation; upgrades use vendored versions.
- Abandonment needs live repository metadata that is unavailable (`D16-011`).
- No automated legal review of licences.
- The fixture application is small; a large transitive graph is not exercised.
