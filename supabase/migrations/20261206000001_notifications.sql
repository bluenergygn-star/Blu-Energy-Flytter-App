-- =====================================================================
-- blue energy · notifications (client, livreur, vendeur)
--
-- Chaque événement du back-office crée une ligne dans `notifications`
-- pour la personne concernée. L'application la récupère (my_notifications),
-- l'affiche en bannière / notification du téléphone et la marque lue.
--
-- Règle : on ne prévient jamais quelqu'un de sa propre action (l'application
-- l'affiche déjà elle-même), sauf demande explicite (p_self).
-- Ajoute aussi l'annulation de commande par le client (statut 'annulee').
-- =====================================================================

-- Annulation d'une commande (client ou dispatch)
alter type public.order_status add value if not exists 'annulee';

-- ---------------------------------------------------------------------
-- Table
-- `kind` reprend les noms de l'application : orderConfirmed, orderAssigned,
-- orderPrepared, orderOnTheWay, orderDelivered, orderClosed, orderCancelled,
-- orderFailed, courseAssigned, courseCancelled, saleRejected, lowStock,
-- restockOnTheWay, restockReceived, stockGap, message, info…
-- ---------------------------------------------------------------------
create table if not exists public.notifications (
  id bigint generated always as identity primary key,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null,
  title text not null,
  body text,
  ref text,                        -- commande, course, bon de réassort…
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists notifications_profile_idx
  on public.notifications (profile_id, created_at desc);

alter table public.notifications enable row level security;

drop policy if exists staff_read on public.notifications;
drop policy if exists self_read on public.notifications;
drop policy if exists self_update on public.notifications;
create policy staff_read on public.notifications for select to authenticated
  using (public.is_staff());
create policy self_read on public.notifications for select to authenticated
  using (profile_id = public.current_profile_id());
create policy self_update on public.notifications for update to authenticated
  using (profile_id = public.current_profile_id())
  with check (profile_id = public.current_profile_id());

-- Écriture : uniquement par les fonctions ci-dessous. L'utilisateur ne peut que marquer « lu ».
revoke all on public.notifications from anon;
revoke insert, update, delete on public.notifications from authenticated;
grant select on public.notifications to authenticated;
grant update (read_at) on public.notifications to authenticated;

do $$
begin
  if not exists (select 1 from pg_publication_tables
                  where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'notifications') then
    alter publication supabase_realtime add table public.notifications;
  end if;
end $$;

-- ---------------------------------------------------------------------
-- Outils d'envoi
-- ---------------------------------------------------------------------
create or replace function public.notify_profile(
  p_profile uuid, p_kind text, p_title text, p_body text default null,
  p_ref text default null, p_self boolean default false)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_profile is null then return; end if;
  -- l'auteur de l'action la voit déjà dans l'application
  if not p_self and p_profile is not distinct from public.current_profile_id() then return; end if;
  insert into notifications (profile_id, kind, title, body, ref)
  values (p_profile, p_kind, p_title, p_body, p_ref);
end $$;

create or replace function public.notify_site_vendors(
  p_site uuid, p_kind text, p_title text, p_body text default null, p_ref text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v uuid;
begin
  for v in select id from profiles where role = 'vendeur' and active and site_id = p_site loop
    perform public.notify_profile(v, p_kind, p_title, p_body, p_ref);
  end loop;
end $$;

create or replace function public.format_label(f bottle_format) returns text
language sql immutable as $$ select case f when 'kg6' then '6 kg' else '12 kg' end $$;

-- « Livraison de gaz », « Achat de gaz », « Livraison de matériel », « Achat de matériel »
create or replace function public.order_type_label(p_kind text, p_mode text) returns text
language sql immutable as $$
  select case when p_mode = 'achat' then 'Achat' else 'Livraison' end
         || ' de ' || case when p_kind = 'materiel' then 'matériel' else 'gaz' end
$$;

-- Ce qui est commandé : « Recharge 12 kg », « Gaz 6 kg », « Détendeur × 2 »
create or replace function public.order_what(p_kind text, p_mode text, p_format bottle_format,
                                             p_item_name text, p_qty integer) returns text
language sql immutable as $$
  select case when p_kind = 'materiel'
              then coalesce(p_item_name, 'Matériel') || case when coalesce(p_qty, 1) > 1 then ' × ' || p_qty else '' end
              else case when p_mode = 'achat' then 'Gaz ' else 'Recharge ' end || format_label(p_format) end
$$;

revoke execute on function public.notify_profile(uuid, text, text, text, text, boolean) from public, anon, authenticated;
revoke execute on function public.notify_site_vendors(uuid, text, text, text, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- Commandes : client (statuts) et livreur (course affectée, retirée, annulée)
-- ---------------------------------------------------------------------
create or replace function public.notify_order_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_client uuid;
  v_status text := new.status::text;
  v_driver_name text;
  v_who text;
  v_area text;
  v_open text[] := array['affectee', 'preparee', 'en_route'];
  v_what text := order_what(new.kind, new.mode, new.format, new.item_name, new.item_qty);
begin
  select profile_id into v_client from customers where id = new.customer_id;

  if tg_op = 'INSERT' then
    -- commande prise par WhatsApp ou téléphone : le client de l'app est prévenu
    if new.kind = 'gaz' and new.mode = 'livraison' then
      perform notify_profile(v_client, 'orderConfirmed', 'Commande confirmée',
        'Votre commande ' || new.ref || ' (' || format_label(new.format) || ') est bien reçue. Un livreur va vous être affecté.',
        new.ref);
    else
      perform notify_profile(v_client, 'orderConfirmed', 'Commande confirmée',
        order_type_label(new.kind, new.mode) || ' ' || new.ref || ' (' || v_what || ') bien reçue. '
        || case when new.mode = 'achat' then 'Nous vous prévenons dès qu''elle est prête à retirer.'
                else 'Un livreur va vous être affecté.' end,
        new.ref);
    end if;
    return new;
  end if;

  -- Livreur : course affectée ou retirée
  if new.driver_id is distinct from old.driver_id then
    if new.driver_id is not null and v_status = any (v_open) then
      select coalesce(c.full_name, 'Client') into v_who from customers c where c.id = new.customer_id;
      select coalesce(a.area, new.address_text, 'adresse à confirmer') into v_area
        from (select 1) x left join addresses a on a.id = new.address_id;
      perform notify_profile(new.driver_id, 'courseAssigned', 'Nouvelle course',
        new.ref || ' · ' || v_who || ' (' || v_area || ')' || coalesce(', créneau ' || new.slot, '')
        || case when new.kind = 'materiel' then ' · ' || order_type_label(new.kind, new.mode) || ' : ' || v_what else '' end,
        new.ref);
    end if;
    if old.driver_id is not null and old.status::text = any (v_open) then
      perform notify_profile(old.driver_id, 'courseCancelled', 'Course retirée',
        new.ref || ' a été réaffectée par le dispatch.', new.ref);
    end if;
  end if;

  if new.status is distinct from old.status then
    select full_name into v_driver_name from profiles where id = new.driver_id;

    if v_status = 'affectee' then
      perform notify_profile(v_client, 'orderAssigned', 'Livreur affecté',
        coalesce(v_driver_name, 'Un livreur') || ' va préparer votre commande ' || new.ref || '.', new.ref);
    elsif v_status = 'preparee' and new.mode = 'achat' then
      perform notify_profile(v_client, 'orderPrepared', 'Commande prête à retirer',
        v_what || ' vous attend au point de vente. Présentez le numéro ' || new.ref || '.', new.ref);
    elsif v_status = 'preparee' and new.kind = 'materiel' then
      perform notify_profile(v_client, 'orderPrepared', 'Matériel préparé',
        v_what || ' est prêt à partir.', new.ref);
    elsif v_status = 'preparee' then
      perform notify_profile(v_client, 'orderPrepared', 'Bouteille préparée',
        'Votre ' || format_label(new.format) || coalesce(' (' || new.bottle_serial || ')', '') || ' est prête à partir.', new.ref);
    elsif v_status = 'en_route' then
      perform notify_profile(v_client, 'orderOnTheWay', 'Votre livreur est en route',
        coalesce(v_driver_name, 'Le livreur') || ' est en chemin avec votre commande ' || new.ref || '.', new.ref);
    elsif v_status = 'livree' then
      perform notify_profile(v_client, 'orderDelivered', 'Livraison effectuée',
        'Bouteille pesée : ' || coalesce(replace(new.weighed_kg::text, '.', ','), '?') || ' kg. Scannez la collerette pour confirmer.', new.ref);
    elsif v_status = 'cloturee' and new.mode = 'achat' then
      perform notify_profile(v_client, 'orderClosed', 'Merci !',
        v_what || ' remis. Votre reçu vous est envoyé par WhatsApp.', new.ref);
    elsif v_status = 'cloturee' and new.kind = 'materiel' then
      perform notify_profile(v_client, 'orderClosed', 'Matériel livré',
        v_what || ' livré. Votre reçu vous est envoyé par WhatsApp.', new.ref);
    elsif v_status = 'cloturee' then
      perform notify_profile(v_client, 'orderClosed', 'Merci !',
        'Livraison de ' || new.ref || ' confirmée. Votre reçu vous est envoyé par WhatsApp.', new.ref);
    elsif v_status = 'echec' then
      perform notify_profile(v_client, 'orderFailed', 'Livraison non aboutie',
        coalesce(new.failure_reason || '. ', '') || 'Le dispatch vous rappelle pour reprogrammer.', new.ref);
    elsif v_status = 'annulee' then
      perform notify_profile(v_client, 'orderCancelled', 'Commande annulée',
        'Votre commande ' || new.ref || ' est annulée. Aucun paiement n''est demandé.', new.ref);
      if new.driver_id is not distinct from old.driver_id then
        perform notify_profile(new.driver_id, 'courseCancelled', 'Course annulée',
          new.ref || ' : le client a annulé sa commande. Elle est retirée de votre liste.', new.ref);
      end if;
    end if;
  end if;
  return new;
end $$;

drop trigger if exists on_order_notify on public.orders;
create trigger on_order_notify after insert or update of status, driver_id on public.orders
  for each row execute function public.notify_order_change();

-- ---------------------------------------------------------------------
-- Vendeur : vente refusée après coup, réassort, demande, stock bas, écart
-- ---------------------------------------------------------------------
create or replace function public.notify_sale_change() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.status = 'acceptee' and new.status = 'refusee' then
    perform notify_profile(new.vendor_id, 'saleRejected', 'Vente refusée par le dashboard',
      new.bottle_serial || coalesce(' : ' || new.reject_reason, ''), new.bottle_serial);
  end if;
  return new;
end $$;

drop trigger if exists on_sale_notify on public.vendor_sales;
create trigger on_sale_notify after update of status on public.vendor_sales
  for each row execute function public.notify_sale_change();

create or replace function public.notify_restock_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_from text;
begin
  if tg_op = 'INSERT' then
    select name into v_from from sites where id = new.from_site;
    perform notify_site_vendors(new.to_site, 'restockOnTheWay', 'Réassort en route',
      new.ref || ' · bouteilles ' || format_label(new.format) || coalesce(' depuis ' || v_from, '')
        || coalesce(' avec ' || new.driver_name, '') || '. Scannez-les à l''arrivée.', new.ref);
  elsif new.status is distinct from old.status and new.status in ('recu', 'incomplet') then
    perform notify_site_vendors(new.to_site, 'restockReceived',
      case new.status when 'recu' then 'Réassort réceptionné' else 'Réassort incomplet' end,
      new.ref || ' enregistré dans le stock du point de vente.', new.ref);
  end if;
  return new;
end $$;

drop trigger if exists on_restock_notify on public.restocks;
create trigger on_restock_notify after insert or update of status on public.restocks
  for each row execute function public.notify_restock_change();

create or replace function public.notify_restock_request_change() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status is distinct from old.status then
    if new.status = 'planifiee' then
      perform notify_site_vendors(new.site_id, 'restockRequested', 'Réassort planifié',
        'Votre demande de ' || new.quantity || ' bouteilles ' || format_label(new.format) || ' est planifiée.');
    elsif new.status = 'livree' then
      perform notify_site_vendors(new.site_id, 'restockOnTheWay', 'Réassort livré',
        'Votre demande de ' || new.quantity || ' bouteilles ' || format_label(new.format) || ' est livrée.');
    elsif new.status = 'annulee' then
      perform notify_site_vendors(new.site_id, 'info', 'Demande de réassort annulée',
        'Votre demande de ' || new.quantity || ' bouteilles ' || format_label(new.format) || ' a été annulée. Contactez le dispatch.');
    end if;
  end if;
  return new;
end $$;

drop trigger if exists on_restock_request_notify on public.restock_requests;
create trigger on_restock_request_notify after update of status on public.restock_requests
  for each row execute function public.notify_restock_request_change();

-- Stock qui passe sous le seuil d'alerte du site
create or replace function public.notify_stock_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_site sites;
begin
  select * into v_site from sites where id = new.site_id;
  if old.full_6 >= v_site.threshold_6 and new.full_6 < v_site.threshold_6 then
    perform notify_site_vendors(new.site_id, 'lowStock', 'Stock bas · 6 kg',
      new.full_6 || ' pleine(s) restante(s), seuil ' || v_site.threshold_6 || '. Demandez un réassort.');
  end if;
  if old.full_12 >= v_site.threshold_12 and new.full_12 < v_site.threshold_12 then
    perform notify_site_vendors(new.site_id, 'lowStock', 'Stock bas · 12 kg',
      new.full_12 || ' pleine(s) restante(s), seuil ' || v_site.threshold_12 || '. Demandez un réassort.');
  end if;
  return new;
end $$;

drop trigger if exists on_stock_notify on public.site_stock;
create trigger on_stock_notify after update of full_6, full_12 on public.site_stock
  for each row execute function public.notify_stock_change();

-- Écart entre le stock compté par le vendeur et celui du back-office (le vendeur l'ignore : p_self)
create or replace function public.notify_closure_gap() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(new.stock_gap, 0) > 0 and new.stock_gap is distinct from old.stock_gap then
    perform notify_profile(new.vendor_id, 'stockGap', 'Écart de stock constaté',
      'La clôture montre ' || new.stock_gap || ' bouteille(s) de différence avec le dépôt. Recomptez avant la prochaine clôture.',
      null, true);
  end if;
  return new;
end $$;

drop trigger if exists on_closure_gap_notify on public.day_closures;
create trigger on_closure_gap_notify after update of stock_gap on public.day_closures
  for each row execute function public.notify_closure_gap();

-- ---------------------------------------------------------------------
-- Réclamations (client, point de vente) et messages
-- ---------------------------------------------------------------------
create or replace function public.notify_complaint_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_client uuid;
begin
  if new.status is distinct from old.status and new.status in ('en_cours', 'resolu') then
    select profile_id into v_client from customers where id = new.customer_id;
    perform notify_profile(v_client, 'info',
      case new.status when 'en_cours' then 'Signalement pris en charge' else 'Signalement résolu' end,
      case new.status when 'en_cours' then 'Un conseiller s''occupe de votre signalement.'
                      else 'Votre signalement est résolu. Merci de votre patience.' end,
      (select ref from orders where id = new.order_id));
    if new.type = 'materiel' and new.site_id is not null then
      perform notify_site_vendors(new.site_id, 'equipmentReported',
        case new.status when 'en_cours' then 'Signalement matériel pris en charge' else 'Signalement matériel résolu' end,
        coalesce(left(new.description, 120), 'Matériel du point de vente'));
    end if;
  end if;
  return new;
end $$;

drop trigger if exists on_complaint_notify on public.complaints;
create trigger on_complaint_notify after update of status on public.complaints
  for each row execute function public.notify_complaint_change();

-- Messages : fil commande (client ↔ livreur) et fil support (client ↔ dispatch)
create or replace function public.notify_message() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_order orders; v_customer customers; v_title text;
begin
  v_title := 'Message de ' || coalesce(new.sender_label, 'blue energy');
  if new.thread ~ '^order:[0-9a-fA-F-]{36}$' then
    select * into v_order from orders where id = substring(new.thread from 7)::uuid;
    if v_order.id is not null then
      perform notify_profile((select profile_id from customers where id = v_order.customer_id),
        'message', v_title, left(new.body, 140), v_order.ref);
      perform notify_profile(v_order.driver_id, 'message', v_title, left(new.body, 140), v_order.ref);
    end if;
  elsif new.thread ~ '^support:[0-9a-fA-F-]{36}$' then
    select * into v_customer from customers where id = substring(new.thread from 9)::uuid;
    if v_customer.id is not null then
      perform notify_profile(v_customer.profile_id, 'message', v_title, left(new.body, 140));
    end if;
  end if;
  return new;
end $$;

drop trigger if exists on_message_notify on public.messages;
create trigger on_message_notify after insert on public.messages
  for each row execute function public.notify_message();

-- ---------------------------------------------------------------------
-- Fonctions appelées par l'application
-- ---------------------------------------------------------------------
-- Mes notifications (les plus récentes d'abord), éventuellement depuis un instant donné
create or replace function public.my_notifications(p_since timestamptz default null)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(n) order by n.created_at desc), '[]'::jsonb)
    from (select id, kind, title, body, ref, created_at, read_at
            from notifications
           where profile_id = public.current_profile_id()
             and (p_since is null or created_at > p_since)
           order by created_at desc
           limit 100) n
$$;

-- Marque comme lues les notifications données (toutes si p_ids est vide)
create or replace function public.mark_notifications_read(p_ids bigint[] default null)
returns integer language plpgsql security definer set search_path = public as $$
declare v_n integer;
begin
  update notifications set read_at = now()
   where profile_id = public.current_profile_id() and read_at is null
     and (p_ids is null or id = any (p_ids));
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Annulation d'une commande : possible tant que la bouteille n'est pas préparée
create or replace function public.cancel_order(p_ref text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_order orders;
begin
  if public.current_profile_id() is null then
    raise exception 'Compte inconnu ou désactivé' using errcode = '42501';
  end if;
  select * into v_order from orders
   where ref = p_ref and (customer_id = public.current_customer_id() or public.is_staff())
   for update;
  if not found then
    return jsonb_build_object('ok', false, 'message', 'Commande inconnue');
  end if;
  if v_order.status::text = 'annulee' then
    return jsonb_build_object('ok', true, 'duplicate', true);
  end if;
  if v_order.status::text not in ('recue', 'affectee') then
    return jsonb_build_object('ok', false,
      'message', 'Commande déjà en préparation : annulation impossible. Appelez le dispatch.');
  end if;
  update orders set status = 'annulee' where id = v_order.id;
  return jsonb_build_object('ok', true);
end $$;

revoke execute on function public.my_notifications(timestamptz) from public, anon;
revoke execute on function public.mark_notifications_read(bigint[]) from public, anon;
revoke execute on function public.cancel_order(text) from public, anon;
grant execute on function public.my_notifications(timestamptz) to authenticated;
grant execute on function public.mark_notifications_read(bigint[]) to authenticated;
grant execute on function public.cancel_order(text) to authenticated;
