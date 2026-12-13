---
title: "Operating system index: platforms, distributions and environments"
topic: "indexes/operating-systems"
scope: "Lookup from OS, distribution or environment to the relevant corpus page and package manager"
status: verified
last_verified: 2026-12-04
confidence: high
sources: []
related:
  - references/platforms/linux/distributions.md
---

# Operating system index

| Platform / environment | Family | Package manager | Start with |
| --- | --- | --- | --- |
| Arch Linux | Linux | pacman, AUR helpers (yay/paru) | `references/platforms/linux/distributions.md` |
| CachyOS | Arch-based | pacman, CachyOS repos, AUR | `references/platforms/linux/distributions.md` |
| EndeavourOS | Arch-based | pacman, AUR | `references/platforms/linux/distributions.md` |
| Manjaro | Arch-based | pacman, pamac, AUR | `references/platforms/linux/distributions.md` |
| Debian | Debian | apt/dpkg | `references/platforms/linux/distributions.md` |
| Ubuntu | Debian-based | apt, snap, PPAs | `references/platforms/linux/distributions.md` |
| Linux Mint | Ubuntu/Debian-based | apt, Flatpak | `references/platforms/linux/distributions.md` |
| Pop!_OS | Ubuntu-based | apt, Flatpak | `references/platforms/linux/distributions.md` |
| Fedora | RPM | dnf5, Flatpak, COPR | `references/platforms/linux/distributions.md` |
| RHEL / Rocky / Alma | RPM | dnf, subscriptions | `references/platforms/linux/distributions.md` |
| openSUSE Tumbleweed/Leap | RPM | zypper, OBS | `references/platforms/linux/distributions.md` |
| NixOS | Nix | nix, flakes, nixpkgs | `references/platforms/linux/distributions.md` |
| Alpine Linux | musl | apk | `references/platforms/linux/distributions.md` |
| Gentoo | source-based | emerge/portage | `references/platforms/linux/distributions.md` |
| Void Linux | independent | xbps | catalog / `operating-systems/linux.md` |
| Linux generic | Linux | varies | `references/platforms/linux/linux.md` |
| KDE Plasma desktop | Linux desktop | distro | `references/platforms/linux/desktop.md` |
| GNOME desktop | Linux desktop | distro/Flatpak | `references/platforms/linux/desktop.md` |
| XFCE / Cinnamon / MATE | Linux desktop | distro | `references/platforms/linux/desktop.md` |
| Wayland session | Linux display | — | `references/platforms/linux/desktop.md` |
| X11 session | Linux display | — | `references/platforms/linux/desktop.md` |
| WSL 1 / WSL 2 | Windows + Linux | distro inside WSL | `references/platforms/wsl-containers/wsl-and-containers.md` |
| Docker / Podman | Containers | image/package manager | `references/platforms/wsl-containers/wsl-and-containers.md` |
| Devcontainers | Containers | devcontainer features | `references/platforms/wsl-containers/wsl-and-containers.md` |
| Windows 10 | Windows | winget, Chocolatey, Scoop | `references/platforms/windows/windows.md` |
| Windows 11 | Windows | winget, Store, Chocolatey | `references/platforms/windows/windows.md` |
| Windows Server | Windows | winget, DISM, WSUS | `references/platforms/windows/windows.md` |
| Windows on ARM | Windows | winget/Store | `references/platforms/windows/windows.md` |
| Windows desktop app | Windows | MSIX/MSI/EXE | `references/platforms/windows/application-frameworks.md` |
| Windows service / tray | Windows | SCM, MSIX | `references/platforms/windows/application-frameworks.md` |
| macOS | Apple | Homebrew, MacPorts | `references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md` |
| iOS / iPadOS | Apple | App Store/TestFlight | `references/application-types/mobile/mobile.md` |
| Android | Linux kernel | Play Store, adb, Gradle | `references/application-types/mobile/mobile.md` |
| ChromeOS | Linux-based | Crostini, Play Store, web | `references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md` |
| FreeBSD | BSD | pkg, ports | `references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md` |
| OpenBSD | BSD | pkg_add, ports | `references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md` |
| NetBSD | BSD | pkgsrc | `references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md` |
| Embedded Linux | Linux | Buildroot/Yocto, distro | `references/platforms/embedded-cloud/embedded-and-cloud.md` |
| Bare-metal MCU | none | vendor SDK | `references/languages/families/embedded-hardware.md` |
| RTOS (FreeRTOS, Zephyr) | embedded | west/Kconfig | `references/languages/families/embedded-hardware.md` |
| Cloud VM | Linux/Windows | IaC, images | `references/platforms/embedded-cloud/embedded-and-cloud.md` |
| Serverless | managed | platform CLI | `references/platforms/embedded-cloud/embedded-and-cloud.md` |

## Desktop environment notes

| Environment | Toolkit | Config | Integration page |
| --- | --- | --- | --- |
| KDE Plasma 6 | Qt 6 / Kirigami | KConfig, KIO, Plasma applets | `references/platforms/linux/desktop.md` |
| GNOME | GTK4/libadwaita | GSettings, extensions | `references/platforms/linux/desktop.md` |
| XFCE | GTK3 | xfconf | `references/platforms/linux/desktop.md` |
| Cinnamon | GTK3 | gsettings/dconf | `references/platforms/linux/desktop.md` |
| MATE | GTK3 | gsettings | `references/platforms/linux/desktop.md` |
| Sway / Hyprland | wlroots | config files | `references/platforms/linux/desktop.md` |
| i3 / Openbox | X11 | config files | `references/platforms/linux/desktop.md` |

## Packaging by target

| Target | Formats | Page |
| --- | --- | --- |
| Linux universal | Flatpak, AppImage, Snap, tarball | `references/platforms/linux/packaging.md` |
| Debian/Ubuntu | deb, PPA, Flatpak | `references/platforms/linux/packaging.md` |
| Fedora/RHEL | RPM, COPR, Flatpak | `references/platforms/linux/packaging.md` |
| Arch/CachyOS | PKGBUILD, AUR, Flatpak | `references/platforms/linux/packaging.md` |
| NixOS | Nix derivation, flake | `references/platforms/linux/packaging.md` |
| Windows | MSIX, MSI, EXE, portable, winget | `references/platforms/windows/packaging-distribution.md` |
| macOS | DMG, PKG, notarised app | `references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md` |
| Android | AAB, APK | `references/application-types/mobile/mobile.md` |
| iOS | IPA via App Store Connect | `references/application-types/mobile/mobile.md` |

## Choosing a target tier

A platform is **primary** only when it is built, packaged and tested there.
Secondary and best-effort tiers must be documented in the README. Use
`templates/cross-platform-audit.md` before advertising support.
