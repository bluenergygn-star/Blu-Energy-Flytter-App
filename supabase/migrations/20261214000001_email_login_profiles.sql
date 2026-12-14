-- =====================================================================
-- Connexion par email : un email inconnu n'ouvre aucun espace
-- ---------------------------------------------------------------------
-- Avant : un utilisateur Auth créé par email seul (sans profil correspondant)
-- recevait un profil « client » sans numéro de téléphone.
-- Désormais : un email sans profil n'est relié à rien. L'application affiche
-- « Cette adresse n'a pas d'espace dans l'application » et le compte reste sans rôle.
-- Chaque compte garde son numéro (livraisons, fiche client) ET une adresse email,
-- ajoutés par blue energy avant la première connexion.
-- Le chemin par numéro (ancien SMS) est inchangé.
-- =====================================================================
create or replace function public.handle_auth_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_profile uuid;
  v_phone text := nullif(regexp_replace(coalesce(new.phone, ''), '[^0-9]', '', 'g'), '');
begin
  if v_phone is not null and length(v_phone) = 9 then
    v_phone := '224' || v_phone;
  end if;

  select id into v_profile from public.profiles
   where auth_user_id is null
     and ((v_phone is not null and phone = v_phone)
       or (new.email is not null and lower(email) = lower(new.email)))
   limit 1;

  if v_profile is not null then
    update public.profiles set auth_user_id = new.id where id = v_profile;
  elsif v_phone is not null
        and not exists (select 1 from public.profiles where auth_user_id = new.id)
        and not exists (select 1 from public.profiles where phone = v_phone) then
    -- Ancien chemin SMS : numéro inconnu = nouveau client. Jamais pour un email seul.
    insert into public.profiles (auth_user_id, full_name, phone, email, role)
    values (new.id,
            coalesce(new.raw_user_meta_data->>'full_name', 'Client'),
            v_phone, new.email, 'client')
    on conflict do nothing
    returning id into v_profile;
  end if;
  if v_profile is null then
    return new;  -- email sans profil, ou numéro / email déjà pris : rien à relier
  end if;

  -- Fiche client unique par numéro (elle peut déjà exister : WhatsApp, appel)
  if v_phone is not null and (select role from public.profiles where id = v_profile) = 'client' then
    insert into public.customers (phone, full_name, profile_id)
    values (v_phone, (select full_name from public.profiles where id = v_profile), v_profile)
    on conflict (phone) do update set profile_id = excluded.profile_id
      where public.customers.profile_id is null;
  end if;
  return new;
end $$;

-- Comptes de l'application (client, livreur, vendeur) auxquels il manque l'email ou le numéro :
-- cette vue doit être vide avant le passage à la connexion par email.
create or replace view public.v_accounts_missing_contact with (security_invoker = true) as
  select id, full_name, role, phone, email,
         (email is null or btrim(email) = '') as missing_email,
         (phone is null or length(regexp_replace(phone, '[^0-9]', '', 'g')) < 9) as missing_phone
    from public.profiles
   where role in ('client', 'livreur', 'vendeur')
     and ((email is null or btrim(email) = '')
       or (phone is null or length(regexp_replace(phone, '[^0-9]', '', 'g')) < 9));

grant select on public.v_accounts_missing_contact to authenticated;
