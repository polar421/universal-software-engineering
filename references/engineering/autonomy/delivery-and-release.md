---
title: "Delivery and release: reproducible artefacts, install and rollback"
topic: "engineering/autonomy/delivery-and-release"
scope: "How to build reproducibly, validate artefacts, version and document a release, test install/upgrade/uninstall, and state platform and signing limits honestly"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://reproducible-builds.org/docs/
  - https://spdx.dev/use/specifications/
  - https://slsa.dev/spec/v1.0/
  - https://docs.python.org/3/library/zipapp.html
  - https://semver.org/
related:
  - references/engineering/autonomy/index.md
  - references/engineering/autonomy/implementation.md
  - references/engineering/autonomy/review-and-self-correction.md
  - references/engineering/deployment/ci-cd-and-release.md
  - references/engineering/deployment/packaging-and-updates.md
  - templates/release-report.md
---

# Delivery and release

Delivery is the part of engineering that turns a working tree into something
another person can install, run, upgrade and remove. It is also where optimistic
claims go to die: "it works on my machine" is not a release criterion, and a
tarball with no hash is not provenance.

`labs/autonomous-app-delivery` builds a small expense tracker with a SQLite
store, CLI, HTTP API and self-contained web UI. It produces a deterministic
Python zipapp, runs 15 tests, verifies two builds have the same SHA-256, exercises
add/list/summary/export, checks invalid input exits 2, and simulates
install/upgrade/uninstall with data persistence. It does not claim a signed
package, a system installer or a browser end-to-end test.

## Release definition

A release is a set of artefacts plus the evidence that they are the artefacts you
intended:

| Item | Example |
| --- | --- |
| Version | `1.0.0` |
| Source revision | commit hash or pinned snapshot |
| Artefact | `dist/ledger.pyz` |
| Hash | SHA-256 |
| Build command | `python3 scripts/build.py` |
| Test command | `PYTHONPATH=app python3 -m unittest ...` |
| Install method | copy to a directory, or package manager |
| Upgrade method | replace the artefact, preserve data |
| Uninstall method | remove the artefact, preserve or remove data by policy |
| Rollback | restore the previous artefact and data |
| Known limitations | platform, signing, scale, auth |

If a field is unknown, write "not provided"; do not omit it.

## Reproducible builds

A build is reproducible when the same source, toolchain and instructions produce
the same bytes. Sources of nondeterminism:

- timestamps in archives;
- file ordering from the filesystem;
- absolute paths;
- hostnames, usernames, locale;
- random seeds or UUIDs;
- dependency resolution without a lockfile;
- compiler parallelism and debug info;
- network downloads at build time.

The ledger build writes sorted members with a fixed `1980-01-01` timestamp and a
fixed mode, then hashes the result. Two consecutive builds matched. That is
reproducibility for this artefact on this host, not a hermetic build: the Python
interpreter and source tree are inputs, and no container pins them.

```fish
python3 scripts/build.py
sha256sum dist/ledger.pyz
python3 scripts/build.py
sha256sum dist/ledger.pyz
```

Use `diff` or a hash comparison in CI. A build that changes on every run cannot be
verified against a published hash.

## Artefact validation

Before publishing:

- the artefact starts and prints a useful `--help`;
- the version command or metadata matches the release;
- a smoke test exercises the main path;
- the artefact contains no secrets, test fixtures or debug endpoints;
- the hash is recorded;
- the licence and notices are included;
- the supported platform is stated.

A zipapp can be inspected without running it:

```fish
python3 -m zipfile -l dist/ledger.pyz
```

Check that only intended modules and the entry point are present.

## Versioning

Use semantic versioning for libraries and services with a public contract:

- MAJOR for incompatible changes;
- MINOR for backward-compatible features;
- PATCH for backward-compatible fixes.

For applications, the version still matters to support and rollback. Tag the
source, record the artefact hash, and keep the changelog entry next to the code.
A version that exists only in a chat message is not a release.

## Changelog and release notes

A changelog is for users; a commit log is for maintainers. Include:

- added, changed, deprecated, removed, fixed, security;
- migration steps and breaking changes;
- known issues;
- upgrade and rollback notes.

Do not claim a fix that was not verified. Link to the test or evidence when the
project's conventions allow it.

## Dependency locking

- Commit the lockfile (`Cargo.lock`, `package-lock.json`, `poetry.lock`,
  `go.sum`, `packages.lock.json`).
- Pin container images by digest for release, not only by tag.
- Record the resolved dependency graph for the release.
- Audit licences and vulnerabilities; record accepted exceptions.
- Avoid downloading tools at build time without a checksum.

The ledger has no third-party runtime dependencies, so its lockfile surface is
the Python standard library and the interpreter version. That is a deliberate
simplification, not a general recommendation.

## SBOM and provenance

An SBOM lists components and versions; provenance describes how the artefact was
built. Standards and formats: SPDX, CycloneDX, SLSA. Phase 11 did not generate an
SBOM, sign an artefact or produce a provenance attestation. The release report
says so. A future release should add at least a dependency inventory and a build
command record; signing depends on the distribution channel.

## Signing

Signing proves an artefact came from a key holder and was not modified. It does
not prove the code is correct. Options depend on the platform:

- Sigstore/cosign for containers and blobs;
- GPG for packages and source archives;
- platform code signing for Windows/macOS;
- repository signing keys for apt/RPM.

No signing was executed in Phase 11. Do not describe a hash as a signature.

## Installation testing

Test the documented install path, not an ad-hoc copy:

- install into a clean environment;
- run the installed command, not the source tree;
- check the version and a real operation;
- verify file permissions and ownership;
- confirm the install does not modify unrelated files;
- record the exact commands.

The ledger lab copies the zipapp into a temporary `bin/` directory, runs it
against an existing database, replaces it to simulate an upgrade, and removes it
to simulate uninstall. That is an install-shaped test, not a package-manager
integration test.

## Upgrade testing

An upgrade must preserve user data and configuration:

1. Install version N.
2. Create data.
3. Install version N+1 over it.
4. Verify the data is readable and the new behaviour works.
5. Check the migration is idempotent.
6. Record the rollback path.

If the schema changes, test both a fresh install and an upgrade from the oldest
supported version. A migration that only works on an empty database is not an
upgrade path.

## Uninstallation testing

Decide explicitly what uninstall removes:

- the binary or package;
- configuration;
- user data;
- caches and logs;
- system services and users.

Test both "preserve data" and "remove everything" if both are supported. The
ledger lab removes the binary and confirms the database remains; the README says
data is preserved. That is a policy, not an accident.

## Rollback

A rollback plan names:

- the previous artefact and where it is stored;
- the data compatibility direction (can old code read new data?);
- the command to switch back;
- the verification after rollback;
- the maximum time to decide.

For schema changes, rollback may require a forward fix rather than a down
migration. Say which. A rollback that loses writes is not a rollback; it is a
restore with data loss.

## Release verification

After publishing:

- download the artefact from the release location;
- verify its hash and signature (if any);
- install it in a clean environment;
- run the smoke test;
- check the version and changelog;
- monitor errors and rollback if the criteria are not met.

Do not mark a release successful because the upload returned 200. Verify the
consumer path.

## Platform compatibility

State what was executed:

| Platform | Phase 11 status |
| --- | --- |
| Linux x86-64, CPython 3.14 | executed: tests, zipapp, CLI |
| Linux other distributions | not executed |
| macOS | not executed |
| Windows | not executed |
| Containers | not used for the app |

The app uses only the standard library and loopback HTTP, so portability is
plausible, not proven. Do not claim native Windows or macOS execution.

## Failure modes

| Symptom | Cause | Correction |
| --- | --- | --- |
| Hash changes every build | Timestamps or ordering | Fix archive metadata and sort members |
| Install works, upgrade loses data | Migration or path assumption | Test upgrade with real data |
| Uninstall deletes user data | No policy | Separate binary and data removal |
| Release notes overclaim | Copied from plans | Write from verified results |
| Artefact includes secrets | Broad packaging glob | Include an allowlist; inspect the archive |
| "Signed" but only hashed | No signature | Say hash, not signature; add signing if needed |

## Validation

A release is verified when:

- the build is reproducible or the nondeterminism is explained;
- the hash is recorded and matches a rebuild;
- the packaged artefact runs the documented commands;
- install, upgrade and uninstall behave as documented;
- the release report lists tests, limits and rollback;
- no secret or test fixture is in the artefact.

Run the app lab:

```fish
cd labs/autonomous-app-delivery
make verify
```

Expected: 15 tests, identical hashes, CLI operations, install/upgrade persistence,
and explicit limits for browser testing and signing.

## Sources and related pages

- Reproducible Builds: <https://reproducible-builds.org/docs/>
- SPDX: <https://spdx.dev/use/specifications/>
- SLSA: <https://slsa.dev/spec/v1.0/>
- Python zipapp: <https://docs.python.org/3/library/zipapp.html>
- Semantic versioning: <https://semver.org/>
- Release engineering: [../delivery/ci-cd-and-release.md](../deployment/ci-cd-and-release.md)
- Versioning and updates: [../delivery/packaging-and-updates.md](../deployment/packaging-and-updates.md)
- Implementation: [implementation.md](implementation.md)
