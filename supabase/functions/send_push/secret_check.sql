-- Permet à la fonction Edge send_push de vérifier l'en-tête x-push-secret sans recopier le secret :
-- compare avec le secret du coffre utilisé par le trigger queue_blue_energy_push.
create or replace function public.push_webhook_secret_ok(p_secret text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select s.decrypted_secret = p_secret
       from vault.decrypted_secrets s
      where s.name = 'blue_energy_push_webhook_secret' limit 1),
    false)
$$;
revoke all on function public.push_webhook_secret_ok(text) from public, anon, authenticated;
grant execute on function public.push_webhook_secret_ok(text) to service_role;
