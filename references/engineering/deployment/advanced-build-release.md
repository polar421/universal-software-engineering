---
title: "Build and release engineering: from workspace graph to signed artifact"
topic: "engineering/deployment/advanced-build-release"
scope: "Designing multi-language build graphs, reproducible artifacts, cross toolchains, signing, release gates and rollback for Linux and Windows"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://doc.rust-lang.org/cargo/reference/workspaces.html
  - https://cmake.org/cmake/help/latest/manual/cmake-presets.7.html
  - https://bazel.build/run/build
  - https://reproducible-builds.org/docs/source-date-epoch/
  - https://learn.microsoft.com/windows/win32/seccrypto/signtool
  - https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
  - https://slsa.dev/spec/
  - https://docs.yoctoproject.org/
related:
  - references/engineering/deployment/ci-cd-and-release.md
  - references/engineering/tooling/build-systems.md
  - references/engineering/security/advanced-security.md
  - references/engineering/performance/advanced-performance.md
---

# Build and release engineering

A release is a reproducible transformation from a tagged source tree to bytes a
user can install, verify and roll back. This page owns the engineering between
"tests pass" and "artifact is live": build topology, reproducibility, cross
toolchains, signing and rollback. Pipeline YAML stays in the linked pages.

## When to use this page

- A repository has several packages, languages or deployables and the build
  graph is implicit.
- A release cannot be rebuilt from its tag, or two builds of one commit differ.
- Cross-compilation "works" but the artifact has never run on the target.
- Signing, provenance or rollback is being added to an existing pipeline.
- A monorepo builds everything for every change, or misses affected targets.

Read `references/engineering/tooling/build-systems.md` for syntax and
`references/engineering/deployment/ci-cd-and-release.md` for providers.

## Contents

- [The release model](#the-release-model)
- [Repository topology](#repository-topology)
- [Cargo workspaces at scale](#cargo-workspaces-at-scale)
- [CMake projects at scale](#cmake-projects-at-scale)
- [Meson, Ninja and Make](#meson-ninja-and-make)
- [Bazel](#bazel)
- [Gradle, Maven and MSBuild](#gradle-maven-and-msbuild)
- [Nix, Yocto and Buildroot](#nix-yocto-and-buildroot)
- [Dependency pinning](#dependency-pinning)
- [Reproducible builds](#reproducible-builds)
- [Build caching and remote execution](#build-caching-and-remote-execution)
- [Cross-compilation](#cross-compilation)
- [Signing and provenance](#signing-and-provenance)
- [Channels, updates and rollback](#channels-updates-and-rollback)
- [Pipeline design](#pipeline-design)
- [Linux and Windows artifacts](#linux-and-windows-artifacts)
- [Release gates](#release-gates)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## The release model

```text
source (tag + lockfiles + pinned toolchain)
  -> build (hermetic, cached, reproducible)
  -> artifact (immutable bytes + hash + provenance)
  -> channel (signed manifest -> install/update -> rollback)
```

**Build once, promote the same bytes.** Rebuilding between test and production
reintroduces every source of nondeterminism the build removed. A pipeline that
tests `target/release/app` and publishes a fresh release build from the same
commit has not tested what it shipped.

**The tag is the input.** `git describe` on a dirty tree, `HEAD` on a branch or a
version from an untracked file makes the artifact unreconstructable. Record the
commit SHA, toolchain versions, lockfile hashes and build command.

## Repository topology

| Topology | Fits | Cost | Failure mode |
| --- | --- | --- | --- |
| Single package | One deployable, one team | None | Splits late and painfully |
| Monorepo, independent builds | Shared libraries, several apps | Affected-only tooling | Every change builds everything |
| Unified graph (Bazel/Nx) | Many languages, shared code | Rule maintenance | Graph correctness becomes a product |
| Multi-repo, versioned packages | Independent cadence | Version skew | "Works with 1.2.x" |
| Multi-repo, manifest repo | Regulated products, pinned sets | Coordination | Manifest drifts from reality |

Choose by **change coupling**, not aesthetics. Code that changes together should
build together. Independent owners and compatibility contracts can justify
separate repositories, provided the contract is tested.

For a monorepo, the minimum viable affected-only build is a content hash per
package plus a dependency graph. If the tool cannot answer "what depends on this
file?", it rebuilds everything or misses dependents.

## Cargo workspaces at scale

```toml
[workspace]
resolver = "3"
members = ["crates/core", "crates/cli", "crates/server", "xtask"]

[workspace.package]
edition = "2024"
rust-version = "1.85"

[workspace.dependencies]
serde = { version = "1", features = ["derive"], default-features = false }
core = { path = "crates/core" }

[workspace.lints.rust]
unsafe_code = "forbid"
```

```bash
cargo metadata --format-version 1 --no-deps --locked
cargo build --workspace --release --locked
cargo tree -d                       # duplicate major versions
cargo tree -e features -i serde     # who enables a feature
```

- Feature unification is per build invocation, not per package. Testing only
  `--all-features` can hide incompatibilities in the feature sets you ship.
- Target dependencies belong under `[target.'cfg(windows)'.dependencies]`, not
  behind a runtime `cfg!`.
- Publish in dependency order; `--dry-run` per package is insufficient. Publish
  to a temporary registry or use a release tool with ordered steps.
- `build.rs` runs with network and filesystem access. Pin inputs, avoid
  downloads, and declare `cargo:rerun-if-changed` precisely.
- `--locked` is the CI default: a missing lockfile update cannot pass review.

## CMake projects at scale

CMake scales when targets, not directories, own usage requirements.

```cmake
add_library(invoice_core src/invoice.cpp)
target_compile_features(invoice_core PUBLIC cxx_std_20)
target_include_directories(invoice_core PUBLIC
  $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
  $<INSTALL_INTERFACE:include>)

include(GNUInstallDirs)
install(TARGETS invoice_core EXPORT invoiceTargets
  ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
  LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
  RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(EXPORT invoiceTargets FILE invoiceTargets.cmake
  NAMESPACE invoice:: DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/invoice)
```

```json
{
  "version": 6,
  "configurePresets": [{ "name": "release", "generator": "Ninja",
    "binaryDir": "${sourceDir}/build/release",
    "cacheVariables": { "CMAKE_BUILD_TYPE": "Release" } }],
  "buildPresets": [{ "name": "release", "configurePreset": "release" }]
}
```

1. Every dependency is an `INTERFACE` target with include directories and
   compile features.
2. Install and export the same targets the build uses, with a package config from
   `configure_package_config_file` and `write_basic_package_version_file`.
3. Presets pin generator, build type and toolchain so local and CI commands
   match.
4. Pin `FetchContent` to a tag/commit and record the URL hash.

## Meson, Ninja and Make

```bash
meson setup build --buildtype=release --wrap-mode=nodownload
meson compile -C build
meson test -C build --print-errorlogs
meson install -C build --destdir /tmp/stage
```

`--wrap-mode=nodownload` turns an undeclared network dependency into a failure;
keep `subprojects/*.wrap` pinned. Meson is the cleanest choice for a new C/C++
project that does not need CMake's ecosystem. Make remains appropriate for small
C projects and firmware; a long Makefile belongs in CMake or Meson.

## Bazel

Bazel's value is a content-addressed graph with hermetic actions and remote
caching. Its cost is that every input, including the toolchain, must be declared.

```bash
bazel build //... --config=release
bazel test //... --config=release --test_output=errors
bazel query 'deps(//app:bin)' --output=label
bazel cquery //app:bin --output=files
```

- Register toolchains explicitly and pin the module graph in
  `MODULE.bazel.lock`.
- `--stamp` embeds workspace status; unstamped builds are more reproducible but
  need the commit identity injected deliberately.
- Remote execution requires hermetic actions: no `$HOME`, ambient environment or
  network. A non-hermetic action passes locally and fails remotely.
- A shared remote cache is executable-code supply chain. Authenticate and scope
  it per trust boundary.

## Gradle, Maven and MSBuild

| Tool | Reproducibility control | Cache | Pin |
| --- | --- | --- | --- |
| Gradle | `--configuration-cache`, dependency verification | `--build-cache`, remote cache | Version catalog, wrapper, toolchain |
| Maven | `project.build.outputTimestamp` | Local/remote repository | BOM, enforcer, wrapper |
| MSBuild | Deterministic build, `ContinuousIntegrationBuild` | NuGet/MSBuild cache | `global.json`, lock file, central versions |

```bash
./gradlew --configuration-cache --build-cache build
mvn -B -Drevision="$VERSION" verify
dotnet publish -c Release -r win-x64 --self-contained false
```

Commit the Gradle wrapper and verification metadata, import a Maven BOM rather
than repeating versions, and centralise MSBuild settings in `Directory.Build.props`
and `Directory.Packages.props`.

## Nix, Yocto and Buildroot

| System | Deliverable | Use when | Do not use when |
| --- | --- | --- | --- |
| Nix | Reproducible env/package | Toolchain parity, native deps | The team cannot maintain Nix |
| Yocto | Linux image + SDK | Product firmware, BSP support | You only need an app package |
| Buildroot | Small Linux image | Constrained devices, fast builds | You need a package manager on target |

Nix pins the whole dependency closure, including the compiler, but does not make
a non-deterministic script deterministic.

```bash
# Yocto
source oe-init-build-env build && bitbake core-image-minimal
bitbake -c populate_sdk core-image-minimal
# Buildroot
make BR2_EXTERNAL="$PWD/../br2-external" menuconfig && make -j"$(nproc)" && make sdk
```

Yocto and Buildroot build the operating system, not just the app. Keep the
application's own Cargo/CMake build and add a recipe/package that installs its
output. Put customisation in a `meta-*` layer or `BR2_EXTERNAL` tree; never edit
`poky` or the Buildroot checkout in place. Archive the licence manifest and exact
source revisions with the release.

## Dependency pinning

| Ecosystem | Lockfile | Pin the toolchain | Update path |
| --- | --- | --- | --- |
| Cargo | `Cargo.lock` | `rust-toolchain.toml`, `rust-version` | `cargo update`, review diff |
| npm/pnpm/yarn | lockfile | `.nvmrc`, `packageManager` | Renovate/Dependabot, `npm ci` |
| Python | lock/constraints | `.python-version`, `requires-python` | `uv lock`, pip-compile |
| Go | `go.sum` + `go.mod` | `toolchain` directive | `go get -u`, `go mod tidy` |
| Gradle/Maven | verification metadata / BOM | wrapper + toolchain | catalog/BOM bump |
| .NET | `packages.lock.json` | `global.json` | `dotnet list package --outdated` |
| CMake/Meson | lock or vendored sources | preset/toolchain file | Renovate, submodule bump |
| Bazel | `MODULE.bazel.lock` | registered toolchain | `bazel mod tidy` |

1. CI installs from the lockfile, never a floating range.
2. Automated updates are proposals with a diff and a test run, not silent merges.
3. Every dependency is code you ship; check the tree before adding one.

## Reproducible builds

A build is reproducible when the same inputs produce bit-identical outputs. The
usual sources:

| Source | Example | Control |
| --- | --- | --- |
| Wall clock | `__DATE__`, archive mtime, build ID | `SOURCE_DATE_EPOCH`, normalized mtimes |
| Build path | `__FILE__`, debug info, panic messages | `-ffile-prefix-map`, `--remap-path-prefix` |
| Filesystem order | `readdir` order in archives | Sort inputs; `tar --sort=name` |
| Hash iteration | Unordered map serialization | Sort keys before emitting |
| Randomness | Temp names, UUIDs, salts | Inject or derive deterministically |
| Environment | Locale, hostname, user, timezone | Pin `LC_ALL=C`, strip env |
| Network | Fetch during build | Vendor or prefetch with hashes |
| Toolchain | Compiler patch version | Pin and record it |

```bash
export SOURCE_DATE_EPOCH="$(git log -1 --format=%ct)"
export LC_ALL=C TZ=UTC
export RUSTFLAGS="--remap-path-prefix=$PWD=/build --remap-path-prefix=$HOME=/home/build"
cargo build --release --locked

tar --sort=name --mtime="@$SOURCE_DATE_EPOCH" \
    --owner=0 --group=0 --numeric-owner -cf - dist/app | gzip -n > dist/app.tar.gz
```

Verify by building twice from the same tag in different directories, then
comparing hashes and, when they differ, the bytes:

```bash
sha256sum dist-a/* dist-b/*
diffoscope dist-a/app dist-b/app
```

`diffoscope` names the differing section; a raw hash mismatch tells you nothing.
Signing is not reproducible by design: reproduce and verify the unsigned payload,
then sign as a separate, recorded step. CPU-specific optimisation and vendor
toolchains may make full bit-reproducibility impractical; record the achieved
level (same machine, same container, independent rebuild) rather than claiming
more.

## Build caching and remote execution

A cache is correct only when its key covers every input that can change the
output: source, compiler/linker versions, flags, read environment variables,
generated files and dependencies.

- Remote caches (Bazel RBE, Gradle build cache, distributed sccache) must be
  authenticated and scoped. A shared cache is executable-code supply chain:
  poisoning it can inject a backdoor into a signed artifact.
- Never cache signed artifacts or credentials; cache unsigned intermediates.
- Test with an empty cache before release. A pipeline that only passes warm is
  hiding a missing input.
- Put the cache generation in artifact metadata so a suspect artifact is
  traceable.

## Cross-compilation

Cross-compiling needs a target compiler, a target sysroot and a compatible
linker/runtime. Missing one produces a binary that builds but cannot run.

| Ecosystem | Command shape | Constraint |
| --- | --- | --- |
| C/C++ (MinGW) | `x86_64-w64-mingw32-gcc -o app.exe app.c` | MinGW ABI/runtime differ from MSVC |
| CMake | `cmake --preset windows -DCMAKE_TOOLCHAIN_FILE=...` | Toolchain file sets compiler, sysroot, find-root |
| Rust | `cargo build --target x86_64-pc-windows-gnu` | Target std must be installed; distro Rust may lack it |
| Go | `GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build` | cgo needs a target C toolchain |
| .NET | `dotnet publish -r win-x64 --self-contained false` | Running needs Windows or Wine plus runtime |
| Java | `javac --release 21`, `jpackage` per OS | Bytecode is portable; launchers/installers are not |

```toml
# .cargo/config.toml
[target.x86_64-pc-windows-gnu]
linker = "x86_64-w64-mingw32-gcc"
ar = "x86_64-w64-mingw32-ar"
```

```bash
rustup target add x86_64-pc-windows-gnu   # requires rustup, not a distro package
cargo build --release --target x86_64-pc-windows-gnu --locked
file target/x86_64-pc-windows-gnu/release/app.exe
```

A cross-build is **not** a cross-test. Run the artifact on the target OS, in a VM,
or under an ABI-compatible emulator. Wine is useful for smoke tests and
insufficient for Windows shell, COM, installer, DPI and signing behaviour.

## Signing and provenance

Signing answers "who produced these bytes and have they changed?" It does not
answer "is this safe?" and does not replace reproducibility.

| Target | Sign | Verify | Notes |
| --- | --- | --- | --- |
| Windows PE/MSI | Authenticode (`signtool`, or `osslsigncode` off-Windows) | `signtool verify /pa` | Timestamp; EV certificates affect reputation |
| MSIX | Package signature | `signtool verify /pa` | Needs Windows SDK; cannot be produced on Linux |
| macOS | Developer ID + notarise + staple | `codesign`, `spctl`, `stapler validate` | Needs Apple credentials/tooling |
| deb/rpm repo | GPG over metadata and packages (`debsign`, `rpmsign --addsign`) | `apt`/`dnf` with public key | Sign metadata, not only packages |
| Flatpak | OSTree GPG signature | `flatpak install` | Key per remote/channel |
| Android | `apksigner` | `apksigner verify` | Play App Signing changes custody |
| Any | Detached checksum signature | `cosign verify-blob`, `gpg --verify` | Publish the verification command |

Provenance records **how** the artifact was built: source, builder identity,
build definition and inputs. SLSA-style attestations and in-toto statements make
it machine-checkable. Generate an SBOM (SPDX or CycloneDX) from the resolved
graph and attach it to the release.

Key handling: keep keys in an HSM, cloud KMS or signing service, never a CI
variable; use one key per channel/product; publish the public key, fingerprint and
exact verification command.

## Channels, updates and rollback

Channels are namespaces with their own keys, manifests and support promises; a
beta build must not present itself as stable.

```text
stable  -> all users, tested, stable key
beta    -> opt-in, beta key, may carry migrations
nightly -> CI only, no support promise, no auto-update to stable
```

The update client must use TLS **and** verify a signature over the canonical
manifest, verify the artifact hash, refuse downgrades unless explicitly asked,
apply atomically, and keep the previous version until the new one starts
successfully. Manifest design is in `references/engineering/deployment/packaging-and-updates.md`.

A rollback plan that has never been executed is a hypothesis. Drill it before
the first release: install N-1, update to N, exercise the changed feature,
re-point the feed to N-1 (or flip the flag), confirm the app starts and reads its
data, and record the elapsed time and manual steps.

A one-way data migration removes the old binary as a rollback path. Use
expand/contract: add the new shape, dual-write/backfill, switch reads, and drop
the old shape one release later.

## Pipeline design

```text
push/PR ──> lint ──> typecheck ──> unit ──> integration
tag ──> verify tag on main ──> build matrix ──> test artifacts
                                      │
                              sign + attest + SBOM
                                      │
                              stage ──> smoke ──> approve
                                      │
                              publish ──> monitor ──> rollback?
```

- **One build definition.** Local and CI invoke the same script or preset; a CI
  wrapper with different flags is an untested second build.
- **Least privilege.** Default read-only token; signing and publishing run in a
  protected environment with short-lived credentials.
- **Pin actions and images** by commit SHA, and review updates.
- **Cache is optional.** Every job must pass with an empty cache.
- **Artifacts are immutable.** Name by version, OS, arch, channel and commit;
  never overwrite a published artifact.

## Linux and Windows artifacts

| Artifact | Build host | Notes |
| --- | --- | --- |
| Linux ELF / `.deb` / `.rpm` | Linux | Use a container matching the oldest supported glibc |
| AppImage | Linux | Bundle dependencies; FUSE is a runtime requirement |
| Flatpak | Linux | Needs `flatpak-builder` and the SDK |
| Windows PE (MinGW) | Linux or Windows | ABI/runtime differ from MSVC; smoke-test under Wine |
| Windows PE/MSI (MSVC/WiX) | Windows | Needs Windows SDK and VS build tools |
| MSIX | Windows | `makeappx`/`signtool`; cannot be produced on Linux |
| .NET `win-x64` | Any | Framework-dependent publish; run on Windows or Wine |
| macOS `.app`/`.dmg` | macOS | Signing/notarisation require Apple tooling |

Test the **packaged** artifact: install, launch, exercise the changed path,
upgrade from the previous version, uninstall, and confirm no orphaned service or
undocumented data remains.

## Release gates

| Gate | Blocking evidence |
| --- | --- |
| Source identity | Tag exists on the protected branch; tree is clean |
| Build | Clean checkout builds with `--locked`/frozen lockfile |
| Tests | Unit, integration and the changed path pass |
| Reproducibility | Second build matches, or the deviation is explained |
| Security | Dependency audit, secret scan, SBOM generated |
| Signature | Artifact verifies with the published key |
| Install | Fresh-machine install and first launch succeed |
| Upgrade | N-1 to N preserves data and settings |
| Rollback | Documented and rehearsed for this release |
| Docs | Changelog, migration notes, support matrix updated |

A gate an administrator can bypass without an audit record is not a gate. Record
who approved and which hash they approved.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Release cannot be rebuilt | Build used `HEAD`, dirty tree or unpinned submodule | Check out the tag, pin submodules, record SHA |
| Two builds differ | Timestamps, paths or unordered output | `SOURCE_DATE_EPOCH`, path remap, sorted inputs |
| CI passes, clean checkout fails | Cache or undeclared generated file | Build with empty cache from a fresh clone |
| Cross-built binary crashes at start | Missing runtime DLL or wrong ABI | Ship the runtime or match the toolchain |
| Signed installer warns | Signature invalid after packaging or untrusted cert | Sign the final artifact, timestamp, reputable cert |
| Update loops | Lexical version comparison or same version in feed | Compare SemVer numerically; monotonic versions |
| Rollback corrupts data | Destructive migration in the same release | Expand/contract; keep one release compatible |
| Cache serves stale code | Key omitted compiler, flags or lockfile | Include every input; rotate cache version |

## Verification

```bash
# 1. Clean-tree build from the tag with pinned inputs
git status --porcelain
git checkout v2.4.1
cargo build --release --locked        # or cmake --preset release / dotnet publish
sha256sum dist/*

# 2. Reproducibility: second directory, same inputs
git worktree add /tmp/rebuild v2.4.1
(cd /tmp/rebuild && SOURCE_DATE_EPOCH="$(git log -1 --format=%ct)" ./scripts/build.sh)
diffoscope dist/app /tmp/rebuild/dist/app

# 3. Inspect what was produced
file dist/app dist/app.exe
objdump -p dist/app.exe | grep -E 'DLL Name|Subsystem'
dpkg-deb -c dist/app_2.4.1_amd64.deb | head
signtool verify /pa /v dist/app-2.4.1-x64.msix   # Windows host

# 4. Break one test, run the pipeline, confirm the release job does not start.
```

For a GUI or installer, add a fresh-VM install, launch, upgrade and uninstall.
For a server, deploy to staging, run a smoke request and a rollback. These
commands prove artifact identity and structure; they do not prove runtime
behaviour on a platform that was not executed.

## Sources

- Cargo workspaces: <https://doc.rust-lang.org/cargo/reference/workspaces.html>
- CMake presets: <https://cmake.org/cmake/help/latest/manual/cmake-presets.7.html>
- Bazel builds: <https://bazel.build/run/build>
- Reproducible Builds, `SOURCE_DATE_EPOCH`: <https://reproducible-builds.org/docs/source-date-epoch/>
- Authenticode and `signtool`: <https://learn.microsoft.com/windows/win32/seccrypto/signtool>
- Apple notarisation: <https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution>
- SLSA specification: <https://slsa.dev/spec/>

## Related

- `references/engineering/deployment/ci-cd-and-release.md` — provider pipelines and secret handling.
- `references/engineering/tooling/build-systems.md` — syntax and tradeoffs for each build system.
- `references/engineering/security/advanced-security.md` — supply-chain, signing and update threat models.
