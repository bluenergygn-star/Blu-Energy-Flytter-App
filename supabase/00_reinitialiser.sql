-- =====================================================================
-- blue energy · remise à zéro de la base
-- À utiliser seulement si une installation précédente s'est arrêtée en
-- cours de route. ATTENTION : supprime toutes les tables blue energy et
-- leurs données. Les comptes Supabase Auth (auth.users) sont conservés.
-- =====================================================================

drop trigger if exists on_auth_user_created on auth.users;

drop view if exists public.v_kpis, public.v_vendors, public.v_drivers, public.v_orders,
  public.v_vendor_sales, public.v_sites, public.v_customers cascade;

drop table if exists public.notifications, public.messages, public.complaints, public.payments, public.sync_log,
  public.day_closures, public.restock_requests, public.restock_items, public.restocks,
  public.accessory_sales, public.equipment, public.vendor_sales, public.order_events,
  public.orders, public.bottle_movements, public.bottles, public.addresses, public.customers,
  public.profiles, public.site_stock, public.sites, public.prices cascade;

drop sequence if exists public.order_ref_seq;

drop function if exists public.app_sync(text, text, jsonb), public.vendor_record_sale(jsonb),
  public.vendor_receive_restock(jsonb), public.device_heartbeat(boolean, integer, text, text),
  public.my_workspace(), public.stock_add(uuid, bottle_format, integer, integer),
  public.upsert_customer(text, text), public.normalize_phone(text), public.to_payment(text),
  public.format_of_serial(text), public.to_format(text), public.current_profile_id(),
  public.auth_role(), public.is_staff(), public.is_admin(), public.current_site_id(),
  public.current_customer_id(), public.handle_auth_user(), public.handle_new_site(),
  public.stamp_order_status(), public.log_order_status(),
  public.notify_profile(uuid, text, text, text, text, boolean), public.notify_site_vendors(uuid, text, text, text, text),
  public.format_label(bottle_format), public.notify_order_change(), public.notify_sale_change(),
  public.notify_restock_change(), public.notify_restock_request_change(), public.notify_stock_change(),
  public.notify_closure_gap(), public.notify_complaint_change(), public.notify_message(),
  public.my_notifications(timestamptz), public.mark_notifications_read(bigint[]),
  public.cancel_order(text), public.vendor_orders(timestamptz), public.notify_site_order(),
  public.confirm_delivery(text, text), public.my_orders(), public.profiles_guard_phone(),
  public.profiles_detach_customer(), public.customers_normalize_phone(), public.hour_label(time),
  public.parse_hour_label(text), public.sites_sync_hours(), public.vendor_set_hours(text, text),
  public.public_sites(), public.vendor_hand_over(text), public.order_type_label(text, text),
  public.order_what(text, text, bottle_format, text, integer) cascade;

drop type if exists public.user_role, public.bottle_format, public.bottle_status, public.site_kind,
  public.order_channel, public.order_status, public.payment_method, public.sale_type,
  public.sale_status, public.equipment_kind, public.restock_status, public.complaint_type,
  public.complaint_status cascade;
