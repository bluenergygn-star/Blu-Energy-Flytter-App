-- Vérifie les notifications (migration 20261206000001) sur PostgreSQL.
-- Ordre : 00_supabase_stub, migrations 1 à 5, seed, puis ce fichier.
-- Chaque contrôle lève une erreur s'il échoue ; « ok : … » s'affiche sinon.
\set ON_ERROR_STOP 1

create function pg_temp.chk(label text, ok boolean) returns void language plpgsql as $$
begin
  if not ok then raise exception 'ECHEC : %', label; end if;
  raise notice 'ok : %', label;
end $$;

-- Types de notification reçus par un numéro, dans l'ordre
create function pg_temp.kinds(p_phone text) returns text language sql as $$
  select coalesce(string_agg(n.kind, ',' order by n.id), '')
    from notifications n join profiles p on p.id = n.profile_id where p.phone = p_phone
$$;

-- Comptes : cliente Aïssatou, livreurs Mamadou et Alpha, vendeur Saran, administrateur
insert into public.profiles (full_name, email, role) values ('Admin', 'ops@blue-energy.gn', 'admin');
insert into auth.users (id, phone) values
  ('00000000-0000-0000-0000-000000000001', '224651230000'),
  ('00000000-0000-0000-0000-000000000002', '224661170000'),
  ('00000000-0000-0000-0000-000000000003', '224622450000'),
  ('00000000-0000-0000-0000-000000000006', '224661170001');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000005', 'ops@blue-energy.gn');

-- Le seed crée une notification de réassort : on repart de zéro
delete from notifications;
select pg_temp.chk('aucune notification avant les actions', (select count(*) from notifications) = 0);

-- ===== Le dispatch fait avancer la commande de la cliente (BLU-0412) ===========
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000005';
update orders set status = 'preparee' where ref = 'BLU-0412';
update orders set status = 'en_route' where ref = 'BLU-0412';
reset role;
select pg_temp.chk('client : préparée puis en route', pg_temp.kinds('224622450000') = 'orderPrepared,orderOnTheWay');
select pg_temp.chk('livreur non prévenu (même livreur)', pg_temp.kinds('224661170000') = '');

-- ===== Le livreur livre : le client est prévenu, pas le livreur ================
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
select app_sync('delivery', 'delivery-BLU-0412', '{"ref":"BLU-0412","bottle":"BLU-12K-004104","weight":12.5,"payment":"orangeMoney"}');
reset role;
select pg_temp.chk('client : livraison effectuée',
  pg_temp.kinds('224622450000') = 'orderPrepared,orderOnTheWay,orderDelivered');
select pg_temp.chk('livreur : pas de notification pour sa propre action', pg_temp.kinds('224661170000') = '');

-- ===== Le client commande : aucune notification pour lui-même =================
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select app_sync('order', 'ord-t1', '{"format":"kg12","address":"Kipé","slot":"18h – 20h","payment":"orangeMoney"}');
reset role;
select pg_temp.chk('client : pas de notification pour sa propre commande',
  pg_temp.kinds('224622450000') = 'orderPrepared,orderOnTheWay,orderDelivered');

-- ===== Le dispatch affecte la commande ========================================
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000005';
update orders set driver_id = (select id from profiles where phone = '224661170000'), status = 'affectee'
 where client_ref = 'ord-t1';
reset role;
select pg_temp.chk('client : livreur affecté', pg_temp.kinds('224622450000') like '%,orderAssigned');
select pg_temp.chk('livreur : nouvelle course', pg_temp.kinds('224661170000') = 'courseAssigned');

-- ===== Le client annule ======================================================
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select pg_temp.chk('annulation acceptée',
  (cancel_order((select ref from orders where client_ref = 'ord-t1'))->>'ok')::boolean);
select pg_temp.chk('annulation répétée sans effet',
  (cancel_order((select ref from orders where client_ref = 'ord-t1'))->>'duplicate')::boolean);
reset role;
select pg_temp.chk('commande annulée', (select status::text from orders where client_ref = 'ord-t1') = 'annulee');
select pg_temp.chk('livreur : course annulée', pg_temp.kinds('224661170000') = 'courseAssigned,courseCancelled');
select pg_temp.chk('client : pas de notification pour sa propre annulation',
  pg_temp.kinds('224622450000') not like '%orderCancelled%');

-- ===== Annulation refusée quand le livreur est parti ============================
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select app_sync('order', 'ord-t2', '{"format":"kg6","address":"Kipé","slot":"18h – 20h","payment":"especes"}');
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000005';
update orders set driver_id = (select id from profiles where phone = '224661170000'), status = 'en_route'
 where client_ref = 'ord-t2';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select pg_temp.chk('annulation refusée en route',
  not (cancel_order((select ref from orders where client_ref = 'ord-t2'))->>'ok')::boolean);

-- ===== Le dispatch réaffecte à un autre livreur ================================
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000005';
update orders set driver_id = (select id from profiles where phone = '224661170001') where client_ref = 'ord-t2';
reset role;
select pg_temp.chk('nouveau livreur prévenu', pg_temp.kinds('224661170001') = 'courseAssigned');
select pg_temp.chk('ancien livreur : course retirée',
  pg_temp.kinds('224661170000') = 'courseAssigned,courseCancelled,courseAssigned,courseCancelled');

-- ===== Vendeur : réassort, stock bas, vente refusée ===========================
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000005';
insert into restocks (ref, from_site, to_site, format, driver_name)
values ('R-T1', (select id from sites where code = 'kipe'), (select id from sites where code = 'taouyah'), 'kg12', 'Alpha Bangoura');
update site_stock set full_12 = 10 where site_id = (select id from sites where code = 'taouyah');
reset role;
select pg_temp.chk('vendeur : réassort en route', pg_temp.kinds('224651230000') = 'restockOnTheWay');

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000005';
update site_stock set full_12 = 3 where site_id = (select id from sites where code = 'taouyah');
update site_stock set full_12 = 2 where site_id = (select id from sites where code = 'taouyah');
reset role;
select pg_temp.chk('vendeur : stock bas une seule fois (au passage du seuil)',
  pg_temp.kinds('224651230000') = 'restockOnTheWay,lowStock');

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000005';
update restocks set status = 'recu' where ref = 'R-T1';
update vendor_sales set status = 'refusee', reject_reason = 'Contrôle du dashboard'
 where client_id = 'seed-1';
reset role;
select pg_temp.chk('vendeur : réassort reçu et vente refusée après coup',
  pg_temp.kinds('224651230000') = 'restockOnTheWay,lowStock,restockReceived,saleRejected');

-- ===== Écart de stock : le vendeur est prévenu même s'il en est l'auteur ======
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
select app_sync('sale', 'close-t1', '{"closeDay":true,"sales":3,"total":300000,"cash":100000,"stock":{"full6":12,"full12":9},"at":"2026-12-06T18:00:00Z"}');
reset role;
select pg_temp.chk('vendeur : écart de stock', pg_temp.kinds('224651230000') like '%,stockGap');

-- ===== Messages et réclamations ================================================
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000005';
insert into messages (thread, sender_label, body)
values ('support:' || (select id from customers where phone = '224622450000'), 'Support', 'Bonjour, nous avons bien reçu votre signalement.');
insert into complaints (customer_id, type, description)
values ((select id from customers where phone = '224622450000'), 'retard', 'Livraison tardive');
update complaints set status = 'en_cours' where description = 'Livraison tardive';
reset role;
select pg_temp.chk('client : message et signalement pris en charge',
  pg_temp.kinds('224622450000') like '%,message,info');

-- ===== Lecture, marquage « lu », cloisonnement ================================
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select pg_temp.chk('client : ne voit que ses notifications',
  (select count(*) from notifications) = jsonb_array_length(my_notifications())
  and (select count(distinct profile_id) from notifications) = 1);
select pg_temp.chk('client : tout non lu', (select count(*) from notifications where read_at is null) > 0);
select pg_temp.chk('client : marque tout lu', mark_notifications_read() > 0);
select pg_temp.chk('client : plus rien de non lu', (select count(*) from notifications where read_at is null) = 0);
select pg_temp.chk('client : deuxième marquage sans effet', mark_notifications_read() = 0);

do $$
begin
  begin
    update notifications set title = 'piraté';
    raise exception 'ECHEC : modification du titre autorisée';
  exception when insufficient_privilege then raise notice 'ok : titre non modifiable';
  end;
  begin
    insert into notifications (profile_id, kind, title) values ((select id from profiles limit 1), 'info', 'faux');
    raise exception 'ECHEC : insertion autorisée';
  exception when insufficient_privilege then raise notice 'ok : insertion refusée';
  end;
  begin
    delete from notifications;
    raise exception 'ECHEC : suppression autorisée';
  exception when insufficient_privilege then raise notice 'ok : suppression refusée';
  end;
end $$;

-- le livreur ne lit pas celles du client
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
select pg_temp.chk('livreur : voit seulement les siennes',
  (select count(distinct profile_id) from notifications) = 1
  and (select count(*) from notifications) = jsonb_array_length(my_notifications()));

-- visiteur non connecté : rien
reset role;
set role anon;
do $$
begin
  perform 1 from notifications;
  raise exception 'ECHEC : le visiteur lit les notifications';
exception when insufficient_privilege then raise notice 'ok : visiteur sans accès';
end $$;
reset role;

select 'notifications créées' as bilan, kind, count(*) from notifications group by kind order by kind;
