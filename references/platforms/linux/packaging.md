---
title: "Linux packaging: from build output to installable software"
topic: "platforms/linux/packaging"
scope: "Build and ship AppImage, Flatpak, Snap, deb, RPM, Arch packages, Nix and portable tarballs, with signing, updates and clean-system testing"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.appimage.org/
  - https://docs.flatpak.org/
  - https://snapcraft.io/docs
  - https://www.debian.org/doc/debian-policy/
  - https://rpm-packaging-guide.github.io/
  - https://wiki.archlinux.org/title/PKGBUILD
  - https://nixos.org/manual/nixpkgs/stable/
  - https://github.com/ximion/appstream
related:
  - references/platforms/linux/desktop-integration.md
  - references/platforms/linux/distributions.md
  - references/engineering/deployment/packaging-and-updates.md
  - references/platforms/cross-platform/build-and-test-matrix.md
---

# Linux packaging

Linux has no single application installer. A binary that runs on the development
machine is not a product until it is delivered in a format the target system can
install, update and remove without breaking other software. The format also
decides the dependency contract: whether you ship your libraries, borrow the
distribution's, or run inside a runtime that supplies them.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Choose a format](#choose-a-format)
- [What every package must contain](#what-every-package-must-contain)
- [AppImage](#appimage)
- [Flatpak](#flatpak)
- [Snap](#snap)
- [Debian packages](#debian-packages)
- [RPM packages](#rpm-packages)
- [Arch packages and the AUR](#arch-packages-and-the-aur)
- [Nix and source releases](#nix-and-source-releases)
- [Portable tarballs and library paths](#portable-tarballs-and-library-paths)
- [Signing and updates](#signing-and-updates)
- [Testing on a clean system](#testing-on-a-clean-system)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources and related pages](#sources-and-related-pages)

## When to use this page

- You have a working build and need to decide how to distribute it.
- A package installs but the application cannot find a library, icon or plugin.
- You need to ship on several distributions without building a package for each.
- An AppImage fails on a newer distribution, or a Flatpak cannot access a file.
- You are preparing a Flathub, AUR, COPR or Snap Store submission.
- You need signing, repository metadata or an update path.

Desktop integration files are covered in
`references/platforms/linux/desktop-integration.md`; distribution-specific toolchains in
`references/platforms/linux/distributions.md`; the cross-platform
packaging and update strategy in `references/engineering/deployment/packaging-and-updates.md`.

## Choose a format

| Format | Ships its dependencies | Sandbox | Best for | Main cost |
| --- | --- | --- | --- | --- |
| AppImage | Yes, whatever you bundle | No | Single-file distribution, upstream releases, older distros | No dependency resolution, no central updates, FUSE requirement |
| Flatpak | Shared runtime | Yes (portal-mediated) | Desktop apps on many distros, Flathub distribution | Runtime download, sandbox work, manifest maintenance |
| Snap | Base snap | Yes (AppArmor) | Ubuntu-first products, server tools, automatic updates | Confinement debugging, store review, slower first start |
| deb | Distribution libraries | No | Debian, Ubuntu, Mint, Pop!_OS | Per-release builds, dependency floor |
| RPM | Distribution libraries | No | Fedora, RHEL, openSUSE | Per-release builds, spec maintenance |
| Arch package | Distribution libraries | No | Arch, CachyOS, EndeavourOS, Manjaro | Rolling-release rebuilds |
| Nix | Pinned store paths | Optional | NixOS and reproducible environments | Learning curve, store size |
| Tarball | Depends on build | No | Advanced users, servers, source releases | No integration, no updates |

Two rules cut through most of the decision:

1. **Do not ship a self-updater in a package-managed build.** If `dpkg`, `rpm`,
   `pacman`, Flatpak or Snap owns the files, an in-app update that overwrites
   them creates a package database that lies. Detect the install source and
   either defer to the package manager or ship the self-updating format
   (AppImage) and say so.
2. **Build against the oldest environment you support, or ship the runtime.**
   glibc symbol versioning means a binary built on a new distribution will not
   start on an older one. Flatpak and AppImage solve this by construction;
   deb/RPM do not.

## What every package must contain

Regardless of format, a desktop application needs:

```text
/usr/bin/hello                          the executable
/usr/share/applications/org.example.Hello.desktop
/usr/share/icons/hicolor/scalable/apps/org.example.Hello.svg
/usr/share/icons/hicolor/256x256/apps/org.example.Hello.png
/usr/share/metainfo/org.example.Hello.metainfo.xml
/usr/share/doc/hello/copyright         licence text
/usr/share/doc/hello/changelog.gz      distribution changelog (deb)
/usr/lib/hello/                        private libraries and plugins
/usr/share/hello/                      read-only data
```

The AppStream metainfo file is what GNOME Software and KDE Discover display,
and what Flathub validates:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>org.example.Hello</id>
  <name>Hello</name>
  <summary>Show a greeting</summary>
  <metadata_license>CC0-1.0</metadata_license>
  <project_license>MIT</project_license>
  <description>
    <p>A small demonstration application for packaging guides.</p>
  </description>
  <launchable type="desktop-id">org.example.Hello.desktop</launchable>
  <url type="homepage">https://example.org/hello</url>
  <releases>
    <release version="1.0.0" date="2026-12-04"/>
  </releases>
  <content_rating type="oars-1.1"/>
</component>
```

```bash
appstreamcli validate --no-net org.example.Hello.metainfo.xml
```

A console application uses `<component type="console-application">` and must
declare the installed executable, or validation reports
`console-app-no-binary`:

```xml
<component type="console-application">
  <id>org.example.Hello</id>
  <name>Hello</name>
  <summary>Show a greeting</summary>
  <metadata_license>CC0-1.0</metadata_license>
  <project_license>MIT</project_license>
  <description>
    <p>A command-line demonstration whose packaging metadata is validated in CI.</p>
  </description>
  <provides>
    <binary>hello</binary>
  </provides>
  <releases>
    <release version="1.0.0" date="2026-12-05"/>
  </releases>
</component>
```

`appstreamcli` returns exit 0 only when the file has no warnings. A warning
returns non-zero (exit 3 in the version tested), so a package pipeline that
treats any non-zero exit as failure is correct only if it also fixes the
warnings. Keep `--no-net` in offline builds; without it the validator may try to
fetch remote data.

Version the package, not just the binary. Debian versions use
`upstream-version-revision` (`1.0.0-1`); RPM uses `Version` plus `Release`;
Arch splits `pkgver` and `pkgrel`; Flatpak/Snap/AppImage use the upstream
version. A rebuild that does not change the upstream code still needs a new
package revision, or users will not receive it.

## AppImage

An AppImage is a self-mounting filesystem image with an `AppRun` entry point.
It runs without installation and without root, which makes it the lowest-friction
format for upstream releases and for distributions you do not build for.

```text
Hello.AppDir/
├── AppRun -> usr/bin/hello
├── hello.desktop
├── hello.png
├── .DirIcon -> hello.png
└── usr/
    ├── bin/hello
    ├── lib/            bundled shared libraries
    └── share/
        ├── applications/org.example.Hello.desktop
        ├── icons/hicolor/...
        └── metainfo/org.example.Hello.metainfo.xml
```

`linuxdeploy` collects dependencies and produces the image:

```bash
# Get the tools (pin versions and verify checksums for reproducible releases)
curl -LO https://github.com/linuxdeploy/linuxdeploy/releases/download/continuous/linuxdeploy-x86_64.AppImage
chmod +x linuxdeploy-x86_64.AppImage

./linuxdeploy-x86_64.AppImage --appdir Hello.AppDir \
  --executable build/hello \
  --desktop-file packaging/org.example.Hello.desktop \
  --icon-file packaging/org.example.Hello.svg

# Optional: add the GTK or Qt plugin so toolkit libraries are collected
./linuxdeploy-x86_64.AppImage --appdir Hello.AppDir --plugin gtk --output appimage
```

If you already have an AppDir, `appimagetool` packages it:

```bash
appimagetool Hello.AppDir Hello-x86_64.AppImage
chmod +x Hello-x86_64.AppImage
./Hello-x86_64.AppImage
```

AppImage uses FUSE to mount itself. Some distributions ship FUSE 3 only, while
the type-2 runtime expects FUSE 2; the observable failure is
`dlopen(): error loading libfuse.so.2`. Options are installing the
distribution's FUSE 2 compatibility package, running with
`--appimage-extract-and-run`, or setting `APPIMAGE_EXTRACT_AND_RUN=1`. Document
this rather than assuming it will not happen.

Updates: AppImage has no repository. Either provide a new download, or integrate
AppImageUpdate/zsync with a signed update file. Check the signature before
executing an update; an AppImage is an executable you downloaded from the
network.

## Flatpak

Flatpak separates the application from the host libraries by running it against
a shared runtime. It is the most robust route for desktop applications across
distributions, and the sandbox is the price.

A minimal manifest:

```yaml
# org.example.Hello.yml
app-id: org.example.Hello
runtime: org.gnome.Platform
runtime-version: '49'        # must exist in the remote; list with flatpak remote-ls
sdk: org.gnome.Sdk
command: hello

finish-args:
  - --share=ipc
  - --socket=wayland
  - --socket=fallback-x11
  - --device=dri
  - --filesystem=xdg-documents:ro

modules:
  - name: hello
    buildsystem: meson
    config-opts:
      - -Dbuildtype=release
    sources:
      - type: dir
        path: .
```

```bash
# Build and install for the current user
flatpak install --user flathub org.flatpak.Builder
flatpak run org.flatpak.Builder --force-clean --install \
  --install-deps-from=flathub build-dir org.example.Hello.yml

flatpak run org.example.Hello
flatpak permission-show org.example.Hello
```

Permissions are the application's API surface. Start with the minimum and add
only what a feature demonstrably needs:

| Permission | Grants | When justified |
| --- | --- | --- |
| `--socket=wayland` | Wayland connection | Any GUI app |
| `--socket=fallback-x11` | X11 when Wayland is absent | GUI apps that support X11 |
| `--share=ipc` | Shared memory | GUI toolkits, some GPU paths |
| `--device=dri` | GPU rendering | Hardware-accelerated UI |
| `--share=network` | Network access | Anything that talks to a server |
| `--filesystem=home` | Entire home directory | Almost never; prefer the file chooser |
| `--filesystem=xdg-download` | One XDG directory | Export/import features |
| `--talk-name=org.freedesktop.secrets` | Keyring access | Storing credentials |
| `--socket=pulseaudio` | Audio playback | Media apps |
| `--device=all` | Devices such as gamepads | Games and hardware tools |

Inside the sandbox, `/usr`, `/app` and the runtime are read-only. Write to
`$XDG_CONFIG_HOME`, `$XDG_DATA_HOME`, `$XDG_CACHE_HOME` or `/tmp` (private).
Host paths outside the granted filesystems do not exist. For file access, use
the FileChooser portal and document handles rather than `--filesystem=home`.

Flathub requirements include a valid AppStream file, a desktop file, an icon,
a licence, no bundled runtime libraries that the runtime already provides, and
a build that works from the manifest alone. Test with
`flatpak run --command=sh org.example.Hello` to inspect the sandbox, and
`flatpak run --log-session-bus` to see denied bus calls.

## Snap

Snap packages run on a base snap with AppArmor confinement. It is the native
route on Ubuntu and works on most distributions with `snapd` installed.

```yaml
# snapcraft.yaml
name: hello
base: core24
version: '1.0.0'
summary: Show a greeting
description: |
  A small demonstration application for packaging guides.
grade: stable
confinement: strict

apps:
  hello:
    command: usr/bin/hello
    desktop: usr/share/applications/org.example.Hello.desktop
    plugs:
      - wayland
      - x11
      - opengl
      - home
      - network

parts:
  hello:
    plugin: meson
    source: .
    meson-parameters:
      - --prefix=/usr
      - -Dbuildtype=release
    build-packages:
      - libgtk-4-dev
    stage-packages:
      - libgtk-4-1
```

```bash
snapcraft pack
sudo snap install --dangerous ./hello_1.0.0_amd64.snap
snap run hello
snap logs hello
```

`strict` confinement is required for store distribution; `classic` needs a
manual review and should be avoided for GUI applications. Debug denials with
`snappy-debug` in one terminal while exercising the app in another. Desktop
launch requires the desktop file to exist inside the snap at the path named in
`apps.<name>.desktop`.

Snap updates automatically. Do not add a second updater. If the application
must control update timing, use the snapd refresh schedule rather than
modifying installed files.

## Debian packages

A `.deb` is an `ar` archive containing `control.tar.*` and `data.tar.*`. The
data archive mirrors the filesystem, and the control archive holds metadata and
maintainer scripts.

```text
hello_1.0.0-1_amd64/
├── DEBIAN/
│   ├── control
│   ├── postinst        (optional)
│   ├── prerm           (optional)
│   └── conffiles       (optional)
└── usr/
    ├── bin/hello
    └── share/...
```

```ini
Package: hello
Version: 1.0.0-1
Architecture: amd64
Maintainer: Example Maintainer <maintainer@example.org>
Installed-Size: 512
Depends: libgtk-4-1 (>= 4.10), libc6 (>= 2.34)
Section: utils
Priority: optional
Homepage: https://example.org/hello
Description: Show a greeting
 A small GTK4 demonstration application used by the packaging guide.
```

```bash
dpkg-deb --build --root-owner-group hello_1.0.0-1_amd64
dpkg-deb --info hello_1.0.0-1_amd64.deb
dpkg-deb --contents hello_1.0.0-1_amd64.deb
lintian hello_1.0.0-1_amd64.deb
sudo apt install ./hello_1.0.0-1_amd64.deb
```

Dependencies should come from `${shlibs:Depends}` and `${misc:Depends}` when
building with `debhelper`, not from hand-written guesses. `dpkg-shlibdeps`
computes the minimum library versions from the binary's symbol usage. A package
that depends on `libgtk-4-1` without a version starts failing when it calls an
API added in a later minor release.

Maintainer scripts run as root and must be idempotent. Do not start user
services from `postinst`; use a systemd user unit or let the desktop autostart
mechanism do it. Remove only what the package installed in `postrm`, never a
user's configuration.

For a repository, generate `Packages`, compress it, sign `Release` with
`InRelease` (or `Release.gpg`), and serve it over HTTPS. `reprepro` and `aptly`
automate this. A repository without a signed Release is rejected by default on
modern Debian and Ubuntu.

## RPM packages

An RPM spec has metadata, a prep/build/install sequence and a file list. Build
in a clean chroot (`mock`) so that missing `BuildRequires` are caught.

```spec
Name:           hello
Version:        1.0.0
Release:        1%{?dist}
Summary:        Show a greeting

License:        MIT
URL:            https://example.org/hello
Source0:        %{url}/releases/download/v%{version}/%{name}-%{version}.tar.gz
BuildRequires:  gcc, meson, ninja-build, gtk4-devel
Requires:       gtk4

%description
A small GTK4 demonstration application used by the packaging guide.

%prep
%autosetup

%build
%meson -Dbuildtype=release
%meson_build

%install
%meson_install

%files
%license LICENSE
%doc README.md
%{_bindir}/hello
%{_datadir}/applications/org.example.Hello.desktop
%{_datadir}/icons/hicolor/*/apps/org.example.Hello.*
%{_datadir}/metainfo/org.example.Hello.metainfo.xml

%changelog
* Fri Dec 04 2026 Example Maintainer <maintainer@example.org> - 1.0.0-1
- Initial package
```

```bash
rpmbuild -ba hello.spec
rpmlint hello.spec
mock -r fedora-rawhide-x86_64 --rebuild hello-1.0.0-1.fc40.src.rpm
```

Use `%{_bindir}` and friends rather than hard-coded paths; the macros differ on
openSUSE and RHEL derivatives. `%{?dist}` keeps rebuilds for different
distribution releases distinguishable. COPR builds in Fedora infrastructure and
publishes a signed repository; openSUSE Build Service does the equivalent for
`zypper` users.

## Arch packages and the AUR

Arch packages are built by `makepkg` from a `PKGBUILD` and installed with
`pacman`. The same recipe underpins CachyOS, EndeavourOS and Manjaro, so a
correct PKGBUILD covers the whole family.

```bash
# PKGBUILD
pkgname=hello-gtk
pkgver=1.0.0
pkgrel=1
pkgdesc="Minimal GTK4 application"
arch=('x86_64' 'aarch64')
url="https://example.org/hello-gtk"
license=('MIT')
depends=('gtk4')
makedepends=('meson' 'ninja')
source=("$pkgname-$pkgver.tar.gz::$url/releases/download/v$pkgver/$pkgname-$pkgver.tar.gz")
sha256sums=('SKIP')   # replace with the real digest; SKIP is for local experiments only

build() {
  cd "$pkgname-$pkgver"
  meson setup build --prefix=/usr --buildtype=release
  meson compile -C build
}

package() {
  cd "$pkgname-$pkgver"
  DESTDIR="$pkgdir" meson install -C build
}
```

```bash
makepkg -si                 # build and install with dependencies
makepkg --printsrcinfo > .SRCINFO
namcap PKGBUILD hello-gtk-1.0.0-1-x86_64.pkg.tar.zst
updpkgsums                  # rewrite checksums from the sources
```

AUR submissions are `PKGBUILD` plus `.SRCINFO`; the AUR does not host binaries.
`yay -S hello-gtk` and `paru -S hello-gtk` build locally. A package that
compiles with `-march=native` is not distributable through the AUR; CachyOS
provides optimized repositories for that use case, and AUR packages should
build for the `x86-64` baseline. Bump `pkgrel` for packaging-only changes and
`pkgver` for upstream releases; never edit a published version in place.

## Nix and source releases

Nix packages pin every dependency by hash, which makes them reproducible and
lets many versions coexist. A derivation is a function of source, build inputs
and build script:

```nix
{ lib, stdenv, meson, ninja, pkg-config, gtk4 }:
stdenv.mkDerivation {
  pname = "hello";
  version = "1.0.0";
  src = ./.;
  nativeBuildInputs = [ meson ninja pkg-config ];
  buildInputs = [ gtk4 ];
}
```

```bash
nix-build
nix-shell -p gtk4 --run 'pkg-config --modversion gtk4'
```

NixOS users install through `environment.systemPackages`, `nix profile install`
or a flake. A Nix package that calls `./configure` with `/usr` paths will fail
in the sandbox; use the build-system hooks (`meson`, `cmake`, `autotools`) so
prefixes and rpaths are patched automatically.

Source releases are still useful for distributions and advanced users: ship a
signed tarball, a `configure`/`meson` build, and a clear dependency list. Do
not assume a source tarball builds on the oldest supported distribution just
because it builds in CI on the newest.

## Portable tarballs and library paths

A portable tarball is the fallback when no package format fits. The executable
must find its private libraries without `LD_LIBRARY_PATH` set by the user:

```bash
readelf -d build/hello | grep -E 'RPATH|RUNPATH'
patchelf --set-rpath '$ORIGIN/../lib' build/hello
ldd build/hello
```

`$ORIGIN` resolves relative to the executable. Prefer `RUNPATH` over the
deprecated `RPATH`, and verify that `ldd` reports only libraries you ship plus a
glibc version floor you accept. A tarball built on a new distribution will fail
on an older one with `version GLIBC_2.xx not found`; that is a build-environment
choice, not a linker bug. The practical fix is to build in the oldest supported
container or to use Flatpak.

## Signing and updates

| Format | Signing mechanism | Update mechanism |
| --- | --- | --- |
| AppImage | GPG signature file, or embedded signature | Manual download, AppImageUpdate/zsync |
| Flatpak | OSTree commit signing; Flathub signs | `flatpak update` |
| Snap | Store-signed assertions | Automatic refresh |
| deb | Signed `Release`/`InRelease` in the repository | `apt update && apt upgrade` |
| RPM | Signed packages and `repomd.xml` | `dnf upgrade` |
| Arch | Package signature plus repository database signature | `pacman -Syu` |
| Nix | Store path hashes, binary cache signatures | `nix-channel`/flake update |

```bash
# Detached signature for a release artifact
gpg --armor --detach-sign Hello-x86_64.AppImage
gpg --verify Hello-x86_64.AppImage.asc Hello-x86_64.AppImage

# Debian repository metadata
gpg --clearsign -o InRelease Release
gpg --armor --detach-sign -o Release.gpg Release

# RPM signing configuration (~/.rpmmacros)
# %_gpg_name Your Name <you@example.org>
rpm --addsign hello-1.0.0-1.x86_64.rpm
```

Sign the artifact users download, publish the public key with a documented
fingerprint, and rotate keys with an overlap period. A checksum served from the
same host as the download protects against corruption, not compromise.

Update policy by format:

- **Package-managed (deb, RPM, Arch, Nix):** never self-update. Check for a new
  version and tell the user which command to run.
- **Flatpak/Snap:** let the platform update. Provide a release notes link.
- **AppImage/portable:** either implement a signed updater with rollback, or
  publish a version check that only informs. Do not silently replace the
  running executable.

## Testing on a clean system

The build machine is the worst place to test a package. Use a disposable
container or VM per target release:

```bash
# Debian/Ubuntu family; repeat with the oldest supported release
podman run --rm -it -v "$PWD:/work:Z" -w /work ubuntu:24.04 bash
# inside:
apt update && apt install -y ./hello_1.0.0-1_amd64.deb
hello
apt remove hello

# Fedora family
podman run --rm -it -v "$PWD:/work:Z" -w /work fedora:latest bash
# Arch family
podman run --rm -it -v "$PWD:/work:Z" -w /work archlinux:latest bash
```

Checklist for every artifact:

1. Install as a non-root user where the format allows it.
2. Launch from the application menu, not only from a terminal.
3. Open a file through the file manager and through the app's own dialog.
4. Confirm the icon, notification and About dialog.
5. Upgrade from the previous version and confirm settings survive.
6. Uninstall and confirm no files outside the package remain, and user data is
   either kept intentionally or removed by an explicit choice.
7. Run `ldd` on the installed binary and check for "not found".
8. Test on a machine without the build toolchain installed.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `error while loading shared libraries` | Library not bundled and not a dependency | Add the dependency or bundle it; check `ldd` |
| `version GLIBC_2.xx not found` | Built on a newer distribution than the target | Build in the oldest supported environment or use Flatpak |
| AppImage: `libfuse.so.2` missing | FUSE 2 not installed | Install the compatibility package or use extract-and-run |
| Flatpak cannot see a file | Sandbox has no access to that path | Use the FileChooser portal; add the narrowest filesystem permission |
| Flatpak bus call denied | Missing `--talk-name` or portal | Add a specific talk-name or use the portal |
| Snap fails to start with a denial | AppArmor confinement | Run `snappy-debug`, add the specific plug |
| Menu entry absent after install | Desktop file not in an XDG data dir or cache stale | Install to the correct path; `update-desktop-database` |
| Icon missing in software center | No AppStream metadata or invalid XML | Add `metainfo.xml`; `appstreamcli validate` |
| Package upgrades overwrite user config | Config installed as a normal file | Mark it a conffile or store it in `XDG_CONFIG_HOME` |
| AUR checksum mismatch | Source tarball regenerated or version moved | `updpkgsums`, verify the upstream release is immutable |
| `dpkg` reports unmerged paths | Package and local files conflict | Do not ship files outside the package's namespace |
| Self-updater breaks the package database | App updated files owned by apt/rpm/pacman | Remove the updater from packaged builds |

## Verification

```bash
# Artifact inspection
file hello_1.0.0-1_amd64.deb
dpkg-deb --contents hello_1.0.0-1_amd64.deb | head
rpm -qlp hello-1.0.0-1.x86_64.rpm
flatpak build-export repo build-dir org.example.Hello
appstreamcli validate --no-net org.example.Hello.metainfo.xml
desktop-file-validate org.example.Hello.desktop

# Runtime dependencies
ldd /usr/bin/hello | grep "not found"
readelf -d /usr/bin/hello | grep -E 'RPATH|RUNPATH|NEEDED'

# Sandbox and permissions
flatpak permission-show org.example.Hello
snap connections hello
```

Observable success: the package installs on a clean system of the oldest
supported release, launches from the menu, keeps its settings across an
upgrade, and uninstalls without leaving owned files behind. Signing is verified
by the package manager, not by a manual check that the file exists.

## Sources and related pages

Canonical documentation: AppImage documentation, Flatpak documentation and the
Flatpak Builder manifest reference, Snapcraft documentation, Debian Policy
Manual and `debhelper`, RPM Packaging Guide, Arch Wiki `PKGBUILD` and
`makepkg`, nixpkgs manual, and the AppStream specification. Version-specific
runtime branches and package names change; verify them with
`flatpak remote-ls`, the distribution's package search, or the tool's
`--version` before pinning them in a release script.

Next: `references/platforms/linux/desktop-integration.md` for the files a package must
install, `references/platforms/linux/distributions.md` for per-family
toolchains, and `references/engineering/deployment/packaging-and-updates.md` for the release
and update strategy across formats.

## Related

- `references/platforms/linux/desktop-integration.md` — Linux desktop integration: the contract behind a native application
- `references/engineering/deployment/packaging-and-updates.md` — Packaging and updates: choosing channels, signing artifacts and shipping safely
- `references/platforms/linux/distributions.md` — Linux distributions and toolchains

