-- Vérifie les types de commande : achat ou livraison, de gaz ou de matériel à remplacer.
-- Ordre : 00_supabase_stub, migrations 1 à 9, seed, puis ce fichier.
-- Chaque contrôle lève une erreur s'il échoue ; « ok : … » s'affiche sinon.
\set ON_ERROR_STOP 1

create function pg_temp.chk(label text, ok boolean) returns void language plpgsql as $$
begin
  if not ok then raise exception 'ECHEC : %', label; end if;
  raise notice 'ok : %', label;
end $$;

create function pg_temp.sync_ok(p_type text, p_id text, p jsonb) returns boolean language sql as $$
  select (app_sync(p_type, p_id, p)->>'ok')::boolean
$$;

-- Référence d'une commande d'après sa clé d'envoi, lue sans les règles de sécurité par ligne
create function pg_temp.ref(p_client_ref text) returns text language sql security definer as $$
  select ref from public.orders where client_ref = p_client_ref
$$;

create function pg_temp.qty(p_site text, p_code text) returns integer language sql as $$
  select e.quantity from equipment e join sites s on s.id = e.site_id where s.code = p_site and e.code = p_code
$$;

-- Comptes : Saran (vendeur de Taouyah), Mamadou (livreur), Aïssatou (cliente),
-- le vendeur de Kipé (autre site), un admin (dispatch)
insert into public.profiles (full_name, email, role) values ('Admin', 'ops@blue-energy.gn', 'admin');
insert into auth.users (id, phone) values
  ('00000000-0000-0000-0000-000000000001', '224651230000'),
  ('00000000-0000-0000-0000-000000000002', '224661170000'),
  ('00000000-0000-0000-0000-000000000003', '224622450000');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000005', 'ops@blue-energy.gn');
insert into auth.users (id, phone) values ('00000000-0000-0000-0000-000000000007', '224651230001');
delete from notifications;

-- ---------------------------------------------------------------------
-- 1. Une commande sans type reste une livraison de gaz
-- ---------------------------------------------------------------------
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select pg_temp.chk('commande ancienne : livraison de gaz',
  pg_temp.sync_ok('order', 'ot-0', '{"format":"kg12","address":"Kipé","slot":"8h","payment":"cash"}'));
reset role;
select pg_temp.chk('par défaut : gaz, livraison, 1',
  (select kind = 'gaz' and mode = 'livraison' and item_qty = 1 and item_code is null from orders where client_ref = 'ot-0'));

-- ---------------------------------------------------------------------
-- 2. Achat de matériel au point de vente
-- ---------------------------------------------------------------------
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select pg_temp.chk('achat de matériel : accepté',
  pg_temp.sync_ok('order', 'ot-1',
    '{"format":"kg12","address":"Relais Taouyah","slot":"16h","payment":"especes","kind":"materiel","mode":"achat","item":"tuyau","itemName":"Tuyau 1,5 m","qty":2,"site":"taouyah"}'));
reset role;
select pg_temp.chk('achat de matériel : type, point de vente, prix du serveur',
  (select kind = 'materiel' and mode = 'achat' and item_code = 'tuyau' and item_qty = 2
          and amount = 2 * (select unit_price from equipment e join sites s on s.id = e.site_id
                             where s.code = 'taouyah' and e.code = 'tuyau')
          and site_id = (select id from sites where code = 'taouyah')
     from orders where client_ref = 'ot-1'));
select pg_temp.chk('le prix envoyé par le téléphone n''est pas retenu',
  (select amount <> 1 from orders where client_ref = 'ot-1'));

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select pg_temp.chk('achat sans point de vente : refusé',
  not pg_temp.sync_ok('order', 'ot-2', '{"format":"kg12","address":"x","slot":"8h","payment":"cash","mode":"achat"}'));
select pg_temp.chk('point de vente inconnu : refusé',
  not pg_temp.sync_ok('order', 'ot-3', '{"format":"kg12","address":"x","slot":"8h","payment":"cash","mode":"achat","site":"nulle-part"}'));
select pg_temp.chk('matériel inconnu : refusé',
  not pg_temp.sync_ok('order', 'ot-4', '{"format":"kg12","address":"x","slot":"8h","payment":"cash","kind":"materiel","item":"fusee"}'));
select pg_temp.chk('la même commande renvoyée n''est pas dupliquée',
  (app_sync('order', 'ot-1', '{"kind":"materiel","mode":"achat","item":"tuyau","qty":2,"site":"taouyah"}')->>'duplicate')::boolean is true);
reset role;
select pg_temp.chk('aucune commande créée par les refus',
  (select count(*) from orders where client_ref in ('ot-2', 'ot-3', 'ot-4')) = 0);

-- Le vendeur du site est prévenu, avec le type ; l'autre vendeur non
select pg_temp.chk('vendeur du site : « Nouvelle commande · Achat de matériel »',
  exists (select 1 from notifications n join profiles p on p.id = n.profile_id
           where p.phone = '224651230000' and n.title = 'Nouvelle commande · Achat de matériel'
             and n.body like '%Tuyau 1,5 m × 2%'));
select pg_temp.chk('vendeur d''un autre site : rien',
  not exists (select 1 from notifications n join profiles p on p.id = n.profile_id where p.phone = '224651230001'));

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
select pg_temp.chk('vendeur : voit le type dans ses commandes',
  (select e->>'kind' = 'materiel' and e->>'mode' = 'achat' and e->>'item_code' = 'tuyau' and (e->>'item_qty')::int = 2
     from jsonb_array_elements(vendor_orders()) e where e->>'ref' = pg_temp.ref('ot-1')));
reset role;

-- Le dispatch prépare la commande : le client est prévenu « à retirer »
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000005';
update orders set status = 'preparee' where client_ref = 'ot-1';
reset role;
select pg_temp.chk('client : commande prête à retirer',
  exists (select 1 from notifications n join profiles p on p.id = n.profile_id
           where p.phone = '224622450000' and n.title = 'Commande prête à retirer'
             and n.body like '%Tuyau 1,5 m × 2%'));
select pg_temp.chk('vendeur : « Commande à retirer »',
  exists (select 1 from notifications n join profiles p on p.id = n.profile_id
           where p.phone = '224651230000' and n.title = 'Commande à retirer'));

-- Remise au client
create temp table before_stock as select pg_temp.qty('taouyah', 'tuyau') as q;
grant select on before_stock to authenticated;

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000007';
select pg_temp.chk('vendeur d''un autre site : remise refusée',
  not pg_temp.sync_ok('handover', 'h-x', jsonb_build_object('ref', pg_temp.ref('ot-1'))));
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select pg_temp.chk('un client ne peut pas remettre une commande',
  not pg_temp.sync_ok('handover', 'h-c', jsonb_build_object('ref', pg_temp.ref('ot-1'))));
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
select pg_temp.chk('vendeur du site : remise acceptée',
  pg_temp.sync_ok('handover', 'h-1', jsonb_build_object('ref', pg_temp.ref('ot-1'))));
select pg_temp.chk('remise répétée : sans effet',
  (app_sync('handover', 'h-1', jsonb_build_object('ref', pg_temp.ref('ot-1')))->>'duplicate')::boolean is true);
reset role;
select pg_temp.chk('commande clôturée, payée, sans pesée',
  (select status = 'cloturee' and paid and weighed_kg is null and closed_at is not null from orders where client_ref = 'ot-1'));
select pg_temp.chk('le matériel remis sort du stock du point de vente',
  pg_temp.qty('taouyah', 'tuyau') = greatest(0, (select q from before_stock) - 2));
select pg_temp.chk('paiement accessoire encaissé une seule fois',
  (select count(*) = 1 and sum(amount) = (select amount from orders where client_ref = 'ot-1') and min(kind) = 'accessoire'
     from payments where order_id = (select id from orders where client_ref = 'ot-1')));
select pg_temp.chk('client : « Merci ! » avec la pièce remise',
  exists (select 1 from notifications n join profiles p on p.id = n.profile_id
           where p.phone = '224622450000' and n.kind = 'orderClosed' and n.body like 'Tuyau 1,5 m × 2 remis%'));

-- ---------------------------------------------------------------------
-- 3. Livraison de matériel à remplacer : le livreur remet la pièce, sans pesée
-- ---------------------------------------------------------------------
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select pg_temp.chk('livraison de matériel : acceptée',
  pg_temp.sync_ok('order', 'ot-5',
    '{"format":"kg12","address":"Kipé","landmark":"portail vert","slot":"14h – 16h","payment":"especes","kind":"materiel","item":"detendeur","itemName":"Détendeur","qty":1}'));
reset role;
select pg_temp.chk('livraison de matériel : type et prix',
  (select kind = 'materiel' and mode = 'livraison' and item_code = 'detendeur' and site_id is null
          and amount = (select min(unit_price) from equipment where code = 'detendeur')
     from orders where client_ref = 'ot-5'));

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000005';
update orders set driver_id = (select id from profiles where phone = '224661170000'), status = 'affectee'
 where client_ref = 'ot-5';
reset role;
select pg_temp.chk('livreur : course de matériel signalée avec son type',
  exists (select 1 from notifications n join profiles p on p.id = n.profile_id
           where p.phone = '224661170000' and n.kind = 'courseAssigned'
             and n.body like '%Livraison de matériel : Détendeur%'));

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
select pg_temp.chk('livreur : sa liste de courses porte le type',
  (select c->>'kind' = 'materiel' and c->>'item_code' = 'detendeur'
     from jsonb_array_elements(my_workspace()->'courses') c where c->>'ref' = pg_temp.ref('ot-5')));
select pg_temp.chk('livreur : remise du matériel sans poids acceptée',
  pg_temp.sync_ok('delivery', 'delivery-ot-5',
    jsonb_build_object('ref', pg_temp.ref('ot-5'), 'kind', 'materiel', 'payment', 'especes')));
reset role;
select pg_temp.chk('matériel livré : clôturé directement, aucune bouteille à confirmer',
  (select status = 'cloturee' and weighed_kg is null and bottle_serial is null and paid from orders where client_ref = 'ot-5'));
select pg_temp.chk('client : « Matériel livré »',
  exists (select 1 from notifications n join profiles p on p.id = n.profile_id
           where p.phone = '224622450000' and n.title = 'Matériel livré' and n.body like 'Détendeur livré%'));

-- ---------------------------------------------------------------------
-- 4. Achat de gaz au point de vente : pas de pesée de livraison
-- ---------------------------------------------------------------------
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select pg_temp.chk('achat de gaz : accepté',
  pg_temp.sync_ok('order', 'ot-6', '{"format":"kg6","address":"Relais Taouyah","slot":"Au plus tôt","payment":"especes","mode":"achat","site":"taouyah"}'));
reset role;
select pg_temp.chk('achat de gaz : prix homologué du 6 kg',
  (select kind = 'gaz' and mode = 'achat' and amount = (select refill_price from prices where format = 'kg6')
     from orders where client_ref = 'ot-6'));
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
select pg_temp.chk('achat de gaz : remis au client',
  pg_temp.sync_ok('handover', 'h-6', jsonb_build_object('ref', pg_temp.ref('ot-6'))));
reset role;
select pg_temp.chk('achat de gaz clôturé sans pesée de livraison',
  (select status = 'cloturee' and weighed_kg is null from orders where client_ref = 'ot-6'));
select pg_temp.chk('achat de gaz : pas de paiement en double (la vente au comptoir l''enregistre)',
  not exists (select 1 from payments where order_id = (select id from orders where client_ref = 'ot-6')));

-- ---------------------------------------------------------------------
-- 5. Garde-fous
-- ---------------------------------------------------------------------
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
select pg_temp.chk('une livraison ne se remet pas au comptoir',
  not pg_temp.sync_ok('handover', 'h-l', jsonb_build_object('ref', pg_temp.ref('ot-0'))));
reset role;
do $$
begin
  begin
    update orders set status = 'cloturee' where client_ref = 'ot-0';
    raise exception 'ECHEC : une livraison de gaz sans poids a été clôturée';
  exception when check_violation then
    raise notice 'ok : livraison de gaz : poids toujours obligatoire';
  end;
end $$;
do $$
begin
  begin
    insert into orders (customer_id, format, amount, kind) values ((select id from customers limit 1), 'kg12', 1, 'materiel');
    raise exception 'ECHEC : matériel sans référence accepté';
  exception when check_violation then
    raise notice 'ok : matériel : la référence de l''article est obligatoire';
  end;
end $$;

-- ---------------------------------------------------------------------
-- 6. Historique du client : le type revient avec my_orders()
-- ---------------------------------------------------------------------
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select pg_temp.chk('my_orders : type, article et point de vente',
  (select e->>'kind' = 'materiel' and e->>'mode' = 'achat' and e->>'item_name' = 'Tuyau 1,5 m'
          and (e->>'item_qty')::int = 2 and e->>'site' = 'taouyah'
     from jsonb_array_elements(my_orders()) e where e->>'client_ref' = 'ot-1'));
select pg_temp.chk('my_orders : une commande ancienne reste une livraison de gaz',
  (select e->>'kind' = 'gaz' and e->>'mode' = 'livraison' and e->'site' = 'null'::jsonb
     from jsonb_array_elements(my_orders()) e where e->>'client_ref' = 'ot-0'));
reset role;

-- Libellés
select pg_temp.chk('libellés des quatre types',
  order_type_label('gaz', 'livraison') = 'Livraison de gaz'
  and order_type_label('gaz', 'achat') = 'Achat de gaz'
  and order_type_label('materiel', 'livraison') = 'Livraison de matériel'
  and order_type_label('materiel', 'achat') = 'Achat de matériel');
select pg_temp.chk('ce qui est commandé',
  order_what('gaz', 'livraison', 'kg12', null, 1) = 'Recharge 12 kg'
  and order_what('gaz', 'achat', 'kg6', null, 1) = 'Gaz 6 kg'
  and order_what('materiel', 'livraison', 'kg12', 'Détendeur', 1) = 'Détendeur'
  and order_what('materiel', 'achat', 'kg12', 'Joint', 3) = 'Joint × 3');
