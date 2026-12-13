---
title: "Linux distributions and toolchains"
topic: "platforms/linux/distributions"
scope: "Package managers, development toolchains, release models and cross-distro build strategy for Arch, CachyOS, Debian, Ubuntu, Fedora, openSUSE, NixOS, Alpine and Gentoo"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://wiki.archlinux.org/title/Main_page
  - https://documentation.ubuntu.com/
  - https://docs.fedoraproject.org/
  - https://doc.opensuse.org/
  - https://nixos.org/manual/nixos/stable/
  - https://wiki.alpinelinux.org/wiki/Main_Page
  - https://www.gentoo.org/
related:
  - references/platforms/linux/linux.md
  - references/platforms/linux/packaging.md
  - references/engineering/tooling/build-systems.md
---

# Linux distributions and toolchains

"Linux" is a kernel; the distribution decides the package manager, the libc, the
init system, the security module, the default desktop and the release cadence.
Those choices change install commands, library availability, packaging targets
and how long a build stays valid.

This page is the distribution layer: what each family provides, how to install a
toolchain on it, and how to build software that survives contact with more than
one of them.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Distribution families at a glance](#distribution-families-at-a-glance)
- [Package management by family](#package-management-by-family)
- [Arch Linux and its derivatives](#arch-linux-and-its-derivatives)
- [Debian, Ubuntu and Mint](#debian-ubuntu-and-mint)
- [Fedora and openSUSE](#fedora-and-opensuse)
- [NixOS](#nixos)
- [Alpine and Gentoo](#alpine-and-gentoo)
- [Development environments per family](#development-environments-per-family)
- [Building for several distributions](#building-for-several-distributions)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Choosing or supporting a Linux distribution for a product or CI image.
- Translating an install instruction from one family to another.
- Setting up a compiler, SDK or language runtime on a specific distribution.
- Deciding how to ship binaries to users on several distributions.
- Read `linux.md` for the system model that applies to all of them.
- Read `linux/packaging.md` for the packaging formats themselves (deb, RPM,
  PKGBUILD, Flatpak, AppImage, Snap, Nix).

## Distribution families at a glance

| Distribution | Base / model | Init | libc | Security module | Release style |
| --- | --- | --- | --- | --- | --- |
| Arch Linux | Independent, KISS | systemd | glibc | none by default | Rolling |
| CachyOS | Arch-based, performance repos | systemd | glibc | none by default | Rolling |
| EndeavourOS | Arch-based, installer + theming | systemd | glibc | none by default | Rolling |
| Manjaro | Arch-based, held-back packages | systemd | glibc | none by default | Rolling, curated |
| Debian | Independent, social contract | systemd | glibc | AppArmor | Stable + backports |
| Ubuntu | Debian-based | systemd | glibc | AppArmor | LTS + interim |
| Linux Mint | Ubuntu/Debian-based | systemd | glibc | AppArmor | Follows Ubuntu LTS |
| Fedora | Independent, upstream-first | systemd | glibc | SELinux | ~6-month + upgrades |
| openSUSE Leap | SUSE, enterprise-aligned | systemd | glibc | AppArmor/SELinux | Fixed |
| openSUSE Tumbleweed | SUSE, rolling | systemd | glibc | AppArmor/SELinux | Rolling |
| NixOS | Independent, declarative | systemd | glibc | optional | Rolling + generations |
| Alpine | Independent, minimal | OpenRC | musl | none by default | Rolling + stable branches |
| Gentoo | Independent, source-based | OpenRC or systemd | glibc or musl | optional | Rolling |

Two differences bite hardest in practice: **glibc versus musl** (binary
compatibility) and **rolling versus fixed** (how long a build recipe remains
valid). Desktop environment defaults are covered in `linux-desktop.md`.

## Package management by family

| Task | Arch | Debian/Ubuntu | Fedora | openSUSE | Alpine | Gentoo |
| --- | --- | --- | --- | --- | --- | --- |
| Refresh metadata | `pacman -Sy` | `apt update` | `dnf5 makecache` | `zypper refresh` | `apk update` | `emerge --sync` |
| Full upgrade | `pacman -Syu` | `apt full-upgrade` | `dnf5 upgrade` | `zypper dup` (TW) | `apk upgrade` | `emerge -uDN @world` |
| Install | `pacman -S pkg` | `apt install pkg` | `dnf5 install pkg` | `zypper install pkg` | `apk add pkg` | `emerge -av pkg` |
| Search | `pacman -Ss term` | `apt search term` | `dnf5 search term` | `zypper search term` | `apk search term` | `emerge -s term` |
| File owner | `pacman -Qo file` | `dpkg -S file` | `rpm -qf file` | `rpm -qf file` | `apk info -W file` | `equery belongs file` |
| List files | `pacman -Ql pkg` | `dpkg -L pkg` | `rpm -ql pkg` | `rpm -ql pkg` | `apk info -L pkg` | `equery files pkg` |
| Remove unused | `pacman -Rns pkg` | `apt autoremove` | `dnf5 autoremove` | `zypper remove --clean-deps` | `apk del pkg` | `emerge --depclean` |

Never use `pacman -Sy` without `-u`; a partial upgrade on Arch produces library
mismatches that look like application bugs. `zypper dup` is for Tumbleweed;
`zypper up` is the conservative update on Leap. `dnf5` is the current DNF
command on Fedora; older systems use `dnf` with the same subcommands.

## Arch Linux and its derivatives

Arch provides current upstream versions, minimal patching and the Arch Wiki as
its main documentation. Packages are signed and installed from official repos;
the AUR is user-submitted build recipes, not a binary repository.

```bash
sudo pacman -Syu
sudo pacman -S --needed base-devel git rustup nodejs npm python
sudo pacman -S --needed gtk4 libadwaita qt6-base qt6-declarative cmake ninja
```

AUR helpers (`yay`, `paru`) automate clone, build and install. Treat every AUR
PKGBUILD as code you are about to run as your user: read `build()` and
`package()` for network calls, `sudo` and file writes outside `$pkgdir`. AUR
packages are unverified by definition.

**CachyOS** is Arch-based with its own repositories, performance-tuned package
builds and kernel variants (`linux-cachyos` and related packages). It uses
`pacman`, so every Arch command applies. Its installer offers KDE Plasma,
GNOME, XFCE and others; the kernel and repository choice is the difference, not
the package manager. Check `pacrepo`/`/etc/pacman.conf` before assuming a
package comes from Arch or CachyOS, and do not mix repositories from unrelated
Arch derivatives.

**EndeavourOS** is close to Arch with a friendlier installer; **Manjaro** holds
packages back for testing, so AUR packages built against newer libraries can
break. On Manjaro, prefer repository packages and check the announcement feed
before a large upgrade.

Arch has no partial-upgrade safety net: a library rebuild requires the
dependent applications to be upgraded in the same transaction. Rebuild AUR
packages after a `soname` bump (`yay -S $(yay -Qoq)`) rather than forcing the
old binary to load.

## Debian, Ubuntu and Mint

Debian stable ships older, well-tested versions; Ubuntu LTS derives from a
Debian snapshot and adds its own packages; Mint follows Ubuntu LTS with a
Cinnamon-first desktop.

```bash
sudo apt update
sudo apt install build-essential pkg-config git curl
sudo apt install libgtk-4-dev libadwaita-1-dev qt6-base-dev cmake ninja-build
sudo apt build-dep ./package-source        # build dependencies of a source package
```

Package names differ from Arch: `libgtk-4-dev` not `gtk4`, `libssl-dev` not
`openssl`. `apt-file search header.h` finds the package that ships a header
(after `apt install apt-file && apt-file update`). `dpkg -l | grep` and
`apt-cache policy pkg` show installed and candidate versions.

Ubuntu PPAs and Debian backports provide newer software without a full upgrade.
Both are third-party trust: pin them, document them, and never make a PPA a
silent dependency of a build script.

```bash
sudo add-apt-repository ppa:example/ppa
sudo apt install -t bookworm-backports pkg
```

Mint's default Cinnamon session is X11; Wayland support depends on the release
and is not the default. Treat "works on Ubuntu" as a claim about a specific
release, not a family.

## Fedora and openSUSE

Fedora tracks upstream closely and ships SELinux enforcing by default. A
program that writes outside its expected paths can fail under Fedora while
working on Arch — check `ausearch`/`journalctl` before disabling anything.

```bash
sudo dnf5 install @development-tools gcc gcc-c++ cmake ninja-build
sudo dnf5 install gtk4-devel libadwaita-devel qt6-qtbase-devel
sudo dnf5 group install "Development Tools"
```

COPR provides third-party repositories; Toolbox and `distrobox` provide
containerised development environments that match a different release without
touching the host:

```bash
toolbox create --distro fedora --release 42
toolbox enter fedora-42
```

openSUSE uses `zypper`; Tumbleweed is rolling and Leap is fixed. The Open Build
Service (OBS) builds packages for many distributions from one recipe and is the
usual way to publish openSUSE packages.

```bash
sudo zypper refresh
sudo zypper dup                 # Tumbleweed
sudo zypper install -t pattern devel_basis
sudo zypper install gtk4-devel libadwaita-devel qt6-base-devel
```

SUSE's `patterns` bundle toolchains. On Leap, `zypper up` is safer than `dup`
unless you intentionally want a distribution upgrade.

## NixOS

NixOS describes the whole system in a declarative configuration and builds it
from the Nix store. There is no `/usr/lib` to mutate; packages live under
`/nix/store/<hash>-name`. This makes builds reproducible and rollbacks trivial,
at the cost of learning the Nix language and a steep first-run experience.

A minimal flake that provides a development shell:

```nix
{
  description = "project dev shell";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
    in {
      devShells.${system}.default = pkgs.mkShell {
        packages = with pkgs; [
          rustc
          cargo
          nodejs
          python3
          pkg-config
          gtk4
          libadwaita
        ];
      };
    };
}
```

```bash
nix develop                       # enter the shell from the flake
nix-shell -p ripgrep jq           # one-off tools without a flake
sudo nixos-rebuild switch --flake .#hostname
nix-collect-garbage --delete-older-than 14d
```

`nix develop` gives the same tool versions on any Linux distribution with Nix
installed, which makes it a good fit for reproducible CI. The trade-off is disk
usage and the need to learn expressions instead of package commands. Nixpkgs
follows its own versions, so `unstable` is not the same as Arch's rolling
repositories.

## Alpine and Gentoo

Alpine is minimal, musl-based and common in containers. Most prebuilt Linux
binaries are glibc-linked and will not run; build from source against musl or
use a glibc compatibility layer only as a last resort.

```bash
apk add --no-cache build-base git cmake ninja
apk add --no-cache gtk4-dev libadwaita-dev
apk add --virtual .build-deps gcc musl-dev
apk del .build-deps
```

Multi-stage Dockerfiles are the usual pattern: build in `alpine` with
`build-base`, copy the static or musl-linked result into a minimal runtime
image. Check with `ldd ./binary` (on Alpine, it reports "not a dynamic
executable" for static builds) and test DNS, locale and thread behaviour, which
differ from glibc.

Gentoo compiles from source and exposes build-time options through USE flags.
It is the most control and the most maintenance.

```bash
sudo emerge --sync
sudo emerge --ask --verbose dev-lang/rust dev-lang/python net-libs/nodejs
sudo emerge --ask --verbose gtk+:4 gui-libs/libadwaita
sudo emerge --depclean
```

Put per-package flags in `/etc/portage/package.use/`, not directly in
`make.conf`. `dispatch-conf` merges configuration updates and `revdep-rebuild`
finds packages broken by a library bump. Gentoo is a poor default for a team
that does not want to maintain a build farm.

## Development environments per family

Toolchain packages by family, for a C/C++/Rust/GTK project:

| Need | Arch | Debian/Ubuntu | Fedora | openSUSE | Alpine |
| --- | --- | --- | --- | --- | --- |
| C/C++ compiler | `base-devel` | `build-essential` | `@development-tools` | `-t pattern devel_basis` | `build-base` |
| pkg-config | `pkgconf` | `pkg-config` | `pkgconf` | `pkgconf` | `pkgconf` |
| CMake/Ninja | `cmake ninja` | `cmake ninja-build` | `cmake ninja-build` | `cmake ninja` | `cmake ninja` |
| GTK4 dev | `gtk4` | `libgtk-4-dev` | `gtk4-devel` | `gtk4-devel` | `gtk4-dev` |
| libadwaita | `libadwaita` | `libadwaita-1-dev` | `libadwaita-devel` | `libadwaita-devel` | `libadwaita-dev` |
| Qt 6 | `qt6-base` | `qt6-base-dev` | `qt6-qtbase-devel` | `qt6-base-devel` | `qt6-qtbase-dev` |
| Rust | `rustup` | `rustup` (or `cargo`) | `rustup` | `rustup` | `rustup` |
| Python venv | `python` | `python3-venv` | `python3` | `python3` | `python3` |
| Node | `nodejs npm` | `nodejs npm` | `nodejs npm` | `nodejs npm` | `nodejs npm` |

Distro packages often lag upstream language releases. For Rust, Node, Python
and Go, install the version manager (`rustup`, `fnm`/`nvm`, `pyenv`, `go`
tarball) when the project pins a toolchain. The system package is then only a
bootstrap.

## Building for several distributions

There are four workable strategies. Pick by audience, not by preference:

| Strategy | Good for | Cost |
| --- | --- | --- |
| Build per distribution package | Distribution repositories, system integration | N build recipes, N CI jobs |
| Build in the oldest supported distro | Portable glibc binary | Must avoid newer symbols and libraries |
| Ship a Flatpak or AppImage | Desktop apps for many distributions | Sandbox/runtime constraints; larger artifact |
| Ship static or musl-linked binaries | CLI tools, containers | Static-linking limits (NSS, LGPL) |

The glibc symbol rule is the one people miss: a binary built on a new Ubuntu
will not start on an older one if it references a newer symbol version. Build
in the oldest environment you support, or in a container that matches it, and
check the result:

```bash
objdump -T ./app | grep -o 'GLIBC_[0-9.]*' | sort -Vu | tail
```

For CI, use a matrix of distribution containers and install the project's
dependencies in each. Official images such as `archlinux:base-devel`,
`debian:stable-slim`, `ubuntu:24.04`, `fedora:latest`, `opensuse/tumbleweed`
and `alpine:latest` are convenient, but pin a digest for reproducibility:

```bash
docker run --rm -v "$PWD":/src -w /src archlinux:base-devel \
  bash -lc 'pacman -Syu --noconfirm --needed cmake ninja gcc && cmake -S . -B build && cmake --build build'
```

Do not assume `latest` means the same thing next month. Record the image digest
in the CI configuration and update it deliberately.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `undefined reference` after a system upgrade on Arch | Partial upgrade; library rebuilt, app not | `pacman -Syu`, rebuild AUR packages |
| Binary works on Ubuntu, fails on Alpine with `not found` | glibc binary on musl | Build against musl or ship a static binary |
| `GLIBC_2.xx not found` on an older target | Built against a newer glibc | Build in the oldest supported release/container |
| `Unable to locate package libgtk-4-dev` on Fedora | Debian package name used on RPM distro | Use the family's package name from the table |
| `dnf: command not found` | Fedora 41+ made DNF5 the default; `dnf` may be only a compatibility symlink or absent | Run `dnf5`; check `dnf --version` before relying on the old name |
| `zypper dup` wants to remove packages | Repository mix or vendor change | Review the transaction; `--from` a specific repo |
| NixOS app cannot find a library at runtime | Not in the derivation's runtime closure | Add the package to `buildInputs`; use `nix-shell`/`nix develop` |
| SELinux denial on Fedora | Wrong file context or path | `ausearch -m avc -ts recent`; fix the context or use a supported path |
| AUR build fails after a library bump | Recipe pins an old version | Rebuild with `yay -S --rebuild`; check comments for the new checksum |
| `apk` package missing | Alpine's repository is smaller | Build from source, use `testing`/`community`, or choose another base image |

## Verification

Confirm which distribution and version you are actually on before trusting any
command in this page:

```bash
cat /etc/os-release
uname -r
ldd --version | head -1          # glibc; on Alpine: "musl libc"
pacman -Q | wc -l                # Arch family
apt-cache policy | head          # Debian family
dnf5 repolist                    # Fedora
zypper repos                     # openSUSE
nixos-version                    # NixOS
apk info | wc -l                 # Alpine
```

For a build, verify the produced binary on the target family, not only in the
build container: run `--version`, load the GUI, or execute the failing path.
Cross-distro packaging is only verified when the package installs and launches
on a clean installation of the target.

## Sources

- Arch Wiki: <https://wiki.archlinux.org/title/Main_page> (package management,
  AUR, partial upgrades).
- Ubuntu documentation: <https://documentation.ubuntu.com/>; Debian:
  <https://www.debian.org/doc/>.
- Fedora docs: <https://docs.fedoraproject.org/>; DNF:
  <https://dnf.readthedocs.io/>.
- openSUSE docs: <https://doc.opensuse.org/>; OBS:
  <https://openbuildservice.org/>.
- NixOS manual: <https://nixos.org/manual/nixos/stable/>; Nix flakes:
  <https://nixos.wiki/wiki/Flakes>.
- Alpine Wiki: <https://wiki.alpinelinux.org/wiki/Main_Page>; Gentoo:
  <https://www.gentoo.org/>.
- CachyOS: <https://cachyos.org/>; EndeavourOS: <https://endeavouros.com/>;
  Manjaro: <https://manjaro.org/>.

## Related

- `references/platforms/linux/linux.md` — permissions, systemd, libraries and
  the system model shared by every distribution.
- `references/platforms/linux/packaging.md` — building deb, RPM, PKGBUILD, Flatpak,
  AppImage and Snap artifacts.
- `references/engineering/tooling/build-systems.md` — CMake, Meson and Ninja configuration
  that works across these toolchains.
- `references/engineering/deployment/ci-cd-and-release.md` — distribution build matrices and
  release automation.
