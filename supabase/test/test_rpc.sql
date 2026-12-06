\set ON_ERROR_STOP 1
-- connexions SMS simulées
insert into auth.users (id, phone) values
 ('00000000-0000-0000-0000-000000000001', '224651230000'),   -- Saran (vendeur)
 ('00000000-0000-0000-0000-000000000002', '224661170000'),   -- Mamadou (livreur)
 ('00000000-0000-0000-0000-000000000003', '224622450000'),   -- Aïssatou (cliente existante)
 ('00000000-0000-0000-0000-000000000004', '224699999999');   -- nouveau client
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000005', 'admin@blue-energy.gn');
insert into public.profiles (full_name, email, role) values ('Admin', 'admin2@blue-energy.gn', 'admin');
select full_name, role, auth_user_id is not null as linked from profiles where auth_user_id is not null order by 1;
select phone, profile_id is not null as linked from customers where phone in ('224622450000','224699999999');

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
select 'role', public.auth_role(), public.is_staff();
select 'stock avant', full_12, empty_12 from site_stock where site_id = public.current_site_id();
select 'vente', app_sync('sale', 'sale-t1', '{"id":"sale-t1","bottleCode":"BLU-12K-004812","type":"exchange","payment":"cash","amount":143500,"emptyReturned":"BLU-12K-002210","customerPhone":"621000000","scannedAt":"2026-11-29T11:52:00Z"}');
select 'doublon', app_sync('sale', 'sale-t1', '{"id":"sale-t1","bottleCode":"BLU-12K-004812","type":"exchange","payment":"cash","amount":143500,"scannedAt":"2026-11-29T11:52:00Z"}');
select 'deja vendue', app_sync('sale', 'sale-t2', '{"id":"sale-t2","bottleCode":"BLU-12K-004812","type":"exchange","payment":"cash","scannedAt":"2026-11-29T11:53:00Z"}');
select 'bloquee', app_sync('sale', 'sale-t3', '{"id":"sale-t3","bottleCode":"BLU-12K-003902","type":"exchange","payment":"cash"}');
select 'premiere', app_sync('sale', 'sale-t4', '{"id":"sale-t4","bottleCode":"BLU-12K-004790","type":"firstBottle","payment":"orangeMoney"}');
select 'stock apres', full_12, empty_12 from site_stock where site_id = public.current_site_id();
select 'ventes visibles (site seulement)', count(*), count(distinct site_id) from vendor_sales;
select 'accessoire', app_sync('sale', 'acc-1', '{"accessory":"tuyau"}');
select 'accessoire doublon', app_sync('sale', 'acc-1', '{"accessory":"tuyau"}');
select 'tuyaux', quantity from equipment where code='tuyau' and site_id = public.current_site_id();
select 'reassort', app_sync('restock', 'restock-R-0187', '{"ref":"R-0187","received":["BLU-12K-004901","BLU-12K-004902","BLU-12K-004999"],"emptiesReturned":10}');
select 'stock apres reassort', full_12, empty_12 from site_stock where site_id = public.current_site_id();
select 'demande', app_sync('restock', 'req-1', '{"request":true,"format":"kg12","qty":20}');
select 'signalement', app_sync('restock', 'eq-1', '{"equipment":"balance","note":"écart"}');
select 'cloture', app_sync('sale', 'close-1', '{"closeDay":true,"sales":5,"total":700000,"cash":400000,"stock":{"full6":12,"full12":4}}');
select 'heartbeat', device_heartbeat(true, 0, '1.0.0', 'Tecno');
select 'workspace', jsonb_object_keys(my_workspace());
select 'autres sites interdits', count(*) from equipment;

set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
select 'courses', jsonb_array_length(my_workspace()->'courses');
select 'sans poids', app_sync('delivery', 'delivery-BLU-0412', '{"ref":"BLU-0412","bottle":"BLU-12K-004103"}');
select 'avec poids', app_sync('delivery', 'delivery-BLU-0412', '{"ref":"BLU-0412","bottle":"BLU-12K-004104","weight":12.5,"safety":{"Détendeur":true},"payment":"orangeMoney","empty":"BLU-12K-004587"}');
select 'echec', app_sync('delivery', 'fail-BLU-0415', '{"ref":"BLU-0415","failed":"Client absent"}');
select 'pas ma course', app_sync('delivery', 'x', '{"ref":"BLU-0420","weight":12}');
select 'commandes visibles livreur', count(*) from orders;

set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select 'commande client', app_sync('order', 'order-BLU-0444', '{"ref":"BLU-0444","format":"kg12","address":"Kipé","landmark":"portail vert","slot":"14h – 16h","payment":"orangeMoney"}');
select 'commande doublon', app_sync('order', 'order-BLU-0444', '{"format":"kg12"}');
select 'mes commandes', count(*) from orders;
select 'ma bouteille', my_workspace()->'bottle'->>'serial';

reset role;
set role anon;
select 'anon sites', count(*) from v_sites;
select 'anon commandes', count(*) from orders;
reset role;
select 'events BLU-0412', string_agg(o.status::text, ' > ' order by o.at) from order_events o join orders x on x.id=o.order_id where x.ref='BLU-0412';
select 'kipe', full_12 from v_sites where code='kipe';
select ref, status, weighed_kg from orders where ref in ('BLU-0412','BLU-0415');
select serial, status, is_full, site_id is not null from bottles where serial in ('BLU-12K-004812','BLU-12K-002210','BLU-12K-004587','BLU-12K-004104');
select * from sync_log order by id desc limit 3;
select full_name, sales_today, revenue_today, full_12, equipment_alert_names, last_sync is not null from v_vendors order by 1;
