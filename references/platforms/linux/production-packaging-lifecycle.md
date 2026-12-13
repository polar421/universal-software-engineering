---
title: "Linux package lifecycle: build, install, upgrade, downgrade, remove and verify"
topic: "platforms/linux/production-packaging-lifecycle"
scope: "A complete Linux packaging contract for AppImage, Flatpak, DEB, RPM and Arch artifacts, including disposable install tests, signed repositories, permissions, desktop integration and rollback"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.debian.org/doc/debian-policy/
  - https://www.debian.org/doc/manuals/debian-handbook/
  - https://rpm-packaging-guide.github.io/
  - https://rpm.org/docs/
  - https://wiki.archlinux.org/title/PKGBUILD
  - https://wiki.archlinux.org/title/Pacman
  - https://docs.flatpak.org/
  - https://docs.appimage.org/
  - https://appimage.github.io/
related:
  - references/platforms/linux/linux-first-linux-packaging.md
  - references/platforms/linux/packaging.md
  - references/platforms/linux/production-distro-compatibility.md
  - references/platforms/linux/production-release-operations.md
  - labs/linux-package-lifecycle/README.md
---

# Linux package lifecycle

A package is not finished when the build prints `Success`. It is finished when a
clean machine can install it, launch it, upgrade it, downgrade it, remove it,
reinstall it, and explain what happened to its data, permissions and desktop
integration along the way. Each of those operations exercises a different part
of the package contract:

- install proves dependency metadata, file ownership and maintainer scripts;
- launch proves the payload, loader path, shared libraries and runtime data;
- upgrade proves version comparison and configuration preservation;
- downgrade proves that the old package is still installable and that state is
  forward-compatible enough to survive;
- remove proves that files and services are removed without deleting user data
  that the package does not own;
- reinstall proves idempotence after partial state.

A recipe that parses, an archive that lists the right files, or a binary run
from an extracted tree is not an installed package. Record those as separate
evidence classes.

## Contents

- [Workflow](#workflow)
- [Build the same payload once](#build-the-same-payload-once)
- [DEB](#deb)
- [RPM](#rpm)
- [Arch package](#arch-package)
- [AppImage](#appimage)
- [Flatpak](#flatpak)
- [Signed repositories](#signed-repositories)
- [Disposable environments](#disposable-environments)
- [Upgrades, downgrades and data](#upgrades-downgrades-and-data)
- [Permissions and ownership](#permissions-and-ownership)
- [Failure modes](#failure-modes)
- [Validation](#validation)
- [Sources and related pages](#sources-and-related-pages)

## Workflow

1. Fix one source revision and one staged payload. Build every format from that
   same payload with `DESTDIR` and `PREFIX`; do not compile a separate variant
   inside each recipe.
2. Build two versions, not one. A package that has never been upgraded is only
   half tested. Use a patch version for the second build.
3. Inspect metadata and payload before installing: package name, version,
   architecture, dependencies, files, modes, owner, desktop entry, icon,
   license, changelog and checksums.
4. Install into a disposable environment: a throwaway container for
   package-manager behaviour, a VM for booted-system behaviour, or a user-scoped
   sandbox for AppImage/Flatpak. Never use the workstation's package database
   for a destructive test.
5. Run the packaged executable, not the build-tree binary. Verify its version,
   configuration path, data path, permissions and one real function.
6. Upgrade to version 2, then downgrade to version 1, remove, and reinstall.
   Check the version after each step and whether user configuration survived.
7. Verify desktop integration with `desktop-file-validate`, an icon lookup and,
   where possible, a real menu or portal query.
8. Sign what the format supports and test the negative path: a wrong key,
   corrupt archive or missing repository key must fail closed.
9. Destroy the disposable environment and record exactly which layers were
   native, containerised, user-scoped or merely inspected.

## Build the same payload once

Use a deterministic staging root:

```bash
make install DESTDIR="$PWD/build/stage" PREFIX=/usr
find "$PWD/build/stage" -printf '%M %u:%g %p\n' | sort
```

The expected tree for a small desktop CLI is:

```text
/usr/bin/packaging-lifecycle
/usr/share/applications/org.example.PackagingLifecycle.desktop
/usr/share/icons/hicolor/scalable/apps/org.example.PackagingLifecycle.svg
/usr/share/metainfo/org.example.PackagingLifecycle.metainfo.xml
/usr/share/doc/packaging-lifecycle/README.md
/usr/share/licenses/packaging-lifecycle/LICENSE
```

Check modes explicitly. A configuration file written by the application should
be `0600` under the user's config directory, not a world-readable file in
`/etc`. System-wide defaults belong in `/usr/share`, not in a mutable home
directory, and user state belongs under `$XDG_CONFIG_HOME`, `$XDG_DATA_HOME` or
`$XDG_STATE_HOME`.

## DEB

Build with `dpkg-deb`, then inspect before installing:

```bash
dpkg-deb --build --root-owner-group build/deb \
  build/packaging-lifecycle_1.0.0-1_amd64.deb
dpkg-deb --info build/packaging-lifecycle_1.0.0-1_amd64.deb
dpkg-deb --contents build/packaging-lifecycle_1.0.0-1_amd64.deb
```

A minimal control file must state the package name, version, architecture,
maintainer, description and dependency relationship. `Depends: libc6` is not a
formality: it lets `dpkg` refuse an installation on a system that cannot load
the binary. Test both the direct `dpkg -i` path and the repository path through
`apt`, because `apt` resolves dependencies while `dpkg` does not.

The DEB lifecycle probe should observe:

```text
install=ok launch=ok upgrade=ok downgrade=ok remove=ok reinstall=ok
config=preserved permissions=0600 desktop=present
```

`config=preserved` means the test wrote a value under a temporary `HOME`, then
read the same value after upgrade and downgrade. It does not mean the package
manager owns that file; it should not. `remove=ok` means the binary and package
metadata are gone, while the user configuration remains until the user asks to
delete it.

## RPM

Build in a disposable `rpmbuild` tree:

```bash
rpmbuild --define "_topdir $PWD/build/rpmbuild" \
         --define "_sourcedir $PWD/build" \
         -bb packaging/rpm/packaging-lifecycle.spec
rpm -qip build/rpmbuild/RPMS/x86_64/packaging-lifecycle-1.0.0-1.x86_64.rpm
rpm -qlp build/rpmbuild/RPMS/x86_64/packaging-lifecycle-1.0.0-1.x86_64.rpm
```

Do not use `--nodeps` in a production recipe. It is acceptable only when
documenting a cross-build on a host whose RPM database cannot resolve the
BuildRequires, and that limitation must be written down. On Fedora, test
`rpm -i`, `rpm -U`, `rpm -e`, and a reinstall. Where a repository is used, test
`dnf` metadata refresh and signature verification separately from the raw RPM.

## Arch package

A `PKGBUILD` is a build recipe, not an installed package. Build with
`makepkg --nodeps` only in a disposable environment when the host cannot resolve
build dependencies, and record that. Inspect with `pacman -Qip` and
`pacman -Qlp`, install with `pacman -U --noconfirm`, then test upgrade,
downgrade, removal and reinstall. Arch's rolling model makes exact version
downgrades a package-cache concern; retain both package files in the test
artifact directory so the downgrade is real rather than hypothetical.

A detached signature can be checked with `gpg --verify`, but that is not the
same as configuring a trusted pacman keyring. If the repository trust path is
not tested, say so.

## AppImage

An AppImage is a self-mounting filesystem and runtime, not a package manager
transaction. Build an AppDir with a desktop file, icon, `AppRun` and the binary,
then use `appimagetool`:

```bash
ARCH=x86_64 appimagetool build/AppDir \
  build/PackagingLifecycle-1.0.0-x86_64.AppImage
./build/PackagingLifecycle-1.0.0-x86_64.AppImage --version
```

If FUSE is unavailable, `--appimage-extract-and-run` is a valid fallback, but
record which path ran. Test replacement as the upgrade mechanism: put version 2
at the same path, execute it, and verify the reported version changed without a
package database entry. AppImage signing is a separate feature; building an
unsigned AppImage does not prove signing.

## Flatpak

Flatpak has the strongest separation between build, repository, installation
and runtime:

```bash
flatpak run --command=flatpak-builder org.flatpak.Builder \
  --force-clean --repo=build/flatpak/repo build/flatpak/build \
  build/flatpak/org.example.PackagingLifecycle.yml
flatpak build-update-repo --gpg-sign="$KEY_ID" build/flatpak/repo
flatpak remote-add --user --gpg-import=key.gpg local-repo \
  "file://$PWD/build/flatpak/repo"
flatpak install --user -y local-repo org.example.PackagingLifecycle
flatpak run org.example.PackagingLifecycle --version
```

The manifest pins a runtime and SDK branch. A successful build proves the
sandbox payload assembled; it does not prove that portals, a GUI, audio, a GPU
or a desktop session work. Test the installed command and, when a display is
available, launch the GUI and exercise one portal-mediated action. Test the
missing-key path: installing from a signed repository without importing the
key must fail.

## Signed repositories

A signature is useful only when the client trusts a key that an attacker does
not control. For a disposable lab, generate a test key in a temporary
`GNUPGHOME`, export the public key, and import it into the disposable client.
Never reuse a production key or write a private key into the repository.

For Debian, generate `Packages`, compress it, create `Release`, clearsign it into
`InRelease`, and configure `apt` with `signed-by=`. Test a wrong key and a
tampered `InRelease` as negative cases. For RPM, `rpmsign --addsign` plus
`rpm -K` proves package integrity, but `dnf repo_gpgcheck` is a separate policy
test. For Flatpak, `flatpak build-sign` and `build-update-repo --gpg-sign`
produce a signed summary; the client must import the matching public key.

| Format | Artifact signature | Repository metadata | Client trust tested |
| --- | --- | --- | --- |
| DEB | optional | `InRelease`/`Release.gpg` | yes, with disposable key |
| RPM | `rpmsign --addsign` | `repomd.xml.asc` | package `rpm -K`; full dnf policy not claimed |
| Arch | detached `.sig` | database signature | pacman keyring path requires separate test |
| AppImage | embedded signature support | none | not exercised |
| Flatpak | repository summary | `summary.sig` | yes, with disposable key |

The table describes what the lab actually exercised. Do not upgrade a checked
column into a repository-policy claim without a client-side test.

## Disposable environments

Containers are excellent for package-manager operations because they are cheap,
isolated and disposable. They are not installed distributions: they share the
host kernel, may lack systemd, SELinux/AppArmor policy, a display server and the
distribution's full filesystem layout. Use this vocabulary:

- **containerised distro test**: a package was installed and run in a container
  userspace;
- **installed-system test**: a package was installed in a booted VM or physical
  machine with that distribution's init, kernel and policy;
- **user-scoped test**: AppImage or Flatpak ran as the current user without a
  system package transaction;
- **recipe/static check**: the metadata parses but nothing was installed.

A package lifecycle lab should run at least DEB in Debian, RPM in Fedora and an
Arch package in Arch, each in a fresh container, and state that the kernel and
init are the host's. If a booted VM is available, repeat the install there and
record it separately. Do not call a container a clean Debian machine.

## Upgrades, downgrades and data

Test version ordering, not just file replacement. A downgrade can fail because
the package manager refuses an older version, because a migration changed the
data format, or because the old binary cannot read the new configuration. Write
a small state file before the upgrade, read it after the downgrade, and record
the result. If the application has a schema migration, test the downgrade path
as a compatibility problem; do not assume that reinstalling an old binary
reverses a migration.

For system services, test whether the package stops and starts the unit, whether
it preserves state, and whether removal leaves an orphaned unit. Disabling and
stopping a service is a lifecycle operation; deleting its data is not.

## Permissions and ownership

Check the package payload's owner and mode, the directories it creates, and the
runtime files it writes. Common defects:

- a config file installed `0644` in `/etc` but containing a secret;
- a setuid helper that is not needed;
- a state directory created as root but written by a user service;
- a desktop file that is not readable by the session;
- an AppImage that extracts into a world-writable temporary directory without
  checking symlinks;
- a Flatpak with `--filesystem=home` when the file portal would suffice.

Package installation as root must not create user-writable files in system
directories. Conversely, a user service must not need root to write its own
state.

## Failure modes

| Symptom | Likely cause | Check |
| --- | --- | --- |
| Installs but will not launch | wrong interpreter, missing SONAME, wrong RPATH | `ldd`, `readelf -d`, run installed path |
| Upgrade says already newest | epoch/version comparison, repository not refreshed | `dpkg --compare-versions`, `rpmdev-vercmp`, `vercmp` |
| Downgrade refused | package manager policy or dependency pin | inspect candidate versions and dependency solver output |
| User settings lost | upgrade replaced a config file instead of preserving it | conffile policy, config path, test state file |
| Desktop icon missing | icon name/theme mismatch, cache not updated | `desktop-file-validate`, icon lookup, `update-desktop-database` |
| Signature check fails | wrong key, expired key, unsigned metadata, clock | `gpg --verify`, repository keyring, system time |
| Flatpak runs but cannot open files | sandbox permissions/portal not available | `flatpak info --show-permissions`, portal query |
| AppImage fails on another distro | bundled library/loader mismatch or FUSE | `--appimage-extract-and-run`, `ldd`, runtime version |

## Validation

The minimum evidence set is:

```text
artifacts=ok versions=1.0.0 1.1.0
deb_lifecycle=ok install=ok launch=ok upgrade=ok downgrade=ok remove=ok reinstall=ok
rpm_lifecycle=ok install=ok launch=ok upgrade=ok downgrade=ok remove=ok reinstall=ok
arch_lifecycle=ok install=ok launch=ok upgrade=ok downgrade=ok remove=ok reinstall=ok
appimage_lifecycle=ok install_free=yes version=1.0.0 version=1.1.0
flatpak_lifecycle=ok install=ok launch=ok upgrade=latest run=signed_repo_ok
deb_repo=ok signed=InRelease install=1.0.0 upgrade=1.1.0 remove=ok
negative=wrong_key_rejected corrupt_appimage_rejected flatpak_missing_key_rejected
```

If a line is absent, do not infer it. A build-only run is `packaged`, not
`installed`. A container install is `containerised`, not `native installed`.
A signed artifact is not a trusted repository until a client imports the key
and accepts the metadata.

## Sources and related pages

- Debian Policy Manual and Debian Handbook for package metadata, conffiles and
  maintainer scripts.
- RPM Packaging Guide and RPM documentation for spec files, signatures and
  repository metadata.
- Arch Wiki `PKGBUILD` and `pacman` for package build and transaction behaviour.
- Flatpak documentation for manifests, sandbox permissions, repositories and
  signing.
- AppImage documentation for AppDir, runtime, FUSE and signing.
- Related: `references/platforms/linux/linux-first-linux-packaging.md`,
  `references/platforms/linux/packaging.md`,
  `references/platforms/linux/production-distro-compatibility.md`,
  `references/platforms/linux/production-release-operations.md`.
- Executed evidence: `labs/linux-package-lifecycle/README.md`.
