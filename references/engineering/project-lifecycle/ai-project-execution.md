---
title: "AI-assisted project execution"
topic: "engineering/project-lifecycle/ai-project-execution"
scope: "Extending the Phase 14 agent architecture with a project manager that plans, orders work, identifies blockers, reports progress, requests approval and cannot declare completion without verification evidence"
status: verified
last_verified: 2026-12-07
confidence: high
sources: []
related:
  - references/engineering/project-lifecycle/index.md
  - references/engineering/project-lifecycle/autonomous-execution.md
  - references/engineering/autonomy/review-and-self-correction.md
  - labs/long-running-project-execution/README.md
  - evaluations/phase-16/tasks.json
---

# AI-assisted project execution

An AI project manager is useful when it turns a specification into a reviewable
plan and keeps the human oriented as work proceeds. It is dangerous when it is
allowed to declare success. Phase 16 extends the Phase 14 agent boundary with a
project manager that has explicit tools and a completion gate it cannot bypass.

## What was reused

Phase 14 already provides:

- a deterministic agent loop;
- a tool registry with permission checks;
- approval requests for sensitive tools;
- a transcript and evidence log;
- a rule that model output is a proposal, not an execution result.

Phase 16 imports that workbench under a module alias (`phase14_workbench`) and
adds `VerifiedProjectRunner`, which overrides task finish handling. A task can
finish only when the Phase 16 execution engine reports the task complete and an
evidence record exists. The planner cannot mark a task done by emitting text
(`T16-069`, `T16-070`).

## The project-manager role

The manager is asked to:

- interpret a specification and restate goal, actors and constraints;
- propose a task plan with dependencies and acceptance criteria;
- explain why each dependency exists;
- suggest an implementation order and the critical path;
- identify blockers (missing decision, unavailable tool, unresolved risk);
- summarise progress from the execution record;
- recommend the next action;
- detect when a requirement changed and what the plan diff means;
- generate a status report for a human;
- request approval before a sensitive operation.

The manager does not own the truth. It reads project state and proposes; the
engine records what ran.

## Tool permissions

The manager receives a short allow-list:

| Tool | Permission | Sensitive |
| --- | --- | --- |
| `read_specification` | project read | no |
| `read_project_state` | project read | no |
| `propose_plan` | plan write | no |
| `propose_task_update` | plan write | no |
| `read_evidence` | evidence read | no |
| `request_approval` | approval | no |
| `execute_command` | execute | yes |
| `write_file` | write | yes |
| `publish_release` | release | yes |

A call outside the allow-list returns `TOOL_NOT_PERMITTED` and is recorded. A
sensitive tool returns `APPROVAL_REQUIRED` with a request id unless a matching
approval exists. Permission is checked in the tool registry, not in the prompt;
prompt instructions are not a security boundary (`T16-069`).

## The deterministic planner

The default planner is a deterministic model: it parses the specification,
builds the same dependency-aware plan as the planning engine, and writes a
rationale from the task graph. It is clearly labelled
`deterministic planner (no model inference)` in every result.

This is deliberate. The infrastructure tests must be reproducible and must not
depend on a model being present, online or well-behaved. A local model, when
available, can be used behind the same interface, but its output is validated
against the same schema and the same completion gate. Phase 16 did not run a
model for the mandatory tests (`D16-022`).

## Planning prompt contract

When a real model is used, the request should include:

- the specification as structured data;
- the allowed output schema;
- the current project state and evidence summary;
- the fact that it cannot execute or complete work;
- the requirement to cite a task or evidence id for every claim;
- the instruction to say `unknown` rather than invent.

The response is parsed strictly. Unknown fields, missing required fields or a
completion claim without evidence are rejected and the deterministic planner is
used instead. A model that hallucinates a passing test is a failed plan, not a
successful task.

## Blockers and next steps

A blocker is a concrete condition:

- a required decision has no owner;
- a dependency is unavailable or unverified;
- a task failed and needs a decision;
- an approval is pending;
- the plan has a cycle or an uncovered requirement;
- the evidence is missing or its digest does not match.

The manager reports the blocker with the task or decision it refers to. "There
may be issues" is not a blocker; "T-impl-F2 cannot start because the schema
decision is unrecorded" is.

## Progress summaries

A summary should be generated from the engine, not from the model's memory:

- counts by status;
- the last completed task and its evidence digest;
- the next task and why it is eligible;
- blocked and failed tasks with reasons;
- decisions since the last summary;
- risk changes;
- a link to the full record.

The model may phrase the summary, but the numbers must come from the state. A
summary that disagrees with the database is a defect (`T16-071`).

## Approval before sensitive operations

Approval is requested for:

- running a command that changes the host or external state;
- writing outside the project sandbox;
- publishing a release or deploying;
- deleting evidence or archiving a project;
- changing a security control.

The request names the operation, the exact command or paths, the reason and the
expected effect. Approval is single-use and recorded with the approver and time.
The engine re-checks the approval before the operation; a stale or mismatched
approval is refused.

## Requirement changes

When a requirement changes, the manager:

1. records the change request and its source;
2. regenerates the plan;
3. reports added, removed and modified tasks;
4. preserves completed evidence;
5. asks for approval if the change removes verified scope or affects a
   release.

It does not silently rewrite history. A removed requirement is a decision with a
rationale, not a deleted line.

## Reports

The manager can generate:

- a daily or weekly status;
- a milestone review;
- a release readiness summary;
- an incident follow-up with the maintenance actions;
- a risk review.

Every report names its data source and timestamp. A report that says "all tests
pass" must point to the run ids and the evidence paths; otherwise it is prose.

## Verification gate

The critical rule is implemented, not just documented:

```python
if not self.engine.task_is_complete(task) or not self.evidence.exists(task):
    raise VerificationRequired(task)
```

`T16-070` constructs a plan, runs the manager, and proves that a task the
manager "finished" without a real command remains incomplete. `T16-072` proves
that after the command actually runs and records evidence, the task completes
and the summary counts it. The gate is the difference between an assistant that
talks about work and one that can be trusted with a project.

## Security boundaries

- The manager is not a security principal; the operator is.
- Tool permissions are enforced server-side, not by prompt text.
- Model output is untrusted input; validate schema and values.
- Evidence is written by the execution engine, not the model.
- Secrets are never included in prompts, summaries or logs.
- Approval does not grant a capability the operator lacks.
- A model cannot approve its own request.

## Limitations

- No real model inference in the mandatory suite (`D16-022`).
- The deterministic planner mirrors the planning engine; it is not an
  independent planner.
- No multi-agent delegation or long-horizon memory beyond project state.
- No cost or token budgeting.
- Tool permissions cover the local workbench, not a production control plane.
- Natural-language quality of summaries is not evaluated.
