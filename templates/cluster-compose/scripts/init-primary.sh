#!/bin/sh
# Runs once on an empty primary data directory.
set -eu

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<SQL
create role ${REPLICATION_USER} with replication login password '${REPLICATION_PASSWORD}';
create table if not exists events (
  id bigserial primary key,
  payload text not null,
  created_at timestamptz not null default now()
);
SQL

# The official image already appends a host-all rule for replication; keep the
# file explicit so the lab does not depend on image internals.
echo "host replication ${REPLICATION_USER} 0.0.0.0/0 scram-sha-256" >> "$PGDATA/pg_hba.conf"
