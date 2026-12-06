-- Vérifie la migration 20261208000001 : un numéro = une seule catégorie.
-- Ordre : 00_supabase_stub, migrations 1 à 7, seed, puis ce fichier.
\set ON_ERROR_STOP 1

create function pg_temp.chk(label text, ok boolean) returns void language plpgsql as $$
begin
  if not ok then raise exception 'ECHEC : %', label; end if;
  raise notice 'ok : %', label;
end $$;

-- Le seed peut être rejoué sans erreur (il vérifie les numéros avant d'insérer)
\ir ../seed.sql
select pg_temp.chk('seed rejoué : toujours 10 profils de terrain',
  (select count(*) from profiles where role in ('vendeur', 'livreur')) = 10);

-- 1. Numéros enregistrés sous une seule forme
insert into profiles (full_name, phone, role) values ('Test forme', '+224 622 45 00 99', 'client');
select pg_temp.chk('numéro normalisé à l''enregistrement',
  (select phone from profiles where full_name = 'Test forme') = '224622450099');

-- 2. Un second compte sur le même numéro est refusé, quelle que soit la forme saisie
do $$
declare v_msg text;
begin
  begin
    insert into profiles (full_name, phone, role, vehicle) values ('Doublon livreur', '622450099', 'livreur', 'Moto');
    raise exception 'ECHEC : le doublon aurait dû être refusé';
  exception when unique_violation then v_msg := sqlerrm;
  end;
  if v_msg not like '%déjà utilisé par un compte client%' then
    raise exception 'ECHEC : message inattendu : %', v_msg;
  end if;
  raise notice 'ok : doublon refusé avec un message clair (%)', v_msg;
end $$;

do $$
begin
  begin
    update profiles set phone = '661170000' where full_name = 'Test forme';
    raise exception 'ECHEC : le changement vers le numéro d''un livreur aurait dû être refusé';
  exception when unique_violation then raise notice 'ok : changer vers le numéro d''un autre compte est refusé';
  end;
end $$;

-- 3. Connexion par SMS : le numéro d'un livreur ouvre le profil livreur, jamais un second compte
insert into auth.users (id, phone) values
  ('00000000-0000-0000-0000-0000000000a1', '224661170000'),   -- livreur Mamadou
  ('00000000-0000-0000-0000-0000000000a2', '224651230000'),   -- vendeuse Saran
  ('00000000-0000-0000-0000-0000000000a3', '224622450000'),   -- cliente Aïssatou
  ('00000000-0000-0000-0000-0000000000a4', '224622999888');   -- nouveau numéro : devient client
select pg_temp.chk('le numéro du livreur est relié à son profil livreur',
  (select role from profiles where auth_user_id = '00000000-0000-0000-0000-0000000000a1') = 'livreur');
select pg_temp.chk('le numéro du vendeur est relié à son profil vendeur',
  (select role from profiles where auth_user_id = '00000000-0000-0000-0000-0000000000a2') = 'vendeur');
select pg_temp.chk('un numéro inconnu devient client',
  (select role from profiles where auth_user_id = '00000000-0000-0000-0000-0000000000a4') = 'client');
select pg_temp.chk('aucun numéro n''a deux profils',
  not exists (select 1 from profiles where phone is not null group by phone having count(*) > 1));

-- Un autre compte d'authentification arrivant sur un numéro déjà relié ne crée rien et ne casse pas la connexion
insert into auth.users (id, phone) values ('00000000-0000-0000-0000-0000000000a5', '224661170000');
select pg_temp.chk('second compte d''authentification sur le même numéro : aucun nouveau profil',
  not exists (select 1 from profiles where auth_user_id = '00000000-0000-0000-0000-0000000000a5')
  and (select count(*) from profiles where phone = '224661170000') = 1);

-- 4. Seul un compte client agit comme client
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a3';
select pg_temp.chk('la cliente a sa fiche client', current_customer_id() is not null);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
select pg_temp.chk('le livreur n''a pas de fiche client', current_customer_id() is null);
select pg_temp.chk('le livreur ne voit aucune commande de client', jsonb_array_length(my_orders()) = 0);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a2';
select pg_temp.chk('le vendeur n''a pas de fiche client', current_customer_id() is null);

-- 5. Chaque type d'envoi est réservé à sa catégorie
select pg_temp.chk('vendeur : commande client refusée',
  (app_sync('order', 'ord-v', '{"format":"kg12","address":"Kipé","slot":"8h","payment":"cash"}')->>'ok')::boolean is false);
select pg_temp.chk('vendeur : livraison refusée',
  (app_sync('delivery', 'del-v', '{"ref":"BLU-0412","weight":12}')->>'ok')::boolean is false);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
select pg_temp.chk('livreur : commande client refusée',
  (app_sync('order', 'ord-l', '{"format":"kg12","address":"Kipé","slot":"8h","payment":"cash"}')->>'ok')::boolean is false);
select pg_temp.chk('livreur : vente refusée',
  (app_sync('sale', 'sale-l', '{"bottleCode":"BLU-12K-000001","type":"exchange","payment":"cash"}')->>'ok')::boolean is false);
select pg_temp.chk('livreur : clôture de journée refusée',
  (app_sync('sale', 'close-l', '{"closeDay":true,"sales":1,"total":1,"cash":1}')->>'ok')::boolean is false);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a3';
select pg_temp.chk('client : vente refusée',
  (app_sync('sale', 'sale-c', '{"bottleCode":"BLU-12K-000001","type":"exchange","payment":"cash"}')->>'ok')::boolean is false);
select pg_temp.chk('client : demande de réassort refusée',
  (app_sync('restock', 'rs-c', '{"request":true,"format":"kg12","qty":5}')->>'ok')::boolean is false);
select pg_temp.chk('client : sa commande passe',
  (app_sync('order', 'ord-c', '{"format":"kg12","address":"Kipé","slot":"8h","payment":"cash"}')->>'ok')::boolean is true);
reset role;

-- 6. Changer de catégorie détache la fiche client
update profiles set role = 'livreur', vehicle = 'Moto 77'
 where auth_user_id = '00000000-0000-0000-0000-0000000000a3';
select pg_temp.chk('la fiche client n''est plus liée au compte devenu livreur',
  (select profile_id from customers where phone = '224622450000') is null);
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a3';
select pg_temp.chk('ce compte n''agit plus comme client', current_customer_id() is null);
reset role;

-- 7. Le contrôle du dashboard est vide
select pg_temp.chk('aucun conflit de numéro',
  (select count(*) from v_phone_conflicts) = 0);
