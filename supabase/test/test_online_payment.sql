-- Vérifie la migration 20261209000001 (paiement en ligne Chap Chap Pay).
-- Ordre : 00_supabase_stub, migrations 1 à 10, seed, puis ce fichier.
\set ON_ERROR_STOP 1

create function pg_temp.chk(label text, ok boolean) returns void language plpgsql as $$
begin
  if not ok then raise exception 'ECHEC : %', label; end if;
  raise notice 'ok : %', label;
end $$;

insert into auth.users (id, phone) values
  ('00000000-0000-0000-0000-0000000000d1', '224622450000'),   -- cliente Aïssatou
  ('00000000-0000-0000-0000-0000000000d2', '224622450002');   -- autre client

-- Commande payable en ligne, créée pour la cliente Aïssatou
insert into orders (client_ref, customer_id, format, amount, payment, address_text)
select 'pay-test-1', c.id, 'kg12', 143500, 'orange_money', 'Kipé'
  from customers c where c.phone like '%622450000' limit 1;

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d1';
select pg_temp.chk('la cliente peut payer sa commande',
  (payment_target('pay-test-1')->>'ok')::boolean and (payment_target('pay-test-1')->>'amount')::int = 143500);
select pg_temp.chk('commande inconnue refusée', not (payment_target('nope')->>'ok')::boolean);

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d2';
select pg_temp.chk('un autre client ne peut pas payer cette commande', not (payment_target('pay-test-1')->>'ok')::boolean);

-- Les fonctions du webhook ne sont pas ouvertes aux utilisateurs
select pg_temp.chk('payment_apply interdit aux clients',
  not has_function_privilege('authenticated', 'public.payment_apply(text,text,text)', 'execute'));
select pg_temp.chk('payment_attach interdit aux clients',
  not has_function_privilege('authenticated', 'public.payment_attach(text,text,text)', 'execute'));

reset role;
set role service_role;
select payment_attach((select ref from orders where client_ref = 'pay-test-1'), 'op-123', 'https://chapchappay.com/pay/op-123');
select pg_temp.chk('opération enregistrée',
  (select pay_operation_id = 'op-123' and pay_status = 'new' from orders where client_ref = 'pay-test-1'));
select pg_temp.chk('statut pending sans paiement',
  (payment_apply('op-123', 'pending')->>'ok')::boolean and not (select paid from orders where client_ref = 'pay-test-1'));
select pg_temp.chk('opération inconnue refusée', not (payment_apply('op-zzz', 'success')->>'ok')::boolean);
select payment_apply('op-123', 'success');
select pg_temp.chk('succès : commande payée',
  (select paid and pay_status = 'success' from orders where client_ref = 'pay-test-1'));
select pg_temp.chk('une seule ligne de paiement', (select count(*) from payments where order_id = (select id from orders where client_ref = 'pay-test-1')) = 1);
select pg_temp.chk('rejouer le succès est sans effet',
  (payment_apply('op-123', 'success')->>'duplicate')::boolean
  and (select count(*) from payments where order_id = (select id from orders where client_ref = 'pay-test-1')) = 1);
select pg_temp.chk('un échec tardif ne défait pas un paiement réussi',
  (payment_apply('op-123', 'failed')->>'duplicate')::boolean and (select paid from orders where client_ref = 'pay-test-1'));

reset role;
-- La remise par le livreur ne compte pas l'argent une 2e fois
insert into payments (order_id, method, amount, kind)
select id, payment, amount, 'vente' from orders where client_ref = 'pay-test-1';
select pg_temp.chk('pas de double comptage à la remise',
  (select count(*) from payments where order_id = (select id from orders where client_ref = 'pay-test-1')) = 1);
