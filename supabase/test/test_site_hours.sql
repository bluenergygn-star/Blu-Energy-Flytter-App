-- Vérifie la migration 20261208000002 (heures d'ouverture du point de vente).
-- Ordre : 00_supabase_stub, migrations 1 à 8, seed, puis ce fichier.
\set ON_ERROR_STOP 1

create function pg_temp.chk(label text, ok boolean) returns void language plpgsql as $$
begin
  if not ok then raise exception 'ECHEC : %', label; end if;
  raise notice 'ok : %', label;
end $$;

insert into auth.users (id, phone) values
  ('00000000-0000-0000-0000-0000000000b1', '224651230000'),   -- vendeuse Saran (Relais Taouyah, ferme à 21h)
  ('00000000-0000-0000-0000-0000000000b2', '224661170000'),   -- livreur
  ('00000000-0000-0000-0000-0000000000b3', '224622450000');   -- cliente

-- 1. Les points existants gardent leur heure de fermeture (reprise de l'ancien texte)
select pg_temp.chk('Taouyah ferme à 21h, ouvre à 7h par défaut',
  (select close_time = '21:00' and open_time = '07:00' from sites where code = 'taouyah'));
select pg_temp.chk('Kaloum ferme à 19h',
  (select close_time = '19:00' from sites where code = 'kaloum'));

-- 2. Statut déduit des heures (heure de Conakry = GMT)
select pg_temp.chk('ouvert à 12h',
  (select site_open_now(s, timestamptz '2026-12-08 12:00+00') from sites s where code = 'taouyah'));
select pg_temp.chk('fermé avant l''ouverture (6h59)',
  not (select site_open_now(s, timestamptz '2026-12-08 06:59+00') from sites s where code = 'taouyah'));
select pg_temp.chk('ouvert pile à l''ouverture (7h00)',
  (select site_open_now(s, timestamptz '2026-12-08 07:00+00') from sites s where code = 'taouyah'));
select pg_temp.chk('fermé pile à la fermeture (21h00)',
  not (select site_open_now(s, timestamptz '2026-12-08 21:00+00') from sites s where code = 'taouyah'));
select pg_temp.chk('un point fermé par blue energy reste fermé malgré ses heures (Nongo)',
  not (select site_open_now(s, timestamptz '2026-12-08 12:00+00') from sites s where code = 'nongo'));

-- 3. Le vendeur règle ses heures
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000b1';
select pg_temp.chk('le vendeur règle ses heures par app_sync',
  (app_sync('hours', 'hours-1', '{"site":"taouyah","open":"08:30","close":"18:00"}')->>'ok')::boolean is true);
reset role;
select pg_temp.chk('heures enregistrées sur son site',
  (select open_time = '08:30' and close_time = '18:00' from sites where code = 'taouyah'));
select pg_temp.chk('l''ancien texte de fermeture suit (18h)',
  (select closes_at = '18h' from sites where code = 'taouyah'));
select pg_temp.chk('les autres points ne bougent pas',
  (select close_time = '19:00' from sites where code = 'kaloum'));
select pg_temp.chk('statut suit les nouvelles heures : fermé à 19h, ouvert à 9h, fermé à 8h',
  (select not site_open_now(s, timestamptz '2026-12-08 19:00+00')
      and site_open_now(s, timestamptz '2026-12-08 09:00+00')
      and not site_open_now(s, timestamptz '2026-12-08 08:00+00') from sites s where code = 'taouyah'));
select pg_temp.chk('le réglage est tracé dans le journal du téléphone',
  exists (select 1 from sync_log where event = 'horaires' and detail = 'Ouvert de 8h30 à 18h'));

-- envoi répété : rien ne change, pas d'erreur
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000b1';
select pg_temp.chk('même réglage renvoyé : accepté',
  (app_sync('hours', 'hours-1', '{"open":"08:30","close":"18:00"}')->>'ok')::boolean is true);
select pg_temp.chk('fermeture après minuit permise',
  (vendor_set_hours('18:00', '02:00')->>'ok')::boolean is true);
reset role;
select pg_temp.chk('ouvert à 1h du matin, fermé à 3h',
  (select site_open_now(s, timestamptz '2026-12-08 01:00+00') and not site_open_now(s, timestamptz '2026-12-08 03:00+00')
     from sites s where code = 'taouyah'));

-- refus
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000b1';
select pg_temp.chk('mêmes heures refusées',
  (vendor_set_hours('09:00', '09:00')->>'ok')::boolean is false);
select pg_temp.chk('format invalide refusé',
  (vendor_set_hours('25:00', '20:00')->>'ok')::boolean is false
  and (vendor_set_hours('abc', '20:00')->>'ok')::boolean is false);
-- le vendeur ne peut pas écrire directement dans la table sites
update sites set open_time = '01:00', is_open = false where code = 'taouyah';
reset role;
select pg_temp.chk('écriture directe dans sites impossible pour le vendeur',
  (select open_time = '18:00' and is_open from sites where code = 'taouyah'));

-- 4. Seul un vendeur règle des heures
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000b2';
select pg_temp.chk('livreur : réglage refusé',
  (app_sync('hours', 'hours-l', '{"open":"01:00","close":"05:00"}')->>'ok')::boolean is false);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000b3';
select pg_temp.chk('client : réglage refusé',
  (app_sync('hours', 'hours-c', '{"open":"01:00","close":"05:00"}')->>'ok')::boolean is false);
reset role;
select pg_temp.chk('rien n''a changé',
  (select open_time = '18:00' and close_time = '02:00' from sites where code = 'taouyah'));

-- 5. Ancienne façon : modifier le texte met l'heure à jour, et inversement
update sites set closes_at = '19h30' where code = 'matoto';
select pg_temp.chk('texte 19h30 → close_time 19:30', (select close_time = '19:30' from sites where code = 'matoto'));
update sites set close_time = '22:00' where code = 'matoto';
select pg_temp.chk('close_time 22:00 → texte 22h', (select closes_at = '22h' from sites where code = 'matoto'));
with i as (insert into sites (code, name, closes_at) values ('test-nuit', 'Test', '17h30') returning close_time)
select pg_temp.chk('nouveau point avec seulement un texte de fermeture', (select close_time = '17:30' from i));
do $$ begin
  begin
    update sites set open_time = close_time where code = 'matoto';
    raise exception 'ECHEC : ouverture = fermeture aurait dû être refusée';
  exception when check_violation then raise notice 'ok : ouverture = fermeture refusée par la base';
  end;
end $$;

-- 6. Lecture publique et dashboard
set role anon;
select pg_temp.chk('public_sites lisible sans connexion, avec heures et stock',
  (select (e->>'opens') = '07:00' and (e->>'closes') is not null and (e->>'full_12') is not null and (e->>'open_now') is not null
     from jsonb_array_elements(public_sites()) e where e->>'code' = 'kipe'));
select pg_temp.chk('public_sites : le point fermé par blue energy est signalé',
  (select (e->>'is_open')::boolean is false and (e->>'open_now')::boolean is false
     from jsonb_array_elements(public_sites()) e where e->>'code' = 'nongo'));
select pg_temp.chk('v_sites donne open_now', (select count(*) from v_sites where open_now is not null) = 7);
reset role;
