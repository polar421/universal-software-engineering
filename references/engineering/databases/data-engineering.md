---
title: "Data engineering: pipelines, formats and data contracts"
topic: "engineering/databases/data-engineering"
scope: "Batch and streaming pipelines, storage formats, transformation, orchestration, quality, schema evolution and governance"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://parquet.apache.org/docs/
  - https://avro.apache.org/docs/
  - https://iceberg.apache.org/docs/latest/
  - https://docs.getdbt.com/
  - https://airflow.apache.org/docs/
  - https://debezium.io/documentation/
  - https://kafka.apache.org/documentation/
related:
  - references/engineering/databases/databases.md
  - references/languages/families/query-languages.md
  - references/engineering/ai/ml-and-inference.md
  - references/engineering/deployment/ci-cd-and-release.md
---

# Data engineering

A data pipeline is a program whose input is another system's behaviour and
whose output other people make decisions from. The failure modes are therefore
different from application code: a pipeline can succeed while producing wrong
numbers, can silently stop updating, and can cost more than the system it
observes. This page covers the storage formats, transformation patterns and
contracts that keep those failures visible.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Pipeline shapes](#pipeline-shapes)
- [Ingestion](#ingestion)
- [Storage formats and layout](#storage-formats-and-layout)
- [Warehouse, lake and lakehouse](#warehouse-lake-and-lakehouse)
- [Transformation](#transformation)
- [Orchestration](#orchestration)
- [Data quality and contracts](#data-quality-and-contracts)
- [Schema evolution](#schema-evolution)
- [Governance and privacy](#governance-and-privacy)
- [A worked pipeline](#a-worked-pipeline)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Designing an ingestion or transformation pipeline, or reviewing one that
  produces reports people trust.
- Choosing between batch, micro-batch and streaming.
- A dashboard shows a number that cannot be reproduced.
- A schema change upstream broke a downstream model.
- Planning backfills, reprocessing or a warehouse migration.
- Handling PII, retention or deletion requests in analytical storage.

Transactional schema design is in `references/engineering/databases/databases.md`; model serving
is in `references/engineering/ai/ml-and-inference.md`.

## Pipeline shapes

| Shape | Latency | Cost/complexity | Use when |
| --- | --- | --- | --- |
| Batch | Minutes to days | Low | Reporting, backfills, large joins, billing |
| Micro-batch | Seconds to minutes | Medium | Near-real-time dashboards, incremental ETL |
| Streaming | Sub-second to seconds | High | Fraud, alerts, operational reactions, event-driven products |
| Lambda (batch + speed layers) | Mixed | Very high | Legacy; two code paths to keep consistent |
| Kappa (stream only) | Streaming | High | Replayable log is the source of truth |

Prefer the simplest shape that meets the actual freshness requirement. A batch
job every 15 minutes is easier to operate and debug than a streaming topology
with exactly-once ambitions. If the business can tolerate an hour of lag, a
streaming system is an expensive way to hide that decision.

## Ingestion

| Source | Mechanism | Watch out for |
| --- | --- | --- |
| Application database | CDC from the write-ahead log/binlog (Debezium) | Snapshot consistency, schema changes, replica load |
| SaaS APIs | Incremental pulls with a cursor | Rate limits, pagination, late-arriving records |
| Files | Object storage landing zone | Partial uploads, duplicate files, no manifest |
| Event streams | Kafka/stream consumers | Ordering per partition, consumer lag, replay |
| Web/mobile events | Collector endpoint | Bots, duplicates, clock skew, PII in payloads |

Rules for a reliable landing zone:

- **Write once, immutably.** Land raw data in a prefix keyed by source and
  ingestion time; never edit it. Reprocessing depends on the raw copy.
- **Make ingestion idempotent.** Use a deterministic file name or an ingested
  batch ID; a retried fetch must overwrite the same object or be deduplicated,
  not create a second copy.
- **Record provenance.** Source system, extraction timestamp, cursor range,
  schema version and row count. When a number is wrong, this is how you find the
  files involved.
- **Handle late data explicitly.** A windowed aggregate must state how late an
  event may arrive and what happens after the watermark passes.
- **Do not trust source timestamps.** Client clocks drift; record both event
  time and ingestion time.

CDC specifics: a consistent snapshot plus streaming changes needs a lock or a
snapshot watermark. If the snapshot and the log are not coordinated, rows
changed during the snapshot can be missed or applied twice. Debezium handles
this with its snapshot modes; verify the mode against the database's replication
capabilities. The sink must be idempotent because the same change can be
delivered again after a restart.

## Storage formats and layout

| Format | Layout | Strengths | Costs |
| --- | --- | --- | --- |
| Parquet | Columnar, compressed | Predicate pushdown, column pruning, wide tables | Not append-friendly at row level; rewrite for updates |
| ORC | Columnar | Similar to Parquet, Hive ecosystem | Less universal outside it |
| Avro | Row, schema in file | Good for streaming and schema evolution | Not columnar; scan-heavy analytics slower |
| JSON | Row, text | Universal, debuggable | Large, no types, slow to parse |
| CSV | Row, text | Universal | No schema, quoting/encoding pitfalls |
| Delta/Iceberg/Hudi | Table format over files | ACID, snapshots, schema evolution, time travel | Metadata service, compaction, learning curve |

Layout decisions that dominate query cost:

- **Partition by the filter users actually apply** (usually date), not by a
  high-cardinality ID. Too many small partitions is worse than none.
- **Target file sizes** in the hundreds of megabytes for analytical scans;
  thousands of tiny files make listing and opening dominate the query.
- **Compact regularly.** Streaming ingestion creates small files; compaction
  rewrites them into larger ones. Without it, performance degrades gradually and
  then sharply.
- **Sort or cluster within partitions** on common filter columns; Parquet row
  group statistics can then skip data.
- **Avoid over-nesting.** Deep arrays are expensive to flatten and awkward for
  SQL engines; model repeated data as a child table when it is large.

Table formats (Iceberg, Delta Lake, Hudi) add a metadata layer: snapshots, ACID
commits, schema evolution and time travel. They solve the "which files are part
of the table right now" problem that plain object storage cannot. Choose one and
use it consistently; mixing formats in one lake creates a metadata problem with
no owner.

## Warehouse, lake and lakehouse

| Architecture | Storage | Compute | Strength | Weakness |
| --- | --- | --- | --- | --- |
| Warehouse | Managed, proprietary | Coupled or separable | Performance, governance, SQL maturity | Cost at scale; less flexible data types |
| Lake | Object storage + files | Decoupled engines | Cheap, flexible, raw data retained | No ACID without a table format; governance is manual |
| Lakehouse | Object storage + table format | Decoupled engines | ACID and openness | Operational maturity varies; compaction and catalog are real work |

The architecture matters less than the contract: who owns each table, what its
schema is, how fresh it is, and who may read which column. A lakehouse without
those is a folder of files.

## Transformation

- **SQL-first where possible.** It is reviewable, portable across engines and
  understood by analysts. Use Python when the transformation is genuinely
  procedural or needs a library.
- **Name models by what they contain**, not by the tool that built them:
  `stg_orders`, `int_order_payments`, `fct_orders`, `dim_customers`.
- **Layer the DAG:** staging (typing, renaming, dedupe) → intermediate (business
  logic) → marts (facts and dimensions). Downstream models should not re-parse
  raw payloads independently.
- **Make every model idempotent.** A rerun over the same input must produce the
  same table, not append duplicates. Use `MERGE`, delete-and-insert for a
  partition, or a deterministic overwrite.
- **Incremental models need a reliable watermark.** Use an `updated_at` that
  changes on every update, or a monotonically increasing change ID. A
  timestamp that only changes on insert silently misses updates.
- **Deduplicate explicitly.** Source systems deliver duplicates; use
  `ROW_NUMBER() OVER (PARTITION BY id ORDER BY updated_at DESC)` and keep one
  row, with a documented tie-breaker.
- **Handle slowly changing dimensions deliberately.** Type 1 overwrites, type 2
  keeps history with validity ranges. Both are valid; an accidental mix is not.

A dbt-style incremental model:

```sql
{{ config(
    materialized='incremental',
    unique_key='order_id',
    incremental_strategy='merge'
) }}

select
    order_id,
    customer_id,
    status,
    total_cents,
    created_at,
    updated_at
from {{ ref('stg_orders') }}
{% if is_incremental() %}
where updated_at > (select coalesce(max(updated_at), '1970-01-01'::timestamptz)
                    from {{ this }})
{% endif %}
```

The `updated_at` watermark has a known flaw: a row updated during the run may
have a timestamp older than the maximum already loaded, and be skipped. For
strict correctness, use a change log with a sequence number, or re-read a
lookback window and merge.

## Orchestration

| Tool | Model | Strength |
| --- | --- | --- |
| Airflow | DAG of tasks, scheduler | Ubiquitous, large provider ecosystem |
| Dagster | Software-defined assets | Asset lineage and local development |
| Prefect | Flows and tasks | Python-native, dynamic flows |
| dbt Cloud / scheduler | Transformation DAG | SQL models with tests and docs |
| Cron + scripts | Time-based | Simple, no dependency graph |

What the orchestrator must provide:

- **Dependencies:** a task runs only when its inputs are complete, not merely
  when the clock says so.
- **Retries with idempotent tasks:** retrying a non-idempotent load duplicates
  data. Fix the task before adding retries.
- **Backfills:** re-run a date range without clobbering current data, with a
  concurrency limit.
- **SLAs and alerts:** a missing partition is an incident; alert on freshness,
  not only on task failure.
- **Observability:** per-task duration, rows processed, bytes read, and the
  commit/run ID that produced each table snapshot.
- **Isolation:** development runs must not write production tables. Use
  environments or schemas.

A DAG that fails silently is worse than no DAG. Make the final task assert the
output (row count > 0, freshness within bounds, key uniqueness) so success means
data, not just exit code 0.

## Data quality and contracts

Quality checks, cheapest first:

| Check | Example | Catches |
| --- | --- | --- |
| Not null | `order_id is not null` | Broken upstream extraction |
| Unique | `count(*) = count(distinct order_id)` | Duplicate delivery or bad join |
| Accepted values | `status in ('paid','pending',...)` | New enum value or typo |
| Referential | Every `customer_id` exists in customers | Orphaned facts |
| Range | `total_cents >= 0` | Sign errors, currency mix-ups |
| Freshness | `max(updated_at) > now() - interval '2 hours'` | Stalled pipeline |
| Row-count anomaly | Today within ±3σ of the 28-day median | Partial load, source outage |
| Distribution | Null rate, mean, p95 within bounds | Silent semantic change |

A data contract makes the expectation explicit between producer and consumer:

```yaml
# Illustrative contract, not a specific vendor schema.
dataset: analytics.orders
owner: data-platform
freshness: 2h
primary_key: [order_id]
columns:
  - name: order_id
    type: string
    required: true
    unique: true
  - name: customer_id
    type: string
    required: true
  - name: status
    type: string
    required: true
    accepted_values: [pending, paid, shipped, cancelled]
  - name: total_cents
    type: int64
    required: true
    min: 0
  - name: updated_at
    type: timestamp
    required: true
```

Contracts are only useful if they are enforced in CI and at runtime: fail the
build when a schema change is breaking, and fail the pipeline when the data
violates the contract.

## Schema evolution

| Change | Compatibility |
| --- | --- |
| Add an optional field with a default | Backward and forward compatible |
| Add a required field without a default | Breaks readers of old data |
| Remove a field | Breaks readers; reserve the name/number |
| Rename a field | Breaking unless aliases are supported |
| Widen an integer type | Usually safe; check the consumer's type |
| Change a timestamp's time zone or unit | Silent semantic break; treat as breaking |
| Change an enum's meaning | Breaking even if the type is unchanged |

Serialization rules:

- **Protobuf:** field numbers are the contract. Never reuse a number; `reserved`
  removed numbers and names. Unknown fields are preserved in proto3, which helps
  rolling upgrades.
- **Avro:** reader and writer schemas are resolved by name; new fields need
  defaults; aliases handle renames. A schema registry enforces compatibility
  rules.
- **JSON Schema:** additive optional fields are safe; required fields and type
  changes are not. Validate at ingestion and at the consumer boundary.

Write compatibility tests: serialize with the old schema, deserialize with the
new one (and the reverse), and assert the values survive. A schema registry that
only checks syntax does not prove semantic compatibility.

## Governance and privacy

- **Classify data at the column level:** public, internal, confidential, PII,
  sensitive. Tag it in the catalog, not in a wiki page nobody updates.
- **Least privilege:** most analysts need aggregated marts, not raw PII. Use
  column masks, views or row filters.
- **Retention:** define how long raw, intermediate and mart data live. Deleting
  "old data" from an immutable lake requires a compaction job, not a `DELETE`.
- **Deletion requests:** immutable files and backups make deletion hard. Design
  for it: keep PII in a narrow, mutable table keyed by subject, or use
  crypto-shredding (encrypt per subject and destroy the key). A tombstone in an
  append-only log must propagate to every derived table.
- **Lineage:** know which tables derive from which sources. Without it, a
  deletion or a correction cannot be scoped.
- **Access logging:** log who queried which sensitive table; audits need
  evidence, not intentions.

## A worked pipeline

```text
object storage (raw, immutable)
  landing/source=shop/date=2026-12-04/*.parquet
        |
        v
  staging: typed, deduplicated, PII masked
        |
        v
  intermediate: joins, business rules
        |
        v
  marts: fct_orders, dim_customers (contract-tested)
        |
        +--> BI dashboards
        +--> ML feature tables
```

An idempotent partition overwrite in SQL:

```sql
BEGIN;

DELETE FROM analytics.fct_orders
WHERE order_date = DATE '2026-12-04';

INSERT INTO analytics.fct_orders (order_id, customer_id, order_date, total_cents)
SELECT o.order_id, o.customer_id, o.order_date::date, o.total_cents
FROM staging.orders o
WHERE o.order_date = DATE '2026-12-04';

COMMIT;
```

For very large partitions, `MERGE` or an atomic table-format commit is better
than delete-and-insert, but the invariant is the same: rerunning the same
partition produces the same rows.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Dashboard number cannot be reproduced | Duplicate rows or a non-deterministic join | Deduplicate, add a uniqueness test, pin the snapshot |
| Pipeline "succeeds" but data is stale | Task completed without producing a partition | Assert freshness and row count in the final task |
| Gradual query slowdown | Small-file accumulation | Compaction job, target file size, fewer partitions |
| Backfill overwrites newer data | Unscoped delete/insert | Scope by partition and watermark; run in a branch/schema |
| Schema change breaks downstream | No compatibility check | Contract tests in CI, schema registry, expand/contract |
| Costs grow without volume growth | Full refresh instead of incremental, or no pruning | Incremental models, partition pruning, column pruning |
| Late events change yesterday's numbers silently | No watermark policy | Define lateness, restate affected windows, document it |
| PII appears in a "safe" table | No column-level lineage or masking | Classify, mask at staging, restrict access, audit |
| Deletion request cannot be honoured | PII spread across immutable files | Narrow PII tables, crypto-shredding, propagate tombstones |

## Verification

```bash
# Inspect Parquet metadata without loading the data
parquet-tools meta data/part-0000.parquet
python -c "import pyarrow.parquet as pq; f=pq.ParquetFile('part-0000.parquet'); print(f.metadata)"

# Check a Kafka consumer group's lag
kafka-consumer-groups.sh --bootstrap-server localhost:9092 --describe --group orders-loader

# Run dbt tests and inspect the generated SQL
dbt test --select fct_orders
dbt compile --select fct_orders

# Query a table format's snapshots (Spark example)
spark-sql -e "SELECT * FROM analytics.orders.snapshots ORDER BY committed_at DESC LIMIT 5"
```

Behavioural checks:

1. Rerun the same partition twice; the row count and a checksum of the key
   columns are identical.
2. Stop the source; the pipeline fails its freshness check within the SLA.
3. Feed a duplicate batch; the dedupe path keeps one row.
4. Add an optional column upstream; downstream models still run and the contract
   test reports the change.
5. Restore a table snapshot and query it; time travel works.

## Sources

- Apache Parquet documentation: https://parquet.apache.org/docs/
- Apache Avro documentation: https://avro.apache.org/docs/
- Apache Iceberg documentation: https://iceberg.apache.org/docs/latest/
- dbt documentation: https://docs.getdbt.com/
- Apache Airflow documentation: https://airflow.apache.org/docs/
- Debezium documentation: https://debezium.io/documentation/
- Apache Kafka documentation: https://kafka.apache.org/documentation/

## Related

- `references/engineering/databases/databases.md` — transactional schemas and query mechanics.
- `references/languages/families/query-languages.md` — SQL dialects and analytical query
  patterns.
- `references/engineering/ai/ml-and-inference.md` — feature tables and model inputs.
- `references/engineering/deployment/ci-cd-and-release.md` — testing and deploying pipeline
  changes.
