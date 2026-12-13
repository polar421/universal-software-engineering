---
title: "Pandas: labelled data, alignment and reliable DataFrame workflows"
topic: "libraries/python/pandas"
scope: "How Pandas represents labelled tabular data, how index alignment and dtype choices change results, and how to build testable, memory-aware data workflows"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://pandas.pydata.org/docs/user_guide/index.html
  - https://pandas.pydata.org/docs/user_guide/10min.html
  - https://pandas.pydata.org/docs/user_guide/copy_on_write.html
  - https://pandas.pydata.org/docs/user_guide/groupby.html
  - https://pandas.pydata.org/docs/user_guide/merging.html
  - https://pandas.pydata.org/docs/user_guide/missing_data.html
  - https://pandas.pydata.org/docs/user_guide/enhancingperf.html
related:
  - references/languages/python/python.md
  - references/libraries/python/numpy.md
  - references/engineering/databases/data-engineering.md
  - references/engineering/testing/testing.md
---

# Pandas

Pandas is a labelled data library built on NumPy arrays. A `Series` is a
one-dimensional array with an index; a `DataFrame` is a set of columns with a
shared row index. The label system is the feature that separates Pandas from a
raw array and the source of many surprising results: operations align by label,
not by position, and a duplicated or misaligned index can turn a simple
assignment into missing data. This page covers the decisions that make a
Pandas workflow correct, testable and predictable.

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

- Loading, cleaning, joining or aggregating labelled tabular data.
- A merge produced more rows than expected, or a column became all `NaN`.
- A chained assignment did not update the frame.
- Memory use is much larger than the CSV or the numeric payload.
- Preparing data for a model, report or database load.
- Read `references/libraries/python/numpy.md` for dense numeric arrays and
  `references/engineering/databases/data-engineering.md` for pipeline design.
  This page owns DataFrame semantics, not the whole data platform.

## The model

```text
DataFrame
  ├─ index        labels for rows (shared by columns)
  ├─ columns      labels for columns
  └─ blocks       one or more typed arrays; dtype is per column
```

A `Series` combines values with an index. A `DataFrame` is column-oriented: each
column has a dtype, and operations usually work column by column. That is why a
frame can hold integers, floats, strings, dates and nullable values at once,
while a NumPy array cannot without an object dtype.

### Alignment is the contract

When two labelled objects are combined, Pandas aligns them on their labels. If
the indexes differ, the result contains the union of labels and missing values
where no match exists. This is powerful and easy to misread:

```python
import pandas as pd

left = pd.Series([10, 20], index=["a", "b"])
right = pd.Series([1, 2], index=["b", "a"])
print((left + right).sort_index())
```

The result is aligned by `a` and `b`, not by row position. A frame read from a
file with the default `RangeIndex` will align differently from a frame whose
index is a business key. Choose the index explicitly.

### Dtypes and missing values

| Dtype family | Use | Watch |
| --- | --- | --- |
| `int64`, `float64`, `bool` | Numeric/boolean columns | Missing values force float or nullable extension dtypes |
| `Int64`, `boolean`, `string` | Nullable extension dtypes | Capitalised names; not the same as NumPy `int64` |
| `category` | Repeated low-cardinality strings | Categories have an ordering and a fixed set |
| `datetime64[ns, tz]` | Timestamp with time zone | Time-zone conversion is not a formatting change |
| `object` | Mixed or Python objects | Slow, memory-heavy and weakly typed; avoid for strings |
| Arrow-backed strings | Large text columns on supported versions | Check installed version and conversion cost |

Pandas uses a missing-value marker (`NA`/`NaN`/`NaT`) that can appear in numeric,
boolean, string and datetime columns. `NaN` is a float concept; nullable
extension dtypes use `pd.NA`. Do not test missing values with `==`; use
`.isna()` or `.notna()`. Decide whether missing means unknown, not applicable,
not collected or zero before filling it.

### Views, copies and Copy-on-Write

A selection may return a view or a copy depending on the operation and the
installed version. Chained assignment (`df[df.x > 0]["y"] = 1`) is therefore
unreliable: it may update a temporary object instead of the original frame.
Recent Pandas versions provide Copy-on-Write semantics, but the default and
configuration depend on the version. Write one explicit assignment:

```python
mask = df["amount"] > 0
df.loc[mask, "flagged"] = True
```

Copy-on-Write does not make every operation free. It delays copies until a
write, but a chain that creates an intermediate frame still creates an
intermediate object. Use `.loc`/`.iloc` for assignment, `.assign` for derived
columns, and avoid `inplace=True` as a style rule; it obscures data flow and is
not consistently faster.

## Working knowledge

### Load with a schema

```python
import pandas as pd

df = pd.read_csv(
    "orders.csv",
    dtype={
        "order_id": "string",
        "customer_id": "string",
        "amount": "float64",
        "currency": "category",
    },
    parse_dates=["created_at"],
    na_values=["", "NULL", "null"],
    keep_default_na=True,
)
```

Specify dtypes for identifiers, money, dates and categorical fields. An order id
is a label, not a number to sum. `parse_dates` is not enough for every format;
use `to_datetime(..., errors="raise", utc=True)` when the format and time zone
matter. Read a sample and check `df.dtypes`, `df.shape` and `df.head()` before
running a pipeline.

### Select and derive

```python
active = df.loc[df["status"].eq("paid"), ["order_id", "amount"]]
df = df.assign(
    amount_cents=(df["amount"] * 100).round().astype("Int64"),
    is_large=df["amount"].ge(1000),
)
```

Use `.loc` for label-based selection and `.iloc` for position-based selection.
Avoid `df["col"][mask] = value`; use `.loc`. `query()` can make complex filters
readable but must not be used with untrusted strings; it is not a security
boundary.

### Group and aggregate

```python
summary = (
    df.groupby(["customer_id", "currency"], observed=True, dropna=False)
      .agg(
          order_count=("order_id", "nunique"),
          revenue=("amount", "sum"),
          first_order=("created_at", "min"),
      )
      .reset_index()
)
```

`observed=True` matters for categorical groupers: it controls whether unused
categories appear. `dropna=False` keeps missing group keys visible. `nunique`
counts distinct non-null values; it is not a row count. Always check the result
grain. A groupby that collapses duplicates can hide a data-quality problem.

### Merge with an explicit cardinality

```python
customers = pd.read_parquet("customers.parquet")
orders = pd.read_parquet("orders.parquet")

joined = orders.merge(
    customers[["customer_id", "segment"]],
    on="customer_id",
    how="left",
    validate="many_to_one",
    indicator=True,
)
assert joined["_merge"].eq("both").all()
```

`validate=` catches a relationship that is not what the code assumes. Without
it, a duplicate key on the right silently multiplies rows. Check row counts
before and after every join. A left join with no match produces missing columns,
not an error. Decide whether that is valid for the report.

### Missing data and types

```python
amount = pd.to_numeric(df["amount"], errors="raise")
missing = amount.isna().sum()

clean = df.assign(
    amount=amount,
    amount_filled=amount.fillna(0.0),
    segment=df["segment"].fillna("unknown").astype("category"),
)
```

Do not use `errors="coerce"` to hide malformed input unless the pipeline has a
quarantine path and a metric for rejected rows. `fillna(0)` changes the meaning
of a missing measurement. For time series, use a documented forward/backward
fill policy and record where it was applied.

### Reshape and export

```python
wide = summary.pivot_table(
    index="customer_id",
    columns="currency",
    values="revenue",
    aggfunc="sum",
    fill_value=0.0,
)

wide.to_parquet("summary.parquet", index=True)
```

`pivot_table` aggregates duplicates by default; `pivot` requires unique
index/column pairs. A pivot that raises is telling you the grain is not what you
thought. Prefer Parquet or Arrow for typed interchange. CSV is useful for
humans but loses dtypes, time zones and null distinctions unless the schema is
documented.

## Testing and debugging

- Use `pandas.testing.assert_frame_equal` and `assert_series_equal`; set
  `check_dtype`, `check_like` and `check_exact` deliberately.
- Test the index, column order and dtypes, not only values. A different index can
  change every later alignment.
- Include empty frames, all-null columns, duplicate keys and time-zone edges.
- Test merge cardinality with `validate=` and assert row counts before and after.
- Capture the input schema in a fixture; a test that reads a mutable remote file
  is not reproducible.
- For a puzzling result, print `.shape`, `.index`, `.dtypes`, `.isna().sum()` and
  a small `.head()` before and after each transformation.
- Use `pd.set_option("display.max_rows", ...)` only for inspection; do not make
  notebook display settings part of production behaviour.

```python
import pandas as pd
import pandas.testing as pdt

def paid_totals(df: pd.DataFrame) -> pd.DataFrame:
    required = {"order_id", "status", "amount"}
    missing = required.difference(df.columns)
    if missing:
        raise ValueError(f"missing columns: {sorted(missing)}")
    paid = df.loc[df["status"].eq("paid"), ["order_id", "amount"]]
    return paid.groupby("order_id", as_index=False)["amount"].sum()

actual = paid_totals(pd.DataFrame({
    "order_id": ["a", "a", "b"],
    "status": ["paid", "paid", "new"],
    "amount": [10.0, 5.0, 99.0],
}))
expected = pd.DataFrame({"order_id": ["a"], "amount": [15.0]})
pdt.assert_frame_equal(actual, expected, check_dtype=False)
```

The example is illustrative and was not executed. The assertion is the useful
part: it fixes the output grain and the schema, not just a printed value.

## Security

- **Pickle:** never `pd.read_pickle` untrusted data. Pickle can execute code.
  Use Parquet, Arrow, CSV with an explicit schema, or a database.
- **Expression evaluation:** `DataFrame.eval` and `query` are not a sandbox for
  untrusted user strings. Do not pass user input as the expression.
- **CSV formula injection:** a cell beginning with `=`, `+`, `-` or `@` can be
  interpreted as a formula when opened in a spreadsheet. Escape or prefix
  exported text according to the consumer's rules.
- **HTML and notebooks:** `to_html` and notebook rendering must escape untrusted
  content. Do not render raw HTML from a data field.
- **SQL:** Pandas does not parameterise queries for you. Use the database
  driver's parameters; never concatenate values into a SQL string.
- **Sensitive data:** a DataFrame can be copied many times, logged by an
  exception, or serialised to disk. Classify columns, redact before logging and
  avoid putting secrets in a frame that outlives the request.
- **Memory denial of service:** a compressed or malformed input can expand far
  beyond its file size. Bound rows, columns and memory before loading.

## Performance

1. Read only needed columns and rows. `usecols`, `nrows` and a column projection
   at the source reduce memory before Pandas sees the data.
2. Choose compact dtypes. `category` for repeated strings and nullable integer
   types for sparse integer columns can save memory; measure the actual frame.
3. Avoid `iterrows`, `itertuples` and Python callbacks for large data. Use
   vectorised column operations, `groupby` aggregations and merges.
4. Avoid repeated full-frame copies. Select columns early, use `.loc` and do not
   chain assignments. Copy-on-Write reduces some copies but not all temporaries.
5. For large joins, check cardinality and sort/merge strategy. A many-to-many
   join can explode memory before you see a result.
6. Chunk or use a query engine for data that does not fit. Pandas is an
   in-memory library; a bigger machine is not a data architecture.
7. Measure peak resident memory, not only wall time. A fast operation that
   doubles memory may fail in production.
8. Record the Pandas version and engine. Behaviour and performance change across
   major releases; an old notebook timing is not a current benchmark.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Column becomes all `NaN` after addition | Index labels do not align | Reset/align the index or use position-based arrays deliberately |
| Merge multiplies rows | Duplicate key on one side | Add `validate=`; deduplicate or aggregate first |
| Chained assignment does nothing | Temporary object was modified | Use one `.loc` assignment |
| `SettingWithCopyWarning` | Selection may be a copy | Select explicitly, then assign with `.loc` |
| Numeric column is `object` | Mixed values or failed parsing | Clean with `to_numeric(errors="raise")` and an explicit dtype |
| Memory grows during groupby | Many groups or object columns | Reduce cardinality, use categoricals, aggregate earlier |
| Dates shift by hours | Time zone or parsing assumption | Parse with `utc=True`, convert explicitly, store the zone |
| Export opens with wrong values | CSV lost dtypes/leading zeros | Use Parquet/Arrow or document the CSV schema |
| Notebook works, pipeline fails | Hidden global state or file order | Make inputs explicit and test the function, not the notebook |

## Verification

```bash
python -c "import pandas as pd; print(pd.__version__)"
python -m pytest -q tests/test_dataframes.py
python - <<'PY'
import pandas as pd
left = pd.DataFrame({"id": [1, 2], "x": [10, 20]})
right = pd.DataFrame({"id": [2, 3], "y": [30, 40]})
out = left.merge(right, on="id", how="left", validate="one_to_one")
assert out.shape == (2, 3)
assert out.loc[out["id"].eq(2), "y"].item() == 30
print(out.dtypes)
PY
```

This page was not executed against a project. Run the checks on the installed
Pandas version. A successful merge assertion proves the fixture's cardinality,
not the production data's; add a data-quality check for duplicate keys.

## Sources

- Pandas, *User guide*: <https://pandas.pydata.org/docs/user_guide/index.html>
- Pandas, *10 minutes to pandas*: <https://pandas.pydata.org/docs/user_guide/10min.html>
- Pandas, *Copy-on-Write*: <https://pandas.pydata.org/docs/user_guide/copy_on_write.html>
- Pandas, *Group by*: <https://pandas.pydata.org/docs/user_guide/groupby.html>
- Pandas, *Merge, join, concatenate*: <https://pandas.pydata.org/docs/user_guide/merging.html>
- Pandas, *Missing data*: <https://pandas.pydata.org/docs/user_guide/missing_data.html>
- Pandas, *Enhancing performance*: <https://pandas.pydata.org/docs/user_guide/enhancingperf.html>

## Related

- `references/languages/python/python.md` — Python environments, typing and packaging.
- `references/libraries/python/numpy.md` — ndarray layout, broadcasting and memory.
- `references/engineering/databases/data-engineering.md` — pipeline contracts and data quality.
- `references/engineering/testing/testing.md` — test design beyond DataFrame assertions.
