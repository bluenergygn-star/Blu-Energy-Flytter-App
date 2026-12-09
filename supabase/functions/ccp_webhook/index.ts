// blue energy · reçoit le résultat d'un paiement de Chap Chap Pay (callback_url).
// À déployer SANS vérification de jeton : l'appelant est Chap Chap Pay, pas un utilisateur.
//   supabase functions deploy ccp_webhook --no-verify-jwt
// Sécurité en 3 temps :
//   1. la clé API envoyée dans CCP-Api-Key doit être la nôtre ;
//   2. la signature HMAC (CCP-HMAC-Signature) du corps brut doit correspondre (clé d'encryptage) ;
//   3. le statut n'est jamais pris dans le message : on le redemande à Chap Chap Pay.
// Secrets : CCP_API_KEY, CCP_ENCRYPTION_KEY ; facultatifs : CCP_BASE_URL.
// CCP_HMAC=off désactive seulement l'étape 2 (à n'utiliser que pour déboguer en test : l'étape 3 protège déjà).
import { createClient } from 'npm:@supabase/supabase-js@2';

const enc = new TextEncoder();

async function hmac(secret: string, body: string): Promise<Uint8Array> {
  const key = await crypto.subtle.importKey('raw', enc.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  return new Uint8Array(await crypto.subtle.sign('HMAC', key, enc.encode(body)));
}

const toHex = (b: Uint8Array) => [...b].map((x) => x.toString(16).padStart(2, '0')).join('');
const toB64 = (b: Uint8Array) => btoa(String.fromCharCode(...b));

function sameText(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response('POST seulement', { status: 405 });
  const apiKey = Deno.env.get('CCP_API_KEY');
  const secret = Deno.env.get('CCP_ENCRYPTION_KEY');
  if (!apiKey) return new Response('Non configuré', { status: 500 });

  const raw = await req.text();

  if (!sameText(req.headers.get('CCP-Api-Key') ?? '', apiKey)) return new Response('Clé refusée', { status: 401 });

  // Sans CCP_ENCRYPTION_KEY, l'étape 2 est sautée (le statut reste revérifié à l'étape 3).
  if (secret && Deno.env.get('CCP_HMAC') !== 'off') {
    const got = (req.headers.get('CCP-HMAC-Signature') ?? '').replace(/^sha256=/i, '').trim();
    const sig = await hmac(secret, raw);
    if (!sameText(got.toLowerCase(), toHex(sig)) && !sameText(got, toB64(sig))) {
      return new Response('Signature refusée', { status: 401 });
    }
  }

  let event: { operation_id?: string };
  try {
    event = JSON.parse(raw);
  } catch {
    return new Response('Corps invalide', { status: 400 });
  }
  const operationId = event.operation_id;
  if (!operationId) return new Response('operation_id manquant', { status: 400 });

  // Le statut vient de Chap Chap Pay lui-même, pas du message reçu.
  const base = (Deno.env.get('CCP_BASE_URL') ?? 'https://chapchappay.com/api').replace(/\/$/, '');
  const check = await fetch(`${base}/ecommerce/${encodeURIComponent(operationId)}`, { headers: { 'CCP-Api-Key': apiKey } });
  if (!check.ok) {
    console.error('vérification impossible', check.status);
    return new Response('Vérification impossible', { status: 502 }); // Chap Chap Pay renverra le callback
  }
  const status = (await check.json())?.status?.code as string | undefined;
  if (!status) return new Response('Statut absent', { status: 502 });

  const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
  const { data, error } = await admin.rpc('payment_apply', { p_operation_id: operationId, p_status: status });
  if (error) {
    console.error('payment_apply', error.message);
    return new Response('Erreur', { status: 500 });
  }
  // Opération inconnue (autre site du même compte) : on répond 200 pour ne pas relancer sans fin.
  return new Response(JSON.stringify(data ?? { ok: true }), { status: 200, headers: { 'Content-Type': 'application/json' } });
});
