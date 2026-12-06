-- =====================================================================
-- blue energy · historique des recharges du client
-- Migration additive : à jouer après 20261208000002_site_hours.sql.
-- my_orders() renvoie aussi l'adresse, le créneau, le paiement et le montant :
-- Elle renvoie aussi le type de commande (achat ou livraison, gaz ou matériel) et le point de vente.
-- L'application retrouve ainsi toutes les recharges du client sur un autre téléphone
-- ou après une réinstallation (commandes passées par l'application, WhatsApp ou téléphone).
-- =====================================================================

create or replace function public.my_orders()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb)
    from (
      select o.ref, o.client_ref, o.status, o.format, o.bottle_serial as bottle, o.weighed_kg,
             d.full_name as driver, o.created_at, o.delivered_at,
             coalesce(a.area, o.address_text) as area, coalesce(a.landmark, o.landmark) as landmark,
             o.slot, o.payment, o.amount,
             o.kind, o.mode, o.item_code, o.item_name, o.item_qty,
             (select code from sites where id = o.site_id) as site
        from orders o
        left join profiles d on d.id = o.driver_id
        left join addresses a on a.id = o.address_id
       where o.customer_id = public.current_customer_id()
       order by o.created_at desc
       limit 100
    ) x
$$;
