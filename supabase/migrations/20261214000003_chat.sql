-- =====================================================================
-- blue energy · discussion dans l'application (client ↔ service client, client ↔ livreur)
-- Fils : 'support:<customer_id>' et 'order:<order_id>' (table messages).
-- L'application passe par chat_messages / chat_send avec une clé lisible :
--   'support'  ou  'order:<référence de la commande>'
-- =====================================================================

alter table public.messages add column if not exists client_id text;
create unique index if not exists messages_sender_client_id_uq
  on public.messages (sender_id, client_id) where client_id is not null;

-- Un utilisateur ne peut écrire que dans un fil auquel il participe
-- (avant : n'importe quel fil, du moment que sender_id était le sien).
drop policy if exists thread_write on public.messages;
create policy thread_write on public.messages for insert to authenticated
  with check (
    sender_id = public.current_profile_id()
    and (thread = 'support:' || coalesce(public.current_customer_id()::text, '-')
         or exists (select 1 from public.orders o
                    where thread = 'order:' || o.id::text
                      and (o.customer_id = public.current_customer_id()
                           or o.driver_id = public.current_profile_id()))));

-- Clé lisible → fil réel, avec contrôle de participation
create or replace function public.chat_thread(p_key text)
returns text language plpgsql stable security definer set search_path = public as $$
declare v_order orders;
begin
  if auth.uid() is null or public.current_profile_id() is null then
    raise exception 'Connexion requise' using errcode = '42501';
  end if;
  if p_key = 'support' then
    if public.current_customer_id() is null then
      raise exception 'Réservé aux clients' using errcode = '42501';
    end if;
    return 'support:' || public.current_customer_id();
  elsif p_key like 'order:%' then
    select * into v_order from orders where ref = substring(p_key from 7);
    if v_order.id is null
       or not coalesce(v_order.customer_id = public.current_customer_id()
                       or v_order.driver_id = public.current_profile_id(), false) then
      raise exception 'Discussion introuvable' using errcode = '42501';
    end if;
    return 'order:' || v_order.id;
  end if;
  raise exception 'Discussion inconnue' using errcode = '22023';
end $$;

-- Les 200 derniers messages du fil, du plus ancien au plus récent
create or replace function public.chat_messages(p_key text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_thread text := public.chat_thread(p_key);
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', m.id, 'body', m.body, 'author', m.sender_label,
             'mine', m.sender_id is not distinct from public.current_profile_id(),
             'created_at', m.created_at) order by m.created_at, m.id)
      from (select * from messages where thread = v_thread
             order by created_at desc, id desc limit 200) m), '[]'::jsonb);
end $$;

-- Envoie un message. client_id (fourni par le téléphone) évite le doublon si l'envoi est répété.
create or replace function public.chat_send(p_key text, p_body text, p_client_id text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_thread text := public.chat_thread(p_key);
  v_body text := btrim(coalesce(p_body, ''));
  v_label text;
begin
  if char_length(v_body) < 1 or char_length(v_body) > 1000 then
    raise exception 'Message vide ou trop long' using errcode = '22023';
  end if;
  select full_name into v_label from profiles where id = public.current_profile_id();
  insert into messages (thread, sender_id, sender_label, body, client_id)
  values (v_thread, public.current_profile_id(), coalesce(v_label, 'blue energy'), v_body,
          nullif(btrim(coalesce(p_client_id, '')), ''))
  on conflict (sender_id, client_id) where client_id is not null do nothing;
  return jsonb_build_object('ok', true);
end $$;

revoke all on function public.chat_thread(text) from public, anon;
revoke all on function public.chat_messages(text) from public, anon;
revoke all on function public.chat_send(text, text, text) from public, anon;
grant execute on function public.chat_thread(text) to authenticated;
grant execute on function public.chat_messages(text) to authenticated;
grant execute on function public.chat_send(text, text, text) to authenticated;
