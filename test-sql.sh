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
-- lundi prochain 10h, heure de Paris
create temp table t as select date_trunc('week', now() at time zone 'Europe/Paris') at time zone 'Europe/Paris' + interval '7 days 10 hours' as mon;
set test.uid = '00000000-0000-0000-0000-00000000000a';
insert into reservations (start, machine) select mon, 1 from t;
insert into reservations (start, machine) select mon + interval '1 day', 1 from t;
do $$ begin
  begin insert into reservations (start, machine) select mon + interval '2 days', 1 from t; raise exception 'FAIL: 3e réservation acceptée';
  exception when insufficient_privilege then null; end;
  begin insert into reservations (start, machine) select mon + interval '1 week', 1 from t;
  exception when others then raise exception 'FAIL: semaine suivante refusée'; end;
  begin insert into reservations (start, machine) values (now() - interval '2 hours', 1); raise exception 'FAIL: passé accepté';
  exception when insufficient_privilege or check_violation then null; end;
  begin insert into reservations (start, machine) values (date_trunc('hour', now()) + interval '30 minutes', 1); raise exception 'FAIL: demi-heure acceptée';
  exception when check_violation then null; end;
  begin insert into reservations (start, machine, owner) select mon + interval '3 hours', 1, '00000000-0000-0000-0000-00000000000b' from t; raise exception 'FAIL: réservé pour un autre';
  exception when insufficient_privilege then null; end;
end $$;
set test.uid = '00000000-0000-0000-0000-00000000000b';
do $$ begin
  begin insert into reservations (start, machine) select mon, 1 from t; raise exception 'FAIL: machine prise deux fois';
  exception when unique_violation then null; end;
  begin insert into reservations (start, machine) select mon, 3 from t; raise exception 'FAIL: machine 3 acceptée';
  exception when check_violation then null; end;
end $$;
insert into reservations (start, machine) select mon, 2 from t;
delete from reservations where machine = 1; -- ne doit rien supprimer (pas à b)
do $$ begin if (select count(*) from reservations) <> 4 then raise exception 'FAIL: suppression chez un autre'; end if; end $$;
select 'OK';
SQL
} | docker exec -i "$c" psql -U postgres -q -t -A
