-- À coller dans Supabase : SQL Editor > New query > Run.
-- Puis activer : Authentication > Sign In / Providers > "Allow anonymous sign-ins".
--
-- Une réservation = 1h30 de lave-linge à "start", puis 1h30 de sèche-linge juste après.
-- Les créneaux commencent toutes les 1h30 (0h00, 1h30, 3h00...) : le sèche-linge d'un créneau
-- tourne pendant le lavage du créneau suivant, donc 4 réservations possibles par créneau.

drop table if exists reservations; -- remplace l'ancienne version (efface les réservations existantes)

create table reservations (
  id bigint generated always as identity primary key,
  start timestamptz not null,
  machine int not null check (machine between 1 and 4), -- 4 = nombre de lave-linge, comme dans config.js
  owner uuid not null default auth.uid(),
  unique (start, machine),  -- une machine ne peut pas être prise deux fois
  unique (start, owner)     -- une seule machine par créneau et par personne
);

alter table reservations enable row level security;
-- Les nouveaux projets Supabase ne donnent plus ces droits automatiquement ; les règles ci-dessous filtrent ensuite.
grant select on reservations to anon, authenticated;
grant insert, delete on reservations to authenticated;

create policy "tout le monde voit les créneaux pris" on reservations
  for select using (true);

-- Heure de Paris. Créneaux alignés sur 1h30 depuis minuit, dans les 4 semaines à venir,
-- max 2 réservations par semaine (lundi-dimanche).
create policy "réserver pour soi" on reservations
  for insert to authenticated with check (
    owner = auth.uid()
    and extract(epoch from (start at time zone 'Europe/Paris')
                         - date_trunc('day', start at time zone 'Europe/Paris'))::int % 5400 = 0
    and start > now() - interval '90 minutes'
    and start < now() + interval '4 weeks'
    and (select count(*) from reservations r
         where r.owner = auth.uid()
           and date_trunc('week', r.start at time zone 'Europe/Paris')
             = date_trunc('week', reservations.start at time zone 'Europe/Paris')) < 2
  );

create policy "annuler ses réservations" on reservations
  for delete to authenticated using (owner = auth.uid());
