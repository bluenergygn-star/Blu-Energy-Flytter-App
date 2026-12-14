-- =====================================================================
-- blue energy · point GPS des livraisons, prix du matériel, photo des signalements
-- Peut être rejouée sans risque.
-- =====================================================================

-- Point GPS donné par le client à la commande ------------------------------
alter table public.orders add column if not exists lat double precision;
alter table public.orders add column if not exists lng double precision;

create or replace function public.set_order_location(p_client_ref text, p_lat double precision, p_lng double precision)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    return;
  end if;
  update orders set lat = p_lat, lng = p_lng
   where client_ref = p_client_ref and customer_id = current_customer_id();
end $$;

-- Points GPS des courses du livreur connecté (et d'aucun autre)
create or replace function public.driver_order_locations()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'ref', o.ref, 'lat', coalesce(o.lat, a.lat), 'lng', coalesce(o.lng, a.lng))), '[]'::jsonb)
    from orders o
    left join addresses a on a.id = o.address_id
   where o.driver_id = current_profile_id()
     and o.status in ('affectee', 'preparee', 'en_route')
     and coalesce(o.lat, a.lat) is not null
     and coalesce(o.lng, a.lng) is not null
$$;

-- Prix du matériel : celui que le serveur applique à une commande à livrer ----
create or replace function public.catalog_prices()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('code', code, 'price', price)), '[]'::jsonb)
    from (select code, min(unit_price) as price from equipment
           where kind = 'accessoire' and unit_price is not null group by code) x
$$;

revoke execute on function public.set_order_location(text, double precision, double precision) from public, anon;
revoke execute on function public.driver_order_locations() from public, anon;
grant execute on function public.set_order_location(text, double precision, double precision) to authenticated;
grant execute on function public.driver_order_locations() to authenticated;
grant execute on function public.catalog_prices() to anon, authenticated;

-- Photo jointe à un signalement : espace privé, un dossier par compte.
-- `complaints.photo_url` contient le chemin du fichier dans cet espace.
do $$
begin
  if to_regclass('storage.buckets') is null then return; end if;
  execute $q$
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('complaint-photos', 'complaint-photos', false, 2097152, array['image/jpeg'])
    on conflict (id) do nothing
  $q$;
  execute 'drop policy if exists complaint_photo_add on storage.objects';
  execute $q$
    create policy complaint_photo_add on storage.objects for insert to authenticated
    with check (bucket_id = 'complaint-photos' and (storage.foldername(name))[1] = auth.uid()::text)
  $q$;
  execute 'drop policy if exists complaint_photo_read on storage.objects';
  execute $q$
    create policy complaint_photo_read on storage.objects for select to authenticated
    using (bucket_id = 'complaint-photos'
           and ((storage.foldername(name))[1] = auth.uid()::text or public.is_staff()))
  $q$;
end $$;
