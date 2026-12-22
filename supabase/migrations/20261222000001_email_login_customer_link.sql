-- =====================================================================
-- Connexion par email : rattacher la fiche client au profil
-- ---------------------------------------------------------------------
-- Avec l'email, auth.users.phone est vide : la fiche client n'était pas liée
-- et le paiement en ligne répondait « Commande introuvable ».
-- Le numéro vient désormais du profil.
-- Peut être rejouée sans risque.
-- =====================================================================
create or replace function public.handle_auth_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_profile uuid;
  v_phone text := nullif(regexp_replace(coalesce(new.phone, ''), '[^0-9]', '', 'g'), '');
  v_profile_phone text;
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
  select phone into v_profile_phone from public.profiles where id = v_profile;
  if v_profile_phone is not null and (select role from public.profiles where id = v_profile) = 'client' then
    insert into public.customers (phone, full_name, profile_id)
    values (v_profile_phone, (select full_name from public.profiles where id = v_profile), v_profile)
    on conflict (phone) do update set profile_id = excluded.profile_id
      where public.customers.profile_id is null;
  end if;
  return new;
end $$;
