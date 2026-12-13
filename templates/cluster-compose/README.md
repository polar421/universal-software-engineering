---
title: "Template: three-node PostgreSQL compose cluster"
topic: "templates/cluster-compose/README"
scope: "A single-host, three-container PostgreSQL 17 streaming-replication cluster behind HAProxy, with a synchronous-quorum option, health checks, promotion runbook and explicit non-goals"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://www.postgresql.org/docs/17/warm-standby.html
  - https://www.postgresql.org/docs/17/runtime-config-replication.html
  - https://www.postgresql.org/docs/17/app-pgbasebackup.html
  - https://www.haproxy.org/download/3.2/doc/configuration.txt
related:
  - references/engineering/databases/distributed-databases.md
  - references/engineering/production/database-production.md
  - labs/postgres-cluster-failover/README.md
---

# Three-node PostgreSQL compose cluster

A starting topology for practising streaming replication, synchronous quorum,
lag observation and manual promotion on one Linux host. It is a template, not a
production deployment: every "node" is a container sharing one kernel, disk and
power supply.

## Files

- `docker-compose.yml`: primary, two standbys, HAProxy, one bridge network.
- `scripts/init-primary.sh`: creates the replication role and the app database.
- `scripts/start-replica.sh`: clones the primary with `pg_basebackup -R` on
  first start, then starts the standby.
- `scripts/promote.sh`: promotes a named standby and prints the new timeline.
- `haproxy.cfg`: primary on 5432, read-only standbys on 5433, health checks.

## Run

```bash
docker compose up -d
docker compose exec pg-primary psql -U postgres -c "select * from pg_stat_replication;"
docker compose exec pg-primary psql -U postgres -c "show synchronous_standby_names;"
```

`sync` mode is off by default so the stack starts without a quorum. To require
one standby to acknowledge writes:

```bash
docker compose exec pg-primary psql -U postgres -c \
  "alter system set synchronous_standby_names = 'ANY 1 (*)'; select pg_reload_conf();"
```

Then prove the gate: `docker pause pg-replica1 pg-replica2`, write in another
session, and observe `wait_event = SyncRep` with the row uncommitted. Unpause
one standby and the commit completes. This is the exercise the
`postgres-cluster-failover` lab automates.

## Promotion runbook

1. Confirm the primary is gone, not slow: `pg_isready` fails twice, and the
   standby's `pg_stat_wal_receiver` is disconnected.
2. On the most advanced standby:
   `docker compose exec pg-replica1 pg_ctl promote -D /var/lib/postgresql/data`.
3. Point HAProxy at it: edit `haproxy.cfg`'s primary server and reload
   (`docker kill -s HUP <haproxy>`), or use a dynamic resolver.
4. Rebuild the old primary only after it is fenced:
   `pg_basebackup -R` into a fresh volume, never `pg_ctl start` on the old data.
5. Check `pg_stat_replication` on the new primary and write one row.

## What this does not do

- No automatic failover, consensus, fencing or leader election. Promotion is a
  human command; a split brain is possible if the old primary is restarted.
- No `pg_rewind`, timeline-divergence handling or repeated failure injection.
- No off-host backup, WAL archive, retention, encryption or restore drill.
- No TLS, SCRAM, role separation or audit logging; the lab password is public.
- No multi-machine failure, network partition or Kubernetes.

For a lab that measures PITR, failover, rejoin and switchover, see
`labs/postgres-cluster-failover`. For the production checklist, see
`references/engineering/production/database-production.md`.
