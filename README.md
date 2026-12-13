# Universal Software Engineering

A knowledge base for AI coding agents that must write, review and ship software
on real machines. `SKILL.md` is the entry point: operating rules, the work loop,
routing tables, cross-cutting rules, and the verification and reporting
contracts.

**Account skill:** upload `remote-edition/SKILL.md`, not the root `SKILL.md`.
The root file is the local edition for project installs.

## Contents

- `SKILL.md` — local edition; every path is relative to this repository.
- `references/` — 205 pages: method, languages, operating systems, application
  types, web, backend, data, AI, quality, delivery and operations.
- `indexes/` — lookup tables for languages, frameworks, systems and tools.
- `templates/` — output formats for plans, reviews, tests, releases and reports.
- `research/` — authoring policy, source policy and verification ledgers.
- `remote-edition/SKILL.md` — one-file account edition.

The `labs/`, `evaluations/`, `reports/`, `scripts/` and `DASHBOARD.md` paths
named inside the corpus are history from the source repository. They are not
published here.

## Use in a project

```bash
git clone https://github.com/polar421/universal-software-engineering.git
mkdir -p /path/to/project/.agents/skills/universal-software-engineering
cp -r universal-software-engineering/{SKILL.md,README.md,references,indexes,templates,research} \
  /path/to/project/.agents/skills/universal-software-engineering/
```

Freebuff Desktop and the CLI read `.agents/skills` in the project. Restart the
app and start a new chat.

## Use in every chat

Upload `remote-edition/SKILL.md` in **Settings -> Skills -> Upload**. It is one
file, about 35 KB, inside the 100-file and 2.5 MB limits. It keeps the method
and fetches pages from the pinned commit when a task needs them, so it needs
network access. If a fetch fails, it stops and reports the URL. See
`remote-edition/README.md`.

## Licence

Provided for use with Freebuff. Third-party documentation remains under its own
licence.
