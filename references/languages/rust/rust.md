---
title: "Rust: toolchain, Cargo, ownership and production builds"
topic: "languages/rust/rust"
scope: "How to set up, structure, build, test and ship Rust on Linux and Windows without fighting the language model"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://doc.rust-lang.org/book/
  - https://doc.rust-lang.org/reference/
  - https://doc.rust-lang.org/cargo/
  - https://doc.rust-lang.org/edition-guide/
  - https://rust-lang.github.io/rustup/
  - https://doc.rust-lang.org/rustc/platform-support.html
  - https://rust-lang.github.io/rust-clippy/
  - https://rust-analyzer.github.io/book/
  - https://doc.rust-lang.org/nomicon/
related:
  - references/languages/rust/rust-async-and-ffi.md
  - references/languages/rust/rust-gui.md
  - references/languages/cpp/cpp.md
  - references/engineering/testing/testing.md
---

# Rust

Rust is a compiled systems language with move semantics, no garbage collector
and a type system that enforces memory and thread safety in safe code. It is a
good fit for CLIs, services, systems daemons, embedded firmware, game engines,
native libraries and desktop applications; it is a poor fit when a deadline
depends on an ecosystem the language does not have yet, or when the team cannot
afford the learning curve in the schedule.

This page covers the durable mechanics and the build practices that decide
whether a Rust project stays maintainable: toolchain layout, Cargo structure,
ownership, trait design, error strategy, feature flags, cross-compilation and
verification. Async runtimes, FFI and GUI frameworks each have their own page.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Toolchain layout](#toolchain-layout)
- [Cargo projects and workspaces](#cargo-projects-and-workspaces)
- [Dependencies and the lockfile](#dependencies-and-the-lockfile)
- [The ownership model](#the-ownership-model)
- [Types, traits and dispatch](#types-traits-and-dispatch)
- [Error handling](#error-handling)
- [Modules, visibility and API stability](#modules-visibility-and-api-stability)
- [Macros](#macros)
- [Testing](#testing)
- [Linting, formatting and editor support](#linting-formatting-and-editor-support)
- [Build scripts and native dependencies](#build-scripts-and-native-dependencies)
- [Cross-compilation and platforms](#cross-compilation-and-platforms)
- [CLI, serialization and logging](#cli-serialization-and-logging)
- [Project layout](#project-layout)
- [Common mistakes](#common-mistakes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Starting a Rust project and choosing its workspace, feature and error layout.
- Explaining a borrow-checker or lifetime error instead of guessing at clones.
- Deciding between generics, trait objects and `impl Trait`.
- Making a release build that is small, reproducible and cross-compiled.
- Reviewing whether an `unsafe` block or a feature flag is sound.
- Read `references/languages/rust/rust-async-and-ffi.md` for Tokio, FFI, C++
  interop and profiling; `references/languages/rust/rust-gui.md` for GUI toolkits.

## Toolchain layout

`rustup` installs and switches toolchains. It is the supported path on every
platform and the only one that makes channels and targets manageable.

```bash
# Linux and macOS
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
# or, per distribution:
# Arch / CachyOS:   sudo pacman -S rustup && rustup default stable
# Debian / Ubuntu:  sudo apt install rustup && rustup default stable
# Fedora:           sudo dnf install rustup && rustup default stable
```

```powershell
# Windows (PowerShell). The installer can add the MSVC linker prerequisites.
winget install --id Rustlang.Rustup
rustup default stable-msvc
```

On Windows the default host triple ends in `-msvc`, which needs the Visual
Studio Build Tools with the "Desktop development with C++" workload (MSVC
linker plus Windows SDK). The `-gnu` toolchain uses MinGW instead and avoids the
MSVC installer, at the cost of a different ABI and some native libraries.

```bash
rustup show                       # active toolchain, host, installed targets
rustup toolchain list             # installed channels
rustup update                     # update all channels
rustup component add clippy rustfmt rust-analyzer
rustup target add x86_64-pc-windows-gnu x86_64-unknown-linux-musl
rustc --version --verbose
cargo --version
```

Pin the toolchain in the repository so CI and developers agree:

```toml
# rust-toolchain.toml
[toolchain]
channel = "1.100.1"
components = ["rustfmt", "clippy", "rust-analyzer"]
targets = ["x86_64-unknown-linux-gnu"]
profile = "minimal"
```

A pinned `channel` is a decision, not a default. Security patches then require
an explicit bump; automation should open that bump rather than silently tracking
`stable`. The alternative is `channel = "stable"` plus a CI job that tests the
newest stable weekly.

**Editions.** An edition changes default language behaviour without splitting
the ecosystem. Edition 2024 is stable since Rust 1.85 (February 2025); the
edition is set per crate in `Cargo.toml` and mixed editions link fine. Notable
edition-2024 changes: `unsafe extern` blocks, `#[unsafe(no_mangle)]`-style
attributes, `unsafe_op_in_unsafe_fn` warned by default, `static mut` references
denied, stricter `impl Trait` lifetime capture, and changed `if let` temporary
scopes. Migrate with `cargo fix --edition`, then set `edition = "2024"` and run
the full test suite; do not mix the migration with feature work.

**MSRV.** Declare `rust-version = "1.85"` (or the version you actually test).
Cargo's resolver v3, the edition-2024 default, prefers dependency versions
compatible with that MSRV. Without `rust-version`, a `cargo update` can pull a
dependency that requires a newer compiler and break downstream builds.

## Cargo projects and workspaces

```bash
cargo new --bin my-cli          # binary crate
cargo new --lib my-core         # library crate
cargo new --bin my-cli --vcs git
cargo add serde --features derive
cargo add --dev tempfile
cargo remove serde
```

A crate is the compilation unit; a package is what Cargo publishes; a workspace
is a set of packages sharing one lockfile and one `target/` directory.

```toml
# workspace root Cargo.toml
[workspace]
resolver = "3"
members = ["crates/core", "crates/cli", "crates/server"]

[workspace.package]
edition = "2024"
rust-version = "1.85"
license = "MIT OR Apache-2.0"
repository = "https://example.org/your/repo"

[workspace.dependencies]
serde = { version = "1", features = ["derive"] }
tokio = { version = "1", features = ["rt-multi-thread", "macros"] }
my-core = { path = "crates/core" }

[profile.release]
lto = "thin"
codegen-units = 1
strip = "symbols"
```

```toml
# crates/cli/Cargo.toml
[package]
name = "my-cli"
version = "0.1.0"
edition.workspace = true
rust-version.workspace = true
license.workspace = true

[dependencies]
my-core.workspace = true
serde.workspace = true
```

Workspace inheritance keeps versions in one place. It does not unify features
across packages beyond Cargo's normal feature unification, and it does not make
a workspace publishable as one artifact: every member is published separately.

Useful workspace commands:

```bash
cargo build --workspace --all-targets
cargo test --workspace --all-features
cargo clippy --workspace --all-targets -- -D warnings
cargo metadata --format-version 1 --no-deps
cargo tree -p my-cli --depth 2
```

## Dependencies and the lockfile

`Cargo.toml` declares compatible ranges; `Cargo.lock` records exact resolved
versions. Commit the lockfile for binaries and applications. For libraries,
the convention is to commit it too (CI reproduces your tested graph) while
publishing ignores it.

```bash
cargo tree -d                       # duplicate versions in the graph
cargo tree -e features -i serde     # who enables which serde features
cargo update -p serde --precise 1.0.219
cargo build --locked                # fail if the lockfile would change
cargo fetch --locked                # pre-populate the cache in CI
cargo vendor vendor/                # offline builds; writes config instructions
cargo publish --dry-run --locked
```

Rules that prevent dependency rot:

- Prefer the standard library and one well-maintained crate over five small
  ones. Every dependency is code you ship and must audit.
- Turn off default features deliberately: `default-features = false`, then add
  what you use. Default features are not guaranteed additive across versions.
- Never add a dependency for something the project already implements; check
  the existing tree first.
- Use `[patch.crates-io]` only temporarily and remove it before release; a
  forgotten patch silently ships an unreviewed fork.
- In CI use `--locked`. Without it, a fresh resolution can pass while the
  committed lockfile fails, or the reverse.

```toml
[patch.crates-io]
some-crate = { git = "https://example.org/fork/some-crate", rev = "3f2a1c9" }
```

A git dependency needs a `rev`, `tag` or `branch`. Pin `rev` for reproducibility;
a branch dependency makes builds time-dependent.

## The ownership model

Every value has one owner. Moving transfers ownership; borrowing lends access
without transferring. The compiler proves that references never outlive their
referent and that mutable access is exclusive. This is the mechanism behind
"fearless concurrency", and it is also the source of most early friction.

| Situation | What the compiler enforces | Practical consequence |
| --- | --- | --- |
| Pass by value | Ownership moves; the old binding is unusable | Clone only when the data is genuinely needed twice |
| `&T` shared borrow | Any number of readers, no writer | Fine to pass into pure functions |
| `&mut T` exclusive borrow | One writer, no readers | Split structs when two fields need mutation at once |
| Return a reference | It must borrow from an input or a `'static` value | Return owned data if it is computed locally |
| Spawn a thread | Captured data must be `Send` and `'static` | Use `Arc` for shared ownership, scoped threads for borrows |
| Store in a struct | Lifetimes infect the type | Prefer owned fields at API boundaries |

Lifetime elision covers the common cases: one input reference gives the output
that lifetime; `&self` methods give the output the lifetime of `self`. Write
explicit lifetimes only when the relationship is ambiguous, and name them for
the relationship (`'input`, `'conn`) rather than `'a`.

```rust
fn first_word(input: &str) -> &str {
    input.split_whitespace().next().unwrap_or("")
}

struct Parser<'a> {
    input: &'a str,
}

impl<'a> Parser<'a> {
    fn rest(&self) -> &'a str {
        self.input
    }
}
```

`'static` does not mean "lives forever" in the colloquial sense. It means the
reference is valid for the entire program: string literals, leaked allocations
and owned values stored behind `Box::leak`. A `T: 'static` bound on a generic
means the type contains no non-static borrows; it does not prevent passing an
owned `String`.

Interior mutability is the escape hatch when mutation is needed through a shared
reference. Choose the weakest tool that works:

| Type | Thread-safe | Cost | Use when |
| --- | --- | --- | --- |
| `Cell<T>` | No | Free | `Copy` values updated through `&self` |
| `RefCell<T>` | No | Runtime borrow flag, panics on conflict | Single-threaded graph or cache |
| `Mutex<T>` | Yes | Lock, poisoning | Shared mutable state across threads |
| `RwLock<T>` | Yes | Reader/writer lock | Read-heavy shared state |
| `Atomic*` | Yes | CPU atomics, ordering choices | Counters and flags |
| `OnceLock` / `LazyLock` | Yes | One-time init | Process-wide configuration |

A `RefCell` borrow that overlaps a mutable borrow panics at runtime, not at
compile time. That is a correctness risk, not a convenience: keep the borrow
scope as short as possible, and prefer returning cloned data over handing out
`Ref` values.

## Types, traits and dispatch

Rust's enums are sum types. Pattern matching is exhaustive, so adding a variant
forces every match to be revisited — a feature, unless the enum is public and
`#[non_exhaustive]`.

```rust
#[derive(Debug, Clone, PartialEq)]
pub enum JobState {
    Queued,
    Running { started_at: u64 },
    Done { exit_code: i32 },
    Failed { message: String },
}

pub fn is_terminal(state: &JobState) -> bool {
    matches!(state, JobState::Done { .. } | JobState::Failed { .. })
}
```

Traits describe shared behaviour. Generics are monomorphised: one copy of the
code per concrete type, faster at runtime, larger binary. Trait objects
(`dyn Trait`) use a vtable: one copy of the code, dynamic dispatch, and the
trait must be object-safe (no generic methods, no `Self`-returning methods
without `where Self: Sized`).

```rust
pub struct StoreError;

pub trait Store {
    fn get(&self, key: &str) -> Option<&[u8]>;
    fn put(&mut self, key: &str, value: &[u8]) -> Result<(), StoreError>;
}

pub struct Service<S: Store> {
    store: S,
}

pub struct DynService {
    store: Box<dyn Store>,
}

pub fn open<S: Store>(store: S) -> Service<S> {
    Service { store }
}

pub fn open_dyn(store: Box<dyn Store>) -> DynService {
    DynService { store }
}
```

`impl Trait` in argument position is shorthand for a generic parameter. In
return position it means "some concrete type implementing this trait", which is
useful for iterators and futures but cannot be named by the caller. Use
`Box<dyn Trait>` when the concrete type must be stored heterogeneously or named
in a public API.

Coherence rules decide which impls are legal: you may implement a foreign trait
for a local type, or a local trait for a foreign type, but not a foreign trait
for a foreign type. The orphan rule prevents conflicting impls across crates.
Newtype wrappers are the standard workaround.

```rust
pub struct Meters(pub f64);
impl std::fmt::Display for Meters {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{:.1} m", self.0)
    }
}
```

Design guidance that survives refactors:

- Accept the most general borrowed input (`&str`, `&[u8]`, `impl AsRef<Path>`),
  return owned or borrowed output that matches the caller's need.
- Do not put `Clone` on every struct by reflex; it hides ownership problems and
  can duplicate large buffers.
- Prefer small traits with one responsibility. A ten-method trait is hard to
  mock and hard to implement for a new backend.
- Use `#[non_exhaustive]` on public enums and structs that may grow. It forces
  downstream code to include a wildcard arm and prevents a breaking change.
- Sealed traits (`pub trait Foo: private::Sealed`) let you add methods without
  downstream implementors breaking.

## Error handling

Use `Result<T, E>` for expected failures: missing files, invalid input, network
errors, parse failures. Use `panic!` for bugs that should never happen in
correct code: index out of bounds, violated invariants, unreachable states. A
library must not panic on user input; a binary may abort on a corrupted
internal state, but should report it.

```rust
#[derive(Debug, thiserror::Error)]
pub enum ConfigError {
    #[error("cannot read {path}: {source}")]
    Read {
        path: std::path::PathBuf,
        #[source]
        source: std::io::Error,
    },
    #[error("invalid TOML in {path}")]
    Parse {
        path: std::path::PathBuf,
        #[source]
        source: toml::de::Error,
    },
    #[error("missing required key `{0}`")]
    MissingKey(&'static str),
}
```

Patterns that work:

- `thiserror` for library error enums: typed, matchable, no allocation unless
  the variant needs it.
- `anyhow` for application boundaries: adds context, erases types, prints a
  chain. Do not expose `anyhow::Error` in a library's public API; callers
  cannot match on it.
- `?` converts via `From`; implement `From` or use `#[from]`/`#[source]` rather
  than manual `map_err` everywhere.
- Preserve the cause. An error message that says "failed to start" without the
  underlying `io::Error` is a support ticket waiting to happen.
- `Box<dyn Error + Send + Sync + 'static>` is acceptable for prototypes and
  small binaries, but it removes the ability to match on failure kinds.

```rust
fn load(path: &std::path::Path) -> anyhow::Result<Config> {
    let text = std::fs::read_to_string(path)
        .with_context(|| format!("reading {}", path.display()))?;
    let config = toml::from_str(&text)
        .with_context(|| format!("parsing {}", path.display()))?;
    Ok(config)
}
```

`unwrap()` is a panic with a line number. It is acceptable in tests, examples
and cases where the invariant is proven two lines above; it is not acceptable in
a request handler that receives untrusted input. `expect("reason")` is better
than `unwrap()` because the reason survives in the panic message.

Do not use panics for control flow, and do not catch them to implement retries.
`catch_unwind` exists for FFI boundaries and test harnesses; it does not make a
panic safe, and `panic = "abort"` builds cannot catch at all.

## Modules, visibility and API stability

```text
src/
├── lib.rs            crate root, public API re-exports
├── config.rs         pub(crate) internals
├── store/
│   ├── mod.rs        module root
│   ├── memory.rs
│   └── sqlite.rs
└── bin/
    └── tool.rs       a second binary in the same package
```

Visibility is private by default. `pub` exposes to the world, `pub(crate)` to
the crate, `pub(super)` to the parent module and `pub(in path)` to a subtree.
Re-export the intended public surface from `lib.rs` so that internal module
moves do not break callers:

```rust
mod config;
mod store;

pub use config::{Config, ConfigError};
pub use store::{Store, StoreError};
```

Semver hazards in Rust that are easy to miss:

| Change | Breaking? | Why |
| --- | --- | --- |
| Add a variant to a public enum | Yes | Downstream exhaustive matches stop compiling |
| Add a required field to a public struct | Yes | Struct literals break |
| Add a method to a public trait | Yes | Downstream implementors break |
| Add a private field | Yes if the struct is constructible by literal | Use a constructor function |
| Change a public dependency's major version | Usually yes | The type appears in your API |
| Add a new public item | No | Additive |
| Add `#[non_exhaustive]` | Yes, once | Downstream matches must add a wildcard |

Run `cargo-semver-checks` against the published baseline before releasing a
library. It catches the mechanical cases; it cannot catch a semantic change in
what a method promises.

## Macros

Declarative macros match token trees and expand at compile time. They are
hygienic for local variables, which is why a macro can introduce a binding
without colliding with the caller's.

```rust
macro_rules! check_range {
    ($value:expr, $min:expr, $max:expr) => {{
        let value = $value;
        if value < $min || value > $max {
            return Err(format!("{value} outside {}..={}", $min, $max).into());
        }
        value
    }};
}
```

Procedural macros run as a separate crate and operate on token streams. Three
kinds: derive macros (`#[derive(MyTrait)]`), attribute macros (`#[my_attr]`) and
function-like macros (`my_macro!(...)`). They typically use `syn` to parse and
`quote` to emit. Costs: slower compiles, a second crate, and error messages that
are only as good as the spans you attach.

```rust
// In a proc-macro crate: Cargo.toml needs
// [lib] proc-macro = true
use proc_macro::TokenStream;

#[proc_macro_derive(Describe)]
pub fn describe(input: TokenStream) -> TokenStream {
    let ast = syn::parse_macro_input!(input as syn::DeriveInput);
    let name = &ast.ident;
    quote::quote! {
        impl Describe for #name {
            fn describe(&self) -> &'static str { stringify!(#name) }
        }
    }
    .into()
}
```

Use `cargo expand` to see what a macro produced. Debug macro problems by
expanding first and reading the generated code, not by guessing at the input.

## Testing

```rust
// src/lib.rs: unit tests see private items
#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_empty_input() {
        assert_eq!(parse("").unwrap().len(), 0);
    }

    #[test]
    #[should_panic(expected = "negative")]
    fn rejects_negative() {
        parse("-1").unwrap();
    }
}
```

```rust
// tests/cli.rs: integration tests use the crate as a dependency
use my_crate::parse;

#[test]
fn round_trips() {
    let parsed = parse("a=1").expect("valid input");
    assert_eq!(parsed.get("a"), Some(&"1".to_string()));
}
```

```rust
/// ```
/// assert_eq!(my_crate::add(2, 3), 5);
/// ```
pub fn add(a: i32, b: i32) -> i32 {
    a + b
}
```

- Unit tests live beside the code and can reach private items.
- Integration tests live in `tests/` and compile against the public API. They
  are the honest test of whether the crate is usable.
- Doc tests compile examples in documentation. They catch stale examples, and
  they are slow; mark network- or filesystem-dependent examples `no_run`.
- Property tests (`proptest`, `quickcheck`) find edge cases that example tests
  miss. Use them for parsers, encoders and state machines.
- `cargo nextest run` is faster and gives per-test isolation; `cargo test` stays
  the compatibility baseline.
- Tests that bind ports or touch the real clock are flaky in CI. Inject a
  clock, a temp directory and a listener, or mark them ignored.

```bash
cargo test --workspace --all-features
cargo test --doc
cargo test -- --nocapture --test-threads=1
cargo nextest run --workspace --all-features
```

## Linting, formatting and editor support

```bash
cargo fmt --all -- --check
cargo fmt --all
cargo clippy --workspace --all-targets --all-features -- -D warnings
cargo clippy --fix --allow-dirty --allow-staged
cargo doc --workspace --no-deps --open
rust-analyzer --version
```

`clippy.toml` and `rustfmt.toml` are per-workspace policy. Keep both in version
control. `cargo fmt --check` in CI prevents formatting arguments; `-D warnings`
in CI makes new lints visible, but pin the toolchain or a new Clippy release
will fail an unchanged branch. That is why the toolchain is pinned above.

`rust-analyzer` is the language server; it powers completion, inlay hints,
go-to-definition, rename and diagnostics in VS Code, Neovim, Zed and others.
`rustup component add rust-analyzer` installs a matching binary. If the editor
reports a version mismatch, point the extension at the rustup-managed binary
rather than mixing distribution packages.

## Build scripts and native dependencies

`build.rs` runs on the build host before the crate compiles. It is for code
generation, locating native libraries and emitting link directives — not for
network access or heavy work on every build.

```rust
// build.rs: compile a small C shim and link it into the crate
fn main() {
    println!("cargo:rerun-if-changed=src/native/shim.c");
    println!("cargo:rerun-if-changed=src/native/shim.h");

    cc::Build::new()
        .file("src/native/shim.c")
        .include("src/native")
        .warnings(true)
        .compile("shim");
}
```

For protobuf or other code generation, the generator crate exposes its own
builder (`prost_build`, `tonic_build`, `bindgen`, and so on); use the method
that matches the installed version rather than copying a call from an older
tutorial.

Linking a system library:

```rust
// build.rs
fn main() {
    pkg_config::Config::new()
        .atleast_version("2.0")
        .probe("libfoo")
        .expect("libfoo >= 2.0 is required");
}
```

Build scripts make builds environment-dependent. Record the native prerequisite
in the README and in CI: `libfoo-dev`/`libfoo-devel`/`libfoo` depending on the
distribution, and the equivalent vcpkg or MSYS2 package on Windows. Prefer
pure-Rust dependencies for portability; use `pkg-config` and `cc` when you must
bind a system library.

## Cross-compilation and platforms

Rust cross-compiles well when the target's linker and C library are available.
The Rust target triple names the CPU, vendor, OS and ABI.

```bash
# List installed and available targets
rustup target list --installed
rustup target list | grep windows
rustup target add x86_64-pc-windows-gnu
cargo build --release --target x86_64-pc-windows-gnu
```

| Host → target | Requirement |
| --- | --- |
| Linux → Linux GNU | Normal toolchain; glibc version on the build host must not exceed the target's |
| Linux → Linux musl | `rustup target add x86_64-unknown-linux-musl`; static binary, good for containers |
| Linux → Windows GNU | `mingw-w64` cross compiler; set the linker in `.cargo/config.toml` |
| Linux → Windows MSVC | Not officially supported; `cargo-xwin` provides the MSVC libraries and linker |
| Windows → Linux | Cross linker plus a sysroot; often easier in WSL or a container |
| Any → macOS | Requires the Apple SDK; build on macOS CI runners |
| Linux → ARM embedded | `rustup target add thumbv7em-none-eabihf`, plus a linker and probe tooling |

```toml
# .cargo/config.toml
[target.x86_64-pc-windows-gnu]
linker = "x86_64-w64-mingw32-gcc"
ar = "x86_64-w64-mingw32-ar"

[target.x86_64-unknown-linux-musl]
# Only needed when C code is linked and the bundled linker cannot resolve it.
linker = "musl-gcc"
```

Windows specifics:

- `x86_64-pc-windows-msvc` is the production default: best native-library
  compatibility, PDB debug information, and the Windows SDK.
- `target-feature=+crt-static` links the C runtime statically. This avoids a
  Visual C++ redistributable dependency but increases binary size and can break
  libraries that assume a shared CRT.
- Console vs GUI subsystem: a GUI app should use
  `#![windows_subsystem = "windows"]` so no console window flashes; keep a
  separate console build for diagnostics.
- Authenticode signing happens after the build, on the final `.exe`; see
  `references/platforms/windows/packaging-distribution.md`.

Linux specifics:

- glibc symbols are versioned. A binary built on a new distribution may fail on
  an older one with `GLIBC_2.xx not found`. Build release artifacts in a
  container matching the oldest supported distribution, or use musl.
- `LD_LIBRARY_PATH`/`rpath` matter for `cdylib` plugins; prefer resolving
  plugins relative to the executable or through the system loader.
- Wayland vs X11 matters for GUI code only; see `references/languages/rust/rust-gui.md`.

## CLI, serialization and logging

`clap`'s derive API keeps argument definitions next to the struct that uses
them:

```rust
use clap::Parser;

#[derive(Parser, Debug)]
#[command(version, about = "Count lines in files")]
struct Cli {
    /// Files to read; stdin when omitted
    files: Vec<std::path::PathBuf>,

    /// Print only the total
    #[arg(short, long)]
    total: bool,
}

fn main() -> anyhow::Result<()> {
    let cli = Cli::parse();
    let mut total = 0usize;
    for path in &cli.files {
        let text = std::fs::read_to_string(path)?;
        total += text.lines().count();
    }
    println!("{total}");
    Ok(())
}
```

`serde` is the serialization boundary. Derive it on plain data types, not on
types with invariants that the deserializer can violate; validate after
deserialization or use `#[serde(try_from = "...")]`.

```rust
#[derive(Debug, serde::Serialize, serde::Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct Config {
    pub listen_addr: String,
    #[serde(default = "default_workers")]
    pub workers: usize,
}
```

For logs and traces, use `tracing` with `tracing-subscriber`. It supports
structured fields and spans, and it composes with async runtimes. `log` plus
`env_logger` is fine for a small CLI. Never log secrets, tokens, full request
bodies or personal data; redact at the event site, not in a downstream filter.

## Project layout

A layout that scales from a CLI to a workspace without moving everything:

```text
my-project/
├── Cargo.toml                 workspace root
├── Cargo.lock
├── rust-toolchain.toml
├── .cargo/config.toml         linker and target settings
├── crates/
│   ├── core/                  library: domain logic, no I/O
│   │   ├── Cargo.toml
│   │   └── src/lib.rs
│   ├── io/                    adapters: files, HTTP, database
│   │   ├── Cargo.toml
│   │   └── src/lib.rs
│   └── cli/                   binary: argument parsing + wiring
│       ├── Cargo.toml
│       └── src/main.rs
├── tests/                     workspace-level integration tests
├── benches/                   criterion benchmarks
└── docs/                      design notes and ADRs
```

Keep the domain crate free of platform and I/O dependencies. It makes the core
testable without a database, and it keeps the platform-specific code in one
place when the project ports to Windows or macOS.

## Common mistakes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Borrow checker rejects two field mutations | Borrowing the whole struct twice | Split the borrow (`let (a, b) = (&mut s.a, &mut s.b)`), or restructure |
| `cannot move out of borrowed content` | Trying to return owned data from a reference | Clone deliberately, or change the API to take ownership |
| Lifetime error on a self-referential struct | A struct holding a reference to its own field | Use an owning type (`String`, `Vec`), `Pin`, or an arena |
| `Rc` is not `Send` | Shared ownership is thread-local | `Arc` for threads; `Rc` only for single-threaded graphs |
| Runtime `already borrowed: BorrowMutError` | Overlapping `RefCell` borrows | Shorten the borrow scope; return owned data |
| Async task hangs under load | Blocking call inside async | `spawn_blocking`, or a dedicated thread pool |
| Binary is huge | Debug info, unstripped release, monomorphisation | `strip`, LTO, `opt-level`, `cargo bloat` to find the cause |
| CI passes, release fails | CI resolved a different lockfile | `cargo build --locked`; commit `Cargo.lock` |
| New compiler breaks the build | Unpinned toolchain or MSRV | Pin `rust-toolchain.toml`, set `rust-version` |
| Dependency update breaks downstream | Semver-incompatible public API | `cargo-semver-checks` before publishing |
| Linker error on a fresh Windows machine | MSVC build tools or Windows SDK missing | Install the C++ workload; `rustup show` to confirm host |

## Verification

```bash
rustc --version --verbose                  # confirm the pinned toolchain
cargo fmt --all -- --check                 # formatting
cargo clippy --workspace --all-targets --all-features -- -D warnings
cargo test --workspace --all-features      # unit, integration, doc tests
cargo build --release --locked             # reproducible release build
cargo tree -d                              # no unexpected duplicate majors
cargo audit                                # known advisories (install cargo-audit)
```

For a binary, also run it:

```bash
./target/release/my-cli --help
./target/release/my-cli --version
ldd ./target/release/my-cli                # Linux: dynamic dependencies
objdump -p ./target/release/my-cli | grep DLL   # MinGW builds
```

On Windows, check the produced `.exe` starts from a clean machine or VM without
the Rust toolchain installed; that is the only proof that the runtime
dependencies are satisfied. On Linux, run the artifact in the oldest supported
container image.

The ownership, enum/trait and macro snippets on this page were compiled and run
with `rustc 1.100.0` under edition 2024 in a scratch directory. The Cargo,
cross-compilation and packaging commands were not executed against a real
project for this page.

## Sources

- The Rust Programming Language: <https://doc.rust-lang.org/book/>
- The Rust Reference: <https://doc.rust-lang.org/reference/>
- The Cargo Book: <https://doc.rust-lang.org/cargo/>
- The rustup book: <https://rust-lang.github.io/rustup/>
- The Edition Guide: <https://doc.rust-lang.org/edition-guide/>
- Platform support: <https://doc.rust-lang.org/rustc/platform-support.html>
- The Rustonomicon (unsafe): <https://doc.rust-lang.org/nomicon/>
- Clippy documentation: <https://rust-lang.github.io/rust-clippy/>
- rust-analyzer book: <https://rust-analyzer.github.io/book/>

Rust 1.100.1 was the current stable release on 2026-11-27; edition 2024 has
been stable since Rust 1.85 (February 2025). Re-check with `rustc --version`.

## Related

- `references/languages/rust/rust-async-and-ffi.md` — Tokio, channels, FFI, C++
  interop, profiling and fuzzing.
- `references/languages/rust/rust-gui.md` — GTK4, Iced, egui, Slint, Tauri and the
  trade-offs between them.
- `references/languages/cpp/cpp.md` — the ABI and build model on the other side of
  a C++ interop boundary.
- `references/engineering/testing/testing.md` — test strategy beyond a single crate.
