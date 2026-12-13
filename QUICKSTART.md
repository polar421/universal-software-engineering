---
title: "Quick start: use this skill in Freebuff"
topic: "QUICKSTART"
scope: "Installation, the first request, the work loop, context budget and recovery after a limit for a new or existing project"
status: verified
last_verified: 2026-12-13
confidence: high
sources:
  - https://freebuff.com/docs/skills
  - https://docs.freebuff.page/working-with-the-agent
related:
  - SKILL.md
  - README.md
  - references/method/new-project-workflow.md
---

# Quick start

This page is for a person who wants to use the skill on their own project.
You do not need to read the corpus, the reports or the development history.

## 1. Install the skill

Freebuff Desktop reads project skills from `.agents/skills` in the project.
The Freebuff CLI and SDK use the same layout. Each skill is one directory with
a `SKILL.md` file.

From the skill directory:

```bash
./scripts/install-skill.sh /path/to/your/project
```

That command copies the skill to
`/path/to/your/project/.agents/skills/universal-software-engineering/`.
It refuses to overwrite an existing install.

To install by hand:

```bash
mkdir -p .agents/skills
cp -r /path/to/universal-software-engineering .agents/skills/
```

Check the result:

```bash
test -f .agents/skills/universal-software-engineering/SKILL.md && echo installed
```

Freebuff lists the skill in the slash menu for that project. Start it from the
menu, or write the name in your request.

### Account skill instead

An account skill is offered in every chat. It has hard limits: description
1000 characters, instructions 50,000 characters, 100 supporting files, and
2.5 MB in total. This corpus has 205 reference pages and about 3.7 MB of
references, so the full corpus does not fit as an account skill. Use the
project install for the full skill. Upload a reduced copy only if you accept
that most references are absent.

### Other tools

Claude Code and agents that follow the Agent Skills convention also read
`~/.claude/skills/<name>/SKILL.md` and `.claude/skills/<name>/SKILL.md`.
The frontmatter uses the same fields.

## 2. Start a project from nothing

Paste this, then fill the brackets:

```text
Use the universal-software-engineering skill.

Build <one sentence: the observable result>.
Users: <who runs it>.
Platforms: <Linux, Windows, macOS, web, Android, iOS>.
Constraints: <language, deadline, offline, existing service, budget>.
Done means: <the check that proves it works>.

Before writing code, show me the intake, two architecture options with a
recommendation, and an ordered task plan with the check for each task.
```

The agent should read `SKILL.md`, then only the pages the task needs. For a
new application it also follows `references/method/new-project-workflow.md`.
It uses `templates/acceptance-criteria.md` and
`templates/implementation-plan.md` for the two documents it returns.

Do not accept "I will use a modern stack" as a technology choice. Ask for the
constraint that decides it, the alternatives rejected, and the reason.

## 3. Work on an existing project

```text
Use the universal-software-engineering skill.

Repository: <path>.
Problem: <the exact symptom, error text or request>.

Read the build files, entry points and tests before proposing a change.
Tell me the baseline command that proves the current behaviour, then the
smallest change that fixes it. Show the failing check before the fix and the
same check passing after it.
```

The first useful output is not a patch. It is the set of files and commands
the agent inspected, and the check that will fail now and pass later.

For a defect, the agent must reproduce it first. See
`references/quality/debugging.md`. A fix without a reproduction is a guess.

## 4. The loop

| Step | The agent produces | You check |
| --- | --- | --- |
| Intake | Goal, non-goals, platforms, constraints, definition of done | It matches what you asked |
| Recon | Build system, entry points, tests, conventions, commands | Files and commands are real |
| Design | One approach, alternatives rejected, blast radius | The reason is a constraint, not fashion |
| Plan | Ordered tasks, each with its own check | Each task is small enough to test |
| Implement | Small diff in local style | No unrelated edits |
| Verify | Build, tests and one runtime observation | The claimed check exists and passed |
| Report | What changed, what ran, what did not | Limitations are named, not hidden |

For a one-line fix, only Recon, Implement, Verify and Report apply.

## 5. Context budget

Keep `SKILL.md` in context. Read one to three reference pages per task. Do not
load the corpus, the labs or the phase reports to do normal project work.

| Task | Read |
| --- | --- |
| New application | `references/method/new-project-workflow.md`, then one application-type page |
| Unfamiliar repository | `references/method/repository-analysis.md` |
| Large repository or monorepo | `references/method/repository-analysis.md`, `references/autonomy/large-repositories.md` |
| Bug or crash | `references/quality/debugging.md` |
| Test strategy | `references/quality/testing.md` |
| Performance | `references/quality/performance.md` |
| Release | `references/project-lifecycle/release-engineering.md` |
| Language detail | The matching page in `references/languages/` |
| Platform detail | The matching page in `references/operating-systems/` or `references/linux/` |

If the agent opens ten pages before it has read the project, stop it. That is
a sign it is searching for a plan instead of inspecting the code.

## 5a. Give the project its own rules once

Freebuff reads `AGENTS.md` at the start of every chat. Put the project facts
there that you do not want to repeat: the build command, the test command, the
format command, the runtime version, the directories that must not be touched
and any convention the code does not make obvious. Keep it short and factual.
The skill supplies the method; `AGENTS.md` supplies the local commands.

## 6. When a session ends at the limit

The next session starts with no memory of the chat. Keep the state on disk in
the project:

1. Write `PLAN.md` from `templates/implementation-plan.md`. Mark finished
   tasks with the command and result that proved them.
2. Put the exact verification command in the file. Do not write "tests pass"
   without the command and its output.
3. Start the next session with:

```text
Use the universal-software-engineering skill.
Read PLAN.md and the repository state. Continue at the first unfinished task.
Re-run its check before you change code. Do not redo finished tasks.
```

A plan file plus a clean `git status` is enough to resume. A summary in the
chat is not, because the next session cannot read it.

## 7. What the skill does not do

- It does not install packages, deploy, publish, push or change system
  settings without your approval. Those actions are separated from local work.
- It does not claim a platform was tested when it was only cross-compiled.
- It does not claim a feature works because the build passed.
- It does not replace the project's own conventions with its preferences.
- It does not include a hosted CI account, a publisher certificate or a
  production environment. Those are choices for your project.

## 8. Troubleshooting

| Symptom | Check |
| --- | --- |
| The skill is not in the slash menu | `.agents/skills/universal-software-engineering/SKILL.md` exists and the project was opened after the copy |
| The agent ignores the skill | Name it in the first message, or start it from the slash menu |
| The agent reads too much | Tell it to read `SKILL.md` plus one page, then inspect the repository |
| The agent proposes a rewrite | Ask for the constraint that forbids the current stack, and for the cost of the change |
| A claim looks too strong | Ask for the command, the environment and the observed result |
| The account upload is rejected | Use the project install; the full corpus exceeds the account limits |

## 9. Prove the skill works

Two commands check the corpus in its source checkout:

```bash
node scripts/validate.mjs
node scripts/check-routing.mjs
```

The installer does not ship the lab, evaluation or report trees, so run these
checks in the skill's source checkout, not in the installed copy. Paths to
those directories are worked examples from the source repository.

Three independent projects in `evaluations/skill-scenarios/` show the skill
used outside its own application: a PySide6 desktop timer, a Node.js web
application with SQLite, and an SDL2 native game plugin with a versioned ABI.
Each has a `RESULTS.md` with the commands and the measured result.
