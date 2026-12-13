---
title: "Linux packaging matrix: AppImage, Flatpak, RPM, DEB and Arch"
topic: "platforms/linux/linux-first-linux-packaging"
scope: "Choosing a Linux package format, building real artifacts on CachyOS, validating payloads, and separating a manifest check from an installed package"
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
  - references/platforms/linux/packaging.md
  - references/platforms/linux/linux-first-linux-abi-libraries.md
  - references/platforms/linux/linux-first-linux-native-testing.md
  - labs/linux-native-packaging/README.md
---

# Linux packaging matrix

Linux packaging is not one format with five spellings. Each format answers a
different distribution and update problem:

- a distribution package integrates with that distribution's package manager,
  dependencies and policy;
- Flatpak ships an application with a shared runtime and a sandbox;
- AppImage ships a single executable file with bundled dependencies;
- Snap ships a confined application with its own update channel.

The choice changes the security model, the update mechanism, the filesystem
layout and what "tested" means. This page focuses on the matrix and on
artifact-level verification. The detailed format mechanics live in
`references/platforms/linux/packaging.md`; do not duplicate those recipes here.

## Choose by distribution contract

| Format | Best fit | Dependency model | Sandbox | Update path |
| --- | --- | --- | --- | --- |
| DEB | Debian, Ubuntu, Mint | Distro packages, strict dependencies | None by default | `apt` repository |
| RPM | Fedora, RHEL family, openSUSE | Distro packages, rich dependencies | SELinux may apply | `dnf`/`zypper` repository |
| Arch package | Arch, CachyOS, derivatives | Rolling repos and exact versions | None by default | `pacman` repository |
| Flatpak | Desktop apps across distros | Shared runtime + bundled app | Yes, portal-mediated | Flatpak remote |
| AppImage | Portable desktop app, no install | Bundled; host FUSE/loader assumptions | No | Application's own updater |
| Snap | Ubuntu-centric desktop/server | Base snap + bundled app | Yes, snap confinement | Snap Store |
| Nix | Reproducible environments | Content-addressed store | Optional | Nix profile/channel |

A project can ship more than one. The mistake is assuming one artifact proves
another: a DEB does not validate a Flatpak sandbox, and an AppImage does not
validate Arch dependency metadata.

## The common payload

All formats should install the same staged tree:

```text
/usr/bin/packaging-demo
/usr/share/doc/packaging-demo/README.md
/usr/share/licenses/packaging-demo/LICENSE
```

Use `DESTDIR` and `PREFIX` so the same `make install` drives every recipe:

```bash
make install DESTDIR="$PWD/build/deb" PREFIX=/usr
make install DESTDIR="$PWD/build/rpmbuild/BUILDROOT/..." PREFIX=/usr
```

Do not let each packaging script compile its own variant. A different compiler
flag or source revision under each format makes comparison meaningless.

## DEB: build and inspect

A minimal package tree has `DEBIAN/control` and the staged payload:

```bash
dpkg-deb --build --root-owner-group build/deb build/packaging-demo_1.0.0-1_amd64.deb
dpkg-deb --info build/packaging-demo_1.0.0-1_amd64.deb
dpkg-deb --contents build/packaging-demo_1.0.0-1_amd64.deb
rm -rf build/deb-extract
dpkg-deb -x build/packaging-demo_1.0.0-1_amd64.deb build/deb-extract
build/deb-extract/usr/bin/packaging-demo --version
```

The control file should state `Architecture`, `Depends`, `Maintainer` and a
useful `Description`. `Installed-Size` is advisory but should be plausible.
Package installation, upgrade, removal, maintainer scripts, conffiles, triggers,
signing and repository metadata are separate tests. Extraction and execution
prove the payload, not the package manager integration.

## RPM: build and inspect

The spec needs `%prep`, `%build`, `%install`, `%files` and a valid changelog
date. Build into a disposable topdir:

```bash
rpmbuild --nodeps --define "_topdir $PWD/build/rpmbuild" -bb packaging/rpm/packaging-demo.spec
rpm -qip build/rpmbuild/RPMS/x86_64/packaging-demo-1.0.0-1.x86_64.rpm
rpm -qlp build/rpmbuild/RPMS/x86_64/packaging-demo-1.0.0-1.x86_64.rpm
```

`--nodeps` is appropriate only for a local payload lab whose host package
database cannot resolve RPM `BuildRequires` (for example, an Arch host). It is
not a production build recipe. On Fedora/RHEL, use a clean build root or mock
and let the dependency resolver do its job.

RPM's automatic dependency generation records `libc.so.6(GLIBC_2.xx)` and
other shared-library requirements. Inspect them; they are part of the
compatibility contract. Debuginfo subpackages are normal and should not be
confused with the runtime payload.

## Arch: PKGBUILD and makepkg

```bash
makepkg -f --nodeps --nocheck
bsdtar -tf packaging-demo-1.0.0-1-x86_64.pkg.tar.zst
namcap packaging-demo-1.0.0-1-x86_64.pkg.tar.zst
```

`makepkg` expects to run as a normal user with `base-devel`; it is not a root
build tool. A local `sha256sums=('SKIP')` is acceptable for a disposable lab but
not for a distributable PKGBUILD. Replace it with the real digest and test
`makepkg --printsrcinfo > .SRCINFO` and a clean source checkout.

A package that merely extracts is not validated for Arch policy. Check
dependencies, file ownership, license installation, optdepends, install
scripts and whether `/usr` is the only install prefix.

## Flatpak: manifest versus sandbox

A Flatpak manifest names a runtime, SDK, command, finish arguments and modules.
YAML parsing only proves the shape:

```bash
python3 -c 'import yaml; yaml.safe_load(open("org.freebuff.PackagingDemo.yml"))'
flatpak-builder --user --install --force-clean build-dir org.freebuff.PackagingDemo.yml
flatpak run org.freebuff.PackagingDemo
flatpak run --command=sh org.freebuff.PackagingDemo
```

The second and third commands need `flatpak-builder`, a runtime and an SDK.
Without them, say "manifest validated", not "Flatpak built". The sandbox test
must inspect:

- which files are visible under `/app`, `/usr` and the home directory;
- whether the Wayland/X11 socket is present;
- whether the portal responds;
- whether network access is denied or allowed;
- whether the app can write outside its granted directories.

The finish arguments are the permission model. A broad `--filesystem=home`
turns a sandboxed app into a nearly unrestricted one for user data.

## AppImage: AppDir versus final image

An AppDir needs `AppRun`, a desktop file, an icon and the payload. The final
AppImage also needs a runtime and `appimagetool`:

```bash
make install DESTDIR=packaging/appimage/AppDir PREFIX=/usr
chmod +x packaging/appimage/AppDir/AppRun
ARCH=x86_64 appimagetool packaging/appimage/AppDir PackagingDemo-x86_64.AppImage
```

On the evidence host, `appimagetool` was absent. The lab validated the AppDir
and the build script, and recorded `appimagetool=absent`, not a built AppImage.
A future run must test the final file on a clean system, including FUSE or the
`--appimage-extract` fallback, the bundled library set and the desktop
integration.

AppImage does not provide a sandbox. Bundling libraries can improve
portability and can also create conflicts with graphics drivers, glibc and
desktop integration. Test the artifact, not just the AppDir.

## Signing and update metadata

Artifact hashes are not signatures. A production repository needs:

- package signatures and a published key;
- repository metadata signed by the same trust root;
- version monotonicity and downgrade policy;
- an update client that verifies signatures before installing;
- a revocation and key-rotation plan.

For Flatpak, OSTree commits and the remote's GPG key are part of the trust
chain. For AppImage, the application's updater is responsible for its own
signature policy. For DEB/RPM, repository metadata and package signatures must
both be checked. None of this was executed in the Phase 7 lab; the packages
were unsigned local artifacts.

## Testing a package properly

| Level | Test | What it proves |
| --- | --- | --- |
| L1 | Recipe parses and payload files exist | Metadata and layout only |
| L2 | Package builds and extracts | Archive construction |
| L3 | Extracted binary runs | Payload runtime |
| L4 | Package installs with the native manager | Dependency and scriptlet behaviour |
| L5 | Fresh install, upgrade and remove | Lifecycle and file ownership |
| L6 | Signed repository install | Trust chain and metadata |
| L7 | Clean machine/VM with no dev tools | Reproducible user experience |

The Phase 7 lab reaches L3 for DEB, RPM and Arch, and L1 for AppImage and
Flatpak. It does not claim L4-L7.

## Workflow

1. Stage one payload with `DESTDIR` (or an equivalent staging root) and keep the
   build reproducible and independent of the host package database.
2. Build the DEB, RPM and Arch artifacts with their native tools; inspect
   control/metadata and list the payload before running anything.
3. Extract each artifact into a clean directory and execute the packaged binary;
   that is artifact evidence, not installation evidence.
4. Install the artifact in a disposable VM or container with the distribution's
   package manager and test dependency resolution, upgrade, removal and
   signature policy.
5. Validate the AppImage AppDir and Flatpak manifest separately; record absent
   builders instead of treating a recipe as a built artifact.
6. Sign and publish only through a documented repository process, then record
   the exact artifacts, hashes and unexecuted install paths.

## Failure modes

| Symptom | Cause | Check |
| --- | --- | --- |
| Package builds but binary fails after install | RPATH/build-tree paths | `readelf -d`; install and run from `/usr/bin` |
| `dpkg-deb` succeeds, `apt install` fails | Missing dependency or maintainer script error | `dpkg -i` in a disposable environment; read the error |
| RPM build refuses to start | Missing `BuildRequires` or wrong topdir | Use mock/clean chroot; inspect the spec |
| `makepkg` refuses root | Arch policy | Run as a normal user with `base-devel` |
| Flatpak manifest parses, build fails | Missing runtime/SDK or source path | Install the SDK; inspect `flatpak-builder` logs |
| AppImage will not start | FUSE, missing runtime or loader mismatch | `--appimage-extract`; test on a clean host |
| Package works on builder, not target | Builder has newer libc/libraries | Build against the target baseline and inspect symbols |
| Signature verifies but update downgrades | No version/monotonicity policy | Enforce version and repository metadata policy |

## Validation

```bash
cd labs/linux-native-packaging
make test
./scripts/package-deb.sh
./scripts/package-rpm.sh
./scripts/package-arch.sh
dpkg-deb -x build/packaging-demo_1.0.0-1_amd64.deb build/deb-extract
build/deb-extract/usr/bin/packaging-demo --version
```

Observed on CachyOS: three artifacts built; all three payloads extracted and
reported `packaging-demo 1.0.0`; `desktop-file-validate` passed; the AppImage
AppDir and Flatpak manifest passed static checks. AppImage and Flatpak final
artifacts were not produced because `appimagetool` and `flatpak-builder` were
not installed. No package was installed or signed.

## Sources and related pages

- Debian Policy: https://www.debian.org/doc/debian-policy/
- RPM packaging guide: https://rpm-packaging-guide.github.io/
- Arch PKGBUILD: https://wiki.archlinux.org/title/PKGBUILD
- Flatpak documentation: https://docs.flatpak.org/
- AppImage documentation: https://docs.appimage.org/
- `references/platforms/linux/packaging.md`
- `references/platforms/linux/linux-first-linux-abi-libraries.md`
- `labs/linux-native-packaging/README.md`
