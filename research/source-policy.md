---
title: "Source policy: what this corpus cites and how claims are graded"
topic: "research/source-policy"
scope: "Source hierarchy, claim labels, citation format and freshness rules"
status: verified
last_verified: 2026-12-04
confidence: high
sources: []
related:
  - references/engineering/method/evidence-and-reporting.md
  - research/version-ledger.md
---

# Source policy

The corpus is written to be used during real work, where a wrong command costs
an hour and a wrong security claim can cost much more. This page defines what
counts as evidence and how uncertainty is written down.

## Source hierarchy

Use the highest tier that actually answers the question.

| Tier | Source | Use for | Caveat |
| --- | --- | --- | --- |
| 1 | The code in the repository, lockfiles, resolved tool versions | What this project does | May itself be wrong or outdated |
| 2 | Language specification, RFC, W3C/WHATWG standard, POSIX | Guaranteed semantics, protocol behaviour | Slow to read; may lag implementations |
| 3 | Official documentation for a specific release | APIs, flags, configuration, support windows | Version-bound; check the version selector |
| 4 | Maintainer repositories, release notes, changelogs, migration guides | What changed and when | Notes describe intent, not always behaviour |
| 5 | Vendor knowledge bases and platform docs (Microsoft Learn, Apple Developer, Android Developers, kernel docs) | Platform integration and packaging | Some pages are old; check the "applies to" line |
| 6 | High-quality secondary references, books, conference talks | Explanation and trade-offs | Verify version-sensitive details |
| 7 | Community answers, forum posts, blog tutorials | Practical symptoms and workarounds | Never the sole basis for a security or data-integrity decision |

Never cite a page you did not open. A search result snippet is not a source.

## Claim labels

When a claim affects a decision, label it in prose:

- **Observed** — reproduced here, with the command and environment.
- **Documented** — stated by an official source for a named version.
- **Standard** — normative in a specification.
- **Inferred** — reasoned from the above, not directly stated.
- **Convention** — common practice, not a requirement.
- **Unknown** — not established; name what would settle it.

The labels matter most in three places: performance numbers, security
properties, and "supported platform" claims.

## Citation format in pages

- Frontmatter `sources` is the machine-readable list: canonical URLs only.
- In the body, name the document and the relevant section, for example
  "the Rust Reference, *Destructors*" or "RFC 9113 §6.5.2".
- Version-specific claims carry the version and the date checked, for example
  "Rust 1.85 stabilised edition 2024 (verified 2026-12-04)".
- Do not paste long quotations. Paraphrase and link. Short quoted phrases are
  acceptable when the exact wording is the point.

## Freshness

| Claim type | Re-check trigger |
| --- | --- |
| Language edition or major version feature | New major release, or before a migration recommendation |
| Framework API and configuration | When the project upgrades, or the docs version selector changes |
| Support window (OS, runtime, framework) | At planning time and before a release |
| Package or installer format | When the target OS ships a new release |
| Security guidance | When the threat model, dependency or CVE landscape changes |
| Benchmark numbers | Every time they are used to justify work; re-measure on the target |

Anything that cannot be re-checked cheaply is written as a mechanism plus a
verification command, not as a hard-coded fact.

## Prohibited content

- Invented commands, flags, API names, error codes or version numbers.
- Credentials, tokens, private keys, internal hostnames or personal data.
- Exploit code, evasion techniques or instructions for attacking systems the
  reader does not own. Defensive explanation of a vulnerability class is fine;
  a working weaponised exploit is not.
- Instructions that bypass licence terms, code-signing checks, DRM, rate limits
  or access controls.
- Claims that a check passed when it was skipped, mocked past the real system,
  or run on a different platform than the one claimed.

## When sources conflict

State both, name the versions they apply to, and prefer the behaviour you can
reproduce. If reproduction is impossible, mark the page `needs-review` and add
the question to `research/research-queue.md`. Do not average two answers into a
third that neither source supports.
