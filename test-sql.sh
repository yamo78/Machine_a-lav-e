#!/bin/sh
# Vérifie les règles de supabase.sql dans un Postgres jetable (Docker). Usage : sh test-sql.sh
set -e
cd "$(dirname "$0")"
c=$(docker run -d --rm -e POSTGRES_PASSWORD=x postgres:16-alpine)
trap 'docker stop "$c" >/dev/null' EXIT
until docker exec "$c" pg_isready -U postgres -q 2>/dev/null; do sleep 1; done
sleep 1
{
cat <<'SQL'
\set ON_ERROR_STOP 1
create role authenticated; create role anon;
create schema auth; grant usage on schema auth to authenticated;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
SQL
cat supabase.sql
cat <<'SQL'
set role authenticated;
-- lundi prochain 10h00 (créneau valide), heure de Paris
create temp table t as select date_trunc('week', now() at time zone 'Europe/Paris') at time zone 'Europe/Paris' + interval '7 days 10 hours' as mon;
create function pg_temp.ins(k text, at timestamptz, m int, n text default 'Ch. 12') returns void language sql as $$ insert into reservations (kind, start, machine, name) values (k, at, m, n) $$;
create function pg_temp.refused(k text, at timestamptz, m int, n text, why text) returns void language plpgsql as $$
begin perform pg_temp.ins(k, at, m, n); raise exception 'FAIL: %', why;
exception when insufficient_privilege or check_violation then null; end $$;
set test.uid = '00000000-0000-0000-0000-00000000000a';
select pg_temp.ins('lavage', mon, 1) from t;
select pg_temp.ins('lavage', mon + interval '1 day', 1) from t;
select pg_temp.ins('sechage', mon, 1) from t;                    -- séchage compté à part
select pg_temp.ins('lavage', mon + interval '1 week', 1) from t; -- autre semaine
select pg_temp.refused('lavage', mon + interval '2 days', 1, 'Léa', '3e lavage accepté') from t;
select pg_temp.refused('lavage', mon - interval '14 days', 2, 'Léa', 'passé accepté') from t;
select pg_temp.refused('sechage', mon + interval '1 hour', 2, 'Léa', 'créneau 11h00 accepté') from t;
select pg_temp.refused('sechage', mon - interval '4 hours', 2, 'Léa', 'créneau 6h00 accepté') from t;
select pg_temp.refused('sechage', mon + interval '12 hours', 2, 'Léa', 'créneau 22h00 accepté') from t;
select pg_temp.refused('sechage', mon + interval '3 hours', 2, '  ', 'nom vide accepté') from t;
select pg_temp.refused('repassage', mon + interval '3 hours', 2, 'Léa', 'type inconnu accepté') from t;
do $$ begin
  begin insert into reservations (kind, start, machine, name, owner) select 'sechage', mon + interval '3 hours', 2, 'x', '00000000-0000-0000-0000-00000000000b' from t; raise exception 'FAIL: réservé pour un autre';
  exception when insufficient_privilege then null; end;
end $$;
set test.uid = '00000000-0000-0000-0000-00000000000b';
do $$ begin
  begin perform pg_temp.ins('lavage', (select mon from t), 1); raise exception 'FAIL: machine prise deux fois';
  exception when unique_violation then null; end;
end $$;
select pg_temp.refused('lavage', mon, 5, 'Tom', 'machine 5 acceptée') from t;
select pg_temp.ins('lavage', mon + interval '10 hours 30 minutes', 4, 'Tom') from t; -- 20h30, dernier créneau
delete from reservations where owner = '00000000-0000-0000-0000-00000000000a'; -- ne doit rien supprimer
do $$ begin if (select count(*) from reservations) <> 5 then raise exception 'FAIL: suppression chez un autre'; end if; end $$;
select 'OK';
SQL
} | docker exec -i "$c" psql -U postgres -q -t -A
