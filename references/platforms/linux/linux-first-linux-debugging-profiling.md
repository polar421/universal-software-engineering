---
title: "Linux debugging and profiling"
topic: "platforms/linux/linux-first-linux-debugging-profiling"
scope: "GDB, core dumps, perf, sysprof, sanitizers, strace and valgrind availability, profiling interpretation and evidence limits"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://sourceware.org/gdb/documentation/
  - https://perf.wiki.kernel.org/
  - https://man7.org/linux/man-pages/man1/perf.1.html
  - https://www.kernel.org/doc/html/latest/admin-guide/coredump.html
  - https://github.com/GNOME/sysprof
related:
  - references/platforms/linux/linux-first-linux-native-testing.md
  - references/platforms/linux/linux-first-linux-hardware-gpu.md
  - references/engineering/debugging/advanced-debugging.md
  - references/engineering/performance/advanced-performance.md
  - labs/linux-platform-contract/README.md
---

# Linux debugging and profiling

Debugging starts with a reproducible failure and the right observation layer.
A crash needs a core dump and symbols; a hang needs stacks and lock state; a
slow path needs samples and a workload; a memory bug needs sanitizers or a
heap tool. Running `gdb` without symbols or `perf` without a workload produces
comforting output and little knowledge.

This page covers the tools available on a Linux-first workstation, how to read
their output, and what a short lab run does not prove.

## First facts

Collect before changing anything:

```bash
uname -a
cat /etc/os-release
ldd --version | head -1
gdb --version | head -1
perf --version
ulimit -c
cat /proc/sys/kernel/perf_event_paranoid
cat /proc/sys/kernel/core_pattern
```

On the evidence host, GDB and perf were available, `perf_event_paranoid` was
permissive enough to count task-clock, and `strace`/`valgrind` were not
installed. That is why the lab uses GDB and perf and does not claim strace or
valgrind evidence.

## GDB

Build with `-g` and without stripping symbols. A batch session can prove that
the debugger attaches and that symbols resolve:

```bash
gdb -q -batch \
  -ex 'break main' \
  -ex run \
  -ex 'info break' \
  --args ./build/platform-contract probe
```

Observed: breakpoint 1 at `main`, hit once, with source line information. This
is debugger usability evidence, not a crash diagnosis.

Useful commands:

| Command | Purpose |
| --- | --- |
| `run`, `bt`, `frame`, `info locals` | Reproduce and inspect a crash |
| `thread apply all bt` | Stacks for every thread |
| `info sharedlibrary` | Loaded libraries and symbol state |
| `x/16gx $rsp` | Raw stack words when symbols are missing |
| `catch syscall` | Stop at a syscall boundary |
| `set follow-fork-mode child` | Debug a child process |
| `generate-core-file` | Preserve state for later |
| `py-bt` | Python stack in a mixed process |

A release binary should publish separate debug symbols (debuginfo packages,
`.debug` files or a symbol server). Stripping the binary without keeping
symbols makes production crashes much harder to diagnose.

## Core dumps

Check `core_pattern` and the size limit. A systemd-coredump setup stores cores
in the journal and under `/var/lib/systemd/coredump`; `coredumpctl` lists them:

```bash
coredumpctl list
coredumpctl info <pid>
coredumpctl debug <pid>
```

A core dump can contain secrets and personal data. Restrict access, set a
retention policy and delete it when the investigation ends. Do not attach a
production core to a public issue without reviewing it.

## perf

`perf stat` counts events for a command; `perf record` samples stacks for a
workload. Start with a deterministic command:

```bash
perf stat -e task-clock,context-switches,page-faults \
  ./build/platform-contract selftest /tmp/pc-perf
perf record -g -- ./build/platform-contract selftest /tmp/pc-perf
perf report --stdio --percent-limit 1
```

Observed `perf stat`: 0.60 ms task-clock and 0 context switches for the tiny
selftest. That is a measurement of a short process, not a performance
benchmark. A benchmark needs a representative workload, warm-up, repeated
runs, variance and a comparison baseline.

Permissions matter. If `perf_event_paranoid` denies access, do not silently
change a system-wide setting for a test. Use a user-scoped measurement that is
allowed, run in a disposable environment with the required capability, or
report the limitation.

## sysprof

Sysprof is a system-wide sampling profiler for Linux desktops. It records CPU
samples, callchains and some kernel/desktop markers. It needs access to perf
events and, for full system data, elevated privileges. On this host the CLI was
not installed, so no sysprof run is claimed.

For a desktop app, sysprof is often more useful than a microbenchmark because
it shows the app, toolkit, compositor and kernel in one timeline. Use it to
find stalls, not to produce a single headline number.

## Sanitizers and memory tools

Compiler sanitizers are the first choice for memory and undefined-behaviour
bugs because they instrument the build:

```bash
cc -fsanitize=address,undefined -fno-omit-frame-pointer -g ...
```

ASan detects use-after-free, buffer overflow and leaks; UBSan detects some
undefined behaviour; TSan detects data races but cannot be combined with ASan.
A sanitizer build is slower and has different memory behavior. Keep it as a
separate CI job, not the only release build.

Valgrind is useful when recompilation is impossible, but it was not installed
on the host and is much slower. Do not claim a Valgrind run because a page
mentions it.

## strace and syscall tracing

`strace` shows syscalls, paths and errors. It is excellent for "which file is
it opening?" and "why is this permission denied?" It is not installed on the
evidence host, so the lab uses application output and GDB instead. If it is
available:

```bash
strace -f -e trace=file,network -s 256 ./app
strace -f -c ./app
```

`strace -c` summarizes syscall time, not application CPU time. A process that
spends most time in `read` may be waiting on a disk, a socket or a lock, not
"slow in read".

## Profiling interpretation

| Observation | Possible meaning | Next step |
| --- | --- | --- |
| High task-clock, flat profile | CPU-bound loop or missing optimization | Measure with representative input; inspect hot functions |
| High context switches | Lock contention, excessive threads, I/O wait | Check run queue, futexes, thread counts |
| Many page faults | Cold start, large allocations, swapping | Separate first-run from steady state |
| Samples in `read`/`poll` | Waiting on I/O or events | Measure latency, not CPU; trace the source |
| Samples in `malloc`/`free` | Allocation churn | Use a heap profiler; reduce allocations |
| No symbols | Stripped binary or missing debuginfo | Install debug symbols; rebuild with `-g` |
| perf permission denied | `perf_event_paranoid` or container capability | Use allowed scope; do not weaken host policy casually |

## Debugging a desktop app

For a GUI bug, capture:

- session type, compositor, toolkit and backend;
- renderer and GPU driver;
- exact window size, scale factor and theme;
- application logs with timestamps;
- a screenshot or screen recording if visual;
- a minimal reproduction and whether it happens under XWayland.

A stack trace from a GUI event loop may show the toolkit rather than the
application. Check the application's callback and state, not only the deepest
frame. For Wayland protocol errors, `WAYLAND_DEBUG=1` produces a large but
useful trace; filter it.

## Workflow

1. Reproduce the failure with a fixed command, environment and input; capture
   the exit status and logs before changing anything.
2. Confirm symbols and build IDs (`file`, `readelf -n`) and install the matching
   debug package if the binary is stripped.
3. Use GDB in batch mode for a controlled breakpoint or backtrace; store the
   command file with the transcript.
4. Use `perf stat` for counters and `perf record`/`perf report` for a profile;
   keep the workload and sample rate in the record.
5. Add sanitizers or `strace` only for the question they answer; each changes
   timing and is not a production benchmark.
6. Record the tool versions, kernel, command and observed output, and state
   which profiling surface was not exercised.

## Failure modes

| Symptom | Cause | Check |
| --- | --- | --- |
| `No symbol table` | Stripped binary | Install debuginfo or rebuild with `-g` |
| Core file absent | `ulimit -c 0`, no coredump handler or permission | `ulimit -c`, `core_pattern`, `coredumpctl` |
| `perf` says permission denied | `perf_event_paranoid` or container seccomp | Check sysctl and capabilities; report limitation |
| Profile has no app frames | Missing symbols or wrong process | `perf report`; check PID and build ID |
| Sanitizer run passes but release crashes | Different optimization/layout or untested path | Reproduce release build with symbols; use ASan separately |
| Debugger changes timing | Heisenbug | Use logging/tracing, stress loops, or record/replay |
| `strace` slows app dramatically | Syscall overhead | Use `-c` or targeted filtering; compare without tracing |

## Validation

```bash
cd labs/linux-platform-contract
make all
tmp=$(mktemp -d)
gdb -q -batch -ex 'break main' -ex run -ex 'info break' \
  --args ./build/platform-contract probe
perf stat -e task-clock,context-switches \
  ./build/platform-contract selftest "$tmp"
rm -rf "$tmp"
```

Observed: GDB resolved `main` and hit the breakpoint; perf counted task-clock
and context switches. The lab did not produce a core dump, profile a real
workload, or run a memory sanitizer. Those remain unexecuted.

## Sources and related pages

- GDB documentation: https://sourceware.org/gdb/documentation/
- perf wiki: https://perf.wiki.kernel.org/
- `perf(1)`: https://man7.org/linux/man-pages/man1/perf.1.html
- Kernel coredump documentation: https://www.kernel.org/doc/html/latest/admin-guide/coredump.html
- sysprof: https://github.com/GNOME/sysprof
- `references/engineering/debugging/advanced-debugging.md`
- `references/engineering/performance/advanced-performance.md`
- `labs/linux-platform-contract/README.md`
