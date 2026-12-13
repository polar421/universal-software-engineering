---
title: "Python: packaging, typing, concurrency and distribution"
topic: "languages/python/python"
scope: "How Python projects are structured, packaged, typed and shipped, and where the interpreter model changes the design"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://docs.python.org/3/
  - https://packaging.python.org/en/latest/
  - https://docs.astral.sh/uv/
  - https://docs.pytest.org/en/stable/
  - https://mypy.readthedocs.io/en/stable/
  - https://pyo3.rs/
related:
  - references/languages/rust/rust-async-and-ffi.md
  - references/engineering/databases/data-engineering.md
  - references/engineering/ai/ml-and-inference.md
  - references/engineering/testing/testing.md
---

# Python

Python's strength is the speed from an idea to working code, plus an ecosystem
that covers nearly every domain. Its cost is that packaging, environment
management and runtime performance are all easy to get subtly wrong, and a
project that works on one machine can fail on another because of an interpreter
version, a missing wheel, a shadowed module or a C library. This page focuses on
the parts that decide whether a Python project is maintainable and shippable:
project layout, dependency resolution, typing, concurrency and distribution.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The interpreter model](#the-interpreter-model)
- [Installing Python and managing versions](#installing-python-and-managing-versions)
- [Virtual environments and dependencies](#virtual-environments-and-dependencies)
- [Project layout and pyproject.toml](#project-layout-and-pyprojecttoml)
- [Packaging and publishing](#packaging-and-publishing)
- [Imports and the module system](#imports-and-the-module-system)
- [Typing that earns its keep](#typing-that-earns-its-keep)
- [Concurrency and async](#concurrency-and-async)
- [Native extensions](#native-extensions)
- [Testing and quality tools](#testing-and-quality-tools)
- [Performance work](#performance-work)
- [Distributing applications](#distributing-applications)
- [Linux and Windows differences](#linux-and-windows-differences)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Starting a Python project that must be installable, testable and deployable by
  someone other than its author.
- Diagnosing `ModuleNotFoundError`, dependency conflicts, broken console
  scripts, or a package that installs from source on one machine only.
- Choosing between threads, processes and `asyncio` for a workload.
- Adding type checking or native extensions without rewriting the codebase.
- Packaging a CLI or desktop tool for Linux and Windows users.
- For data pipelines and notebooks read `references/engineering/databases/data-engineering.md`;
  for model training and inference read `references/engineering/ai/ml-and-inference.md`.

## The interpreter model

CPython compiles source to bytecode, caches it in `__pycache__`, and executes it
on a virtual machine. Objects are reference-counted; a cycle collector handles
reference cycles. The global interpreter lock (GIL) allows only one thread to
execute Python bytecode at a time in a standard build, which is why threads help
with I/O but not with CPU-bound Python.

Recent CPython releases include a free-threaded build that removes the GIL, but
it is a separate build with different ABI and performance characteristics. Check
what the interpreter actually is before designing around it:

```bash
python3 -VV
python3 -c "import sys; print(sys._is_gil_enabled() if hasattr(sys, '_is_gil_enabled') else 'gil build')"
python3 -c "import sysconfig; print(sysconfig.get_config_var('Py_GIL_DISABLED'))"
```

Third-party extension modules must be built for the free-threaded ABI; an
extension built for the standard ABI will not load. Do not assume the free-
threaded build is a drop-in performance win: single-threaded throughput can be
lower, and library support varies.

PyPy is a viable alternative for long-running, pure-Python CPU work; it is not a
good fit for code that depends on CPython C extensions or precise memory
behaviour.

## Installing Python and managing versions

Use the interpreter your target platform supports, and pin the minor version in
the project metadata. As of 2026-12-04 the current stable line is Python 3.15
(3.15.2 released 2026-10-25), with 3.14 and 3.13 still supported; check
python.org for the current support matrix before choosing a floor.

```bash
# Arch / CachyOS / Manjaro - current interpreter
sudo pacman -S python python-pip

# Debian / Ubuntu - versioned packages are more predictable than `python3`
sudo apt install python3 python3-venv python3-pip

# Fedora
sudo dnf install python3 python3-pip

# Windows (PowerShell)
winget install Python.Python.3.15

# Per-project versions, any OS
curl -LsSf https://astral.sh/uv/install.sh | sh
uv python install 3.15
uv python pin 3.15
```

`uv` is a fast resolver, installer and environment manager; `pyenv` is a
long-standing alternative for building interpreters from source. Do not install
project dependencies into the system interpreter. On Debian and Ubuntu,
`python3 -m pip install` outside a virtual environment is blocked by
PEP 668 ("externally managed environment"), and overriding it with
`--break-system-packages` is how system tools get broken.

## Virtual environments and dependencies

A virtual environment is a directory with its own interpreter symlink and
`site-packages`. It isolates imports, not the operating system: native libraries
still come from the host.

```bash
# Standard library only
python3 -m venv .venv
source .venv/bin/activate          # Linux / macOS / WSL
.venv\Scripts\Activate.ps1         # Windows PowerShell
python -m pip install -U pip

# uv workflow (recommended for new projects)
uv venv --python 3.15
uv add requests "pydantic>=2,<3"
uv add --dev pytest ruff mypy
uv sync --frozen
uv run pytest
```

Commit the lockfile (`uv.lock`, `poetry.lock`, `pdm.lock` or a compiled
`requirements.txt`) for applications; libraries usually commit only the
constraints and let consumers resolve. A lockfile that is not used in CI is
decoration.

Dependency declarations belong in `pyproject.toml`:

```toml
[project]
name = "acme-tool"
version = "0.1.0"
requires-python = ">=3.12"
dependencies = [
  "httpx>=0.27,<1",
  "pydantic>=2.7,<3",
]

[project.optional-dependencies]
dev = ["pytest>=8", "ruff>=0.6", "mypy>=1.11"]

[project.scripts]
acme = "acme.cli:main"
```

Avoid unbounded dependencies (`requests`) in applications. An upper bound on the
next major version (`httpx>=0.27,<1`) prevents a surprise breaking release while
still allowing patches. For libraries, broad ranges are preferable; your users
will resolve them.

## Project layout and pyproject.toml

Use a `src/` layout. It prevents the current working directory from shadowing
the installed package, which is the cause of many "works in the repo, fails when
installed" bugs.

```text
pyproject.toml
uv.lock
README.md
src/
  acme/
    __init__.py
    __main__.py
    cli.py
    core.py
tests/
  test_core.py
  conftest.py
```

```toml
[build-system]
requires = ["hatchling"]
build-backend = "hatchling.build"

[tool.hatch.build.targets.wheel]
packages = ["src/acme"]

[tool.pytest.ini_options]
testpaths = ["tests"]
addopts = "-ra --strict-markers"

[tool.ruff]
line-length = 100
target-version = "py312"

[tool.ruff.lint]
select = ["E", "F", "I", "B", "UP", "SIM", "RUF"]

[tool.mypy]
python_version = "3.12"
strict = true
warn_unused_ignores = true
```

`hatchling`, `setuptools`, `flit-core`, `poetry-core` and `maturin` are all
valid backends; pick one and keep it. The backend only matters at build time,
but a missing `[build-system]` means pip falls back to legacy setuptools
behaviour, which is a common source of unreproducible builds.

## Packaging and publishing

A **wheel** is a built distribution (a zip with metadata and files). An **sdist**
is a source archive that requires a build step on the consumer's machine. Wheels
are preferred because they avoid compiling and because they can carry binary
extensions.

```bash
python -m build                 # produces dist/*.whl and dist/*.tar.gz
python -m twine check dist/*
python -m twine upload --repository testpypi dist/*
```

For binary wheels, the platform tag matters: `manylinux` for glibc-based Linux,
`musllinux` for Alpine, `macosx_*` for macOS, `win_amd64` for Windows. Building
a wheel on a modern glibc host and uploading it as `manylinux` can produce a
package that fails on older systems; use the manylinux container images or
`cibuildwheel` so the ABI target is explicit. `abi3` wheels work across a range
of CPython versions but restrict the C API you may use.

Do not publish a package that cannot be installed from its sdist alone. Test both:

```bash
python -m venv /tmp/inst && /tmp/inst/bin/pip install dist/acme_tool-0.1.0.tar.gz
```

## Imports and the module system

`sys.path` decides what `import acme` resolves to: the script directory (or
current directory for `-c`), `PYTHONPATH`, the standard library, then
`site-packages`. A file named `random.py` or `typing.py` in the working
directory shadows the standard library and produces bizarre errors.

Rules that prevent most import bugs:

- Run modules with `python -m package.module`, not by path, so package-relative
  imports work and `__name__` is what the code expects.
- Use absolute imports inside a package (`from acme.core import parse`), not
  implicit relative imports.
- Put the executable entry point in `__main__.py` or a console script; keep
  import-time side effects out of `__init__.py`.
- Namespace packages (directories without `__init__.py`) are valid but make
  packaging and tooling harder; use them deliberately.
- An editable install (`pip install -e .`, `uv sync`) points at the source tree;
  it is for development, not a deployment artifact.

## Typing that earns its keep

Type hints are optional at runtime and checked by external tools. They pay off
at module boundaries, in data models, and anywhere a refactor would otherwise
require running the whole application to find a wrong attribute name.

```python
from collections.abc import Iterable, Sequence
from typing import Protocol, TypedDict

class Repository(Protocol):
    def get(self, key: str) -> bytes | None: ...

class UserRow(TypedDict):
    id: int
    email: str
    active: bool

def active_emails(rows: Iterable[UserRow]) -> list[str]:
    return [row["email"] for row in rows if row["active"]]
```

`Protocol` gives structural typing (the implementation does not need to inherit),
`TypedDict` types dictionary shapes from JSON, and `Literal` narrows string
constants. `Any` disables checking; prefer `object` plus narrowing, or a
`Protocol`. `cast()` is an assertion, not a conversion; every cast is a place
where the checker can no longer help.

Run the checker in CI with the same Python version and dependency set as
production:

```bash
mypy src
pyright src
```

Runtime validation is a separate concern. `pydantic` (or `attrs` with validators)
validates untrusted input at the boundary; type hints alone do not reject a
malformed JSON payload.

## Concurrency and async

| Workload | Mechanism | Why |
| --- | --- | --- |
| Network or disk I/O, many waiters | `asyncio` or threads | Waiting releases the GIL |
| CPU-bound pure Python | `multiprocessing` or native code | The GIL serialises bytecode |
| CPU-bound in a C extension that releases the GIL | Threads | The extension can run in parallel |
| Mixed I/O with a large legacy blocking library | Thread pool via `asyncio.to_thread` | Keeps the event loop responsive |

```python
import asyncio

async def fetch_all(urls: list[str]) -> list[bytes]:
    async with httpx.AsyncClient(timeout=10) as client:
        async def one(url: str) -> bytes:
            response = await client.get(url)
            response.raise_for_status()
            return response.content
        async with asyncio.TaskGroup() as group:
            tasks = [group.create_task(one(url)) for url in urls]
    return [task.result() for task in tasks]
```

`TaskGroup` cancels siblings when one fails, which is usually the behaviour you
want. For independent failures use `asyncio.gather(..., return_exceptions=True)`
and inspect the results. Never call `time.sleep`, `requests.get` or a blocking
database driver directly on the event loop; use `await asyncio.to_thread(...)`
or an async driver.

Cancellation is cooperative: a coroutine that catches `BaseException` or loops
without awaiting cannot be cancelled. Put timeouts at the boundary
(`asyncio.timeout(...)`) and let them propagate.

## Native extensions

| Approach | Use when | Cost |
| --- | --- | --- |
| `ctypes` | Calling a small C ABI function | Manual marshalling, easy to crash the interpreter |
| `cffi` | Larger C APIs, ABI or API mode | Extra build dependency |
| CPython C API | Maximum control, existing C code | Version-specific, reference counting |
| `pybind11` / `nanobind` | C++ libraries | Compile time, binary size |
| PyO3 + `maturin` | Rust extension | Rust toolchain, but memory safety |
| Subprocess | Isolation and language freedom | IPC overhead, deployment complexity |

Extension modules bind to a CPython ABI. A wheel built for 3.12 does not load in
3.13 unless it uses the stable ABI (`abi3`) or is rebuilt. This is why binary
wheels are published per Python version and platform, and why "just build from
source" is not a distribution strategy for end users without compilers.

## Testing and quality tools

pytest is the default. Use fixtures for setup, `tmp_path` for filesystem tests,
`monkeypatch` for environment and attributes, and `parametrize` for input
matrices.

```python
import pytest
from acme.core import parse_port

@pytest.mark.parametrize("raw,expected", [("80", 80), ("65535", 65535)])
def test_valid_ports(raw: str, expected: int) -> None:
    assert parse_port(raw) == expected

@pytest.mark.parametrize("raw", ["0", "65536", "http", ""])
def test_invalid_ports(raw: str) -> None:
    with pytest.raises(ValueError):
        parse_port(raw)
```

For property-based tests, Hypothesis generates inputs and shrinks failures; it
finds edge cases that example tests miss, especially in parsers and arithmetic.
Use `pytest-cov` for coverage but read it as a map of untested code, not a
quality score.

Formatting and linting are one toolchain now: `ruff format` and `ruff check`
replace Black, isort and Flake8 for most projects. Run them in pre-commit and
CI; a formatting diff in a feature PR is noise that hides the real change.

## Performance work

Measure before changing anything:

```bash
python -m cProfile -o profile.out -m acme
python -m pstats profile.out
py-spy top -- python -m acme
py-spy record -o profile.svg -- python -m acme
python -X importtime -c "import acme" 2> imports.txt
```

`cProfile` has high overhead but shows call counts; `py-spy` samples a running
process without modifying it, which is what you want in production. `memray` or
`tracemalloc` finds allocation growth; a memory leak in Python is usually a
global cache, a registry, a closure, or an object kept alive by a traceback.

Common wins, in order: replace repeated attribute lookups in tight loops with
locals; avoid building large strings with `+=` in a loop (`"".join(parts)`);
use `__slots__` or dataclasses with `slots=True` for millions of small objects;
batch database calls instead of N+1; move CPU-heavy inner loops to NumPy,
Polars or a native extension. Micro-optimising code that accounts for 2% of
runtime is the usual waste.

## Distributing applications

- **Library**: wheel + sdist on PyPI, with a console script entry point.
- **CLI for developers**: `pipx install acme` or `uv tool install acme` keeps it
  isolated from the project environment.
- **Standalone binary**: PyInstaller, Nuitka or Briefcase bundle the interpreter;
  expect a large artifact and per-platform builds. Test on a machine without
  Python installed.
- **Desktop app**: Briefcase (native installers) or a web UI in a native shell;
  Tkinter is available but looks dated on Linux and HiDPI.
- **Service**: container with a pinned base image, non-root user, and a
  `HEALTHCHECK` that exercises a real endpoint.

A zipapp (`python -m zipapp`) is a portable single file for pure-Python tools
but still requires an installed interpreter.

## Linux and Windows differences

| Area | Linux | Windows |
| --- | --- | --- |
| Paths | Case-sensitive, `/` | Case-insensitive by default, `\`, drive letters |
| Default encoding | UTF-8 on modern distributions | UTF-8 mode may be off; be explicit |
| Multiprocessing start | `fork` (default on Linux) | `spawn`; module-level code re-imports |
| Signals | `SIGTERM`, `SIGINT` | Limited; console control events |
| File locking | `fcntl.flock` (advisory) | `msvcrt.locking`; different semantics |
| Long paths | No practical limit | 260-character limit unless enabled |
| Shell invocation | `/bin/sh`, quoting rules | `cmd.exe` or PowerShell, different quoting |
| Packaging | manylinux/musllinux wheels | `win_amd64` wheels, VC++ runtime |

Use `pathlib.Path` everywhere, pass `encoding="utf-8"` explicitly, and never
build shell commands as strings. `subprocess.run(["tool", arg], check=True)` is
the safe default; `shell=True` with interpolated input is a command-injection
vulnerability. On Windows, `multiprocessing` re-imports the main module in each
child, so guard startup with `if __name__ == "__main__":`.

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | System Python vs `uv`/venv; manylinux wheels; native extensions need build tools. |
| Windows | python.org or Store Python; `py` launcher; native wheels need MSVC Build Tools. |
| Cross-compilation | No general cross-compilation: build wheels per OS/arch (cibuildwheel); PyInstaller output is platform-specific. |
| Packaging | `pyproject.toml`, wheel/sdist, console scripts, PyInstaller or Briefcase for apps. |
| Security | Never unpickle untrusted data, `yaml.safe_load`, no `shell=True`, `pip-audit`. |
| Debugging | `pdb`/`breakpoint()`, `py-spy`, `faulthandler`, `tracemalloc`. |

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `ModuleNotFoundError` only when installed | `src/` layout missing or package not included in wheel | Configure the build backend's package list; test the built wheel |
| `ImportError: cannot import name X from partially initialized module` | Circular import | Move the import inside the function, or restructure the module boundary |
| `pip install` compiles for minutes then fails | No wheel for the platform/Python version; missing headers | Install build deps, use a supported Python, or use a pure-Python alternative |
| Works in venv, fails in system Python | Dependencies installed only in one environment | Pin and install via the project lockfile |
| `PermissionError` on Windows only | File still open by another process | Close handles before delete/rename; use retries with backoff |
| Script starts multiprocessing and hangs/crashes on Windows | Missing `if __name__ == "__main__"` guard | Add the guard |
| `asyncio` loop blocked, requests time out | Blocking call inside a coroutine | `await asyncio.to_thread(...)` or an async client |
| Type checker passes but production crashes | Untrusted data not validated at runtime | Validate with pydantic at the boundary |

## Verification

```bash
python -m build
python -m venv /tmp/verify && /tmp/verify/bin/pip install dist/*.whl
/tmp/verify/bin/python -c "import acme; print(acme.__version__)"
/tmp/verify/bin/acme --help
pytest -q
mypy src
ruff check .
```

For a CLI, run the installed console script from a different working directory
than the repository; that catches path assumptions and missing package data.
For a standalone binary, run it in a container or VM without Python installed.
A passing test suite in the source tree is not evidence that the wheel contains
the templates, data files or entry points the application needs.

## Sources

- Python 3 documentation: <https://docs.python.org/3/>
- Python Packaging User Guide: <https://packaging.python.org/en/latest/>
- uv documentation: <https://docs.astral.sh/uv/>
- pytest: <https://docs.pytest.org/en/stable/>
- mypy: <https://mypy.readthedocs.io/en/stable/>
- PyO3 (Rust extensions): <https://pyo3.rs/>

Version note: Python 3.15.2 was the current stable release as of 2026-12-04;
support windows and free-threaded build status change with each minor release.
Confirm with `python3 -VV` in the target environment.

## Related

- `references/engineering/databases/data-engineering.md` — pandas/Polars, pipelines and warehouse
  patterns that sit on top of Python.
- `references/engineering/ai/ml-and-inference.md` — PyTorch, ONNX and serving concerns for
  Python-based ML work.
- `references/engineering/testing/testing.md` — test strategy, property tests and flaky-test
  policy beyond pytest syntax.
- `references/platforms/wsl-containers/wsl-and-containers.md` — reproducible Python
  environments in WSL and containers.
