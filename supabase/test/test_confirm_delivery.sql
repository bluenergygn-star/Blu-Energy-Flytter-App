-- Vérifie la migration 20261207000002 (scan de la bouteille par le client).
-- Ordre : 00_supabase_stub, migrations 1 à 6, seed, puis ce fichier.
\set ON_ERROR_STOP 1

create function pg_temp.chk(label text, ok boolean) returns void language plpgsql as $$
begin
  if not ok then raise exception 'ECHEC : %', label; end if;
  raise notice 'ok : %', label;
end $$;

insert into auth.users (id, phone) values
  ('00000000-0000-0000-0000-000000000002', '224661170000'),   -- livreur
  ('00000000-0000-0000-0000-000000000003', '224622450000'),   -- cliente Aïssatou
  ('00000000-0000-0000-0000-000000000008', '224622450002');   -- autre client
delete from notifications;

-- Commande BLU-0412 : le livreur la livre avec la bouteille BLU-12K-004104
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
select app_sync('delivery', 'delivery-BLU-0412', '{"ref":"BLU-0412","bottle":"BLU-12K-004104","weight":12.5,"payment":"orangeMoney"}');
reset role;

-- Avant la livraison : confirmation impossible (commande BLU-0415 pas livrée)
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select pg_temp.chk('mes commandes : la livrée est listée avec sa bouteille',
  (select (e->>'bottle') = 'BLU-12K-004104' and (e->>'status') = 'livree' and (e->>'driver') is not null
     from jsonb_array_elements(my_orders()) e where e->>'ref' = 'BLU-0412'));
select pg_temp.chk('mes commandes : seulement les miennes',
  (select count(*) from jsonb_array_elements(my_orders()) e) = (select count(*) from orders where customer_id = current_customer_id()));

-- Mauvaise bouteille : refusée, signalement ouvert, commande toujours « livrée »
select pg_temp.chk('autre bouteille refusée',
  not (confirm_delivery('BLU-0412', 'blu-12k-009999')->>'ok')::boolean);
select pg_temp.chk('autre bouteille : match = false',
  (confirm_delivery('BLU-0412', 'BLU-12K-009999')->>'match')::boolean is false);
reset role;
select pg_temp.chk('la commande reste livrée', (select status::text from orders where ref = 'BLU-0412') = 'livree');
select pg_temp.chk('un seul signalement pour cette bouteille',
  (select count(*) from complaints where order_id = (select id from orders where ref = 'BLU-0412') and type = 'bouteille') = 1);
select pg_temp.chk('signalement : bouteille attendue et scannée citées',
  (select description like '%BLU-12K-009999%' and description like '%BLU-12K-004104%'
     from complaints where order_id = (select id from orders where ref = 'BLU-0412')));

-- Bonne bouteille (écrite en minuscules avec espaces) : commande clôturée
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select pg_temp.chk('bonne bouteille acceptée',
  (confirm_delivery('BLU-0412', ' blu-12k-004104 ')->>'match')::boolean);
select pg_temp.chk('confirmation répétée sans effet',
  (confirm_delivery('BLU-0412', 'BLU-12K-004104')->>'ok')::boolean);
reset role;
select pg_temp.chk('commande clôturée', (select status::text from orders where ref = 'BLU-0412') = 'cloturee');
select pg_temp.chk('heure de clôture enregistrée', (select closed_at is not null from orders where ref = 'BLU-0412'));

-- Collerette invalide
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select pg_temp.chk('collerette invalide refusée',
  not (confirm_delivery('BLU-0412', 'XYZ')->>'ok')::boolean);

-- Commande pas encore livrée
select pg_temp.chk('commande non livrée : confirmation refusée',
  not (confirm_delivery((select ref from orders where customer_id = current_customer_id() and status::text <> 'livree' and status::text <> 'cloturee' limit 1),
                        'BLU-12K-004104')->>'ok')::boolean);

-- Une autre cliente ne peut pas confirmer cette commande
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000008';
select pg_temp.chk('commande d''un autre client : inconnue',
  (confirm_delivery('BLU-0412', 'BLU-12K-004104')->>'message') = 'Commande inconnue');
select pg_temp.chk('mes commandes : rien de l''autre client',
  not exists (select 1 from jsonb_array_elements(my_orders()) e where e->>'ref' = 'BLU-0412'));

-- Livreur : pas de confirmation (il n'a pas de fiche client)
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
select pg_temp.chk('livreur : commande inconnue',
  (confirm_delivery('BLU-0412', 'BLU-12K-004104')->>'message') = 'Commande inconnue');
reset role;

-- Anonyme : refusé
set role anon;
do $$ begin
  perform confirm_delivery('BLU-0412', 'BLU-12K-004104');
  raise exception 'ECHEC : anonyme autorisé';
exception when insufficient_privilege then
  raise notice 'ok : anonyme refusé';
end $$;
reset role;

-- Commande livrée sans bouteille enregistrée : confirmation acceptée, non vérifiée
insert into orders (ref, customer_id, format, amount, status, weighed_kg, delivered_at)
values ('BLU-T900', (select id from customers where phone = '224622450000'), 'kg12', 143500, 'livree', 12.5, now());
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select pg_temp.chk('sans bouteille enregistrée : acceptée, non vérifiée',
  (confirm_delivery('BLU-T900', 'BLU-12K-004200')->>'unverified')::boolean);
reset role;
select pg_temp.chk('sans bouteille enregistrée : clôturée', (select status::text from orders where ref = 'BLU-T900') = 'cloturee');
