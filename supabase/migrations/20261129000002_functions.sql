-- =====================================================================
-- blue energy · fonctions appelées par l'application mobile
-- Toutes les écritures du terrain passent par ces fonctions : elles
-- vérifient le rôle, sont idempotentes (un envoi répété après une
-- coupure de réseau n'est compté qu'une fois) et tiennent le stock à jour.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Outils
-- ---------------------------------------------------------------------
create or replace function public.normalize_phone(p text) returns text
language sql immutable as $$
  select case
    when p is null or regexp_replace(p, '[^0-9]', '', 'g') = '' then null
    when length(regexp_replace(p, '[^0-9]', '', 'g')) = 9 then '224' || regexp_replace(p, '[^0-9]', '', 'g')
    else regexp_replace(p, '[^0-9]', '', 'g')
  end
$$;

create or replace function public.to_payment(p text) returns payment_method
language sql immutable as $$
  select case lower(coalesce(p, ''))
    when 'orangemoney' then 'orange_money'::payment_method
    when 'orange_money' then 'orange_money'::payment_method
    when 'momo' then 'momo'::payment_method
    when 'wallet' then 'portefeuille'::payment_method
    when 'portefeuille' then 'portefeuille'::payment_method
    else 'especes'::payment_method
  end
$$;

create or replace function public.format_of_serial(p_serial text) returns bottle_format
language sql immutable as $$
  select case when upper(p_serial) like 'BLU-06K-%' then 'kg6'::bottle_format else 'kg12'::bottle_format end
$$;

create or replace function public.to_format(p text) returns bottle_format
language sql immutable as $$
  select case when lower(coalesce(p, '')) in ('kg6', '6', '6kg', '6 kg') then 'kg6'::bottle_format
              else 'kg12'::bottle_format end
$$;

-- Ajoute (ou retire) des bouteilles au stock d'un site
create or replace function public.stock_add(p_site uuid, p_format bottle_format, p_full integer, p_empty integer)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into site_stock (site_id) values (p_site) on conflict do nothing;
  if p_format = 'kg6' then
    update site_stock set full_6 = greatest(0, full_6 + p_full),
                          empty_6 = greatest(0, empty_6 + p_empty), updated_at = now()
     where site_id = p_site;
  else
    update site_stock set full_12 = greatest(0, full_12 + p_full),
                          empty_12 = greatest(0, empty_12 + p_empty), updated_at = now()
     where site_id = p_site;
  end if;
end $$;

create or replace function public.upsert_customer(p_phone text, p_name text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_phone text := normalize_phone(p_phone);
begin
  if v_phone is null then return null; end if;
  insert into customers (phone, full_name) values (v_phone, p_name)
  on conflict (phone) do update set full_name = coalesce(customers.full_name, excluded.full_name)
  returning id into v_id;
  return v_id;
end $$;

-- ---------------------------------------------------------------------
-- Espace vendeur : vente scannée au comptoir
-- p = vente envoyée par le téléphone :
--   {id, bottleCode, type: exchange|firstBottle, payment, amount,
--    emptyReturned, customerPhone, scannedAt}
-- ---------------------------------------------------------------------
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
  v_customer := upsert_customer(p->>'customerPhone');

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

-- Réception d'un réassort : {ref, received:[serials], missing:[serials], emptiesReturned}
create or replace function public.vendor_receive_restock(p jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_me profiles; v_r restocks; v_serial text; v_count integer := 0; v_empties integer;
begin
  select * into v_me from profiles where auth_user_id = auth.uid() and active and role = 'vendeur';
  if v_me.id is null then raise exception 'Réservé aux vendeurs' using errcode = '42501'; end if;
  select * into v_r from restocks where ref = p->>'ref' and to_site = v_me.site_id for update;
  if v_r.id is null then return jsonb_build_object('ok', false, 'message', 'Bon de réassort inconnu'); end if;
  if v_r.status <> 'en_route' then return jsonb_build_object('ok', true, 'duplicate', true); end if;

  for v_serial in select upper(jsonb_array_elements_text(coalesce(p->'received', '[]'::jsonb))) loop
    update restock_items set received = true where restock_id = v_r.id and serial = v_serial;
    if found then
      v_count := v_count + 1;
      update bottles set status = 'depot', is_full = true, site_id = v_me.site_id, customer_id = null,
                         updated_at = now() where serial = v_serial;
      insert into bottle_movements (serial, kind, from_site, to_site, ref, by_profile)
      values (v_serial, 'reception', v_r.from_site, v_me.site_id, v_r.ref, v_me.id);
    end if;
  end loop;

  v_empties := coalesce((p->>'emptiesReturned')::integer, 0);
  perform stock_add(v_me.site_id, v_r.format, v_count, -v_empties);
  if v_r.from_site is not null and v_empties > 0 then
    perform stock_add(v_r.from_site, v_r.format, 0, v_empties);
  end if;
  update bottles set status = 'transit', site_id = v_r.from_site, updated_at = now()
   where site_id = v_me.site_id and not is_full and format = v_r.format;

  update restocks set status = case when v_count < (select count(*) from restock_items where restock_id = v_r.id)
                                    then 'incomplet'::restock_status else 'recu'::restock_status end,
                      received_at = now(), received_by = v_me.id, empties_returned = v_empties
   where id = v_r.id;
  return jsonb_build_object('ok', true, 'received', v_count);
end $$;

-- ---------------------------------------------------------------------
-- Achat au point de vente : le vendeur remet la commande au client.
-- Le matériel remis sort du stock du point de vente ; le paiement est encaissé au retrait.
-- Pour du gaz, la bouteille reste scannée et enregistrée par la vente au comptoir
-- (vendor_record_sale) : ici on ne fait que clore la commande, sans toucher au stock de bouteilles.
-- ---------------------------------------------------------------------
create or replace function public.vendor_hand_over(p_ref text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_me profiles;
  v_order orders;
begin
  select * into v_me from profiles where auth_user_id = auth.uid() and active;
  if v_me.id is null or v_me.role <> 'vendeur' or v_me.site_id is null then
    raise exception 'Réservé aux comptes vendeur rattachés à un site' using errcode = '42501';
  end if;
  select * into v_order from orders where ref = p_ref and site_id = v_me.site_id for update;
  if v_order.id is null then return jsonb_build_object('ok', false, 'message', 'Commande inconnue sur ce site'); end if;
  if v_order.mode <> 'achat' then
    return jsonb_build_object('ok', false, 'message', 'Cette commande est une livraison : le livreur la remet au client');
  end if;
  if v_order.status = 'cloturee' then return jsonb_build_object('ok', true, 'duplicate', true); end if;
  if v_order.status::text in ('echec', 'annulee') then
    return jsonb_build_object('ok', false, 'message', 'Commande ' || v_order.status::text || ' : rien à remettre');
  end if;

  if v_order.kind = 'materiel' then
    update equipment set quantity = greatest(0, quantity - v_order.item_qty), updated_at = now()
     where site_id = v_me.site_id and code = v_order.item_code;
    insert into payments (order_id, method, amount, kind, collected_by, site_id)
    values (v_order.id, v_order.payment, v_order.amount, 'accessoire', v_me.id, v_me.site_id);
  end if;
  update orders set status = 'cloturee', paid = true, receipt_sent = true,
                    delivered_at = coalesce(delivered_at, now()), closed_at = now()
   where id = v_order.id;
  return jsonb_build_object('ok', true);
end $$;

-- ---------------------------------------------------------------------
-- Point d'entrée unique de la file hors ligne de l'application.
-- p_type : 'sale' | 'restock' | 'order' | 'delivery' ; p_id : clé d'idempotence.
-- Retour : {ok: bool, message?: text}. Un refus métier (ok=false) n'est pas
-- retenté par le téléphone ; une erreur réseau l'est.
-- ---------------------------------------------------------------------
create or replace function public.app_sync(p_type text, p_id text, p jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_me profiles;
  v_eq equipment;
  v_order orders;
  v_customer uuid;
  v_price prices;
  v_bottle text;
  v_empty text;
  v_site uuid;
  v_kind text;
  v_mode text;
  v_qty integer;
  v_amount integer;
  v_item_name text;
begin
  select * into v_me from profiles where auth_user_id = auth.uid() and active;
  if v_me.id is null then raise exception 'Compte inconnu ou désactivé' using errcode = '42501'; end if;

  -- Un numéro = une seule catégorie : chaque envoi doit venir du bon type de compte
  if (p_type = 'order' and v_me.role <> 'client')
     or (p_type = 'delivery' and v_me.role <> 'livreur')
     or (p_type in ('sale', 'restock', 'hours', 'handover') and v_me.role <> 'vendeur') then
    return jsonb_build_object('ok', false,
      'message', 'Ce compte (' || v_me.role || ') ne peut pas faire cette opération');
  end if;

  -- ===== Vendeur ======================================================
  if p_type = 'sale' and p ? 'bottleCode' then
    return vendor_record_sale(p || jsonb_build_object('id', coalesce(p->>'id', p_id)));

  elsif p_type = 'sale' and p ? 'accessory' then
    select * into v_eq from equipment where site_id = v_me.site_id and code = p->>'accessory' for update;
    if v_eq.id is null then return jsonb_build_object('ok', false, 'message', 'Article inconnu'); end if;
    insert into accessory_sales (client_id, site_id, vendor_id, equipment_id, quantity, amount, sold_at)
    values (p_id, v_me.site_id, v_me.id, v_eq.id, 1, v_eq.unit_price, coalesce((p->>'at')::timestamptz, now()))
    on conflict (client_id) do nothing;
    if found then
      update equipment set quantity = greatest(0, quantity - 1), updated_at = now() where id = v_eq.id;
      if v_eq.unit_price is not null then
        insert into payments (method, amount, kind, collected_by, site_id)
        values ('especes', v_eq.unit_price, 'accessoire', v_me.id, v_me.site_id);
      end if;
    end if;
    return jsonb_build_object('ok', true);

  elsif p_type = 'sale' and p ? 'closeDay' then
    insert into day_closures (client_id, site_id, vendor_id, sales_count, total, cash, stock, closed_at)
    values (p_id, v_me.site_id, v_me.id, (p->>'sales')::integer, (p->>'total')::integer,
            (p->>'cash')::integer, p->'stock', coalesce((p->>'at')::timestamptz, now()))
    on conflict (client_id) do nothing;
    -- Écart entre le stock déclaré par le téléphone et le stock du back-office
    update day_closures d set stock_gap =
      abs(coalesce((p->'stock'->>'full6')::integer, 0) - s.full_6)
      + abs(coalesce((p->'stock'->>'full12')::integer, 0) - s.full_12)
      from site_stock s where d.client_id = p_id and s.site_id = d.site_id;
    return jsonb_build_object('ok', true);

  elsif p_type = 'restock' and p ? 'ref' then
    return vendor_receive_restock(p);

  elsif p_type = 'restock' and (p->>'request')::boolean is true then
    insert into restock_requests (client_id, site_id, format, quantity, requested_by)
    values (p_id, v_me.site_id, to_format(p->>'format'), coalesce((p->>'qty')::integer, 10), v_me.id)
    on conflict (client_id) do nothing;
    return jsonb_build_object('ok', true);

  elsif p_type = 'restock' and p ? 'equipment' then
    update equipment set ok = false, updated_at = now()
     where site_id = v_me.site_id and code = p->>'equipment' and kind = 'fixe';
    if not exists (select 1 from complaints where description like '[' || p_id || ']%') then
      insert into complaints (site_id, type, description, status)
      values (v_me.site_id, 'materiel', '[' || p_id || '] ' || (p->>'equipment') || ' : ' || coalesce(p->>'note', ''), 'ouvert');
    end if;
    return jsonb_build_object('ok', true);

  -- Heures d'ouverture du point de vente : {open: '07:00', close: '20:00'}
  elsif p_type = 'hours' then
    return vendor_set_hours(p->>'open', p->>'close');

  -- Achat au point de vente : remise de la commande au client {ref}
  elsif p_type = 'handover' then
    return vendor_hand_over(p->>'ref');

  -- ===== Client : commande préparée (éventuellement hors ligne) =========
  elsif p_type = 'order' then
    if exists (select 1 from orders where client_ref = p_id) then
      return jsonb_build_object('ok', true, 'duplicate', true,
                                'ref', (select ref from orders where client_ref = p_id));
    end if;
    v_customer := coalesce(current_customer_id(), upsert_customer(coalesce(v_me.phone, p->>'phone'), v_me.full_name));
    -- Type : achat ou livraison, de gaz ou de matériel à remplacer (livraison de gaz par défaut)
    v_kind := case when p->>'kind' = 'materiel' then 'materiel' else 'gaz' end;
    v_mode := case when p->>'mode' = 'achat' then 'achat' else 'livraison' end;
    if nullif(p->>'site', '') is not null then
      select id into v_site from sites where code = p->>'site';
      if v_site is null then return jsonb_build_object('ok', false, 'message', 'Point de vente inconnu'); end if;
    end if;
    if v_mode = 'achat' and v_site is null then
      return jsonb_build_object('ok', false, 'message', 'Achat : choisissez le point de vente où vous passerez');
    end if;
    select * into v_price from prices where format = coalesce(to_format(p->>'format'), 'kg12');
    if v_kind = 'materiel' then
      -- Le prix du matériel est celui du point de vente (ou le moins cher du réseau pour une livraison)
      v_qty := greatest(1, least(coalesce((p->>'qty')::integer, 1), 20));
      select * into v_eq from equipment
       where code = p->>'item' and kind = 'accessoire' and unit_price is not null
         and (v_site is null or site_id = v_site)
       order by unit_price limit 1;
      if v_eq.id is null then
        return jsonb_build_object('ok', false, 'message', 'Matériel inconnu ou indisponible dans ce point de vente');
      end if;
      v_amount := v_eq.unit_price * v_qty;
      v_item_name := coalesce(nullif(p->>'itemName', ''), v_eq.name);
    else
      v_qty := 1;
      v_amount := v_price.refill_price;
    end if;
    insert into orders (client_ref, customer_id, address_text, landmark, channel, format, slot, payment,
                        amount, created_by, created_at, kind, mode, item_code, item_name, item_qty, site_id)
    values (p_id, v_customer, p->>'address', p->>'landmark', 'app', coalesce(to_format(p->>'format'), 'kg12'),
            p->>'slot', to_payment(p->>'payment'), v_amount, v_me.id,
            coalesce((p->>'createdAt')::timestamptz, now()),
            v_kind, v_mode, case when v_kind = 'materiel' then v_eq.code end, v_item_name, v_qty, v_site)
    returning * into v_order;
    return jsonb_build_object('ok', true, 'ref', v_order.ref, 'order_id', v_order.id);

  -- ===== Livreur ======================================================
  elsif p_type = 'delivery' then
    select * into v_order from orders where ref = p->>'ref' and driver_id = v_me.id for update;
    if v_order.id is null then return jsonb_build_object('ok', false, 'message', 'Course inconnue'); end if;

    if p ? 'failed' then
      update orders set status = 'echec', failure_reason = p->>'failed' where id = v_order.id;
      return jsonb_build_object('ok', true);
    end if;
    if v_order.status in ('livree', 'cloturee') then
      return jsonb_build_object('ok', true, 'duplicate', true);
    end if;
    -- Matériel : pas de bouteille ni de pesée, la commande est close à la remise
    if v_order.kind = 'materiel' then
      if v_order.site_id is not null then
        update equipment set quantity = greatest(0, quantity - v_order.item_qty), updated_at = now()
         where site_id = v_order.site_id and code = v_order.item_code;
      end if;
      update orders set status = 'cloturee', paid = true, receipt_sent = true,
                        delivered_at = coalesce((p->>'at')::timestamptz, now()), closed_at = now()
       where id = v_order.id;
      insert into payments (order_id, method, amount, kind, collected_by, site_id)
      values (v_order.id, coalesce(to_payment(p->>'payment'), v_order.payment), v_order.amount,
              'accessoire', v_me.id, v_order.site_id);
      return jsonb_build_object('ok', true);
    end if;
    -- Blocage volontaire : le poids est obligatoire
    if nullif(p->>'weight', '') is null then
      return jsonb_build_object('ok', false, 'message', 'Livraison refusée : poids non saisi');
    end if;

    v_bottle := nullif(upper(coalesce(p->>'bottle', '')), '');
    v_empty := nullif(upper(coalesce(p->>'empty', '')), '');
    if v_bottle is not null then
      -- La bouteille quitte le stock du dépôt où elle a été scannée
      select site_id into v_site from bottles where serial = v_bottle and status = 'depot' and is_full;
      if v_site is not null then
        perform stock_add(v_site, format_of_serial(v_bottle), -1, 0);
      end if;
      insert into bottles (serial, format, status, is_full, customer_id, last_weight, last_weighed_at)
      values (v_bottle, format_of_serial(v_bottle), 'client', true, v_order.customer_id,
              (p->>'weight')::numeric, now())
      on conflict (serial) do update set status = 'client', site_id = null, is_full = true,
        customer_id = v_order.customer_id, last_weight = (p->>'weight')::numeric,
        last_weighed_at = now(), updated_at = now();
      insert into bottle_movements (serial, kind, customer_id, ref, weight, by_profile)
      values (v_bottle, 'livraison', v_order.customer_id, v_order.ref, (p->>'weight')::numeric, v_me.id);
    end if;
    if v_empty is not null and v_empty ~ '^BLU-(06K|12K)-[0-9]{6}$' then
      insert into bottles (serial, format, status, is_full)
      values (v_empty, format_of_serial(v_empty), 'transit', false)
      on conflict (serial) do update set status = 'transit', is_full = false, customer_id = null,
        site_id = null, updated_at = now();
      insert into bottle_movements (serial, kind, customer_id, ref, by_profile)
      values (v_empty, 'reprise_vide', v_order.customer_id, v_order.ref, v_me.id);
    end if;

    update orders set status = 'livree', bottle_serial = coalesce(v_bottle, bottle_serial),
                      weighed_kg = (p->>'weight')::numeric, safety = p->'safety', empty_serial = v_empty,
                      paid = true, receipt_sent = true,
                      delivered_at = coalesce((p->>'at')::timestamptz, now())
     where id = v_order.id;
    insert into payments (order_id, method, amount, kind, collected_by)
    values (v_order.id, coalesce(to_payment(p->>'payment'), v_order.payment), v_order.amount, 'vente', v_me.id);
    return jsonb_build_object('ok', true);
  end if;

  return jsonb_build_object('ok', false, 'message', 'Type d''envoi inconnu : ' || p_type);
end $$;

-- État du téléphone (en ligne, envois en attente) pour le dashboard
create or replace function public.device_heartbeat(p_online boolean, p_pending integer,
                                                   p_app_version text default null, p_device text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_me profiles;
begin
  select * into v_me from profiles where auth_user_id = auth.uid();
  if v_me.id is null then return; end if;
  if v_me.is_online is distinct from p_online then
    insert into sync_log (profile_id, site_id, event, detail)
    values (v_me.id, v_me.site_id, case when p_online then 'reseau_retrouve' else 'reseau_perdu' end,
            p_pending || ' envoi(s) en attente');
  end if;
  update profiles set is_online = p_online, pending_count = greatest(0, p_pending),
                      last_seen_at = now(), app_version = coalesce(p_app_version, app_version),
                      device = coalesce(p_device, device)
   where id = v_me.id;
end $$;

-- Données de travail du téléphone selon le rôle
create or replace function public.my_workspace()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_me profiles; v_res jsonb;
begin
  select * into v_me from profiles where auth_user_id = auth.uid() and active;
  if v_me.id is null then return null; end if;
  v_res := jsonb_build_object('profile', to_jsonb(v_me) - 'auth_user_id',
                              'prices', (select jsonb_agg(to_jsonb(x)) from prices x));
  if v_me.role = 'vendeur' then
    v_res := v_res || jsonb_build_object(
      'site', (select to_jsonb(s) from sites s where s.id = v_me.site_id),
      'stock', (select to_jsonb(st) from site_stock st where st.site_id = v_me.site_id),
      'full_serials', (select coalesce(jsonb_agg(serial), '[]') from bottles
                        where site_id = v_me.site_id and status = 'depot' and is_full),
      'equipment', (select coalesce(jsonb_agg(to_jsonb(e) order by e.kind, e.name), '[]')
                      from equipment e where e.site_id = v_me.site_id),
      'restocks', (select coalesce(jsonb_agg(jsonb_build_object(
                      'ref', r.ref, 'from', fs.name, 'driver', r.driver_name, 'format', r.format,
                      'expected', (select jsonb_agg(serial) from restock_items i where i.restock_id = r.id))), '[]')
                    from restocks r left join sites fs on fs.id = r.from_site
                   where r.to_site = v_me.site_id and r.status = 'en_route'));
  elsif v_me.role = 'livreur' then
    v_res := v_res || jsonb_build_object('courses', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'ref', o.ref, 'status', o.status, 'format', o.format, 'slot', o.slot, 'payment', o.payment,
        'amount', o.amount, 'client', c.full_name, 'phone', c.phone,
        'client_since', c.created_at,
        'client_orders', (select count(*) from orders x where x.customer_id = c.id),
        'area', coalesce(a.area, o.address_text), 'landmark', coalesce(a.landmark, o.landmark),
        'note', c.notes, 'bottle', o.bottle_serial,
        'kind', o.kind, 'mode', o.mode, 'item_code', o.item_code, 'item_name', o.item_name,
        'item_qty', o.item_qty) order by o.slot nulls last, o.created_at), '[]')
      from orders o join customers c on c.id = o.customer_id
      left join addresses a on a.id = o.address_id
      where o.driver_id = v_me.id and o.mode = 'livraison' and o.status in ('affectee', 'preparee', 'en_route')));
  elsif v_me.role = 'client' then
    v_res := v_res || jsonb_build_object(
      'orders', (select coalesce(jsonb_agg(to_jsonb(o) order by o.created_at desc), '[]')
                   from orders o where o.customer_id = current_customer_id()),
      'bottle', (select to_jsonb(b) from bottles b where b.customer_id = current_customer_id()
                  order by updated_at desc limit 1));
  end if;
  return v_res;
end $$;

-- Ces fonctions exigent un utilisateur connecté
revoke execute on function public.vendor_record_sale(jsonb) from public, anon;
revoke execute on function public.vendor_receive_restock(jsonb) from public, anon;
revoke execute on function public.vendor_hand_over(text) from public, anon;
revoke execute on function public.app_sync(text, text, jsonb) from public, anon;
revoke execute on function public.device_heartbeat(boolean, integer, text, text) from public, anon;
revoke execute on function public.my_workspace() from public, anon;
revoke execute on function public.stock_add(uuid, bottle_format, integer, integer) from public, anon, authenticated;
revoke execute on function public.upsert_customer(text, text) from public, anon, authenticated;
grant execute on function public.vendor_record_sale(jsonb) to authenticated;
grant execute on function public.vendor_receive_restock(jsonb) to authenticated;
grant execute on function public.vendor_hand_over(text) to authenticated;
grant execute on function public.app_sync(text, text, jsonb) to authenticated;
grant execute on function public.device_heartbeat(boolean, integer, text, text) to authenticated;
grant execute on function public.my_workspace() to authenticated;
