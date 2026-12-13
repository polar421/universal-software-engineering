---
title: "Authoring guide: how pages in this corpus are written"
topic: "research/authoring-guide"
scope: "Required structure, style, evidence rules and quality bar for every page"
status: verified
last_verified: 2026-12-04
confidence: high
sources: []
related:
  - research/source-policy.md
  - research/research-procedure.md
---

# Authoring guide

Read this before adding or rewriting a page. The corpus is only useful if a page
can be trusted without reading the whole corpus, and if two pages do not give
contradictory instructions.

## Page shape

Every reference page starts with frontmatter:

```yaml
---
title: "Short human title"
topic: "domain/page-name"
scope: "One sentence: the question this page answers"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://example.org/official-docs
related:
  - references/engineering/method/engineering-workflow.md
---
```

Rules for the fields:

- `topic` mirrors the path without `references/` and `.md`.
- `status` is one of `verified`, `researched`, `needs-review`, `draft`.
  `verified` means the page's structure, links and any executable example were
  checked during this build. It does not mean every claim was independently
  reproduced; say what was checked in the page's verification section.
- `confidence` is `high`, `medium` or `low`. Use `medium` when the material is
  version-sensitive, platform-conditional or drawn from secondary sources.
- `sources` lists only URLs that were actually consulted or are the canonical
  documentation for the page's subject. No invented URLs, no search-result
  links that were never opened, no vendor marketing pages as the only source.
- `related` lists at most four sibling pages. Link, do not duplicate.

Then the body:

1. **Opening paragraph (2–5 sentences).** What this area is, what decision the
   page supports. No history lesson, no "in today's fast-moving world".
2. **When to use this page.** Three to six bullets naming concrete tasks and
   the neighbouring page to read instead when the task belongs there.
3. **The model.** The mechanism that explains the behaviour: how the runtime,
   toolchain, OS or protocol actually works. This is the part that survives
   version changes. Include a diagram or table when relationships matter.
4. **Working knowledge.** The practical core: commands, configuration,
   project layouts, code examples. Prefer several small, correct examples over
   one large program. Every command must be runnable as written, with the
   distribution, shell or OS stated where it differs.
5. **Platform notes** (for anything that runs on more than one OS). Linux,
   Windows and macOS differences that change the code or the build. State the
   package names per distribution family where they differ.
6. **Failure modes and pitfalls.** What actually goes wrong, the symptom, the
   cause, the fix. This section is where most of the page's value lives.
7. **Verification.** How to prove the thing works: commands to run, what
   output distinguishes success from failure, what cannot be checked locally.
8. **Sources.** Canonical documentation links, with the version or access date
   when the claim is version-sensitive. Prose citations are fine; keep the
   frontmatter list authoritative.
9. **Related.** Two to four links with a reason to follow each.

Target 220–420 lines. A page over 300 lines needs a short table of contents
after the opening paragraph. A page under 150 lines is usually a catalog row,
not a reference page.

## Style

- Write in the imperative for instructions ("run", "check", "do not"), and in
  the present tense for mechanism ("the linker resolves...").
- Be specific. "Use the package manager" is filler; `pacman -S rustup` is not.
- Explain *why* a rule exists. A reader who understands the reason can handle
  the case the page did not enumerate.
- Distinguish **must** (correctness or safety), **should** (default practice),
  and **may** (a valid option). Avoid decorative capital letters.
- Tables for comparisons and decision criteria; prose for reasoning. Do not put
  paragraphs inside table cells.
- Label anything unstable: "as of <version>", "verify with `<command>`",
  "distribution-dependent".
- Never invent a version number, flag, API name, error code, benchmark result,
  release date or quotation. If unsure, omit the specific and describe how to
  find it.
- No filler sections ("Introduction", "Conclusion", "Best practices" with no
  specifics), no motivational prose, no repeated overview of the same topic
  across pages.

## Accuracy rules

1. Prefer, in order: the checked-out code and resolved versions; the language
   or platform specification; official maintainer documentation for the
   relevant release; high-quality secondary references; community reports.
2. A claim that will age gets a date and, where possible, the command that
   re-checks it.
3. When sources disagree, say so and explain which applies to which version.
   Do not silently pick one.
4. Examples that were not executed are described as such. "This compiles" is
   only written after compiling it.
5. Do not describe a platform as supported because a build exists. Support
   means the feature runs there and was tested there.

## Coverage honesty

It is better to have a precise page on the common path plus a named gap than a
vague page that appears complete. Use the phrase "not covered here" and point to
the official documentation. The catalog exists so that a language without a
dedicated page is still findable and clearly labelled as a summary.

## Review checklist

Before committing a page:

- [ ] Frontmatter parses; `topic` matches the path; date is today.
- [ ] The page answers the question in its `scope`, and nothing else.
- [ ] Every command names its shell/OS assumptions and uses real flags.
- [ ] At least one worked example or project layout is included.
- [ ] Failure modes are concrete: symptom → cause → fix.
- [ ] Verification section names an observable result.
- [ ] Links resolve; sources are canonical; no placeholder URLs.
- [ ] No duplicated section that belongs in a linked page.
- [ ] No unfinished-marker text, placeholder prose or invented credentials.
- [ ] Runs `node scripts/validate.mjs` cleanly.
