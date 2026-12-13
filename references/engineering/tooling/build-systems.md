---
title: "Build systems: from Make to Bazel and Nix"
topic: "engineering/tooling/build-systems"
scope: "How build systems model dependencies, and how to configure, speed up and reproduce builds across platforms"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://cmake.org/documentation/
  - https://mesonbuild.com/
  - https://ninja-build.org/manual.html
  - https://doc.rust-lang.org/cargo/
  - https://bazel.build/docs
  - https://nixos.org/manual/nix/stable/
  - https://buildroot.org/docs.html
  - https://docs.yoctoproject.org/
  - https://buck2.build/docs/
related:
  - references/engineering/tooling/compilers-and-linking.md
  - references/engineering/deployment/ci-cd-and-release.md
  - references/engineering/method/repository-analysis.md
---

# Build systems

A build system turns sources into artifacts by executing a dependency graph. The
differences that matter are how it discovers dependencies, how it caches, how
hermetic it is, and how much of the graph it can run in parallel.

## When to use this page

- Setting up a new project or adding a target.
- A build is slow, non-deterministic or fails only in CI.
- Choosing between CMake, Meson, Bazel, Gradle, Cargo or Nix.
- Cross-compiling or producing platform-specific artifacts.
- Debugging "works on my machine" build failures.

Compiler and linker details are in `tooling/compilers-and-linking.md`; release
automation is in `delivery/ci-cd-and-release.md`.

## Contents

1. The dependency graph
2. Tool map
3. CMake
4. Meson and Ninja
5. Make
6. Cargo
7. Gradle and Maven
8. MSBuild
9. Bazel
10. Nix
11. Embedded images and large monorepos
12. Caching and reproducibility
13. Cross-platform builds
14. Failure modes
15. Verification

## 1. The dependency graph

A build is correct when every output is rebuilt if and only if an input changed,
and the command is deterministic.

Concepts:

- **Target**: an output (binary, library, generated file, test).
- **Rule**: command that produces targets from inputs.
- **Dependency**: explicit file or target edge.
- **Phony target**: no file output (`clean`, `test`, `install`).
- **Incremental build**: reuse outputs whose inputs are unchanged.
- **Hermetic build**: no reliance on ambient tools, network or undeclared files.
- **Reproducible build**: same inputs produce bit-identical outputs.

Most build bugs are undeclared dependencies: a generated header found via an
include path, a tool from `PATH`, a timestamp, or a network fetch during build.

## 2. Tool map

| Tool | Ecosystem | Model | Strength | Watch |
| --- | --- | --- | --- | --- |
| Make | C/C++, generic | File timestamps | Universal, simple | Shell fragility, no real graph analysis |
| CMake | C/C++ | Generate then build | De facto standard, IDE support | Generator complexity, global state |
| Meson + Ninja | C/C++ | Declarative + fast executor | Clean syntax, speed | Smaller ecosystem |
| Cargo | Rust | Package + build | Integrated, reliable | Build scripts can hide work |
| Gradle | JVM, Android, native | Task graph, incremental | Flexible, plugin ecosystem | Configuration time, complexity |
| Maven | JVM | Lifecycle + POM | Convention, reproducibility | Verbose, rigid |
| MSBuild | .NET, C++ | Targets/properties | Windows integration | XML complexity |
| Bazel | Multi-language | Content-addressed graph | Hermetic, remote cache, scale | Steep learning, ecosystem gaps |
| Buck2 | Multi-language | Similar to Bazel | Speed | Smaller community |
| SCons | C/C++ | Python scripts | Flexible | Slower for large trees |
| Just/Task | Any | Command runner | Ergonomic entry points | Not a dependency graph |
| Nix | Any | Purely functional | Reproducible environments | Learning curve, store model |
| Docker/Podman | Any | Layered images | Environment parity | Not a build graph; layer caching traps |

Use a command runner (`just`, `task`, `make`) as the human interface even when
the real build is Cargo or Bazel. One command that works in CI and locally is
worth more than a dozen README steps.

## 3. CMake

```cmake
cmake_minimum_required(VERSION 3.25)
project(invoice_tool LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

add_library(invoice_core src/invoice.cpp src/csv.cpp)
target_include_directories(invoice_core PUBLIC include)
target_compile_options(invoice_core PRIVATE
  $<$<CXX_COMPILER_ID:GNU,Clang>:-Wall -Wextra -Wpedantic>)

add_executable(invoice_tool src/main.cpp)
target_link_libraries(invoice_tool PRIVATE invoice_core)

include(CTest)
if(BUILD_TESTING)
  add_executable(invoice_tests tests/invoice_test.cpp)
  target_link_libraries(invoice_tests PRIVATE invoice_core)
  add_test(NAME invoice_tests COMMAND invoice_tests)
endif()

install(TARGETS invoice_tool RUNTIME DESTINATION bin)
```

```bash
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel
ctest --test-dir build --output-on-failure
cmake --install build --prefix /usr/local
```

Rules:

- Prefer target-based commands (`target_link_libraries`) over global
  `include_directories`/`link_libraries`.
- Use `find_package` with config packages; fall back to `pkg-config` for
  system libraries.
- Do not hardcode compiler flags per platform; use generator expressions.
- Keep build directories out of the source tree; support out-of-source builds.
- Use presets (`CMakePresets.json`) to make CI and local builds identical.
- For dependencies, prefer a package manager (vcpkg, Conan, FetchContent with a
  pinned commit/tag and hash).

## 4. Meson and Ninja

```meson
project('invoice', 'cpp', default_options: ['cpp_std=c++20', 'warning_level=3'])

core = static_library('invoice_core', ['src/invoice.cpp', 'src/csv.cpp'],
  include_directories: include_directories('include'))

executable('invoice_tool', 'src/main.cpp', link_with: core, install: true)

test('invoice_tests', executable('invoice_tests', 'tests/invoice_test.cpp', link_with: core))
```

```bash
meson setup build --buildtype=release
meson compile -C build
meson test -C build --print-errorlogs
meson install -C build --destdir /tmp/stage
```

Ninja is the executor; you rarely write it by hand. `ninja -t targets`, `-t
deps`, and `-d explain` are useful for debugging incremental builds.

## 5. Make

```make
CC ?= cc
CFLAGS ?= -O2 -g -Wall -Wextra
TARGET := app
OBJS := src/main.o src/util.o

.PHONY: all clean test

all: $(TARGET)

$(TARGET): $(OBJS)
	$(CC) $(LDFLAGS) -o $@ $^

%.o: %.c include/*.h
	$(CC) $(CFLAGS) -c -o $@ $<

test: $(TARGET)
	./$(TARGET) --self-test

clean:
	rm -f $(TARGET) $(OBJS)
```

Rules:

- Use tabs for recipes; this is not negotiable.
- Declare header dependencies or use `-MMD -MP` with `-include $(DEPS)`.
- Quote variables in shell commands; make expands before the shell.
- `.PHONY` for non-file targets.
- For large projects, prefer CMake/Meson; Make's timestamp model and shell
  fragility become liabilities.

## 6. Cargo

```toml
[workspace]
members = ["crates/core", "crates/cli"]
resolver = "3"

[workspace.package]
edition = "2024"
rust-version = "1.85"

[profile.release]
lto = "thin"
codegen-units = 1
```

```bash
cargo build --release --locked
cargo test --workspace --all-features
cargo clippy --workspace --all-targets -- -D warnings
cargo fmt --all -- --check
```

- Commit `Cargo.lock` for binaries; libraries may leave it out.
- Features are additive; avoid mutually exclusive features that silently change
  behaviour.
- `build.rs` can invoke native tools and network — treat it as a supply-chain
  and reproducibility risk.
- Cross-compilation uses `rustup target add` plus a linker configuration in
  `.cargo/config.toml`.
- `cargo nextest` is a faster test runner; `cargo deny` checks licences and
  advisories.

## 7. Gradle and Maven

Gradle (Kotlin DSL):

```kotlin
plugins {
    kotlin("jvm") version "2.2.0"
    application
}

repositories { mavenCentral() }

dependencies {
    implementation("io.ktor:ktor-server-core:3.2.0")
    testImplementation(kotlin("test"))
}

application { mainClass.set("com.example.AppKt") }

tasks.test { useJUnitPlatform() }
```

```bash
./gradlew build --no-daemon
./gradlew test
./gradlew installDist
```

- Always commit the wrapper (`gradlew`, `gradle/wrapper/*`).
- Use version catalogs (`libs.versions.toml`) for consistency.
- Enable the build cache and configuration cache where supported.
- Avoid dynamic versions (`+`, `latest.release`); they make builds
  non-reproducible.
- Maven: `mvn -B verify`, dependency management in the parent POM, enforcer
  plugin for version rules.

## 8. MSBuild

```xml
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>net10.0</TargetFramework>
    <Nullable>enable</Nullable>
    <TreatWarningsAsErrors>true</TreatWarningsAsErrors>
    <RuntimeIdentifiers>linux-x64;win-x64</RuntimeIdentifiers>
  </PropertyGroup>
  <ItemGroup>
    <PackageReference Include="Serilog" Version="4.2.0" />
  </ItemGroup>
</Project>
```

```bash
dotnet build -c Release
dotnet test --no-build
dotnet publish -c Release -r linux-x64 --self-contained false
```

- Pin SDK with `global.json`; pin packages with a lock file
  (`RestorePackagesWithLockFile`).
- `Directory.Build.props` centralises settings for a repo.
- Do not rely on Visual Studio-specific behaviour; CI should use `dotnet` CLI.

## 9. Bazel

```python
load("@rules_cc//cc:defs.bzl", "cc_binary", "cc_library", "cc_test")

cc_library(
    name = "invoice_core",
    srcs = ["invoice.cpp", "csv.cpp"],
    hdrs = ["include/invoice.h"],
    copts = ["-std=c++20"],
)

cc_binary(
    name = "invoice_tool",
    srcs = ["main.cpp"],
    deps = [":invoice_core"],
)

cc_test(
    name = "invoice_tests",
    srcs = ["invoice_test.cpp"],
    deps = [":invoice_core", "@googletest//:gtest_main"],
)
```

```bash
bazel build //...
bazel test //...
bazel build --config=remote //...
```

Bazel pays off with many languages, a large graph and remote caching. It does
not remove the need to declare dependencies correctly; undeclared inputs still
break hermeticity.

## 10. Nix

```nix
{
  description = "invoice tool";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
    in {
      devShells.${system}.default = pkgs.mkShell {
        packages = [ pkgs.rustc pkgs.cargo pkgs.cargo-nextest pkgs.pkg-config pkgs.openssl ];
      };
    };
}
```

```bash
nix develop
nix build .#package
nix flake check
```

Nix gives reproducible toolchains and builds, at the cost of learning the
language and store model. It is excellent for pinning native dependencies and
for CI parity; it is not a replacement for the project's own build graph.

## 11. Embedded images and large monorepos

Buildroot and Yocto build a complete Linux system, not just one application.
Use them when the deliverable is a firmware image with a kernel, init system,
root filesystem and your service. Use a normal application build system for the
service itself, then package its output into the image.

**Buildroot** is Make-based and deliberately small. Configure with
`make menuconfig`, keep the configuration under version control, and put custom
packages in an external tree rather than editing the Buildroot checkout:

```bash
make BR2_EXTERNAL=$PWD/../br2-external menuconfig
make -j"$(nproc)"
make sdk
ls output/images/          # kernel, rootfs, sdcard image
```

A package is a `Config.in` entry plus a `<name>.mk` file declaring site, version,
license, dependencies and install commands. Pin versions and verify hashes.
Buildroot produces an SDK for application cross-compilation; it does not give
the target a general-purpose package manager unless you enable one.

**Yocto** is layer- and recipe-based. A layer contains recipes (`.bb`) and
configuration; product customisation goes in `.bbappend` files and a distro
configuration, not in `poky` itself.

```bash
source oe-init-build-env build
echo 'BBLAYERS += "${TOPDIR}/../meta-product"' >> conf/bblayers.conf
bitbake core-image-minimal
bitbake -c populate_sdk core-image-minimal
```

Yocto gives licence manifests, reproducible-build controls and `devtool` for
iterating on a recipe, at the cost of a steep learning curve, long first builds
and a large sstate cache. Do not mix distributions, init systems and libc
variants casually; the support matrix is part of the product.

**Buck2** targets very large, multi-language monorepos with Starlark targets and
remote execution. It is a serious option when the organisation already runs
remote execution and can maintain the rule set; for a single application, Cargo,
CMake, Gradle or MSBuild will be simpler.

**SCons** describes the graph in Python and is useful for legacy or
highly-generated builds with custom configure checks. It is slower than Ninja
for large graphs and has a smaller ecosystem, so prefer Meson or CMake for new
C/C++ projects.

## 12. Caching and reproducibility

- Cache by content hash of inputs, not timestamps.
- Use compiler caches (`ccache`, `sccache`), package caches, and remote build
  caches where available.
- CI caches must be keyed on lockfiles and toolchain versions; a stale cache can
  serve wrong artifacts.
- Set `SOURCE_DATE_EPOCH` for reproducible timestamps.
- Avoid embedding build paths, usernames, hostnames or current time in binaries.
- Sort file lists and archive entries deterministically.
- Record toolchain versions in the artifact metadata.

## 13. Cross-platform builds

- Use a toolchain file (CMake) or target triple (Rust/Go) rather than switching
  compilers by hand.
- Cross-compiling is not cross-testing: build for the target, then run tests on
  the target or an emulator.
- Native dependencies (OpenSSL, GTK, Qt) make cross builds hard; use a sysroot,
  a package manager for the target, or build natively in a container/VM.
- Windows: MSVC vs MinGW produce different ABIs and runtimes; choose deliberately.
- macOS: cross-compiling from Linux is possible for some targets but code signing
  and notarisation require Apple tooling.
- Keep per-platform presets so local and CI commands match.

## 14. Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Clean build fails, incremental succeeds | Undeclared dependency or stale artifact | Build from clean; declare inputs |
| Incremental build misses a change | Wrong dependency/timestamp | Fix graph; use content hashing |
| CI differs from local | Different toolchain, env, or cache | Pin versions; use the same container/preset |
| Random link errors | Parallel build race or missing order-only dependency | Declare dependencies; serialize that step |
| Build slow after small change | Whole-project rebuild due to global config | Isolate target settings; modularize |
| Binary differs between builds | Timestamps/paths/randomness | Reproducible flags |
| Works only with network | Fetch at build time | Vendor or pin dependencies |

## 15. Verification

- `clean` then build succeeds from a fresh checkout.
- `build` twice produces identical artifacts (hash compare) where reproducibility
  is claimed.
- Touching a header/source rebuilds exactly the dependent targets.
- Build with `--offline`/no network after dependencies are fetched.
- CI uses the same command as documented locally.
- Cross-built artifacts are executed on the target platform.
- Build time and cache hit rate are measured, not guessed.

## Sources

- CMake documentation, https://cmake.org/documentation/
- Meson, https://mesonbuild.com/
- Ninja manual, https://ninja-build.org/manual.html
- Cargo book, https://doc.rust-lang.org/cargo/
- Bazel documentation, https://bazel.build/docs
- Nix manual, https://nixos.org/manual/nix/stable/

## Related

- `references/engineering/tooling/compilers-and-linking.md` for compiler/linker behaviour.
- `references/engineering/deployment/ci-cd-and-release.md` for build automation.
- `references/engineering/method/repository-analysis.md` for finding the real build commands.
- `references/platforms/cross-platform/build-and-test-matrix.md` for target matrices.
