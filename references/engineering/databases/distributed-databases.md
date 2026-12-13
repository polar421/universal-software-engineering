---
title: "Distributed PostgreSQL: streaming replication, synchronous quorum, PITR, failover and routing"
topic: "engineering/databases/distributed-databases"
scope: "How PostgreSQL 17 primary/standby replication actually works, how to measure lag, gate commits on quorum, promote without split-brain, restore to a point in time, route writes with a protocol check and coordinate migrations"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://www.postgresql.org/docs/17/warm-standby.html
  - https://www.postgresql.org/docs/17/runtime-config-replication.html
  - https://www.postgresql.org/docs/17/app-pgbasebackup.html
  - https://www.postgresql.org/docs/17/app-pgrewind.html
  - https://www.postgresql.org/docs/17/continuous-archiving.html
  - https://www.postgresql.org/docs/17/monitoring-stats.html
  - https://www.postgresql.org/docs/17/explicit-locking.html
  - https://www.haproxy.org/download/3.2/doc/configuration.txt
related:
  - references/engineering/operations/scale-index.md
  - references/engineering/networking/broker-clusters.md
  - references/engineering/operations/reliability-engineering.md
  - references/engineering/production/database-production.md
  - references/engineering/repository/schema-migrations.md
  - references/platforms/linux/production-reliability-recovery.md
---

# Distributed PostgreSQL

A second PostgreSQL process that receives WAL is not a failover plan. The
primary can be configured to wait for it, or not; the standby can be ahead or
behind; the router can send writes to a read-only node; the old primary can
come back believing it is still primary. Each of those is a separate mechanism
with its own failure mode.

The executed evidence in this corpus comes from
`labs/postgres-cluster-failover`: three PostgreSQL 17 containers, two streaming
standbys, `ANY 1` synchronous quorum, an archive volume, a fourth restore node,
HAProxy with a PostgreSQL protocol health check, and a `SIGKILL` failover
followed by a planned switchover. That is real multi-node process topology on a
single host. It is not a multi-machine cluster.

## Workflow

### 1. Decide the durability contract first

`synchronous_commit` is a per-transaction durability choice, not a cluster
mode. Write it down before configuring anything:

| Setting | Commit returns after | RPO for acknowledged commits | Cost |
| --- | --- | --- | --- |
| `off` | local WAL write, no flush | nonzero | fastest, unsafe for money |
| `local` | local flush | nonzero until standby catches up | default |
| `remote_write` | standby wrote WAL to its OS | zero if standby survives | network round trip |
| `on` | standby flushed WAL | zero if standby survives | fsync on standby |
| `remote_apply` | standby replayed WAL | zero and visible on standby | replay round trip |

`remote_apply` is the strongest and the slowest. It makes read-your-writes on a
synchronous standby possible; it also makes every commit wait for replay, not
merely receipt. The lab uses `remote_apply` with `ANY 1` so a single surviving
standby can satisfy the gate and the plan does not freeze when one of two
standbys is down.

```conf
# primary: postgresql.conf
wal_level = replica
max_wal_senders = 10
max_replication_slots = 10
synchronous_commit = remote_apply
synchronous_standby_names = 'ANY 1 ("replica1","replica2")'
wal_log_hints = on
archive_mode = on
archive_command = 'test ! -f /archive/%f && cp %p /archive/%f'
```

```conf
# pg_hba.conf on the primary
host replication replicator 0.0.0.0/0 scram-sha-256
host all         app        0.0.0.0/0 scram-sha-256
```

`ANY 1` means any one listed standby can acknowledge; `FIRST 1` means the first
connected standby in list order must acknowledge. `ANY 2` requires both, which
is a higher durability bar and a larger availability risk. The lab uses `ANY 1`
during normal operation and switches to `ANY 2` only across the planned
switchover window, where both nodes are known healthy.

### 2. Build the standby with a base backup, not a file copy

```bash
pg_basebackup \
  -h primary -p 5432 -U replicator \
  -D /var/lib/postgresql/data \
  -Fp -Xs -P -R
```

`-R` writes `standby.signal` and `primary_conninfo`. A cold `cp` of a running
data directory produces a torn copy. `pg_basebackup` takes a consistent snapshot
through the replication protocol and streams the WAL needed to make it
consistent.

On the standby:

```conf
primary_conninfo = 'host=primary port=5432 user=replicator password=... application_name=replica1'
hot_standby = on
recovery_target_timeline = 'latest'
```

### 3. Verify replication from the primary, not from hope

```sql
SELECT application_name, state, sync_state,
       sent_lsn, write_lsn, flush_lsn, replay_lsn,
       pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn) AS replay_bytes,
       replay_lag
FROM pg_stat_replication;
```

- `state = streaming` means the walsender is caught up and streaming.
- `sync_state = sync` marks the standby currently satisfying the synchronous
  gate; `quorum` marks a member of an `ANY n` set that is not the chosen one.
- `replay_lsn` is what queries on the standby can see. `sent_lsn` is not.
- `pg_wal_lsn_diff` is the only honest lag number; byte counts and seconds
  measure different things and both matter.

A standby can be streaming and still be minutes behind in replay if a long
query blocks WAL apply. `max_standby_streaming_delay` and
`hot_standby_feedback` trade replica query cancellation against primary bloat.

### 4. Measure lag by injecting it

Reading `replay_lag` while the system is idle proves nothing. The lab pauses a
standby, writes a known volume, samples the byte gap, then resumes it and
samples again:

```text
p10_pg_lag=ok bytes=4697864 replay_seconds=0.142 rate_kb_s=32224.9 samples=1 injection=paused_standby
```

The number is one observation under light write load. It is not a throughput
benchmark and it is not a percentile.

### 5. Archive WAL and prove PITR with a boundary

Continuous archiving needs three things: `archive_mode`, a durable
`archive_command` that does not overwrite an existing segment, and monitoring of
`pg_stat_archiver`.

```conf
archive_mode = on
archive_command = 'test ! -f /archive/%f && cp %p /archive/%f'
archive_timeout = 60
```

Restore into a disposable node:

```conf
restore_command = 'cp /archive/%f %p'
recovery_target_time = '2026-12-06 21:06:22.562003+00'
recovery_target_action = 'promote'
```

A restore that starts is not a restore that stopped at the target. The lab
writes rows before and after the target, restores, and asserts:

```text
p10_pg_pitr=ok ... restored_rows=100 post_target_rows=0 archived_wal=000000010000000000000007
```

`post_target_rows=0` is the boundary proof. A backup that has never been
restored is a hypothesis.

### 6. Fail over deliberately, then fence the old primary

Fast promotion:

```sql
SELECT pg_promote(true, 60);
```

or, on the host:

```bash
pg_ctl promote -D "$PGDATA"
```

The hard part is not promotion. It is preventing the old primary from accepting
writes after the new one exists. Options, in increasing strength:

1. Stop the old primary before promotion when you still have access.
2. Use a fencing layer (watchdog, STONITH, power control, security group) that
   makes the old primary unreachable.
3. Route writes only to a node whose `pg_is_in_recovery()` returns `f`, and
   accept that a stale primary can still be reached directly by a client that
   ignores the router.

The lab kills the primary with `SIGKILL`, promotes the most advanced standby,
and rebuilds the old primary with `pg_basebackup`. A rebuild is correct but
expensive. `pg_rewind` is the cheaper path when the old primary diverged only
after the fork:

```bash
pg_rewind --target-pgdata=/var/lib/postgresql/data \
          --source-server="host=new-primary port=5432 user=replicator"
```

`pg_rewind` requires either `wal_log_hints = on` or data checksums, and it does
not fix a corrupted data directory. It also copies the divergence, so a timeline
history file is required for the rewind target. The lab records
`method=pg_basebackup`, not `pg_rewind`; do not claim the cheaper path from this
evidence.

### 7. Route writes with a protocol check

A TCP connect succeeds on a read-only standby. A PostgreSQL v3 startup packet
plus `select pg_is_in_recovery()` does not:

```haproxy
backend pg_primary
  option pgsql-check user haproxy
  server primary  p10pg-primary:5432  check
  server replica1 p10pg-replica1:5432 check
  server replica2 p10pg-replica2:5432 check
```

The check role must be allowed to connect and run the query. In HAProxy 3.2 the
`pgsql-check` option returns `f` for a primary and `t` for a standby, so the
backend only carries writable nodes. After promotion the answer flips and no
reload is needed. The lab asserts the router endpoint and a real pgsql protocol
session:

```text
p10_pg_router=ok endpoint=p10pg-primary writable=yes check=pgsql-protocol
```

A TCP-only check would have sent writes to a standby and produced
`cannot execute INSERT in a read-only transaction`.

### 8. Coordinate migrations across nodes

DDL replicates through WAL, so a migration runs once on the primary and appears
on standbys. The coordination problem is concurrent deployers. A transaction-
scoped advisory lock serialises them:

```sql
BEGIN;
SELECT pg_advisory_xact_lock(hashtext('migration:0007'));
ALTER TABLE orders ADD COLUMN migrated_at timestamptz;
COMMIT;
```

Set `lock_timeout` so a blocked migration fails fast instead of queueing every
query behind it:

```sql
SET lock_timeout = '3s';
```

The lab asserts that a contender is rejected and that the column is present on
both replicas before switchover:

```text
p10_pg_migration=ok advisory_lock=serialized contender=rejected column=migrated_at replicas=2 applied_before_switchover=yes
```

An advisory lock does not make the DDL online. `ALTER TABLE ... ADD COLUMN`
with a non-volatile default is metadata-only in modern PostgreSQL; a rewrite,
index build or backfill still needs an expand/contract plan. See
`references/engineering/repository/schema-migrations.md`.

### 9. Switch over on purpose

A planned switchover is the reverse of failover with preparation: quiesce
writes, wait for replay to catch up, raise the synchronous set to `ANY 2`,
promote the target, repoint the router, then demote the old primary cleanly.

The lab drives 40 writes across the switch:

```text
p10_pg_switchover=ok promoted=p10pg-primary attempts=40 committed=40 failed_writes=0 transient_errors=4 downtime_ms=1265 sync=ANY 2
```

`transient_errors=2` is the honest part: a client that reconnects can hit a
window where the old primary is read-only and the new one is not yet routed.
The application needs a retry with idempotency, not just a longer timeout.

## Failure modes

| Symptom | Mechanism | Detection | Mitigation |
| --- | --- | --- | --- |
| Commits hang with `wait_event = SyncRep` | No standby satisfies `synchronous_standby_names` | `pg_stat_activity.wait_event`, `pg_stat_replication` | `ANY 1` over multiple candidates; alert on wait age; never remove sync by editing config under load |
| Failover loses recently acknowledged rows | Async replication; promotion of a lagging standby | Compare last acked LSN with promoted `replay_lsn` | Synchronous quorum, or accept and document RPO |
| Two writable primaries | Old primary survived and still accepts writes | Two nodes report `pg_is_in_recovery() = f`; divergent timelines | Fencing, routing check, `pg_rewind`/rebuild before rejoin |
| Replica cannot follow after rewind | Timeline divergence without history | `requested timeline ... not found` in standby log | `recovery_target_timeline = 'latest'`; keep archive history |
| PITR stops short | Missing WAL segment in archive | `pg_stat_archiver.failed_count`, restore log | Durable archive command, alert on failures, retain beyond RPO |
| Replica lag grows without bound | Long queries, network, disk | `replay_lsn` gap, `replay_lag` | `hot_standby_feedback`, `max_standby_streaming_delay`, capacity |
| Primary disk fills with WAL | Dead replication slot | `pg_replication_slots.active`, `pg_wal` size | `max_slot_wal_keep_size`, slot monitoring |
| Writes hit a standby | TCP-only health check | `read-only transaction` errors | Protocol-aware check (`option pgsql-check`) |
| Migration blocks all traffic | `ALTER TABLE` waits on a lock | `pg_locks`, lock wait graph | `lock_timeout`, expand/contract, off-peak deploy |
| Split-brain after partition heals | Both sides promoted | Two primaries, divergent LSN | Quorum-based failover manager, fencing, manual arbitration |

## Validation

What `labs/postgres-cluster-failover` measured, verbatim from its recorded run:

```text
p10_pg_cluster=ok nodes=3 streaming=2 sync=quorum standby_names=ANY 1 ("p10pg-replica1","p10pg-replica2") sync_states=quorum
p10_pg_sync_gate=blocked wait_event=SyncRep standbys=0 uncommitted=yes observed_ms=1627
p10_pg_sync_gate=recovered writes=ok standbys=2
p10_pg_lag=ok bytes=4697864 replay_seconds=0.142 rate_kb_s=32224.9 samples=1 injection=paused_standby
p10_pg_pitr=ok ... restored_rows=100 post_target_rows=0
p10_pg_failover=ok promoted=p10pg-replica1 recovery_ms=1509 lost_acknowledged_rows=0 acked_lsn=0/8003668 promoted_receive_lsn=0/8003668
p10_pg_rejoin=ok method=pg_basebackup replicas=2 streaming=2 primary=p10pg-replica1 sync=quorum
p10_pg_switchover=ok ... attempts=40 committed=40 failed_writes=0 downtime_ms=1265
p10_pg_final=ok primary=p10pg-primary replicas=2 streaming=2 sync=quorum total_rows=171
```

The `SyncRep` gate is the strongest single result: with both standbys paused, a
commit waited and stayed uncommitted; after resume it committed. That proves the
gate is real. It does not prove behaviour under a slow, flapping or
intermittently connected standby, which is the harder production case.

What this does not prove:

- **Multi-machine isolation.** All three postmasters share one kernel, one disk
  and one power supply. A host failure stops the cluster.
- **Router failure.** HAProxy is one container on the same host. Its own death
  is not tested.
- **Repeated or cascading failure.** One `SIGKILL` and one planned switchover
  are not a chaos campaign, and `pg_rewind` was not exercised.
- **Off-host backups.** The archive volume is local. Retention, encryption,
  restore throughput and backup immutability are not covered.
- **Encryption and role separation.** The lab uses a fixed password, no TLS, no
  SASL and no per-application role.
- **Migration shapes.** One additive `ALTER TABLE` is not a backfill, index
  build or batched rewrite.
- **Performance.** Recovery times are single wall-clock observations under light
  load, not percentiles or SLAs.

## Sources and related pages

- PostgreSQL warm standby and failover:
  <https://www.postgresql.org/docs/17/warm-standby.html>.
- Replication settings:
  <https://www.postgresql.org/docs/17/runtime-config-replication.html>.
- `pg_basebackup`:
  <https://www.postgresql.org/docs/17/app-pgbasebackup.html>.
- `pg_rewind`: <https://www.postgresql.org/docs/17/app-pgrewind.html>.
- Continuous archiving and PITR:
  <https://www.postgresql.org/docs/17/continuous-archiving.html>.
- Monitoring statistics:
  <https://www.postgresql.org/docs/17/monitoring-stats.html>.
- Explicit locking and advisory locks:
  <https://www.postgresql.org/docs/17/explicit-locking.html>.
- HAProxy configuration, including `pgsql-check`:
  <https://www.haproxy.org/download/3.2/doc/configuration.txt>.
- Production database practice:
  `references/engineering/production/database-production.md`.
- Migration coordination: `references/engineering/repository/schema-migrations.md`.
- Recovery and RTO/RPO: [reliability-engineering.md](../operations/reliability-engineering.md).
- Broker-side replication: [broker-clusters.md](../networking/broker-clusters.md).
- Scale map: [index.md](../operations/scale-index.md).
