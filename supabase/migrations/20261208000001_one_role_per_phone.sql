-- =====================================================================
-- blue energy · un numéro de téléphone = une seule catégorie
-- Migration additive : à jouer après 20261207000002_confirm_delivery.sql.
--
-- Un numéro ne peut être que client, livreur OU vendeur (ou personnel du dashboard).
--  * les numéros sont enregistrés sous une seule forme (224XXXXXXXXX), sinon
--    « 622 45 00 00 » et « +224622450000 » passeraient pour deux numéros ;
--  * créer un second compte sur un numéro déjà pris est refusé, avec un message clair ;
--  * quand un compte change de catégorie, sa fiche client est détachée ;
--  * seuls les comptes de catégorie client agissent comme clients (current_customer_id).
-- Le choix de la catégorie ne vient jamais du téléphone : c'est le profil côté serveur.
-- =====================================================================

-- Un numéro sans doublon, quelle que soit la façon dont il est saisi
create or replace function public.profiles_guard_phone() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_other profiles;
begin
  new.phone := public.normalize_phone(new.phone);
  if new.phone is not null then
    select * into v_other from profiles where phone = new.phone and id is distinct from new.id limit 1;
    if found then
      raise exception 'Le numéro % est déjà utilisé par un compte % (%). Un numéro ne peut avoir qu''une seule catégorie : client, livreur ou vendeur.',
        new.phone, v_other.role, v_other.full_name using errcode = '23505';
    end if;
  end if;
  return new;
end $$;

drop trigger if exists on_profile_phone_guard on public.profiles;
create trigger on_profile_phone_guard before insert or update of phone on public.profiles
  for each row execute function public.profiles_guard_phone();

-- Un compte qui n'est plus « client » n'agit plus sur la fiche client qui lui était liée
create or replace function public.profiles_detach_customer() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.role is distinct from old.role and new.role <> 'client' then
    update customers set profile_id = null where profile_id = new.id;
  end if;
  return new;
end $$;

drop trigger if exists on_profile_role_change on public.profiles;
create trigger on_profile_role_change after update of role on public.profiles
  for each row execute function public.profiles_detach_customer();

-- Les fiches clients portent aussi le numéro normalisé
create or replace function public.customers_normalize_phone() returns trigger
language plpgsql as $$
begin
  new.phone := coalesce(public.normalize_phone(new.phone), new.phone);
  return new;
end $$;

drop trigger if exists on_customer_phone_normalize on public.customers;
create trigger on_customer_phone_normalize before insert or update of phone on public.customers
  for each row execute function public.customers_normalize_phone();

-- Seul un compte de catégorie client est un « client » de l'application
create or replace function public.current_customer_id() returns uuid
language sql stable security definer set search_path = public as $$
  select c.id from public.customers c
  join public.profiles p on p.id = c.profile_id
  where p.auth_user_id = auth.uid() and p.role = 'client' and p.active
$$;

-- Numéros déjà enregistrés sous une autre forme : on les ramène à 224XXXXXXXXX
-- quand c'est possible. Les cas de doublon réel sont listés, jamais fusionnés tout seuls.
do $$
declare r record;
begin
  for r in select id, phone, public.normalize_phone(phone) as n from public.profiles
            where phone is not null and phone is distinct from public.normalize_phone(phone) loop
    if exists (select 1 from public.profiles where phone = r.n and id <> r.id) then
      raise notice 'Numéro en double à régler à la main : % (profil %) existe déjà sous la forme %', r.phone, r.id, r.n;
    else
      update public.profiles set phone = r.n where id = r.id;
    end if;
  end loop;
end $$;

-- Contrôle pour le dashboard : numéros dont la fiche client est liée à un compte d'une autre catégorie.
-- Résultat attendu : aucune ligne.
create or replace view public.v_phone_conflicts with (security_invoker = true) as
select p.phone, p.full_name, p.role as profile_role, c.id as customer_id, c.full_name as customer_name
  from public.profiles p
  join public.customers c on c.profile_id = p.id
 where p.role <> 'client';
grant select on public.v_phone_conflicts to authenticated;
