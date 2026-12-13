---
title: "Template: Linux package release evidence"
topic: "templates/linux-package-release-evidence"
scope: "Record the exact artifact, install, lifecycle, signature and repository evidence for AppImage, Flatpak, DEB, RPM and Arch releases"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.debian.org/doc/debian-policy/
  - https://rpm-packaging-guide.github.io/
  - https://wiki.archlinux.org/title/PKGBUILD
  - https://docs.flatpak.org/
  - https://docs.appimage.org/
related:
  - references/platforms/linux/production-packaging-lifecycle.md
  - references/platforms/linux/production-distro-compatibility.md
  - labs/linux-package-lifecycle/README.md
---

# Linux package release evidence

Copy this template into the release record. Replace every `<...>` placeholder and
delete rows that genuinely do not apply. Do not mark a format verified because
its recipe parses.

## Release identity

| Field | Value |
| --- | --- |
| Project | `<name>` |
| Version | `<1.2.3-1>` |
| Source revision | `<git sha or archive digest>` |
| Build host | `<CachyOS/Arch/Debian/... + kernel>` |
| Toolchain | `<compiler, build system, packaging tools>` |
| Build date | `<YYYY-MM-DD>` |
| Artifacts | `<paths and SHA-256>` |
| SBOM | `<path>` |
| Signing key | `<fingerprint; test key or production key>` |

## Format matrix

| Format | Built | Installed | Launched | Upgrade | Downgrade | Remove | Reinstall | Signed | Repository tested |
| --- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| AppImage | `<yes/no>` | `<n/a/user>` | `<yes/no>` | `<replace>` | `<replace>` | `<delete>` | `<n/a>` | `<yes/no>` | `<n/a>` |
| Flatpak | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` |
| DEB | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` |
| RPM | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` |
| Arch | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` | `<yes/no>` |

State the layer for each cell in the notes: native, container userspace, booted
VM or user-scoped. A container install is not an installed system.

## Exact commands and output

```text
$ <build command>
<output>

$ <install command>
<output>

$ <installed binary> --version
<output>

$ <upgrade command>
<output>

$ <downgrade command>
<output>

$ <remove command>
<output>
```

## Lifecycle checks

- [ ] Installed binary reports the expected version.
- [ ] Configuration survives upgrade and downgrade.
- [ ] Removal deletes package-owned files and leaves user data.
- [ ] Reinstall is idempotent.
- [ ] Dependencies resolve without `--force`/`--nodeps`.
- [ ] Desktop file validates and `Exec` resolves.
- [ ] Icon name resolves in the active theme.
- [ ] Runtime config files have intended owner/mode.
- [ ] No secret is installed in a world-readable file.
- [ ] Package manager metadata has the correct architecture and dependencies.

## Signature and repository checks

```text
$ <sign command>
<output>

$ <verify command>
<key fingerprint: ...>
<result: good signature / rejected>

$ <client install from repository>
<output>
```

Negative checks:

- [ ] Wrong key rejected.
- [ ] Corrupt artifact rejected.
- [ ] Missing repository key rejected.
- [ ] Tampered metadata rejected.

## Boundaries

| Claim | Evidence class | Not proven |
| --- | --- | --- |
| `<format built>` | packaged | install/launch |
| `<format installed>` | containerised or installed-system | booted init/kernel/policy |
| `<signature verified>` | static/integration | production PKI |
| `<repository install>` | integration | public repository trust |

## Sign-off

| Role | Name | Date |
| --- | --- | --- |
| Release owner | `<name>` | `<date>` |
| Verifier | `<name>` | `<date>` |

Attach the lab log or release log. The signature is evidence only if a clean
client imported the public key and verified the artifact or metadata.
