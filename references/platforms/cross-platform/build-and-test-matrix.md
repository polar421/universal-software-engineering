---
title: "Cross-platform builds and test matrices"
topic: "platforms/cross-platform/build-and-test-matrix"
scope: "Cross-compile, package and test Linux, Windows and macOS artifacts from one project, with CI matrices and per-platform release validation"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://doc.rust-lang.org/rustc/platform-support.html
  - https://cmake.org/cmake/help/latest/manual/cmake-toolchains.7.html
  - https://go.dev/doc/install/source
  - https://learn.microsoft.com/dotnet/core/deploying/
  - https://github.com/actions/runner-images
  - https://doc.qt.io/qt-6/deployment.html
related:
  - references/platforms/cross-platform/strategy-and-abstraction.md
  - references/engineering/deployment/ci-cd-and-release.md
  - references/engineering/tooling/compilers-and-linking.md
  - references/engineering/deployment/packaging-and-updates.md
---

# Cross-platform builds and test matrices

Cross-compilation answers "can I produce the artifact here"; a test matrix
answers "does it work there". They are different questions, and a release needs
both. Most cross-platform release failures are not compiler errors: they are an
artifact built against the wrong C library, a test suite that never ran on the
target, or a package that assumed the build machine's fonts, paths or locale.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model: host, target and runner](#the-model-host-target-and-runner)
- [Rust cross-compilation](#rust-cross-compilation)
- [C and C++ cross-compilation](#c-and-c-cross-compilation)
- [Go cross-compilation](#go-cross-compilation)
- [.NET publishing](#net-publishing)
- [Qt, JVM and Python](#qt-jvm-and-python)
- [Things that must be built on the target OS](#things-that-must-be-built-on-the-target-os)
- [Designing the CI matrix](#designing-the-ci-matrix)
- [Caching and reproducibility](#caching-and-reproducibility)
- [Per-platform testing](#per-platform-testing)
- [Packaging in CI](#packaging-in-ci)
- [Release validation checklist](#release-validation-checklist)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources and related pages](#sources-and-related-pages)

## When to use this page

- You need Linux and Windows binaries from one repository.
- A cross-compiled binary fails at startup on the target.
- CI passes on one OS and the release fails on another.
- You are adding a platform to an existing build.
- You need to know which checks a headless runner cannot perform.
- You are setting up signing, packaging and release artifacts per platform.

The architecture and abstraction rules are in
`references/platforms/cross-platform/strategy-and-abstraction.md`. CI service syntax and
release automation are in `references/engineering/deployment/ci-cd-and-release.md`.

## The model: host, target and runner

Three machines matter, and conflating them causes most confusion:

| Term | Meaning | Example |
| --- | --- | --- |
| Host | Machine running the compiler | x86_64 Linux |
| Target | Platform and architecture of the output | `x86_64-pc-windows-msvc` |
| Runner | Machine that executes the tests | Windows Server VM |

A target triple names architecture, vendor, OS and ABI. The ABI matters:
`x86_64-unknown-linux-gnu` and `x86_64-unknown-linux-musl` produce different
binaries with different libc assumptions, and `x86_64-pc-windows-gnu` and
`x86_64-pc-windows-msvc` link against different runtimes.

```text
source --> compiler (host) --> object files --> linker (target ABI) --> artifact
                                                          |
                                              runtime libraries (target)
                                                          |
                                              runner (target OS) --> tests
```

Cross-compiling requires the target's headers, libraries and linker, not just a
flag. That is why "just add `--target`" fails for anything with native
dependencies: the compiler can emit code, but the linker cannot find the target
libraries.

## Rust cross-compilation

Rust makes pure-Rust cross-compilation straightforward and native dependencies
the hard part.

```bash
# Add the target's standard library
rustup target list --installed
rustup target add x86_64-pc-windows-gnu

# Debian/Ubuntu: MinGW linker and headers
sudo apt install gcc-mingw-w64-x86-64
# Fedora
sudo dnf install mingw64-gcc
# Arch / CachyOS
sudo pacman -S mingw-w64-gcc
```

```toml
# .cargo/config.toml
[target.x86_64-pc-windows-gnu]
linker = "x86_64-w64-mingw32-gcc"
ar = "x86_64-w64-mingw32-ar"
```

```bash
cargo build --release --target x86_64-pc-windows-gnu
file target/x86_64-pc-windows-gnu/release/hello.exe
```

For the MSVC ABI, build on Windows, or use `cargo-xwin` to fetch the Microsoft
headers and libraries and link with `lld`:

```bash
cargo install cargo-xwin --locked
rustup target add x86_64-pc-windows-msvc
cargo xwin build --release --target x86_64-pc-windows-msvc
```

`cargo-zigbuild` uses Zig's bundled libc and linker, which is useful for Linux
targets with older glibc:

```bash
cargo install cargo-zigbuild --locked
cargo zigbuild --release --target x86_64-unknown-linux-gnu.2.28
```

Crates with C dependencies (`-sys` crates) need a cross C compiler and often a
`CC_<target>`/`PKG_CONFIG_*` environment. If a dependency expects `pkg-config`,
point it at a target sysroot or build that platform natively. Do not fight a
native GUI toolkit cross-build for hours; use the target OS or a container.

## C and C++ cross-compilation

The compiler flag is the easy part; the toolchain file is what makes CMake stop
finding host libraries.

```cmake
# cmake/mingw-w64.cmake
set(CMAKE_SYSTEM_NAME Windows)
set(CMAKE_SYSTEM_PROCESSOR x86_64)

set(CMAKE_C_COMPILER   x86_64-w64-mingw32-gcc)
set(CMAKE_CXX_COMPILER x86_64-w64-mingw32-g++)
set(CMAKE_RC_COMPILER  x86_64-w64-mingw32-windres)

set(CMAKE_FIND_ROOT_PATH /usr/x86_64-w64-mingw32)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
```

```bash
cmake -S . -B build-win -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=cmake/mingw-w64.cmake \
  -DCMAKE_BUILD_TYPE=Release
cmake --build build-win
```

`CMAKE_FIND_ROOT_PATH_MODE_*` is the difference between "found the host's
`libgtk-4`" and "found the target's". Without it, CMake happily links Linux
libraries into a Windows binary and the failure appears at runtime.

Clang can target Windows directly, but it still needs the MinGW sysroot:

```bash
clang --target=x86_64-w64-windows-gnu --sysroot=/usr/x86_64-w64-mingw32 \
  hello.c -o hello.exe
```

Cross-building GTK or Qt applications needs the target's development packages,
which most distributions do not ship. Practical options: build inside the
target OS (a Windows VM or container), use vcpkg with a triplet
(`x64-mingw-static`), or use MSYS2's MinGW packages on Windows. Mixing a
distribution's host Qt with a MinGW target produces link errors that look like
version mismatches; they are ABI mismatches.

## Go cross-compilation

Go cross-compiles when `CGO_ENABLED=0`. CGO requires a target C toolchain and
turns a one-command build into a sysroot project.

```bash
# Pure Go: no C toolchain needed
GOOS=windows GOARCH=amd64 CGO_ENABLED=0 \
  go build -trimpath -ldflags "-s -w -X main.version=1.0.0" \
  -o dist/hello-windows-amd64.exe ./cmd/hello

GOOS=linux GOARCH=arm64 CGO_ENABLED=0 \
  go build -trimpath -o dist/hello-linux-arm64 ./cmd/hello

# With CGO, the target compiler must exist
CC=x86_64-w64-mingw32-gcc CGO_ENABLED=1 GOOS=windows GOARCH=amd64 \
  go build -o dist/hello.exe ./cmd/hello
```

Set `GOFLAGS=-trimpath` and avoid embedding build-machine paths. `-buildvcs`
records VCS information; it is useful for provenance but makes builds
non-reproducible if the working tree is dirty, so use `-buildvcs=false` for
byte-identical release artifacts or record the commit deliberately.

## .NET publishing

Managed .NET publishes cross-platform from any host. Native AOT and
single-file trimming have more constraints.

```bash
# Framework-dependent, smallest artifact, requires the runtime on the target
dotnet publish -c Release -r win-x64 --self-contained false

# Self-contained single file, no runtime install required
dotnet publish -c Release -r win-x64 --self-contained true \
  -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true

# Native AOT: needs the target's linker and C toolchain
dotnet publish -c Release -r linux-x64 -p:PublishAot=true
```

`PublishTrimmed` can remove types reached only through reflection or
serialization. Test the trimmed artifact, not just the untrimmed build. For
Windows, set `<ApplicationManifest>` with the DPI awareness and supported OS
list; for Linux, publish to a directory and package it with the distribution
tooling rather than shipping a raw executable.

## Qt, JVM and Python

**Qt.** Use `qt-cmake` from the target Qt installation, or a CMake toolchain
file pointing at a target Qt. Deployment tools are platform-specific:
`windeployqt` on Windows, `macdeployqt` on macOS, `linuxdeploy`/AppImage or
Flatpak on Linux. Qt cannot reliably produce a Windows deployment from a Linux
host because the Windows Qt libraries and plugins must be present.

**JVM.** `jlink` creates a runtime image, `jpackage` creates native installers.
Both operate on the host's platform; `jpackage` does not cross-build MSI or DMG
from Linux. Build the runtime image once per target OS in CI.

```bash
jlink --add-modules java.base,java.desktop --output runtime
jpackage --type app-image --name Hello --input build/libs \
  --main-jar hello.jar --main-class org.example.Hello
```

**Python.** `cibuildwheel` builds manylinux wheels in containers and Windows
wheels on Windows runners. Audit native dependencies with `auditwheel`:

```bash
python -m pip install cibuildwheel
cibuildwheel --platform linux
auditwheel show dist/*.whl
auditwheel repair dist/*.whl --wheel-dir wheelhouse
```

A wheel tagged `manylinux` must not link against libraries outside the allowed
set. `auditwheel repair` vendors them into the wheel; verify the result in a
clean container of the oldest supported distribution.

## Things that must be built on the target OS

| Artifact | Why the host cannot reliably produce it |
| --- | --- |
| MSI/MSIX | Windows Installer and MSIX tooling, signing, AppX packaging |
| macOS `.app`/DMG | Code signing, notarization, bundle layout, `hdiutil` |
| Flatpak | `flatpak-builder` sandbox and runtime; can run on Linux only |
| Snap | `snapcraft` with LXD/Multipass and target bases |
| AppImage | Linux ELF and FUSE runtime; Linux host |
| Windows Qt deployment | Target Qt DLLs and plugins |
| Native AOT for another OS | Target linker and system libraries |
| GUI screenshot tests | A real display server, fonts and compositor |
| Code signing | Platform-specific key stores and timestamp services |

Tauri, Electron and Flutter all bundle platform tooling: build each installer on
its own OS. A CI matrix is not optional for these.

## Designing the CI matrix

A useful matrix has one job per target, pinned runner images, and no test step
that silently skips on failure.

```yaml
name: build-and-test
on:
  push:
    branches: [main]
  pull_request:

jobs:
  test:
    name: ${{ matrix.name }}
    strategy:
      fail-fast: false          # see every platform's result, not the first failure
      matrix:
        include:
          - name: linux-x86_64
            os: ubuntu-24.04
            target: x86_64-unknown-linux-gnu
          - name: windows-x86_64
            os: windows-2022
            target: x86_64-pc-windows-msvc
          - name: macos-arm64
            os: macos-15
            target: aarch64-apple-darwin
    runs-on: ${{ matrix.os }}
    steps:
      - uses: actions/checkout@v4

      - uses: dtolnay/rust-toolchain@stable
        with:
          targets: ${{ matrix.target }}

      - uses: Swatinem/rust-cache@v2
        with:
          key: ${{ matrix.target }}

      - name: Build
        run: cargo build --locked --release --target ${{ matrix.target }}

      - name: Test
        run: cargo test --locked --target ${{ matrix.target }}

      - name: Upload artifact
        uses: actions/upload-artifact@v4
        with:
          name: hello-${{ matrix.target }}
          path: target/${{ matrix.target }}/release/hello*
          if-no-files-found: error
```

Design rules:

- **`fail-fast: false`.** A Windows-only failure is information; hiding it
  behind a cancelled Linux job wastes a debugging cycle.
- **Pin runner images.** `ubuntu-latest` moves; a release build should record
  the exact image (`ubuntu-24.04`, `windows-2025`, `macos-15`).
- **Use `--locked`/`--frozen`/`npm ci`.** CI must test the dependency graph
  that ships, not a fresh resolution.
- **Separate build and package jobs.** Packaging needs signing secrets and
  should not run on pull requests from forks.
- **Artifact names include target and version.** `hello-1.0.0-windows-x86_64.zip`
  is debuggable; `artifact.zip` is not.
- **Never `continue-on-error` on tests.** A flaky test is a bug in the test or
  the code; masking it makes the matrix decorative.

## Caching and reproducibility

Cache compilers and dependency downloads, not build outputs that depend on the
target. A cache keyed only by lockfile hash can serve a Linux build to a Windows
job if the target is not in the key.

```yaml
- uses: actions/cache@v4
  with:
    path: |
      ~/.cargo/registry
      ~/.cargo/git
    key: cargo-${{ runner.os }}-${{ hashFiles('**/Cargo.lock') }}
```

Reproducibility checklist:

- Pin toolchains (`rust-toolchain.toml`, `global.json`, `.nvmrc`,
  `requires-python`, container digests).
- Set `SOURCE_DATE_EPOCH` for tools that embed timestamps.
- Use `-trimpath`/`/pathmap` to remove build-machine paths.
- Record the commit, tag, toolchain versions and runner image in the release
  notes or an attestation.
- Compare two builds of the same commit; if they differ, find out why before
  claiming reproducibility.

## Per-platform testing

Unit tests usually run anywhere. Integration and GUI tests need the target.

**Linux headless.** Use Xvfb for X11 and a headless compositor for Wayland:

```bash
sudo apt install xvfb
xvfb-run -a --server-args="-screen 0 1280x800x24" cargo test --test gui

# Wayland: Weston headless backend
weston --backend=headless-backend.so --socket=wayland-test --idle-time=0 &
WESTON_PID=$!
WAYLAND_DISPLAY=wayland-test ./target/debug/hello --self-test
kill "$WESTON_PID"
```

GTK's Broadway backend can render to a browser, but it is a diagnostic tool, not
a substitute for a real compositor. Screenshot comparisons need fixed fonts and
a fixed theme; install the same font packages in CI and pin the theme with
`GTK_THEME`/`QT_STYLE_OVERRIDE`.

**Windows.** GUI tests require an interactive desktop session. A Windows
service session has no visible desktop, and some UI automation APIs fail there.
GitHub-hosted Windows runners provide an interactive session, but screen
resolution, DPI and theme differ from a user's machine. Test at 100% and 150%
scaling, and run the installer silently, then launch the installed app.

**macOS.** GUI tests need a logged-in session; screen recording and
accessibility permissions are granted per application and cannot be assumed in
CI. Code signing and notarization require Apple credentials and must run in a
protected job.

**ARM.** Emulation (QEMU) is acceptable for unit tests, not for performance or
timing-sensitive tests. Cross-compile and run on real hardware or a native CI
runner for anything that measures time.

## Packaging in CI

Package after tests, on the target OS, with signing material available only to
trusted branches:

```yaml
  package-windows:
    needs: test
    if: startsWith(github.ref, 'refs/tags/v')
    runs-on: windows-2022
    steps:
      - uses: actions/checkout@v4
      - run: ./packaging/build-msix.ps1 -Version ${{ github.ref_name }}
      - uses: actions/upload-artifact@v4
        with:
          name: msix
          path: packaging/out/*.msix
```

Secrets: signing keys belong in the CI secret store or a hardware token, never
in the repository. Restrict release jobs to tags and protected branches, and
require review for workflow changes. An unsigned Windows binary triggers
SmartScreen; an unsigned macOS app is blocked by Gatekeeper; a Linux package
with an unsigned repository is rejected by `apt` by default.

## Release validation checklist

Run this on the actual artifacts, not on the build output directory.

| Check | Linux | Windows | macOS |
| --- | --- | --- | --- |
| Install as a normal user | deb/RPM/Flatpak/Snap | MSI/MSIX/portable | DMG/app |
| Launch from the desktop menu | Yes | Start menu | Finder/Launchpad |
| Open a file via the file manager | Yes | Yes | Yes |
| Notification appears | Daemon/portal | Toast/AUMID | Notification permission |
| Tray icon (if supported) | SNI host | Notification area | Menu bar |
| HiDPI at 150% | Wayland/X11 | Per-monitor DPI | Retina |
| Dark and light theme | Yes | Yes | Yes |
| Non-ASCII path and username | Yes | Yes | Yes |
| Offline start | Yes | Yes | Yes |
| Upgrade from previous version | Package manager | Installer | App replacement |
| Uninstall leaves user data | Documented | Documented | Documented |
| Signature verifies | `gpg --verify`/repo | `signtool verify` | `codesign --verify` |

Any unchecked row is a limitation to report, not a pass by omission.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `linker 'x86_64-w64-mingw32-gcc' not found` | Cross toolchain not installed | Install the MinGW package for the host distribution |
| `cannot find -lgtk-4` for a Windows target | Host library found instead of target sysroot | Set `CMAKE_FIND_ROOT_PATH`; build natively |
| Binary runs on the build machine only | Linked against host glibc or host libraries | Build in the oldest container or bundle the runtime |
| Windows build starts, then crashes | Missing VC++ runtime or DLL | Ship the runtime or use self-contained deployment |
| Tests pass on Linux, fail on Windows | Path separators, case, CRLF, locale | Fix the assumption; add a Windows-specific test |
| Artifact has no executable bit | Zip created on Windows | Ship `.tar.gz` for Unix or set the mode in the archive |
| macOS app blocked on another Mac | Not signed/notarized, quarantine attribute | Sign and notarize; verify with `spctl` |
| Antivirus flags an unsigned installer | Reputation and heuristics | Sign with a trusted certificate; submit for review |
| ARM tests time out under emulation | QEMU slowdown | Run on native ARM runners; relax only timing-independent tests |
| Cache serves the wrong target's objects | Cache key lacks target/toolchain | Add target, OS and lockfile hash to the key |
| Release job runs on a fork PR | Workflow trigger too broad | Restrict secrets and release jobs to tags/protected branches |

## Verification

```bash
# What did the compiler actually produce?
file dist/hello.exe dist/hello-linux-amd64
readelf -l dist/hello-linux-amd64 | grep interpreter
objdump -p dist/hello.exe | grep -i "DLL Name"

# Dependency floor
objdump -T dist/hello-linux-amd64 | grep GLIBC_ | sort -u | tail
ldd dist/hello-linux-amd64

# Signature and package metadata
signtool verify /pa /all packaging/out/hello.msix
codesign --verify --deep --strict Hello.app
dpkg-deb --info hello_1.0.0-1_amd64.deb
```

Observable success: each matrix job produced an artifact for its own target,
the artifact installed and launched on that OS, the installed app opened a file
and showed a notification, and the signature verified with the platform tool.
A green matrix that only compiled is a build result, not a release qualification.

## Sources and related pages

Rust target support and platform tiers: the Rust platform support page. CMake
cross-compilation: the CMake toolchains manual. Go: `go doc` cross-compilation
notes. .NET: deployment documentation for self-contained, single-file and
Native AOT. Runner images: the actions/runner-images repository. Qt: deployment
documentation.

Next: `references/platforms/cross-platform/strategy-and-abstraction.md` for the code
structure this matrix tests, `references/engineering/deployment/ci-cd-and-release.md` for
release orchestration, and `references/engineering/deployment/packaging-and-updates.md` for
choosing the artifacts.

## Related

- `references/platforms/cross-platform/strategy-and-abstraction.md` — Cross-platform strategy: sharing code without pretending platforms are the same
- `references/engineering/deployment/ci-cd-and-release.md` — CI/CD and release engineering: pipelines that produce evidence, not just artifacts
- `references/engineering/tooling/compilers-and-linking.md` — Compilers and linking: from source to a loadable binary

