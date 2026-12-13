---
title: "Production supply-chain security: advisories, SBOMs, signing and provenance"
topic: "engineering/production/supply-chain-security"
scope: "Produce, verify and retain release supply-chain evidence: vulnerability triage, SBOMs, artifact signatures, provenance attestations, reproducible builds and compromised-package response"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://slsa.dev/spec/v1.0/
  - https://slsa.dev/provenance/v1
  - https://cyclonedx.org/specification/overview/
  - https://spdx.dev/use/specifications/
  - https://docs.sigstore.dev/cosign/overview/
  - https://theupdateframework.io/
  - https://osv.dev/
  - https://securityscorecards.dev/
  - https://www.cisa.gov/sbom
related:
  - references/engineering/repository/dependency-engineering.md
  - references/engineering/security/advanced-security.md
  - references/engineering/production/application-security.md
  - references/engineering/deployment/advanced-build-release.md
  - references/engineering/repository/ci-cd-release.md
---

# Production supply-chain security

A released artifact is the product of source code, dependencies, build tools,
base images, CI credentials and the machines that assembled them. An attacker
who compromises any link can produce something that looks like your software and
runs with your authority. Supply-chain security is the evidence that the
artifact you deploy is the artifact you intended to build, from the inputs you
reviewed, with no unexplained code.

This page owns the **release evidence and verification layer**: advisory
analysis, SBOMs, signatures, provenance, reproducible-build checks and the
response to a compromised package. The repository-level dependency lifecycle —
resolution, semver, lockfiles, upgrade planning and licence policy — belongs to
`references/engineering/repository/dependency-engineering.md`; the application abuse tests
are in `references/engineering/production/application-security.md`. Read those first when the
question is which version to choose or how to test the application.

A supply-chain claim is only as strong as its verification. A signed SBOM that
nobody checks does not protect a deployment. A CycloneDX file assembled by hand
is an inventory document, not a generated SBOM. A pipeline that prints
"SLSA level 3" without a build platform's provenance and policy is making a
claim it cannot support.

## When to use this page

- A release includes third-party dependencies, container base images or build
  plugins.
- An advisory lands and you need to decide whether the affected package is
  reachable and exploitable in your deployment.
- You need to produce an SBOM, sign an artifact, or verify a signature before
  deployment.
- A customer, regulator or internal policy asks for provenance or a software
  bill of materials.
- You are designing an update mechanism or responding to a compromised package.
- An evaluation claims supply-chain coverage and you need to see whether it
  generated and verified evidence or only described the tools.

## When not to use this page

- The dependency graph is not locked or resolved. Fix the build inputs first; an
  SBOM of a floating graph is a snapshot of an unreproducible state.
- The artifact is not identifiable. A mutable tag such as `latest` cannot be
  signed or promoted meaningfully; produce a digest first.
- The task is application authorization or injection testing. Use
  `references/engineering/production/application-security.md`.
- You need a legal licence opinion. This page covers licence inventory and
  policy gates, not legal advice.

## Contents

- [Workflow](#workflow)
- [1. The supply-chain threat model](#1-the-supply-chain-threat-model)
- [2. Vulnerability analysis and reachability triage](#2-vulnerability-analysis-and-reachability-triage)
- [3. SBOMs that are actually useful](#3-sboms-that-are-actually-useful)
- [4. Artifact signing and verification](#4-artifact-signing-and-verification)
- [5. Provenance and SLSA](#5-provenance-and-slsa)
- [6. Reproducible builds](#6-reproducible-builds)
- [7. Secret scanning and build credentials](#7-secret-scanning-and-build-credentials)
- [8. Dependency confusion and typosquatting](#8-dependency-confusion-and-typosquatting)
- [9. Update and dependency lifecycle policy](#9-update-and-dependency-lifecycle-policy)
- [10. Responding to a compromised package](#10-responding-to-a-compromised-package)
- [11. Local mechanics versus hosted attestation](#11-local-mechanics-versus-hosted-attestation)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)

## Workflow

1. **Lock the inputs.** Commit the lockfile, pin the toolchain and base image,
   and record the source revision.
2. **Inventory the graph.** Generate an SBOM from the resolved environment and
   image, not from a hand-written list.
3. **Triage advisories.** Match affected versions, then establish reachability
   and exploitability in your deployment.
4. **Build once, identify the digest.** Build from the locked inputs; record the
   artifact digest and build environment.
5. **Sign and attest.** Sign the digest and produce provenance that names the
   builder, inputs and invocation.
6. **Verify before deploy.** Enforce signature/provenance policy in the
   deployment path, not only in a report.
7. **Test reproducibility.** Rebuild from the same inputs and compare the
   artifact digest where the toolchain supports it.
8. **Respond and rotate.** If a dependency or signing key is compromised, freeze,
   identify exposure, rebuild from known-good inputs and rotate credentials.

## 1. The supply-chain threat model

| Threat | Example | Control | Verification |
| --- | --- | --- | --- |
| Compromised maintainer | Malicious release of a popular package | Lockfile, review, SBOM diff, staged updates | New version appears in SBOM and review |
| Typosquatting | `reqeusts` instead of `requests` | Name allowlist/review, registry policy | Lockfile contains only approved names |
| Dependency confusion | Private package name resolved from public registry | Scoped names, private registry first, `--index-url` policy | Resolver log and package source |
| Malicious install script | Post-install hook reads credentials | Disable scripts, isolate build, least privilege | Build log shows no script execution |
| Compromised build runner | Attacker modifies artifact after tests | Hermetic build, provenance, signed digest | Provenance builder matches policy |
| Artifact substitution | Mutable tag points to a different image | Deploy by digest, verify signature | Registry digest and signature |
| Signing-key theft | Attacker signs a malicious update | HSM/keyless identity, threshold, rotation | Signature identity and transparency log |
| Rollback/freeze attack | Old vulnerable version replayed | Version monotonicity, timestamp metadata | Client rejects lower version |
| Secret leak in build | Token in logs or image layer | Secret scanning, masking, short-lived creds | Scan and log inspection |
| Malicious transitive update | Deep dependency changes behavior | Lockfile, SBOM diff, tests | Diff review and regression suite |

Draw the build path: developer workstation → source host → CI runner → cache →
artifact registry → deployment. Mark where credentials, write access and
untrusted code exist. The weakest link is often a long-lived registry token or a
CI workflow that any contributor can modify.

## 2. Vulnerability analysis and reachability triage

An advisory match is a lead, not a confirmed exploitable vulnerability. Start
with the resolved graph, not the manifest's declared ranges.

Typical commands:

```bash
# Python: audit the resolved requirements or an environment
pip-audit -r requirements.txt --format json --output audit.json
pip-audit --local --format json

# Node: audit the lockfile, including transitive packages
npm audit --json > npm-audit.json

# Rust
cargo audit --json > cargo-audit.json

# Multi-ecosystem / container scanning (if available)
osv-scanner --lockfile=package-lock.json --format json
osv-scanner --docker image:registry.example/app@sha256:...
```

Use authoritative advisory sources: OSV, the GitHub Advisory Database, the
ecosystem's own advisory feed and vendor notices. Record the advisory ID,
affected ranges, fixed version, CVSS vector and the package's role.

Triage table:

| Question | If no | If yes |
| --- | --- | --- |
| Is the affected version in the deployed artifact? | Not exposed by this artifact; document | Continue |
| Is the vulnerable code reachable from an untrusted input? | Lower priority; still plan upgrade | High priority |
| Is the feature enabled in production? | Contain/disable if possible | Exploit path likely |
| Does the deployment have compensating controls? | Assume exploitable | Verify the control with a test |
| Is a fixed version available and compatible? | Mitigate/backport | Patch and regression test |
| Is exploitation observed? | Remediate on SLA | Incident response and credential rotation |

Severity policy must be contextual. A critical CVSS in an unused image layer is
not the same as a medium flaw on the public login path. Do not suppress a finding
because a scanner cannot prove reachability; record the reasoning and the
evidence. Conversely, do not call a finding remediated because the package was
upgraded in the manifest but the lockfile still resolves the old version.

Use VEX (Vulnerability Exploitability eXchange) only when you can state the
product, version, status and justification. A VEX assertion is a claim that can
be audited.

## 3. SBOMs that are actually useful

An SBOM lists components and their relationships. CycloneDX and SPDX are the
common formats; both can represent packages, versions, identifiers, licences and
dependencies.

| Format | Strength | Typical use |
| --- | --- | --- |
| CycloneDX | Security-oriented, components/services/vulnerabilities, broad tooling | Release inventory, VEX, dependency graphs |
| SPDX | Licence and compliance heritage, rich package/file model | Licence review, regulatory exchange |

Generate the SBOM in the build, after dependencies are resolved:

```bash
# Python environment (CycloneDX)
cyclonedx-py environment --output-file sbom.cdx.json --of json

# Node project
npx @cyclonedx/cyclonedx-npm --output-file sbom.cdx.json

# Container image (tool-dependent)
syft registry.example/app@sha256:... -o cyclonedx-json > image-sbom.cdx.json
```

A useful SBOM has:

- a stable `bom-ref` and a document identity (`serialNumber`);
- every component's name, version and package URL (`purl`) where available;
- direct and transitive relationships (dependency graph), not a flat list;
- licences with SPDX identifiers where known;
- the container base image and OS packages, not only application packages;
- a timestamp and the source/build identity;
- a signature or attestation when it is used as release evidence.

Store the SBOM with the artifact digest, not in a separate wiki that drifts. On
every release, diff the SBOM: new packages, removed packages, version changes
and licence changes. An SBOM that is generated but never compared cannot detect
a malicious transitive addition.

Limits: an SBOM does not prove the code is safe, that the package was not
tampered with, or that the listed version is what executes at runtime. It is an
inventory. Pair it with signatures, provenance and runtime verification.

## 4. Artifact signing and verification

Sign the artifact **digest**, not a mutable tag. Verification must happen in the
deployment path and fail closed.

GPG detached signature (widely available, offline):

```bash
gpg --batch --yes --detach-sign --armor \
  --local-user "$RELEASE_KEY" \
  --output app.tar.gz.asc app.tar.gz

gpg --batch --verify app.tar.gz.asc app.tar.gz
sha256sum app.tar.gz
```

Cosign (container/artifact signing and attestations):

```bash
cosign sign --key cosign.key \
  registry.example/app@sha256:0123456789abcdef...

cosign verify --key cosign.pub \
  registry.example/app@sha256:0123456789abcdef...
```

Key management:

- Prefer short-lived workload identity/keyless signing where the platform
  supports it; a long-lived private key on a build runner is a high-value target.
- If using keys, store them in an HSM/KMS or hardware token, restrict who can
  use them, require multiple approvers for release keys, and publish a rotation
  and revocation procedure.
- Sign the digest and metadata; a signature over a tag can be replayed when the
  tag moves.
- Record the signing identity and verification policy. "Signed" without "signed
  by whom, with which key, and what was verified" is not a control.
- Verify signatures before execution/install, not only during CI. A deployment
  system that trusts any digest from the registry has bypassed the signature.

Signatures provide integrity and authenticity, not confidentiality. They do not
hide the artifact, and a valid signature does not mean the signed code is free of
vulnerabilities.

## 5. Provenance and SLSA

Provenance describes how an artifact was built: the builder, source repository,
revision, build invocation, parameters and materials. SLSA defines levels for
increasing build integrity.

| SLSA level | Build requirement (summary) | What it supports |
| --- | --- | --- |
| 1 | Build process documented; provenance exists | Basic traceability |
| 2 | Hosted build service; signed provenance | Tamper resistance beyond a developer machine |
| 3 | Hardened, isolated build platform; non-falsifiable provenance | Stronger resistance to build-system compromise |
| 4 | Two-party review, hermetic/reproducible build | Highest confidence in inputs and output |

The levels are cumulative and depend on the exact track/spec version. Do not say
"SLSA 3" because a pipeline generates a JSON file. Level 3 requires a qualified
build platform, isolation and provenance that the producer cannot forge. Level 4
adds hermeticity and review properties that many pipelines do not meet.

Provenance should answer:

- Which source repository and commit?
- Which builder identity and version?
- Which command, parameters and environment?
- Which dependencies/materials, by digest?
- When was it built, and what policy approved it?
- Is the provenance signed, and can the consumer verify it?

In-toto-style attestations and Sigstore's `cosign attest` can attach a predicate
to an artifact. The deployment policy should verify the predicate type, builder
identity, source repository and digest before admitting the artifact. A
provenance file stored next to the artifact but never checked is documentation.

## 6. Reproducible builds

A reproducible build produces the same artifact digest from the same source and
toolchain, independent of build time, path, user or ordering. It is a strong
check against hidden modifications.

Sources of nondeterminism:

| Source | Example | Mitigation |
| --- | --- | --- |
| Timestamps | ZIP/container creation time | `SOURCE_DATE_EPOCH`, normalized metadata |
| Filesystem order | Directory iteration order | Sort inputs explicitly |
| Absolute paths | Debug info contains `/home/alice` | `-trimpath`, relative paths |
| Build IDs | Random linker IDs | Deterministic flags where supported |
| Network | Fetching floating versions | Lockfile, offline/vendored inputs |
| Locale/timezone | Sorted output differs | Set `LC_ALL=C`, `TZ=UTC` |
| Toolchain | Compiler patch changes codegen | Pin version and record it |
| Parallelism | Nondeterministic archive order | Stable ordering or single-threaded packaging |

Test with two clean builds:

```bash
SOURCE_DATE_EPOCH=1700000000 ./build.sh --output dist/a
SOURCE_DATE_EPOCH=1700000000 ./build.sh --output dist/b
sha256sum dist/a dist/b
cmp dist/a dist/b
```

For containers, compare image digests only if the base image, build args, labels
and metadata are controlled. Many Dockerfiles are not bit-for-bit reproducible
even when the application binary is; report what was actually compared. A
reproducible application binary plus a mutable base image is not a reproducible
image.

## 7. Secret scanning and build credentials

Build systems concentrate credentials: registry tokens, cloud keys, signing
keys, package registry tokens and deployment secrets. Assume any untrusted code
in the build can read what the runner can read.

- Scan the working tree, full history and build logs for credentials. A secret
  removed in a later commit is still in history, forks and caches.
- Use short-lived, scoped credentials per job; prefer OIDC workload identity to
  static cloud keys.
- Do not expose secrets to pull requests from forks; require approval and a
  separate environment.
- Mask secrets in logs, disable shell tracing around secret use, and avoid
  printing environment dumps.
- Pin third-party CI actions by commit SHA and restrict who can modify workflow
  files.
- Rotate immediately on exposure; deleting the log line is not remediation.
- Scan container layers and build artifacts, not only source files.

A secret scanner produces candidates. Triage false positives, but never suppress
a live credential because the scanner is noisy. Record the rotation, not only the
deleted commit.

## 8. Dependency confusion and typosquatting

Dependency confusion exploits a resolver choosing a public package with the same
name as a private one. Typosquatting exploits a name that looks correct.

Controls:

- Scope internal packages (`@company/...`, a private index namespace) and make
  the private registry authoritative for those scopes.
- Configure the package manager with an explicit registry and fail if a package
  resolves from an unexpected source.
- Commit the lockfile with resolved URLs/integrity hashes; review new sources.
- Use a private proxy/cache with an allowlist; do not let developers silently
  add arbitrary registries.
- Review new dependencies for maintainer history, release cadence, download
  patterns, install scripts and repository provenance.
- Prefer packages with reproducible releases, signed tags and active security
  response; OpenSSF Scorecard is one input, not a guarantee.
- Block or require approval for names within edit distance of popular packages.
- Do not auto-merge dependency updates that add install scripts or change
  registry/source.

A lockfile is not a security boundary if an attacker can change it. Require
review for lockfile changes and verify the resolved source, not only the version.

## 9. Update and dependency lifecycle policy

Define supported versions and patch windows before an incident:

| Severity | Patch target | Mitigation if no fix |
| --- | --- | --- |
| Critical, reachable | Immediate/emergency release | Disable feature, block route, virtual patch |
| High | Within days | Compensating control, monitor |
| Medium | Within a sprint/month | Scheduled upgrade |
| Low | Normal maintenance | Track EOL |

Also track:

- end-of-life dates for runtimes, frameworks and base images;
- transitive packages with no maintainer;
- licence changes that violate policy;
- major-version upgrade windows and compatibility guarantees;
- who owns each dependency and its exception record.

Automated update bots are useful only with tests and a rollback path. An update
that passes unit tests but changes a native binary, install script or transitive
graph needs the same review as a code change. Stage updates by cohort where the
blast radius justifies it.

## 10. Responding to a compromised package

A package compromise is an incident with supply-chain-specific steps:

1. **Freeze.** Stop new deployments and automatic updates from the affected
   source; preserve logs and artifacts.
2. **Identify exposure.** Which artifacts, images, environments and build jobs
   resolved the affected version or commit? Use SBOMs, lockfiles, registry
   digests and build logs, not memory.
3. **Contain.** Remove/disable the package, block the version at the registry or
   policy layer, and isolate affected builds.
4. **Rotate.** Assume credentials reachable by the malicious code were stolen:
   registry tokens, cloud keys, signing keys, CI secrets, package publish tokens.
5. **Rebuild.** Build from a known-good lockfile and trusted builder; verify
   signatures/provenance and compare SBOMs.
6. **Hunt.** Look for unexpected network calls, new artifacts, modified release
   assets and unusual publish activity.
7. **Notify.** Follow security/legal/privacy obligations; tell customers who
   received affected artifacts with affected/fixed versions.
8. **Review.** Add a guard (policy, allowlist, provenance check, review) and
   track it to completion.

Do not simply pin the previous version and assume the compromise is over. The
attacker may have published multiple versions, modified tags or stolen
credentials that remain valid.

## 11. Local mechanics versus hosted attestation

Local tools can prove that you can generate an SBOM, sign and verify a digest,
and reproduce an artifact. They cannot prove a hosted build platform's isolation,
identity, transparency-log inclusion or SLSA level.

| Claim | Local evidence | Needed for production claim |
| --- | --- | --- |
| SBOM generated | Tool output with components and relationships | SBOM tied to the released digest and retained |
| Artifact signed | GPG/cosign signature verifies locally | Key/identity custody, rotation, deployment enforcement |
| Provenance exists | Attestation JSON validates | Trusted builder, signed provenance, policy verification |
| SLSA level achieved | Build script says so | Platform meets the level's requirements and evidence |
| Reproducible | Two local builds match | Controlled environment, documented inputs, independent rebuild |
| Dependency audit | Advisory query returns findings | Reachability triage and remediation in the deployed artifact |

State the boundary in release notes and evaluations. "Signed locally with a test
key" is a useful mechanic, not a production release control.

## Failure cases

| Failure | Symptom | Root cause | Correction |
| --- | --- | --- | --- |
| Tag-based deployment | Running image differs from reviewed digest | Mutable tag | Deploy by digest, verify signature |
| SBOM drift | Inventory misses a new transitive package | Generated once, not per build | Generate in build; diff every release |
| Advisory ignored as unreachable | Exploit uses a path believed unused | No reachability evidence | Record evidence; test the path |
| Signature not verified | Malicious artifact accepted | Verification only in CI report | Enforce in deployment admission |
| Key on build runner | Attacker signs arbitrary artifacts | Long-lived unsecured key | KMS/HSM/keyless, rotation, approval |
| Reproducibility claim from one build | Hidden modification undetected | No independent rebuild | Two clean builds, compare digests |
| Secret in history | Credential still valid after deletion | No rotation | Rotate, purge where possible, scan history |
| Dependency confusion | Internal name resolves publicly | Registry precedence | Scope/private registry/allowlist |
| Auto-update bypasses tests | Broken or malicious version ships | Bot merge without verification | Tests, review, staged rollout |
| Provenance unverified | Forged builder accepted | No policy check | Verify builder/source/digest before deploy |

## Validation checklist

- [ ] Lockfile, toolchain and base image are pinned; source revision recorded.
- [ ] SBOM is generated from the resolved build and includes transitive/OS components.
- [ ] SBOM is stored with the artifact digest and diffed between releases.
- [ ] Advisory scan covers the deployed artifact, not only the manifest.
- [ ] Each high/critical finding has a reachability/exploitability decision.
- [ ] Artifact digest is signed; signature verifies with the expected identity.
- [ ] Deployment verifies signature/provenance and fails closed.
- [ ] Provenance names builder, source, revision, parameters and materials.
- [ ] Any SLSA claim is supported by the platform's actual level evidence.
- [ ] Reproducibility is tested with two clean builds and the scope is stated.
- [ ] Secrets are scanned in source, history, logs and image layers.
- [ ] Private package scopes and registry precedence prevent dependency confusion.
- [ ] Patch SLAs, EOL tracking and update rollback are documented.
- [ ] A compromised-package runbook covers freeze, exposure, rotation and rebuild.

## Sources

- SLSA specification v1.0: supply-chain levels and build integrity.
  <https://slsa.dev/spec/v1.0/>
- SLSA provenance v1: attestation predicate for build materials and builder.
  <https://slsa.dev/provenance/v1>
- CycloneDX specification: SBOM components, services and dependency graph.
  <https://cyclonedx.org/specification/overview/>
- SPDX specifications: package, file and licence metadata.
  <https://spdx.dev/use/specifications/>
- Sigstore Cosign: signing, verification and attestations for artifacts.
  <https://docs.sigstore.dev/cosign/overview/>
- The Update Framework: secure update metadata, roles and rollback protection.
  <https://theupdateframework.io/>
- OSV: open vulnerability database and API.
  <https://osv.dev/>
- OpenSSF Scorecard: open-source project security signals.
  <https://securityscorecards.dev/>
- CISA SBOM: software bill of materials guidance and resources.
  <https://www.cisa.gov/sbom>
