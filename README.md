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

## Use with Freebuff

```bash
git clone https://github.com/polar421/universal-software-engineering.git
cd universal-software-engineering
mkdir -p /path/to/project/.agents/skills/universal-software-engineering
cp -r SKILL.md references indexes templates research \
  /path/to/project/.agents/skills/universal-software-engineering/
```

Freebuff Desktop and the CLI read `.agents/skills` in the project. Restart the
app and start a new chat.

## Use with Codex

Codex reads the same `.agents/skills` folder, in the working folder and its
parents up to the repository root, and `~/.agents/skills` for every project.
The Freebuff install above also works in Codex; do not make a second copy.

Start Codex in the project root. Run `/skills` to confirm the skill appears,
then type `$universal-software-engineering` to select it. Codex can also choose
it when the request matches the description. If it does not appear, restart
Codex.

For every project, copy the folder to `~/.agents/skills/`:

```bash
SKILL=/path/to/universal-software-engineering
mkdir -p ~/.agents/skills/universal-software-engineering
cp -r "$SKILL"/SKILL.md "$SKILL"/references "$SKILL"/indexes \
  "$SKILL"/templates "$SKILL"/research \
  ~/.agents/skills/universal-software-engineering/
```

Codex documentation: <https://developers.openai.com/codex/skills>

## Use with Claude Code

Claude Code reads `.claude/skills` in the project and `~/.claude/skills` for
every project. It does not read `.agents/skills`, so make a second copy in its
own folder:

```bash
SKILL=/path/to/universal-software-engineering
mkdir -p /path/to/project/.claude/skills/universal-software-engineering
cp -r "$SKILL"/SKILL.md "$SKILL"/references "$SKILL"/indexes \
  "$SKILL"/templates "$SKILL"/research \
  /path/to/project/.claude/skills/universal-software-engineering/
```

For every project, use `~/.claude/skills/universal-software-engineering/` as
the destination. Start Claude Code in the project, then run
`/universal-software-engineering`, or describe the task and let it select the
skill. Run `/skills` to confirm it appears. Use the full folder, not the
one-file account edition, so the reference pages are on disk.

Claude Code documentation: <https://code.claude.com/docs/en/skills>

## Use in every chat

Upload `remote-edition/SKILL.md` in **Settings -> Skills -> Upload**. It is one
file, about 36 KB, inside the 100-file and 2.5 MB limits. It keeps the method
and fetches pages from the pinned commit when a task needs them, so it needs
network access. If a fetch fails, it stops and reports the URL. See
`remote-edition/README.md`.

## Licence

Provided for use with Freebuff. Third-party documentation remains under its own
licence.
