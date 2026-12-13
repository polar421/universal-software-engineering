---
title: "Linux ABI, libc and native library compatibility"
topic: "platforms/linux/linux-first-linux-abi-libraries"
scope: "glibc and musl baselines, symbol versions, sonames, RPATH/RUNPATH, pkg-config, ELF inspection and portable native dependency strategy"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.gnu.org/software/libc/manual/
  - https://man7.org/linux/man-pages/man8/ld.so.8.html
  - https://man7.org/linux/man-pages/man5/elf.5.html
  - https://musl.libc.org/
  - https://wiki.gentoo.org/wiki/Project:Quality_Assurance/ABI
related:
  - references/platforms/linux/linux-first-linux-native-testing.md
  - references/platforms/linux/linux-first-linux-packaging.md
  - references/platforms/linux/linux-first-linux-abi-libraries.md
  - labs/linux-platform-contract/README.md
---

# Linux ABI, libc and native library compatibility

A Linux binary is not tied only to the CPU architecture. It is tied to the
dynamic loader, the C library, the symbol versions it imports, the shared
objects it expects and the paths used to find them. "Built on Linux" says
almost nothing about whether the result will start on another distribution.

This page describes the ABI contract and how to inspect it. The Linux lab
compiles a hardened ELF and checks its format, relocation and maximum GLIBC
symbol version; the packaging lab builds the same payload for several package
managers.

## The pieces of the contract

| Piece | Example | Failure if wrong |
| --- | --- | --- |
| ELF class | ELF64, little-endian | Loader rejects the file |
| Machine | x86-64 or AArch64 | `Exec format error` |
| Interpreter | `/lib64/ld-linux-x86-64.so.2` | Missing dynamic loader |
| libc | glibc 2.44 or musl 1.2 | Missing or incompatible symbols |
| Symbol version | `GLIBC_2.38`, `GLIBC_2.34` | `version 'GLIBC_2.xx' not found` |
| SONAME | `libfoo.so.1` | Runtime looks for a different file |
| RPATH/RUNPATH | `$ORIGIN/../lib` | Loader picks a wrong or missing path |
| ABI flags | float, stack alignment, struct layout | Silent corruption or crash |
| C++ ABI | libstdc++/libc++ ABI | Link or runtime mismatch |
| NSS/iconv modules | glibc NSS | Static linking surprises |

CPU architecture is the easiest part. The harder part is the minimum libc and
library version the binary actually requires.

## glibc symbol versions

Compile a binary and inspect the dynamic symbols:

```bash
readelf --dyn-syms --wide build/platform-contract |
  grep -o 'GLIBC_[0-9.]*' | sort -Vu | tail
```

The lab observed:

```text
GLIBC_2.2
GLIBC_2.3
GLIBC_2.4
GLIBC_2.10
GLIBC_2.27
GLIBC_2.33
GLIBC_2.34
GLIBC_2.38
```

The maximum symbol version is a lower bound on the runtime glibc, not a promise
that every other library is compatible. Building on glibc 2.44 does not
automatically require 2.44; the linker records only the versions of symbols
actually used. A call to `memfd_create` or a newer `statx` wrapper can raise the
floor unexpectedly.

To target an older distribution, build in the oldest supported environment or
in a container with that distribution's toolchain. Do not "fix" a GLIBC error
by copying a newer `libc.so.6` into the application; that breaks the loader and
is not a supported deployment strategy.

## musl and static linking

musl produces smaller, statically linkable binaries and avoids glibc symbol
versioning, but it is not ABI-compatible with glibc for dynamically linked
code. A musl-linked binary must be built against musl and its dependencies.
Static linking removes the runtime libc dependency but brings:

- NSS and name-service behaviour differences;
- locale and iconv data requirements;
- licensing and security-update obligations for the bundled libc;
- larger binaries and duplicate copies in every package;
- `getaddrinfo` warnings when glibc static linking still expects matching
  shared NSS modules.

The Phase 7 selftest static binary is used for distribution payload checks. It
is explicitly a test artifact, not a universal release strategy. For a real
application, choose dynamic linking against a defined baseline or a deliberate
static/musl build, and test the consequences.

## RPATH and RUNPATH

The loader search path is a security boundary. Prefer no RPATH/RUNPATH for
system libraries. If a private library directory is necessary, use `$ORIGIN`
relative paths and ensure the directory is not writable by an untrusted user:

```bash
readelf -d build/app | grep -E 'RPATH|RUNPATH'
patchelf --print-rpath build/app
```

An empty result is usually the correct result for a package. A build-tree
RPATH can leak absolute paths and fail after installation. `LD_LIBRARY_PATH`
is a developer override, not a packaging solution; it can affect unrelated
processes and is ignored for setuid binaries.

Check the resolved dependencies:

```bash
ldd build/app
objdump -p build/app | grep NEEDED
```

`ldd` executes the loader in some cases and is unsafe on untrusted binaries.
Use `readelf -d` and `objdump -p` for inspection, or run `ldd` only on a binary
you built. `ldd` also prints "not a dynamic executable" for a static binary;
that is not an error.

## Sonames and library packaging

A shared library should have a stable SONAME such as `libfoo.so.1`. The
unversioned `libfoo.so` is a development symlink supplied by the `-dev`/`-devel`
package. Runtime packages should ship the versioned object and the SONAME
symlink, not the development symlink.

When an ABI changes incompatibly, bump the SONAME and package the new library
alongside the old one during the transition. Do not silently replace a library
that existing binaries still need. Use `objdump -p libfoo.so | grep SONAME` and
`readelf -d` to check.

For a C++ library, the compiler and standard library ABI matter. Mixing GCC
libstdc++ and Clang libc++ objects is not generally safe, and `_GLIBCXX_USE_CXX11_ABI`
changes `std::string` layout. Pin the toolchain and test the consumer, not only
the library's own unit tests.

## pkg-config and build isolation

`pkg-config` reports compiler and linker flags for a library:

```bash
pkg-config --modversion gtk4
pkg-config --cflags --libs gtk4
```

It is a build-time discovery mechanism, not a runtime dependency manager.
Cross-compilation needs a sysroot and a `PKG_CONFIG_SYSROOT_DIR` /
`PKG_CONFIG_LIBDIR` that point at the target, not the host. Otherwise the build
silently links host libraries into a target binary.

For CMake, use a toolchain file and `find_package` with an explicit root. For
Meson, use a cross file. For Rust, use a target triple and a linker configured
for that target. Check the resulting binary with `file`, not only the build
log.

## Native dependencies and bundled libraries

Options for a Linux desktop application:

| Strategy | Advantages | Costs |
| --- | --- | --- |
| System libraries | Small package, distro security updates | Version skew across distros |
| Flatpak runtime | Shared runtime and sandbox | Runtime maintenance, portal work |
| AppImage bundle | One file, broad portability | Bundled library updates, size, FUSE assumptions |
| Snap | Confinement and store distribution | Snap-specific confinement and tooling |
| Static/musl | Few runtime library assumptions | NSS, locale, licensing, size |
| Vendor everything | Predictable versions | Duplicate security response, ABI collisions |

Whichever strategy is chosen, test the actual artifact on the target
distribution. A Flatpak runtime's GTK is not the host's GTK. An AppImage's
bundled libc may conflict with the host's graphics driver. A system package
that works on Arch may fail on Debian's older library set.

## Inspecting the lab ELF

```bash
cd labs/linux-platform-contract
make all
python3 tests/check_elf.py build/platform-contract
```

Observed:

```text
elf=ok type=PIE relro=yes bind_now=yes rpath=none glibc_max=2.38
```

The checker asserts:

- ELF type `DYN` (PIE);
- `GNU_RELRO` segment;
- immediate binding (`BIND_NOW`);
- no `RPATH` or `RUNPATH`;
- at least one versioned GLIBC symbol;
- the maximum version, printed for the record.

It does not prove that every target distribution has glibc 2.38. That requires
a run on the oldest supported distribution or a deliberate static/musl build.

## Workflow

1. Declare the target baseline: architecture, libc, oldest supported distro and
   any bundled native libraries.
2. Build with the hardening flags you intend to ship (`-Wl,-z,relro,-z,now`,
   `-Wl,--no-undefined`, no build-directory RPATH).
3. Inspect the ELF with `file`, `readelf -h -l -d` and `readelf --version-info`;
   record the maximum GLIBC symbol version.
4. Resolve every `NEEDED` library and check that packaged libraries use a
   SONAME and a reviewed RUNPATH.
5. Run the binary on the oldest supported userspace or a matching container,
   then on the current host; do not infer compatibility from the build host.
6. Record the baseline, the exact inspection commands and any unexecuted libc
   or architecture combination.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `version GLIBC_2.xx not found` | Binary needs a newer glibc than target | Build on oldest baseline; do not copy libc |
| `error while loading shared libraries: libfoo.so.1` | Missing runtime package or wrong SONAME | Package the runtime library and dependency metadata |
| `cannot open shared object file` only after install | Build-tree RPATH or missing install path | Inspect `readelf -d`; use `$ORIGIN` or system path |
| Works with `LD_LIBRARY_PATH`, not without | Library not installed/registered | Fix packaging and loader configuration |
| Wrong library loaded | RPATH, `LD_LIBRARY_PATH`, or per-user path | Inspect loader trace; remove untrusted search paths |
| C++ crash at a boundary | Different standard library or `_GLIBCXX_USE_CXX11_ABI` | Pin toolchain, rebuild both sides |
| Static binary fails DNS | glibc NSS modules absent or mismatched | Use musl, dynamic linking, or test the static NSS path |
| `pkg-config` finds host GTK in cross build | No sysroot/target pkg-config | Use a toolchain file and target `PKG_CONFIG_LIBDIR` |

## Validation

```bash
file build/platform-contract
readelf -h build/platform-contract
readelf -l build/platform-contract | grep -E 'GNU_RELRO|GNU_STACK'
readelf -d build/platform-contract | grep -E 'BIND_NOW|RPATH|RUNPATH|NEEDED'
readelf --dyn-syms --wide build/platform-contract | grep -o 'GLIBC_[0-9.]*' | sort -Vu
patchelf --print-rpath build/platform-contract
```

Expected: ELF64 x86-64, PIE, RELRO, `BIND_NOW`, no RPATH/RUNPATH, and a recorded
maximum GLIBC version. For a package, also verify the installed binary, not
just the build-tree copy.

## Sources and related pages

- GNU C Library manual: https://www.gnu.org/software/libc/manual/
- `ld.so(8)`: https://man7.org/linux/man-pages/man8/ld.so.8.html
- ELF format: https://man7.org/linux/man-pages/man5/elf.5.html
- musl libc: https://musl.libc.org/
- Gentoo ABI project: https://wiki.gentoo.org/wiki/Project:Quality_Assurance/ABI
- `references/platforms/linux/linux-first-linux-abi-libraries.md`
- `references/platforms/linux/linux-first-linux-native-testing.md`
- `references/platforms/linux/linux-first-linux-packaging.md`
