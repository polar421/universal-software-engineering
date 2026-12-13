---
title: "Research procedure: verifying a claim and adding a technology"
topic: "research/research-procedure"
scope: "Repeatable procedure for checking versions, adding a page, and keeping the corpus current"
status: verified
last_verified: 2026-12-04
confidence: high
sources:
  - https://www.rfc-editor.org/
related:
  - research/source-policy.md
  - research/authoring-guide.md
  - research/version-ledger.md
---

# Research procedure

The corpus is meant to grow. This page is the repeatable method for checking a
fact, adding a technology and retiring a stale page, so that growth does not
quietly turn into a pile of plausible-sounding prose.

## Verifying one version-sensitive fact

1. **Locate the primary document.** Language reference, official manual for the
   release, release notes, support policy. Not a tutorial, not a search snippet.
2. **Confirm the version applies.** Check the documentation version selector or
   the release note heading. "Latest" documentation may describe a version the
   project does not run.
3. **Find the exact statement.** Record the section name and URL. If the page
   has no anchor, quote the heading and the sentence in your notes.
4. **Reproduce if cheap.** `tool --version`, `tool --help`, a five-line program,
   or an inspection of the installed package beats any prose.
5. **Write it down with a date and a re-check command** in
   `research/version-ledger.md`. Include the limitation: "documented only" or
   "reproduced on <OS/arch>".
6. **Only then use it in a page**, with the qualifier "as of <version>".

If steps 1–3 fail, do not guess. Either write the durable mechanism without the
version-specific detail, or mark the page `needs-review` and add the question to
`research/research-queue.md`.

## Adding a language page

A language deserves its own page when at least three of these are true:

- It is used for real production work, not only teaching or research.
- It has a distinct toolchain, package manager or build model.
- It has platform-specific packaging or interop rules that readers get wrong.
- It has a memory, concurrency or type model that changes how code is designed.
- The corpus already gets questions about it.

Otherwise add a row to `references/languages/catalog/language-catalog.md` with a link to
the official documentation. That is honest coverage, not a gap to hide.

Page outline for a language (adapt, do not pad):

1. What it is for, and where it is a poor fit.
2. Toolchain install per platform (Linux distributions, Windows, macOS).
3. Project layout and build/package commands.
4. Dependency management and lockfiles.
5. Language model that matters: types, memory, errors, concurrency, async.
6. Testing, formatting, linting, static analysis.
7. Interop and FFI with C/C++/other runtimes.
8. Linux and Windows specifics, including packaging and cross-compilation.
9. Debugging and profiling tools.
10. Failure modes and security notes.
11. Verification commands.
12. Sources and related pages.

Keep it under ~420 lines. If a language needs more, split it (for example Rust
has separate pages for async/FFI and GUI).

## Adding a framework or platform page

Record, for each framework:

| Field | Why it matters |
| --- | --- |
| Official docs URL and source repository | Verification and issue archaeology |
| Current stable line, verified date | Prevents recommending removed APIs |
| Licence | Qt/LGPL, Electron/MIT, and commercial licences change adoption |
| Supported targets | Linux, Windows, macOS, mobile, web, embedded |
| Toolchain and build output | What the reader must install and ship |
| Packaging story | Flatpak/AppImage/deb, MSI/MSIX, store rules |
| Accessibility and i18n support | A hard requirement in many products |
| Known limits | Binary size, startup, GPU requirements, platform gaps |
| Maturity signal | Release cadence, issue responsiveness, LTS policy |

Do not rank frameworks globally. Rank them for a stated constraint, and say what
constraint the ranking assumes.

## Freshness review

Run this quarterly, or when a major dependency changes:

1. Open `research/version-ledger.md`; re-check every row whose review date has
   passed.
2. For each page marked `needs-review`, either fix it or state the blocker.
3. Check that each linked official URL still resolves and still describes the
   same version line. A moved page is a broken citation even if the content is
   unchanged.
4. Remove claims about end-of-life versions, or move them to a clearly labelled
   legacy note.
5. Update `last_verified` only for pages actually re-read.

## Validation after any change

```bash
node scripts/build-index.mjs
node scripts/validate.mjs
python3 scripts/validate_frontmatter.py
```

The build must be clean before the change counts as done. A warning about a
long page without a Contents section is a prompt to add navigation, not a
failure to ignore.

## Research queue

Open questions are tracked in `research/research-queue.md` with a priority, the
page affected, and the evidence that would close them. The queue exists so that
"we should check that someday" becomes a specific, checkable task instead of a
vague feeling that the corpus might be stale.
