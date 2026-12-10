-- Clients can update only their own display name from the mobile app.
create or replace function public.update_client_profile_name(p_full_name text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me profiles;
  v_name text := regexp_replace(trim(coalesce(p_full_name, '')), '\s+', ' ', 'g');
begin
  if auth.uid() is null then
    raise exception 'Connexion requise' using errcode = '42501';
  end if;
  if char_length(v_name) < 2 or char_length(v_name) > 80 then
    raise exception 'Le nom doit contenir entre 2 et 80 caractères' using errcode = '22023';
  end if;

  select * into v_me
    from profiles
   where auth_user_id = auth.uid() and active and role = 'client'
   for update;
  if v_me.id is null then
    raise exception 'Réservé aux comptes client actifs' using errcode = '42501';
  end if;

  update profiles set full_name = v_name where id = v_me.id;
  update customers set full_name = v_name where profile_id = v_me.id;

  return jsonb_build_object('ok', true, 'full_name', v_name);
end
$$;

revoke all on function public.update_client_profile_name(text) from public, anon;
grant execute on function public.update_client_profile_name(text) to authenticated;
