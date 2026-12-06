-- Vérifie la migration 20261207000001 (commandes du site, clients du vendeur).
-- Ordre : 00_supabase_stub, migrations 1 à 5, seed, puis ce fichier.
-- Chaque contrôle lève une erreur s'il échoue ; « ok : … » s'affiche sinon.
\set ON_ERROR_STOP 1

create function pg_temp.chk(label text, ok boolean) returns void language plpgsql as $$
begin
  if not ok then raise exception 'ECHEC : %', label; end if;
  raise notice 'ok : %', label;
end $$;

create function pg_temp.kinds(p_phone text) returns text language sql as $$
  select coalesce(string_agg(n.kind, ',' order by n.id), '')
    from notifications n join profiles p on p.id = n.profile_id where p.phone = p_phone
$$;

-- Comptes : Saran (vendeur de Taouyah), Mamadou (livreur), Aïssatou (cliente), le vendeur de Kipé (autre site), un admin
insert into public.profiles (full_name, email, role) values ('Admin', 'ops@blue-energy.gn', 'admin');
insert into auth.users (id, phone) values
  ('00000000-0000-0000-0000-000000000001', '224651230000'),
  ('00000000-0000-0000-0000-000000000002', '224661170000'),
  ('00000000-0000-0000-0000-000000000003', '224622450000');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000005', 'ops@blue-energy.gn');
insert into auth.users (id, phone) values ('00000000-0000-0000-0000-000000000007', '224651230001');

-- Le seed a pu créer des notifications (réassort) : on repart de zéro
delete from notifications;

-- Aucune commande n'est rattachée à un site au départ : liste vide, pas d'erreur
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
select pg_temp.chk('vendeur : aucune commande rattachée au départ',
  jsonb_array_length(vendor_orders()) = 0);
reset role;

-- Le dispatch rattache la commande de la cliente au site de Saran → nouvelle commande
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000005';
update orders set site_id = (select id from sites where code = 'taouyah') where ref = 'BLU-0412';
reset role;
select pg_temp.chk('vendeur du site : nouvelle commande', pg_temp.kinds('224651230000') = 'siteOrder');
select pg_temp.chk('vendeur d''un autre site : rien', pg_temp.kinds('224651230001') = '');

-- Le dispatch fait avancer la commande
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000005';
update orders set status = 'preparee' where ref = 'BLU-0412';
update orders set status = 'en_route' where ref = 'BLU-0412';
reset role;
select pg_temp.chk('vendeur : préparée puis en route',
  pg_temp.kinds('224651230000') = 'siteOrder,siteOrder,siteOrder');
select pg_temp.chk('dernier message : commande en route',
  (select title from notifications n join profiles p on p.id = n.profile_id
    where p.phone = '224651230000' order by n.id desc limit 1) = 'Commande en route');
select pg_temp.chk('l''autre vendeur n''est pas prévenu', pg_temp.kinds('224651230001') = '');

-- Le livreur livre : le vendeur du site est prévenu, pas le livreur
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
select app_sync('delivery', 'delivery-BLU-0412', '{"ref":"BLU-0412","bottle":"BLU-12K-004104","weight":12.5,"payment":"orangeMoney"}');
reset role;
select pg_temp.chk('vendeur : commande livrée',
  (select title from notifications n join profiles p on p.id = n.profile_id
    where p.phone = '224651230000' order by n.id desc limit 1) = 'Commande livrée');

-- Une commande sans site ne prévient aucun vendeur
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select app_sync('order', 'ord-v1', '{"format":"kg6","address":"Kipé","slot":"18h – 20h","payment":"especes"}');
reset role;
select pg_temp.chk('commande sans site : aucun vendeur prévenu',
  pg_temp.kinds('224651230000') = 'siteOrder,siteOrder,siteOrder,siteOrder'
  and pg_temp.kinds('224651230001') = '');

-- Annulation d'une commande du site
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000005';
update orders set site_id = (select id from sites where code = 'taouyah') where client_ref = 'ord-v1';
reset role;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select cancel_order((select ref from orders where client_ref = 'ord-v1'));
reset role;
select pg_temp.chk('vendeur : rattachement puis annulation',
  (select string_agg(title, ' | ' order by n.id) from notifications n join profiles p on p.id = n.profile_id
    where p.phone = '224651230000' and n.id > (select max(id) - 2 from notifications)) = 'Nouvelle commande | Commande annulée');

-- ===== vendor_orders : cloisonnement et contenu ================================
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
select pg_temp.chk('vendeur : voit les commandes de son site',
  (select count(*) from jsonb_array_elements(vendor_orders())) = 2);
select pg_temp.chk('vendeur : contenu de la commande livrée',
  (select (e->>'status') = 'livree' and (e->>'phone') = '622450000' and (e->>'client') is not null
          and (e->>'bottle') = 'BLU-12K-004104' and (e->>'driver') is not null
     from jsonb_array_elements(vendor_orders()) e where e->>'ref' = 'BLU-0412'));
select pg_temp.chk('vendeur : la commande annulée est listée',
  exists (select 1 from jsonb_array_elements(vendor_orders()) e where e->>'status' = 'annulee'));

set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000007';
select pg_temp.chk('autre vendeur : ne voit rien de ce site',
  jsonb_array_length(vendor_orders()) = 0);

set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
do $$ begin
  perform vendor_orders();
  raise exception 'ECHEC : un client ne doit pas lire les commandes d''un site';
exception when insufficient_privilege then
  raise notice 'ok : un client ne peut pas appeler vendor_orders';
end $$;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
do $$ begin
  perform vendor_orders();
  raise exception 'ECHEC : un livreur ne doit pas lire les commandes d''un site';
exception when insufficient_privilege then
  raise notice 'ok : un livreur ne peut pas appeler vendor_orders';
end $$;
reset role;

-- anonyme : pas d'accès
set role anon;
do $$ begin
  perform vendor_orders();
  raise exception 'ECHEC : anonyme autorisé';
exception when insufficient_privilege then
  raise notice 'ok : anonyme refusé';
end $$;
reset role;

-- ===== Vente avec nom du client : la fiche client est créée avec son nom =======
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
select app_sync('sale', 'sale-v1',
  '{"id":"sale-v1","bottleCode":"BLU-12K-004790","type":"exchange","payment":"cash","amount":143500,"customerPhone":"620111222","customerName":"Kadiatou Sylla","scannedAt":"2026-12-07T10:00:00Z"}');
reset role;
select pg_temp.chk('vente : fiche client créée avec son nom',
  (select full_name from customers where phone = '224620111222') = 'Kadiatou Sylla');

-- un nom déjà connu n'est pas écrasé
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
select app_sync('sale', 'sale-v2',
  '{"id":"sale-v2","bottleCode":"BLU-12K-004700","type":"exchange","payment":"cash","amount":143500,"customerPhone":"620111222","customerName":"Autre Nom","scannedAt":"2026-12-07T11:00:00Z"}');
reset role;
select pg_temp.chk('vente : un nom déjà connu n''est pas écrasé',
  (select full_name from customers where phone = '224620111222') = 'Kadiatou Sylla');

-- sans nom : la vente passe toujours
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
select pg_temp.chk('vente sans nom acceptée',
  (app_sync('sale', 'sale-v3',
    '{"id":"sale-v3","bottleCode":"BLU-12K-004655","type":"exchange","payment":"cash","customerPhone":"620333444","scannedAt":"2026-12-07T12:00:00Z"}')->>'ok')::boolean);
reset role;
