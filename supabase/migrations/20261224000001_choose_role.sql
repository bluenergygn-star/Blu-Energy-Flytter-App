-- =====================================================================
-- blue energy · choix du rôle, avec confirmation par l'administrateur
-- Migration additive : à jouer après 20261222000001_email_login_customer_link.sql.
--
--  * Un client s'inscrit seul, comme avant (code email puis création du compte).
--  * Un livreur ou un vendeur choisit son rôle à l'inscription : cela crée une
--    DEMANDE. Aucun accès aux données des clients tant qu'un administrateur ne
--    l'a pas confirmée depuis le dashboard.
--  * Un livreur ou vendeur confirmé choisit à chaque connexion son espace :
--    le sien ou l'espace client.
-- Peut être rejouée sans risque.
-- =====================================================================

-- Rôle de terrain accordé par l'administrateur, gardé quand la personne passe en « client »
alter table public.profiles add column if not exists field_role public.user_role;
update public.profiles set field_role = role
 where field_role is null and role in ('livreur', 'vendeur');

-- Tout changement fait par l'administrateur (ou le dashboard) accorde ou retire ce droit
create or replace function public.profiles_keep_field_role() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(current_setting('blue.choosing_role', true), '') <> '1' then
    new.field_role := case when new.role in ('livreur', 'vendeur') then new.role end;
  end if;
  return new;
end $$;

drop trigger if exists on_profile_field_role on public.profiles;
create trigger on_profile_field_role before insert or update of role on public.profiles
  for each row execute function public.profiles_keep_field_role();

-- ---------------------------------------------------------------------
-- Demandes « je suis livreur / vendeur »
-- ---------------------------------------------------------------------
create table if not exists public.role_requests (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users(id) on delete cascade,
  email text,
  full_name text not null,
  phone text not null,
  role public.user_role not null check (role in ('livreur', 'vendeur')),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  decided_at timestamptz
);
create unique index if not exists role_requests_one_pending
  on public.role_requests (auth_user_id) where status = 'pending';

alter table public.role_requests enable row level security;
drop policy if exists admin_read on public.role_requests;
create policy admin_read on public.role_requests for select to authenticated
  using (public.is_admin());
grant select on public.role_requests to authenticated;

-- Liste pour le dashboard
create or replace view public.v_role_requests with (security_invoker = true) as
  select id, full_name, email, phone, role, status, created_at, decided_at
    from public.role_requests
   order by (status = 'pending') desc, created_at desc;
grant select on public.v_role_requests to authenticated;

-- L'application envoie la demande
create or replace function public.request_staff_role(p_full_name text, p_phone text, p_role text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_name text := btrim(coalesce(p_full_name, ''));
  v_phone text := public.normalize_phone(p_phone);
begin
  if auth.uid() is null then
    return jsonb_build_object('ok', false, 'code', 'signed_out', 'message', 'Reconnectez-vous');
  end if;
  if p_role is null or p_role not in ('livreur', 'vendeur') then
    return jsonb_build_object('ok', false, 'code', 'bad_role', 'message', 'Rôle inconnu');
  end if;
  if length(v_name) < 2 or v_phone is null then
    return jsonb_build_object('ok', false, 'code', 'bad_input', 'message', 'Nom ou numéro invalide');
  end if;
  if exists (select 1 from profiles where auth_user_id = auth.uid()) then
    return jsonb_build_object('ok', false, 'code', 'account_exists',
      'message', 'Ce compte existe déjà. Contactez blue energy pour changer de rôle.');
  end if;
  if exists (select 1 from profiles where phone = v_phone) then
    return jsonb_build_object('ok', false, 'code', 'phone_known',
      'message', 'Ce numéro est déjà utilisé. Contactez blue energy.');
  end if;

  insert into role_requests (auth_user_id, email, full_name, phone, role)
  values (auth.uid(), (select email from auth.users where id = auth.uid()),
          v_name, v_phone, p_role::user_role)
  on conflict (auth_user_id) where status = 'pending'
  do update set full_name = excluded.full_name, phone = excluded.phone,
                role = excluded.role, created_at = now();
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.my_role_request()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('role', role, 'status', status)
    from role_requests where auth_user_id = auth.uid()
   order by created_at desc limit 1
$$;

-- ---------------------------------------------------------------------
-- Décision de l'administrateur (dashboard, ou SQL Editor)
-- ---------------------------------------------------------------------
create or replace function public.approve_role_request(p_id uuid, p_site_code text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_req role_requests; v_site uuid; v_profile uuid;
begin
  -- Sans utilisateur connecté : SQL Editor ou clé de service (anon n'a pas le droit d'exécuter)
  if auth.uid() is not null and not public.is_admin() then
    return jsonb_build_object('ok', false, 'message', 'Réservé à l''administrateur');
  end if;
  select * into v_req from role_requests where id = p_id and status = 'pending' for update;
  if v_req.id is null then
    return jsonb_build_object('ok', false, 'message', 'Demande introuvable ou déjà traitée');
  end if;
  if v_req.role = 'vendeur' then
    select id into v_site from sites where code = p_site_code;
    if v_site is null then
      return jsonb_build_object('ok', false, 'message', 'Indiquez le code du point de vente');
    end if;
  end if;

  select id into v_profile from profiles
   where auth_user_id = v_req.auth_user_id
      or (auth_user_id is null and lower(email) = lower(v_req.email))
   limit 1;
  if v_profile is null then
    insert into profiles (auth_user_id, full_name, phone, email, role, site_id)
    values (v_req.auth_user_id, v_req.full_name, v_req.phone, v_req.email, v_req.role, v_site);
  else
    update profiles set auth_user_id = v_req.auth_user_id, role = v_req.role,
           site_id = coalesce(v_site, site_id), phone = coalesce(phone, v_req.phone), active = true
     where id = v_profile;
  end if;
  update role_requests set status = 'approved', decided_at = now() where id = p_id;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.reject_role_request(p_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    return jsonb_build_object('ok', false, 'message', 'Réservé à l''administrateur');
  end if;
  update role_requests set status = 'rejected', decided_at = now()
   where id = p_id and status = 'pending';
  return jsonb_build_object('ok', found);
end $$;

-- ---------------------------------------------------------------------
-- Un livreur ou vendeur confirmé choisit son espace à la connexion
-- ---------------------------------------------------------------------
create or replace function public.choose_role(p_role text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_me profiles;
begin
  select * into v_me from profiles where auth_user_id = auth.uid() and active;
  if v_me.id is null or v_me.field_role is null then
    return jsonb_build_object('ok', false, 'message', 'Ce compte ne peut pas changer d''espace');
  end if;
  -- Seulement « client » ou le rôle confirmé par l'administrateur
  if p_role is null or p_role not in ('client', v_me.field_role::text) then
    return jsonb_build_object('ok', false, 'message', 'Rôle non autorisé pour ce compte');
  end if;

  perform set_config('blue.choosing_role', '1', true);
  update profiles set role = p_role::user_role where id = v_me.id;
  perform set_config('blue.choosing_role', '', true);

  if p_role = 'client' and v_me.phone is not null then
    insert into customers (phone, full_name, profile_id)
    values (v_me.phone, v_me.full_name, v_me.id)
    on conflict (phone) do update set profile_id = excluded.profile_id
      where public.customers.profile_id is null;
  end if;
  return jsonb_build_object('ok', true);
end $$;

revoke execute on function public.request_staff_role(text, text, text) from public, anon;
revoke execute on function public.my_role_request() from public, anon;
revoke execute on function public.approve_role_request(uuid, text) from public, anon;
revoke execute on function public.reject_role_request(uuid) from public, anon;
revoke execute on function public.choose_role(text) from public, anon;
grant execute on function public.request_staff_role(text, text, text) to authenticated;
grant execute on function public.my_role_request() to authenticated;
grant execute on function public.approve_role_request(uuid, text) to authenticated, service_role;
grant execute on function public.reject_role_request(uuid) to authenticated, service_role;
grant execute on function public.choose_role(text) to authenticated;
