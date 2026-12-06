-- =====================================================================
-- blue energy · heures d'ouverture des points de vente
-- Migration additive : à jouer après 20261208000001_one_role_per_phone.sql.
--
-- Le vendeur règle l'heure d'ouverture et l'heure de fermeture de son point de vente
-- (vendor_set_hours). Le statut Ouvert / Fermé n'est pas réglé à la main : il se déduit
-- des heures, à tout instant (site_open_now, colonne open_now de v_sites, public_sites).
--  * sites.is_open reste l'interrupteur de blue energy : false = fermeture exceptionnelle,
--    le point reste fermé malgré ses heures ;
--  * les heures sont celles de Conakry (GMT) ; une fermeture après minuit est permise (20h → 2h) ;
--  * sites.closes_at (texte « 20h ») reste synchronisé avec close_time pour l'ancien affichage.
-- =====================================================================

alter table public.sites add column if not exists open_time time not null default '07:00';
alter table public.sites add column if not exists close_time time not null default '20:00';

do $$ begin
  alter table public.sites add constraint sites_hours_differ check (open_time <> close_time);
exception when duplicate_object then null;
end $$;

-- « 20h », « 20h30 »
create or replace function public.hour_label(t time) returns text
language sql immutable as $$
  select extract(hour from t)::int || 'h'
         || case when extract(minute from t)::int = 0 then '' else lpad(extract(minute from t)::int::text, 2, '0') end
$$;

-- Lit « 20h » ou « 20h30 » ; null si le texte n'a pas ce format
create or replace function public.parse_hour_label(p text) returns time
language sql immutable as $$
  select case when p ~ '^([01]?[0-9]|2[0-3])h([0-5][0-9])?$'
              then make_time(substring(p from '^([0-9]{1,2})h')::int,
                             coalesce(nullif(substring(p from 'h([0-9]{2})$'), '')::int, 0), 0)
         end
$$;

-- Garde closes_at (texte) et close_time (heure) d'accord, quel que soit celui qu'on modifie
create or replace function public.sites_sync_hours() returns trigger
language plpgsql as $$
declare v_t time;
begin
  if tg_op = 'INSERT' then
    v_t := public.parse_hour_label(new.closes_at);
    if v_t is not null and new.close_time = time '20:00' then new.close_time := v_t; end if;
  elsif new.close_time is distinct from old.close_time then
    null;  -- l'heure fait foi
  elsif new.closes_at is distinct from old.closes_at then
    v_t := public.parse_hour_label(new.closes_at);
    if v_t is not null then new.close_time := v_t; end if;
  end if;
  new.closes_at := public.hour_label(new.close_time);
  return new;
end $$;

drop trigger if exists on_site_hours_sync on public.sites;
create trigger on_site_hours_sync before insert or update of closes_at, close_time on public.sites
  for each row execute function public.sites_sync_hours();

-- Points de vente créés avant cette migration : l'heure de fermeture reprend l'ancien texte
update public.sites set close_time = public.parse_hour_label(closes_at)
 where public.parse_hour_label(closes_at) is not null
   and public.hour_label(close_time) is distinct from closes_at;

-- Ouvert à cet instant : pas fermé par blue energy, et dans les heures d'ouverture (heure de Conakry)
create or replace function public.site_open_now(p_site public.sites, p_at timestamptz default now())
returns boolean language sql stable as $$
  select p_site.is_open
     and case when p_site.open_time < p_site.close_time
              then t >= p_site.open_time and t < p_site.close_time
              else t >= p_site.open_time or t < p_site.close_time end
    from (select (p_at at time zone 'Africa/Conakry')::time as t) x
$$;

-- Le vendeur règle ses heures : {ok, open_now}. Réservé aux comptes vendeur rattachés à un site.
-- Idempotent : renvoyer les mêmes heures ne change rien.
create or replace function public.vendor_set_hours(p_open text, p_close text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_me profiles; v_open time; v_close time; v_site sites;
  v_re text := '^([01]?[0-9]|2[0-3]):[0-5][0-9]';
begin
  select * into v_me from profiles where auth_user_id = auth.uid() and active;
  if v_me.id is null or v_me.role <> 'vendeur' or v_me.site_id is null then
    raise exception 'Réservé aux comptes vendeur rattachés à un site' using errcode = '42501';
  end if;
  if p_open !~ v_re or p_close !~ v_re then
    return jsonb_build_object('ok', false, 'message', 'Heures invalides (format 07:00)');
  end if;
  v_open := p_open::time;
  v_close := p_close::time;
  if v_open = v_close then
    return jsonb_build_object('ok', false, 'message', 'L''ouverture et la fermeture ne peuvent pas être à la même heure');
  end if;
  update sites set open_time = v_open, close_time = v_close where id = v_me.site_id returning * into v_site;
  insert into sync_log (profile_id, site_id, event, detail)
  values (v_me.id, v_me.site_id, 'horaires', 'Ouvert de ' || hour_label(v_open) || ' à ' || hour_label(v_close));
  return jsonb_build_object('ok', true, 'open_now', site_open_now(v_site));
end $$;

-- Points de vente, horaires et statut du moment : lisible sans connexion (carte des dépôts)
create or replace function public.public_sites() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'code', s.code, 'opens', to_char(s.open_time, 'HH24:MI'), 'closes', to_char(s.close_time, 'HH24:MI'),
           'is_open', s.is_open, 'open_now', site_open_now(s),
           'full_6', st.full_6, 'full_12', st.full_12) order by s.name), '[]'::jsonb)
    from sites s left join site_stock st on st.site_id = s.id
$$;

-- Vue du dashboard : horaires et statut déduit des heures (open_now)
drop view if exists public.v_sites;
create view public.v_sites with (security_invoker = true) as
select s.*, st.full_6, st.full_12, st.empty_6, st.empty_12, st.updated_at as stock_updated_at,
       (select full_name from public.profiles p where p.site_id = s.id and p.role = 'vendeur' and p.active limit 1) as vendor_name,
       (select count(*) from public.bottles b where b.site_id = s.id) as bottles_tracked,
       public.site_open_now(s) as open_now
  from public.sites s
  left join public.site_stock st on st.site_id = s.id;
grant select on public.v_sites to authenticated, anon;

revoke execute on function public.vendor_set_hours(text, text) from public, anon;
revoke execute on function public.public_sites() from public;
grant execute on function public.vendor_set_hours(text, text) to authenticated;
grant execute on function public.public_sites() to anon, authenticated;
