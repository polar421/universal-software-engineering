---
title: "Advanced Python: runtime internals, concurrency and native integration"
topic: "languages/python/advanced-python"
scope: "How CPython executes, allocates and runs concurrently, and how to design extensions, profiling and packaging for production"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.python.org/3/c-api/
  - https://docs.python.org/3/library/asyncio.html
  - https://peps.python.org/pep-0703/
  - https://peps.python.org/pep-0684/
  - https://pyo3.rs/
  - https://cython.readthedocs.io/
  - https://packaging.python.org/en/latest/specifications/pyproject-toml/
related:
  - references/languages/families/advanced-multi-language.md
  - references/languages/cpp/advanced-c-cpp.md
  - references/languages/python/python.md
  - references/engineering/performance/performance.md
---

# Advanced Python

Python is easy to start and hard to make predictable. The interpreter hides
reference counting, allocation, bytecode dispatch and the global interpreter lock
behind syntax; those mechanisms reappear as memory growth, event-loop stalls,
extension crashes and packaging failures. This page covers them and the decisions
that depend on them. For environments, layout and a first package, read
`references/languages/python/python.md`.

**Coverage level 4 (specialist mastery).** CPython internals, concurrency, native
boundaries, profiling and distribution. Not every interpreter or platform was
executed here; version-sensitive behaviour names the command that checks it.

## Contents

[When to use](#when-to-use-this-page) · [Execution model](#cpython-execution-model) · [Memory](#memory-reference-counts-cycles-and-arenas) · [GIL](#the-gil-and-free-threaded-cpython) · [Concurrency](#choosing-a-concurrency-model) · [asyncio](#asyncio-internals-and-production-patterns) · [Multiprocessing](#multiprocessing-and-subinterpreters) · [Extensions](#native-extensions) · [Profiling](#memory-and-performance-profiling) · [Packaging](#packaging-and-distribution) · [Native integration](#native-application-integration) · [Failure modes](#failure-modes) · [Verification](#verification)

## When to use this page

- A service consumes memory without an obvious leak, or latency spikes under load.
- Threads, `asyncio` or processes were chosen by habit rather than by workload.
- A C, Cython, PyO3 or cffi extension must release the GIL safely.
- A wheel works on the build machine and fails on a user's machine.
- Python must be embedded in a native application or driven by a GUI loop.
- Read `references/languages/families/advanced-multi-language.md` for choosing a boundary and
  `references/engineering/performance/performance.md` for general measurement discipline.

## CPython execution model

CPython compiles a module to bytecode once, caches it in `__pycache__`, and
executes it on a stack machine. It optimises little because the dynamic object
model makes static assumptions unsafe; performance work targets bytecode
operations, C calls and locality, not code generation.

A frame represents one executing code object. Since CPython 3.11 frames are
materialised when needed (traceback, `sys._getframe`, debugger) rather than
allocated for every call. Frame locals are a snapshot: writing to
`frame.f_locals` does not reliably update fast locals.

Code objects are immutable and shareable; frames hold locals and the value stack
and are retained by tracebacks; thread state is per attached OS thread, while
interpreter state (modules, builtins, import state) is per (sub)interpreter.

Bytecode changes between minor versions; tools that patch it or read frames must
pin CPython and test every upgrade. `python -X importtime` exposes startup cost.

## Memory: reference counts, cycles and arenas

Every object starts with a reference count. Assignment, argument passing and
container insertion increment it; rebinding and removal decrement it. At zero the
deallocator runs immediately. That deterministic destruction is why `with` blocks
work well, but it is not a tracing collector: cycles are invisible to counting, so
a generational collector scans container objects, young ones more often.

```python
import gc, sys
value = ["x" * 100]
print(sys.getrefcount(value))   # 2: binding plus argument temporary
alias = value
print(sys.getrefcount(value))   # 3
print(gc.get_threshold())       # (threshold0, threshold1, threshold2)
gc.collect()
gc.freeze()                     # exclude long-lived objects from future scans
```

`gc.freeze()` before `fork()` reduces a child's collection work and copy-on-write
traffic; it is not a leak fix. Small objects come from `pymalloc`, which carves
arenas into pools of fixed-size blocks (up to 512 bytes); larger ones use the
system allocator. `sys.getsizeof()` ignores referenced objects: a dict's size says
nothing about its keys. Use `tracemalloc` for Python allocations.

| Symptom | First check |
| --- | --- |
| RSS grows, `tracemalloc` flat | Native extension, fragmentation, mmap, arenas |
| Memory drops only after `gc.collect()` | Cycle accumulation; inspect referrers |

## The GIL and free-threaded CPython

In a standard build, one thread holds the GIL while executing Python bytecode. It
is released around blocking I/O and C calls that explicitly release it. Threads
therefore help network and disk work but not pure Python arithmetic: the OS
schedules threads, then they queue for one lock. Check the build with
`sys._is_gil_enabled()` and `sysconfig.get_config_var('Py_GIL_DISABLED')`.

A free-threaded build (`--disable-gil`, PEP 703) removes the GIL. It is a separate
binary with a different ABI tag; current CPython allows `PYTHON_GIL=0` on it. It is
not a free speedup: biased reference counting, per-object locks and immortal
objects add overhead, and single-threaded code can be slower.

The consequence for extensions is decisive. An extension that has not declared
free-threading support causes the interpreter to re-enable the GIL when imported
in current builds. Extensions opt in with the `Py_mod_gil` slot
(`Py_MOD_GIL_NOT_USED`) and must make their own state thread-safe. The C API
offers critical sections (`Py_BEGIN_CRITICAL_SECTION` / `Py_END_CRITICAL_SECTION`)
for protecting object state without a global lock.

| Build | CPU-bound threads help? | Extension ABI | Use when |
| --- | --- | --- | --- |
| Standard CPython | No | `cp3XX` | Default; widest compatibility |
| Free-threaded CPython | Yes, if thread-safe | `cp3XXt` | Audited CPU-bound threaded work |
| PyPy | JIT may remove the need; GIL remains | `cpyext` | Long-running pure-Python work |

PyPy rewards warm pure-Python loops and penalises C-extension tricks; GraalPy
offers JVM interop but is an evaluation target, not a drop-in replacement.

## Choosing a concurrency model

Choose from the workload and the failure you can tolerate, not the API you like.
The table assumes standard CPython; a free-threaded build changes row one.

| Workload | Mechanism | Why it works | Characteristic failure |
| --- | --- | --- | --- |
| Many network calls | `asyncio` | One thread waits on many sockets | One blocking call stalls everything |
| Blocking SDKs | Thread pool (`to_thread`) | GIL released during I/O | Unbounded pool, thread-local leakage |
| CPU-bound pure Python | Processes or native code | Separate interpreters or no GIL | Pickling cost, memory duplication |
| CPU-bound native code | Threads | Native code runs in parallel | Extension not actually releasing |
| Untrusted code | Process or subinterpreter | Memory and failure isolation | IPC and lifecycle complexity |

- Never mix `fork` with threads: a child inherits locks held by threads that no
  longer exist and can deadlock before running Python.
- Put timeouts at the boundary and propagate cancellation; a timeout that leaves
  work running is a resource leak with a nicer name.

## asyncio internals and production patterns

An event loop owns a selector (epoll/kqueue/IOCP), a ready queue and a timer heap.
Each iteration runs ready callbacks, computes the next deadline, waits for I/O,
then repeats. A `Task` drives a coroutine with `send()`/`throw()`; `await` yields
only when the awaited future is not already done. CPU work between awaits blocks
every other task on that loop.

```python
import asyncio

async def produce(queue, count):
    for item in range(count):
        await queue.put(item)      # blocks at maxsize
    await queue.put(-1)

async def consume(queue):
    seen = []
    while (item := await queue.get()) != -1:
        seen.append(item)
        queue.task_done()
    return seen

async def main():
    queue = asyncio.Queue(maxsize=8)
    async with asyncio.TaskGroup() as group:
        group.create_task(produce(queue, 100))
        result = await asyncio.wait_for(consume(queue), timeout=5)
    print(len(result))

asyncio.run(main())
```

- **TaskGroup** (3.11+) cancels siblings when one task raises and raises an
  `ExceptionGroup`. That is structured concurrency: no orphan tasks.
- **`gather`** waits for all awaitables and propagates the first exception, but
  does *not* cancel the rest. Use a TaskGroup when failure must cancel siblings.
- **Cancellation** raises `CancelledError` (a `BaseException`). A bare `except:`
  swallows it and breaks timeouts; clean up in `finally` and re-raise.
- **Blocking calls** move off the loop: `await asyncio.to_thread(fn, *args)` for a
  blocking function, an async driver for a database, or a process pool for CPU
  work. One `time.sleep` in a handler is a global outage under load.
- **Backpressure** is a bounded queue plus a producer that awaits `put`. An
  unbounded queue is a buffer that grows until the process dies.
- **Shutdown** cancels tasks, awaits termination with a timeout, closes async
  generators, then stops the loop; `asyncio.Runner` owns repeated `run()` calls.

## Multiprocessing and subinterpreters

`multiprocessing` gives separate interpreters with separate GILs and memory. The
price is serialisation, startup and platform-specific start methods.

| Start method | Platform | Behaviour | Use when |
| --- | --- | --- | --- |
| `spawn` | All | Fresh interpreter, imports main | Portable default; safe with threads |
| `fork` | Linux/macOS | Copies the parent | Short-lived Unix workers, no threads |
| `forkserver` | Linux/macOS | Server forks from a clean process | Long-lived pools avoiding fork+threads |

```python
import multiprocessing as mp

def square(value): return value * value

if __name__ == "__main__":          # required for spawn and forkserver
    with mp.get_context("spawn").Pool(4) as pool:
        print(pool.map(square, range(8), chunksize=2))
```

- Guard startup with `if __name__ == "__main__":`; without it, spawn re-imports the
  module and recursively creates workers.
- Arguments and results must be picklable. Lambdas, local classes, sockets and
  locks are not. A bound method pickles its instance; keep it small.
- `Manager` proxies are convenient and slow. Use shared memory or return arrays
  for large data; `shared_memory` avoids the copy at the cost of explicit lifetime.

Subinterpreters give separate module state and, since PEP 684, a per-interpreter
GIL in CPython 3.12+; PEP 734 adds `concurrent.interpreters` in 3.14. They are
lighter than processes but stricter: extensions must declare multiple-interpreter
support, and many do not. Check the target interpreter before designing around them.

## Native extensions

| Strategy | Best for | Ownership | Main risk |
| --- | --- | --- | --- |
| `ctypes` | One C function, no build step | Caller | Wrong signature crashes |
| `cffi` ABI mode | Existing shared library | Caller/library contract | Runtime lookup failure |
| CPython C API | Maximum control | Manual refcounts | Use-after-free, ABI coupling |
| Cython | Typed loops, gradual port | Generated refcounts, `nogil` | Hidden copies, build complexity |
| pybind11/nanobind | C++ libraries | RAII wrappers | Compile time, binary size |
| PyO3 + maturin | Rust extension or core | Rust ownership + `Bound` | Toolchain, ABI features |
| Subprocess | Isolation, another runtime | Process boundary | IPC, deployment |

### CPython C API: ownership rules

Every `PyObject *` is a **new reference** (you own a count) or a **borrowed
reference** (you own nothing). Returning a borrowed reference where a new one is
promised is the classic use-after-free.

```c
#define PY_SSIZE_T_CLEAN
#include <Python.h>

static PyObject *join_words(PyObject *self, PyObject *args) {
    PyObject *words = NULL;                         /* borrowed from args */
    if (!PyArg_ParseTuple(args, "O!", &PyList_Type, &words)) return NULL;
    PyObject *sep = PyUnicode_FromString(" ");       /* new reference */
    if (!sep) return NULL;
    PyObject *result = PyUnicode_Join(sep, words);   /* new reference */
    Py_DECREF(sep);
    return result;                                   /* transfer ownership */
}
```

- Check every allocation for `NULL` and return with an exception set.
- `Py_DECREF` exactly once per owned reference; `Py_XDECREF` for nullable.
- Do not decref a borrowed reference. `PyList_GET_ITEM` borrows;
  `PySequence_GetItem` returns a new reference.
- Never call the Python API without the GIL. Release it only around blocking work
  with `Py_BEGIN_ALLOW_THREADS` / `Py_END_ALLOW_THREADS`, and re-acquire before
  touching Python objects.
- Do not let C++ exceptions or Rust panics cross the C frame; catch and convert.

The limited API (`Py_LIMITED_API`) produces the stable ABI (`abi3`: one wheel over
several CPython versions) with a restricted API. A normal wheel is ABI-tied.

### Cython and PyO3

Cython compiles a typed dialect to C. Declare C types, avoid Python object
operations inside `nogil`, and inspect the generated C when a loop does not get
faster; a hidden conversion reacquires the GIL.

```cython
# fastmath.pyx
def sum_squares_nogil(double[::1] values):
    cdef Py_ssize_t i
    cdef double total = 0.0
    with nogil:
        for i in range(values.shape[0]):
            total += values[i] * values[i]
    return total
```

`prange` parallelises only genuinely independent loops and only when OpenMP is
enabled. Typed memoryviews avoid per-element boxing; a Python list inside the loop
does not.

PyO3 wraps the API in Rust ownership. Current PyO3 uses `Bound<'py, T>`: the
`Python<'py>` token proves the GIL is held, and handles cannot outlive it.

```rust
use pyo3::prelude::*;

#[pyfunction]
fn add(a: i64, b: i64) -> i64 { a + b }

#[pymodule]
fn fastmath(m: &Bound<'_, PyModule>) -> PyResult<()> {
    m.add_function(wrap_pyfunction!(add, m)?)?;
    Ok(())
}
```

Declare maturin as the build backend in `pyproject.toml`.

For long-running native code, release the GIL with `Python::allow_threads` around
work that does not touch Python objects. Free-threaded support in PyO3 depends on
its version and features; check the guide rather than assuming.

## Memory and performance profiling

Measure in this order: workload, baseline, profile, hypothesis, change, re-measure
on the same machine and input. A profile from a different workload is a different
program.

```bash
python3 -X tracemalloc=20 -m your_module
py-spy record -o profile.svg --pid 1234 --duration 30
python3 -X perf -m your_module            # CPython 3.12+
perf record -F 999 -g -- python3 -X perf -m your_module
```

- `cProfile` counts calls deterministically, but its overhead distorts I/O and
  short functions. Use it for call counts, not absolute time.
- Sampling profilers answer where time goes with low overhead, but need symbols;
  stripped extensions produce unusable stacks.
- `tracemalloc` sees Python allocations, not `malloc` in extensions. Pair it with
  a memray-class allocator profiler when native libraries are involved.

High-yield changes, in order: remove O(n²) work and repeated I/O; batch database
calls; use `array`/NumPy/Polars for arrays of numbers; add `__slots__` only where
millions of instances justify it; move only the proven hot loop to native code.

## Packaging and distribution

A wheel is built; an sdist is source the consumer builds. Binary wheels are
tag-specific (`manylinux_2_28_x86_64`, `musllinux_1_2_x86_64`, `win_amd64`).

| Tag | Means | Built with |
| --- | --- | --- |
| `manylinux_2_28_x86_64` | glibc 2.28+, x86-64 | manylinux container or `cibuildwheel` |
| `win_amd64` | 64-bit Windows | Windows + MSVC |
| `cp312-abi3-*` | Stable ABI, CPython 3.12+ | `Py_LIMITED_API` build |

```toml
[build-system]
requires = ["hatchling"]
build-backend = "hatchling.build"

[project]
name = "acme"
version = "1.4.0"
requires-python = ">=3.10"

[project.scripts]
acme = "acme.cli:main"
```

- Test the wheel, not the source tree: clean environment, different working
  directory, package data and console scripts.
- `auditwheel repair` bundles non-system libraries and rewrites the tag. `abi3` is
  a compatibility decision, not a universal upgrade; it limits the API.
- `zipapp` produces one archive for pure Python but still needs an interpreter.
- PyInstaller bundles an interpreter; hidden imports, data files and one-file
  extraction are the usual failures. Nuitka compiles to C and can produce a
  standalone directory; builds are long and paths still need testing.

## Native application integration

**Embedding.** Initialise with `PyConfig` and `Py_InitializeFromConfig`, set module
paths explicitly, and keep GIL state correct on every calling thread.

```c
#include <Python.h>
int main(void) {
    PyConfig config;
    PyConfig_InitPythonConfig(&config);
    PyStatus status = Py_InitializeFromConfig(&config);
    PyConfig_Clear(&config);
    if (PyStatus_Exception(status)) return 1;
    PyGILState_STATE state = PyGILState_Ensure();
    PyRun_SimpleString("import sys; print(sys.version)");
    PyGILState_Release(state);
    return Py_FinalizeEx() < 0 ? 1 : 0;
}
```

```bash
cc embed.c $(python3-config --embed --cflags --ldflags) -o embed
```

Every native thread calling Python must hold the GIL via `PyGILState_Ensure`/
`Release` or an explicit thread state. Do not call `Py_FinalizeEx` while other
threads may still use the interpreter. A crash in an extension takes down the
host, so isolate untrusted Python in a subprocess when that is unacceptable.

**GUI event loops.** GTK's GLib loop and Qt's loop want the main thread, so
`asyncio.run()` there blocks the UI. Run asyncio in a background thread and
marshal results with `GLib.idle_add` or a Qt signal, or keep the UI synchronous
with a worker. Never call widgets from the asyncio thread; native threads calling
Python must acquire the GIL.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Loop latency grows, CPU low | Blocking call in a coroutine | `to_thread` or an async client |
| Threads do not speed up arithmetic | GIL serialises bytecode | Processes, native code, free-threaded build |
| Child hangs before first line | `fork` after threads, inherited lock | `spawn`/`forkserver`; never fork threaded |
| Free-threaded build crashes in extension | Extension state not thread-safe | Audit, declare `Py_mod_gil`, or use GIL build |

## Verification

```bash
python3 -c "import sys, sysconfig; print(sysconfig.get_config_var('Py_GIL_DISABLED'), getattr(sys, '_is_gil_enabled', lambda: 'n/a')())"
python3 -m pytest -q
python3 -X tracemalloc=10 -m your_module --self-test
python3 -m build && python3 -m venv /tmp/wheelcheck && /tmp/wheelcheck/bin/pip install dist/*.whl
```

The asyncio queue example above ran on CPython 3.14.10. A clean start is not proof
of shutdown correctness: run the embedded or extension path twice, once with
`PYTHONMALLOC=debug` and once with `PYTHONDEVMODE=1`; for free-threading, compare
both builds for correctness and single-thread speed.

Written against CPython 3.12–3.15 behaviour. Free-threading, subinterpreter APIs
and the default multiprocessing start method are the details most likely to
change; confirm with the commands above.

## Sources

- CPython C API: <https://docs.python.org/3/c-api/>
- `asyncio`: <https://docs.python.org/3/library/asyncio.html>
- PEP 703, optional GIL: <https://peps.python.org/pep-0703/>
- PEP 684, per-interpreter GIL: <https://peps.python.org/pep-0684/>
- PEP 734, `concurrent.interpreters`: <https://peps.python.org/pep-0734/>
- PyO3: <https://pyo3.rs/>
- Cython: <https://cython.readthedocs.io/>
- `pyproject.toml`: <https://packaging.python.org/en/latest/specifications/pyproject-toml/>

## Related

- `references/languages/python/python.md` — environment, layout, typing and packaging.
- `references/languages/families/advanced-multi-language.md` — PyO3, C ABI, UniFFI or sidecar.
- `references/languages/cpp/advanced-c-cpp.md` — ownership and ABI rules for extensions.
- `references/engineering/performance/performance.md` — benchmarking and regression discipline.
