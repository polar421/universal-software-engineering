---
title: "Release engineering and artifact integrity"
topic: "engineering/project-lifecycle/release-engineering"
scope: "Semantic versioning, release candidates, changelogs, deterministic artifacts, hashing, local signing and verification, manifests, SBOM, install, upgrade, failed upgrade, rollback and archival"
status: verified
last_verified: 2026-12-07
confidence: high
sources: []
related:
  - references/engineering/project-lifecycle/index.md
  - references/engineering/project-lifecycle/cicd-engineering.md
  - references/engineering/project-lifecycle/deployment-and-operations.md
  - labs/release-and-artifact-management/README.md
  - evaluations/phase-16/tasks.json
---

# Release engineering and artifact integrity

A release is a promise: this exact artifact, with this version and these
contents, can be installed, upgraded and rolled back. The workbench implements
the lifecycle in `evaluations/phase-16/workbench/release.py` and exercises it
end to end against a small notes application.

## Semantic versioning

Version strings follow Semantic Versioning 2.0.0:

```text
MAJOR.MINOR.PATCH[-prerelease][+build]
```

- MAJOR for incompatible API changes;
- MINOR for backward-compatible functionality;
- PATCH for backward-compatible fixes;
- prerelease identifiers sort before the release (`1.0.0-rc.1 < 1.0.0`);
- build metadata does not affect precedence.

The parser is strict: `2.1` and `1.-1.0` are rejected with `INVALID_VERSION`
(`T16-038`). Strictness matters because tooling that accepts ambiguous versions
eventually publishes two different artifacts under one name.

## Release candidates

A release candidate is a complete artifact built from a frozen source revision,
validated, and not yet promoted. The workbench:

1. runs the fixture's behavioural tests against the candidate source;
2. requires a changelog entry for the exact version;
3. builds a deterministic archive;
4. signs the archive and writes a manifest;
5. installs the candidate into an isolated prefix;
6. upgrades, breaks an upgrade deliberately, and rolls back.

If validation fails, no artifact is published (`RELEASE_TESTS_FAILED`,
`CHANGELOG_MISSING`). A candidate that has not passed its own tests is not a
candidate.

## Changelogs and release notes

A changelog is for users; a commit log is for maintainers. Group changes by
kind (Added, Changed, Fixed, Security, Removed), name the version and date, and
link the issue where useful. Keep the newest version first. The renderer in
`release.py` does this deterministically (`T16-039`).

Release notes can be shorter: the headline, the upgrade impact, the migration
steps and the known issues. Never claim a fix that was not verified. If a
change is breaking, say what breaks and how to detect it.

## Deterministic artifacts

A reproducible artifact has the same bytes when built from the same source.
The workbench builds a `tar.gz` with:

- entries sorted by path;
- fixed mtime (`SOURCE_DATE_EPOCH`), uid/gid 0, empty owner names;
- fixed modes;
- gzip header mtime fixed.

The same source produces the same SHA-256 on repeat builds (`T16-040`). This is
necessary for meaningful hashes and signatures. If two builds differ, a
signature only says "someone signed one of them".

## SBOM and dependency inventory

The manifest embeds an SBOM-shaped document: a root component with name,
version and artifact hash, plus components with name, version, licence and a
package URL (`T16-042`). The fixture has one component (Python). A real SBOM
should enumerate every runtime and build dependency, including transitive ones,
and record how it was generated.

An SBOM is not a vulnerability scan. It is an inventory that makes a scan
possible. Keep it with the artifact and make it verifiable against the
installed files.

## Signing and honest trust

The workbench generates a local RSA key with OpenSSL, signs the artifact with
`openssl dgst -sha256 -sign`, and verifies with the public key
(`T16-041`). A modified artifact fails verification.

This proves possession of the private key and integrity since signing. It does
**not** prove that the key belongs to the project, that the build was honest, or
that a user should trust the publisher. The manifest says
`independently_trusted: false`, and the API returns the same label. A real
supply chain needs an independent identity (keyless signing with an OIDC
identity), a transparency log and a policy that maps identities to packages
(`D16-012`, `D16-013`).

Never describe a local development key as trusted. If the key is in the
repository, in an environment variable or on the same host as the artifact, an
attacker who can modify the artifact can usually modify the key too.

## Manifests and provenance

The manifest records:

- name, version, artifact filename, SHA-256, size and per-file hashes;
- signature filename and hash, with the trust caveat;
- SBOM;
- provenance: builder, commands, source hash, hosted-build flag and epoch;
- creation timestamp.

Provenance is a claim about how the artifact was produced. A local manifest can
record the commands that ran, but without a trusted builder's attestation it is
self-reported. Keep that distinction in the release notes.

## Installation

The installer verifies the artifact hash against the manifest **before**
extracting. It rejects absolute paths and `..` components in tar members, checks
each extracted file against the manifest, then moves the version directory into
place atomically. It writes a launcher that pins the prefix and version and a
state file with current and previous versions.

`T16-043` checks the installed version and that application data survives; the
data lives outside the version directory. A release that stores user data
inside its own directory makes rollback destructive.

## Upgrade

An upgrade installs a new version directory, verifies it, flips `current`, and
records the previous version. The data directory is untouched. The workbench
upgrades 1.0.0 to 1.1.0, observes the new `summary` command, and confirms the
note added before the upgrade is still there.

A failed upgrade is tested deliberately: the installer is handed an artifact
whose hash does not match the manifest. It raises `RELEASE_HASH_MISMATCH`
before touching the current installation; the version and data remain
(`T16-043`). This is the desired failure mode: refuse early, change nothing.

## Rollback

Rollback flips `current` back to the recorded previous version and rewrites the
launcher. It does not delete the failed version, so an operator can inspect it.
The workbench then runs the application and verifies the installed files against
the manifest (`T16-044`).

Rollback is not a time machine. If a migration changed data irreversibly, code
rollback alone is insufficient; you need a data backup and a migration plan.
The fixture's data format is stable, so the test isolates code rollback.

## Archival

Every artifact, signature and manifest is copied into an archive with its hash
recorded (`T16-045`). An archive without a manifest is a pile of bytes. Keep:

- the artifact and signature;
- the manifest and SBOM;
- the changelog and release notes;
- the test and pipeline records that justified the release;
- the build environment description.

Retention should match the support window and legal requirements. Deleting the
only copy of a release makes rollback impossible.

## Release checklist

- [ ] version is valid and matches the changelog;
- [ ] tests pass on the release revision;
- [ ] artifact builds reproducibly;
- [ ] manifest and per-file hashes verify;
- [ ] signature verifies, with the trust level stated;
- [ ] install, upgrade, failed upgrade and rollback exercised;
- [ ] data survives upgrade and rollback;
- [ ] integrity check after rollback is clean;
- [ ] archive contains artifact, signature, manifest and notes;
- [ ] limitations and known issues are written.

## Limitations

- The signing key is local and not independently trusted (`D16-012`).
- No transparency log, keyless signing or hosted attestation.
- No public artifact registry or mirror (`D16-014`).
- No container image build or registry push (`D16-015`).
- The fixture application is small; migration rollback with real data is not
  exercised.
- `SOURCE_DATE_EPOCH` reproducibility depends on the host's tools.
