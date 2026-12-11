-- À coller une fois dans Supabase : SQL Editor > New query > Run.
-- Puis activer : Authentication > Sign In / Providers > "Allow anonymous sign-ins".

create table reservations (
  id bigint generated always as identity primary key,
  start timestamptz not null check (date_trunc('hour', start) = start),
  machine int not null check (machine between 1 and 2), -- 2 = nombre de machines, comme dans config.js
  owner uuid not null default auth.uid(),
  unique (start, machine),  -- une machine ne peut pas être prise deux fois
  unique (start, owner)     -- pas deux machines à la même heure pour la même personne
);

alter table reservations enable row level security;
-- Les nouveaux projets Supabase ne donnent plus ces droits automatiquement ; les règles ci-dessous filtrent ensuite.
grant select on reservations to anon, authenticated;
grant insert, delete on reservations to authenticated;

create policy "tout le monde voit les créneaux pris" on reservations
  for select using (true);

-- Semaine = lundi-dimanche, heure de Paris. Max 2 réservations par semaine, dans les 4 semaines à venir.
create policy "réserver pour soi" on reservations
  for insert to authenticated with check (
    owner = auth.uid()
    and start >= date_trunc('hour', now())
    and start < now() + interval '4 weeks'
    and (select count(*) from reservations r
         where r.owner = auth.uid()
           and date_trunc('week', r.start at time zone 'Europe/Paris')
             = date_trunc('week', reservations.start at time zone 'Europe/Paris')) < 2
  );

create policy "annuler ses réservations" on reservations
  for delete to authenticated using (owner = auth.uid());
