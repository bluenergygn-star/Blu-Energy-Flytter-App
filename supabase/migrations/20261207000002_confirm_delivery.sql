-- =====================================================================
-- blue energy · le client scanne sa bouteille à la réception
-- Migration additive : à jouer après 20261207000001_vendor_orders.sql.
--  * confirm_delivery(ref, bouteille) : compare la bouteille scannée à celle
--    préparée pour la commande ; identique → commande clôturée, différente →
--    signalement ouvert pour le dispatch (la commande reste « livrée »).
--  * my_orders() : état de mes commandes (statut, bouteille préparée, poids, livreur).
-- =====================================================================

create or replace function public.confirm_delivery(p_ref text, p_bottle text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_order orders;
  v_scanned text := nullif(upper(trim(coalesce(p_bottle, ''))), '');
  v_customer uuid := public.current_customer_id();
begin
  if public.current_profile_id() is null then
    raise exception 'Compte inconnu ou désactivé' using errcode = '42501';
  end if;
  select * into v_order from orders where ref = p_ref and customer_id = v_customer for update;
  if not found then
    return jsonb_build_object('ok', false, 'message', 'Commande inconnue');
  end if;
  if v_order.status::text not in ('livree', 'cloturee') then
    return jsonb_build_object('ok', false, 'message', 'La livraison n''est pas encore effectuée');
  end if;
  if v_scanned is null or v_scanned !~ '^BLU-(06K|12K)-[0-9]{6}$' then
    return jsonb_build_object('ok', false, 'message', 'Collerette non reconnue');
  end if;

  -- Même bouteille que celle préparée : la livraison est confirmée
  if v_order.bottle_serial is not null and v_order.bottle_serial = v_scanned then
    if v_order.status::text = 'livree' then
      update orders set status = 'cloturee' where id = v_order.id;
    end if;
    return jsonb_build_object('ok', true, 'match', true);
  end if;

  -- Aucune bouteille enregistrée pour cette commande : on ne peut pas comparer.
  -- La confirmation est acceptée et marquée « non vérifiée ».
  if v_order.bottle_serial is null then
    if v_order.status::text = 'livree' then
      update orders set status = 'cloturee' where id = v_order.id;
    end if;
    return jsonb_build_object('ok', true, 'match', null, 'unverified', true);
  end if;

  -- Autre bouteille : un signalement est ouvert (une seule fois par bouteille scannée)
  if not exists (select 1 from complaints
                  where order_id = v_order.id and type = 'bouteille'
                    and description like '%' || v_scanned || '%') then
    insert into complaints (customer_id, order_id, bottle_serial, type, description)
    values (v_customer, v_order.id, v_order.bottle_serial, 'bouteille',
            'Le client a scanné ' || v_scanned || ' à la réception, la commande ' || v_order.ref
            || ' devait recevoir ' || v_order.bottle_serial || '.');
  end if;
  return jsonb_build_object('ok', false, 'match', false,
    'message', 'Cette bouteille n''est pas celle de votre commande. Le dispatch vous rappelle.');
end $$;

create or replace function public.my_orders()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb)
    from (
      select o.ref, o.client_ref, o.status, o.format, o.bottle_serial as bottle, o.weighed_kg,
             d.full_name as driver, o.created_at, o.delivered_at
        from orders o
        left join profiles d on d.id = o.driver_id
       where o.customer_id = public.current_customer_id()
       order by o.created_at desc
       limit 100
    ) x
$$;

revoke execute on function public.confirm_delivery(text, text) from public, anon;
revoke execute on function public.my_orders() from public, anon;
grant execute on function public.confirm_delivery(text, text) to authenticated;
grant execute on function public.my_orders() to authenticated;
