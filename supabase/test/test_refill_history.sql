-- Vérifie la migration 20261208000003 (historique des recharges).
-- Ordre : 00_supabase_stub, migrations 1 à 9, seed, puis ce fichier.
\set ON_ERROR_STOP 1

create function pg_temp.chk(label text, ok boolean) returns void language plpgsql as $$
begin
  if not ok then raise exception 'ECHEC : %', label; end if;
  raise notice 'ok : %', label;
end $$;

insert into auth.users (id, phone) values
  ('00000000-0000-0000-0000-0000000000c1', '224622450005'),   -- client avec une commande livrée (seed BLU-0403)
  ('00000000-0000-0000-0000-0000000000c2', '224622450002'),   -- autre client
  ('00000000-0000-0000-0000-0000000000c3', '224661170000');   -- livreur

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
select pg_temp.chk('le client retrouve sa recharge livrée avec ses détails',
  (select e->>'status' = 'livree' and e->>'slot' = '10h – 12h' and e->>'payment' = 'momo'
          and (e->>'amount')::int > 0 and e->>'area' is not null and e->>'bottle' is not null
          and e->>'driver' is not null
     from jsonb_array_elements(my_orders()) e where e->>'ref' = 'BLU-0403'));
select pg_temp.chk('seulement ses propres commandes',
  (select count(*) from jsonb_array_elements(my_orders()) e) = (select count(*) from orders where customer_id = current_customer_id()));
select pg_temp.chk('les plus récentes d''abord',
  (select (my_orders()->0->>'created_at')::timestamptz >= (my_orders()->-1->>'created_at')::timestamptz));
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
select pg_temp.chk('un autre client ne voit pas cette recharge',
  not exists (select 1 from jsonb_array_elements(my_orders()) e where e->>'ref' = 'BLU-0403'));
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c3';
select pg_temp.chk('un livreur n''a aucune recharge de client', jsonb_array_length(my_orders()) = 0);
reset role;
