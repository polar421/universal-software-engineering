---
title: "Packaging and updates: choosing channels, signing artifacts and shipping safely"
topic: "engineering/deployment/packaging-and-updates"
scope: "Cross-platform packaging channel selection, versioning, signing, auto-update design and lifecycle policy"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://flatpak.org/
  - https://snapcraft.io/docs
  - https://learn.microsoft.com/windows/msix/
  - https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
  - https://tauri.app/plugin/updater/
  - https://sparkle-project.org/
  - https://semver.org/
related:
  - references/platforms/linux/packaging.md
  - references/platforms/windows/packaging-distribution.md
  - references/engineering/deployment/ci-cd-and-release.md
  - references/engineering/security/quality-security.md
---

# Packaging and updates

A working build is not a shippable product. Packaging decides how the application
is installed, which libraries it uses, whether it can update itself, what
permissions it has and how it is removed. Auto-update decides whether a mistake
reaches every user in minutes or in weeks. Neither is a detail to add at the end.

## When to use this page

- Choosing between native packages, Flatpak, Snap, AppImage, MSI, MSIX and
  portable archives.
- Designing an update mechanism, or reviewing one for security.
- Setting a versioning and support policy.
- Deciding what to sign and how to protect the key.
- Planning deprecation of an old release line.

Format-specific mechanics: `references/platforms/linux/packaging.md` and
`references/platforms/windows/packaging-distribution.md`. Pipeline implementation:
`references/engineering/deployment/ci-cd-and-release.md`.

## Contents

- [Channel selection](#channel-selection)
- [Versioning and support policy](#versioning-and-support-policy)
- [Signing](#signing)
- [Update systems](#update-systems)
- [Designing an update feed](#designing-an-update-feed)
- [Staged rollout and rollback](#staged-rollout-and-rollback)
- [Delta updates and bandwidth](#delta-updates-and-bandwidth)
- [Lifecycle and deprecation](#lifecycle-and-deprecation)
- [Failure modes](#failure-modes)
- [Release verification](#release-verification)

## Channel selection

Ship to the channel your users actually install from, not to every channel
because it exists. Each additional channel is a build, a signing identity, a
review process and a support surface.

| Target | Preferred | Also valid | Trade-off |
| --- | --- | --- | --- |
| Ubuntu/Debian users | `.deb` from your own repo or a PPA | Flatpak, AppImage | Native integrates best; you own the repo |
| Fedora/openSUSE | `.rpm` via COPR/OBS | Flatpak | Same as above |
| Arch/CachyOS | `PKGBUILD` in the AUR, or your own repo | Flatpak | AUR is user-built, not a binary channel |
| Distro-agnostic Linux desktop | Flatpak (Flathub) | Snap, AppImage | Sandbox and portals change file access |
| Locked-down Linux | AppImage | Static tarball | No install, but no real update path |
| Windows consumer | MSIX or a signed EXE/MSI | Store, winget | MSIX gives clean update/uninstall; packaging constraints |
| Windows enterprise | MSI (WiX) or MSIX | winget/Chocolatey | MSI is managed by IT; per-machine install |
| Windows portable | ZIP with a clear data directory | Single-file EXE | No installer, no automatic updates |
| macOS | Signed, notarised `.dmg` or `.pkg` | Mac App Store | Notarisation is mandatory for distribution |
| iOS/Android | Store packages only | TestFlight/internal tracks | Review latency and store rules |

### Decision rules

- **Does the app need unrestricted filesystem access?** Flatpak/Snap sandboxing
  will force portals; if the app is a file manager, backup tool or IDE, native
  packages or a classic confinement may be the honest choice.
- **Does the app need a background service?** Sandboxed packages cannot install
  system services. Ship a native package or a separate service installer.
- **Is the application self-contained?** Flatpak/MSIX/AppImage bundle runtimes;
  native packages rely on system libraries and break across distro versions.
- **Who updates it?** If IT deploys it, MSI/deb with a managed repo. If users
  install it, the store or an in-app updater.
- **How large is the artifact?** A 200 MB Electron app in a distro repo will be
  rejected or resented; Flatpak deduplicates runtimes.

## Versioning and support policy

Use SemVer for anything with an API, a plugin interface or a file format.
`MAJOR.MINOR.PATCH`, with pre-release identifiers for candidates. Document what
counts as breaking: a removed flag, a changed default, a dropped platform, a
file-format change that older versions cannot read.

For applications, publish a support window instead of implying indefinite
support:

| Release line | Support | Security fixes | Notes |
| --- | --- | --- | --- |
| 2.x | Current | Yes, until 2.x+2 | New features |
| 1.x | Maintenance | Yes, until 2027-06 | Critical fixes only |
| 0.9 | End of life | No | Upgrade required |

Three rules keep this honest:

1. A version number in the artifact must match the tag exactly, including build
   metadata when the platform exposes it.
2. `--version` output must be machine-readable and must not require a display.
3. Never reuse a version number. Registries and stores will not let you, and
   caches will serve the old bytes anyway.

## Signing

Signing proves the artifact came from you and was not modified. It does not
prove the software is safe, and it is not a substitute for reproducible builds.

| Platform | Mechanism | What users see |
| --- | --- | --- |
| Windows | Authenticode (`.exe`, `.msi`, `.ps1`), MSIX package signature | SmartScreen reputation, publisher name in UAC |
| macOS | Developer ID signature + notarisation + stapling | Gatekeeper allows launch without a warning |
| Linux native | GPG-signed repository metadata and/or packages | Package manager verifies repo signature |
| Flatpak | OSTree GPG signature on the repository | `flatpak install` verifies the remote |
| Snap | Canonical store signing | Store trust |
| Container | Sigstore/cosign or registry-native signing | Policy engines and admission controllers |
| Any | Checksums + detached signature | Manual verification |

### Key handling

- Keep the private key in an HSM, a cloud KMS or a dedicated signing service.
  Do not keep it on a developer laptop or in a CI variable if a service can hold
  it.
- Use a separate key per channel and per product; rotation is cheaper when the
  blast radius is small.
- Timestamp signatures so they remain valid after the certificate expires.
- Publish the public key and the verification command. A signature nobody can
  check is theatre.
- Record certificate expiry dates in the release calendar. An expired signing
  certificate discovered on release day is a self-inflicted outage.

## Update systems

| System | Platform | Strengths | Requirements and limits |
| --- | --- | --- | --- |
| MSIX App Installer | Windows 10/11 | Built-in, signed, clean uninstall, background updates | MSIX packaging constraints; identity and publisher must match |
| Squirrel.Windows / Clowd.Squirrel | Windows | Delta packages, simple | Maintenance status varies; installer complexity |
| WinSparkle / Sparkle | Windows / macOS | Mature appcast model, EdDSA signatures | Separate per platform; macOS requires signed app |
| Tauri updater | Windows/macOS/Linux | Signed JSON manifest, built-in | Tauri apps only; key management is on you |
| Electron autoUpdater | Windows/macOS | Integrates with Squirrel/MSIX | Linux requires distro packaging or AppImage |
| Flatpak/Snap/Store | Linux | Handled by the platform | Sandboxing, review latency, no custom UI |
| Distro repository | Linux | Integrated with system updates | You must package per distro and per release |
| Custom updater | Any | Full control | You now own rollback, signatures, mirrors and abuse |

The build-versus-buy rule: use the platform updater unless you need something it
cannot express. A custom updater is a security-sensitive network service that
runs with the user's privileges and replaces executable code.

## Designing an update feed

The manifest is the contract. Keep it small, signed, and cacheable.

```json
{
  "version": "2.4.1",
  "published_at": "2026-12-04T10:00:00Z",
  "minimum_supported": "2.2.0",
  "notes_url": "https://example.com/releases/2.4.1",
  "artifacts": {
    "windows-x86_64": {
      "url": "https://cdn.example.com/app/2.4.1/app-2.4.1-x64.msix",
      "sha256": "9f2c...",
      "size": 48231904,
      "signature": "MEUCIQ..."
    },
    "linux-x86_64": {
      "url": "https://cdn.example.com/app/2.4.1/app-2.4.1-x86_64.AppImage",
      "sha256": "1ab7...",
      "size": 61204480,
      "signature": "MEQCIF..."
    }
  },
  "rollout": { "percent": 10, "cohort": "beta" }
}
```

Rules for the client:

1. Fetch over TLS **and** verify the signature over the canonical manifest bytes.
   TLS alone trusts the CDN and the DNS.
2. Verify the artifact hash and signature before executing anything.
3. Refuse versions older than the installed one unless the user explicitly
   downgrades; downgrade attacks are real.
4. Apply a rollout percentage deterministically (hash of installation id), not
   randomly per check, or a user can flip between versions.
5. Keep the previous version until the new one has started successfully at least
   once. A failed start should offer rollback, not a reinstall.
6. Never update silently across a major version with migrations; ask, or pin.

### Update channel layout

```text
stable  -> 100% of users, tested builds only
beta    -> opt-in, 1-2 weeks ahead, telemetry watched
nightly -> developers and CI, no support promise
```

Each channel needs its own signing key or its own manifest namespace. A beta
build must not be able to masquerade as stable.

## Staged rollout and rollback

Roll out 1% → 10% → 50% → 100%, with a defined observation window and a kill
switch. Watch crash-free sessions, startup failures, update failures and support
volume — not just install counts.

Rollback options, best to worst:

1. **Server-side flag** that disables the new behaviour without shipping code.
2. **Re-point the update feed** to the previous version and publish a fixed
   build with a higher version number (clients rarely downgrade).
3. **Store rollout halt** (mobile), which stops new installs but does not revert
   users who already updated.
4. **Reinstall instructions**, which lose user trust and sometimes data.

If the release includes a one-way data migration, none of the first three fully
work. Design migrations to be backward-compatible for at least one release.

## Delta updates and bandwidth

Full-package updates are simpler and more robust. Deltas matter when the artifact
is large or the audience is on metered connections.

- Block-level deltas (bsdiff, zstd dictionaries) require the exact previous
  artifact; keep several old versions on the CDN.
- Sign the delta and the resulting artifact, not just the transport.
- Always keep a full-package fallback. A delta chain that cannot be satisfied
  strands the user.
- CDN caching must vary on architecture, channel and version.

## Lifecycle and deprecation

A deprecation is a scheduled, communicated removal, not an accidental break.

1. Announce in the changelog and, for libraries, in the API docs.
2. Emit a runtime warning with the replacement and a removal date.
3. Keep the old path for at least one minor release, longer for libraries with
   slow consumers.
4. Remove it in a major release, and say so in the migration guide.
5. Stop building artifacts for end-of-life platforms explicitly; do not let them
   fail mysteriously.

Track end-of-life dates for the runtimes you depend on: Node, Python, .NET, Qt,
GTK, Electron, Android API levels, Windows versions. Shipping a build on an
unsupported runtime is a security decision, whether or not it was made
deliberately.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| "App is damaged" on macOS | Not notarised, or signature invalid after packaging | Sign the app before creating the DMG, notarise, staple |
| SmartScreen warning on every install | New certificate with no reputation, or unsigned | Sign with a reputable certificate, submit for reputation, ship MSIX |
| Flatpak cannot see user files | Sandbox has no filesystem permission | Add a portal-based flow or a narrowly scoped `--filesystem` permission |
| AppImage fails to start | FUSE missing, or bundled glibc too new | Document FUSE requirement, build against an older baseline |
| Update loops forever | Feed serves the same version, or version comparison is string-based | Compare SemVer numerically; publish monotonic versions |
| Update bricks installs | No signature check, partial download, no rollback | Verify signature/hash, write atomically, keep previous version |
| MSIX install fails for some users | Package identity, architecture or minimum OS mismatch | Test the matrix; declare `TargetDeviceFamily` honestly |
| Store review rejects build | Missing privacy policy, permissions not declared, SDK too old | Read the store policy before submission, not after |
| Uninstall leaves data | Installer does not own the data directory | Document data location; offer explicit "remove user data" |

## Release verification

For every artifact, before announcing:

```bash
# Linux: inspect the package contents and dependencies
dpkg-deb -I dist/app_2.4.1_amd64.deb
dpkg-deb -c dist/app_2.4.1_amd64.deb | head
rpm -qip dist/app-2.4.1.x86_64.rpm
flatpak run --command=sh com.example.App -c 'echo sandbox-ok'

# Windows: signature and install on a clean VM
signtool verify /pa /v dist\app-2.4.1-x64.msix
Get-AppxPackage -Name com.example.App

# macOS: signature, notarisation, gatekeeper
codesign --verify --deep --strict --verbose=2 App.app
spctl --assess --type execute --verbose App.app
xcrun stapler validate App.app
```

Then: install on a machine that never had the app, launch it, use the feature
that changed, update from the previous version, uninstall, confirm no orphaned
service or data you did not document.

## Related

- `references/platforms/linux/packaging.md` — package formats in depth.
- `references/platforms/windows/packaging-distribution.md` — installers and signing.
- `references/engineering/deployment/ci-cd-and-release.md` — automating the release.
- `references/engineering/security/quality-security.md` — update-channel threat model.

## Sources

- <https://flatpak.org/>
- <https://snapcraft.io/docs>
- <https://learn.microsoft.com/windows/msix/>
- <https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution>
- <https://tauri.app/plugin/updater/>
- <https://sparkle-project.org/>
- <https://semver.org/>

