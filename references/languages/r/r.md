---
title: "R: vectors, data frames and reproducible analysis"
topic: "languages/r/r"
scope: "R vector and data-frame semantics, S3 classes, factors, CRAN/renv reproducibility, Rcpp, Shiny and performance"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://cran.r-project.org/doc/manuals/r-release/R-intro.html
  - https://cran.r-project.org/doc/manuals/r-release/R-lang.html
  - https://cran.r-project.org/doc/manuals/r-release/R-exts.html
  - https://rstudio.github.io/renv/articles/renv.html
  - https://www.rcpp.org/
  - https://rstudio.github.io/shiny/
  - https://testthat.r-lib.org/
related:
  - references/languages/families/data-scientific.md
  - references/application-types/automation/automation-tools.md
  - references/engineering/databases/data-engineering.md
  - references/engineering/testing/testing.md
---

# R: vectors, data frames and reproducible analysis

R is a vectorised language and environment for statistics, data analysis and
graphics. Its core model is small: vectors, lists, functions and environments.
The data-frame convention, formula language, S3 method dispatch and package
system are built on that model. Most R bugs come from recycling, missing values,
copy-on-modify, factors or an analysis that cannot be reproduced.

This page covers the language and project decisions that affect data tools,
reports and Shiny applications. It does not replace the R Language Definition,
R Installation and Administration, or the manual for a statistical method.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- Starting an R analysis, package, report or Shiny application that must be
  reproducible on another machine.
- A data frame has the wrong types, factor levels or row order after a join.
- A loop is slow, memory grows, or a copy-on-modify surprise changes behaviour.
- You need to move a hot calculation to C++ with Rcpp, or expose R to another
  process.
- You are reviewing an R project for `setwd()`, hidden global state, untrusted
  `source()`/`eval(parse())`, missing tests or an unpinned package library.

## The model

### Vectors and recycling

The atomic vector is the basic container: logical, integer, double, complex,
character and raw. A scalar is a length-one vector. Operations are vectorised
and recycle shorter vectors, which is convenient for equal-length data and
dangerous when lengths are not compatible.

```r
x <- c(1, 2, 3, 4)
y <- c(10, 20)
x + y
# 11 22 13 24
```

Recycling repeats `y`; it does not fail because the lengths differ. Check lengths
before arithmetic on user data. `length(x) == length(y)` is cheaper than
debugging a silently recycled column.

`NA` means missing; `NULL` means absent; `NaN` means not a number. They behave
differently in indexing, assignment and comparisons. Use `is.na()` for missing
values. `x == NA` is `NA`, not `TRUE` or `FALSE`.

```r
values <- c(1, NA, 3)
mean(values)                 # NA
mean(values, na.rm = TRUE)   # 2
```

Do not replace missing values with zero unless zero is a valid measurement.

### Lists, data frames and tibbles

A list is a vector of arbitrary objects. A data frame is a list of equal-length
columns with names and a class. A tibble is a modern data-frame variant with
stricter printing and subsetting behaviour; it is still a data frame for most
purposes.

```r
orders <- data.frame(
  customer = c("ada", "grace", "ada"),
  total = c(20, 35, 15),
  paid = c(TRUE, FALSE, TRUE),
  stringsAsFactors = FALSE
)

aggregate(total ~ customer, data = orders[orders$paid, ], FUN = sum)
```

Check the actual column classes with `str()` or `class()` before aggregation.

Data-frame subsetting has traps:

- `df[, 1]` may drop to a vector; use `df[, 1, drop = FALSE]` when a frame is
  required.
- `df$col` does partial matching on some objects; `df[["col"]]` is exact.
- `merge()` reorders rows by default; sort explicitly if order matters.

### Factors

A factor stores integer codes and a level set. It is appropriate for a
categorical variable with a fixed set of levels, not for an identifier or free
text. Adding an unknown value to a factor produces `NA` and a warning; this is a
data-loss path in joins and model frames.

```r
status <- factor(c("new", "paid", "new"), levels = c("new", "paid", "cancelled"))
levels(status)
as.integer(status)
```

Use `ordered = TRUE` only for a real order. Convert to character before saving
or matching, and use character or integer for high-cardinality identifiers.

### Copy-on-modify and environments

R promises value semantics for most user code, implemented with copy-on-modify.
A function that appears to modify a data frame usually creates a modified copy.
That is safe, but it can double memory in a large pipeline.

```r
add_tax <- function(df) {
  df$total <- df$total * 1.2
  df
}
```

The caller's `df` is unchanged. For large data, use a package that supports
in-place or reference semantics deliberately, or split the pipeline into
bounded chunks. Do not use `<<-` to mutate a global as a performance trick; it
makes the analysis order-dependent.

Environments are the exception: they are reference objects. A closure can retain
a large environment and keep data alive after the visible object is gone. Use
`object.size()` and `gc()` to inspect retention when memory does not fall after
a step.

### S3 dispatch

S3 is R's common object system: a class attribute and methods named
`generic.class`. It is simple, open and easy to extend, but it has no formal
method table. A typo in a class name silently falls back to the default method.

```r
new_money <- function(amount, currency = "USD") {
  structure(list(amount = amount, currency = currency), class = "money")
}

format.money <- function(x, ...) {
  sprintf("%.2f %s", x$amount, x$currency)
}

format(new_money(12.5))
```

S4 and R6 exist for more formal dispatch and mutable reference objects. Use S3
for ordinary application objects and reporting; use S4 when a package already
uses it or multiple dispatch is essential. Use R6 when reference semantics are
the point, not as a default.

### The formula and non-standard evaluation boundary

Many R APIs use formulas and non-standard evaluation: `subset()`, `lm()`,
`dplyr` verbs and `data.table` expressions capture column names. This is
expressive interactively and risky in a function that receives column names as
strings.

Prefer an explicit interface for reusable code. If a function must accept a
column name, validate it against `names(data)` and use a programming interface
(`[[` or a package's tidy-eval helpers) rather than pasting text into a formula.
Never `eval(parse(text = user_input))`.

## Working knowledge

### Project layout

```text
acme-analysis/
├── DESCRIPTION
├── NAMESPACE
├── R/
│   ├── load.R
│   └── report.R
├── tests/testthat/
│   └── test-load.R
├── data-raw/
├── reports/
├── renv.lock
└── .Rprofile
```

`renv` gives a project a private package library and a lock file. Initialise it
once, commit `renv.lock`, and restore it in a clean checkout. The system library
is not a reproducibility boundary.

```r
install.packages("renv")
renv::init()
renv::snapshot()
renv::restore()
```

```bash
Rscript -e 'renv::restore()'
Rscript R/report.R
R CMD build .
R CMD check --as-cran acme-analysis_0.1.0.tar.gz
```

`R CMD check` is the package check, not a proof that an analysis is correct. A
project that is only scripts still needs a lock file and a recorded R version.

### A small data pipeline

```r
read_orders <- function(path) {
  stopifnot(is.character(path), length(path) == 1)
  orders <- read.csv(path, stringsAsFactors = FALSE, na.strings = c("", "NA"))
  required <- c("customer", "total", "paid")
  missing <- setdiff(required, names(orders))
  if (length(missing) > 0) {
    stop("missing columns: ", paste(missing, collapse = ", "), call. = FALSE)
  }
  orders$customer <- as.character(orders$customer)
  orders$total <- as.numeric(orders$total)
  orders$paid <- as.logical(orders$paid)
  if (anyNA(orders$total) || anyNA(orders$paid)) {
    stop("total and paid must not contain missing values", call. = FALSE)
  }
  orders
}
```

This example was not executed. It validates schema, types and missing values
before aggregation. For production data, use a package with explicit column
types and a schema contract; `read.csv` guesses types from a sample and can
change them when the input changes.

### Reports and Shiny

R Markdown and Quarto render reports; Shiny builds interactive web applications.
Keep the data and calculation layer separate from the UI. A Shiny app has a
reactive graph: inputs invalidate reactive expressions, which invalidate
outputs. Expensive work should be cached explicitly or moved outside the
per-session reactive path.

```r
library(shiny)

ui <- fluidPage(
  numericInput("n", "Rows", value = 5, min = 1, max = 100),
  tableOutput("head")
)

server <- function(input, output, session) {
  data <- reactive({
    req(input$n)
    head(mtcars, input$n)
  })
  output$head <- renderTable(data())
}

shinyApp(ui, server)
```

The example is illustrative. In production, validate every input, bound the
number of rows and work per request, set a timeout, and do not expose a database
connection or secret in client code. Shiny inputs are untrusted even when the
UI limits them.

### Rcpp and native code

Rcpp maps many R objects to C++ types and reduces the cost of loops that cannot
be vectorised. The boundary still has costs: copying, garbage collection,
exceptions and portability.

```cpp
#include <Rcpp.h>
using namespace Rcpp;

// [[Rcpp::export]]
double sum_squares(NumericVector x) {
  double total = 0;
  for (double value : x) total += value * value;
  return total;
}
```

The example was not compiled. A package needs `Rcpp` in `LinkingTo`, a
`src/` directory, generated exports and a test that runs after installation.
Do not pass an R object to C++ and retain it beyond the call without a
protection strategy.

## Testing and debugging

`testthat` is the common test framework. Test pure functions, schema validation,
edge cases and the packaged behavior. A test that only runs interactively in the
current session is not a regression test.

```r
test_that("read_orders rejects a missing column", {
  path <- tempfile(fileext = ".csv")
  writeLines("customer,total\nada,10", path)
  expect_error(read_orders(path), "missing columns: paid")
})
```

```bash
Rscript -e 'testthat::test_dir("tests/testthat")'
R CMD check --as-cran .
```

Debugging tools:

- `traceback()` after an error shows the call stack.
- `options(error = recover)` enters the frame stack after an error.
- `browser()` or `debug(fun)` steps through a function; remove the call after
  diagnosis.
- `str()`, `class()`, `typeof()` and `dput()` show what an object really is.
- `Rprof()` and `profvis` sample execution time; `tracemem()` can expose copies.
- `rlang::last_error()` and `rlang::last_trace()` help with structured errors.

Do not leave `browser()` in an unattended script; fail with a message and a
non-zero status instead.

## Security

- Never `eval(parse(text = ...))`, `source()` or `load()` untrusted code. R code
  can execute arbitrary commands with the user's permissions.
- Do not read an untrusted RDS file in a privileged process. Prefer CSV, JSON or
  a schema-bound database export for data from outside your trust boundary.
- Review package sources and pin versions with `renv.lock`; installation can run
  code and downloads from a compromised mirror are a supply-chain risk.
- Shiny inputs are untrusted. Validate type, length, range and allowed values;
  never paste an input into SQL, a file path or an R expression.
- Store secrets outside the repository and outside rendered reports. A Shiny
  server can hold a secret; client JavaScript cannot.
- Set upload size limits and timeouts. An R process that reads an unbounded file
  can exhaust memory before your validation runs.
- Use maintained cryptography packages and platform TLS. Do not implement
  cryptographic primitives in R for production security.

## Performance

R performance is mostly vectorisation, allocation and data movement:

| Symptom | Likely cause | Check |
| --- | --- | --- |
| Slow loop over a vector | Interpreter overhead per iteration | Vectorise; use `vapply` or a compiled kernel |
| Growing memory | Copy-on-modify or retained closures | `tracemem()`, `object.size()`, `gc()` |
| Slow data-frame row binding | Repeated `rbind()` copies the whole frame | Collect a list, then bind once |
| Slow grouped aggregation | Many small subsets or inefficient join | Use a vectorised package and benchmark |
| Shiny session slow | Expensive reactive reruns | Profile the reactive graph; cache inputs |
| Long package check | Examples, vignettes or tests dominate | Profile the check; do not skip tests to hide failures |

Preallocate vectors with `vector("numeric", n)` and fill by index when a loop is
unavoidable. Prefer `vapply` to `sapply` because it enforces the result type.
For large data, compare base R, `data.table` and `collapse` on the actual
workload; package choice is not a substitute for measuring.

`Rprof()` writes a sampling profile; `profvis` visualises it. A microbenchmark
of a single expression does not prove a pipeline or a Shiny session is fast.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Result has unexpected length | Vector recycling | Assert equal lengths or use an explicit scalar check |
| `NA` appears in a join or model | Factor level missing or key type mismatch | Convert to character, check levels and use `merge()` diagnostics |
| `subscript out of bounds` | Empty result or wrong dimension dropped | Use `drop = FALSE`; check length before indexing |
| Memory does not fall | Retained environment, closure or copy | Inspect with `object.size()` and `gc()`; remove references |
| Code works only in one session | Hidden global variable or `setwd()` | Pass paths and data explicitly; use a project root |
| Package works locally, fails in CI | Missing system library or unpinned dependency | Restore `renv.lock`; declare system requirements |
| Shiny app is slow for one user | Expensive reactive runs per session | Cache shared data; debounce inputs; bound work |
| Report changes on rerun | Unpinned data, package or R version | Record input hash, R version and lock file |

## Verification

```bash
R --version
Rscript -e 'renv::restore()'
Rscript -e 'testthat::test_dir("tests/testthat")'
R CMD build .
R CMD check --as-cran acme-analysis_0.1.0.tar.gz
```

For a report, render it in a clean checkout and compare the output with the
committed artifact. For a Shiny app, start it, exercise the largest input and
the error path, and confirm the process stops cleanly. For Rcpp, run
`R CMD check` after installation, not only `sourceCpp()` in the current session.

No R code on this page was executed. The examples are research notes; verify
them against the R version and package versions the project resolves.

## Sources

- An Introduction to R: <https://cran.r-project.org/doc/manuals/r-release/R-intro.html>
- The R Language Definition: <https://cran.r-project.org/doc/manuals/r-release/R-lang.html>
- Writing R Extensions: <https://cran.r-project.org/doc/manuals/r-release/R-exts.html>
- renv introduction: <https://rstudio.github.io/renv/articles/renv.html>
- Rcpp: <https://www.rcpp.org/>
- Shiny: <https://rstudio.github.io/shiny/>
- testthat: <https://testthat.r-lib.org/>

## Related

- `references/languages/families/data-scientific.md` — R among the scientific
  and array languages.
- `references/application-types/automation/automation-tools.md` — scheduled
  analysis and operational automation.
- `references/engineering/databases/data-engineering.md` — pipelines, data
  contracts and quality.
- `references/engineering/testing/testing.md` — test levels and evidence.
