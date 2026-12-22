-- =====================================================================
-- blue energy · installation complète (schéma + fonctions + vues + notifications
-- + commandes du vendeur + confirmation de livraison par scan
-- + un numéro = une seule catégorie + heures d'ouverture des points de vente
-- + historique des recharges du client + types de commande : achat ou livraison, gaz ou matériel
-- + paiement en ligne Chap Chap Pay)
-- Un seul fichier à coller dans Supabase → SQL Editor, puis Run.
-- Il peut être rejoué sans risque : sur une base vide il installe tout, sur une base
-- déjà installée il ne touche pas aux données et ajoute seulement ce qui manque.
-- Ensuite, facultatif : seed.sql pour les données de démonstration.
-- =====================================================================

-- >>> 20261129000001_schema.sql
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

-- >>> 20261129000002_functions.sql
-- =====================================================================
-- blue energy · fonctions appelées par l'application mobile
-- Toutes les écritures du terrain passent par ces fonctions : elles
-- vérifient le rôle, sont idempotentes (un envoi répété après une
-- coupure de réseau n'est compté qu'une fois) et tiennent le stock à jour.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Outils
-- ---------------------------------------------------------------------
create or replace function public.normalize_phone(p text) returns text
language sql immutable as $$
  select case
    when p is null or regexp_replace(p, '[^0-9]', '', 'g') = '' then null
    when length(regexp_replace(p, '[^0-9]', '', 'g')) = 9 then '224' || regexp_replace(p, '[^0-9]', '', 'g')
    else regexp_replace(p, '[^0-9]', '', 'g')
  end
$$;

create or replace function public.to_payment(p text) returns payment_method
language sql immutable as $$
  select case lower(coalesce(p, ''))
    when 'orangemoney' then 'orange_money'::payment_method
    when 'orange_money' then 'orange_money'::payment_method
    when 'momo' then 'momo'::payment_method
    when 'wallet' then 'portefeuille'::payment_method
    when 'portefeuille' then 'portefeuille'::payment_method
    else 'especes'::payment_method
  end
$$;

create or replace function public.format_of_serial(p_serial text) returns bottle_format
language sql immutable as $$
  select case when upper(p_serial) like 'BLU-06K-%' then 'kg6'::bottle_format else 'kg12'::bottle_format end
$$;

create or replace function public.to_format(p text) returns bottle_format
language sql immutable as $$
  select case when lower(coalesce(p, '')) in ('kg6', '6', '6kg', '6 kg') then 'kg6'::bottle_format
              else 'kg12'::bottle_format end
$$;

-- Ajoute (ou retire) des bouteilles au stock d'un site
create or replace function public.stock_add(p_site uuid, p_format bottle_format, p_full integer, p_empty integer)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into site_stock (site_id) values (p_site) on conflict do nothing;
  if p_format = 'kg6' then
    update site_stock set full_6 = greatest(0, full_6 + p_full),
                          empty_6 = greatest(0, empty_6 + p_empty), updated_at = now()
     where site_id = p_site;
  else
    update site_stock set full_12 = greatest(0, full_12 + p_full),
                          empty_12 = greatest(0, empty_12 + p_empty), updated_at = now()
     where site_id = p_site;
  end if;
end $$;

create or replace function public.upsert_customer(p_phone text, p_name text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_phone text := normalize_phone(p_phone);
begin
  if v_phone is null then return null; end if;
  insert into customers (phone, full_name) values (v_phone, p_name)
  on conflict (phone) do update set full_name = coalesce(customers.full_name, excluded.full_name)
  returning id into v_id;
  return v_id;
end $$;

-- ---------------------------------------------------------------------
-- Espace vendeur : vente scannée au comptoir
-- p = vente envoyée par le téléphone :
--   {id, bottleCode, type: exchange|firstBottle, payment, amount,
--    emptyReturned, customerPhone, scannedAt}
-- ---------------------------------------------------------------------
create or replace function public.vendor_record_sale(p jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_me profiles;
  v_client_id text := p->>'id';
  v_serial text := upper(trim(p->>'bottleCode'));
  v_format bottle_format;
  v_type sale_type := case when p->>'type' in ('firstBottle', 'premiere') then 'premiere'::sale_type else 'echange'::sale_type end;
  v_payment payment_method := to_payment(p->>'payment');
  v_scanned timestamptz := coalesce((p->>'scannedAt')::timestamptz, now());
  v_empty text := nullif(upper(trim(coalesce(p->>'emptyReturned', ''))), '');
  v_bottle bottles;
  v_price prices;
  v_amount integer;
  v_deposit integer := 0;
  v_customer uuid;
  v_sale uuid;
  v_reject text;
  v_existing vendor_sales;
begin
  select * into v_me from profiles where auth_user_id = auth.uid() and active;
  if v_me.id is null or v_me.role <> 'vendeur' or v_me.site_id is null then
    raise exception 'Réservé aux comptes vendeur rattachés à un site' using errcode = '42501';
  end if;
  if v_client_id is null or v_serial !~ '^BLU-(06K|12K)-[0-9]{6}$' then
    return jsonb_build_object('ok', false, 'message', 'QR de collerette invalide');
  end if;

  -- Idempotence : un envoi déjà reçu renvoie le même résultat
  select * into v_existing from vendor_sales where client_id = v_client_id;
  if found then
    return jsonb_build_object('ok', v_existing.status = 'acceptee', 'duplicate', true,
                              'sale_id', v_existing.id, 'message', v_existing.reject_reason);
  end if;

  v_format := format_of_serial(v_serial);
  select * into v_price from prices where format = v_format;
  select * into v_bottle from bottles where serial = v_serial for update;

  -- Contrôles automatiques
  if v_bottle.serial is not null and v_bottle.status = 'bloquee' then
    v_reject := 'Bouteille bloquée' || coalesce(' : ' || v_bottle.blocked_reason, '');
  elsif v_bottle.serial is not null and v_bottle.status = 'client' then
    v_reject := 'Bouteille déjà vendue ou chez un client';
  elsif v_bottle.serial is not null and v_bottle.status in ('perdue', 'reparation', 'remplissage') then
    v_reject := 'Bouteille non disponible à la vente (' || v_bottle.status || ')';
  end if;

  v_amount := coalesce((p->>'amount')::integer,
                       v_price.refill_price + case when v_type = 'premiere' then v_price.deposit else 0 end);
  if v_type = 'premiere' then v_deposit := coalesce(v_price.deposit, 0); end if;
  v_customer := upsert_customer(p->>'customerPhone');

  insert into vendor_sales (client_id, site_id, vendor_id, bottle_serial, format, sale_type, payment,
                            amount, deposit_amount, empty_serial, customer_phone, customer_id,
                            scanned_at, status, reject_reason, unknown_for_site)
  values (v_client_id, v_me.site_id, v_me.id, v_serial, v_format, v_type, v_payment,
          v_amount, v_deposit, v_empty, normalize_phone(p->>'customerPhone'), v_customer,
          v_scanned,
          case when v_reject is null then 'acceptee'::sale_status else 'refusee'::sale_status end,
          v_reject,
          v_bottle.serial is null or v_bottle.site_id is distinct from v_me.site_id)
  returning id into v_sale;

  if v_reject is not null then
    insert into sync_log (profile_id, site_id, event, detail)
    values (v_me.id, v_me.site_id, 'vente_refusee', v_serial || ' · ' || v_reject);
    return jsonb_build_object('ok', false, 'sale_id', v_sale, 'message', v_reject);
  end if;

  -- La bouteille passe du site au client
  insert into bottles (serial, format, status, is_full, site_id, customer_id)
  values (v_serial, v_format, 'client', true, null, v_customer)
  on conflict (serial) do update
    set status = 'client', site_id = null, customer_id = v_customer, updated_at = now();
  insert into bottle_movements (serial, kind, from_site, customer_id, ref, at, by_profile)
  values (v_serial, 'vente', v_me.site_id, v_customer, v_client_id, v_scanned, v_me.id);
  perform stock_add(v_me.site_id, v_format, -1, case when v_type = 'echange' then 1 else 0 end);

  -- Le vide repris entre au site
  if v_empty is not null and v_empty ~ '^BLU-(06K|12K)-[0-9]{6}$' then
    insert into bottles (serial, format, status, is_full, site_id, customer_id)
    values (v_empty, format_of_serial(v_empty), 'depot', false, v_me.site_id, null)
    on conflict (serial) do update
      set status = 'depot', is_full = false, site_id = v_me.site_id, customer_id = null, updated_at = now();
    insert into bottle_movements (serial, kind, to_site, customer_id, ref, at, by_profile)
    values (v_empty, 'reprise_vide', v_me.site_id, v_customer, v_client_id, v_scanned, v_me.id);
  end if;

  -- Encaissement (la consigne est comptée à part)
  insert into payments (sale_id, method, amount, kind, collected_by, site_id, created_at)
  values (v_sale, v_payment, v_amount - v_deposit, 'vente', v_me.id, v_me.site_id, v_scanned);
  if v_deposit > 0 then
    insert into payments (sale_id, method, amount, kind, collected_by, site_id, created_at)
    values (v_sale, v_payment, v_deposit, 'consigne', v_me.id, v_me.site_id, v_scanned);
  end if;

  return jsonb_build_object('ok', true, 'sale_id', v_sale);
end $$;

-- Réception d'un réassort : {ref, received:[serials], missing:[serials], emptiesReturned}
create or replace function public.vendor_receive_restock(p jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_me profiles; v_r restocks; v_serial text; v_count integer := 0; v_empties integer;
begin
  select * into v_me from profiles where auth_user_id = auth.uid() and active and role = 'vendeur';
  if v_me.id is null then raise exception 'Réservé aux vendeurs' using errcode = '42501'; end if;
  select * into v_r from restocks where ref = p->>'ref' and to_site = v_me.site_id for update;
  if v_r.id is null then return jsonb_build_object('ok', false, 'message', 'Bon de réassort inconnu'); end if;
  if v_r.status <> 'en_route' then return jsonb_build_object('ok', true, 'duplicate', true); end if;

  for v_serial in select upper(jsonb_array_elements_text(coalesce(p->'received', '[]'::jsonb))) loop
    update restock_items set received = true where restock_id = v_r.id and serial = v_serial;
    if found then
      v_count := v_count + 1;
      update bottles set status = 'depot', is_full = true, site_id = v_me.site_id, customer_id = null,
                         updated_at = now() where serial = v_serial;
      insert into bottle_movements (serial, kind, from_site, to_site, ref, by_profile)
      values (v_serial, 'reception', v_r.from_site, v_me.site_id, v_r.ref, v_me.id);
    end if;
  end loop;

  v_empties := coalesce((p->>'emptiesReturned')::integer, 0);
  perform stock_add(v_me.site_id, v_r.format, v_count, -v_empties);
  if v_r.from_site is not null and v_empties > 0 then
    perform stock_add(v_r.from_site, v_r.format, 0, v_empties);
  end if;
  update bottles set status = 'transit', site_id = v_r.from_site, updated_at = now()
   where site_id = v_me.site_id and not is_full and format = v_r.format;

  update restocks set status = case when v_count < (select count(*) from restock_items where restock_id = v_r.id)
                                    then 'incomplet'::restock_status else 'recu'::restock_status end,
                      received_at = now(), received_by = v_me.id, empties_returned = v_empties
   where id = v_r.id;
  return jsonb_build_object('ok', true, 'received', v_count);
end $$;

-- ---------------------------------------------------------------------
-- Achat au point de vente : le vendeur remet la commande au client.
-- Le matériel remis sort du stock du point de vente ; le paiement est encaissé au retrait.
-- Pour du gaz, la bouteille reste scannée et enregistrée par la vente au comptoir
-- (vendor_record_sale) : ici on ne fait que clore la commande, sans toucher au stock de bouteilles.
-- ---------------------------------------------------------------------
create or replace function public.vendor_hand_over(p_ref text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_me profiles;
  v_order orders;
begin
  select * into v_me from profiles where auth_user_id = auth.uid() and active;
  if v_me.id is null or v_me.role <> 'vendeur' or v_me.site_id is null then
    raise exception 'Réservé aux comptes vendeur rattachés à un site' using errcode = '42501';
  end if;
  select * into v_order from orders where ref = p_ref and site_id = v_me.site_id for update;
  if v_order.id is null then return jsonb_build_object('ok', false, 'message', 'Commande inconnue sur ce site'); end if;
  if v_order.mode <> 'achat' then
    return jsonb_build_object('ok', false, 'message', 'Cette commande est une livraison : le livreur la remet au client');
  end if;
  if v_order.status = 'cloturee' then return jsonb_build_object('ok', true, 'duplicate', true); end if;
  if v_order.status::text in ('echec', 'annulee') then
    return jsonb_build_object('ok', false, 'message', 'Commande ' || v_order.status::text || ' : rien à remettre');
  end if;

  if v_order.kind = 'materiel' then
    update equipment set quantity = greatest(0, quantity - v_order.item_qty), updated_at = now()
     where site_id = v_me.site_id and code = v_order.item_code;
    insert into payments (order_id, method, amount, kind, collected_by, site_id)
    values (v_order.id, v_order.payment, v_order.amount, 'accessoire', v_me.id, v_me.site_id);
  end if;
  update orders set status = 'cloturee', paid = true, receipt_sent = true,
                    delivered_at = coalesce(delivered_at, now()), closed_at = now()
   where id = v_order.id;
  return jsonb_build_object('ok', true);
end $$;

-- ---------------------------------------------------------------------
-- Point d'entrée unique de la file hors ligne de l'application.
-- p_type : 'sale' | 'restock' | 'order' | 'delivery' ; p_id : clé d'idempotence.
-- Retour : {ok: bool, message?: text}. Un refus métier (ok=false) n'est pas
-- retenté par le téléphone ; une erreur réseau l'est.
-- ---------------------------------------------------------------------
create or replace function public.app_sync(p_type text, p_id text, p jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_me profiles;
  v_eq equipment;
  v_order orders;
  v_customer uuid;
  v_price prices;
  v_bottle text;
  v_empty text;
  v_site uuid;
  v_kind text;
  v_mode text;
  v_qty integer;
  v_amount integer;
  v_item_name text;
begin
  select * into v_me from profiles where auth_user_id = auth.uid() and active;
  if v_me.id is null then raise exception 'Compte inconnu ou désactivé' using errcode = '42501'; end if;

  -- Un numéro = une seule catégorie : chaque envoi doit venir du bon type de compte
  if (p_type = 'order' and v_me.role <> 'client')
     or (p_type = 'delivery' and v_me.role <> 'livreur')
     or (p_type in ('sale', 'restock', 'hours', 'handover') and v_me.role <> 'vendeur') then
    return jsonb_build_object('ok', false,
      'message', 'Ce compte (' || v_me.role || ') ne peut pas faire cette opération');
  end if;

  -- ===== Vendeur ======================================================
  if p_type = 'sale' and p ? 'bottleCode' then
    return vendor_record_sale(p || jsonb_build_object('id', coalesce(p->>'id', p_id)));

  elsif p_type = 'sale' and p ? 'accessory' then
    select * into v_eq from equipment where site_id = v_me.site_id and code = p->>'accessory' for update;
    if v_eq.id is null then return jsonb_build_object('ok', false, 'message', 'Article inconnu'); end if;
    insert into accessory_sales (client_id, site_id, vendor_id, equipment_id, quantity, amount, sold_at)
    values (p_id, v_me.site_id, v_me.id, v_eq.id, 1, v_eq.unit_price, coalesce((p->>'at')::timestamptz, now()))
    on conflict (client_id) do nothing;
    if found then
      update equipment set quantity = greatest(0, quantity - 1), updated_at = now() where id = v_eq.id;
      if v_eq.unit_price is not null then
        insert into payments (method, amount, kind, collected_by, site_id)
        values ('especes', v_eq.unit_price, 'accessoire', v_me.id, v_me.site_id);
      end if;
    end if;
    return jsonb_build_object('ok', true);

  elsif p_type = 'sale' and p ? 'closeDay' then
    insert into day_closures (client_id, site_id, vendor_id, sales_count, total, cash, stock, closed_at)
    values (p_id, v_me.site_id, v_me.id, (p->>'sales')::integer, (p->>'total')::integer,
            (p->>'cash')::integer, p->'stock', coalesce((p->>'at')::timestamptz, now()))
    on conflict (client_id) do nothing;
    -- Écart entre le stock déclaré par le téléphone et le stock du back-office
    update day_closures d set stock_gap =
      abs(coalesce((p->'stock'->>'full6')::integer, 0) - s.full_6)
      + abs(coalesce((p->'stock'->>'full12')::integer, 0) - s.full_12)
      from site_stock s where d.client_id = p_id and s.site_id = d.site_id;
    return jsonb_build_object('ok', true);

  elsif p_type = 'restock' and p ? 'ref' then
    return vendor_receive_restock(p);

  elsif p_type = 'restock' and (p->>'request')::boolean is true then
    insert into restock_requests (client_id, site_id, format, quantity, requested_by)
    values (p_id, v_me.site_id, to_format(p->>'format'), coalesce((p->>'qty')::integer, 10), v_me.id)
    on conflict (client_id) do nothing;
    return jsonb_build_object('ok', true);

  elsif p_type = 'restock' and p ? 'equipment' then
    update equipment set ok = false, updated_at = now()
     where site_id = v_me.site_id and code = p->>'equipment' and kind = 'fixe';
    if not exists (select 1 from complaints where description like '[' || p_id || ']%') then
      insert into complaints (site_id, type, description, status)
      values (v_me.site_id, 'materiel', '[' || p_id || '] ' || (p->>'equipment') || ' : ' || coalesce(p->>'note', ''), 'ouvert');
    end if;
    return jsonb_build_object('ok', true);

  -- Heures d'ouverture du point de vente : {open: '07:00', close: '20:00'}
  elsif p_type = 'hours' then
    return vendor_set_hours(p->>'open', p->>'close');

  -- Achat au point de vente : remise de la commande au client {ref}
  elsif p_type = 'handover' then
    return vendor_hand_over(p->>'ref');

  -- ===== Client : commande préparée (éventuellement hors ligne) =========
  elsif p_type = 'order' then
    if exists (select 1 from orders where client_ref = p_id) then
      return jsonb_build_object('ok', true, 'duplicate', true,
                                'ref', (select ref from orders where client_ref = p_id));
    end if;
    v_customer := coalesce(current_customer_id(), upsert_customer(coalesce(v_me.phone, p->>'phone'), v_me.full_name));
    -- Type : achat ou livraison, de gaz ou de matériel à remplacer (livraison de gaz par défaut)
    v_kind := case when p->>'kind' = 'materiel' then 'materiel' else 'gaz' end;
    v_mode := case when p->>'mode' = 'achat' then 'achat' else 'livraison' end;
    if nullif(p->>'site', '') is not null then
      select id into v_site from sites where code = p->>'site';
      if v_site is null then return jsonb_build_object('ok', false, 'message', 'Point de vente inconnu'); end if;
    end if;
    if v_mode = 'achat' and v_site is null then
      return jsonb_build_object('ok', false, 'message', 'Achat : choisissez le point de vente où vous passerez');
    end if;
    select * into v_price from prices where format = coalesce(to_format(p->>'format'), 'kg12');
    if v_kind = 'materiel' then
      -- Le prix du matériel est celui du point de vente (ou le moins cher du réseau pour une livraison)
      v_qty := greatest(1, least(coalesce((p->>'qty')::integer, 1), 20));
      select * into v_eq from equipment
       where code = p->>'item' and kind = 'accessoire' and unit_price is not null
         and (v_site is null or site_id = v_site)
       order by unit_price limit 1;
      if v_eq.id is null then
        return jsonb_build_object('ok', false, 'message', 'Matériel inconnu ou indisponible dans ce point de vente');
      end if;
      v_amount := v_eq.unit_price * v_qty;
      v_item_name := coalesce(nullif(p->>'itemName', ''), v_eq.name);
    else
      v_qty := 1;
      v_amount := v_price.refill_price;
    end if;
    insert into orders (client_ref, customer_id, address_text, landmark, channel, format, slot, payment,
                        amount, created_by, created_at, kind, mode, item_code, item_name, item_qty, site_id)
    values (p_id, v_customer, p->>'address', p->>'landmark', 'app', coalesce(to_format(p->>'format'), 'kg12'),
            p->>'slot', to_payment(p->>'payment'), v_amount, v_me.id,
            coalesce((p->>'createdAt')::timestamptz, now()),
            v_kind, v_mode, case when v_kind = 'materiel' then v_eq.code end, v_item_name, v_qty, v_site)
    returning * into v_order;
    return jsonb_build_object('ok', true, 'ref', v_order.ref, 'order_id', v_order.id);

  -- ===== Livreur ======================================================
  elsif p_type = 'delivery' then
    select * into v_order from orders where ref = p->>'ref' and driver_id = v_me.id for update;
    if v_order.id is null then return jsonb_build_object('ok', false, 'message', 'Course inconnue'); end if;

    if p ? 'failed' then
      update orders set status = 'echec', failure_reason = p->>'failed' where id = v_order.id;
      return jsonb_build_object('ok', true);
    end if;
    if v_order.status in ('livree', 'cloturee') then
      return jsonb_build_object('ok', true, 'duplicate', true);
    end if;
    -- Matériel : pas de bouteille ni de pesée, la commande est close à la remise
    if v_order.kind = 'materiel' then
      if v_order.site_id is not null then
        update equipment set quantity = greatest(0, quantity - v_order.item_qty), updated_at = now()
         where site_id = v_order.site_id and code = v_order.item_code;
      end if;
      update orders set status = 'cloturee', paid = true, receipt_sent = true,
                        delivered_at = coalesce((p->>'at')::timestamptz, now()), closed_at = now()
       where id = v_order.id;
      insert into payments (order_id, method, amount, kind, collected_by, site_id)
      values (v_order.id, coalesce(to_payment(p->>'payment'), v_order.payment), v_order.amount,
              'accessoire', v_me.id, v_order.site_id);
      return jsonb_build_object('ok', true);
    end if;
    -- Blocage volontaire : le poids est obligatoire
    if nullif(p->>'weight', '') is null then
      return jsonb_build_object('ok', false, 'message', 'Livraison refusée : poids non saisi');
    end if;

    v_bottle := nullif(upper(coalesce(p->>'bottle', '')), '');
    v_empty := nullif(upper(coalesce(p->>'empty', '')), '');
    if v_bottle is not null then
      -- La bouteille quitte le stock du dépôt où elle a été scannée
      select site_id into v_site from bottles where serial = v_bottle and status = 'depot' and is_full;
      if v_site is not null then
        perform stock_add(v_site, format_of_serial(v_bottle), -1, 0);
      end if;
      insert into bottles (serial, format, status, is_full, customer_id, last_weight, last_weighed_at)
      values (v_bottle, format_of_serial(v_bottle), 'client', true, v_order.customer_id,
              (p->>'weight')::numeric, now())
      on conflict (serial) do update set status = 'client', site_id = null, is_full = true,
        customer_id = v_order.customer_id, last_weight = (p->>'weight')::numeric,
        last_weighed_at = now(), updated_at = now();
      insert into bottle_movements (serial, kind, customer_id, ref, weight, by_profile)
      values (v_bottle, 'livraison', v_order.customer_id, v_order.ref, (p->>'weight')::numeric, v_me.id);
    end if;
    if v_empty is not null and v_empty ~ '^BLU-(06K|12K)-[0-9]{6}$' then
      insert into bottles (serial, format, status, is_full)
      values (v_empty, format_of_serial(v_empty), 'transit', false)
      on conflict (serial) do update set status = 'transit', is_full = false, customer_id = null,
        site_id = null, updated_at = now();
      insert into bottle_movements (serial, kind, customer_id, ref, by_profile)
      values (v_empty, 'reprise_vide', v_order.customer_id, v_order.ref, v_me.id);
    end if;

    update orders set status = 'livree', bottle_serial = coalesce(v_bottle, bottle_serial),
                      weighed_kg = (p->>'weight')::numeric, safety = p->'safety', empty_serial = v_empty,
                      paid = true, receipt_sent = true,
                      delivered_at = coalesce((p->>'at')::timestamptz, now())
     where id = v_order.id;
    insert into payments (order_id, method, amount, kind, collected_by)
    values (v_order.id, coalesce(to_payment(p->>'payment'), v_order.payment), v_order.amount, 'vente', v_me.id);
    return jsonb_build_object('ok', true);
  end if;

  return jsonb_build_object('ok', false, 'message', 'Type d''envoi inconnu : ' || p_type);
end $$;

-- État du téléphone (en ligne, envois en attente) pour le dashboard
create or replace function public.device_heartbeat(p_online boolean, p_pending integer,
                                                   p_app_version text default null, p_device text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_me profiles;
begin
  select * into v_me from profiles where auth_user_id = auth.uid();
  if v_me.id is null then return; end if;
  if v_me.is_online is distinct from p_online then
    insert into sync_log (profile_id, site_id, event, detail)
    values (v_me.id, v_me.site_id, case when p_online then 'reseau_retrouve' else 'reseau_perdu' end,
            p_pending || ' envoi(s) en attente');
  end if;
  update profiles set is_online = p_online, pending_count = greatest(0, p_pending),
                      last_seen_at = now(), app_version = coalesce(p_app_version, app_version),
                      device = coalesce(p_device, device)
   where id = v_me.id;
end $$;

-- Données de travail du téléphone selon le rôle
create or replace function public.my_workspace()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_me profiles; v_res jsonb;
begin
  select * into v_me from profiles where auth_user_id = auth.uid() and active;
  if v_me.id is null then return null; end if;
  v_res := jsonb_build_object('profile', to_jsonb(v_me) - 'auth_user_id',
                              'prices', (select jsonb_agg(to_jsonb(x)) from prices x));
  if v_me.role = 'vendeur' then
    v_res := v_res || jsonb_build_object(
      'site', (select to_jsonb(s) from sites s where s.id = v_me.site_id),
      'stock', (select to_jsonb(st) from site_stock st where st.site_id = v_me.site_id),
      'full_serials', (select coalesce(jsonb_agg(serial), '[]') from bottles
                        where site_id = v_me.site_id and status = 'depot' and is_full),
      'equipment', (select coalesce(jsonb_agg(to_jsonb(e) order by e.kind, e.name), '[]')
                      from equipment e where e.site_id = v_me.site_id),
      'restocks', (select coalesce(jsonb_agg(jsonb_build_object(
                      'ref', r.ref, 'from', fs.name, 'driver', r.driver_name, 'format', r.format,
                      'expected', (select jsonb_agg(serial) from restock_items i where i.restock_id = r.id))), '[]')
                    from restocks r left join sites fs on fs.id = r.from_site
                   where r.to_site = v_me.site_id and r.status = 'en_route'));
  elsif v_me.role = 'livreur' then
    v_res := v_res || jsonb_build_object('courses', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'ref', o.ref, 'status', o.status, 'format', o.format, 'slot', o.slot, 'payment', o.payment,
        'amount', o.amount, 'client', c.full_name, 'phone', c.phone,
        'client_since', c.created_at,
        'client_orders', (select count(*) from orders x where x.customer_id = c.id),
        'area', coalesce(a.area, o.address_text), 'landmark', coalesce(a.landmark, o.landmark),
        'note', c.notes, 'bottle', o.bottle_serial,
        'kind', o.kind, 'mode', o.mode, 'item_code', o.item_code, 'item_name', o.item_name,
        'item_qty', o.item_qty) order by o.slot nulls last, o.created_at), '[]')
      from orders o join customers c on c.id = o.customer_id
      left join addresses a on a.id = o.address_id
      where o.driver_id = v_me.id and o.mode = 'livraison' and o.status in ('affectee', 'preparee', 'en_route')));
  elsif v_me.role = 'client' then
    v_res := v_res || jsonb_build_object(
      'orders', (select coalesce(jsonb_agg(to_jsonb(o) order by o.created_at desc), '[]')
                   from orders o where o.customer_id = current_customer_id()),
      'bottle', (select to_jsonb(b) from bottles b where b.customer_id = current_customer_id()
                  order by updated_at desc limit 1));
  end if;
  return v_res;
end $$;

-- Ces fonctions exigent un utilisateur connecté
revoke execute on function public.vendor_record_sale(jsonb) from public, anon;
revoke execute on function public.vendor_receive_restock(jsonb) from public, anon;
revoke execute on function public.vendor_hand_over(text) from public, anon;
revoke execute on function public.app_sync(text, text, jsonb) from public, anon;
revoke execute on function public.device_heartbeat(boolean, integer, text, text) from public, anon;
revoke execute on function public.my_workspace() from public, anon;
revoke execute on function public.stock_add(uuid, bottle_format, integer, integer) from public, anon, authenticated;
revoke execute on function public.upsert_customer(text, text) from public, anon, authenticated;
grant execute on function public.vendor_record_sale(jsonb) to authenticated;
grant execute on function public.vendor_receive_restock(jsonb) to authenticated;
grant execute on function public.vendor_hand_over(text) to authenticated;
grant execute on function public.app_sync(text, text, jsonb) to authenticated;
grant execute on function public.device_heartbeat(boolean, integer, text, text) to authenticated;
grant execute on function public.my_workspace() to authenticated;

-- >>> 20261129000003_views.sql
-- =====================================================================
-- blue energy · vues du dashboard
-- security_invoker : les vues respectent la sécurité par rôle (RLS).
-- =====================================================================

-- File d'attente des commandes, tous canaux confondus
-- (o.* suit les colonnes de orders : la vue est recréée pour prendre les nouvelles)
drop view if exists public.v_orders;
create view public.v_orders with (security_invoker = true) as
select o.*,
       c.full_name as customer_name, c.phone as customer_phone, c.is_b2b,
       coalesce(a.area, o.address_text) as area,
       coalesce(a.landmark, o.landmark) as place,
       d.full_name as driver_name,
       extract(epoch from (coalesce(o.delivered_at, now()) - o.created_at)) / 60 as minutes_open
  from public.orders o
  join public.customers c on c.id = o.customer_id
  left join public.addresses a on a.id = o.address_id
  left join public.profiles d on d.id = o.driver_id;

-- Livreurs et leur journée
drop view if exists public.v_kpis, public.v_vendors, public.v_drivers;
create or replace view public.v_drivers with (security_invoker = true) as
select p.id, p.full_name, p.phone, p.vehicle, p.active,
       -- sans signe de vie depuis 10 minutes, le téléphone est considéré hors ligne
       case when p.last_seen_at < now() - interval '10 minutes' then false else p.is_online end as is_online,
       p.last_seen_at, p.pending_count,
       count(o.*) filter (where o.created_at::date = current_date) as courses_today,
       count(o.*) filter (where o.status in ('livree', 'cloturee') and o.delivered_at::date = current_date) as delivered_today,
       count(o.*) filter (where o.status in ('affectee', 'preparee', 'en_route')) as in_progress,
       count(o.*) filter (where o.status in ('livree', 'cloturee') and o.weighed_kg is not null
                          and o.delivered_at::date = current_date) as weighed_today,
       coalesce((select sum(pay.amount) from public.payments pay
                  where pay.collected_by = p.id and pay.method = 'especes' and not pay.reconciled), 0) as cash_to_reconcile,
       round(avg(extract(epoch from (o.delivered_at - o.created_at)) / 60)
             filter (where o.delivered_at::date = current_date and o.delivered_at > o.created_at)) as avg_minutes
  from public.profiles p
  left join public.orders o on o.driver_id = p.id
 where p.role = 'livreur'
 group by p.id;

-- Vendeurs et points de vente : stock, matériel, ventes du jour, synchro
create or replace view public.v_vendors with (security_invoker = true) as
select p.id, p.full_name, p.phone, p.active,
       case when p.last_seen_at < now() - interval '10 minutes' then false else p.is_online end as is_online,
       p.last_seen_at, p.pending_count,
       p.app_version, p.device, p.created_at,
       s.id as site_id, s.code as site_code, s.name as site_name, s.kind as site_kind, s.is_open,
       s.capacity_6, s.capacity_12, s.threshold_6, s.threshold_12,
       st.full_6, st.full_12, st.empty_6, st.empty_12, st.updated_at as stock_updated_at,
       (select count(*) from public.vendor_sales v
         where v.vendor_id = p.id and v.status = 'acceptee' and v.scanned_at::date = current_date) as sales_today,
       (select coalesce(sum(v.amount), 0) from public.vendor_sales v
         where v.vendor_id = p.id and v.status = 'acceptee' and v.scanned_at::date = current_date) as revenue_today,
       (select count(*) from public.vendor_sales v
         where v.vendor_id = p.id and v.offline and v.scanned_at::date = current_date) as offline_today,
       (select max(v.received_at) from public.vendor_sales v where v.vendor_id = p.id) as last_sale_received,
       greatest(p.last_seen_at, (select max(v.received_at) from public.vendor_sales v where v.vendor_id = p.id)) as last_sync,
       (select count(*) from public.equipment e where e.site_id = s.id
         and ((e.kind = 'fixe' and not e.ok) or (e.kind = 'accessoire' and e.quantity < e.threshold))) as equipment_alerts,
       (select string_agg(e.name, ', ') from public.equipment e where e.site_id = s.id
         and ((e.kind = 'fixe' and not e.ok) or (e.kind = 'accessoire' and e.quantity < e.threshold))) as equipment_alert_names,
       (st.full_6 < s.threshold_6)::int + (st.full_12 < s.threshold_12)::int as stock_alerts
  from public.profiles p
  join public.sites s on s.id = p.site_id
  left join public.site_stock st on st.site_id = s.id
 where p.role = 'vendeur';

-- Ventes scannées, avec vendeur et site
create or replace view public.v_vendor_sales with (security_invoker = true) as
select v.*, p.full_name as vendor_name, s.name as site_name
  from public.vendor_sales v
  join public.profiles p on p.id = v.vendor_id
  join public.sites s on s.id = v.site_id;

-- Sites avec leur stock
drop view if exists public.v_sites;
create view public.v_sites with (security_invoker = true) as
select s.*, st.full_6, st.full_12, st.empty_6, st.empty_12, st.updated_at as stock_updated_at,
       (select full_name from public.profiles p where p.site_id = s.id and p.role = 'vendeur' and p.active limit 1) as vendor_name,
       (select count(*) from public.bottles b where b.site_id = s.id) as bottles_tracked
  from public.sites s
  left join public.site_stock st on st.site_id = s.id;

-- Clients : fiche unique, consommation et recharge prédite
-- (moyenne mobile sur les trois derniers intervalles entre recharges)
create or replace view public.v_customers with (security_invoker = true) as
with hist as (
  select o.customer_id, o.delivered_at,
         o.delivered_at - lag(o.delivered_at) over (partition by o.customer_id order by o.delivered_at) as gap,
         row_number() over (partition by o.customer_id order by o.delivered_at desc) as rn
    from public.orders o where o.delivered_at is not null
)
select c.*,
       (select count(*) from public.orders o where o.customer_id = c.id) as orders_count,
       (select max(o.created_at) from public.orders o where o.customer_id = c.id) as last_order_at,
       (select max(delivered_at) from hist h where h.customer_id = c.id) as last_delivery,
       (select max(delivered_at) from hist h where h.customer_id = c.id)
         + (select avg(gap) from hist h where h.customer_id = c.id and h.rn <= 3 and gap is not null) as predicted_refill,
       (select string_agg(distinct o.channel::text, ', ') from public.orders o where o.customer_id = c.id) as channels,
       (select a.area from public.addresses a where a.customer_id = c.id order by a.created_at limit 1) as area
  from public.customers c;

-- Indicateurs du jour
create or replace view public.v_kpis with (security_invoker = true) as
select
  (select count(*) from public.orders where created_at::date = current_date) as orders_today,
  (select count(*) from public.orders where status in ('recue', 'echec')) as orders_waiting,
  (select count(*) from public.orders where status in ('affectee', 'preparee', 'en_route')) as orders_in_progress,
  (select count(*) from public.orders where status in ('livree', 'cloturee') and delivered_at::date = current_date) as delivered_today,
  (select round(avg(extract(epoch from (delivered_at - created_at)) / 60))
     from public.orders where delivered_at::date = current_date and delivered_at > created_at) as avg_delivery_minutes,
  (select case when count(*) = 0 then 100
               else round(100.0 * count(*) filter (where weighed_kg is not null) / count(*)) end
     from public.orders where status in ('livree', 'cloturee') and delivered_at::date = current_date) as weighed_pct,
  (select count(*) from public.complaints where type = 'fuite' and status <> 'resolu') as emergencies_open,
  (select count(*) from public.complaints where status <> 'resolu') as complaints_open,
  (select coalesce(sum(amount), 0) from public.payments where method = 'especes' and not reconciled) as cash_to_reconcile,
  (select count(*) from public.vendor_sales where status = 'acceptee' and scanned_at::date = current_date) as counter_sales_today,
  (select coalesce(sum(amount), 0) from public.vendor_sales where status = 'acceptee' and scanned_at::date = current_date) as counter_revenue_today,
  (select coalesce(sum(amount), 0) from public.payments where created_at::date = current_date) as revenue_today,
  (select coalesce(sum(pending_count), 0) from public.profiles where role = 'vendeur' and active) as pending_sync,
  (select count(*) from public.profiles where role = 'vendeur' and active
      and (is_online is false or last_seen_at < now() - interval '10 minutes')) as vendors_offline,
  (select count(*) from public.v_vendors where stock_alerts > 0 or equipment_alerts > 0) as sites_with_alerts,
  (select count(*) from public.bottles where status = 'client'
      and updated_at < now() - interval '90 days') as bottles_not_returned_90d;

grant select on public.v_orders, public.v_drivers, public.v_vendors, public.v_vendor_sales,
                public.v_sites, public.v_customers, public.v_kpis to authenticated;
grant select on public.v_sites to anon;

-- >>> 20261206000001_notifications.sql
-- =====================================================================
-- blue energy · notifications (client, livreur, vendeur)
--
-- Chaque événement du back-office crée une ligne dans `notifications`
-- pour la personne concernée. L'application la récupère (my_notifications),
-- l'affiche en bannière / notification du téléphone et la marque lue.
--
-- Règle : on ne prévient jamais quelqu'un de sa propre action (l'application
-- l'affiche déjà elle-même), sauf demande explicite (p_self).
-- Ajoute aussi l'annulation de commande par le client (statut 'annulee').
-- =====================================================================

-- Annulation d'une commande (client ou dispatch)
alter type public.order_status add value if not exists 'annulee';

-- ---------------------------------------------------------------------
-- Table
-- `kind` reprend les noms de l'application : orderConfirmed, orderAssigned,
-- orderPrepared, orderOnTheWay, orderDelivered, orderClosed, orderCancelled,
-- orderFailed, courseAssigned, courseCancelled, saleRejected, lowStock,
-- restockOnTheWay, restockReceived, stockGap, message, info…
-- ---------------------------------------------------------------------
create table if not exists public.notifications (
  id bigint generated always as identity primary key,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null,
  title text not null,
  body text,
  ref text,                        -- commande, course, bon de réassort…
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists notifications_profile_idx
  on public.notifications (profile_id, created_at desc);

alter table public.notifications enable row level security;

drop policy if exists staff_read on public.notifications;
drop policy if exists self_read on public.notifications;
drop policy if exists self_update on public.notifications;
create policy staff_read on public.notifications for select to authenticated
  using (public.is_staff());
create policy self_read on public.notifications for select to authenticated
  using (profile_id = public.current_profile_id());
create policy self_update on public.notifications for update to authenticated
  using (profile_id = public.current_profile_id())
  with check (profile_id = public.current_profile_id());

-- Écriture : uniquement par les fonctions ci-dessous. L'utilisateur ne peut que marquer « lu ».
revoke all on public.notifications from anon;
revoke insert, update, delete on public.notifications from authenticated;
grant select on public.notifications to authenticated;
grant update (read_at) on public.notifications to authenticated;

do $$
begin
  if not exists (select 1 from pg_publication_tables
                  where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'notifications') then
    alter publication supabase_realtime add table public.notifications;
  end if;
end $$;

-- ---------------------------------------------------------------------
-- Outils d'envoi
-- ---------------------------------------------------------------------
create or replace function public.notify_profile(
  p_profile uuid, p_kind text, p_title text, p_body text default null,
  p_ref text default null, p_self boolean default false)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_profile is null then return; end if;
  -- l'auteur de l'action la voit déjà dans l'application
  if not p_self and p_profile is not distinct from public.current_profile_id() then return; end if;
  insert into notifications (profile_id, kind, title, body, ref)
  values (p_profile, p_kind, p_title, p_body, p_ref);
end $$;

create or replace function public.notify_site_vendors(
  p_site uuid, p_kind text, p_title text, p_body text default null, p_ref text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v uuid;
begin
  for v in select id from profiles where role = 'vendeur' and active and site_id = p_site loop
    perform public.notify_profile(v, p_kind, p_title, p_body, p_ref);
  end loop;
end $$;

create or replace function public.format_label(f bottle_format) returns text
language sql immutable as $$ select case f when 'kg6' then '6 kg' else '12 kg' end $$;

-- « Livraison de gaz », « Achat de gaz », « Livraison de matériel », « Achat de matériel »
create or replace function public.order_type_label(p_kind text, p_mode text) returns text
language sql immutable as $$
  select case when p_mode = 'achat' then 'Achat' else 'Livraison' end
         || ' de ' || case when p_kind = 'materiel' then 'matériel' else 'gaz' end
$$;

-- Ce qui est commandé : « Recharge 12 kg », « Gaz 6 kg », « Détendeur × 2 »
create or replace function public.order_what(p_kind text, p_mode text, p_format bottle_format,
                                             p_item_name text, p_qty integer) returns text
language sql immutable as $$
  select case when p_kind = 'materiel'
              then coalesce(p_item_name, 'Matériel') || case when coalesce(p_qty, 1) > 1 then ' × ' || p_qty else '' end
              else case when p_mode = 'achat' then 'Gaz ' else 'Recharge ' end || format_label(p_format) end
$$;

revoke execute on function public.notify_profile(uuid, text, text, text, text, boolean) from public, anon, authenticated;
revoke execute on function public.notify_site_vendors(uuid, text, text, text, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- Commandes : client (statuts) et livreur (course affectée, retirée, annulée)
-- ---------------------------------------------------------------------
create or replace function public.notify_order_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_client uuid;
  v_status text := new.status::text;
  v_driver_name text;
  v_who text;
  v_area text;
  v_open text[] := array['affectee', 'preparee', 'en_route'];
  v_what text := order_what(new.kind, new.mode, new.format, new.item_name, new.item_qty);
begin
  select profile_id into v_client from customers where id = new.customer_id;

  if tg_op = 'INSERT' then
    -- commande prise par WhatsApp ou téléphone : le client de l'app est prévenu
    if new.kind = 'gaz' and new.mode = 'livraison' then
      perform notify_profile(v_client, 'orderConfirmed', 'Commande confirmée',
        'Votre commande ' || new.ref || ' (' || format_label(new.format) || ') est bien reçue. Un livreur va vous être affecté.',
        new.ref);
    else
      perform notify_profile(v_client, 'orderConfirmed', 'Commande confirmée',
        order_type_label(new.kind, new.mode) || ' ' || new.ref || ' (' || v_what || ') bien reçue. '
        || case when new.mode = 'achat' then 'Nous vous prévenons dès qu''elle est prête à retirer.'
                else 'Un livreur va vous être affecté.' end,
        new.ref);
    end if;
    return new;
  end if;

  -- Livreur : course affectée ou retirée
  if new.driver_id is distinct from old.driver_id then
    if new.driver_id is not null and v_status = any (v_open) then
      select coalesce(c.full_name, 'Client') into v_who from customers c where c.id = new.customer_id;
      select coalesce(a.area, new.address_text, 'adresse à confirmer') into v_area
        from (select 1) x left join addresses a on a.id = new.address_id;
      perform notify_profile(new.driver_id, 'courseAssigned', 'Nouvelle course',
        new.ref || ' · ' || v_who || ' (' || v_area || ')' || coalesce(', créneau ' || new.slot, '')
        || case when new.kind = 'materiel' then ' · ' || order_type_label(new.kind, new.mode) || ' : ' || v_what else '' end,
        new.ref);
    end if;
    if old.driver_id is not null and old.status::text = any (v_open) then
      perform notify_profile(old.driver_id, 'courseCancelled', 'Course retirée',
        new.ref || ' a été réaffectée par le dispatch.', new.ref);
    end if;
  end if;

  if new.status is distinct from old.status then
    select full_name into v_driver_name from profiles where id = new.driver_id;

    if v_status = 'affectee' then
      perform notify_profile(v_client, 'orderAssigned', 'Livreur affecté',
        coalesce(v_driver_name, 'Un livreur') || ' va préparer votre commande ' || new.ref || '.', new.ref);
    elsif v_status = 'preparee' and new.mode = 'achat' then
      perform notify_profile(v_client, 'orderPrepared', 'Commande prête à retirer',
        v_what || ' vous attend au point de vente. Présentez le numéro ' || new.ref || '.', new.ref);
    elsif v_status = 'preparee' and new.kind = 'materiel' then
      perform notify_profile(v_client, 'orderPrepared', 'Matériel préparé',
        v_what || ' est prêt à partir.', new.ref);
    elsif v_status = 'preparee' then
      perform notify_profile(v_client, 'orderPrepared', 'Bouteille préparée',
        'Votre ' || format_label(new.format) || coalesce(' (' || new.bottle_serial || ')', '') || ' est prête à partir.', new.ref);
    elsif v_status = 'en_route' then
      perform notify_profile(v_client, 'orderOnTheWay', 'Votre livreur est en route',
        coalesce(v_driver_name, 'Le livreur') || ' est en chemin avec votre commande ' || new.ref || '.', new.ref);
    elsif v_status = 'livree' then
      perform notify_profile(v_client, 'orderDelivered', 'Livraison effectuée',
        'Bouteille pesée : ' || coalesce(replace(new.weighed_kg::text, '.', ','), '?') || ' kg. Scannez la collerette pour confirmer.', new.ref);
    elsif v_status = 'cloturee' and new.mode = 'achat' then
      perform notify_profile(v_client, 'orderClosed', 'Merci !',
        v_what || ' remis. Votre reçu vous est envoyé par WhatsApp.', new.ref);
    elsif v_status = 'cloturee' and new.kind = 'materiel' then
      perform notify_profile(v_client, 'orderClosed', 'Matériel livré',
        v_what || ' livré. Votre reçu vous est envoyé par WhatsApp.', new.ref);
    elsif v_status = 'cloturee' then
      perform notify_profile(v_client, 'orderClosed', 'Merci !',
        'Livraison de ' || new.ref || ' confirmée. Votre reçu vous est envoyé par WhatsApp.', new.ref);
    elsif v_status = 'echec' then
      perform notify_profile(v_client, 'orderFailed', 'Livraison non aboutie',
        coalesce(new.failure_reason || '. ', '') || 'Le dispatch vous rappelle pour reprogrammer.', new.ref);
    elsif v_status = 'annulee' then
      perform notify_profile(v_client, 'orderCancelled', 'Commande annulée',
        'Votre commande ' || new.ref || ' est annulée. Aucun paiement n''est demandé.', new.ref);
      if new.driver_id is not distinct from old.driver_id then
        perform notify_profile(new.driver_id, 'courseCancelled', 'Course annulée',
          new.ref || ' : le client a annulé sa commande. Elle est retirée de votre liste.', new.ref);
      end if;
    end if;
  end if;
  return new;
end $$;

drop trigger if exists on_order_notify on public.orders;
create trigger on_order_notify after insert or update of status, driver_id on public.orders
  for each row execute function public.notify_order_change();

-- ---------------------------------------------------------------------
-- Vendeur : vente refusée après coup, réassort, demande, stock bas, écart
-- ---------------------------------------------------------------------
create or replace function public.notify_sale_change() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.status = 'acceptee' and new.status = 'refusee' then
    perform notify_profile(new.vendor_id, 'saleRejected', 'Vente refusée par le dashboard',
      new.bottle_serial || coalesce(' : ' || new.reject_reason, ''), new.bottle_serial);
  end if;
  return new;
end $$;

drop trigger if exists on_sale_notify on public.vendor_sales;
create trigger on_sale_notify after update of status on public.vendor_sales
  for each row execute function public.notify_sale_change();

create or replace function public.notify_restock_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_from text;
begin
  if tg_op = 'INSERT' then
    select name into v_from from sites where id = new.from_site;
    perform notify_site_vendors(new.to_site, 'restockOnTheWay', 'Réassort en route',
      new.ref || ' · bouteilles ' || format_label(new.format) || coalesce(' depuis ' || v_from, '')
        || coalesce(' avec ' || new.driver_name, '') || '. Scannez-les à l''arrivée.', new.ref);
  elsif new.status is distinct from old.status and new.status in ('recu', 'incomplet') then
    perform notify_site_vendors(new.to_site, 'restockReceived',
      case new.status when 'recu' then 'Réassort réceptionné' else 'Réassort incomplet' end,
      new.ref || ' enregistré dans le stock du point de vente.', new.ref);
  end if;
  return new;
end $$;

drop trigger if exists on_restock_notify on public.restocks;
create trigger on_restock_notify after insert or update of status on public.restocks
  for each row execute function public.notify_restock_change();

create or replace function public.notify_restock_request_change() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status is distinct from old.status then
    if new.status = 'planifiee' then
      perform notify_site_vendors(new.site_id, 'restockRequested', 'Réassort planifié',
        'Votre demande de ' || new.quantity || ' bouteilles ' || format_label(new.format) || ' est planifiée.');
    elsif new.status = 'livree' then
      perform notify_site_vendors(new.site_id, 'restockOnTheWay', 'Réassort livré',
        'Votre demande de ' || new.quantity || ' bouteilles ' || format_label(new.format) || ' est livrée.');
    elsif new.status = 'annulee' then
      perform notify_site_vendors(new.site_id, 'info', 'Demande de réassort annulée',
        'Votre demande de ' || new.quantity || ' bouteilles ' || format_label(new.format) || ' a été annulée. Contactez le dispatch.');
    end if;
  end if;
  return new;
end $$;

drop trigger if exists on_restock_request_notify on public.restock_requests;
create trigger on_restock_request_notify after update of status on public.restock_requests
  for each row execute function public.notify_restock_request_change();

-- Stock qui passe sous le seuil d'alerte du site
create or replace function public.notify_stock_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_site sites;
begin
  select * into v_site from sites where id = new.site_id;
  if old.full_6 >= v_site.threshold_6 and new.full_6 < v_site.threshold_6 then
    perform notify_site_vendors(new.site_id, 'lowStock', 'Stock bas · 6 kg',
      new.full_6 || ' pleine(s) restante(s), seuil ' || v_site.threshold_6 || '. Demandez un réassort.');
  end if;
  if old.full_12 >= v_site.threshold_12 and new.full_12 < v_site.threshold_12 then
    perform notify_site_vendors(new.site_id, 'lowStock', 'Stock bas · 12 kg',
      new.full_12 || ' pleine(s) restante(s), seuil ' || v_site.threshold_12 || '. Demandez un réassort.');
  end if;
  return new;
end $$;

drop trigger if exists on_stock_notify on public.site_stock;
create trigger on_stock_notify after update of full_6, full_12 on public.site_stock
  for each row execute function public.notify_stock_change();

-- Écart entre le stock compté par le vendeur et celui du back-office (le vendeur l'ignore : p_self)
create or replace function public.notify_closure_gap() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(new.stock_gap, 0) > 0 and new.stock_gap is distinct from old.stock_gap then
    perform notify_profile(new.vendor_id, 'stockGap', 'Écart de stock constaté',
      'La clôture montre ' || new.stock_gap || ' bouteille(s) de différence avec le dépôt. Recomptez avant la prochaine clôture.',
      null, true);
  end if;
  return new;
end $$;

drop trigger if exists on_closure_gap_notify on public.day_closures;
create trigger on_closure_gap_notify after update of stock_gap on public.day_closures
  for each row execute function public.notify_closure_gap();

-- ---------------------------------------------------------------------
-- Réclamations (client, point de vente) et messages
-- ---------------------------------------------------------------------
create or replace function public.notify_complaint_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_client uuid;
begin
  if new.status is distinct from old.status and new.status in ('en_cours', 'resolu') then
    select profile_id into v_client from customers where id = new.customer_id;
    perform notify_profile(v_client, 'info',
      case new.status when 'en_cours' then 'Signalement pris en charge' else 'Signalement résolu' end,
      case new.status when 'en_cours' then 'Un conseiller s''occupe de votre signalement.'
                      else 'Votre signalement est résolu. Merci de votre patience.' end,
      (select ref from orders where id = new.order_id));
    if new.type = 'materiel' and new.site_id is not null then
      perform notify_site_vendors(new.site_id, 'equipmentReported',
        case new.status when 'en_cours' then 'Signalement matériel pris en charge' else 'Signalement matériel résolu' end,
        coalesce(left(new.description, 120), 'Matériel du point de vente'));
    end if;
  end if;
  return new;
end $$;

drop trigger if exists on_complaint_notify on public.complaints;
create trigger on_complaint_notify after update of status on public.complaints
  for each row execute function public.notify_complaint_change();

-- Messages : fil commande (client ↔ livreur) et fil support (client ↔ dispatch)
create or replace function public.notify_message() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_order orders; v_customer customers; v_title text;
begin
  v_title := 'Message de ' || coalesce(new.sender_label, 'blue energy');
  if new.thread ~ '^order:[0-9a-fA-F-]{36}$' then
    select * into v_order from orders where id = substring(new.thread from 7)::uuid;
    if v_order.id is not null then
      perform notify_profile((select profile_id from customers where id = v_order.customer_id),
        'message', v_title, left(new.body, 140), v_order.ref);
      perform notify_profile(v_order.driver_id, 'message', v_title, left(new.body, 140), v_order.ref);
    end if;
  elsif new.thread ~ '^support:[0-9a-fA-F-]{36}$' then
    select * into v_customer from customers where id = substring(new.thread from 9)::uuid;
    if v_customer.id is not null then
      perform notify_profile(v_customer.profile_id, 'message', v_title, left(new.body, 140));
    end if;
  end if;
  return new;
end $$;

drop trigger if exists on_message_notify on public.messages;
create trigger on_message_notify after insert on public.messages
  for each row execute function public.notify_message();

-- ---------------------------------------------------------------------
-- Fonctions appelées par l'application
-- ---------------------------------------------------------------------
-- Mes notifications (les plus récentes d'abord), éventuellement depuis un instant donné
create or replace function public.my_notifications(p_since timestamptz default null)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(n) order by n.created_at desc), '[]'::jsonb)
    from (select id, kind, title, body, ref, created_at, read_at
            from notifications
           where profile_id = public.current_profile_id()
             and (p_since is null or created_at > p_since)
           order by created_at desc
           limit 100) n
$$;

-- Marque comme lues les notifications données (toutes si p_ids est vide)
create or replace function public.mark_notifications_read(p_ids bigint[] default null)
returns integer language plpgsql security definer set search_path = public as $$
declare v_n integer;
begin
  update notifications set read_at = now()
   where profile_id = public.current_profile_id() and read_at is null
     and (p_ids is null or id = any (p_ids));
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Annulation d'une commande : possible tant que la bouteille n'est pas préparée
create or replace function public.cancel_order(p_ref text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_order orders;
begin
  if public.current_profile_id() is null then
    raise exception 'Compte inconnu ou désactivé' using errcode = '42501';
  end if;
  select * into v_order from orders
   where ref = p_ref and (customer_id = public.current_customer_id() or public.is_staff())
   for update;
  if not found then
    return jsonb_build_object('ok', false, 'message', 'Commande inconnue');
  end if;
  if v_order.status::text = 'annulee' then
    return jsonb_build_object('ok', true, 'duplicate', true);
  end if;
  if v_order.status::text not in ('recue', 'affectee') then
    return jsonb_build_object('ok', false,
      'message', 'Commande déjà en préparation : annulation impossible. Appelez le dispatch.');
  end if;
  update orders set status = 'annulee' where id = v_order.id;
  return jsonb_build_object('ok', true);
end $$;

revoke execute on function public.my_notifications(timestamptz) from public, anon;
revoke execute on function public.mark_notifications_read(bigint[]) from public, anon;
revoke execute on function public.cancel_order(text) from public, anon;
grant execute on function public.my_notifications(timestamptz) to authenticated;
grant execute on function public.mark_notifications_read(bigint[]) to authenticated;
grant execute on function public.cancel_order(text) to authenticated;

-- >>> 20261207000001_vendor_orders.sql
-- =====================================================================
-- blue energy · espace vendeur : suivi des commandes du site et clients
-- Migration additive : à jouer après 20261206000001_notifications.sql.
--  * vendor_orders()      : commandes de clients rattachées au site du vendeur
--  * notify_site_order    : le vendeur du site est prévenu à chaque étape
--  * vendor_record_sale   : enregistre aussi le nom du client saisi au comptoir
-- =====================================================================

-- Vente : le nom du client (facultatif) alimente la fiche client
create or replace function public.vendor_record_sale(p jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_me profiles;
  v_client_id text := p->>'id';
  v_serial text := upper(trim(p->>'bottleCode'));
  v_format bottle_format;
  v_type sale_type := case when p->>'type' in ('firstBottle', 'premiere') then 'premiere'::sale_type else 'echange'::sale_type end;
  v_payment payment_method := to_payment(p->>'payment');
  v_scanned timestamptz := coalesce((p->>'scannedAt')::timestamptz, now());
  v_empty text := nullif(upper(trim(coalesce(p->>'emptyReturned', ''))), '');
  v_bottle bottles;
  v_price prices;
  v_amount integer;
  v_deposit integer := 0;
  v_customer uuid;
  v_sale uuid;
  v_reject text;
  v_existing vendor_sales;
begin
  select * into v_me from profiles where auth_user_id = auth.uid() and active;
  if v_me.id is null or v_me.role <> 'vendeur' or v_me.site_id is null then
    raise exception 'Réservé aux comptes vendeur rattachés à un site' using errcode = '42501';
  end if;
  if v_client_id is null or v_serial !~ '^BLU-(06K|12K)-[0-9]{6}$' then
    return jsonb_build_object('ok', false, 'message', 'QR de collerette invalide');
  end if;

  -- Idempotence : un envoi déjà reçu renvoie le même résultat
  select * into v_existing from vendor_sales where client_id = v_client_id;
  if found then
    return jsonb_build_object('ok', v_existing.status = 'acceptee', 'duplicate', true,
                              'sale_id', v_existing.id, 'message', v_existing.reject_reason);
  end if;

  v_format := format_of_serial(v_serial);
  select * into v_price from prices where format = v_format;
  select * into v_bottle from bottles where serial = v_serial for update;

  -- Contrôles automatiques
  if v_bottle.serial is not null and v_bottle.status = 'bloquee' then
    v_reject := 'Bouteille bloquée' || coalesce(' : ' || v_bottle.blocked_reason, '');
  elsif v_bottle.serial is not null and v_bottle.status = 'client' then
    v_reject := 'Bouteille déjà vendue ou chez un client';
  elsif v_bottle.serial is not null and v_bottle.status in ('perdue', 'reparation', 'remplissage') then
    v_reject := 'Bouteille non disponible à la vente (' || v_bottle.status || ')';
  end if;

  v_amount := coalesce((p->>'amount')::integer,
                       v_price.refill_price + case when v_type = 'premiere' then v_price.deposit else 0 end);
  if v_type = 'premiere' then v_deposit := coalesce(v_price.deposit, 0); end if;
  v_customer := upsert_customer(p->>'customerPhone', nullif(trim(p->>'customerName'), ''));

  insert into vendor_sales (client_id, site_id, vendor_id, bottle_serial, format, sale_type, payment,
                            amount, deposit_amount, empty_serial, customer_phone, customer_id,
                            scanned_at, status, reject_reason, unknown_for_site)
  values (v_client_id, v_me.site_id, v_me.id, v_serial, v_format, v_type, v_payment,
          v_amount, v_deposit, v_empty, normalize_phone(p->>'customerPhone'), v_customer,
          v_scanned,
          case when v_reject is null then 'acceptee'::sale_status else 'refusee'::sale_status end,
          v_reject,
          v_bottle.serial is null or v_bottle.site_id is distinct from v_me.site_id)
  returning id into v_sale;

  if v_reject is not null then
    insert into sync_log (profile_id, site_id, event, detail)
    values (v_me.id, v_me.site_id, 'vente_refusee', v_serial || ' · ' || v_reject);
    return jsonb_build_object('ok', false, 'sale_id', v_sale, 'message', v_reject);
  end if;

  -- La bouteille passe du site au client
  insert into bottles (serial, format, status, is_full, site_id, customer_id)
  values (v_serial, v_format, 'client', true, null, v_customer)
  on conflict (serial) do update
    set status = 'client', site_id = null, customer_id = v_customer, updated_at = now();
  insert into bottle_movements (serial, kind, from_site, customer_id, ref, at, by_profile)
  values (v_serial, 'vente', v_me.site_id, v_customer, v_client_id, v_scanned, v_me.id);
  perform stock_add(v_me.site_id, v_format, -1, case when v_type = 'echange' then 1 else 0 end);

  -- Le vide repris entre au site
  if v_empty is not null and v_empty ~ '^BLU-(06K|12K)-[0-9]{6}$' then
    insert into bottles (serial, format, status, is_full, site_id, customer_id)
    values (v_empty, format_of_serial(v_empty), 'depot', false, v_me.site_id, null)
    on conflict (serial) do update
      set status = 'depot', is_full = false, site_id = v_me.site_id, customer_id = null, updated_at = now();
    insert into bottle_movements (serial, kind, to_site, customer_id, ref, at, by_profile)
    values (v_empty, 'reprise_vide', v_me.site_id, v_customer, v_client_id, v_scanned, v_me.id);
  end if;

  -- Encaissement (la consigne est comptée à part)
  insert into payments (sale_id, method, amount, kind, collected_by, site_id, created_at)
  values (v_sale, v_payment, v_amount - v_deposit, 'vente', v_me.id, v_me.site_id, v_scanned);
  if v_deposit > 0 then
    insert into payments (sale_id, method, amount, kind, collected_by, site_id, created_at)
    values (v_sale, v_payment, v_deposit, 'consigne', v_me.id, v_me.site_id, v_scanned);
  end if;

  return jsonb_build_object('ok', true, 'sale_id', v_sale);
end $$;

-- ---------------------------------------------------------------------
-- Commandes du site (les plus récentes d'abord, 200 au plus)
-- Réservé aux comptes vendeur rattachés à un site. Le numéro est rendu sans indicatif.
-- ---------------------------------------------------------------------
create or replace function public.vendor_orders(p_since timestamptz default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_me profiles;
begin
  select * into v_me from profiles where auth_user_id = auth.uid() and active;
  if v_me.id is null or v_me.role <> 'vendeur' or v_me.site_id is null then
    raise exception 'Réservé aux comptes vendeur rattachés à un site' using errcode = '42501';
  end if;
  return (
    select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb)
      from (
        select o.ref, o.status, o.format, o.slot, o.payment, o.amount,
               c.full_name as client,
               regexp_replace(coalesce(c.phone, ''), '^224', '') as phone,
               coalesce(a.area, o.address_text) as area,
               coalesce(a.landmark, o.landmark) as landmark,
               d.full_name as driver,
               o.bottle_serial as bottle, o.weighed_kg,
               o.created_at, o.delivered_at,
               o.kind, o.mode, o.item_code, o.item_name, o.item_qty
          from orders o
          join customers c on c.id = o.customer_id
          left join addresses a on a.id = o.address_id
          left join profiles d on d.id = o.driver_id
         where o.site_id = v_me.site_id
           and (p_since is null or o.created_at > p_since or o.delivered_at > p_since)
         order by o.created_at desc
         limit 200
      ) x
  );
end $$;

revoke execute on function public.vendor_orders(timestamptz) from public, anon;
grant execute on function public.vendor_orders(timestamptz) to authenticated;

-- ---------------------------------------------------------------------
-- Vendeur du site : prévenu quand une commande lui est rattachée, puis à chaque étape
-- ---------------------------------------------------------------------
create or replace function public.notify_site_order() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_status text := new.status::text;
  v_who text;
  v_driver text;
  v_label text := order_type_label(new.kind, new.mode);
  v_what text := order_what(new.kind, new.mode, new.format, new.item_name, new.item_qty);
begin
  if new.site_id is null then return new; end if;
  select coalesce(full_name, 'Client') into v_who from customers where id = new.customer_id;
  select full_name into v_driver from profiles where id = new.driver_id;

  if tg_op = 'INSERT' or old.site_id is distinct from new.site_id then
    if new.kind = 'gaz' and new.mode = 'livraison' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Nouvelle commande',
        new.ref || ' : ' || v_who || ', ' || format_label(new.format) || coalesce(', créneau ' || new.slot, '') || '.',
        new.ref);
    else
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Nouvelle commande · ' || v_label,
        new.ref || ' : ' || v_who || ', ' || v_what
        || case when new.mode = 'achat' then ', passe la retirer' else '' end
        || coalesce(', ' || case when new.mode = 'achat' then 'vers ' else 'créneau ' end || new.slot, '') || '.',
        new.ref);
    end if;
    return new;
  end if;

  if new.status is distinct from old.status then
    if v_status = 'affectee' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Livreur affecté',
        new.ref || ' : ' || coalesce(v_driver, 'un livreur') || ' prend la commande de ' || v_who || '.', new.ref);
    elsif v_status = 'preparee' and new.mode = 'achat' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Commande à retirer',
        new.ref || ' : ' || v_what || ' attend ' || v_who || ' au point de vente.', new.ref);
    elsif v_status = 'preparee' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Commande préparée',
        new.ref || ' : la bouteille ' || format_label(new.format) || ' de ' || v_who || ' est prête.', new.ref);
    elsif v_status = 'en_route' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Commande en route',
        new.ref || ' : ' || coalesce(v_driver, 'le livreur') || ' est parti chez ' || v_who || '.', new.ref);
    elsif v_status = 'livree' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Commande livrée',
        new.ref || ' : ' || v_who || ' est livré(e).', new.ref);
    elsif v_status = 'cloturee' and new.kind = 'materiel' and new.mode = 'livraison' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Matériel livré',
        new.ref || ' : ' || v_what || ' remis à ' || v_who || '.', new.ref);
    elsif v_status = 'echec' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Livraison non aboutie',
        new.ref || ' : la livraison chez ' || v_who || ' n''a pas abouti.', new.ref);
    elsif v_status = 'annulee' then
      perform notify_site_vendors(new.site_id, 'siteOrder', 'Commande annulée',
        new.ref || ' : ' || v_who || ' a annulé sa commande.', new.ref);
    end if;
  end if;
  return new;
end $$;

drop trigger if exists on_site_order_notify on public.orders;
create trigger on_site_order_notify after insert or update of status, site_id on public.orders
  for each row execute function public.notify_site_order();

-- >>> 20261207000002_confirm_delivery.sql
-- =====================================================================
-- blue energy · le client scanne sa bouteille à la réception
-- Migration additive : à jouer après 20261207000001_vendor_orders.sql.
--  * confirm_delivery(ref, bouteille) : compare la bouteille scannée à celle
--    préparée pour la commande ; identique → commande clôturée, différente →
--    signalement ouvert pour le dispatch (la commande reste « livrée »).
--  * my_orders() : état de mes commandes (statut, bouteille préparée, poids, livreur).
-- =====================================================================

create or replace function public.confirm_delivery(p_ref text, p_bottle text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_order orders;
  v_scanned text := nullif(upper(trim(coalesce(p_bottle, ''))), '');
  v_customer uuid := public.current_customer_id();
begin
  if public.current_profile_id() is null then
    raise exception 'Compte inconnu ou désactivé' using errcode = '42501';
  end if;
  select * into v_order from orders where ref = p_ref and customer_id = v_customer for update;
  if not found then
    return jsonb_build_object('ok', false, 'message', 'Commande inconnue');
  end if;
  if v_order.status::text not in ('livree', 'cloturee') then
    return jsonb_build_object('ok', false, 'message', 'La livraison n''est pas encore effectuée');
  end if;
  if v_scanned is null or v_scanned !~ '^BLU-(06K|12K)-[0-9]{6}$' then
    return jsonb_build_object('ok', false, 'message', 'Collerette non reconnue');
  end if;

  -- Même bouteille que celle préparée : la livraison est confirmée
  if v_order.bottle_serial is not null and v_order.bottle_serial = v_scanned then
    if v_order.status::text = 'livree' then
      update orders set status = 'cloturee' where id = v_order.id;
    end if;
    return jsonb_build_object('ok', true, 'match', true);
  end if;

  -- Aucune bouteille enregistrée pour cette commande : on ne peut pas comparer.
  -- La confirmation est acceptée et marquée « non vérifiée ».
  if v_order.bottle_serial is null then
    if v_order.status::text = 'livree' then
      update orders set status = 'cloturee' where id = v_order.id;
    end if;
    return jsonb_build_object('ok', true, 'match', null, 'unverified', true);
  end if;

  -- Autre bouteille : un signalement est ouvert (une seule fois par bouteille scannée)
  if not exists (select 1 from complaints
                  where order_id = v_order.id and type = 'bouteille'
                    and description like '%' || v_scanned || '%') then
    insert into complaints (customer_id, order_id, bottle_serial, type, description)
    values (v_customer, v_order.id, v_order.bottle_serial, 'bouteille',
            'Le client a scanné ' || v_scanned || ' à la réception, la commande ' || v_order.ref
            || ' devait recevoir ' || v_order.bottle_serial || '.');
  end if;
  return jsonb_build_object('ok', false, 'match', false,
    'message', 'Cette bouteille n''est pas celle de votre commande. Le dispatch vous rappelle.');
end $$;

create or replace function public.my_orders()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb)
    from (
      select o.ref, o.client_ref, o.status, o.format, o.bottle_serial as bottle, o.weighed_kg,
             d.full_name as driver, o.created_at, o.delivered_at
        from orders o
        left join profiles d on d.id = o.driver_id
       where o.customer_id = public.current_customer_id()
       order by o.created_at desc
       limit 100
    ) x
$$;

-- Client profile name: allow editing only the authenticated client's own name.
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
  select * into v_me from profiles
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

revoke execute on function public.confirm_delivery(text, text) from public, anon;
revoke execute on function public.my_orders() from public, anon;
grant execute on function public.confirm_delivery(text, text) to authenticated;
grant execute on function public.my_orders() to authenticated;

-- >>> 20261208000001_one_role_per_phone.sql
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

-- >>> 20261208000002_site_hours.sql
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

-- >>> 20261208000003_refill_history.sql
-- =====================================================================
-- blue energy · historique des recharges du client
-- Migration additive : à jouer après 20261208000002_site_hours.sql.
-- my_orders() renvoie aussi l'adresse, le créneau, le paiement et le montant :
-- Elle renvoie aussi le type de commande (achat ou livraison, gaz ou matériel) et le point de vente.
-- L'application retrouve ainsi toutes les recharges du client sur un autre téléphone
-- ou après une réinstallation (commandes passées par l'application, WhatsApp ou téléphone).
-- =====================================================================

create or replace function public.my_orders()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb)
    from (
      select o.ref, o.client_ref, o.status, o.format, o.bottle_serial as bottle, o.weighed_kg,
             d.full_name as driver, o.created_at, o.delivered_at,
             coalesce(a.area, o.address_text) as area, coalesce(a.landmark, o.landmark) as landmark,
             o.slot, o.payment, o.amount,
             o.kind, o.mode, o.item_code, o.item_name, o.item_qty,
             (select code from sites where id = o.site_id) as site
        from orders o
        left join profiles d on d.id = o.driver_id
        left join addresses a on a.id = o.address_id
       where o.customer_id = public.current_customer_id()
       order by o.created_at desc
       limit 100
    ) x
$$;

-- >>> 20261209000001_online_payment.sql
-- =====================================================================
-- blue energy · paiement en ligne (Chap Chap Pay)
-- Migration additive : à jouer après 20261208000003_refill_history.sql.
-- Le client paie sa commande par Orange Money / MTN MoMo via la page de paiement Chap Chap Pay.
-- Les fonctions Edge `create_payment` et `ccp_webhook` (supabase/functions) appellent ces fonctions.
-- =====================================================================

alter table public.orders add column if not exists pay_operation_id text;
alter table public.orders add column if not exists pay_url text;
alter table public.orders add column if not exists pay_status text not null default 'none'
  check (pay_status in ('none', 'new', 'pending', 'success', 'failed', 'canceled', 'expired', 'error'));
create unique index if not exists orders_pay_operation_idx on public.orders (pay_operation_id)
  where pay_operation_id is not null;

-- Le client demande à payer sa commande : renvoie ce qu'il faut envoyer à Chap Chap Pay.
-- Droits du client connecté : il ne peut payer que ses propres commandes.
create or replace function public.payment_target(p_client_ref text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare o orders;
begin
  select * into o from orders where client_ref = p_client_ref and customer_id = public.current_customer_id();
  if not found then
    return jsonb_build_object('ok', false, 'message', 'Commande introuvable (pas encore envoyée ?)');
  end if;
  if o.paid or o.pay_status = 'success' then
    return jsonb_build_object('ok', false, 'message', 'Commande déjà payée');
  end if;
  if o.status::text in ('annulee', 'echec') then
    return jsonb_build_object('ok', false, 'message', 'Commande ' || o.status::text);
  end if;
  if o.payment::text not in ('orange_money', 'momo') then
    return jsonb_build_object('ok', false, 'message', 'Cette commande se paie à la remise');
  end if;
  return jsonb_build_object('ok', true, 'ref', o.ref, 'amount', o.amount, 'payment', o.payment,
                            'url', o.pay_url, 'operation_id', o.pay_operation_id, 'pay_status', o.pay_status);
end $$;
grant execute on function public.payment_target(text) to authenticated;

-- Enregistre l'opération créée chez Chap Chap Pay (appelée par la fonction Edge, clé service).
create or replace function public.payment_attach(p_ref text, p_operation_id text, p_url text)
returns void language sql security definer set search_path = public as $$
  update orders set pay_operation_id = p_operation_id, pay_url = p_url, pay_status = 'new'
   where ref = p_ref and not paid;
$$;

-- Applique un résultat de paiement reçu par le webhook (appelée par la fonction Edge, clé service).
-- Rejouable : un même statut reçu deux fois ne change rien et ne compte l'argent qu'une fois.
create or replace function public.payment_apply(p_operation_id text, p_status text, p_reference text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o orders;
begin
  select * into o from orders where pay_operation_id = p_operation_id for update;
  if not found then return jsonb_build_object('ok', false, 'message', 'Opération inconnue'); end if;
  if p_status not in ('new', 'pending', 'success', 'failed', 'canceled', 'expired', 'error') then
    return jsonb_build_object('ok', false, 'message', 'Statut inconnu');
  end if;
  if o.pay_status = 'success' then return jsonb_build_object('ok', true, 'duplicate', true); end if;

  update orders set pay_status = p_status where id = o.id;
  if p_status = 'success' then
    update orders set paid = true where id = o.id;
    insert into payments (order_id, method, amount, kind)
    values (o.id, o.payment, o.amount, 'paiement_en_ligne');
    perform public.notify_profile(
      (select p.id from customers c join profiles p on p.id = c.profile_id where c.id = o.customer_id),
      'paymentReceived', 'Paiement reçu', 'Votre paiement de ' || o.amount || ' GNF pour ' || o.ref || ' est confirmé.', o.ref);
  end if;
  return jsonb_build_object('ok', true);
end $$;

revoke execute on function public.payment_attach(text, text, text) from public, anon, authenticated;
revoke execute on function public.payment_apply(text, text, text) from public, anon, authenticated;
grant execute on function public.payment_attach(text, text, text) to service_role;
grant execute on function public.payment_apply(text, text, text) to service_role;

-- Une commande payée en ligne ne doit pas être comptée une 2e fois quand le livreur
-- ou le vendeur la remet (les fonctions existantes ajoutent une ligne « vente » / « accessoire »).
create or replace function public.skip_double_payment() returns trigger
language plpgsql as $$
begin
  if new.order_id is not null and new.kind in ('vente', 'accessoire')
     and exists (select 1 from payments where order_id = new.order_id and kind = 'paiement_en_ligne') then
    return null;
  end if;
  return new;
end $$;
drop trigger if exists payments_skip_double on public.payments;
create trigger payments_skip_double before insert on public.payments
  for each row execute function public.skip_double_payment();

-- my_orders : ajoute l'état du paiement en ligne.
create or replace function public.my_orders()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb)
    from (
      select o.ref, o.client_ref, o.status, o.format, o.bottle_serial as bottle, o.weighed_kg,
             d.full_name as driver, o.created_at, o.delivered_at,
             coalesce(a.area, o.address_text) as area, coalesce(a.landmark, o.landmark) as landmark,
             o.slot, o.payment, o.amount,
             o.kind, o.mode, o.item_code, o.item_name, o.item_qty,
             (select code from sites where id = o.site_id) as site,
             o.paid, o.pay_status, o.pay_url
        from orders o
        left join profiles d on d.id = o.driver_id
        left join addresses a on a.id = o.address_id
       where o.customer_id = public.current_customer_id()
       order by o.created_at desc
       limit 100
    ) x
$$;

-- ---- 20261214000001_email_login_profiles ----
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

-- >>> 20261214000003_chat.sql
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

-- >>> migrations/20261215000001_app_gaps.sql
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

-- >>> 20261215000002_sites_list.sql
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
