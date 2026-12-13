---
title: "Data, Scientific and Numerical Languages"
topic: "languages/families/data-scientific"
scope: "Working knowledge of R, Julia, MATLAB/Octave, SAS, Stata and Wolfram Language: toolchains, reproducibility, performance and interoperability"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://cran.r-project.org/manuals.html
  - https://docs.julialang.org/en/v1/manual/getting-started/
  - https://pkgdocs.julialang.org/v1/environments/
  - https://www.mathworks.com/help/matlab/
  - https://docs.octave.org/latest/
  - https://support.sas.com/documentation/
  - https://www.stata.com/manuals/
  - https://reference.wolfram.com/language/
related:
  - references/languages/python/python.md
  - references/languages/families/query-languages.md
  - references/engineering/databases/data-engineering.md
---

# Data, Scientific and Numerical Languages

Scientific code has two properties that ordinary application code often lacks:
the result is the product, and the result must be reproducible months later by
someone who did not write it. Language choice follows from the data model
(data frame, array, symbolic expression, survey design), the required numerical
libraries, and the environment the collaborators already use. This page covers
the toolchains, the failure modes that produce wrong numbers rather than
crashes, and the interop paths between them.

## Contents

- When to use this page
- The shared model
- R
- Julia
- MATLAB and Octave
- SAS and Stata
- Wolfram Language
- Array, GPU and HPC stacks
- Interoperability
- Reproducibility checklist
- Verification
- Sources
- Related

## When to use this page

- Choosing between R, Julia, Python, MATLAB, SAS, Stata or Wolfram for analysis.
- Setting up a reproducible analysis project with pinned dependencies.
- Porting a MATLAB script to open-source tooling, or calling MATLAB from Python.
- Diagnosing results that differ between machines, runs or language versions.
- Reviewing a notebook or script before it informs a decision.

For general Python engineering read `references/languages/python/python.md`; for data
pipelines and storage read `references/engineering/databases/data-engineering.md`; for SQL read
`references/languages/families/query-languages.md`.

## The shared model

| Model | Languages | Strength | Characteristic failure |
| --- | --- | --- | --- |
| Data frame / vectorised | R, Python (pandas/Polars), Julia (DataFrames) | Tabular cleaning, statistics, plotting | Silent type coercion, missing-value rules |
| Array / matrix | MATLAB, Octave, Julia, NumPy | Linear algebra, signals, control | Column-major assumptions, accidental copies |
| Symbolic / rule-based | Wolfram, SymPy, Maxima | Exact derivation, transformation | Expression swell, unverifiable simplification |
| Survey / statistical package | SAS, Stata, SPSS | Validated procedures, regulatory acceptance | Macro-heavy code that nobody can audit |
| Notebook-first | Jupyter, R Markdown/Quarto, MATLAB Live | Narrative plus computation | Hidden state, out-of-order execution |

Three habits prevent most reproducibility failures:

1. **One entry point.** A script or `Makefile` target that runs the whole
   analysis from raw data to output. Notebooks are for exploration; the
   committed result comes from a fresh run.
2. **Pinned environment.** A lockfile for R, `Project.toml` + `Manifest.toml`
   for Julia, a virtual environment or container for Python, a recorded MATLAB
   release and toolbox list.
3. **Recorded session.** `sessionInfo()` in R, `Pkg.status()` in Julia,
   `ver` in MATLAB, `python -m pip freeze` plus interpreter version for Python.
   Attach it to the report, not just to the console.

## R

R is strongest for statistical modelling, tabular analysis and publication
graphics. Its package ecosystem (CRAN) is the reason to choose it; its
copy-on-modify semantics and flexible evaluation are the reasons code becomes
slow and surprising.

### Install

```bash
# Arch / CachyOS / EndeavourOS / Manjaro
sudo pacman -S r

# Debian / Ubuntu / Mint
sudo apt install r-base r-base-dev

# Fedora
sudo dnf install R R-devel

# macOS (Homebrew)
brew install r
```

On Windows use the official CRAN installer or `winget install RProject.R`.
`rig` manages several R versions side by side when a project pins an older
release.

### Project layout and dependency pinning

```text
analysis/
├── R/                    functions, one file per concern
├── data/raw/             immutable inputs
├── data/processed/       generated, not committed
├── reports/              Quarto/R Markdown sources and output
├── tests/testthat/       tests for the functions that matter
├── DESCRIPTION           package metadata if the code is reused
├── renv.lock             exact package versions
└── analysis.Rproj
```

```r
install.packages("renv")
renv::init()        # snapshot the library into renv.lock
renv::status()      # is the library in sync with the lockfile?
renv::restore()     # recreate the library on another machine
```

Commit `renv.lock`; do not commit `renv/library/`. For a package-style project,
`DESCRIPTION` plus `renv` gives both dependency declaration and exact pinning.

### Data manipulation that stays fast

```r
library(data.table)

events <- fread("data/raw/events.csv")          # fast, typed import
monthly <- events[, .(
  n = .N,
  revenue = sum(amount, na.rm = TRUE)
), by = .(country, month = format(ts, "%Y-%m"))]

setorder(monthly, country, month)
fwrite(monthly, "data/processed/monthly.csv")
```

`data.table` modifies by reference (`:=`) and is the right tool for large
tabular work. Base R is fine for small data; `dplyr` is readable but allocates a
new table per verb. Mixing the three in one file is a common source of
"why is this column gone" bugs — pick one idiom per project.

### Performance and correctness

- Vectorise before optimising. A `for` loop that grows a vector (`x <- c(x, v)`)
  is quadratic; preallocate (`vector("list", n)`) or use `lapply`.
- `Rprof()` and `profvis` show where time goes; `bench::mark()` compares
  expressions with memory allocation, not just wall time.
- `Rcpp` or `cpp11` for tight loops; keep the C++ boundary narrow and typed.
- Factors are integers with labels. `as.numeric(factor)` returns level codes,
  not the printed values — convert through `as.character()` first.
- `NA` propagates; `mean(x)` returns `NA` unless `na.rm = TRUE`. Decide the
  missing-value policy explicitly and test it.
- Indexing is 1-based, and `x[-1]` removes the first element rather than
  returning the last. Both are frequent porting bugs.

### Testing and verification

```r
# tests/testthat/test-monthly.R
test_that("monthly aggregation sums revenue", {
  input <- data.table(ts = as.Date(c("2026-01-02", "2026-01-30")),
                      amount = c(10, 5))
  out <- summarise_monthly(input)
  expect_equal(out$revenue, 15)
  expect_equal(nrow(out), 1)
})
```

```bash
Rscript -e 'testthat::test_dir("tests/testthat")'
Rscript -e 'sessionInfo()'
```

## Julia

Julia targets the "two-language problem": prototype in a dynamic language,
then rewrite the hot path in C. Multiple dispatch and a JIT compiler make the
same code fast when it is type-stable. The cost is compile latency, a smaller
ecosystem, and a language whose performance depends on how carefully types are
written.

### Install and environment

```bash
# juliaup installs and switches Julia versions
curl -fsSL https://install.julialang.org | sh
juliaup add release
julia --version
```

```julia
using Pkg
Pkg.activate(".")                 # creates Project.toml/Manifest.toml
Pkg.add(["DataFrames", "CSV", "Statistics"])
Pkg.instantiate()                 # exact versions from Manifest.toml on another machine
```

Commit both `Project.toml` and `Manifest.toml`. The manifest is the lockfile;
without it, `Pkg.instantiate()` resolves new versions.

### Type stability is the performance model

```julia
function total(xs)
    s = zero(eltype(xs))          # typed accumulator
    for x in xs
        s += x
    end
    return s
end
```

```julia
using InteractiveUtils
@code_warntype total([1, 2, 3])   # red Any annotations mean allocations
@time total(rand(10^7))
@allocated total(rand(10^7))
```

- A function that returns `Any` (because a variable changes type) allocates and
  loses the fast path. Use `@code_warntype` or `JET.jl` before optimising.
- Global variables are slow and untyped inside functions; pass arguments or
  mark constants `const`.
- The first call compiles. Measure with `BenchmarkTools.@benchmark`, which warms
  up, not with a single `@time`.
- `Revise.jl` reloads changed code in a running session; without it, restart
  Julia after editing a module.
- `PackageCompiler.jl` builds a system image or standalone app to remove JIT
  latency for distribution.

### When Julia is the right choice

Choose it for numerical simulation, differential equations, optimisation,
custom algorithms and workloads where R/Python call out to C anyway. Do not
choose it solely because it is faster: the ecosystem, hiring pool and package
maturity for your domain decide more than benchmark tables.

## MATLAB and Octave

MATLAB is commercial, with toolboxes that are often the actual reason a team
uses it (control, signal processing, Simulink, code generation). Octave is a
largely compatible open-source implementation; compatibility is good for core
language and weak for toolboxes, graphics and newer syntax.

```matlab
% MATLAB: script saved as analyse.m, run with: matlab -batch "analyse"
data = readtable("events.csv");
monthly = groupsummary(data, "country", "month", "sum", "amount");
writetable(monthly, "monthly.csv");
```

```bash
# Octave
octave --no-gui --eval "pkg load statistics; disp(mean([1 2 3]))"
octave --no-gui script.m
```

Calling MATLAB from Python:

```python
# The matlabengine package must match the installed MATLAB release.
import matlab.engine

eng = matlab.engine.start_matlab()
result = eng.sqrt(4.0)
eng.quit()
```

Pitfalls: MATLAB is column-major, so filling a matrix row by row in a loop is
slow; preallocate and fill columns. `parfor` only helps when iterations are
independent and the data transfer is small. Shadowing a built-in function with a
variable of the same name produces confusing errors. Octave accepts some syntax
MATLAB rejects and vice versa, so "it runs in Octave" is not portability proof.
Record the MATLAB release and toolbox versions; results and available functions
change between releases.

## SAS and Stata

Both are built around a dataset-and-procedure workflow and are common in
regulated, clinical and econometric work.

**SAS** separates the data step (row-by-row processing with an implicit loop)
from procedures (`PROC MEANS`, `PROC SQL`, `PROC REG`). Macros generate code
rather than compute values, which is why macro-heavy programs are hard to audit.
Prefer `PROC SQL` or structured `%macro` with parameters over copy-pasted
blocks. `ODS` controls output; `ods html file="report.html"` is the minimum for
a reproducible report.

```sas
%let cutoff = 20260101;
proc sql;
  create table recent as
  select id, amount
  from sales
  where ts >= &cutoff
  order by id;
quit;
```

**Stata** is command-oriented with a reproducible do-file convention. Record
the version (`version 18` at the top of a do-file pins semantics), set a seed
for anything random, and keep user-installed packages in a project-specific
`ado/` plus a `ssc install` list. `merge` reports unmatched rows; read the
`_merge` variable instead of assuming a clean join.

```stata
version 18
set seed 20261204
use "data/raw/survey.dta", clear
merge 1:1 id using "data/raw/registry.dta"
tab _merge
keep if _merge == 3
drop _merge
```

Neither tool is scriptable in the way a general-purpose language is. For
repeated pipelines, drive them from Python/R or export to Parquet/CSV and do
the orchestration outside.

## Wolfram Language

Wolfram Language is a term-rewriting language with built-in symbolic
mathematics, curated data and notebook interfaces. It is excellent for
derivations, unit-aware computation and exploratory modelling; it is a poor
choice for a service with ordinary CRUD requirements. `Compile` and
`FunctionCompile` speed up numerical kernels, but the language's evaluation
model (everything is an expression, rewrite rules apply until stable) means
performance depends on expression structure. `wolframscript -file analysis.wl`
makes a notebook's logic runnable outside the notebook; keep that script as the
source of truth if the result must be reproduced.

## Array, GPU and HPC stacks

Language choice is only the surface. Scientific applications are built from
numerical kernels, array libraries, file formats and accelerator runtimes, and
those dependencies often determine performance and portability more than the
host language does.

### Array programming and JAX

NumPy established the array-programming model in Python: vectorised operations
over contiguous arrays, broadcasting, and compiled kernels underneath. JAX adds
automatic differentiation, JIT compilation and device placement while keeping a
NumPy-like API.

```python
import jax
import jax.numpy as jnp

@jax.jit
def axpy(a, x, y):
    return a * x + y

x = jnp.arange(1024, dtype=jnp.float32)
y = axpy(2.0, x, jnp.ones_like(x))
print(y[0])  # blocks until the device result is ready
```

JAX functions are pure and traced; Python control flow that depends on traced
values needs `jax.lax.cond`/`scan`, not a Python `if`/`for`. Arrays are immutable,
so in-place updates become functional updates (`x.at[i].set(...)`). Measure
transfer and compilation time separately from kernel time.

### BLAS, LAPACK and FFT libraries

Dense linear algebra and FFTs are almost never worth hand-writing for
production. Use vendor-tuned or portable implementations:

| Need | Library | Notes |
| --- | --- | --- |
| Dense BLAS/LAPACK | OpenBLAS, MKL, Accelerate | Threading and ABI differ; pin one per build |
| Sparse linear algebra | SuiteSparse, PETSc | Matrix formats and preconditioners matter |
| FFT | FFTW, MKL, pocketfft | Planning strategy and alignment affect speed |
| Eigenvalues | LAPACK, ARPACK, SLEPc | Dense vs iterative is a scaling decision |
| Optimisation | HiGHS, Ipopt, OSQP | Licence and problem class differ |

A NumPy/SciPy wheel may bundle OpenBLAS; a system package may link MKL. Two
environments can therefore produce different results at the last bits. Record
the BLAS implementation and thread count with any published number.

### HDF5, NetCDF and Zarr

Scientific data outlives code. Prefer self-describing formats with explicit
units, dimensions, coordinate systems and provenance.

- **HDF5** is a container with groups/datasets, widely used by MATLAB, h5py and
  HPC tools. Concurrent writers need care; HDF5 is not a database.
- **NetCDF** (classic and NetCDF-4/HDF5) is common in climate and earth science;
  CF conventions define metadata.
- **Zarr** stores chunked arrays in object storage, which suits cloud workflows
  and parallel access. Chunk shape is a performance decision.
- **Parquet/Arrow** are better for tabular analytics; see
  `references/engineering/databases/data-engineering.md`.

Always write units and missing-value conventions. A float array without units is
a future incident.

### Chapel and Mojo

Chapel targets productive parallel HPC with arrays, locales and multi-locale
execution; see `references/languages/families/systems-frontier.md`. Mojo is an
emerging Python-adjacent language for accelerators and kernels; its toolchain and
language are still evolving, so treat production use as a risk decision, not a
default. Neither replaces the need to understand memory layout and parallelism.

### MATLAB-compatible and symbolic tools

- **GNU Octave** runs many MATLAB scripts but not all toolboxes; test numerical
  and graphics differences rather than assuming compatibility.
- **Scilab** and **GNU Data Language (GDL)** are other array/scientific
  environments with their own syntax and libraries. They are not drop-in MATLAB
  replacements for toolbox-heavy code.
- **Maple** and **Wolfram Language** are symbolic-first environments; use them
  when exact algebra, symbolic differentiation or symbolic solving is the task,
  not for large-scale numerical pipelines.

### GPU and accelerator choices

CUDA/HIP/SYCL/OpenCL and shader languages are covered in
`references/languages/families/gpu-and-accelerator.md`. The scientific-specific rules:
keep data resident on the device across kernels, use the library's fused
operations before writing custom kernels, and verify numerical differences
(tolerance, reduced precision, non-deterministic reductions) against a CPU
reference.

## Interoperability

| From → To | Mechanism | Caveat |
| --- | --- | --- |
| R ↔ Python | `reticulate` | Two garbage collectors and two type systems; convert at the boundary |
| Julia ↔ Python | `PythonCall.jl` / `PyCall.jl` | Startup cost; avoid per-element calls across the boundary |
| Julia ↔ R | `RCall.jl` | Same boundary cost; pass vectors, not scalars |
| MATLAB ↔ Python | `matlabengine` | Version must match the MATLAB release; process lifetime |
| Any → tabular interchange | Apache Arrow / Parquet | Preserves types and column names; use it instead of CSV |
| R/Julia/Python → SQL | DuckDB, `DBI`, `DBInterface` | Push filtering and aggregation into the database |

Rules that survive every combination: convert once per batch, not per element;
agree on missing-value representation (`NA`, `nothing`, `NaN`, `None` are not
the same); agree on column types before joining; and record the versions on both
sides.

## Reproducibility checklist

- [ ] Raw data is immutable and identified by hash or version, not by path alone.
- [ ] One command rebuilds every derived table and figure from raw data.
- [ ] Dependency lockfile committed (R `renv.lock`, Julia `Manifest.toml`,
      Python lockfile, container digest, MATLAB release + toolbox list).
- [ ] Random seeds set and recorded; parallel code uses a reproducible stream
      per worker.
- [ ] Session information captured with the output.
- [ ] Floating-point comparisons use tolerances, not equality.
- [ ] `NA`/`NaN`/missing policy stated and tested.
- [ ] Intermediate outputs are regenerable, not hand-edited.

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | R/Julia from CRAN/artifacts or distro; MATLAB supported; BLAS/OpenMP threading. |
| Windows | Rtools for source packages, Julia installer, MATLAB; path and compiler differences. |
| Cross-compilation | No single binary across OS; compile packages per platform; Julia artifacts are target-specific. |
| Packaging | R package, Julia `Project.toml`, MATLAB toolbox or Compiler, containers for reproducibility. |
| Security | Do not `readRDS`/`load` untrusted files, pin package sources, keep credentials out of notebooks. |
| Debugging | `traceback()`/`browser()` in R, `@debug`/Profile in Julia, MATLAB debugger. |

## Verification

| Question | Command or check |
| --- | --- |
| Does the R library match the lockfile? | `Rscript -e 'renv::status()'` |
| Which R packages and versions produced this? | `Rscript -e 'sessionInfo()'` |
| Does the Julia environment instantiate cleanly? | `julia --project=. -e 'using Pkg; Pkg.instantiate(); Pkg.status()'` |
| Is the Julia hot path type-stable? | `@code_warntype`, `JET.jl` |
| Which MATLAB release and toolboxes? | `ver` in MATLAB |
| Did the analysis reproduce? | Delete derived outputs, run the entry point, compare hashes of the result tables |
| Are the numbers plausible? | Independent spot-check in a second tool or by hand on a small sample |

A notebook that runs top to bottom in the author's session is not evidence of
reproducibility. The check is a fresh environment plus a fresh process.

## Sources

- R manuals and reference: <https://cran.r-project.org/manuals.html>
- Julia manual and performance tips: <https://docs.julialang.org/en/v1/manual/getting-started/>
- Julia environments: <https://pkgdocs.julialang.org/v1/environments/>
- MATLAB documentation: <https://www.mathworks.com/help/matlab/>
- GNU Octave manual: <https://docs.octave.org/latest/>
- SAS documentation: <https://support.sas.com/documentation/>
- Stata manuals: <https://www.stata.com/manuals/>
- Wolfram Language reference: <https://reference.wolfram.com/language/>

## Related

- `references/languages/python/python.md` — the other half of most scientific stacks.
- `references/languages/families/query-languages.md` — SQL for the data these tools read.
- `references/engineering/databases/data-engineering.md` — pipelines, Arrow, warehouses.
- `references/engineering/performance/performance.md` — measurement discipline that applies here too.
