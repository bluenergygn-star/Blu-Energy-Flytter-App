// blue energy · envoie une notification push (Firebase Cloud Messaging) à chaque nouvelle ligne de `notifications`.
// Appelée par le trigger `queue_blue_energy_push` (corps : { record: { id } }, en-tête x-push-secret).
// L'en-tête est vérifié auprès du coffre par `push_webhook_secret_ok` (voir secret_check.sql).
//   supabase functions deploy send_push --no-verify-jwt
// Secret : FIREBASE_SERVICE_ACCOUNT (ou FCM_SERVICE_ACCOUNT) (contenu JSON du compte de service Firebase, projet blu-energy-f8838).
// Un appareil refusé par FCM comme inexistant est retiré de `push_devices`.
// Le résultat est gardé sur la notification : `pushed_at` si envoyée, sinon `push_error`.
import { createClient } from 'npm:@supabase/supabase-js@2';

const enc = new TextEncoder();
const json = (b: unknown, status = 200) =>
  new Response(JSON.stringify(b), { status, headers: { 'content-type': 'application/json' } });

const b64url = (data: ArrayBuffer | string) => {
  const bytes = typeof data === 'string' ? enc.encode(data) : new Uint8Array(data);
  let s = '';
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
};

function sameText(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

type ServiceAccount = { project_id: string; client_email: string; private_key: string };

let cached: { token: string; exp: number } | null = null;

// Jeton OAuth2 Google (compte de service signé RS256), gardé en mémoire jusqu'à son expiration.
async function accessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.exp - 60 > now) return cached.token;
  const pem = sa.private_key.replace(/-----[A-Z ]+-----/g, '').replace(/\s+/g, '');
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const head = b64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token',
    iat: now,
    exp: now + 3600,
  }));
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, enc.encode(`${head}.${claims}`));
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${head}.${claims}.${b64url(sig)}`,
    }),
  });
  if (!res.ok) throw new Error(`oauth ${res.status}`);
  const body = await res.json();
  cached = { token: body.access_token, exp: now + (body.expires_in ?? 3600) };
  return cached.token;
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response('POST seulement', { status: 405 });
  const saRaw = (Deno.env.get('FIREBASE_SERVICE_ACCOUNT') ?? Deno.env.get('FCM_SERVICE_ACCOUNT'));
  if (!saRaw) return json({ ok: false, message: 'Fonction non configurée' }, 500);

  const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
  const { data: allowed, error: authError } = await admin.rpc('push_webhook_secret_ok', {
    p_secret: req.headers.get('x-push-secret') ?? '',
  });
  if (authError) {
    console.error('push_webhook_secret_ok', authError.message);
    return json({ ok: false }, 500);
  }
  if (allowed !== true) return json({ ok: false }, 401);

  let id: string | undefined;
  try {
    const payload = await req.json();
    if (payload.type && payload.type !== 'INSERT') return json({ ok: true, skipped: 'not an insert' });
    id = payload.record?.id == null ? undefined : String(payload.record.id);
  } catch {
    return json({ ok: false, message: 'Corps invalide' }, 400);
  }
  if (!id) return json({ ok: false, message: 'Notification manquante' }, 400);

  const { data: record, error: noteError } = await admin
    .from('notifications').select('id, profile_id, kind, title, body, ref, created_at').eq('id', id).maybeSingle();
  if (noteError) {
    console.error('notifications', noteError.message);
    return json({ ok: false }, 500);
  }
  if (!record) return json({ ok: true, skipped: 'unknown notification' });

  const { data: devices, error } = await admin
    .from('push_devices').select('token').eq('profile_id', record.profile_id);
  if (error) {
    console.error('push_devices', error.message);
    return json({ ok: false }, 500);
  }
  // Envoyée dès qu'un appareil l'a reçue ; sinon on garde la raison de l'échec.
  const save = async (sent: number, failure: string) => {
    const { error: saveError } = await admin.from('notifications').update(
      sent > 0
        ? { pushed_at: new Date().toISOString(), push_error: null }
        : { push_error: failure.slice(0, 500) },
    ).eq('id', id);
    if (saveError) console.error('notifications (résultat)', saveError.message);
  };

  if (!devices?.length) {
    await save(0, 'aucun appareil enregistré');
    return json({ ok: true, sent: 0 });
  }

  let sa: ServiceAccount;
  let bearer: string;
  try {
    sa = JSON.parse(saRaw);
    bearer = await accessToken(sa);
  } catch (e) {
    console.error('accès FCM', e);
    await save(0, `accès FCM : ${e instanceof Error ? e.message : e}`);
    return json({ ok: false }, 500);
  }
  const url = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;
  const data = {
    notification_id: String(record.id),
    kind: String(record.kind ?? 'info'),
    title: String(record.title ?? ''),
    body: String(record.body ?? ''),
    ref: String(record.ref ?? ''),
    created_at: String(record.created_at ?? ''),
  };

  let sent = 0;
  const dead: string[] = [];
  let failure = '';
  await Promise.all(devices.map(async ({ token }) => {
    try {
    const res = await fetch(url, {
      method: 'POST',
      headers: { authorization: `Bearer ${bearer}`, 'content-type': 'application/json' },
      body: JSON.stringify({
        message: {
          token,
          notification: { title: data.title, body: data.body },
          data,
          android: { priority: 'HIGH', notification: { channel_id: 'blue_energy_events' } },
          apns: { headers: { 'apns-priority': '10' }, payload: { aps: { sound: 'default' } } },
        },
      }),
    });
    if (res.ok) { sent++; return; }
    const detail = await res.text();
    failure = `FCM ${res.status} ${detail}`;
    if (res.status === 404 || detail.includes('UNREGISTERED')) dead.push(token);
    else console.error('FCM', res.status, detail);
    } catch (e) {
      failure = `FCM : ${e instanceof Error ? e.message : e}`;
      console.error(failure);
    }
  }));

  if (dead.length) await admin.from('push_devices').delete().in('token', dead);
  await save(sent, failure);
  return json({ ok: true, sent, removed: dead.length });
});
