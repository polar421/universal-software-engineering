---
title: "Dependency engineering: resolution, upgrades and supply-chain risk"
topic: "engineering/repository/dependency-engineering"
scope: "How to inventory, resolve, upgrade, audit and patch third-party dependencies without breaking builds or hiding supply-chain risk"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://semver.org/
  - https://docs.npmjs.com/cli/v10/using-npm/semver
  - https://doc.rust-lang.org/cargo/reference/semver.html
  - https://packaging.python.org/en/latest/specifications/version-specifiers/
  - https://osv.dev/
  - https://cyclonedx.org/specification/overview/
  - https://slsa.dev/provenance/v1
  - https://spdx.org/licenses/
related:
  - references/engineering/deployment/advanced-build-release.md
  - references/engineering/security/quality-security.md
  - references/engineering/security/advanced-security.md
  - references/engineering/deployment/ci-cd-and-release.md
  - research/version-ledger.md
---

# Dependency engineering

Every dependency is code you ship but do not maintain. It arrives with its own
compatibility promises, licence, release cadence, transitive graph, platform
assumptions and security history. Dependency engineering is the discipline of
keeping that borrowed code resolvable, supportable and explainable when an
advisory lands at 02:00.

Reproducible builds, pinning and signing mechanics are covered in
`references/engineering/deployment/advanced-build-release.md`; dependency threat modelling is in
`references/engineering/security/advanced-security.md` and `references/engineering/security/quality-security.md`. This page
owns the repository-level lifecycle: know the graph, change it deliberately,
prove the result and keep an emergency path open.

## Contents

- [When to use this page](#when-to-use-this-page)
- [When not to use this page](#when-not-to-use-this-page)
- [Workflow](#workflow)
- [Decision tables](#decision-tables)
- [Supply chain](#supply-chain)
- [Licences](#licences)
- [Worked example: a transitive critical advisory](#worked-example-a-transitive-critical-advisory)
- [Failure cases](#failure-cases)
- [Validation checklist](#validation-checklist)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Adding, removing or upgrading a direct dependency.
- A lockfile conflict, peer-dependency error or duplicate runtime appears.
- A security advisory affects a package in the graph.
- Planning routine upgrade waves or a major-version migration.
- A licence policy, SBOM or provenance requirement must be met.
- A dependency is unmaintained, deprecated or end-of-life.
- Building an emergency patch runbook before it is needed.

## When not to use this page

- The package is first-party code in the same repository; use normal code review.
- A one-line version pin is the entire change and the lockfile diff is empty.
- The task is choosing a new library from scratch; run a selection review
  (maintenance, licence, security history, alternatives) and return here to
  integrate it.
- A vulnerability scanner reports a finding but the package is not in the built
  artifact or reachable path; still record the finding, but do not start an
  emergency solely from a scanner count.

## Workflow

### 1. Inventory the manifests and the runtime actually used

List every dependency source, not just the obvious manifest:

| Source | Examples | Why it matters |
| --- | --- | --- |
| Application manifest | `package.json`, `pyproject.toml`, `Cargo.toml`, `.csproj` | Direct intent and version ranges |
| Lockfile | `package-lock.json`, `pnpm-lock.yaml`, `poetry.lock`, `Cargo.lock`, `packages.lock.json` | The resolved graph that ships |
| Toolchain/runtime | `.nvmrc`, `.python-version`, `global.json`, `rust-toolchain.toml` | Runtime vulnerabilities and ABI |
| Container base | `Dockerfile`, distroless digest | OS packages outside the language graph |
| Vendored code | `vendor/`, `third_party/`, git submodules | Invisible to package managers |
| Build plugins | Gradle plugins, MSBuild SDKs, npm `prepare` scripts | Execute with build credentials |
| CI actions | `uses:` pins in workflows | Supply-chain code with repository access |

A package can be present in a manifest, absent from the lockfile, and absent from
the artifact. Record which is true. "We declared it" is not "we ship it".

### 2. Read the resolved graph, not the declared ranges

The lockfile is the authoritative graph for a reproducible build. Inspect:

- direct versus transitive dependencies;
- duplicate versions of the same package;
- optional and platform-specific dependencies;
- peer dependencies and their constraints;
- build-time versus runtime dependencies;
- native addons, prebuilt binaries and their supported ABIs;
- packages pulled from git URLs, tarballs or non-default registries.

Useful commands:

| Ecosystem | Inspect the graph | Explain why a package is present |
| --- | --- | --- |
| npm | `npm ls --all` | `npm explain <pkg>` |
| pnpm | `pnpm list --depth Infinity` | `pnpm why <pkg>` |
| Python | `pip inspect`, `uv tree`, `pipdeptree` | `pipdeptree --reverse --packages <pkg>` |
| Cargo | `cargo tree`, `cargo tree -d` | `cargo tree -i <pkg>` |
| Go | `go mod graph` | `go mod why -m <module>` |
| Maven | `mvn dependency:tree` | `mvn dependency:tree -Dincludes=<group>:<artifact>` |
| Gradle | `gradle dependencies` | `gradle dependencyInsight --dependency <name>` |
| .NET | `dotnet list package --include-transitive` | `dotnet nuget why <project> <pkg>` (newer SDKs) |

Two versions of a library can coexist in some ecosystems (npm nested
`node_modules`, Cargo multiple versions when requirements conflict, .NET
assembly versions). Coexistence is not always a bug, but it increases patching work and
can break type identity, singleton state or native symbol loading.

### 3. Establish an explicit dependency policy

Policy is what lets an on-call engineer act without a debate. Record:

- approved registries and scopes; no unvetted public registry fallback;
- lockfile committed and required in CI;
- allowed licence set and the approval path for exceptions;
- minimum support window for runtimes and frameworks;
- patch SLAs by severity, and who can grant an exception;
- permitted sources: registry only, git, local path, vendored;
- review requirements for new direct dependencies;
- SBOM/provenance requirements for shipped artifacts.

A policy that says "avoid vulnerable dependencies" is not actionable. "Critical
reachable vulnerability: patch or mitigate within 72 hours; exception requires
security lead approval and a dated compensating control" is.

### 4. Prove resolution is reproducible

A clean checkout must resolve to the same graph without network surprises.

- Commit the lockfile; CI installs with the frozen/immutable mode.
- Use hashes where the ecosystem supports them.
- Pin CI actions to commit SHAs, not floating tags.
- Pin container images by digest for release builds.
- Remove phantom dependencies: a package imported but never declared may work
  locally because a transitive dependency hoisted it. It will disappear on an
  unrelated upgrade.
- Check that clean install works with the registry mirror/offline cache used in
  CI, not only on a developer machine with a warm cache.

Phantom dependencies are especially common in npm hoisting and Python
environments. The fix is to declare what you import, not to rely on the tree
shape.

### 5. Triage advisories by risk, not by count

Scanner output is input, not a decision. For each finding, record:

| Question | Evidence |
| --- | --- |
| Is the vulnerable package in the shipped artifact? | SBOM/artifact inspection, not manifest grep |
| Is the vulnerable code path reachable? | Call graph, route/config analysis, runtime trace |
| Is it runtime, build-time or development-only? | Dependency scope and artifact contents |
| What is the exposure? | Internet-facing, authenticated, local, batch |
| What can an attacker do? | Advisory detail, exploit maturity, required preconditions |
| Is a fixed version available and compatible? | Registry metadata, changelog, tests |
| Is there a compensating control? | WAF rule, disabled feature, network policy, sandbox |

CVSS is a severity input, not a risk score for your system. A critical in an
unreachable development tool may be lower priority than a high in an exposed
request parser. Conversely, a medium in an authentication path with public
exploit code can deserve immediate action. Write the reasoning down; "accepted
risk" without an owner and expiry is how findings become permanent.

### 6. Choose one of five remediation paths

| Path | Use when | Cost | Risk |
| --- | --- | --- | --- |
| Direct upgrade | The vulnerable package is direct and a fixed compatible version exists | Low | Behaviour change in minor/patch |
| Parent upgrade | A direct parent pulls the vulnerable transitive version | Medium | Parent's own breaking changes |
| Override/resolution | Parent range permits a fixed version but resolution picks old | Low-medium | Unsupported combination; test |
| Replace or remove | Package unmaintained, licence unacceptable, or feature unnecessary | High | Migration work |
| Isolate/compensate | No fix available; exposure can be bounded | Medium | Control drift; residual risk |

Do not "fix" an advisory by pinning to an older version, excluding the lockfile
entry, or silencing the scanner. Those hide the risk without removing it.

### 7. Respect the limits of semantic versioning

Semver is a promise about the public API, not a proof of behaviour. Ecosystems
interpret it differently, maintainers make mistakes, and transitive dependencies
change under a compatible range.

| Ecosystem | Common range | What it usually permits | Trap |
| --- | --- | --- | --- |
| npm | `^1.2.3` | `<2.0.0` | `^0.2.3` permits `<0.3.0`; `^0.0.3` permits only patch |
| npm | `~1.2.3` | `<1.3.0` | Still may change transitive graph |
| Cargo | `1.2.3` (caret default) | `<2.0.0` | `0.x` compatibility rules differ |
| Python | `~=1.2` | `>=1.2,<2.0` | `~=1.2.3` means `<1.3` |
| Python | `==1.2.*` | Patch stream | Wildcard is not a lockfile |
| NuGet | `[1.2,2.0)` | Range | Floating versions reduce reproducibility |
| Go | module major suffix | Major versions are distinct modules | `/v2` is a different import path |

Prereleases are excluded by default in many resolvers. A security fix published
only as a prerelease forces a policy decision; do not assume it will be selected.

### 8. Isolate and verify the upgrade

- Upgrade in dependency order: toolchain, build/test infrastructure, then runtime
  libraries, then application code.
- Keep a feature change out of the same change as a major dependency upgrade.
- Read the changelog for every major version skipped, including removed APIs,
  changed defaults, minimum runtime and new peer requirements.
- Review the lockfile diff: new transitive packages, registry/source changes,
  integrity hashes, optional platform packages.
- Run the unit suite, integration suite, packaging step and a production-shaped
  smoke test. For native modules, test every supported OS/arch/ABI, not only the
  build host.
- Inspect the final artifact or image, not just the source tree.

A lockfile diff is a code review artifact. A diff that adds a package from an
unexpected registry, changes a git URL, or adds an install script deserves the
same scrutiny as application code.

### 9. Release in a canary and keep the previous artifact

A dependency change can alter memory use, startup time, serialization or error
behaviour without failing tests. Release to a canary cohort, compare error rate
and latency with the previous version, and keep the previous artifact available
for rollback. For emergency patches, pre-authorise the rollback and the
communication channel.

Database drivers, auth libraries, TLS stacks and serializers deserve a longer
canary because their failures are often configuration- or data-dependent.

### 10. Emergency patching

Write the runbook before the incident:

1. Confirm the advisory applies to the shipped version and reachable code.
2. Identify the fixed versions and the smallest compatible upgrade path.
3. Prepare both a patch release and a mitigation (disable feature, block route,
   add WAF rule) in case the upgrade cannot ship quickly.
4. Test on a production-shaped artifact; do not skip integration tests because
   the change is "only a patch".
5. Ship through the emergency change process with named approver and rollback.
6. Verify the deployed artifact's SBOM or package inventory contains the fix.
7. Record the timeline, exposure window and follow-up work.

An emergency is a bad time to discover that the build needs a private registry
credential nobody has, or that the service cannot run the previous artifact.

### 11. Clean up and monitor

- Remove unused direct dependencies; they still expand the graph and attack
  surface.
- Replace abandoned packages on a planned schedule, not during an incident.
- Re-evaluate overrides regularly; they can become stale and unsupported.
- Track end-of-life dates for runtimes, frameworks and database drivers.
- Keep the SBOM with the artifact so future advisories can be matched against
  what actually shipped.
- Review new transitive packages after every major upgrade.

## Decision tables

### Upgrade path selection

| Situation | First choice | Fallback | Avoid |
| --- | --- | --- | --- |
| Direct dependency, patch/minor fix | Direct upgrade | Override if resolution is blocked | Forking without an owner |
| Transitive via one parent, parent has a compatible release | Parent upgrade | Override to fixed version | Patching `node_modules` by hand |
| Transitive via many parents | Override + tests, then parent upgrades | Replace the package | Assuming one override fixes every path |
| Major version with breaking API | Plan a migration branch behind a flag | Stay on supported old major with mitigation | Bundling the upgrade with a feature release |
| Package unmaintained | Evaluate maintained fork/replacement | Vendor with a security owner | Silent abandonment |
| No fixed version | Mitigate exposure; isolate | Replace | Ignoring the advisory |

### Severity to action (example policy, tune per product)

| Severity | Reachable, exposed | Reachable, internal | Not reachable |
| --- | --- | --- | --- |
| Critical | Patch/mitigate within 72 hours | 7 days | Record; next wave |
| High | 7 days | 30 days | Record; next wave |
| Medium | 30 days | 90 days | Record |
| Low | Next scheduled wave | Next scheduled wave | Record |

These are starting points. Regulatory, contractual or safety requirements may
override them. The policy must name who can grant an exception and when it
expires.

## Supply chain

Dependency security is broader than version numbers.

- **SBOM.** Produce SPDX or CycloneDX for shipped artifacts, including transitive
  components and their versions. An SBOM is an inventory, not a security proof.
- **Provenance.** Prefer artifacts with verifiable build provenance (for example
  SLSA provenance) and a reproducible build path. Verify the provenance, not just
  its existence.
- **Signing.** Sigstore/cosign or ecosystem signing verifies integrity and
  publisher identity; it does not prove the package is free of malicious code.
- **Registry controls.** Scope private packages, require 2FA for publishers,
  prevent dependency confusion by reserving internal names, and reject unexpected
  registry URLs in lockfiles.
- **Typosquatting.** A new package with a name one character from a popular one,
  a recently created maintainer account, or an unexplained install script is a
  review flag.
- **Install scripts.** npm `postinstall`, Python build backends, Cargo build
  scripts and MSBuild targets execute code at build time. Run untrusted builds in
  a sandbox without production credentials.
- **Vendoring.** Vendor only with a named owner, a recorded upstream version, a
  patch log and a plan to re-sync. Vendored code is invisible to scanners unless
  it is added to the inventory.

## Licences

Licence obligations are a shipping constraint, not a code-style preference.

- Keep an allow/deny policy per distribution model (SaaS, desktop binary,
  mobile app, static linking).
- Scan the resolved graph, including transitive and vendored code.
- Record attribution and notice-file obligations; generate them from the
  inventory so they match the artifact.
- Treat unknown or missing licences as unresolved, not as permissive.
- A dual licence may have different obligations depending on the version or
  distribution channel; read the actual terms.
- This is engineering guidance, not legal advice. Escalate ambiguous cases.

## Worked example: a transitive critical advisory

An application depends on `acme-client@4.2.0`, which depends on
`acme-http@^2.2.0`. The lockfile resolves `acme-http@2.3.0`. An illustrative
vendor advisory, `ACME-2026-001`, says versions before `2.3.4` and `3.1.0` allow
request smuggling when a malformed `Transfer-Encoding` header reaches the
parser. The service is internet-facing and uses `acme-http` for inbound requests.

### 1. Confirm exposure

```bash
npm ls acme-http
# app@1.0.0
# └─ acme-client@4.2.0
#    └─ acme-http@2.3.0

npm explain acme-http
# acme-http@2.3.0
# node_modules/acme-http
#   acme-http@"^2.2.0" from acme-client@4.2.0
```

The package is in the production bundle and its parser handles inbound traffic.
The advisory applies. This is not a development-only finding.

### 2. Compare two paths

| Path | Change | Compatibility | Time | Risk |
| --- | --- | --- | --- | --- |
| A | `acme-client@5.0.0`, which uses `acme-http@3.1.0` | Major API changes in client construction and error types | Days | Needs migration and full regression |
| B | Override `acme-http` to `2.3.4` | Patch-level within the parent's `^2.2.0` range | Hours | Unsupported combination must be tested, but API-compatible |

Choose B for the emergency patch, then schedule A as the supported long-term
path. The override is a temporary, owned exception with a removal date.

```json
{
  "dependencies": {
    "acme-client": "4.2.0"
  },
  "overrides": {
    "acme-http": "2.3.4"
  }
}
```

```bash
npm install
npm ls acme-http
# acme-http@2.3.4 overridden
npm audit --omit=dev
# found 0 vulnerabilities in production dependencies
```

`npm audit` agreeing is not sufficient. The parser change could alter request
handling, so run the HTTP contract suite, a malformed-header corpus and a canary.

### 3. Verify the artifact, not the manifest

```bash
npm ci --omit=dev
node -e "console.log(require('acme-http/package.json').version)"
# 2.3.4
npm pack --dry-run
# inspect the tarball or image SBOM for acme-http@2.3.4
```

Add a CI assertion that fails if a shipped artifact contains a denied version:

```js
// scripts/check-artifact.mjs
import { readFileSync } from "node:fs";

const lock = JSON.parse(readFileSync("package-lock.json", "utf8"));
const resolved = lock.packages["node_modules/acme-http"]?.version;
if (resolved !== "2.3.4") {
  console.error(`acme-http ${resolved}; expected 2.3.4`);
  process.exit(1);
}
```

For a compiled or containerized service, inspect the final image or binary
inventory instead; the source lockfile alone does not prove what shipped.

### 4. Canary and schedule the permanent fix

Deploy to a small cohort with malformed-header probes, compare 4xx/5xx rates and
latency, then expand. Keep the previous artifact for rollback. Open a tracked
work item for `acme-client@5` with an owner and date, and record the override in
the dependency register so it is removed after the parent upgrade.

## Failure cases

| Symptom | Likely cause | Correction |
| --- | --- | --- |
| CI resolves different versions than local | Lockfile not committed or install not frozen | Commit lockfile; use `npm ci`/`--frozen-lockfile`/`--locked` |
| Build breaks after unrelated change | Phantom dependency relied on hoisting | Declare direct imports; clean install test |
| Two versions of a library at runtime | Parent ranges incompatible; duplicate resolution | Align parents or override; check type identity and native symbols |
| Peer dependency error after upgrade | Peer range not satisfied by host package | Upgrade the peer or choose a compatible major |
| Advisory remains after upgrade | Another path still pulls the old version | Inspect full graph and artifact, not just the direct dependency |
| Patch upgrade changes behaviour | Semver does not cover every observable change | Contract/integration tests; canary; read changelog |
| Native module fails only on one platform | Prebuilt ABI or libc mismatch | Build/test matrix per OS/arch; pin compatible binaries |
| Emergency patch cannot ship | Missing registry credential, broken rollback | Pre-provision credentials and previous artifact; rehearse |
| Licence problem found at release | Policy applied only to direct dependencies | Scan resolved graph and generated notices |
| Malicious package installed | Typosquat, dependency confusion or compromised maintainer | Scope registries, review new packages, sandbox install scripts |

## Validation checklist

- [ ] Every import has a declared direct dependency; clean install succeeds.
- [ ] Lockfile is committed and CI installs in frozen/immutable mode.
- [ ] The resolved graph and shipped artifact were both inspected.
- [ ] New or changed transitive packages were reviewed in the lockfile diff.
- [ ] Licence and support policy were applied to the full graph.
- [ ] Advisory triage records reachability, exposure and owner.
- [ ] The chosen fix is a supported version combination or a dated exception.
- [ ] Unit, integration, packaging and platform checks pass.
- [ ] SBOM/provenance is generated for the artifact and matches it.
- [ ] Canary metrics are compared with the previous release.
- [ ] Rollback artifact and credentials were verified.
- [ ] Temporary overrides and pins have an owner and removal date.

## Sources

- Semantic Versioning 2.0.0: https://semver.org/
- npm semver documentation: https://docs.npmjs.com/cli/v10/using-npm/semver
- Cargo semver compatibility: https://doc.rust-lang.org/cargo/reference/semver.html
- Python version specifiers: https://packaging.python.org/en/latest/specifications/version-specifiers/
- OSV vulnerability database: https://osv.dev/
- CycloneDX specification overview: https://cyclonedx.org/specification/overview/
- SLSA provenance: https://slsa.dev/provenance/v1
- SPDX licence list: https://spdx.org/licenses/

## Related

- `references/engineering/deployment/advanced-build-release.md` — pinning, reproducible builds, signing
  and release gates.
- `references/engineering/security/quality-security.md` — dependency and supply-chain controls.
- `references/engineering/security/advanced-security.md` — threat modelling and secure update design.
- `references/engineering/deployment/ci-cd-and-release.md` — pipeline integration and rollout.
- `research/version-ledger.md` — checked tool and runtime versions for this corpus.
