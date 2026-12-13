---
title: "Operating system index: platforms, distributions and environments"
topic: "indexes/operating-systems"
scope: "Lookup from OS, distribution or environment to the relevant corpus page and package manager"
status: verified
last_verified: 2026-12-04
confidence: high
sources: []
related:
  - references/operating-systems/linux-distributions.md
---

# Operating system index

| Platform / environment | Family | Package manager | Start with |
| --- | --- | --- | --- |
| Arch Linux | Linux | pacman, AUR helpers (yay/paru) | `references/operating-systems/linux-distributions.md` |
| CachyOS | Arch-based | pacman, CachyOS repos, AUR | `references/operating-systems/linux-distributions.md` |
| EndeavourOS | Arch-based | pacman, AUR | `references/operating-systems/linux-distributions.md` |
| Manjaro | Arch-based | pacman, pamac, AUR | `references/operating-systems/linux-distributions.md` |
| Debian | Debian | apt/dpkg | `references/operating-systems/linux-distributions.md` |
| Ubuntu | Debian-based | apt, snap, PPAs | `references/operating-systems/linux-distributions.md` |
| Linux Mint | Ubuntu/Debian-based | apt, Flatpak | `references/operating-systems/linux-distributions.md` |
| Pop!_OS | Ubuntu-based | apt, Flatpak | `references/operating-systems/linux-distributions.md` |
| Fedora | RPM | dnf5, Flatpak, COPR | `references/operating-systems/linux-distributions.md` |
| RHEL / Rocky / Alma | RPM | dnf, subscriptions | `references/operating-systems/linux-distributions.md` |
| openSUSE Tumbleweed/Leap | RPM | zypper, OBS | `references/operating-systems/linux-distributions.md` |
| NixOS | Nix | nix, flakes, nixpkgs | `references/operating-systems/linux-distributions.md` |
| Alpine Linux | musl | apk | `references/operating-systems/linux-distributions.md` |
| Gentoo | source-based | emerge/portage | `references/operating-systems/linux-distributions.md` |
| Void Linux | independent | xbps | catalog / `operating-systems/linux.md` |
| Linux generic | Linux | varies | `references/operating-systems/linux.md` |
| KDE Plasma desktop | Linux desktop | distro | `references/operating-systems/linux-desktop.md` |
| GNOME desktop | Linux desktop | distro/Flatpak | `references/operating-systems/linux-desktop.md` |
| XFCE / Cinnamon / MATE | Linux desktop | distro | `references/operating-systems/linux-desktop.md` |
| Wayland session | Linux display | — | `references/operating-systems/linux-desktop.md` |
| X11 session | Linux display | — | `references/operating-systems/linux-desktop.md` |
| WSL 1 / WSL 2 | Windows + Linux | distro inside WSL | `references/operating-systems/wsl-and-containers.md` |
| Docker / Podman | Containers | image/package manager | `references/operating-systems/wsl-and-containers.md` |
| Devcontainers | Containers | devcontainer features | `references/operating-systems/wsl-and-containers.md` |
| Windows 10 | Windows | winget, Chocolatey, Scoop | `references/operating-systems/windows.md` |
| Windows 11 | Windows | winget, Store, Chocolatey | `references/operating-systems/windows.md` |
| Windows Server | Windows | winget, DISM, WSUS | `references/operating-systems/windows.md` |
| Windows on ARM | Windows | winget/Store | `references/operating-systems/windows.md` |
| Windows desktop app | Windows | MSIX/MSI/EXE | `references/windows/application-frameworks.md` |
| Windows service / tray | Windows | SCM, MSIX | `references/windows/application-frameworks.md` |
| macOS | Apple | Homebrew, MacPorts | `references/operating-systems/macos-bsd-chromeos.md` |
| iOS / iPadOS | Apple | App Store/TestFlight | `references/mobile/mobile.md` |
| Android | Linux kernel | Play Store, adb, Gradle | `references/mobile/mobile.md` |
| ChromeOS | Linux-based | Crostini, Play Store, web | `references/operating-systems/macos-bsd-chromeos.md` |
| FreeBSD | BSD | pkg, ports | `references/operating-systems/macos-bsd-chromeos.md` |
| OpenBSD | BSD | pkg_add, ports | `references/operating-systems/macos-bsd-chromeos.md` |
| NetBSD | BSD | pkgsrc | `references/operating-systems/macos-bsd-chromeos.md` |
| Embedded Linux | Linux | Buildroot/Yocto, distro | `references/operating-systems/embedded-and-cloud.md` |
| Bare-metal MCU | none | vendor SDK | `references/languages/embedded-hardware.md` |
| RTOS (FreeRTOS, Zephyr) | embedded | west/Kconfig | `references/languages/embedded-hardware.md` |
| Cloud VM | Linux/Windows | IaC, images | `references/operating-systems/embedded-and-cloud.md` |
| Serverless | managed | platform CLI | `references/operating-systems/embedded-and-cloud.md` |

## Desktop environment notes

| Environment | Toolkit | Config | Integration page |
| --- | --- | --- | --- |
| KDE Plasma 6 | Qt 6 / Kirigami | KConfig, KIO, Plasma applets | `references/operating-systems/linux-desktop.md` |
| GNOME | GTK4/libadwaita | GSettings, extensions | `references/operating-systems/linux-desktop.md` |
| XFCE | GTK3 | xfconf | `references/operating-systems/linux-desktop.md` |
| Cinnamon | GTK3 | gsettings/dconf | `references/operating-systems/linux-desktop.md` |
| MATE | GTK3 | gsettings | `references/operating-systems/linux-desktop.md` |
| Sway / Hyprland | wlroots | config files | `references/operating-systems/linux-desktop.md` |
| i3 / Openbox | X11 | config files | `references/operating-systems/linux-desktop.md` |

## Packaging by target

| Target | Formats | Page |
| --- | --- | --- |
| Linux universal | Flatpak, AppImage, Snap, tarball | `references/linux/packaging.md` |
| Debian/Ubuntu | deb, PPA, Flatpak | `references/linux/packaging.md` |
| Fedora/RHEL | RPM, COPR, Flatpak | `references/linux/packaging.md` |
| Arch/CachyOS | PKGBUILD, AUR, Flatpak | `references/linux/packaging.md` |
| NixOS | Nix derivation, flake | `references/linux/packaging.md` |
| Windows | MSIX, MSI, EXE, portable, winget | `references/windows/packaging-distribution.md` |
| macOS | DMG, PKG, notarised app | `references/operating-systems/macos-bsd-chromeos.md` |
| Android | AAB, APK | `references/mobile/mobile.md` |
| iOS | IPA via App Store Connect | `references/mobile/mobile.md` |

## Choosing a target tier

A platform is **primary** only when it is built, packaged and tested there.
Secondary and best-effort tiers must be documented in the README. Use
`templates/cross-platform-audit.md` before advertising support.
