-- =====================================================================
-- blue energy · paiement en ligne (Chap Chap Pay)
-- Migration additive : à jouer après 20261208000003_refill_history.sql.
-- Le client paie sa commande par Orange Money / MTN MoMo via la page de paiement Chap Chap Pay.
-- Les fonctions Edge `create_payment` et `ccp_webhook` (supabase/functions) appellent ces fonctions.
-- =====================================================================

alter table public.orders add column if not exists pay_operation_id text;
alter table public.orders add column if not exists pay_url text;
alter table public.orders add column if not exists pay_status text not null default 'none'
  check (pay_status in ('none', 'new', 'pending', 'success', 'failed', 'canceled', 'expired', 'error'));
create unique index if not exists orders_pay_operation_idx on public.orders (pay_operation_id)
  where pay_operation_id is not null;

-- Le client demande à payer sa commande : renvoie ce qu'il faut envoyer à Chap Chap Pay.
-- Droits du client connecté : il ne peut payer que ses propres commandes.
create or replace function public.payment_target(p_client_ref text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare o orders;
begin
  select * into o from orders where client_ref = p_client_ref and customer_id = public.current_customer_id();
  if not found then
    return jsonb_build_object('ok', false, 'message', 'Commande introuvable (pas encore envoyée ?)');
  end if;
  if o.paid or o.pay_status = 'success' then
    return jsonb_build_object('ok', false, 'message', 'Commande déjà payée');
  end if;
  if o.status::text in ('annulee', 'echec') then
    return jsonb_build_object('ok', false, 'message', 'Commande ' || o.status::text);
  end if;
  if o.payment::text not in ('orange_money', 'momo') then
    return jsonb_build_object('ok', false, 'message', 'Cette commande se paie à la remise');
  end if;
  return jsonb_build_object('ok', true, 'ref', o.ref, 'amount', o.amount, 'payment', o.payment,
                            'url', o.pay_url, 'operation_id', o.pay_operation_id, 'pay_status', o.pay_status);
end $$;
grant execute on function public.payment_target(text) to authenticated;

-- Enregistre l'opération créée chez Chap Chap Pay (appelée par la fonction Edge, clé service).
create or replace function public.payment_attach(p_ref text, p_operation_id text, p_url text)
returns void language sql security definer set search_path = public as $$
  update orders set pay_operation_id = p_operation_id, pay_url = p_url, pay_status = 'new'
   where ref = p_ref and not paid;
$$;

-- Applique un résultat de paiement reçu par le webhook (appelée par la fonction Edge, clé service).
-- Rejouable : un même statut reçu deux fois ne change rien et ne compte l'argent qu'une fois.
create or replace function public.payment_apply(p_operation_id text, p_status text, p_reference text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o orders;
begin
  select * into o from orders where pay_operation_id = p_operation_id for update;
  if not found then return jsonb_build_object('ok', false, 'message', 'Opération inconnue'); end if;
  if p_status not in ('new', 'pending', 'success', 'failed', 'canceled', 'expired', 'error') then
    return jsonb_build_object('ok', false, 'message', 'Statut inconnu');
  end if;
  if o.pay_status = 'success' then return jsonb_build_object('ok', true, 'duplicate', true); end if;

  update orders set pay_status = p_status where id = o.id;
  if p_status = 'success' then
    update orders set paid = true where id = o.id;
    insert into payments (order_id, method, amount, kind)
    values (o.id, o.payment, o.amount, 'paiement_en_ligne');
    perform public.notify_profile(
      (select p.id from customers c join profiles p on p.id = c.profile_id where c.id = o.customer_id),
      'paymentReceived', 'Paiement reçu', 'Votre paiement de ' || o.amount || ' GNF pour ' || o.ref || ' est confirmé.', o.ref);
  end if;
  return jsonb_build_object('ok', true);
end $$;

revoke execute on function public.payment_attach(text, text, text) from public, anon, authenticated;
revoke execute on function public.payment_apply(text, text, text) from public, anon, authenticated;
grant execute on function public.payment_attach(text, text, text) to service_role;
grant execute on function public.payment_apply(text, text, text) to service_role;

-- Une commande payée en ligne ne doit pas être comptée une 2e fois quand le livreur
-- ou le vendeur la remet (les fonctions existantes ajoutent une ligne « vente » / « accessoire »).
create or replace function public.skip_double_payment() returns trigger
language plpgsql as $$
begin
  if new.order_id is not null and new.kind in ('vente', 'accessoire')
     and exists (select 1 from payments where order_id = new.order_id and kind = 'paiement_en_ligne') then
    return null;
  end if;
  return new;
end $$;
drop trigger if exists payments_skip_double on public.payments;
create trigger payments_skip_double before insert on public.payments
  for each row execute function public.skip_double_payment();

-- my_orders : ajoute l'état du paiement en ligne.
create or replace function public.my_orders()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb)
    from (
      select o.ref, o.client_ref, o.status, o.format, o.bottle_serial as bottle, o.weighed_kg,
             d.full_name as driver, o.created_at, o.delivered_at,
             coalesce(a.area, o.address_text) as area, coalesce(a.landmark, o.landmark) as landmark,
             o.slot, o.payment, o.amount,
             o.kind, o.mode, o.item_code, o.item_name, o.item_qty,
             (select code from sites where id = o.site_id) as site,
             o.paid, o.pay_status, o.pay_url
        from orders o
        left join profiles d on d.id = o.driver_id
        left join addresses a on a.id = o.address_id
       where o.customer_id = public.current_customer_id()
       order by o.created_at desc
       limit 100
    ) x
$$;
