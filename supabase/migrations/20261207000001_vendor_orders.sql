-- =====================================================================
-- blue energy · espace vendeur : suivi des commandes du site et clients
-- Migration additive : à jouer après 20261206000001_notifications.sql.
--  * vendor_orders()      : commandes de clients rattachées au site du vendeur
--  * notify_site_order    : le vendeur du site est prévenu à chaque étape
--  * vendor_record_sale   : enregistre aussi le nom du client saisi au comptoir
-- =====================================================================

-- Vente : le nom du client (facultatif) alimente la fiche client
create or replace function public.vendor_record_sale(p jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_me profiles;
  v_client_id text := p->>'id';
  v_serial text := upper(trim(p->>'bottleCode'));
  v_format bottle_format;
  v_type sale_type := case when p->>'type' in ('firstBottle', 'premiere') then 'premiere'::sale_type else 'echange'::sale_type end;
  v_payment payment_method := to_payment(p->>'payment');
  v_scanned timestamptz := coalesce((p->>'scannedAt')::timestamptz, now());
  v_empty text := nullif(upper(trim(coalesce(p->>'emptyReturned', ''))), '');
  v_bottle bottles;
  v_price prices;
  v_amount integer;
  v_deposit integer := 0;
  v_customer uuid;
  v_sale uuid;
  v_reject text;
  v_existing vendor_sales;
begin
  select * into v_me from profiles where auth_user_id = auth.uid() and active;
  if v_me.id is null or v_me.role <> 'vendeur' or v_me.site_id is null then
    raise exception 'Réservé aux comptes vendeur rattachés à un site' using errcode = '42501';
  end if;
  if v_client_id is null or v_serial !~ '^BLU-(06K|12K)-[0-9]{6}$' then
    return jsonb_build_object('ok', false, 'message', 'QR de collerette invalide');
  end if;

  -- Idempotence : un envoi déjà reçu renvoie le même résultat
  select * into v_existing from vendor_sales where client_id = v_client_id;
  if found then
    return jsonb_build_object('ok', v_existing.status = 'acceptee', 'duplicate', true,
                              'sale_id', v_existing.id, 'message', v_existing.reject_reason);
  end if;

  v_format := format_of_serial(v_serial);
  select * into v_price from prices where format = v_format;
  select * into v_bottle from bottles where serial = v_serial for update;

  -- Contrôles automatiques
  if v_bottle.serial is not null and v_bottle.status = 'bloquee' then
    v_reject := 'Bouteille bloquée' || coalesce(' : ' || v_bottle.blocked_reason, '');
  elsif v_bottle.serial is not null and v_bottle.status = 'client' then
    v_reject := 'Bouteille déjà vendue ou chez un client';
  elsif v_bottle.serial is not null and v_bottle.status in ('perdue', 'reparation', 'remplissage') then
    v_reject := 'Bouteille non disponible à la vente (' || v_bottle.status || ')';
  end if;

  v_amount := coalesce((p->>'amount')::integer,
                       v_price.refill_price + case when v_type = 'premiere' then v_price.deposit else 0 end);
  if v_type = 'premiere' then v_deposit := coalesce(v_price.deposit, 0); end if;
  v_customer := upsert_customer(p->>'customerPhone', nullif(trim(p->>'customerName'), ''));

  insert into vendor_sales (client_id, site_id, vendor_id, bottle_serial, format, sale_type, payment,
                            amount, deposit_amount, empty_serial, customer_phone, customer_id,
                            scanned_at, status, reject_reason, unknown_for_site)
  values (v_client_id, v_me.site_id, v_me.id, v_serial, v_format, v_type, v_payment,
          v_amount, v_deposit, v_empty, normalize_phone(p->>'customerPhone'), v_customer,
          v_scanned,
          case when v_reject is null then 'acceptee'::sale_status else 'refusee'::sale_status end,
          v_reject,
          v_bottle.serial is null or v_bottle.site_id is distinct from v_me.site_id)
  returning id into v_sale;

  if v_reject is not null then
    insert into sync_log (profile_id, site_id, event, detail)
    values (v_me.id, v_me.site_id, 'vente_refusee', v_serial || ' · ' || v_reject);
    return jsonb_build_object('ok', false, 'sale_id', v_sale, 'message', v_reject);
  end if;

  -- La bouteille passe du site au client
  insert into bottles (serial, format, status, is_full, site_id, customer_id)
  values (v_serial, v_format, 'client', true, null, v_customer)
  on conflict (serial) do update
    set status = 'client', site_id = null, customer_id = v_customer, updated_at = now();
  insert into bottle_movements (serial, kind, from_site, customer_id, ref, at, by_profile)
  values (v_serial, 'vente', v_me.site_id, v_customer, v_client_id, v_scanned, v_me.id);
  perform stock_add(v_me.site_id, v_format, -1, case when v_type = 'echange' then 1 else 0 end);

  -- Le vide repris entre au site
  if v_empty is not null and v_empty ~ '^BLU-(06K|12K)-[0-9]{6}$' then
    insert into bottles (serial, format, status, is_full, site_id, customer_id)
    values (v_empty, format_of_serial(v_empty), 'depot', false, v_me.site_id, null)
    on conflict (serial) do update
      set status = 'depot', is_full = false, site_id = v_me.site_id, customer_id = null, updated_at = now();
    insert into bottle_movements (serial, kind, to_site, customer_id, ref, at, by_profile)
    values (v_empty, 'reprise_vide', v_me.site_id, v_customer, v_client_id, v_scanned, v_me.id);
  end if;

  -- Encaissement (la consigne est comptée à part)
  insert into payments (sale_id, method, amount, kind, collected_by, site_id, created_at)
  values (v_sale, v_payment, v_amount - v_deposit, 'vente', v_me.id, v_me.site_id, v_scanned);
  if v_deposit > 0 then
    insert into payments (sale_id, method, amount, kind, collected_by, site_id, created_at)
    values (v_sale, v_payment, v_deposit, 'consigne', v_me.id, v_me.site_id, v_scanned);
  end if;

  return jsonb_build_object('ok', true, 'sale_id', v_sale);
end $$;

-- ---------------------------------------------------------------------
-- Commandes du site (les plus récentes d'abord, 200 au plus)
-- Réservé aux comptes vendeur rattachés à un site. Le numéro est rendu sans indicatif.
-- ---------------------------------------------------------------------
create or replace function public.vendor_orders(p_since timestamptz default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_me profiles;
begin
  select * into v_me from profiles where auth_user_id = auth.uid() and active;
  if v_me.id is null or v_me.role <> 'vendeur' or v_me.site_id is null then
    raise exception 'Réservé aux comptes vendeur rattachés à un site' using errcode = '42501';
  end if;
  return (
    select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb)
      from (
        select o.ref, o.status, o.format, o.slot, o.payment, o.amount,
               c.full_name as client,
               regexp_replace(coalesce(c.phone, ''), '^224', '') as phone,
               coalesce(a.area, o.address_text) as area,
               coalesce(a.landmark, o.landmark) as landmark,
               d.full_name as driver,
               o.bottle_serial as bottle, o.weighed_kg,
               o.created_at, o.delivered_at,
               o.kind, o.mode, o.item_code, o.item_name, o.item_qty
          from orders o
          join customers c on c.id = o.customer_id
          left join addresses a on a.id = o.address_id
          left join profiles d on d.id = o.driver_id
         where o.site_id = v_me.site_id
           and (p_since is null or o.created_at > p_since or o.delivered_at > p_since)
         order by o.created_at desc
         limit 200
      ) x
  );
end $$;

revoke execute on function public.vendor_orders(timestamptz) from public, anon;
grant execute on function public.vendor_orders(timestamptz) to authenticated;

-- ---------------------------------------------------------------------
-- Vendeur du site : prévenu quand une commande lui est rattachée, puis à chaque étape
-- ---------------------------------------------------------------------
create or replace function public.notify_site_order() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_status text := new.status::text;
  v_who text;
  v_driver text;
  v_label text := order_type_label(new.kind, new.mode);
  v_what text := order_what(new.kind, new.mode, new.format, new.item_name, new.item_qty);
begin
  if new.site_id is null then return new; end if;
  select coalesce(full_name, 'Client') into v_who from customers where id = new.customer_id;
  select full_name into v_driver from profiles where id = new.driver_id;

  if tg_op = 'INSERT' or old.site_id is distinct from new.site_id then
    if new.kind = 'gaz' and new.mode = 'livraison' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Nouvelle commande',
        new.ref || ' : ' || v_who || ', ' || format_label(new.format) || coalesce(', créneau ' || new.slot, '') || '.',
        new.ref);
    else
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Nouvelle commande · ' || v_label,
        new.ref || ' : ' || v_who || ', ' || v_what
        || case when new.mode = 'achat' then ', passe la retirer' else '' end
        || coalesce(', ' || case when new.mode = 'achat' then 'vers ' else 'créneau ' end || new.slot, '') || '.',
        new.ref);
    end if;
    return new;
  end if;

  if new.status is distinct from old.status then
    if v_status = 'affectee' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Livreur affecté',
        new.ref || ' : ' || coalesce(v_driver, 'un livreur') || ' prend la commande de ' || v_who || '.', new.ref);
    elsif v_status = 'preparee' and new.mode = 'achat' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Commande à retirer',
        new.ref || ' : ' || v_what || ' attend ' || v_who || ' au point de vente.', new.ref);
    elsif v_status = 'preparee' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Commande préparée',
        new.ref || ' : la bouteille ' || format_label(new.format) || ' de ' || v_who || ' est prête.', new.ref);
    elsif v_status = 'en_route' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Commande en route',
        new.ref || ' : ' || coalesce(v_driver, 'le livreur') || ' est parti chez ' || v_who || '.', new.ref);
    elsif v_status = 'livree' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Commande livrée',
        new.ref || ' : ' || v_who || ' est livré(e).', new.ref);
    elsif v_status = 'cloturee' and new.kind = 'materiel' and new.mode = 'livraison' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Matériel livré',
        new.ref || ' : ' || v_what || ' remis à ' || v_who || '.', new.ref);
    elsif v_status = 'echec' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Livraison non aboutie',
        new.ref || ' : la livraison chez ' || v_who || ' n''a pas abouti.', new.ref);
    elsif v_status = 'annulee' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Commande annulée',
        new.ref || ' : ' || v_who || ' a annulé sa commande.', new.ref);
    end if;
  end if;
  return new;
end $$;

drop trigger if exists on_site_order_notify on public.orders;
create trigger on_site_order_notify after insert or update of status, site_id on public.orders
  for each row execute function public.notify_site_order();
