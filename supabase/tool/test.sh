#!/usr/bin/env bash
# Applies the desk migrations to a throwaway local Postgres and runs the
# database tests in supabase/tests. Needs PostgreSQL 15 or later server
# binaries (set PG_BINDIR if they are not under /usr/lib/postgresql).
#
# With a command after `--`, it then lets the pipeline and publisher roles
# sign in (no password: the server only listens on a private socket) and
# runs the command with these set:
#   DESK_TEST_DATABASE_URL       as chairside_pipeline
#   DESK_TEST_PUBLISHER_URL      as chairside_publisher
#   DESK_TEST_ADMIN_URL          as the local superuser, only for seeding
#                                test data the roles may not write
# For example:
#   bash supabase/tool/test.sh -- bash -c 'cd tools/pipeline && dart test test/postgres_desk_test.dart'
set -euo pipefail

after=()
if [ "${1:-}" = "--" ]; then
  shift
  after=("$@")
fi

here="$(cd "$(dirname "$0")/.." && pwd)"
bindir="${PG_BINDIR:-$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | sort -V | tail -n 1)}"
if [ ! -x "$bindir/postgres" ]; then
  echo "PostgreSQL server binaries not found; set PG_BINDIR." >&2
  exit 2
fi

work="$(mktemp -d)"
port=54329
# initdb refuses to run as root, so a root shell runs the server as postgres.
as_server() {
  if [ "$(id -u)" = 0 ]; then runuser -u postgres -- "$@"; else "$@"; fi
}
if [ "$(id -u)" = 0 ]; then chown postgres "$work"; fi
cleanup() {
  as_server "$bindir/pg_ctl" -D "$work/data" -m immediate stop >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT

as_server "$bindir/initdb" -D "$work/data" -U postgres --auth=trust --no-sync -E UTF8 >/dev/null
as_server "$bindir/pg_ctl" -D "$work/data" -l "$work/server.log" -w \
  -o "-k $work -p $port -c listen_addresses=''" start >/dev/null

sql() { psql -h "$work" -p "$port" -U postgres -X -q -o /dev/null -v ON_ERROR_STOP=1 "$@"; }
sql -d postgres -c 'create database desk'

echo "Supabase stand-in"
sql -d desk -f "$here/tests/support/supabase_shim.sql"
for file in "$here"/migrations/*.sql; do
  echo "Migration $(basename "$file")"
  sql -d desk -f "$file"
done
sql -d desk -f "$here/tests/support/helpers.sql"
for file in "$here"/tests/*.sql; do
  echo "Test $(basename "$file")"
  sql -d desk -f "$file"
done
echo "All database tests passed."

if [ "${#after[@]}" -gt 0 ]; then
  sql -d desk -c 'alter role chairside_pipeline login'
  sql -d desk -c 'alter role chairside_publisher login'
  socket="host=$work/.s.PGSQL.$port"
  echo "Running: ${after[*]}"
  DESK_TEST_DATABASE_URL="postgresql://chairside_pipeline@/desk?$socket" \
    DESK_TEST_PUBLISHER_URL="postgresql://chairside_publisher@/desk?$socket" \
    DESK_TEST_ADMIN_URL="postgresql://postgres@/desk?$socket" \
    "${after[@]}"
fi
