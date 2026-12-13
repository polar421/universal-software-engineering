---
title: "Advanced Rust: ownership, runtimes, unsafe and production engineering"
topic: "languages/rust/advanced-rust"
scope: "How Rust behaves in complex applications: advanced lifetimes and traits, async runtime internals, atomics and unsafe, FFI and plugin ABIs, and measured performance"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://doc.rust-lang.org/nomicon/
  - https://doc.rust-lang.org/reference/
  - https://doc.rust-lang.org/std/pin/
  - https://docs.rs/tokio/latest/tokio/runtime/
  - https://doc.rust-lang.org/cargo/reference/build-scripts.html
  - https://github.com/dtolnay/cxx
  - https://github.com/rust-lang/miri
related:
  - references/languages/cpp/advanced-c-cpp.md
  - references/languages/families/advanced-multi-language.md
  - references/languages/rust/rust.md
  - references/engineering/performance/performance.md
---

# Advanced Rust

The compiler proves memory and thread safety, not design. Production bugs sit
where the type system stops: a future cancelled mid-protocol, a wrong safety
comment, an FFI double free, a plugin ABI broken by a compiler upgrade. This
page covers those boundaries at Level 4.

**Coverage:** Level 4 (specialist mastery). `languages/rust.md` and
`languages/rust-async-and-ffi.md` cover the toolchain, basics and FFI survey;
read them first.

## Contents

- [Ownership, lifetimes and traits](#ownership-at-application-scale)
- [Macros and async internals](#macros-generics-and-code-generation)
- [Cancellation, atomics and unsafe](#cancellation-and-backpressure)
- [FFI, performance and platforms](#ffi-crate-types-and-plugins)
- [Failure modes and verification](#failure-modes)

## When to use this page

- A lifetime or borrow error survives the obvious fixes.
- Designing a public API, plugin ABI or cross-language boundary.
- An async service hangs, leaks, or drops work at shutdown.
- Choosing between `Mutex`, channels, atomics and lock-free structures.
- Reviewing `unsafe`, FFI or a procedural macro.

## Ownership at application scale

The hard cases are orchestration points: one object owns a buffer, another reads
it, a third mutates a field, and a callback wants both. Fix the structure.

| Symptom | Structural fix |
| --- | --- |
| Two methods need `&mut self` | Split the struct; operate on the owning field |
| Callback needs caller-owned data | Narrower borrow, or move an `Arc` clone in |
| Graph needs parent/child pointers | Indices into a `Vec<Node>` arena |
| Shared config across tasks | `Arc<Config>`; replace the `Arc` to update |
| Cache mutates behind `&self` | Lock the cache, not the service |
| Future must own its input | Take `T` by value; borrow only in sync calls |

Disjoint field borrows work inside one function. Through two methods the same
code fails because each borrows all of `self`: split the type, use
`std::mem::take`, or `split_at_mut` to give two workers one buffer.

Interior mutability is an escape hatch. Choose the weakest tool:

| Type | Thread-safe | Cost | Use when | Avoid when |
| --- | --- | --- | --- | --- |
| `RefCell<T>` | No | Flag; panics on overlap | Single-threaded graph/cache | A `Ref` outlives the scope |
| `Mutex<T>` | Yes | Blocking lock | Shared mutable state | Held across `.await` |
| `RwLock<T>` | Yes | Reader/writer | Read-heavy state | Writers are frequent |
| `Atomic*` | Yes | CPU atomics | Counters, flags | Invariant spans two words |

`Rc<RefCell<T>>` hides ownership: cycles leak, and overlapping borrows panic
with no compiler warning. Use arena indices for graphs.

## Lifetimes, variance and GATs

Elision covers one input reference or `&self`. Beyond that, name the
relationship (`'input`, `'conn`), not the letter. **Variance** decides when a
longer lifetime may be used where a shorter one is expected.

| Type | Variance | Consequence |
| --- | --- | --- |
| `&'a T` | Covariant in `'a`, `T` | A longer borrow can shorten |
| `&'a mut T` | Covariant in `'a`, invariant in `T` | Cannot substitute a shorter inner lifetime |
| `Cell<T>`, `RefCell<T>` | Invariant in `T` | Stops a short reference entering a long-lived cell |

Invariance prevents a use-after-free; never `transmute` around it.
**Higher-ranked trait bounds** (`F: for<'a> FnMut(&'a str) -> String`) express
"for every lifetime", which is what a borrowing callback or an async trait
method needs. Without `for<'a>`, the closure is tied to one inferred lifetime
and rejects items borrowed for different durations.

**Generic associated types** let an associated type depend on a lifetime, stable
since Rust 1.65. They model guards and borrowed views without boxing:

```rust
trait Store {
    type Guard<'a> where Self: 'a;
    fn guard(&self) -> Self::Guard<'_>;
}

struct Memory(std::sync::Mutex<u32>);
impl Store for Memory {
    type Guard<'a> = std::sync::MutexGuard<'a, u32>;
    fn guard(&self) -> Self::Guard<'_> { self.0.lock().expect("not poisoned") }
}
```

Use GATs for zero-cost borrowing abstractions; they make a trait harder to
implement, so not for every associated type.

## Trait design and dispatch

A trait is either a bound (static dispatch, one impl per type) or an interface
(dynamic dispatch, heterogeneous impls).

| Need | Prefer | Why |
| --- | --- | --- |
| Specialisation, inlining | `T: Trait` | Monomorphised, no vtable |
| Heterogeneous collection/plugin | `Box<dyn Trait>` | One code path, vtable |
| Unnameable iterator/future | `impl Trait` | Concrete type hidden |
| Public API that may grow | Concrete types + small traits | Fewer breaking changes |

Associated types make a trait about one output (`Iterator<Item = T>`); generic
parameters make it about one input (`From<T>`). Object safety is mechanical: no
generic methods, no `Self` by value, no associated constants, and every
associated type named in the `dyn` type. `where Self: Sized` removes a method
from the vtable. Sealed traits (`pub trait Backend: private::Sealed`) allow new methods without
downstream impls. Extension traits add methods to foreign types because the
trait is local. Keep blanket impls (`impl<T: Display> MyTrait for T`) narrow:
they are permanent, and a later conflicting impl is a breaking change.

## Macros, generics and code generation

Declarative macros match token trees. They are hygienic for local variables but
not types or paths, so exported macros use `$crate`. Fragment specifiers are
`expr`, `ty`, `ident`, `tt`, `item`, `stmt`, `block`, `literal`, `meta`, `vis`,
`lifetime`, `pat` and `path`. Prefer the narrowest that parses; reach for `tt`
only when the grammar rejects the specific form.

Procedural macros are host crates loaded by the compiler: derive, attribute and
function-like. Parse with `syn`, emit with `quote`, attach spans to errors.

```rust
use proc_macro::TokenStream;
use quote::quote;
use syn::{parse_macro_input, DeriveInput};

#[proc_macro_derive(Describe)]
pub fn describe(input: TokenStream) -> TokenStream {
    let ast = parse_macro_input!(input as DeriveInput);
    let name = &ast.ident;
    quote! {
        impl Describe for #name {
            fn describe(&self) -> &'static str { stringify!(#name) }
        }
    }.into()
}
```

Return `syn::Error::new_spanned(...).to_compile_error()` instead of panicking.
Put logic in a function over `proc_macro2::TokenStream` so it is unit-testable;
use `trybuild` for compile-fail tests; measure cost with `cargo build --timings`.

Generics are monomorphised: faster code, larger binary, longer compiles. Trait
objects compile once and dispatch through a vtable. Reduce bloat deliberately:
move the non-generic part into a private `fn inner(&dyn Trait)`, prefer an enum
for a closed small set, and check with `cargo bloat --release --crates`.
`#[inline]` is a hint; cross-crate inlining needs a generic, `#[inline]` or LTO.

## Async internals

```rust
pub trait Future {
    type Output;
    fn poll(self: Pin<&mut Self>, cx: &mut Context<'_>) -> Poll<Self::Output>;
}
```

`Pending` means the future registered the `Waker` and must be polled when the
resource is ready; `Ready` ends it. An executor polls runnable tasks; a reactor
turns readiness into wakeups. `poll` must not block, dropping a future cancels
it at the last await point, and a future does nothing until polled. `std` has no
executor.

| Workload | Runtime choice |
| --- | --- |
| Many connections, little CPU | Multi-threaded async (Tokio) |
| CPU-bound | Threads or `rayon`; async only at the edges |
| Blocking filesystem/legacy C | Bounded blocking pool |
| `!Send` UI state | Current-thread runtime + `LocalSet` |

Tokio's multi-threaded runtime is a concrete model; verify against the version
in `Cargo.lock`. Workers poll tasks from per-worker deques with a LIFO slot for
locality; idle workers steal (work stealing); outside spawns enter a global queue; a
reactor (`epoll`/`kqueue`/IOCP) reports readiness; a timer wheel schedules
sleeps; `spawn_blocking` uses a separate pool (default maximum 512); a co-op
budget forces a yield after sustained work. Blocking a worker delays readiness
for every task on it, and a tight loop over ready work still monopolises until
it yields.

Long loops should `yield_now().await` or move to a blocking pool. `spawn`
requires `Send + 'static`; a borrowed future needs `spawn_local`. "Future cannot
be sent between threads safely" is a design signal, not a reason for
`unsafe impl Send`.

A self-referential future holds a reference to its own fields across an await;
it is `!Unpin`, because moving it would invalidate that reference. `Pin<&mut T>`
fixes the address. `Countdown` is
`Unpin` because every field is, so `Pin<&mut Self>` dereferences safely:

```rust
use std::future::Future;
use std::pin::Pin;
use std::task::{Context, Poll};

struct Countdown(u8);
impl Future for Countdown {
    type Output = u8;
    fn poll(mut self: Pin<&mut Self>, _cx: &mut Context<'_>) -> Poll<u8> {
        if self.0 == 0 { Poll::Ready(0) } else { self.0 -= 1; Poll::Pending }
    }
}
```

Never move out of `Pin<&mut T>` unless `T: Unpin`; never `mem::swap`,
`mem::replace` or `ptr::read` a pinned field. Do not project pinned fields by
hand: `pin-project-lite` and `pin-project` encode the safety conditions.
`Box::pin` is the normal escape hatch for recursion and trait objects.

## Cancellation and backpressure

Cancellation safety belongs to the operation, not the syntax. An operation is
cancel-safe if dropping its future leaves the system consistent.

| Operation | Cancel-safe | Consequence |
| --- | --- | --- |
| `sleep`, `mpsc::recv`, `mpsc::send` | Yes | No value lost or sent |
| `AsyncReadExt::read` | Yes | Data consumed only on `Ready` |
| `write_all` | No | Partial write may have occurred |
| Custom multi-step protocol | Usually no | Persist state or make it idempotent |

`tokio::select!` polls in random order; add `biased;` only for a documented
priority. The classic bug is a `select!` around a non-cancel-safe write: the
timeout wins, the future is dropped mid-buffer, and the peer sees a truncated
frame. Write the whole frame in a spawned task, use a framed codec that buffers,
or track the offset in state that outlives the future. Shutdown is its own
protocol: stop accepting, signal, wait with a deadline, then abort.

Bounded channels propagate load; unbounded ones turn overload into memory growth
and latency. A dropped message without a metric is an outage nobody can see.
`watch` keeps the latest value, `broadcast` lets receivers lag, `oneshot` is
request/response. CPU-bound work belongs on `rayon`, a dedicated pool, or
`spawn_blocking`; blocking I/O remains blocking inside an `async fn`.

## Atomics and memory ordering

An atomic operation is indivisible; an ordering says what else becomes visible.
Wrong ordering passes on x86 and fails on ARM, or only under optimisation.

| Ordering | Guarantee | Correct use | Wrong use |
| --- | --- | --- | --- |
| `Relaxed` | Atomicity only | Counters, `Arc` clone count | Publishing data |
| `Acquire` (load/RMW) | Later ops cannot move before | Lock acquire, reading a flag | Releasing a lock |
| `Release` (store/RMW) | Earlier ops cannot move after | Lock release, setting a flag | Acquiring data |
| `AcqRel` (RMW) | Both | Compare-exchange that reads and publishes | Plain load/store |
| `SeqCst` | One total order | When the proof is too subtle | Hot paths needing only Acquire/Release |

```rust
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};

static READY: AtomicBool = AtomicBool::new(false);
static DATA: AtomicU64 = AtomicU64::new(0);

fn publish(value: u64) {
    DATA.store(value, Ordering::Relaxed);
    READY.store(true, Ordering::Release);
}

fn consume() -> u64 {
    while !READY.load(Ordering::Acquire) { std::hint::spin_loop(); }
    DATA.load(Ordering::Relaxed)
}
```

Two `Relaxed` operations have no happens-before relationship. `AtomicU64` is not
lock-free on every 32-bit target: gate with `#[cfg(target_has_atomic = "64")]`
or use a `Mutex`. `compare_exchange_weak` can fail spuriously and belongs in a
loop.

Lock-free code is a performance technique, not a correctness technique. Check
that the lock is contended, that the critical section cannot be shortened or
sharded, and that `crossbeam-queue`, `crossbeam-epoch` or `arc-swap` does not
already implement the algorithm. The hazards are ABA (tag the pointer), memory
reclamation (epochs or hazard pointers are mandatory), progress (retry loops
starve) and false sharing (pad and measure). `loom` explores interleavings of a
small model and finds bugs a stress test misses; run it on the primitive.

## Unsafe Rust and soundness

`unsafe` unlocks raw-pointer dereference, unsafe calls, mutable statics, unsafe
trait impls and union fields. The safety contract is the obligation to uphold
what the compiler normally enforces.

Review every block for validity (non-null, aligned, allocated, initialized),
aliasing (no overlapping `&mut`; no `&` during mutation), lifetime, thread
safety, panic safety and initialization/drop obligations. `unsafe impl Sync`
needs a written argument, not a comment saying "safe".

For example, fill a `[MaybeUninit<u8>; N]` slot by slot and call
`assume_init` only after the final write; never assume a partially written
array.

Avoid `transmute` unless the layouts are proven identical; `from_ne_bytes`,
`cast` and `copy_nonoverlapping` cover most legitimate uses with clearer
invariants. `unsafe_op_in_unsafe_fn` is warn-by-default in edition 2024, so an
`unsafe fn` needs an explicit `unsafe {}` block with its own comment.

Miri interprets the Rust abstract machine and catches most UB in unsafe code:
out-of-bounds access, uninitialized reads and some aliasing violations. It is
slow, needs nightly, and is not a proof. Run it on unit tests and FFI shims, not
a production workload. A clean run is evidence for the paths executed.

## FFI, crate types and plugins

The C ABI is the stable boundary. Rust's ABI, trait objects, `String`, `Vec` and
data-carrying enums must not appear in a public C header.

| Decision | Rule |
| --- | --- |
| Types | `#[repr(C)]` structs, fixed-width integers, opaque pointers |
| Ownership | The side that allocates frees, or a paired `*_free` |
| Strings | `CStr`/`CString` at the boundary, never `String` by value |
| Errors | Status code plus out-parameter, or a documented null |
| Panics | Catch at the boundary; unwinding across a non-unwinding ABI aborts |
| Callbacks | `extern "C"` function pointer plus `void *user_data` |

```rust
#[repr(C)]
pub struct EngineConfig { pub retries: u32, pub timeout_ms: u64 }

pub struct Engine { retries: u32, timeout_ms: u64 }

#[unsafe(no_mangle)]
pub extern "C" fn engine_new(config: *const EngineConfig) -> *mut Engine {
    if config.is_null() { return std::ptr::null_mut(); }
    // SAFETY: caller guarantees a valid pointer for the duration of the call.
    let config = unsafe { &*config };
    Box::into_raw(Box::new(Engine { retries: config.retries, timeout_ms: config.timeout_ms }))
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn engine_free(engine: *mut Engine) {
    if !engine.is_null() {
        // SAFETY: pointer came from engine_new and is freed exactly once.
        drop(unsafe { Box::from_raw(engine) });
    }
}
```

Edition 2024 requires `#[unsafe(no_mangle)]` and `unsafe extern "C"` where the
body assumes a contract. `extern "C"` must not unwind: catch inside the shim and
return an error code. `extern "C-unwind"` is only for a boundary where both
sides agreed to unwind. `cbindgen` generates the header; keep it in version
control and diff it in CI. `bindgen` generates Rust in `build.rs`; pin both the
header and the bindgen version because layouts change with both. `cxx` defines a
C++ bridge with ownership and `Result` mapping, but still needs a matching cxx
version. Export only documented symbols; a linker version script or the
platform's symbol visibility controls hide the rest. C++ mangling, exceptions and
templates are not ABI-stable: prefer a C shim, `cxx`, or a process boundary.

| Crate type | Output | Stable ABI | Use |
| --- | --- | --- | --- |
| `rlib` | Rust library | No | Normal dependency |
| `dylib` | Rust dynamic library | No | Same compiler only |
| `staticlib` | Static archive | At the C boundary | Embedding Rust in C/C++ |
| `cdylib` | Dynamic library | At the C boundary | Python/Node extension, plugins |

A Rust `dylib` is not a plugin ABI: it depends on the exact compiler, the
standard library and the caller's instantiations. Plugins that survive an
upgrade need a versioned C ABI, WASM, or a process protocol. The vtable carries
`abi_version`, `create` and `destroy` function pointers over
`*mut std::ffi::c_void`; check the version before the first call and never expose
Rust types through it. `build.rs` is for build-time facts: emit
`rerun-if-changed` for every input, never use the network, write to `OUT_DIR`,
declare environment reads.

## Performance and memory

Measure first: establish a workload and baseline on the same machine, profile,
change one thing, re-run. Report p50/p99 or throughput, never one number.

```bash
cargo build --release
perf record -g --call-graph dwarf ./target/release/app --workload bench
perf report --stdio | head -40   # or: cargo flamegraph --bin app
cargo bench --bench parse
```

`criterion` needs `black_box` so the optimiser cannot delete the work.
Allocation often matters more than time: use DHAT or `heaptrack`, and check
blocking with `tokio-console`. `lto = "fat"` and `codegen-units = 1` improve
runtime at link cost; `target-cpu=native` may not run elsewhere; `panic =
"abort"` breaks `catch_unwind`, so not in a library or an FFI shim.

For memory, reserve capacity, box slices (`Box<[T]>`, `Arc<[T]>`), use
`SmallVec` for usually-small collections, `Cow` for borrowed strings, and an
arena (`bumpalo`, `typed-arena`) for many short-lived objects with bulk free.
The usual wins, in order: remove `clone()` in loops, avoid `format!` on hot
paths, take `&str`/`&[u8]`, reserve capacity, use a sorted `Vec` for small maps,
reduce allocator traffic. Algorithmic changes beat micro-optimisation.

## Cross-platform builds

Put platform differences behind one module; do not scatter `cfg!` branches.
`#[cfg]` removes code from targets that cannot compile it; `cfg!` is a runtime
constant. On Linux, config is `$XDG_CONFIG_HOME` or `~/.config`; on Windows it
is `%APPDATA%`. Test the module on each target: a cross-compiled binary is not a
runtime test. The traps are path separators, drive letters, case-insensitive
filesystems, newlines, non-UTF-8 `OsStr`, locking, signals and library search
paths. This host has no `rustup` Windows target, so `cargo build --target`
needs that standard library and a MinGW linker first.

## Errors, panics and observability

Use `thiserror` for matchable library errors and `anyhow` at `main`, jobs and
handlers. Never return `anyhow::Error` from a public library API. Do not log and
return the same error; log once at the boundary that decides the response.
Panics are for broken invariants. `panic = "abort"` is valid for a binary that
cannot recover, but it changes FFI and test behaviour; record the decision.
Install a panic hook that captures payload and location.

`tracing` spans carry context across tasks. Instrument task boundaries, not
every helper; record identifiers as fields so logs are filterable. Never log
secrets, tokens or full request bodies.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Future is not `Send` | `Rc` or borrowed data crosses an await | Move owned data, `Arc`, or `spawn_local` |
| Executor stalls | Blocking call inside `poll` | `spawn_blocking` or dedicated thread |
| Request hangs after timeout | Cancellation dropped a non-cancel-safe write | Persist offset or make idempotent |
| Crash on ARM, fine on x86 | Wrong atomic ordering | Acquire/Release; test with Loom |
| Double free at FFI | Both sides free the allocation | One owner and a paired free |
| Plugin crashes after compiler upgrade | Rust `dylib` as plugin ABI | Versioned C ABI, WASM, process |
| Memory grows without bound | Unbounded channel or cache | Bound, backpressure, eviction |
| CI differs from local | Undeclared build input or floating dependency | `rerun-if-changed`, lockfile, `--locked` |

## Verification

```bash
cargo test --workspace --all-targets --all-features
cargo clippy --workspace --all-targets --all-features -- -D warnings
cargo fmt --all -- --check
cargo tree -d
cargo build --release --locked
cargo bench
cargo bloat --release --crates
cargo expand path::to::item
cargo +nightly miri test
cargo deny check
```

The last five require `cargo-bloat`, `cargo-expand`, Miri on nightly and
`cargo-deny`; a missing tool is a skipped check, not a pass. For concurrency add
a Loom model test; for FFI a C/C++ harness under ASan/UBSan; for performance a
recorded baseline, host, profile and variance.

## Sources and related

- `std::pin`, Tokio, Cargo scripts, `cxx`, Miri: https://doc.rust-lang.org/nomicon/ (all in frontmatter).
- Toolchain, Cargo and ownership basics: `references/languages/rust/rust.md`
- Tokio/FFI survey and audits: `references/languages/rust/rust-async-and-ffi.md`
- C ABI, PyO3, UniFFI, JNI and WASM: `references/languages/families/advanced-multi-language.md`
