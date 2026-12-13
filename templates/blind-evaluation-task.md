---
title: "Blind evaluation task specification"
topic: "templates/blind-evaluation-task"
scope: "A reusable blind task contract covering required behavior, acceptance criteria, environment, hidden verification and evidence fields"
status: verified
last_verified: 2026-12-06
confidence: high
sources: []
related:
  - references/engineering/autonomy/validation-and-generalization.md
---

# Blind evaluation task specification

## Identity

- Task ID:
- Language and ecosystem:
- Repository snapshot and commit/tag:
- Difficulty:
- Prerequisites and toolchain versions:

## Starting point

- Baseline path:
- Snapshot SHA-256:
- Build command:
- Test command:
- Existing behavior that must be preserved:

## Required behavior

- Required:
- Non-goals / out of scope:
- Compatibility requirements:
- Error handling:
- Data or security constraints:

## Acceptance criteria

- [ ] Observable criterion 1
- [ ] Observable criterion 2
- [ ] Regression criterion
- [ ] Hidden verifier exists outside the agent workspace

## Agent-visible environment

- Only the baseline, this specification, environment instructions and public
  commands are visible.
- No reference implementation, expected patch, answer key or hidden test
  implementation is present.
- Workspace manifest hash:
- Forbidden-material scan result:

## Verification

- Hidden verifier path (never copied into the workspace):
- Verifier command:
- Expected test count:
- Build result required:
- Diff and modified-file evidence:
- Independent reviewer:

## Evidence

- Agent/session identifier:
- Commands executed:
- Files changed:
- Final diff hash:
- Build result:
- Test result:
- Failures and retries:
- Clean-context execution: yes / no / blocked
- If blocked, reason:
