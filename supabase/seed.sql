-- =====================================================================
-- blue energy · données de démonstration (reprises des maquettes 2026)
-- À exécuter une seule fois, après les migrations. Facultatif en production.
-- =====================================================================

-- Les heures de démonstration (7h40 → 13h20) sont recalées sur l'heure d'exécution du seed.
create or replace function pg_temp.seed_at(t time) returns timestamptz language sql as $$
  select greatest(now(), current_date + time '13:20') - (time '13:20' - t)
$$;

insert into public.prices (format, refill_price, deposit) values
  ('kg6', 72000, 150000), ('kg12', 143500, 250000)
on conflict (format) do update set refill_price = excluded.refill_price, deposit = excluded.deposit;

insert into public.sites (code, name, kind, address, lat, lng, closes_at, is_open,
                          capacity_6, capacity_12, threshold_6, threshold_12) values
  ('kipe',     'Dépôt Kipé',      'depot',  'Kipé, près du rond-point',        9.6412, -13.6290, '20h', true, 40, 60, 8, 10),
  ('taouyah',  'Relais Taouyah',  'relais', 'Taouyah, après la mosquée',       9.6250, -13.6420, '21h', true, 25, 28, 5, 6),
  ('kaloum',   'Dépôt Kaloum',    'depot',  'Rue KA-020, face à la station',   9.5092, -13.7122, '19h', true, 50, 80, 8, 10),
  ('lambanyi', 'Relais Lambanyi', 'relais', 'Lambanyi, carrefour',             9.6630, -13.6040, '20h', true, 20, 30, 4, 6),
  ('matoto',   'Dépôt Matoto',    'depot',  'Matoto marché',                   9.6060, -13.6040, '20h', true, 60, 90, 8, 10),
  ('nongo',    'Relais Nongo',    'relais', 'Nongo, école primaire',           9.6780, -13.6230, '21h', false, 20, 25, 4, 6)
on conflict (code) do nothing;

update public.site_stock st set full_6 = v.f6, full_12 = v.f12, empty_6 = v.e6, empty_12 = v.e12
  from (values ('kipe', 24, 40, 6, 12), ('taouyah', 12, 4, 9, 16), ('kaloum', 30, 52, 8, 20),
               ('lambanyi', 0, 18, 7, 9), ('matoto', 41, 63, 10, 18), ('nongo', 8, 15, 3, 6))
       as v(code, f6, f12, e6, e12)
  join public.sites s on s.code = v.code
 where st.site_id = s.id;

-- Personnel de terrain (reliés automatiquement à la première connexion par SMS)
insert into public.profiles (full_name, phone, role, site_id, vehicle, is_online, last_seen_at, pending_count, app_version, device)
select v.name, v.phone, v.role::user_role, s.id, v.vehicle, v.online, now() - (v.seen || ' minutes')::interval, v.pending, '1.0.0', v.device
  from (values
    ('Saran Keïta',    '224651230000', 'vendeur', 'taouyah',  null,          false, 85, 3, 'Tecno Spark'),
    ('Mamadou Barry',  '224651230001', 'vendeur', 'kipe',     null,          true,  1,  0, 'Itel A70'),
    ('Aminata Camara', '224651230002', 'vendeur', 'kaloum',   null,          true,  3,  0, 'Samsung A05'),
    ('Ismaël Soumah',  '224651230003', 'vendeur', 'lambanyi', null,          true,  14, 0, 'Tecno Pop'),
    ('Fanta Diallo',   '224651230004', 'vendeur', 'matoto',   null,          true,  6,  0, 'Infinix Hot'),
    ('Ousmane Sylla',  '224651230005', 'vendeur', 'nongo',    null,          false, 170, 0, 'Itel A60'),
    ('Mamadou Diallo', '224661170000', 'livreur', null,       'Tricycle 05', true,  2,  0, 'Tecno Spark'),
    ('Alpha Bangoura', '224661170001', 'livreur', null,       'Tricycle 21', true,  4,  0, 'Itel A70'),
    ('Sekou Touré',    '224661170002', 'livreur', null,       'Moto 03',     true,  9,  0, 'Samsung A05'),
    ('Mariama Sow',    '224661170003', 'livreur', null,       'Tricycle 11', false, 60, 0, 'Tecno Pop')
  ) as v(name, phone, role, site, vehicle, online, seen, pending, device)
  left join public.sites s on s.code = v.site
 where not exists (select 1 from public.profiles p where p.phone = v.phone);

insert into public.profiles (full_name, phone, role)
select v.name, v.phone, v.role::user_role
  from (values
    ('Fatou Kaba', '224622000111', 'agent_appel'),
    ('Kadiatou Condé', '224622000112', 'dispatch')
  ) as v(name, phone, role)
 where not exists (select 1 from public.profiles p where p.phone = v.phone);

-- Clients (fiche unique par numéro, tous canaux)
insert into public.customers (phone, full_name, is_b2b, notes, wallet_balance) values
  ('224622450000', 'Aïssatou Bah', false, 'Merci d''appeler en arrivant, la sonnette ne marche pas.', 45000),
  ('224622450001', 'Ibrahima Sow', false, null, 0),
  ('224622450002', 'Restaurant Le Damier', true, 'Livrer par l''arrière, 3 bouteilles.', 0),
  ('224622450003', 'Mariama Camara', false, null, 120000),
  ('224622450004', 'Oumar Diallo', false, null, 0),
  ('224622450005', 'Hôtel Riviera Taouyah', true, 'Facturation mensuelle', 0),
  ('224622450006', 'Néné Barry', false, null, 0),
  ('224622450007', 'Thierno Bah', false, null, 30000)
on conflict (phone) do nothing;

insert into public.addresses (customer_id, label, area, landmark, lat, lng)
select c.id, v.label, v.area, v.landmark, v.lat, v.lng
  from (values
    ('224622450000', 'Domicile', 'Kipé', 'Près de la pharmacie Aïcha, portail vert, deuxième maison à droite', 9.6420, -13.6280),
    ('224622450001', 'Domicile', 'Ratoma', 'Derrière la boulangerie, portail noir', 9.6200, -13.6500),
    ('224622450002', 'Restaurant', 'Kaloum', 'Rue KA-014, entrée de service', 9.5110, -13.7100),
    ('224622450003', 'Domicile', 'Taouyah', 'Après la mosquée, portail bleu', 9.6255, -13.6410),
    ('224622450004', 'Domicile', 'Lambanyi', 'Face au terrain de foot', 9.6640, -13.6050),
    ('224622450005', 'Hôtel', 'Taouyah', 'Corniche nord', 9.6230, -13.6460),
    ('224622450006', 'Domicile', 'Matoto', 'Derrière le marché, maison jaune', 9.6070, -13.6030),
    ('224622450007', 'Domicile', 'Kipé', 'Immeuble Bah, 2e étage', 9.6400, -13.6300)
  ) as v(phone, label, area, landmark, lat, lng)
  join public.customers c on c.phone = v.phone;

-- Parc : bouteilles pleines en boutique, bouteilles chez les clients, bouteilles en route
insert into public.bottles (serial, format, manufactured_on, requalified_on, next_requalification, status, is_full, site_id, last_weight)
select 'BLU-06K-0013' || (70 + g)::text, 'kg6'::bottle_format, date '2021-06-01', date '2024-05-01', date '2034-05-01', 'depot'::bottle_status, true, s.id, 6.0
  from generate_series(0, 11) g, public.sites s where s.code = 'taouyah'
union all
select x.serial, 'kg12'::bottle_format, date '2020-03-01', date '2024-05-01', date '2034-05-01', 'depot'::bottle_status, true, s.id, 12.5
  from (values ('BLU-12K-004812'), ('BLU-12K-004790'), ('BLU-12K-004700'), ('BLU-12K-004655')) x(serial),
       public.sites s where s.code = 'taouyah'
union all
select 'BLU-12K-0049' || lpad(g::text, 2, '0'), 'kg12'::bottle_format, date '2022-01-01', date '2025-01-01', date '2035-01-01', 'transit'::bottle_status, true, s.id, 12.5
  from generate_series(1, 20) g, public.sites s where s.code = 'kipe'
union all
select 'BLU-12K-00' || (4100 + g)::text, 'kg12'::bottle_format, date '2021-01-01', date '2024-02-01', date '2034-02-01', 'depot'::bottle_status, true, s.id, 12.5
  from generate_series(1, 40) g, public.sites s where s.code = 'kipe'
on conflict (serial) do nothing;

insert into public.bottles (serial, format, manufactured_on, requalified_on, next_requalification, status, is_full, customer_id, last_weight, last_weighed_at, updated_at)
select 'BLU-12K-004587', 'kg12'::bottle_format, date '2019-03-01', date '2024-03-01', date '2034-03-01', 'client'::bottle_status, true, c.id, 12.5, now() - interval '26 days', now() - interval '26 days'
  from public.customers c where c.phone = '224622450000'
union all
select 'BLU-12K-003001', 'kg12'::bottle_format, date '2018-01-01', date '2023-01-01', date '2033-01-01', 'client'::bottle_status, true, c.id, 12.4, now() - interval '120 days', now() - interval '120 days'
  from public.customers c where c.phone = '224622450006'
on conflict (serial) do nothing;

insert into public.bottles (serial, format, status, is_full, site_id, blocked_reason)
select 'BLU-12K-003902', 'kg12', 'bloquee'::bottle_status, true, s.id, 'poids contesté (signalement du 12 nov.)'
  from public.sites s where s.code = 'matoto'
on conflict (serial) do nothing;
insert into public.bottles (serial, format, status, is_full, site_id)
select 'BLU-06K-002001', 'kg6', 'depot'::bottle_status, true, s.id from public.sites s where s.code = 'kipe'
on conflict (serial) do nothing;

-- Réassort en route vers le Relais Taouyah (bon R-0187)
insert into public.restocks (ref, from_site, to_site, format, driver_name, status, created_at)
select 'R-0187', f.id, t.id, 'kg12', 'Alpha Bangoura · tricycle 21', 'en_route', now() - interval '40 minutes'
  from public.sites f, public.sites t where f.code = 'kipe' and t.code = 'taouyah'
on conflict (ref) do nothing;
insert into public.restock_items (restock_id, serial)
select r.id, 'BLU-12K-0049' || lpad(g::text, 2, '0') from public.restocks r, generate_series(1, 20) g
 where r.ref = 'R-0187'
on conflict do nothing;

-- Matériel des points de vente
insert into public.equipment (site_id, code, name, kind, quantity, threshold, ok, detail, unit_price)
select s.id, e.code, e.name, e.kind::equipment_kind, e.qty, e.thr, e.ok, e.detail, e.price
  from public.sites s
  cross join (values
    ('balance', 'Balance de pesée', 'fixe', 1, 1, true, 'étalonnée le 10/10/2026', null::integer),
    ('extincteur', 'Extincteur', 'fixe', 1, 1, true, 'contrôle avant 01/2027', null),
    ('presentoir', 'Présentoir et cage', 'fixe', 1, 1, true, 'cadenas posé', null),
    ('detendeur', 'Détendeurs', 'accessoire', 8, 4, true, 'seuil : 4', 85000),
    ('tuyau', 'Tuyaux 1,5 m', 'accessoire', 12, 5, true, 'seuil : 5', 35000),
    ('joint', 'Joints', 'accessoire', 40, 20, true, 'paquet de 10', 5000)
  ) as e(code, name, kind, qty, thr, ok, detail, price)
on conflict (site_id, code) do nothing;
update public.equipment set quantity = 3 where code = 'tuyau'
   and site_id = (select id from public.sites where code = 'taouyah');
update public.equipment set ok = false, detail = 'à étalonner' where code = 'balance'
   and site_id = (select id from public.sites where code = 'lambanyi');

-- Commandes du jour (application, WhatsApp, téléphone)
insert into public.orders (ref, customer_id, address_id, channel, format, slot, payment, amount, status, driver_id,
                           bottle_serial, weighed_kg, safety, paid, receipt_sent, created_at, assigned_at, delivered_at)
select v.ref, c.id, (select a.id from public.addresses a where a.customer_id = c.id limit 1),
       v.channel::order_channel, v.format::bottle_format, v.slot, v.payment::payment_method,
       case when v.format = 'kg6' then 72000 else 143500 end * v.qty,
       v.status::order_status, d.id, v.bottle, v.weight,
       case when v.weight is not null then '{"Détendeur":true,"Tuyau":true,"Joint":true}'::jsonb end,
       v.weight is not null, v.weight is not null,
       pg_temp.seed_at(v.created::time), case when d.id is not null then pg_temp.seed_at(v.created::time) + interval '8 minutes' end,
       case when v.weight is not null then pg_temp.seed_at(v.created::time) + (v.dur || ' minutes')::interval end
  from (values
    ('BLU-0401', '224622450007', 'whatsapp',  'kg12', 1, '8h – 10h',   'orange_money', 'livree',   '224661170000', 'BLU-12K-004101', 12.5, '07:40', 62),
    ('BLU-0402', '224622450003', 'app',       'kg6',  1, '8h – 10h',   'especes',      'livree',   '224661170001', 'BLU-06K-002001', 6.0,  '08:05', 71),
    ('BLU-0403', '224622450005', 'telephone', 'kg12', 1, '10h – 12h',  'momo',         'livree',   '224661170002', 'BLU-12K-004102', 12.4, '09:10', 84),
    ('BLU-0405', '224622450004', 'app',       'kg12', 1, '10h – 12h',  'orange_money', 'livree',   '224661170000', 'BLU-12K-004103', 12.5, '10:02', 55),
    ('BLU-0412', '224622450000', 'app',       'kg12', 1, '14h – 16h',  'orange_money', 'affectee', '224661170000', null, null, '12:31', 0),
    ('BLU-0415', '224622450001', 'whatsapp',  'kg6',  1, '14h – 16h',  'especes',      'affectee', '224661170000', null, null, '12:48', 0),
    ('BLU-0419', '224622450002', 'telephone', 'kg12', 3, '16h – 18h',  'momo',         'affectee', '224661170000', null, null, '12:55', 0),
    ('BLU-0420', '224622450006', 'whatsapp',  'kg12', 1, 'Au plus tôt','especes',      'recue',    null, null, null, '13:02', 0),
    ('BLU-0421', '224622450003', 'app',       'kg12', 1, '18h – 20h',  'orange_money', 'recue',    null, null, null, '13:10', 0),
    ('BLU-0422', '224622450004', 'ussd',      'kg6',  1, '16h – 18h',  'especes',      'echec',    '224661170001', null, null, '11:20', 0)
  ) as v(ref, phone, channel, format, qty, slot, payment, status, driver, bottle, weight, created, dur)
  join public.customers c on c.phone = v.phone
  left join public.profiles d on d.phone = v.driver
on conflict (ref) do nothing;
update public.orders set quantity = 3 where ref = 'BLU-0419';
update public.orders set failure_reason = 'Client absent' where ref = 'BLU-0422';
select setval('public.order_ref_seq', 423, false);

insert into public.bottles (serial, format, status, is_full, customer_id, last_weight, last_weighed_at)
select o.bottle_serial, o.format, 'client'::bottle_status, true, o.customer_id, o.weighed_kg, o.delivered_at
  from public.orders o where o.bottle_serial is not null
on conflict (serial) do update set status = 'client', site_id = null, customer_id = excluded.customer_id,
  last_weight = excluded.last_weight, last_weighed_at = excluded.last_weighed_at;

insert into public.payments (order_id, method, amount, kind, collected_by, created_at)
select o.id, o.payment, o.amount, 'vente', o.driver_id, o.delivered_at
  from public.orders o where o.status = 'livree';

-- Ventes au comptoir du jour (dont 3 faites hors ligne, pas encore reçues par le
-- dashboard : elles sont dans le téléphone de Saran, voir pending_count = 3)
insert into public.vendor_sales (client_id, site_id, vendor_id, bottle_serial, format, sale_type, payment, amount,
                                 deposit_amount, scanned_at, received_at, status, reject_reason)
select 'seed-' || v.n, p.site_id, p.id, v.serial, v.format::bottle_format, v.type::sale_type, v.payment::payment_method,
       v.amount, case when v.type = 'premiere' then 250000 else 0 end,
       pg_temp.seed_at(v.scanned::time), pg_temp.seed_at(v.received::time),
       v.status::sale_status, v.reason
  from (values
    (1,  '224651230000', 'BLU-12K-004601', 'kg12', 'echange', 'momo',         143500, '09:12', '09:12', 'acceptee', null),
    (2,  '224651230000', 'BLU-06K-001302', 'kg6',  'echange', 'especes',      72000,  '10:58', '10:58', 'acceptee', null),
    (3,  '224651230000', 'BLU-12K-004602', 'kg12', 'echange', 'momo',         143500, '11:12', '12:44', 'acceptee', null),
    (4,  '224651230001', 'BLU-06K-001388', 'kg6',  'echange', 'orange_money', 72000,  '12:51', '12:51', 'acceptee', null),
    (5,  '224651230001', 'BLU-12K-004105', 'kg12', 'echange', 'especes',      143500, '11:30', '11:30', 'acceptee', null),
    (6,  '224651230002', 'BLU-12K-004721', 'kg12', 'echange', 'especes',      143500, '12:49', '12:49', 'acceptee', null),
    (7,  '224651230002', 'BLU-12K-004722', 'kg12', 'premiere','orange_money', 393500, '10:15', '10:15', 'acceptee', null),
    (8,  '224651230003', 'BLU-12K-004540', 'kg12', 'echange', 'momo',         143500, '12:38', '12:38', 'acceptee', null),
    (9,  '224651230004', 'BLU-12K-003902', 'kg12', 'echange', 'especes',      143500, '12:20', '12:20', 'refusee', 'Bouteille bloquée : poids contesté'),
    (10, '224651230004', 'BLU-06K-001501', 'kg6',  'echange', 'especes',      72000,  '09:40', '09:40', 'acceptee', null),
    (11, '224651230005', 'BLU-12K-004801', 'kg12', 'echange', 'especes',      143500, '09:05', '10:02', 'acceptee', null)
  ) as v(n, phone, serial, format, type, payment, amount, scanned, received, status, reason)
  join public.profiles p on p.phone = v.phone
on conflict (client_id) do nothing;

insert into public.payments (sale_id, method, amount, kind, collected_by, site_id, created_at)
select v.id, v.payment, v.amount - v.deposit_amount, 'vente', v.vendor_id, v.site_id, v.scanned_at
  from public.vendor_sales v where v.status = 'acceptee' and v.client_id like 'seed-%';
insert into public.payments (sale_id, method, amount, kind, collected_by, site_id, created_at)
select v.id, v.payment, v.deposit_amount, 'consigne', v.vendor_id, v.site_id, v.scanned_at
  from public.vendor_sales v where v.status = 'acceptee' and v.deposit_amount > 0 and v.client_id like 'seed-%';

insert into public.sync_log (profile_id, site_id, event, detail, at)
select p.id, p.site_id, v.event, v.detail, pg_temp.seed_at(v.t::time)
  from (values ('reseau_retrouve', '4 ventes reçues', '12:44'), ('reseau_perdu', '0 envoi en attente', '11:40'),
               ('alerte_stock', 'stock 12,5 kg sous le seuil', '11:38'), ('envoi', '1 vente reçue', '10:58'))
       as v(event, detail, t)
  join public.profiles p on p.phone = '224651230000';

-- Réclamations et urgences
insert into public.complaints (customer_id, type, description, status, created_at, bottle_serial)
select c.id, v.type::complaint_type, v.descr, v.status::complaint_status, pg_temp.seed_at(v.t::time), v.serial
  from (values
    ('224622450006', 'fuite', 'Odeur de gaz près du détendeur depuis ce matin', 'ouvert', '13:05', 'BLU-12K-003001'),
    ('224622450004', 'poids', 'La bouteille semble plus légère que d''habitude', 'en_cours', '10:40', null),
    ('224622450001', 'retard', 'Livraison prévue à 10h, arrivée à 12h', 'resolu', '09:20', null)
  ) as v(phone, type, descr, status, t, serial)
  join public.customers c on c.phone = v.phone;
insert into public.complaints (site_id, type, description, status, created_at)
select s.id, 'materiel', 'Balance de pesée à étalonner', 'ouvert', pg_temp.seed_at(time '08:30')
  from public.sites s where s.code = 'lambanyi';

insert into public.messages (thread, sender_label, body, created_at)
select 'support:' || c.id, v.who, v.body, pg_temp.seed_at(v.t::time)
  from (values ('Client', 'Bonjour, je voudrais livrer ma prochaine commande chez ma sœur à Taouyah.', '13:56'),
               ('Fatou, conseillère', 'C''est noté. Quel est le repère ? Le livreur enregistrera le point GPS sur place.', '13:57'),
               ('Client', 'Après la mosquée de Taouyah, portail bleu.', '13:58')) as v(who, body, t)
  join public.customers c on c.phone = '224622450000';
