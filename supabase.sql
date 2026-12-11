-- À coller dans Supabase : SQL Editor > New query > Run.
-- Puis activer : Authentication > Sign In / Providers > "Allow anonymous sign-ins".
--
-- Lave-linge et sèche-linge se réservent séparément, par créneaux de 1h30 entre 7h et 22h
-- (7h00, 8h30, 10h00 ... 20h30), heure de Paris. 4 machines de chaque.

drop table if exists reservations; -- remplace l'ancienne version (efface les réservations existantes)

create table reservations (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('lavage', 'sechage')),
  start timestamptz not null,
  machine int not null check (machine between 1 and 4), -- 4 = nombre de machines de chaque sorte, comme dans config.js
  name text not null check (length(trim(name)) between 1 and 40), -- prénom ou numéro de chambre
  owner uuid not null default auth.uid(),
  unique (kind, start, machine),  -- une machine ne peut pas être prise deux fois
  unique (kind, start, owner)     -- une seule machine de chaque sorte par créneau et par personne
);

alter table reservations enable row level security;
-- Les nouveaux projets Supabase ne donnent plus ces droits automatiquement ; les règles ci-dessous filtrent ensuite.
grant select on reservations to anon, authenticated;
grant insert, delete on reservations to authenticated;

create policy "tout le monde voit les créneaux pris" on reservations
  for select using (true);

-- Max 2 lavages et 2 séchages par semaine (lundi-dimanche), dans les 4 semaines à venir.
create policy "réserver pour soi" on reservations
  for insert to authenticated with check (
    owner = auth.uid()
    and extract(epoch from (start at time zone 'Europe/Paris')
                         - date_trunc('day', start at time zone 'Europe/Paris'))::int
        in (25200, 30600, 36000, 41400, 46800, 52200, 57600, 63000, 68400, 73800) -- 7h00 ... 20h30
    and start > now() - interval '90 minutes'
    and start < now() + interval '4 weeks'
    and (select count(*) from reservations r
         where r.owner = auth.uid() and r.kind = reservations.kind
           and date_trunc('week', r.start at time zone 'Europe/Paris')
             = date_trunc('week', reservations.start at time zone 'Europe/Paris')) < 2
  );

create policy "annuler ses réservations" on reservations
  for delete to authenticated using (owner = auth.uid());
