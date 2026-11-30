#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_tool docker 'Start a local Docker engine to run the isolated PostgreSQL test.'
image="${SOFTDECK_POSTGRES_TEST_IMAGE:-postgres:18}"
docker image inspect "$image" >/dev/null 2>&1 || {
    printf 'The PostgreSQL test image is unavailable locally: %s\n' "$image" >&2
    exit 1
}
container="$(docker run --detach --network none --pull never --tmpfs /var/lib/postgresql     -e POSTGRES_HOST_AUTH_METHOD=trust "$image")"
trap 'docker rm -f "$container" >/dev/null' EXIT
for ((attempt=0; attempt<30; attempt++)); do
    if docker exec "$container" pg_isready -h 127.0.0.1 -U postgres >/dev/null 2>&1; then break; fi
    sleep 1
done
docker exec "$container" pg_isready -h 127.0.0.1 -U postgres >/dev/null
psql=(docker exec -i "$container" psql -X -v ON_ERROR_STOP=1 -U postgres -d postgres)
"${psql[@]}" <<'SQL'
create role anon nologin;
create role authenticated nologin;
create schema auth;
create table auth.users (id uuid primary key, email text not null);
create function auth.uid() returns uuid language sql stable
as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
grant usage on schema auth to anon, authenticated;
grant execute on function auth.uid() to anon, authenticated;
SQL
for migration in supabase/migrations/*.sql; do
    "${psql[@]}" < "$migration"
done
"${psql[@]}" < supabase/tests/softdeck_workspace.sql
printf 'Cloud migration and RLS checks passed in isolated PostgreSQL.\n'
