#!/bin/sh
# Clone the primary on first start, then start the standby. On later starts the
# data directory already exists and PostgreSQL resumes streaming.
set -eu

if [ ! -s "$PGDATA/PG_VERSION" ]; then
  mkdir -p "$PGDATA"
  chmod 700 "$PGDATA"
  chown -R postgres:postgres "$(dirname "$PGDATA")"
  until PGPASSWORD="$REPLICATION_PASSWORD" pg_basebackup \
      -h "$PRIMARY_HOST" -U "$REPLICATION_USER" -D "$PGDATA" \
      -Fp -Xs -P -R -w; do
    echo "waiting for primary $PRIMARY_HOST"
    sleep 2
  done
  chown -R postgres:postgres "$PGDATA"
fi

exec su-exec postgres postgres -c hot_standby=on
