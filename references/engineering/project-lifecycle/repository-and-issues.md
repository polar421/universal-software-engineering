---
title: "Repository and issue management"
topic: "engineering/project-lifecycle/repository-and-issues"
scope: "Repository discovery, real local Git operations, issue classification, duplicate detection, dependency ordering, assignment, review policy and release-blocking detection"
status: verified
last_verified: 2026-12-07
confidence: high
sources: []
related:
  - references/engineering/project-lifecycle/index.md
  - references/engineering/project-lifecycle/project-planning.md
  - references/engineering/project-lifecycle/autonomous-execution.md
  - labs/repository-and-issue-management/README.md
  - evaluations/phase-16/tasks.json
---

# Repository and issue management

An issue tracker is a model of work, and a repository is the record of what
actually changed. Managing a project means keeping those two models honest with
each other. Phase 16 exercises the mechanics against real local Git
repositories and a deterministic issue board; no GitHub or GitLab account is
required or claimed.

## Repository discovery

Before changing a repository, answer:

- Where is the root, and is there a `.git` directory or a parent repository?
- Which files are tracked, ignored, generated or vendored?
- What are the build, test and lint commands, and do they run offline?
- Which branches exist, which is default, and what is the recent history?
- Are there tags, release notes, submodules, large files or binary assets?
- Is the working tree clean, and are there untracked files that matter?

The workbench creates a throwaway repository in a temporary directory and runs
the real `git` binary with a fixed identity and no system config. `T16-009`
proves commit, branch, merge and tag; `T16-010` checks history and changed-file
discovery; `T16-011` produces a real content conflict and resolves it. The
corpus itself has no Git repository, so nothing in Phase 16 claims a corpus
commit, tag, diff or clean tree.

```bash
git init -q -b main /tmp/demo
git -C /tmp/demo add -A
git -C /tmp/demo commit -q -m "Initial commit"
git -C /tmp/demo checkout -q -b feature/add-median
git -C /tmp/demo merge --no-ff --no-edit feature/add-median
git -C /tmp/demo tag -a v1.0.0 -m "First demo release"
```

## Why real Git matters

A mock repository cannot prove that a merge conflict is detected, that an
ambiguous rename is handled, or that a resolution commit leaves a clean tree.
The lab therefore runs the operations and records the observed output. It also
keeps its fixtures inside a temporary directory and removes them, so the test
cannot be confused with the project's own history.

For a real project, add to the basics:

- signed commits or tags when the project requires provenance;
- branch protection and required reviews;
- a merge queue or rebase policy;
- an ownership file and a security contact;
- archive and mirror rules for old releases.

## Issue classification

Classification turns free text into a small set of actionable kinds. The
workbench uses keyword evidence and explicit labels:

| Kind | Example signals | Default label |
| --- | --- | --- |
| bug | crash, exception, wrong, regression, corrupt | `type/bug` |
| feature | add, support, allow, would | `type/feature` |
| task | upgrade, refactor, document, cleanup | `type/task` |
| incident | outage, down, urgent, production, data loss | `type/incident` |

A requirement that mentions security, authentication, injection or
vulnerability is marked as a security surface and weighted higher. Priority is
severity weight times two for a security surface plus the label count. The
numbers are a sorting aid; the labels and the written rationale are what a human
reviews.

`T16-012` checks the four kinds, the security surface and the ordering. An
unclassifiable issue defaults to `task`, not to `bug`, so it cannot accidentally
become a release blocker.

## Duplicate detection

Two issues are duplicates when their titles describe the same problem. The
workbench normalises titles to tokens, removes stop words and short tokens, and
computes Jaccard similarity. At 0.5 or above the later issue is linked to the
earlier one. `I1` and `I4` in the fixture are a true duplicate and are detected
with similarity 1.0 (`T16-013`).

Duplicate detection is a suggestion, never an automatic close. False positives
happen when two different defects share a symptom (`crash on sync`). The
operator decides, and the link records the decision.

## Dependency ordering

Issues can block other issues. `blocks` edges form a graph; a valid order puts
every blocker before the issue it blocks. A cycle is rejected with
`ISSUE_DEPENDENCY_CYCLE` rather than silently broken. This matters for
release planning: a release cannot be cut while a blocker is open, and an order
that ignores the graph produces a plan that cannot finish.

## Work assignment

Assignment considers role and current load:

- security issues need a security engineer;
- other issues need a software engineer;
- unavailable owners are skipped;
- the least-loaded eligible owner wins, with the name as a deterministic
  tie-break.

That is a policy, not an optimisation. Real assignment also considers context,
growth, on-call and hand-off cost. The point is that assignment is explicit,
recorded and reproducible (`T16-015`).

## Pull-request review

A review policy names path owners and required reviewers. A pull request is
mergeable only when every required approval is present and no comment is marked
blocking. The workbench returns `merge` or `blocked` with the missing approvals
and blocking comments, and stores the review record.

Useful review rules:

- a change to authentication, payments or migrations needs a second owner;
- generated files are reviewed at their source, not line by line;
- a rollback plan is required for irreversible migrations;
- a dependency update names the version, the reason and the test evidence.

## Release-blocking issues

An issue blocks a release when it is a bug or incident with critical or high
severity. The fixture yields `I1`, `I4` and `I5`; the duplicate `I4` remains a
blocker until it is closed as a duplicate, and the security issue `I5` blocks
regardless of its product area. `T16-013` checks the exact list.

The rule is deliberately narrow. A high-severity task or feature does not
automatically block a release; a release manager can still choose to block it.
The absence of a blocker is evidence, not proof of readiness.

## Change tracking and audit

Every state change should be attributable: who changed what, when and why. The
workbench keeps transitions, duplicate links, assignments and blockers in one
record (`T16-015`). In a real forge, use the event feed and protect it from
rewrites; in a local project, keep an append-only log next to the repository.

## Integrating with a forge

The mechanics above map to GitHub/GitLab concepts:

| Workbench | GitHub | GitLab |
| --- | --- | --- |
| issue labels | labels | labels |
| duplicate link | comment plus close | related issue |
| blocks | task list / linked issue | blocking issue link |
| required reviewers | CODEOWNERS + branch protection | approval rules |
| release blocker | milestone + label | milestone + label |

None of those integrations were executed in Phase 16. They are documented so a
reader can implement them, not claimed as tested (`D16-027`, `D16-028`).

## Limitations

- Local temporary repositories only; no remote, forge API or protected branch.
- Classification and duplicate detection are deterministic heuristics.
- Assignment ignores time zones, expertise depth, on-call and growth.
- No cross-repository dependency graph or monorepo ownership model.
- Forge integration is documented, not executed.
