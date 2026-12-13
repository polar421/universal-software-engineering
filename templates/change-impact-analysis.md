---
title: "Template: change impact analysis"
topic: "templates/change-impact-analysis"
scope: "Map the blast radius of a change across code, API, data, configuration, tests, operations and packaging before editing"
status: verified
last_verified: 2026-12-06
confidence: high
sources: []
related:
  - references/engineering/autonomy/requirements-and-planning.md
  - references/engineering/autonomy/large-repositories.md
  - templates/risk-assessment.md
---

# Change impact analysis

Fill this in before editing. "No impact" requires a search command and a result,
not a feeling.

## Change summary

<One sentence: what changes, for whom, and why.>

## Code surface

| Module / file | Why it changes | Direct / indirect | Owner |
| --- | --- | --- | --- |
| | | | |

Search commands used:

```fish
rg -n '<symbol>' .
rg -n '<route or config key>' .
```

## Public contract

| Contract | Before | After | Compatibility |
| --- | --- | --- | --- |
| HTTP route / status | | | unchanged / additive / breaking |
| JSON field | | | |
| CLI flag | | | |
| Library export | | | |
| File format | | | |

## Data and schema

| Item | Impact | Migration | Rollback |
| --- | --- | --- | --- |
| Table / column | | | |
| Index / constraint | | | |
| Backfill | | | |
| Backup | | | |

Test old data → new schema, not only empty → new schema.

## Configuration

| Key | Default | Required? | Secret? | Failure if absent |
| --- | --- | --- | --- | --- |
| | | | | |

## Tests

| Existing test | Effect | Action |
| --- | --- | --- |
| | unchanged / update / delete | |
| New test | Risk covered | Command |
| | | |

## Operations and packaging

- Build: unchanged / changed (command)
- Artefact: unchanged / changed (path, hash)
- Install / upgrade / uninstall:
- Monitoring / alerts:
- Runbook:
- Rollback:

## Documentation

- [ ] README / usage
- [ ] API / schema reference
- [ ] Changelog
- [ ] ADR if consequential
- [ ] Runbook / release notes

## Unaffected, with evidence

| Area | Why unaffected | Evidence |
| --- | --- | --- |
| | | search / test / type check |

## Open questions

| Question | Why it matters | How to settle |
| --- | --- | --- |
| | | |
