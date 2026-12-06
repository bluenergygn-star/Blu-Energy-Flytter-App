-- =====================================================================
-- blue energy · vues du dashboard
-- security_invoker : les vues respectent la sécurité par rôle (RLS).
-- =====================================================================

-- File d'attente des commandes, tous canaux confondus
-- (o.* suit les colonnes de orders : la vue est recréée pour prendre les nouvelles)
drop view if exists public.v_orders;
create view public.v_orders with (security_invoker = true) as
select o.*,
       c.full_name as customer_name, c.phone as customer_phone, c.is_b2b,
       coalesce(a.area, o.address_text) as area,
       coalesce(a.landmark, o.landmark) as place,
       d.full_name as driver_name,
       extract(epoch from (coalesce(o.delivered_at, now()) - o.created_at)) / 60 as minutes_open
  from public.orders o
  join public.customers c on c.id = o.customer_id
  left join public.addresses a on a.id = o.address_id
  left join public.profiles d on d.id = o.driver_id;

-- Livreurs et leur journée
drop view if exists public.v_kpis, public.v_vendors, public.v_drivers;
create or replace view public.v_drivers with (security_invoker = true) as
select p.id, p.full_name, p.phone, p.vehicle, p.active,
       -- sans signe de vie depuis 10 minutes, le téléphone est considéré hors ligne
       case when p.last_seen_at < now() - interval '10 minutes' then false else p.is_online end as is_online,
       p.last_seen_at, p.pending_count,
       count(o.*) filter (where o.created_at::date = current_date) as courses_today,
       count(o.*) filter (where o.status in ('livree', 'cloturee') and o.delivered_at::date = current_date) as delivered_today,
       count(o.*) filter (where o.status in ('affectee', 'preparee', 'en_route')) as in_progress,
       count(o.*) filter (where o.status in ('livree', 'cloturee') and o.weighed_kg is not null
                          and o.delivered_at::date = current_date) as weighed_today,
       coalesce((select sum(pay.amount) from public.payments pay
                  where pay.collected_by = p.id and pay.method = 'especes' and not pay.reconciled), 0) as cash_to_reconcile,
       round(avg(extract(epoch from (o.delivered_at - o.created_at)) / 60)
             filter (where o.delivered_at::date = current_date and o.delivered_at > o.created_at)) as avg_minutes
  from public.profiles p
  left join public.orders o on o.driver_id = p.id
 where p.role = 'livreur'
 group by p.id;

-- Vendeurs et points de vente : stock, matériel, ventes du jour, synchro
create or replace view public.v_vendors with (security_invoker = true) as
select p.id, p.full_name, p.phone, p.active,
       case when p.last_seen_at < now() - interval '10 minutes' then false else p.is_online end as is_online,
       p.last_seen_at, p.pending_count,
       p.app_version, p.device, p.created_at,
       s.id as site_id, s.code as site_code, s.name as site_name, s.kind as site_kind, s.is_open,
       s.capacity_6, s.capacity_12, s.threshold_6, s.threshold_12,
       st.full_6, st.full_12, st.empty_6, st.empty_12, st.updated_at as stock_updated_at,
       (select count(*) from public.vendor_sales v
         where v.vendor_id = p.id and v.status = 'acceptee' and v.scanned_at::date = current_date) as sales_today,
       (select coalesce(sum(v.amount), 0) from public.vendor_sales v
         where v.vendor_id = p.id and v.status = 'acceptee' and v.scanned_at::date = current_date) as revenue_today,
       (select count(*) from public.vendor_sales v
         where v.vendor_id = p.id and v.offline and v.scanned_at::date = current_date) as offline_today,
       (select max(v.received_at) from public.vendor_sales v where v.vendor_id = p.id) as last_sale_received,
       greatest(p.last_seen_at, (select max(v.received_at) from public.vendor_sales v where v.vendor_id = p.id)) as last_sync,
       (select count(*) from public.equipment e where e.site_id = s.id
         and ((e.kind = 'fixe' and not e.ok) or (e.kind = 'accessoire' and e.quantity < e.threshold))) as equipment_alerts,
       (select string_agg(e.name, ', ') from public.equipment e where e.site_id = s.id
         and ((e.kind = 'fixe' and not e.ok) or (e.kind = 'accessoire' and e.quantity < e.threshold))) as equipment_alert_names,
       (st.full_6 < s.threshold_6)::int + (st.full_12 < s.threshold_12)::int as stock_alerts
  from public.profiles p
  join public.sites s on s.id = p.site_id
  left join public.site_stock st on st.site_id = s.id
 where p.role = 'vendeur';

-- Ventes scannées, avec vendeur et site
create or replace view public.v_vendor_sales with (security_invoker = true) as
select v.*, p.full_name as vendor_name, s.name as site_name
  from public.vendor_sales v
  join public.profiles p on p.id = v.vendor_id
  join public.sites s on s.id = v.site_id;

-- Sites avec leur stock
drop view if exists public.v_sites;
create view public.v_sites with (security_invoker = true) as
select s.*, st.full_6, st.full_12, st.empty_6, st.empty_12, st.updated_at as stock_updated_at,
       (select full_name from public.profiles p where p.site_id = s.id and p.role = 'vendeur' and p.active limit 1) as vendor_name,
       (select count(*) from public.bottles b where b.site_id = s.id) as bottles_tracked
  from public.sites s
  left join public.site_stock st on st.site_id = s.id;

-- Clients : fiche unique, consommation et recharge prédite
-- (moyenne mobile sur les trois derniers intervalles entre recharges)
create or replace view public.v_customers with (security_invoker = true) as
with hist as (
  select o.customer_id, o.delivered_at,
         o.delivered_at - lag(o.delivered_at) over (partition by o.customer_id order by o.delivered_at) as gap,
         row_number() over (partition by o.customer_id order by o.delivered_at desc) as rn
    from public.orders o where o.delivered_at is not null
)
select c.*,
       (select count(*) from public.orders o where o.customer_id = c.id) as orders_count,
       (select max(o.created_at) from public.orders o where o.customer_id = c.id) as last_order_at,
       (select max(delivered_at) from hist h where h.customer_id = c.id) as last_delivery,
       (select max(delivered_at) from hist h where h.customer_id = c.id)
         + (select avg(gap) from hist h where h.customer_id = c.id and h.rn <= 3 and gap is not null) as predicted_refill,
       (select string_agg(distinct o.channel::text, ', ') from public.orders o where o.customer_id = c.id) as channels,
       (select a.area from public.addresses a where a.customer_id = c.id order by a.created_at limit 1) as area
  from public.customers c;

-- Indicateurs du jour
create or replace view public.v_kpis with (security_invoker = true) as
select
  (select count(*) from public.orders where created_at::date = current_date) as orders_today,
  (select count(*) from public.orders where status in ('recue', 'echec')) as orders_waiting,
  (select count(*) from public.orders where status in ('affectee', 'preparee', 'en_route')) as orders_in_progress,
  (select count(*) from public.orders where status in ('livree', 'cloturee') and delivered_at::date = current_date) as delivered_today,
  (select round(avg(extract(epoch from (delivered_at - created_at)) / 60))
     from public.orders where delivered_at::date = current_date and delivered_at > created_at) as avg_delivery_minutes,
  (select case when count(*) = 0 then 100
               else round(100.0 * count(*) filter (where weighed_kg is not null) / count(*)) end
     from public.orders where status in ('livree', 'cloturee') and delivered_at::date = current_date) as weighed_pct,
  (select count(*) from public.complaints where type = 'fuite' and status <> 'resolu') as emergencies_open,
  (select count(*) from public.complaints where status <> 'resolu') as complaints_open,
  (select coalesce(sum(amount), 0) from public.payments where method = 'especes' and not reconciled) as cash_to_reconcile,
  (select count(*) from public.vendor_sales where status = 'acceptee' and scanned_at::date = current_date) as counter_sales_today,
  (select coalesce(sum(amount), 0) from public.vendor_sales where status = 'acceptee' and scanned_at::date = current_date) as counter_revenue_today,
  (select coalesce(sum(amount), 0) from public.payments where created_at::date = current_date) as revenue_today,
  (select coalesce(sum(pending_count), 0) from public.profiles where role = 'vendeur' and active) as pending_sync,
  (select count(*) from public.profiles where role = 'vendeur' and active
      and (is_online is false or last_seen_at < now() - interval '10 minutes')) as vendors_offline,
  (select count(*) from public.v_vendors where stock_alerts > 0 or equipment_alerts > 0) as sites_with_alerts,
  (select count(*) from public.bottles where status = 'client'
      and updated_at < now() - interval '90 days') as bottles_not_returned_90d;

grant select on public.v_orders, public.v_drivers, public.v_vendors, public.v_vendor_sales,
                public.v_sites, public.v_customers, public.v_kpis to authenticated;
grant select on public.v_sites to anon;
