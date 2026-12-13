---
title: "Debugging: reproducing, isolating and proving the cause"
topic: "engineering/debugging/debugging"
scope: "A repeatable diagnostic method with the tools for native, managed, GUI and distributed failures"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://sourceware.org/gdb/documentation/
  - https://lldb.llvm.org/use/map.html
  - https://learn.microsoft.com/en-us/windows-hardware/drivers/debugger/
  - https://valgrind.org/docs/manual/manual.html
  - https://github.com/google/sanitizers
  - https://man7.org/linux/man-pages/man1/strace.1.html
  - https://perf.wiki.kernel.org/index.php/Main_Page
related:
  - references/engineering/testing/testing.md
  - references/engineering/performance/performance.md
  - templates/debugging-report.md
---

# Debugging

Debugging is the controlled reduction of uncertainty about a failing system.
The productive version is not "stare at the code until something looks wrong";
it is a loop: reproduce, observe, narrow, hypothesise, test the hypothesis,
fix the cause, and prove the fix. Tools serve that loop. Reaching for a debugger
before you can reproduce the failure usually produces a long session and a
shallow fix.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The diagnostic loop](#the-diagnostic-loop)
- [First ten minutes](#first-ten-minutes)
- [Preserve the evidence](#preserve-the-evidence)
- [Logging that answers questions](#logging-that-answers-questions)
- [Native debugging: GDB and LLDB](#native-debugging-gdb-and-lldb)
- [Windows debugging](#windows-debugging)
- [Memory errors and leaks](#memory-errors-and-leaks)
- [System calls, files and I/O](#system-calls-files-and-io)
- [Managed runtimes](#managed-runtimes)
- [Concurrency and timing bugs](#concurrency-and-timing-bugs)
- [Graphics and GPU debugging](#graphics-and-gpu-debugging)
- [Containers and remote systems](#containers-and-remote-systems)
- [Symptom to tool](#symptom-to-tool)
- [Cause versus symptom](#cause-versus-symptom)
- [Failure modes in debugging itself](#failure-modes-in-debugging-itself)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A crash, hang, wrong result, leak or intermittent failure needs a cause.
- A bug report has a stack trace but no reproduction.
- The failure only happens in CI, in a container, on one OS, or under load.
- A fix is proposed but nobody can explain why the bug happened.
- You need to decide which tool will answer the next question fastest.

For *preventing* the class of bug, read `references/engineering/testing/testing.md`. For
slow-but-correct behaviour, read `references/engineering/performance/performance.md`.

## The diagnostic loop

```text
Observe -> Reproduce -> Minimise -> Hypothesise -> Instrument -> Test
   ^                                                          |
   +---------------------- refine <---------------------------+
                              |
                           Fix cause -> Regression test -> Verify
```

- **Observe** the actual failure: exact message, exit code, timestamp, version,
  platform, input. "It doesn't work" is not an observation.
- **Reproduce** deterministically if possible. A one-in-ten failure is still
  debuggable; record the rate and the conditions.
- **Minimise** the input and the environment. Remove configuration, data and
  steps until the failure disappears; the last removal is a clue.
- **Hypothesise** one cause at a time, with a prediction: "if the cache key is
  missing the tenant id, two tenants should see each other's data". A hypothesis
  that cannot be wrong is not useful.
- **Instrument** to test the prediction, not to print everything.
- **Fix the cause**, then add the regression test that fails without the fix.

## First ten minutes

Ask in this order; each answer removes a large space of causes.

1. **What changed?** Commit, dependency, configuration, certificate, data volume,
   operating system update, time of day. Use `git log`, deployment history and
   package timestamps.
2. **Is it reproducible?** Same machine, different machine, clean profile, new
   data. A reproducible failure is a bug; a non-reproducible one may be a race,
   an environment difference or a resource limit.
3. **What is the exact error?** Full message, error code, stack trace, exit
   status. Search the code for the message before searching the web for it.
4. **Where does it fail?** Add one log line at the boundary before the suspected
   area; do not instrument the whole call tree.
5. **Which version is actually running?** `--version`, package metadata, container
   digest, loaded shared library. A stale binary explains a surprising number of
   "impossible" bugs.
6. **What is different from the working case?** OS, architecture, locale, user,
   permissions, network, filesystem case sensitivity, available memory.

## Preserve the evidence

Before restarting, redeploying or "trying again":

- Copy logs and crash output somewhere durable. Journal and container logs
  rotate.
- Capture a core dump if the process crashed and the dump is available.
- Record the exact build identity (commit SHA, version string, container digest).
- Save the input that triggered the failure, with personal data handled
  according to policy.
- Note the time in UTC and the time zone of the machine.
- For distributed failures, capture trace IDs and the related service logs
  before they age out.

A restart destroys the state that explains the failure. Restart only after the
evidence is captured, or when the goal is explicitly availability rather than
diagnosis.

## Logging that answers questions

Good logs are structured events with context, not prose.

```python
import logging, json

log = logging.getLogger("orders")

def submit(order, tenant_id, request_id):
    log.info(
        "order_submit_started",
        extra={"order_id": order.id, "tenant_id": tenant_id,
               "request_id": request_id, "item_count": len(order.items)},
    )
```

| Practice | Why |
| --- | --- |
| Stable event names (`order_submit_started`) | Greppable and aggregatable |
| Correlation/request ID on every line | Ties a distributed request together |
| Key-value fields, not interpolated prose | Machine-parseable; no regex archaeology |
| UTC timestamps with milliseconds | Correlate across machines and time zones |
| Levels with meaning | `error` means someone must act, not "something happened" |
| Sample high-volume debug logs | Cost and noise control |
| No secrets, tokens, passwords, full PII | Logs are copied, shipped and retained |

Log at boundaries: incoming request, outgoing dependency call, state transition,
retry, and failure. Logging every line inside a loop produces volume without
information.

## Native debugging: GDB and LLDB

Start with a build that has symbols (`-g`, and no aggressive optimisation while
debugging). Optimised builds reorder code and inline functions; a confusing
backtrace is often an optimisation artifact, not a logic bug.

```bash
# Build with debug info and sanitizers for a reproducible failure
cc -g -O1 -fsanitize=address,undefined -fno-omit-frame-pointer app.c -o app

gdb ./app
(gdb) run --config ./test.toml
(gdb) bt full                 # crash backtrace with locals
(gdb) thread apply all bt     # all threads
(gdb) frame 3
(gdb) info locals
(gdb) print *request
(gdb) break parse_header if len > 4096
(gdb) watch -l state          # stop when state changes
(gdb) continue
```

| Task | GDB | LLDB |
| --- | --- | --- |
| Break on function | `break parse` | `breakpoint set -n parse` |
| Conditional break | `break f if x > 10` | `breakpoint set -n f -c 'x > 10'` |
| Backtrace all threads | `thread apply all bt` | `thread backtrace all` |
| Watch a variable | `watch x` | `watchpoint set variable x` |
| Attach to PID | `gdb -p 1234` | `lldb -p 1234` |
| Load core | `gdb ./app core` | `lldb ./app -c core` |
| Examine memory | `x/16xb ptr` | `memory read -f x -c 16 ptr` |
| Call a function | `call dump_state()` | `expression -- dump_state()` |

Techniques that save time:

- **Attach to a hung process** (`gdb -p`), then `thread apply all bt`; the
  blocked syscall or lock is usually visible.
- **Catch a rare event** with a conditional breakpoint or a watchpoint instead
  of stepping through thousands of iterations.
- **Remote debugging** with `gdbserver :2345 ./app`, then `target remote`.
- **rr** records an execution and replays it deterministically, which turns a
  heisenbug into a steppable trace (`rr record ./app`, `rr replay`).
- **Set `set pagination off` and `set print pretty on`** before a long session.

## Windows debugging

| Tool | Use |
| --- | --- |
| WinDbg / WinDbg Preview | Kernel and user-mode debugging, crash dumps |
| `cdb` | Command-line WinDbg engine, scriptable |
| Visual Studio debugger | Managed and native, mixed-mode, edit-and-continue |
| ProcDump | Capture a dump on CPU spike, hang, exception or memory threshold |
| Event Viewer | Application, System, security and service logs |
| Reliability Monitor | Crash history and updates |
| WPA / PerfView / ETW | CPU, disk, memory and .NET runtime traces |
| Process Explorer / Process Monitor | Handles, DLLs, registry and file activity |

```powershell
# Capture a dump when the process hits an unhandled exception
procdump -e -ma -w MyApp.exe C:\dumps

# Analyze a dump with public symbols
cdb -z C:\dumps\MyApp.exe_251204_120000.dmp
0:000> .symfix
0:000> .reload
0:000> !analyze -v
0:000> k
0:000> !clrstack        # managed stack, if CLR is loaded
```

Symbols matter. Configure a symbol path that includes the Microsoft symbol
server plus your own PDB server or build output. Without matching PDBs, a
managed stack trace is addresses and guesses.

Common Windows-specific causes:

- **Session 0 isolation.** A service cannot show UI or interact with the user's
  desktop. Tray apps and GUI tests must run in an interactive session.
- **DLL search order.** The application directory wins; a planted DLL beside the
  executable can shadow the system one. Use `SetDefaultDllDirectories` and
  explicit paths for sensitive loads.
- **Antivirus interference.** Defender or a third-party filter driver can lock
  files, delay writes, or quarantine an unsigned build. Check the protection
  history before blaming the code.
- **Path length and encoding.** Long paths need opt-in; `MAX_PATH` assumptions
  break in deep build directories.

## Memory errors and leaks

| Tool | Platform | Finds |
| --- | --- | --- |
| AddressSanitizer (`-fsanitize=address`) | Linux/macOS/Windows (clang) | Use-after-free, overflow, double free |
| UndefinedBehaviorSanitizer | Linux/macOS/Windows | Signed overflow, misaligned access, bad casts |
| ThreadSanitizer | Linux/macOS | Data races |
| MemorySanitizer | Linux | Uninitialised reads |
| Valgrind Memcheck | Linux | Invalid accesses, leaks (slow, no recompilation) |
| `leaks` / Instruments | macOS | Leaks and allocations |
| Application Verifier / PageHeap | Windows | Heap corruption and handle leaks |
| heaptrack / massif | Linux | Allocation hot spots and peak memory |

```bash
# ASan: the default first step for native memory bugs
cc -g -O1 -fsanitize=address -fno-omit-frame-pointer app.c -o app
ASAN_OPTIONS=detect_leaks=1:abort_on_error=1 ./app

# Valgrind when recompilation is impractical
valgrind --leak-check=full --track-origins=yes ./app

# Heap allocation profile
heaptrack ./app
heaptrack_gui heaptrack.app.*.zst
```

Reading the output:

- **ASan** prints the access type, the address, the allocation and free stacks,
  and the shadow memory state. Fix the first error; later ones are often
  consequences.
- **Valgrind** distinguishes "definitely lost", "indirectly lost", "possibly
  lost" and "still reachable". Only the first two are normally leaks; "still
  reachable" is often a global cache freed at exit.
- **TSan** reports two conflicting accesses with both stacks. A race in a test
  is still a race in production, even if the test passes on your machine.

Leaks in long-running services are often not `malloc` leaks but unbounded maps,
caches, listeners, thread locals or retained closures. A heap profile that
groups by allocation site answers "what grows" faster than a leak checker that
only sees unreachable blocks.

## System calls, files and I/O

```bash
# What is the process doing? Follow children, show timestamps and strings.
strace -f -tt -s 200 -o /tmp/trace.log ./app
strace -f -e trace=file,network -p 1234

# Library calls (less common, higher overhead)
ltrace -f -S ./app

# Open files, sockets, memory maps
lsof -p 1234
ss -tpn
cat /proc/1234/maps
```

Typical discoveries: a config file opened from the wrong working directory, a
`connect` to the wrong port, an `EACCES` masked by a generic error message, a
blocking `read` on a pipe, or a `rename` across filesystems failing with
`EXDEV`.

On Windows, Process Monitor shows file, registry, network and process events
with stack traces; use a filter on the process name and the result field
(`ACCESS DENIED`, `NAME NOT FOUND`) to find the missing resource quickly.

## Managed runtimes

| Runtime | First tools | Notes |
| --- | --- | --- |
| JVM | `jstack`, JFR, async-profiler, `jcmd` | `jstack` for hangs; JFR for latency and allocation |
| .NET | `dotnet-dump`, `dotnet-trace`, `dotnet-counters`, PerfView | Collect before the process is recycled |
| Python | `faulthandler`, `py-spy dump`, `pdb`/`debugpy` | `py-spy` attaches without restarting |
| Node.js | `node --inspect`, `--cpu-prof`, `--heap-prof`, clinic | Async stacks need source maps |
| Ruby | `rbtrace`, `stackprof`, `byebug` | Sidekiq/Unicorn workers need PID targeting |
| Go | `pprof`, `runtime/trace`, `GOTRACEBACK=all` | Goroutine dump reveals blocked channels |

```bash
# JVM: thread dump of a hung process, then a flight recording
jcmd 1234 Thread.print
jcmd 1234 JFR.start duration=60s filename=/tmp/app.jfr

# .NET: collect a dump and a trace without a debugger
dotnet-dump collect -p 1234 -o /tmp/app.dmp
dotnet-trace collect -p 1234 --duration 00:00:30

# Python: dump all thread stacks from outside
py-spy dump --pid 1234

# Go: include all goroutines in a crash
GOTRACEBACK=all ./app
```

Managed exceptions are not always where the bug is. Look for the first
exception in the inner-exception chain, the async state machine that lost the
context, or the disposal that happened on another thread.

## Concurrency and timing bugs

Symptoms: intermittent wrong values, deadlocks, CPU spikes with no progress,
tests that fail only in parallel, shutdown hangs.

Approach:

1. **Get all thread/goroutine/task stacks** at the moment of the hang. The
   blocked resource is usually named there.
2. **Run under TSan** for C/C++/Rust (Rust: `-Z sanitizer=thread` on nightly, or
   `loom` for model checking).
3. **Reduce the schedule space**: single-threaded mode, fixed worker count,
   deterministic executor, injected clock.
4. **Check lock ordering** and any lock held across an `await`/blocking call.
5. **Look for shared mutable state without synchronisation**, including caches,
   lazy initialisation and `static` variables.
6. **Record/replay** with `rr` for native code, or deterministic simulation for
   distributed protocols.

A lock held across an await is a common async deadlock: the task resumes on a
different thread while still owning a lock, or the continuation waits for the
same lock. Keep critical sections free of I/O and awaits.

## Graphics and GPU debugging

| Tool | Use |
| --- | --- |
| RenderDoc | Frame capture, draw call inspection, resource state |
| NVIDIA Nsight Graphics | GPU traces, shader debugging |
| AMD Radeon GPU Detective / RGP | Crash analysis and performance |
| PIX | Direct3D 12 capture and analysis |
| Xcode GPU Frame Capture | Metal |
| Validation layers | Vulkan API misuse; enable in debug builds |
| Tracy | CPU/GPU frame profiler with instrumentation |

For "black screen" bugs, check in this order: swapchain/present configuration,
shader compilation and binding, vertex input layout, depth/stencil state,
texture sampling and colour space, then the compositor/Wayland path. A frame
capture answers most of these in seconds; reading the renderer code answers
them in hours.

## Containers and remote systems

```bash
# Enter the namespace of a running container
docker exec -it <container> sh
docker inspect --format '{{.State.Pid}}' <container>
nsenter -t <pid> -n -p -- ss -tpn

# Kubernetes: ephemeral debug container in the same pod
kubectl debug -it pod/<pod> --image=busybox:1.36 --target=<container>

# Copy a core dump out before the pod is replaced
kubectl cp <ns>/<pod>:/tmp/core ./core
```

Container-specific causes: missing DNS or egress, read-only root filesystem,
wrong user or UID, missing capabilities, cgroup memory limits (OOM kill rather
than a leak), a different libc (musl vs glibc), and a health check that restarts
the process before the failure is observed. Check `dmesg`/kernel logs for OOM
kills and the container's exit code (137 usually means SIGKILL).

## Symptom to tool

| Symptom | First tool | Next step |
| --- | --- | --- |
| Crash with a stack trace | Sanitizer build, GDB/WinDbg | Reproduce minimized input; fix first invalid access |
| Hang or no progress | Thread/goroutine dump | Find the blocked lock, syscall or channel |
| Wrong value, no crash | Unit test + debugger/log at the boundary | Trace the value backwards to where it diverged |
| Intermittent failure | Logs with correlation IDs, stress loop | Look for shared state, time, randomness, ordering |
| Memory grows | Heap profile (`heaptrack`, `dotnet-counters`, JFR) | Group by allocation site; find the retained collection |
| High CPU | `perf top`, `dotnet-trace`, JFR | Identify hot function; check for spin or GC |
| Slow I/O | `strace -T`, `iostat`, Procmon | Separate latency from throughput; check fsync and cache |
| File not found/permission | `strace -e trace=file`, Procmon | Check working directory, symlinks, ACLs, SELinux |
| Network failure | `ss`, `curl -v`, `tcpdump` | DNS, TLS, proxy, firewall, MTU |
| UI does not appear | Compositor logs, `WAYLAND_DEBUG=1`, D3D debug layer | Check display server, GPU driver, sandbox permissions |

## Cause versus symptom

Five questions that separate a fix from a patch:

1. **Can I explain the failure from first principles now?** If not, the change
   is a guess that happens to pass.
2. **Does the same cause exist elsewhere?** A missing null check in one handler
   usually has siblings.
3. **What would have caught this earlier?** A type, a constraint, an assertion,
   a test, a lint rule. Add it.
4. **Is the failure mode safe if it recurs?** Fail closed, retry idempotently,
   preserve data.
5. **Did I verify the original scenario, not just the new test?**

Common shallow fixes to avoid: catching and ignoring the exception, adding a
retry around a non-idempotent operation, widening a timeout, adding a null
check without understanding why the value was null, disabling the failing test,
and clearing the cache on every run.

## Failure modes in debugging itself

| Mistake | Consequence | Correction |
| --- | --- | --- |
| Debugging an optimised build | Misleading line numbers and variables | Build `-O0 -g` for diagnosis |
| Changing several things at once | Cannot attribute the fix | One variable per experiment |
| Trusting a stale binary | Fix appears not to work | Rebuild, verify timestamp/hash |
| Restarting before capturing evidence | Cause disappears | Capture logs, dumps, inputs first |
| Adding logs everywhere | Noise, performance change, no hypothesis | Instrument the predicted location |
| Assuming the reported cause is correct | Fixes the wrong layer | Reproduce and observe independently |
| Blaming the framework | Misses a usage error | Read the actual call and the version's docs |
| "Fixed" with no regression test | Same bug returns | Add the failing test before the fix |

## Verification

The fix is verified when:

```bash
# 1. The original reproduction no longer fails.
<reproduction command>

# 2. The new regression test fails on the parent commit and passes now.
git stash && <test command>   # expected failure
git stash pop && <test command>  # expected pass

# 3. The sanitizer/leak check is clean for the affected path.
<asan/valgrind command>

# 4. The surrounding suite passes.
<suite command>
```

Record what was observed at each step, including the tool version and platform.
If the failure was environment-specific and that environment is unavailable,
state that the fix is unverified there rather than implying it was tested.

## Sources

- GDB documentation (breakpoints, watchpoints, remote debugging, core files).
- LLDB command map (GDB-to-LLDB equivalents).
- Microsoft WinDbg documentation (`!analyze`, symbols, dump analysis).
- Valgrind manual (Memcheck error categories and leak kinds).
- Google Sanitizers project (ASan/UBSan/TSan/MSan usage and flags).
- `strace(1)` manual (filtering, following children, timestamps).
- perf wiki (sampling, `perf stat`, `perf record`).

## Related

- `references/engineering/testing/testing.md` — turning a diagnosis into a regression test.
- `references/engineering/performance/performance.md` — when "broken" means "too slow".
- `references/engineering/method/engineering-workflow.md` — reporting a fix with evidence.
- `templates/debugging-report.md` — timeline, hypotheses and root cause format.
