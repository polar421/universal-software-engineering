#!/bin/sh
# Promote one named standby. Refuses if the old primary still answers.
set -eu

replica="${1:?usage: promote.sh pg-replica1}"
if docker exec p10tpl-pg-primary pg_isready -U postgres -q; then
  echo "refusing: p10tpl-pg-primary still answers; fence it first" >&2
  exit 1
fi

docker exec "$replica" pg_ctl promote -D /var/lib/postgresql/data/pgdata
docker exec "$replica" psql -U postgres -d app -c "select pg_is_in_recovery(), timeline_id from pg_control_checkpoint();"
echo "now point haproxy.cfg's primary server at $replica and reload haproxy" >&2
