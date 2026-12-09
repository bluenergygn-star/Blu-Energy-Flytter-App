// blue energy · crée l'opération de paiement chez Chap Chap Pay et renvoie l'adresse de la page de paiement.
// Appelée par l'application (client connecté). La clé Chap Chap Pay reste ici, jamais dans l'application.
// Secrets : CCP_API_KEY (obligatoire) ; facultatifs : CCP_BASE_URL, CCP_FEE_HANDLING ('deduct' | 'add'), PAY_RETURN_URL.
import { createClient } from 'npm:@supabase/supabase-js@2';

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json({ ok: false, message: 'POST seulement' }, 405);
  const auth = req.headers.get('Authorization');
  if (!auth) return json({ ok: false, message: 'Connexion requise' }, 401);

  const apiKey = Deno.env.get('CCP_API_KEY');
  if (!apiKey) return json({ ok: false, message: 'Paiement non configuré' }, 500);
  const base = (Deno.env.get('CCP_BASE_URL') ?? 'https://chapchappay.com/api').replace(/\/$/, '');
  const supaUrl = Deno.env.get('SUPABASE_URL')!;

  let clientRef: string;
  try {
    clientRef = String((await req.json()).client_ref ?? '');
  } catch {
    return json({ ok: false, message: 'Requête invalide' }, 400);
  }
  if (!clientRef) return json({ ok: false, message: 'client_ref manquant' }, 400);

  // Droits du client connecté : seule sa propre commande est visible.
  const asUser = createClient(supaUrl, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: auth } },
  });
  const { data: target, error } = await asUser.rpc('payment_target', { p_client_ref: clientRef });
  if (error) return json({ ok: false, message: error.message }, 400);
  if (!target?.ok) return json({ ok: false, message: target?.message ?? 'Refusé' }, 400);

  // Déjà créée et pas encore terminée : on rend la même page.
  if (target.url && ['new', 'pending'].includes(target.pay_status)) {
    return json({ ok: true, url: target.url, operation_id: target.operation_id });
  }

  const res = await fetch(`${base}/ecommerce/create`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'CCP-Api-Key': apiKey },
    body: JSON.stringify({
      amount: target.amount,
      // Le suffixe évite le refus « numéro déjà utilisé » quand un premier essai a échoué.
      order_id: target.pay_status === 'none' ? target.ref : `${target.ref}-${Date.now().toString(36)}`,
      description: `blue energy · commande ${target.ref}`,
      fee_handling: Deno.env.get('CCP_FEE_HANDLING') ?? 'deduct',
      callback_url: `${supaUrl}/functions/v1/ccp_webhook`,
      return_url: Deno.env.get('PAY_RETURN_URL') ?? undefined,
      cancel_url: Deno.env.get('PAY_RETURN_URL') ?? undefined,
    }),
  });
  if (!res.ok) {
    const detail = await res.text();
    console.error('Chap Chap Pay a refusé', res.status, detail);
    return json({ ok: false, message: res.status === 429 ? 'Trop de demandes, réessayez dans un instant' : 'Le paiement est indisponible' }, 502);
  }
  const op = await res.json();

  const admin = createClient(supaUrl, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
  const { error: saveError } = await admin.rpc('payment_attach', {
    p_ref: target.ref,
    p_operation_id: op.operation_id,
    p_url: op.payment_url,
  });
  if (saveError) {
    console.error('payment_attach', saveError.message);
    return json({ ok: false, message: 'Enregistrement impossible' }, 500);
  }
  return json({ ok: true, url: op.payment_url, operation_id: op.operation_id });
});
