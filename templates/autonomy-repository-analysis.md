---
title: "Template: autonomous repository analysis"
topic: "templates/autonomy-repository-analysis"
scope: "The 13-section report produced before changing an unfamiliar repository, with verified facts separated from assumptions"
status: verified
last_verified: 2026-12-06
confidence: high
sources: []
related:
  - references/engineering/autonomy/repository-intelligence.md
  - templates/project-analysis.md
---

# Autonomous repository analysis

Use this when the repository is unfamiliar or larger than the context. Every
fact names a file or command. Every unknown is listed in section 12.

## 1. Project overview

<What it does, licence, pinned revision, snapshot method.>

## 2. Languages and frameworks

| Language / format | Files | Role | Evidence |
| --- | --- | --- | --- |
| | | source / test / config / generated | |

State exclusion rules for vendored and generated trees.

## 3. Architecture

```text
<entry> -> <layer> -> <layer> -> <store>
```

| Layer / package | Responsibility | Depends on |
| --- | --- | --- |
| | | |

Label each statement verified or inferred.

## 4. Important modules

| Module | Responsibility | Fan-in | Risk |
| --- | --- | --- | --- |
| | | | |

## 5. Entry points

| Path | Kind (CLI/server/job/library) | Invocation | Verified |
| --- | --- | --- | --- |
| | | | file exists / command |

## 6. Build and test commands

| Purpose | Command | Source | Executed? |
| --- | --- | --- | --- |
| install | | | |
| build | | | |
| test | | | |

## 7. Dependency inventory

| Dependency | Direct / transitive | Version | Pinned? | Purpose |
| --- | --- | --- | --- | --- |
| | | | | |

Include system tools and container images.

## 8. Configuration requirements

| Variable / file | Required | Default | Secret? | Read at |
| --- | --- | --- | --- | --- |
| | | | | |

## 9. Security-sensitive components

| Component | Risk | Evidence |
| --- | --- | --- |
| parser / subprocess / SQL / auth / file IO | | |

## 10. Existing tests

| Level | Count / location | Runner | CI |
| --- | --- | --- | --- |
| unit | | | |
| integration | | | |
| end-to-end | | | |

## 11. Known risks

| Risk | Consequence | Evidence | Suggested next step |
| --- | --- | --- | --- |
| | | | |

## 12. Unverified assumptions

| Assumption | Why unverified | How to settle |
| --- | --- | --- |
| | toolchain absent / history excluded / no credentials | |

## 13. Recommended next steps

1. <Smallest verification that would reduce the most uncertainty.>
2. <First safe change, if any.>
3. <What not to touch yet.>
