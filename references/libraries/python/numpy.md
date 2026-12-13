---
title: "NumPy: ndarray model, memory layout and numeric performance"
topic: "libraries/python/numpy"
scope: "How NumPy represents dense numeric data, when to use it, and how to avoid silent copies, dtype errors, memory blowups and unreliable performance claims"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://numpy.org/doc/stable/user/basics.html
  - https://numpy.org/doc/stable/user/absolute_beginners.html
  - https://numpy.org/doc/stable/user/basics.broadcasting.html
  - https://numpy.org/doc/stable/user/basics.copies.html
  - https://numpy.org/doc/stable/reference/ufuncs.html
  - https://numpy.org/doc/stable/reference/generated/numpy.ndarray.html
  - https://numpy.org/doc/stable/numpy_2_0_migration_guide.html
related:
  - references/languages/python/python.md
  - references/languages/python/advanced-python.md
  - references/libraries/python/pandas.md
  - references/engineering/performance/advanced-performance.md
---

# NumPy

NumPy provides the dense, fixed-type, multi-dimensional array that most of the
Python numerical stack is built on. It is the right tool when the data is a
rectangular block of numbers and the work is expressed as whole-array
operations. It is the wrong tool for heterogeneous records, sparse graphs,
ragged text or data that does not fit in memory. The important decisions are
dtype, shape, memory layout and whether an operation returns a view or a copy.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Choosing NumPy for a numeric workload instead of Python lists, Pandas or a
  sparse/GPU library.
- A calculation is slower than expected, or memory use is several times the
  size of the input.
- A function appears to modify its input, or a slice unexpectedly shares memory.
- A dtype changes silently and integer or floating-point results become wrong.
- Reviewing code that loads untrusted `.npy`, `.npz` or pickle-backed data.
- Read `references/languages/python/python.md` for packaging and environment
  setup, and `references/libraries/python/pandas.md` for labelled tabular data.

## The model

A NumPy array is a contiguous or strided block of memory plus metadata:

```text
ndarray
  data pointer ──> flat memory buffer
  dtype       ──> element interpretation (int64, float64, bool, ...)
  shape       ──> length of each dimension
  strides     ──> bytes to move for one step along each dimension
  flags       ──> C/F contiguity, writeability, ownership
```

The shape describes the logical array; the strides describe how to reach the
next element in the buffer. A transposed array or a sliced array can therefore
have the same logical shape as another array but a different physical layout.
That is why layout matters even when two arrays print the same.

| Concept | Consequence |
| --- | --- |
| Fixed dtype | Every element has the same size and interpretation; mixed types require an object array or a higher-level container |
| Fixed shape per array | Appending changes the array; repeated growth copies data |
| Views | Slicing can share the buffer, so a write through one view is visible in another |
| Copies | Fancy indexing, boolean masking and many operations allocate a new array |
| Broadcasting | Smaller dimensions are expanded logically; the operation still allocates its result |
| Vectorised ufuncs | Loops run in compiled code over typed arrays instead of Python objects |

A Python `list` holds pointers to individually allocated objects. A NumPy array
holds values in one buffer. That difference explains the memory saving and the
speed of vectorised operations, and also why a NumPy array cannot grow cheaply
or hold a different dtype per element.

### Views and copies

A basic slice is normally a view. A boolean mask or an integer-array index is
normally a copy. Do not rely on memory sharing unless the API documents it.
Check it when correctness depends on it:

```python
import numpy as np

base = np.arange(12, dtype=np.int64).reshape(3, 4)
view = base[:, 1:3]
print(view.base is base)              # True for this basic slice
print(np.shares_memory(base, view))   # stronger check
```

A view is not automatically safe. If a function keeps a view after the owner is
released, it also keeps the whole base buffer alive. That can turn a small
slice into a large memory leak.

### Broadcasting

Broadcasting aligns shapes from the right. Dimensions are compatible when they
are equal or one of them is 1. The result takes the larger size in each
dimension:

```text
(3, 1) + (1, 4) -> (3, 4)
(5, 3, 1) * (2, 1, 4) -> error
```

Broadcasting is a rule for reading the inputs; it does not promise a zero-copy
output. A large broadcast can allocate a large result even when both inputs are
small. Check the result shape before running it on production data.

## Working knowledge

### Create and inspect

```python
import numpy as np

a = np.array([[1.0, 2.0, 3.0], [4.0, 5.0, 6.0]], dtype=np.float64)
print(a.shape, a.dtype, a.strides, a.flags.c_contiguous)

z = np.zeros((2, 3), dtype=np.float32)
o = np.ones_like(a)
seq = np.arange(0, 10, 2, dtype=np.int64)
grid = np.linspace(0.0, 1.0, 5)
rng = np.random.default_rng(seed=42)
sample = rng.normal(size=(1_000, 4))
```

Choose a dtype deliberately. `float64` is the usual numerical default;
`float32` halves memory and may be faster, but it has less precision. `int64`
is common on 64-bit platforms, but file formats and other libraries may use
`int32` or unsigned types. Explicit dtypes at boundaries prevent silent casting.

### Shape changes

```python
row = np.arange(6)
matrix = row.reshape(2, 3)       # view when the layout allows it
flat = matrix.ravel()            # view when possible; use flatten() for a copy
column = row[:, np.newaxis]      # (6, 1)
```

`reshape` returns a copy when a view is not possible; pass `copy=False` when a
copy must be an error. `resize` and repeated `append` change size and usually
copy. Do not build large arrays with a Python loop of `np.append`. Preallocate
and fill, or collect chunks and concatenate once.

### Indexing and selection

```python
x = np.arange(20).reshape(4, 5)
print(x[1:3, 2:4])               # basic slice, usually a view
print(x[x % 2 == 0])             # boolean mask, copy
print(x[[0, 2], [1, 4]])         # paired coordinates, copy
print(x[:, 1])                   # column view
```

Use `np.take` or `np.compress` when they make the intent clearer. For repeated
lookups, an index array is usually faster than a Python dictionary lookup in a
loop, but it still allocates the selected result.

### Aggregation and axes

```python
scores = np.array([[80, 90, 70], [60, 85, 95]], dtype=np.int16)
print(scores.sum(axis=0))        # per column
print(scores.mean(axis=1))       # per row
print(scores.max(axis=1, keepdims=True))
```

`axis` is the dimension that is reduced. Keeping dimensions (`keepdims=True`)
avoids accidental broadcasting bugs when the result is combined with the
original array. `nanmean`, `nansum` and their relatives ignore NaNs, but they do
not make missing data meaningful; decide why a value is missing first.

### Ufuncs and expressions

```python
a = np.array([1.0, 2.0, 3.0])
b = np.array([0.5, 0.25, 0.125])

c = a * b + 2.0
d = np.sqrt(a)
e = np.where(a > 1.0, a, 0.0)
np.add(a, b, out=a)             # reuse an existing output buffer
```

A ufunc operates element by element in compiled code. `out=` can avoid an
allocation, but only when the output shape and dtype are already correct and
aliasing is safe. Do not use `out=` on overlapping views unless the operation's
documentation says it is safe.

### Linear algebra and reductions

```python
rng = np.random.default_rng(7)
a = rng.normal(size=(128, 64))
b = rng.normal(size=(64, 32))

product = a @ b
gram = a.T @ a
norms = np.linalg.norm(a, axis=1)
solution = np.linalg.solve(gram + np.eye(gram.shape[0]), a.T @ b)
```

Matrix multiplication and `linalg` functions call tuned BLAS/LAPACK code. The
thread count and performance depend on the wheel, CPU and environment. Do not
benchmark a tiny matrix and generalise to production; measure the actual shapes.

### I/O and persistence

```python
np.save("values.npy", a)
loaded = np.load("values.npy", allow_pickle=False)

np.savez_compressed("dataset.npz", features=a, labels=b)
with np.load("dataset.npz", allow_pickle=False) as data:
    features = data["features"]
```

Prefer `.npy`/`.npz` with `allow_pickle=False` for numeric data. Pickle can
execute code during load and is not a safe format for untrusted files. For
interchange with other languages, use a documented format (CSV, Parquet, Arrow,
HDF5) instead of a Python-specific pickle. Memory-map a large file with
`np.memmap` only when the access pattern is random or the data is too large to
load; sequential scans often work better with chunked reads.

## Testing and debugging

- Assert shape and dtype, not only values. Many bugs are a silent shape change
  or an unexpected `float64` cast.
- Use `numpy.testing.assert_allclose` for floating-point comparisons with an
  explicit tolerance, and `assert_array_equal` for exact integer/boolean data.
- Test NaN and infinity explicitly. `np.nan == np.nan` is false; use `np.isnan`.
- Test empty arrays, singleton dimensions, non-contiguous inputs and arrays with
  a zero-length axis.
- Check overflow behaviour with a deliberately small dtype and
  `np.errstate(over="raise")` where overflow must be an error.
- For memory problems, compare `array.nbytes`, `array.base`, `np.shares_memory`
  and the process's resident memory. A view can keep a large base alive.
- Reproduce performance with the same dtype, shape, layout and BLAS build. A
  timing from a different wheel or CPU is not a portable benchmark.

```python
import numpy as np

def normalize(x: np.ndarray) -> np.ndarray:
    x = np.asarray(x, dtype=np.float64)
    if x.ndim != 2 or x.shape[0] == 0:
        raise ValueError(f"expected a non-empty 2-D array, got {x.shape}")
    norms = np.linalg.norm(x, axis=1, keepdims=True)
    if np.any(norms == 0):
        raise ValueError("cannot normalize a zero row")
    return x / norms
```

The example is illustrative and was not executed. It validates the contract at
the boundary instead of letting a later broadcast or division produce a
confusing failure.

## Security

- **Untrusted pickles:** never call `np.load(..., allow_pickle=True)` on data
  from an untrusted source. Prefer `.npy`/`.npz` without pickle or a neutral
  format.
- **Decompression and allocation bombs:** a small compressed file can declare a
  huge array. Check file size, header metadata and available memory before
  loading.
- **Integer overflow:** fixed-width integer arithmetic wraps or raises depending
  on dtype and error state. Do not use integer arrays for security-sensitive
  counters without bounds checks.
- **Shape-based denial of service:** broadcasting can allocate a result much
  larger than either input. Validate shapes before operations on external data.
- **Secrets in arrays:** a password or key stored in a NumPy array is still
  plaintext in process memory and may be copied by operations. Use a dedicated
  secret type or OS keyring, and avoid logging array contents.
- **Native libraries:** BLAS/LAPACK and custom extensions are native code. Treat
  malformed inputs and untrusted shared libraries as a native attack surface.

## Performance

1. Measure the actual operation, not a Python loop that surrounds it. Separate
   parsing, allocation, computation and I/O.
2. Prefer whole-array expressions to Python loops. Each Python-level iteration
   pays interpreter and boxing costs.
3. Reduce temporary arrays. `a * b + c` creates at least one intermediate; use
   `np.add(a * b, c, out=dest)` only when the alias and dtype rules are clear.
4. Match memory layout to the access pattern. C-contiguous arrays are friendly
   to row-wise scans; Fortran-contiguous arrays are friendly to column-wise
   scans. Transposes can make later operations slower.
5. Choose dtypes from range and precision requirements. Converting to
   `float32` is not a free speedup if the algorithm needs `float64`.
6. Use chunking for data larger than memory. Do not materialise a whole file
   just to compute a mean.
7. Avoid `np.vectorize` when a true ufunc exists; it is a convenience wrapper,
   not a performance primitive.
8. Check BLAS thread settings and CPU affinity when comparing runs. Oversub-
   scription can make a parallel result slower.

A reproducible timing records the NumPy version, Python version, dtype, shape,
layout, thread environment and hardware. Without those, a speed claim is an
anecdote.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| A slice changes the original | Basic slicing returned a view | Copy deliberately or document the sharing |
| A mask assignment does not change the original | Boolean indexing returned a copy | Assign back to the array, not to a temporary |
| Memory is much larger than `shape * itemsize` | Copies, object dtype or a view retaining a large base | Trace `base`, use `nbytes`, avoid object arrays |
| Results differ after a reshape/transpose | Layout changed and a library ignored strides | Make the array contiguous before the native call |
| Integer result wrapped | Narrow dtype or overflow | Use a wider dtype or explicit error state |
| `NaN` poisons a mean | Missing values were not handled | Use `nanmean` only with a defined missing-data policy |
| A broadcast shape error appears late | Shapes were not validated at the boundary | Assert `ndim` and compatible dimensions early |
| Loading a file executes code | Pickle was enabled | Load with `allow_pickle=False`; use a safe format |
| Performance changes between machines | Different BLAS/wheel/threads | Record the environment and compare like with like |

## Verification

```bash
python -c "import numpy as np; print(np.__version__); np.show_config()"
python -m pytest -q tests/test_numeric.py
python - <<'PY'
import numpy as np
a = np.arange(6, dtype=np.float64).reshape(2, 3)
b = a[:, 1:]
assert np.shares_memory(a, b)
assert a.shape == (2, 3) and a.dtype == np.float64
print("shape, dtype and view checks passed")
PY
```

This page was not executed against a project. The commands above are checks to
run in the target environment. A passing shape check does not prove numerical
correctness; add value tests with explicit tolerances and a memory check for the
real workload.

## Sources

- NumPy, *Array basics*: <https://numpy.org/doc/stable/user/basics.html>
- NumPy, *Absolute beginners guide*: <https://numpy.org/doc/stable/user/absolute_beginners.html>
- NumPy, *Broadcasting*: <https://numpy.org/doc/stable/user/basics.broadcasting.html>
- NumPy, *Copies and views*: <https://numpy.org/doc/stable/user/basics.copies.html>
- NumPy, *Universal functions*: <https://numpy.org/doc/stable/reference/ufuncs.html>
- NumPy, `ndarray` reference: <https://numpy.org/doc/stable/reference/generated/numpy.ndarray.html>
- NumPy, *NumPy 2.0 migration guide*: <https://numpy.org/doc/stable/numpy_2_0_migration_guide.html>

## Related

- `references/languages/python/python.md` — environment, packaging and Python runtime boundaries.
- `references/languages/python/advanced-python.md` — CPython internals, native extensions and profiling.
- `references/libraries/python/pandas.md` — labelled tabular data and alignment rules.
- `references/engineering/performance/advanced-performance.md` — measurement discipline and honest benchmarks.
