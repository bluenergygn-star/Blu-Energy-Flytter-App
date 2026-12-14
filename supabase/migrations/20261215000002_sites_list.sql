-- =====================================================================
-- blue energy · liste complète des points de vente pour l'application
-- public_sites() renvoie aussi le nom, le type, l'adresse et la position,
-- pour que les points ajoutés ou modifiés au dashboard apparaissent dans l'application.
-- Peut être rejouée sans risque.
-- =====================================================================
create or replace function public.public_sites() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'code', s.code, 'name', s.name, 'kind', s.kind, 'address', s.address,
           'lat', s.lat, 'lng', s.lng,
           'opens', to_char(s.open_time, 'HH24:MI'), 'closes', to_char(s.close_time, 'HH24:MI'),
           'is_open', s.is_open, 'open_now', site_open_now(s),
           'full_6', st.full_6, 'full_12', st.full_12) order by s.name), '[]'::jsonb)
    from sites s left join site_stock st on st.site_id = s.id
$$;

revoke execute on function public.public_sites() from public;
grant execute on function public.public_sites() to anon, authenticated;
