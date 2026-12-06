-- =====================================================================
-- blue energy · schéma de la base (Supabase / PostgreSQL)
-- Un seul back-office pour l'application (client, livreur, vendeur),
-- WhatsApp, le centre d'appel et le dashboard.
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------
-- Types
-- ---------------------------------------------------------------------
do $$ begin
  create type public.user_role as enum ('admin', 'dispatch', 'agent_appel', 'comptable', 'client', 'livreur', 'vendeur');
exception when duplicate_object then null;
end $$;
do $$ begin
  create type public.bottle_format as enum ('kg6', 'kg12');
exception when duplicate_object then null;
end $$;
do $$ begin
  create type public.bottle_status as enum ('depot', 'client', 'remplissage', 'reparation', 'perdue', 'bloquee', 'transit');
exception when duplicate_object then null;
end $$;
do $$ begin
  create type public.site_kind as enum ('depot', 'relais');
exception when duplicate_object then null;
end $$;
do $$ begin
  create type public.order_channel as enum ('app', 'whatsapp', 'telephone', 'ussd');
exception when duplicate_object then null;
end $$;
do $$ begin
  create type public.order_status as enum ('recue', 'affectee', 'preparee', 'en_route', 'livree', 'cloturee', 'echec');
exception when duplicate_object then null;
end $$;
do $$ begin
  create type public.payment_method as enum ('orange_money', 'momo', 'especes', 'portefeuille');
exception when duplicate_object then null;
end $$;
do $$ begin
  create type public.sale_type as enum ('echange', 'premiere');
exception when duplicate_object then null;
end $$;
do $$ begin
  create type public.sale_status as enum ('acceptee', 'refusee');
exception when duplicate_object then null;
end $$;
do $$ begin
  create type public.equipment_kind as enum ('fixe', 'accessoire');
exception when duplicate_object then null;
end $$;
do $$ begin
  create type public.restock_status as enum ('en_route', 'recu', 'incomplet');
exception when duplicate_object then null;
end $$;
do $$ begin
  create type public.complaint_type as enum ('poids', 'fuite', 'collerette', 'bouteille', 'retard', 'livreur', 'materiel', 'autre');
exception when duplicate_object then null;
end $$;
do $$ begin
  create type public.complaint_status as enum ('ouvert', 'en_cours', 'resolu');
exception when duplicate_object then null;
end $$;

-- Prix homologués (modifiables par l'administrateur)
create table if not exists public.prices (
  format bottle_format primary key,
  refill_price integer not null,   -- recharge / échange (GNF)
  deposit integer not null,        -- consigne d'une première bouteille (GNF)
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Sites : dépôts et points relais
-- ---------------------------------------------------------------------
create table if not exists public.sites (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,                 -- ex. 'taouyah'
  name text not null,
  kind site_kind not null default 'depot',
  address text,
  lat double precision,
  lng double precision,
  closes_at text default '20h',
  is_open boolean not null default true,
  capacity_6 integer not null default 25,
  capacity_12 integer not null default 30,
  threshold_6 integer not null default 5,
  threshold_12 integer not null default 6,
  created_at timestamptz not null default now()
);

-- Stock par site, tenu à jour par les fonctions (ventes, réassorts, livraisons)
create table if not exists public.site_stock (
  site_id uuid primary key references public.sites(id) on delete cascade,
  full_6 integer not null default 0,
  full_12 integer not null default 0,
  empty_6 integer not null default 0,
  empty_12 integer not null default 0,
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Comptes (personnel, livreurs, vendeurs, clients de l'application)
-- Un profil peut exister avant la première connexion : les comptes livreurs
-- et vendeurs sont créés depuis le dashboard avec leur numéro, puis reliés
-- automatiquement au compte Supabase Auth à la première connexion par SMS.
-- ---------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid unique references auth.users(id) on delete set null,
  full_name text not null,
  phone text unique,                 -- format 224XXXXXXXXX (sans +)
  email text unique,                 -- personnel du dashboard
  role user_role not null default 'client',
  site_id uuid references public.sites(id),   -- vendeur : son point de vente
  vehicle text,                               -- livreur : tricycle, moto…
  active boolean not null default true,
  -- état du téléphone, envoyé par l'application
  last_seen_at timestamptz,
  is_online boolean,
  pending_count integer not null default 0,
  app_version text,
  device text,
  created_at timestamptz not null default now(),
  constraint vendeur_has_site check (role <> 'vendeur' or site_id is not null)
);

-- ---------------------------------------------------------------------
-- Clients : fiche unique par numéro, tous canaux confondus
-- ---------------------------------------------------------------------
create table if not exists public.customers (
  id uuid primary key default gen_random_uuid(),
  phone text not null unique,
  full_name text,
  profile_id uuid unique references public.profiles(id) on delete set null,
  is_b2b boolean not null default false,
  notes text,
  wallet_balance integer not null default 0,
  created_at timestamptz not null default now()
);

-- Adresses : à Conakry, c'est le livreur qui crée l'adresse (point GPS + repère)
create table if not exists public.addresses (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete cascade,
  label text not null,
  area text,
  landmark text,
  lat double precision,
  lng double precision,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Parc de bouteilles : chaque bouteille est suivie individuellement
-- ---------------------------------------------------------------------
create table if not exists public.bottles (
  serial text primary key check (serial ~ '^BLU-(06K|12K)-[0-9]{6}$'),
  format bottle_format not null,
  manufactured_on date,
  requalified_on date,
  next_requalification date,
  status bottle_status not null default 'depot',
  is_full boolean not null default true,
  site_id uuid references public.sites(id),
  customer_id uuid references public.customers(id),
  last_weight numeric(5,2),
  last_weighed_at timestamptz,
  blocked_reason text,
  updated_at timestamptz not null default now()
);
create index if not exists bottles_site_id_idx on public.bottles (site_id);
create index if not exists bottles_customer_id_idx on public.bottles (customer_id);
create index if not exists bottles_status_idx on public.bottles (status);

create table if not exists public.bottle_movements (
  id bigint generated always as identity primary key,
  serial text not null references public.bottles(serial),
  kind text not null,          -- reception, vente, reprise_vide, livraison, depart, blocage…
  from_site uuid references public.sites(id),
  to_site uuid references public.sites(id),
  customer_id uuid references public.customers(id),
  ref text,                    -- commande, vente, bon de réassort
  weight numeric(5,2),
  at timestamptz not null default now(),
  by_profile uuid references public.profiles(id)
);
create index if not exists bottle_movements_serial_at_idx on public.bottle_movements (serial, at desc);

-- ---------------------------------------------------------------------
-- Commandes et livraisons
-- ---------------------------------------------------------------------
create sequence if not exists public.order_ref_seq start 412;

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique default ('BLU-' || lpad(nextval('public.order_ref_seq')::text, 4, '0')),
  client_ref text unique,              -- clé d'idempotence envoyée par l'application
  customer_id uuid not null references public.customers(id),
  address_id uuid references public.addresses(id),
  address_text text,
  landmark text,
  channel order_channel not null default 'app',
  format bottle_format not null,
  quantity integer not null default 1 check (quantity > 0),
  -- Type de commande : achat au point de vente ou livraison, de gaz ou de matériel à remplacer
  kind text not null default 'gaz' check (kind in ('gaz', 'materiel')),
  mode text not null default 'livraison' check (mode in ('livraison', 'achat')),
  item_code text,                      -- matériel seulement : code de equipment (detendeur, tuyau, joint…)
  item_name text,
  item_qty integer not null default 1 check (item_qty > 0),
  slot text,
  payment payment_method not null default 'especes',
  amount integer not null,
  status order_status not null default 'recue',
  driver_id uuid references public.profiles(id),
  site_id uuid references public.sites(id),
  bottle_serial text references public.bottles(serial),
  weighed_kg numeric(5,2),
  safety jsonb,                        -- {"Détendeur":true,"Tuyau":true,"Joint":false}
  empty_serial text references public.bottles(serial),
  paid boolean not null default false,
  receipt_sent boolean not null default false,
  failure_reason text,
  client_rating smallint check (client_rating between 1 and 5),
  client_comment text,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  assigned_at timestamptz,
  departed_at timestamptz,
  delivered_at timestamptz,
  closed_at timestamptz,
  -- Blocage volontaire : pas de livraison de gaz clôturée sans poids constaté
  -- (le matériel et l'achat au point de vente n'ont pas de pesée à la livraison).
  constraint delivered_needs_weight
    check (status not in ('livree', 'cloturee') or weighed_kg is not null
           or kind = 'materiel' or mode = 'achat'),
  constraint order_item_known check (kind = 'gaz' or item_code is not null)
);

-- Base déjà installée : colonnes et règles du type de commande ajoutées sans perdre de données
alter table public.orders add column if not exists kind text not null default 'gaz';
alter table public.orders add column if not exists mode text not null default 'livraison';
alter table public.orders add column if not exists item_code text;
alter table public.orders add column if not exists item_name text;
alter table public.orders add column if not exists item_qty integer not null default 1;
alter table public.orders drop constraint if exists orders_kind_check;
alter table public.orders add constraint orders_kind_check check (kind in ('gaz', 'materiel'));
alter table public.orders drop constraint if exists orders_mode_check;
alter table public.orders add constraint orders_mode_check check (mode in ('livraison', 'achat'));
alter table public.orders drop constraint if exists orders_item_qty_check;
alter table public.orders add constraint orders_item_qty_check check (item_qty > 0);
alter table public.orders drop constraint if exists order_item_known;
alter table public.orders add constraint order_item_known check (kind = 'gaz' or item_code is not null);
alter table public.orders drop constraint if exists delivered_needs_weight;
alter table public.orders add constraint delivered_needs_weight
  check (status not in ('livree', 'cloturee') or weighed_kg is not null or kind = 'materiel' or mode = 'achat');
create index if not exists orders_status_created_at_idx on public.orders (status, created_at desc);
create index if not exists orders_driver_id_status_idx on public.orders (driver_id, status);
create index if not exists orders_customer_id_created_at_idx on public.orders (customer_id, created_at desc);

create table if not exists public.order_events (
  id bigint generated always as identity primary key,
  order_id uuid not null references public.orders(id) on delete cascade,
  status order_status not null,
  note text,
  by_profile uuid references public.profiles(id),
  at timestamptz not null default now()
);
create index if not exists order_events_order_id_at_idx on public.order_events (order_id, at);

-- ---------------------------------------------------------------------
-- Ventes au comptoir (espace vendeur)
-- Enregistrées sur le téléphone, même hors ligne, puis envoyées :
-- scanned_at = heure réelle du scan, received_at = arrivée au back-office.
-- ---------------------------------------------------------------------
create table if not exists public.vendor_sales (
  id uuid primary key default gen_random_uuid(),
  client_id text not null unique,      -- identifiant généré par le téléphone (idempotence)
  site_id uuid not null references public.sites(id),
  vendor_id uuid not null references public.profiles(id),
  bottle_serial text not null,
  format bottle_format not null,
  sale_type sale_type not null,
  payment payment_method not null,
  amount integer not null,             -- total encaissé
  deposit_amount integer not null default 0,
  empty_serial text,
  customer_phone text,
  customer_id uuid references public.customers(id),
  scanned_at timestamptz not null,
  received_at timestamptz not null default now(),
  offline boolean generated always as (received_at - scanned_at > interval '2 minutes') stored,
  status sale_status not null default 'acceptee',
  reject_reason text,
  unknown_for_site boolean not null default false
);
create index if not exists vendor_sales_site_id_scanned_at_idx on public.vendor_sales (site_id, scanned_at desc);
create index if not exists vendor_sales_vendor_id_scanned_at_idx on public.vendor_sales (vendor_id, scanned_at desc);
create index if not exists vendor_sales_bottle_serial_idx on public.vendor_sales (bottle_serial);

-- Matériel et accessoires d'un point de vente
create table if not exists public.equipment (
  id uuid primary key default gen_random_uuid(),
  site_id uuid not null references public.sites(id) on delete cascade,
  code text not null,                  -- balance, extincteur, detendeur, tuyau, joint…
  name text not null,
  kind equipment_kind not null,
  quantity integer not null default 0,
  threshold integer not null default 0,
  ok boolean not null default true,
  detail text,
  unit_price integer,
  updated_at timestamptz not null default now(),
  unique (site_id, code)
);

create table if not exists public.accessory_sales (
  id uuid primary key default gen_random_uuid(),
  client_id text unique,
  site_id uuid not null references public.sites(id),
  vendor_id uuid references public.profiles(id),
  equipment_id uuid references public.equipment(id),
  quantity integer not null default 1,
  amount integer,
  sold_at timestamptz not null default now()
);

-- Réassorts (dépôt → point de vente), scannés à la réception
create table if not exists public.restocks (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique,
  from_site uuid references public.sites(id),
  to_site uuid not null references public.sites(id),
  format bottle_format not null,
  driver_name text,
  status restock_status not null default 'en_route',
  empties_returned integer,
  created_at timestamptz not null default now(),
  received_at timestamptz,
  received_by uuid references public.profiles(id)
);

create table if not exists public.restock_items (
  restock_id uuid not null references public.restocks(id) on delete cascade,
  serial text not null references public.bottles(serial),
  received boolean not null default false,
  primary key (restock_id, serial)
);

create table if not exists public.restock_requests (
  id uuid primary key default gen_random_uuid(),
  client_id text unique,
  site_id uuid not null references public.sites(id),
  format bottle_format not null,
  quantity integer not null,
  status text not null default 'demandee',     -- demandee, planifiee, livree, annulee
  requested_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

-- Clôture de journée d'un vendeur (contrôle stock compté / ventes scannées)
create table if not exists public.day_closures (
  id uuid primary key default gen_random_uuid(),
  client_id text unique,
  site_id uuid not null references public.sites(id),
  vendor_id uuid references public.profiles(id),
  sales_count integer,
  total integer,
  cash integer,
  stock jsonb,
  stock_gap integer,
  closed_at timestamptz not null default now()
);

-- Journal de synchronisation des téléphones (fiche vendeur)
create table if not exists public.sync_log (
  id bigint generated always as identity primary key,
  profile_id uuid references public.profiles(id) on delete cascade,
  site_id uuid references public.sites(id),
  event text not null,                 -- envoi, reseau_perdu, reseau_retrouve, alerte_stock
  detail text,
  at timestamptz not null default now()
);
create index if not exists sync_log_profile_id_at_idx on public.sync_log (profile_id, at desc);

-- ---------------------------------------------------------------------
-- Paiements et caisse
-- ---------------------------------------------------------------------
create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid references public.orders(id) on delete set null,
  sale_id uuid references public.vendor_sales(id) on delete set null,
  method payment_method not null,
  amount integer not null,
  kind text not null default 'vente',  -- vente, consigne, recharge_portefeuille, accessoire
  collected_by uuid references public.profiles(id),
  site_id uuid references public.sites(id),
  reconciled boolean not null default false,
  reconciled_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists payments_created_at_idx on public.payments (created_at desc);

-- ---------------------------------------------------------------------
-- Réclamations, urgences et messages
-- ---------------------------------------------------------------------
create table if not exists public.complaints (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid references public.customers(id),
  order_id uuid references public.orders(id),
  site_id uuid references public.sites(id),
  bottle_serial text references public.bottles(serial),
  type complaint_type not null,
  description text,
  photo_url text,
  status complaint_status not null default 'ouvert',
  is_emergency boolean generated always as (type = 'fuite') stored,
  assigned_to uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);
create index if not exists complaints_status_created_at_idx on public.complaints (status, created_at desc);

create table if not exists public.messages (
  id bigint generated always as identity primary key,
  thread text not null,                -- 'support:<customer_id>' ou 'order:<order_id>'
  sender_id uuid references public.profiles(id),
  sender_label text,
  body text not null,
  created_at timestamptz not null default now()
);
create index if not exists messages_thread_created_at_idx on public.messages (thread, created_at);

-- ---------------------------------------------------------------------
-- Fonctions d'aide pour la sécurité (RLS)
-- ---------------------------------------------------------------------
create or replace function public.current_profile_id() returns uuid
language sql stable security definer set search_path = public as $$
  select id from public.profiles where auth_user_id = auth.uid() and active
$$;

create or replace function public.auth_role() returns user_role
language sql stable security definer set search_path = public as $$
  select role from public.profiles where auth_user_id = auth.uid() and active
$$;

create or replace function public.is_staff() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.auth_role() in ('admin', 'dispatch', 'agent_appel', 'comptable'), false)
$$;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.auth_role() = 'admin', false)
$$;

create or replace function public.current_site_id() returns uuid
language sql stable security definer set search_path = public as $$
  select site_id from public.profiles where auth_user_id = auth.uid() and active
$$;

create or replace function public.current_customer_id() returns uuid
language sql stable security definer set search_path = public as $$
  select c.id from public.customers c
  join public.profiles p on p.id = c.profile_id
  where p.auth_user_id = auth.uid()
$$;

-- ---------------------------------------------------------------------
-- Liaison automatique avec Supabase Auth
-- À la première connexion (SMS ou email), le compte est relié au profil
-- créé depuis le dashboard ; sinon un profil client est créé.
-- ---------------------------------------------------------------------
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
  elsif not exists (select 1 from public.profiles where auth_user_id = new.id)
        and (v_phone is null or not exists (select 1 from public.profiles where phone = v_phone)) then
    insert into public.profiles (auth_user_id, full_name, phone, email, role)
    values (new.id,
            coalesce(new.raw_user_meta_data->>'full_name', 'Client'),
            v_phone, new.email, 'client')
    on conflict do nothing
    returning id into v_profile;
  end if;
  if v_profile is null then
    return new;  -- numéro ou email déjà utilisé par un autre compte : rien à relier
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

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert or update of phone, email on auth.users
  for each row execute function public.handle_auth_user();

-- Chaque nouveau site reçoit sa ligne de stock
create or replace function public.handle_new_site() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.site_stock (site_id) values (new.id) on conflict do nothing;
  return new;
end $$;

drop trigger if exists on_site_created on public.sites;
create trigger on_site_created after insert on public.sites
  for each row execute function public.handle_new_site();

-- Historique des statuts de commande
create or replace function public.stamp_order_status() returns trigger
language plpgsql as $$
begin
  if new.status = 'affectee' and new.assigned_at is null then new.assigned_at := now(); end if;
  if new.status = 'en_route' and new.departed_at is null then new.departed_at := now(); end if;
  if new.status = 'livree' and new.delivered_at is null then new.delivered_at := now(); end if;
  if new.status = 'cloturee' and new.closed_at is null then new.closed_at := now(); end if;
  return new;
end $$;

drop trigger if exists on_order_status_stamp on public.orders;
create trigger on_order_status_stamp before insert or update of status on public.orders
  for each row execute function public.stamp_order_status();

create or replace function public.log_order_status() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' or new.status is distinct from old.status then
    insert into public.order_events (order_id, status, note, by_profile)
    values (new.id, new.status,
            case when new.status = 'echec' then new.failure_reason end,
            public.current_profile_id());
  end if;
  return new;
end $$;

drop trigger if exists on_order_status_log on public.orders;
create trigger on_order_status_log after insert or update of status on public.orders
  for each row execute function public.log_order_status();

-- ---------------------------------------------------------------------
-- Sécurité par rôle (Row Level Security)
-- ---------------------------------------------------------------------
alter table public.prices enable row level security;
alter table public.sites enable row level security;
alter table public.site_stock enable row level security;
alter table public.profiles enable row level security;
alter table public.customers enable row level security;
alter table public.addresses enable row level security;
alter table public.bottles enable row level security;
alter table public.bottle_movements enable row level security;
alter table public.orders enable row level security;
alter table public.order_events enable row level security;
alter table public.vendor_sales enable row level security;
alter table public.equipment enable row level security;
alter table public.accessory_sales enable row level security;
alter table public.restocks enable row level security;
alter table public.restock_items enable row level security;
alter table public.restock_requests enable row level security;
alter table public.day_closures enable row level security;
alter table public.sync_log enable row level security;
alter table public.payments enable row level security;
alter table public.complaints enable row level security;
alter table public.messages enable row level security;

-- Le personnel du dashboard voit et gère tout
do $$
declare t text;
begin
  foreach t in array array['prices','sites','site_stock','profiles','customers','addresses','bottles',
    'bottle_movements','orders','order_events','vendor_sales','equipment','accessory_sales','restocks',
    'restock_items','restock_requests','day_closures','sync_log','payments','complaints','messages']
  loop
    execute format('drop policy if exists staff_all on public.%I', t);
    execute format('create policy staff_all on public.%I for all to authenticated using (public.is_staff()) with check (public.is_staff())', t);
  end loop;
end $$;

-- Lecture publique : prix, dépôts et stock (carte des dépôts, avant connexion)
drop policy if exists public_read on public.prices;
create policy public_read on public.prices for select to anon, authenticated using (true);
drop policy if exists public_read on public.sites;
create policy public_read on public.sites for select to anon, authenticated using (true);
drop policy if exists public_read on public.site_stock;
create policy public_read on public.site_stock for select to anon, authenticated using (true);

-- Chacun lit son propre profil
drop policy if exists self_read on public.profiles;
create policy self_read on public.profiles for select to authenticated
  using (auth_user_id = auth.uid());

-- Client : sa fiche, ses adresses, ses commandes, sa bouteille, ses réclamations
drop policy if exists client_self on public.customers;
create policy client_self on public.customers for select to authenticated
  using (id = public.current_customer_id());
drop policy if exists client_addresses on public.addresses;
create policy client_addresses on public.addresses for select to authenticated
  using (customer_id = public.current_customer_id());
drop policy if exists client_orders on public.orders;
create policy client_orders on public.orders for select to authenticated
  using (customer_id = public.current_customer_id());
drop policy if exists client_order_events on public.order_events;
create policy client_order_events on public.order_events for select to authenticated
  using (exists (select 1 from public.orders o where o.id = order_id
                 and o.customer_id = public.current_customer_id()));
drop policy if exists client_bottles on public.bottles;
create policy client_bottles on public.bottles for select to authenticated
  using (customer_id = public.current_customer_id());
drop policy if exists client_complaints on public.complaints;
create policy client_complaints on public.complaints for select to authenticated
  using (customer_id = public.current_customer_id());
drop policy if exists client_complaints_insert on public.complaints;
create policy client_complaints_insert on public.complaints for insert to authenticated
  with check (customer_id = public.current_customer_id());

-- Livreur : ses courses et ce qui va avec
drop policy if exists driver_orders on public.orders;
create policy driver_orders on public.orders for select to authenticated
  using (driver_id = public.current_profile_id());
drop policy if exists driver_customers on public.customers;
create policy driver_customers on public.customers for select to authenticated
  using (exists (select 1 from public.orders o where o.customer_id = id
                 and o.driver_id = public.current_profile_id()));
drop policy if exists driver_addresses on public.addresses;
create policy driver_addresses on public.addresses for select to authenticated
  using (exists (select 1 from public.orders o where o.address_id = id
                 and o.driver_id = public.current_profile_id()));
drop policy if exists field_bottles on public.bottles;
create policy field_bottles on public.bottles for select to authenticated
  using (public.auth_role() = 'livreur'
         or (public.auth_role() = 'vendeur' and site_id = public.current_site_id()));

-- Vendeur : son site, ses ventes, son matériel, ses réassorts
drop policy if exists vendor_sales_read on public.vendor_sales;
create policy vendor_sales_read on public.vendor_sales for select to authenticated
  using (site_id = public.current_site_id() and public.auth_role() = 'vendeur');
drop policy if exists vendor_equipment on public.equipment;
create policy vendor_equipment on public.equipment for select to authenticated
  using (site_id = public.current_site_id());
drop policy if exists vendor_restocks on public.restocks;
create policy vendor_restocks on public.restocks for select to authenticated
  using (to_site = public.current_site_id());
drop policy if exists vendor_restock_items on public.restock_items;
create policy vendor_restock_items on public.restock_items for select to authenticated
  using (exists (select 1 from public.restocks r where r.id = restock_id
                 and r.to_site = public.current_site_id()));
drop policy if exists vendor_requests on public.restock_requests;
create policy vendor_requests on public.restock_requests for select to authenticated
  using (site_id = public.current_site_id());
drop policy if exists vendor_closures on public.day_closures;
create policy vendor_closures on public.day_closures for select to authenticated
  using (vendor_id = public.current_profile_id());

-- Messages : fils de discussion auxquels on participe
drop policy if exists thread_read on public.messages;
create policy thread_read on public.messages for select to authenticated
  using (
    thread = 'support:' || coalesce(public.current_customer_id()::text, '-')
    or exists (select 1 from public.orders o
               where thread = 'order:' || o.id::text
                 and (o.customer_id = public.current_customer_id()
                      or o.driver_id = public.current_profile_id())));
drop policy if exists thread_write on public.messages;
create policy thread_write on public.messages for insert to authenticated
  with check (sender_id = public.current_profile_id());

-- Droits d'accès aux tables (la RLS filtre ensuite les lignes)
grant select on all tables in schema public to anon;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;

-- ---------------------------------------------------------------------
-- Temps réel : le dashboard et les téléphones sont prévenus des changements
-- ---------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['orders', 'vendor_sales', 'site_stock', 'complaints', 'profiles', 'messages', 'restocks']
  loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;
