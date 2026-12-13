---
title: "Advanced debugging: complex failures, root cause and proof"
topic: "engineering/debugging/advanced-debugging"
scope: "How to investigate races, memory corruption, deadlocks, ABI and dependency failures, rendering and platform bugs, and prove the fix addresses the cause"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://sourceware.org/gdb/documentation/
  - https://rr-project.org/
  - https://github.com/google/sanitizers/wiki
  - https://valgrind.org/docs/manual/manual.html
  - https://learn.microsoft.com/en-us/windows-hardware/drivers/debugger/
  - https://www.kernel.org/doc/html/latest/admin-guide/coredump.html
  - https://opentelemetry.io/docs/concepts/signals/traces/
  - https://git-scm.com/docs/git-bisect
related:
  - references/engineering/debugging/debugging.md
  - references/engineering/performance/advanced-performance.md
  - references/languages/families/advanced-multi-language.md
  - references/engineering/deployment/advanced-build-release.md
---

# Advanced debugging

Complex defects rarely fail where they are caused. A corrupted heap block
crashes in an unrelated allocation; a missing happens-before edge appears as a
wrong total under load; a stale shared library produces a plausible but wrong
struct layout. This page is the Level 4 companion to
`references/engineering/debugging/debugging.md`: it assumes the basic loop and adds the
evidence and reasoning needed when the cause crosses a thread, a language, an
ABI or a machine boundary.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The investigation contract](#the-investigation-contract)
- [Triage from symptom to evidence](#triage-from-symptom-to-evidence)
- [Stabilise before you change anything](#stabilise-before-you-change-anything)
- [Reproduction engineering](#reproduction-engineering)
- [Reduction and bisection](#reduction-and-bisection)
- [Logs, traces and correlation](#logs-traces-and-correlation)
- [Memory corruption and leaks](#memory-corruption-and-leaks)
- [Data races and happens-before](#data-races-and-happens-before)
- [Deadlocks and lock-order inversion](#deadlocks-and-lock-order-inversion)
- [Crashes, cores and stack unwinding](#crashes-cores-and-stack-unwinding)
- [ABI and binary-interface failures](#abi-and-binary-interface-failures)
- [Dependency-resolution conflicts](#dependency-resolution-conflicts)
- [Rendering, GPU and UI-state defects](#rendering-gpu-and-ui-state-defects)
- [Network and database failures](#network-and-database-failures)
- [Build, packaging and installation failures](#build-packaging-and-installation-failures)
- [Platform-specific failure patterns](#platform-specific-failure-patterns)
- [Reverse engineering within authorisation](#reverse-engineering-within-authorisation)
- [Case studies](#case-studies)
- [Root-cause statement and postmortem](#root-cause-statement-and-postmortem)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A crash, hang or wrong result persists after the obvious fix.
- It involves more than one thread, process, language or machine.
- It appears only in release builds, only on one OS, or only under load.
- A dependency upgrade changed behaviour, or you must explain how you know.

For the first-pass method, tool map and managed-runtime basics, read
`references/engineering/debugging/debugging.md`. For slow-but-correct behaviour, read
`references/engineering/performance/performance.md`. For the process that should prevent
recurrence, read `references/engineering/deployment/advanced-build-release.md`.

## The investigation contract

A debugging session is an evidence chain another engineer can replay.

| Stage | Question | Durable artefact |
| --- | --- | --- |
| Stabilise | What exactly failed, and is the state preserved? | Build ID, logs, dump, input |
| Reproduce | Can I make it fail on demand or at a measured rate? | Script, rate, conditions |
| Reduce | What is the smallest case that still fails? | Minimal input and the removal that stopped it |
| Observe | What did the system actually do? | Trace, profile, dump, packet capture |
| Hypothesise | Which single cause predicts this observation? | Falsifiable statement |
| Instrument | Did the prediction hold? | Measurement that could have refuted it |
| Prove | Does removing the cause remove the failure? | Before/after result on the same case |
| Regress | What stops it returning? | Test that fails on the parent commit |
| Document | Why did it happen, and what class is it? | Root-cause statement |

Skipping *reduce* turns the session into a tour of the codebase. Skipping
*prove* is why the bug returns. Grade every claim as **observed** (seen on a
named build), **reproduced**, **documented**, **inferred** or **unknown**; do not
let a guess become a fact in the report.

## Triage from symptom to evidence

```text
Process died ──┬─ signal (SEGV/ABRT/BUS) -> core + sanitizer + symbols
               ├─ kernel OOM kill -> dmesg/cgroup + heap profile
               └─ exit code only -> service log / Windows Event Log
Alive, stuck ──┬─ all threads blocked -> all-thread stacks + lock graph
               ├─ one thread spinning -> perf/pprof + sync review
               └─ waiting on I/O -> strace/ETW + dependency health
Wrong result ──┬─ deterministic -> value provenance + boundary test
               ├─ intermittent -> race, time, ordering, seed, stale cache
               └─ after upgrade -> resolved graph + ABI/layout check
One platform ──── OS API, filesystem, locale, sandbox, driver
```

| Symptom | First evidence | Next step | Do not start with |
| --- | --- | --- | --- |
| Segfault | ASan + symbols | GDB/LLDB on the minimal case | Reading the crash line in optimised code |
| Wrong value, parallel | TSan or race review | Schedule control, record/replay | Adding sleeps |
| Deadlock | All-thread stack dump | Lock-order graph | Restarting the service |
| Memory growth | Heap profile by site | Retention path from roots | `free()` audit alone |
| Black window | Frame capture + validation | Swapchain/present state | Rewriting the renderer |
| Works locally, fails in CI | Environment diff | Reproduce in the same image | Re-running the job |

## Stabilise before you change anything

Restarting or "clean rebuilding" can destroy the only evidence. Capture build
identity, input and config (secrets redacted), logs, traces, process state and a
matching crash dump before changing anything.

```bash
ulimit -c unlimited
cat /proc/sys/kernel/core_pattern
gcore -o /tmp/app.core <pid>
gdb -p <pid> -batch -ex 'set pagination off' -ex 'thread apply all bt full' \
  > /tmp/stacks.txt
```

```powershell
procdump -accepteula -ma -e -w MyApp.exe C:\dumps
# WinDbg: .symfix ; .reload ; !analyze -v ; k ; !clrstack
```

A core without matching symbols is mostly addresses. Keep the unstripped binary
or symbol-server artefact; install the matching `-dbg`/`-debuginfo` package rather
than rebuilding a different commit.

## Reproduction engineering

| Technique | Use when | Cost |
| --- | --- | --- |
| Deterministic script | Inputs and environment known | Does not cover timing |
| Stress loop | Intermittent | Slow; may mask ordering |
| Fixed worker count | Suspected concurrency bug | Changes the schedule |
| Injected clock | Timeouts, expiry, scheduling | Must match production semantics |
| `rr` record/replay | Native race or rare path | Overhead; kernel/hardware constraints |
| Deterministic simulation | Distributed protocol logic | Model must match reality |

Measure the rate before and after any change; one passing run proves nothing.

```bash
fails=0
for i in $(seq 1 200); do
  ./app --workers 8 --seed "$i" >/dev/null 2>&1 || fails=$((fails+1))
done
printf 'failures: %d/200\n' "$fails"
```

`rr record ./app --input case.bin`, then `rr replay`; use `break`, `watch -l` and
`reverse-continue` to walk backwards to the cause. Record/replay needs hardware
counters and permissive `perf_event_paranoid`; it does not excuse a race that
never manifested in the recorded schedule.

## Reduction and bisection

Delta-debug the input: remove half, keep the smaller case if it still fails,
repeat. The last removal that stopped the failure is a clue. For text, bisect by
line ranges; for binary inputs use a format-aware minimiser rather than
hand-editing a corrupt file and assuming it is the same failure.

```bash
git bisect start
git bisect bad HEAD
git bisect good v2.4.0
git bisect run ./scripts/reproduce-bug.sh
git bisect reset
```

The script must classify each commit deterministically; clean build artefacts
between commits; `git bisect skip` commits that do not build. The first bad
commit is the first *observable* change, not automatically the cause — read it and
explain the mechanism. For a dependency regression, bisect the lockfile.

## Logs, traces and correlation

Logs answer "what happened here"; traces answer "where did the request go". Use
structured events with stable names, correlation IDs, tenant/user, attempt
number, duration and an error code. Never log tokens, credentials, full card
numbers or unredacted personal data.

```json
{"ts":"2026-12-05T10:14:22.318Z","level":"error","event":"payment_capture_failed",
 "request_id":"req_8f21","tenant_id":"t_44","attempt":3,"error_code":"timeout",
 "duration_ms":2501}
```

In a trace, look for a gap with no child span (uninstrumented work), a child
starting long after its parent (queueing), retries hidden in one span, clock skew
(compare monotonic durations), and a successful parent whose child failed and
was swallowed. Sample normal traffic but keep errors and slow outliers at a
higher rate. Profiling complements traces: `perf record -g`, `pprof`, JFR,
`dotnet-trace` or `--cpu-prof` show where CPU actually went, not where the code
was expected to spend it.

## Memory corruption and leaks

Fix the first invalid access; later reports are usually consequences.

| Defect | Evidence | Typical cause | Fix direction |
| --- | --- | --- | --- |
| Use-after-free | ASan free/alloc stacks | Ownership transferred then reused | Single owner; invalidate |
| Double free | ASan/Valgrind | Two owners or error path frees twice | Take-by-value semantics |
| Overflow | ASan redzone | Off-by-one or wrong element size | Bounds-carrying types |
| Uninitialised read | MSan/Valgrind | Partial initialisation | Initialise in constructor |
| Heap corruption | PageHeap/Valgrind | Wild pointer write | Full page heap, then fix writer |
| Leak | Heap profile growth | Retained cache/listener/closure | Bound lifetime |

```bash
cc -g -O1 -fsanitize=address,undefined -fno-omit-frame-pointer app.c -o app
ASAN_OPTIONS=detect_leaks=1:abort_on_error=1:strict_string_checks=1 ./app
valgrind --leak-check=full --show-leak-kinds=definite,indirect \
  --track-origins=yes ./app
cargo +nightly miri test          # unsafe Rust, before shipping
```

On Windows, `gflags /p /enable MyApp.exe /full` turns small overruns into faults
at the write; disable it afterwards because it is slow and memory-hungry.

Undefined behaviour is not a crash class: signed overflow, misaligned access,
strict-aliasing violations and out-of-bounds reads can return plausible values.
UBSan catches many; a segfault usually means corruption reached an unmapped page.

A growing service may have no unreachable blocks: look for unbounded maps,
per-request listeners, thread-local caches, retained closures, producer/consumer
imbalance, long-lived ORM sessions or undisposed native buffers. Group by
allocation site, then name what still references the object; "it leaks" is not a
diagnosis until you can.

## Data races and happens-before

A race is two accesses to the same memory, at least one a write, with no
happens-before edge. It may produce a wrong value, a torn read, a crash or
nothing on this machine.

| Runtime | First tool | Note |
| --- | --- | --- |
| C/C++ | `-fsanitize=thread` | Rebuild dependencies too for reliable reports |
| Rust | TSan for FFI/unsafe; `loom` | Safe Rust prevents most, not all, races |
| Go | `go test -race` | Needs the race-enabled runtime |
| JVM | JMM reasoning, JFR, `jcstress` | `volatile` is not a lock |
| .NET | `lock`, `Interlocked`, `Volatile` | Async continuations may resume elsewhere |
| JS | Per-realm single thread; workers message | `SharedArrayBuffer` + `Atomics` is the exception |

```bash
cc -g -O1 -fsanitize=thread -fno-omit-frame-pointer app.c -o app-tsan
TSAN_OPTIONS=halt_on_error=1:second_deadlock_stack=1 ./app-tsan --workers 8
```

Read both stacks; the race is between them. Check that both accesses hold the
same lock, that publication happens after construction, and that the "benign"
statistic really is monotonic and approximate. `sleep()` widens a window; it
creates no edge. Fix with a lock, an atomic with correct ordering, a channel, or
a copy that removes sharing.

## Deadlocks and lock-order inversion

Get the wait-for graph from the runtime.

```bash
gdb -p <pid> -batch -ex 'set pagination off' -ex 'thread apply all bt' > /tmp/dl.txt
for t in /proc/<pid>/task/*; do echo "$t: $(cat $t/wchan 2>/dev/null)"; done
jcmd <pid> Thread.print > /tmp/jstack.txt
dotnet-stack report -p <pid>
kill -QUIT <pid>        # Go: every goroutine and its blocking location
```

| Pattern | Evidence | Fix |
| --- | --- | --- |
| Opposite lock order | A holds L1 waits L2; B the reverse | Global lock order |
| Lock across blocking call | Stack shows lock + read/await | Narrow the critical section |
| Self-deadlock | Same thread waits on its own lock | Recursion only if justified; redesign |
| Lost wake-up | Waiter sleeps after notify | Predicate loop + condvar |
| Priority inversion | High-priority thread behind low-priority holder | Priority inheritance or no shared lock |

A lock held across `await` is a common async deadlock: a `std::sync::MutexGuard`
across `.await` often fails to compile because the future is not `Send`; a
`tokio::sync::Mutex` permits it and can still deadlock if the continuation needs
the same lock. Build a lock-order table from every two-lock path; both A→B and
B→A is a latent deadlock even if it has not fired.

## Crashes, cores and stack unwinding

```bash
cat /proc/sys/kernel/core_pattern
coredumpctl list --since "1 hour ago"
coredumpctl info <pid>
coredumpctl debug <pid>       # binary and symbols resolved
```

In containers dumps may be disabled; capture `gcore` while alive. On Windows,
configure WER `LocalDumps` or use ProcDump, then `!analyze -v` in WinDbg; for
.NET, `dotnet-dump analyze` provides `clrstack`, `dumpheap` and `gcroot`.

| Unwinding symptom | Cause | Fix |
| --- | --- | --- |
| `??` frames | Missing/wrong symbols | Match build ID or PDB |
| Truncated stack | Frame pointers omitted, unwind tables stripped | `-fno-omit-frame-pointer`, keep `.eh_frame` |
| Missing inline frames | Optimisation | `-O1 -g` or debug-info-aware tools |
| Wrong line numbers | Stale binary/generated code | Rebuild; verify build ID |
| Impossible stack | Corruption or overflow | Check stack bounds and wild writes |

## ABI and binary-interface failures

An ABI mismatch compiles and fails at run time, often in an unrelated place.

| Class | Symptom | Evidence | Fix |
| --- | --- | --- | --- |
| Struct layout | Garbage fields; crash on free | `sizeof`/`offsetof` on both sides | Versioned C ABI; opaque handles; `repr(C)` |
| Calling convention | Stack corruption or wrong args | Disassembly at call site | Matching `extern "C"`/calling convention |
| Name mangling | Undefined symbol at link/load | `nm -D`, `objdump -T` | C boundary; import library |
| Symbol version | Loader error or wrong function | `readelf -V`, `ldd -r` | Rebuild against deployed library |
| C++ stdlib mismatch | Crash in `std::string` across boundary | `_GLIBCXX_USE_CXX11_ABI`, MSVC runtime | Pass C types, not STL |
| Duplicate runtime | Free across allocators/GCs | `ldd`, loaded modules | One side owns allocation/free |
| Rust layout | Layout not guaranteed | Docs/`-Zprint-type-sizes` | `repr(C)`/`repr(transparent)` |

```bash
ldd ./app
readelf -d ./app | grep -E 'NEEDED|RPATH|RUNPATH'
nm -D --defined-only ./libplugin.so | head
abidiff old/libfoo.so new/libfoo.so      # if installed
```

Cross boundaries through a narrow C ABI with opaque pointers. The allocating side
owns the free. Never unwind exceptions across `extern "C"`. Version the
interface (`plugin_api_v2`) and reject incompatible plugins at load. Keep STL,
Rust and managed types out of the other side's memory.

## Dependency-resolution conflicts

Dependency bugs are version-selection bugs. Read the resolved graph, not the
manifest.

| Ecosystem | Inspect | Duplicate check | Pin |
| --- | --- | --- | --- |
| Cargo | `cargo tree` | `cargo tree -d`, `cargo tree -i crate` | `Cargo.lock`, `--locked` |
| npm | `npm ls`, lockfile | `npm why <pkg>` | lockfile, `npm ci` |
| pip | `pip show/freeze` | `pip check`, `pipdeptree` | constraints/uv lock |
| Maven | `dependency:tree` | `-Dverbose` omitted versions | BOM/dependencyManagement |
| Gradle | `gradle dependencies` | `dependencyInsight` | version catalog, locks |
| NuGet | `list package --include-transitive` | `dotnet nuget why` where available | lock file, central versions |
| Native | `ldd`, `readelf -d` | duplicate SONAME, RPATH order | explicit RPATH, bundled libs |

Common patterns: two major versions coexist and their types differ; Cargo feature
unification changes behaviour globally; two packages bundle different `.so`
versions; a caret range resolved a new version without a manifest change; the
build tool and runtime resolve different copies via `PATH`, `PYTHONPATH`,
`NODE_PATH` or the GAC.

```bash
LD_DEBUG=libs ./app 2>&1 | grep -E 'find library|trying file'
python3 -c 'import sys; print(sys.path)'
node -e 'console.log(require.resolve("some-package"))'
```

Resolve by unifying the version or isolating the boundary. Never "fix" a
conflict by deleting the lockfile.

## Rendering, GPU and UI-state defects

| Symptom | Capture | Check |
| --- | --- | --- |
| Black/blank window | RenderDoc frame | Swapchain, present mode, clear |
| Flicker/tearing | Frame timing + compositor log | Present mode, vsync, pacing |
| Wrong colours | Capture + texture view | Colour space, format, sRGB |
| Missing geometry | Draw-call list | Vertex layout, indices, culling, depth |
| Shader failure | Validation/shader log | Stage, bindings, uniform layout |

```bash
VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation ./app   # capture a frame in RenderDoc
```

Capture the app's frame, then inspect the compositor separately: a correct
offscreen render with a broken present path is a window-system bug, not a shader
bug. For UI state, record the event sequence (action, async response, focus,
theme, resize, suspend), replay it against the reducer, and look for two sources
of truth, stale responses, debounce after unmount, navigation racing a save, IME
composition, focus traps, or widgets updated off the UI thread. A screenshot
shows what was painted, not why; pair it with state and event logs.

## Network and database failures

```bash
curl -v --max-time 10 https://example.org/health
openssl s_client -connect example.org:443 -servername example.org -alpn h2 </dev/null
ss -tanp state established
tcpdump -i any -nn -s 0 -w /tmp/cap.pcap 'port 443'
```

| Symptom | Likely cause | Evidence |
| --- | --- | --- |
| Connect timeout | Firewall/MTU/SYN drop | SYN with no SYN-ACK |
| TLS failure | Name, expiry, ALPN | `openssl s_client` |
| IP works, name fails | DNS/search domain | `getent hosts`, resolver config |
| 502 from proxy | Upstream down/wrong port | Proxy log + upstream health |
| Intermittent reset | Idle timeout, keep-alive mismatch | Connection age, proxy timeout |

For databases: `EXPLAIN (ANALYZE, BUFFERS)` for plan versus actual rows, lock
waits from `pg_locks` joined to `pg_stat_activity`, pool metrics for connection
exhaustion, server logs for deadlocks, `pg_stat_replication` for lag, and
isolation-level reasoning for wrong results. A plan estimating 10 rows and
returning 10 million is a statistics or predicate problem, not "the database is
slow"; fix the estimate first.

## Build, packaging and installation failures

| Symptom | First command | Common cause |
| --- | --- | --- |
| Locally fine, CI fails | Print tool versions and resolved paths | Different compiler, SDK, locale, case |
| Missing symbol | `nm -D`, link line `-v` | Library order, mangling, stale install |
| Wrong header | `cc -H`, build verbose | Include-path order, prefix |
| CMake wrong package | `CMakeCache.txt`, `--debug-find` | `CMAKE_PREFIX_PATH`, config vs module |
| Installed app fails | `ldd` on installed binary | RPATH stripped, dependency not bundled |

Test the installed artefact from a clean environment with user permissions; a
build-tree binary can succeed through a developer-only RPATH.

## Platform-specific failure patterns

| Platform | Pattern | Diagnosis |
| --- | --- | --- |
| Linux | Case-sensitive path | Compare exact names; test both cases |
| Linux | Permission denied despite mode | ACLs, capabilities, SELinux/AppArmor, mounts |
| Linux | Wayland: no window/shortcut | `WAYLAND_DEBUG=1`, portal/compositor support |
| Linux | D-Bus timeout | `busctl monitor`, name ownership, activation |
| Windows | Service has no UI | Session 0 isolation; UI in a user process |
| Windows | Blurry mixed-DPI | Per-monitor v2 manifest, `WM_DPICHANGED` |
| Windows | DLL only fails elsewhere | Search order, VC++ runtime, bitness |
| Windows | Installer ok, app won't start | Missing dependency, policy, wrong arch |

## Reverse engineering within authorisation

Reverse engineering is legitimate for software you own or are authorised to
inspect, lawful interoperability, crash analysis and version verification.
Refuse to bypass licence checks, access controls or attestation; extract
credentials; or defeat signed integrity checks.

```bash
file ./binary
readelf -h ./binary
readelf -sW ./binary | head
objdump -d --no-show-raw-insn ./binary | less
strings -a ./binary | less
# For symbols, install the matching debuginfo package or resolve via debuginfod.
```

For protocol work, capture traffic you generate against your own test instance,
map messages to the state machine, and record the build ID and authorisation
basis. For managed binaries, use a decompiler appropriate to the platform and
your authorisation.

## Case studies

| Case | Evidence | Cause | Fix and regression |
| --- | --- | --- | --- |
| Shutdown segfault, 1 in 20 | ASan write-after-free; allocation in connection thread | Worker published `Session*` without an edge; shutdown freed it | Join worker before free; ownership moved to connection; TSan lifecycle test |
| Idle service after reload | Stacks: A holds config waits cache; B the reverse | Reload and request paths took locks in opposite order | One documented order; cache lock never held while reading config; barrier test |
| Plugin corrupts memory on Windows only | `sizeof` differed between host and plugin | Struct crossed ABI without fixed layout/packing | `repr(C)`/packing both sides, fixed-width ints, size assertion |
| Totals drift after lockfile update | `cargo tree -d` showed two decimal crates | Serialisation and calculation used different majors via `f64` | Unify version, remove float conversion, exact-decimal golden test |

## Root-cause statement and postmortem

```text
Cause:      Worker published Session* without a happens-before edge, so shutdown
            could free it while the worker wrote to it.
Trigger:    Shutdown within 50 ms of a new connection (1 in 20 runs).
Evidence:   ASan free stack in server_shutdown; allocation in worker_accept;
            TSan reports the unsynchronised publish.
Class:      Object lifetime / concurrency.
Fix:        Join worker before freeing; Session owned by the connection.
Prevention: TSan lifecycle test in CI; ownership documented.
Residual:   No production load test; verified on Linux only.
```

A postmortem records impact, a UTC timeline, the causal chain (including why
safeguards missed it), actions with owner/date/verification, and residual risk.
Avoid blame; it teaches people to hide evidence.

## Verification

```bash
git stash && <reproduce>          # expect the original failure
git stash pop
for i in $(seq 1 50); do <reproduce> || exit 1; done
git stash && <test>               # expected failure
git stash pop && <test>
<asan/tsan/valgrind> && <suite> && <release build>
```

Record platform and build identity for each result. A cross-build is not a run;
a pass on one scheduler is not proof a race is gone. If the report came from
Windows and the fix was verified on Linux, say the fix is unverified there.

## Sources

- GDB documentation: breakpoints, watchpoints, core files, remote debugging.
- rr project: record/replay prerequisites and reverse execution.
- Google Sanitizers: ASan, TSan, MSan and UBSan usage.
- Valgrind manual: Memcheck error classes and leak categories.
- Microsoft WinDbg documentation: symbols, `!analyze`, dump analysis.
- Linux kernel documentation: core-dump handling and `core_pattern`.
- OpenTelemetry documentation: traces, spans and context propagation.
- Git documentation: `git bisect`, including automated bisection.

## Related

- `references/engineering/debugging/debugging.md` — first-pass loop, tool map, managed runtimes.
- `references/engineering/performance/advanced-performance.md` — when the symptom is slowness, not failure; `references/languages/families/advanced-multi-language.md` — ownership and ABI at boundaries.
- `references/engineering/deployment/advanced-build-release.md` — symbols, reproducibility and release evidence.
