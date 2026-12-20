import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { jsonResponse } from '../_shared/cors.ts';

function b64u(str: string | Uint8Array): string {
  const bytes = typeof str === 'string' ? new TextEncoder().encode(str) : str;
  let bin = '';
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

async function pemToCryptoKey(pem: string): Promise<CryptoKey> {
  const clean = pem
    .replace('-----BEGIN PRIVATE KEY-----', '')
    .replace('-----END PRIVATE KEY-----', '')
    .replace(/\s+/g, '');
  const binary = Uint8Array.from(atob(clean), (c) => c.charCodeAt(0));
  return await crypto.subtle.importKey(
    'pkcs8',
    binary,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign']
  );
}

async function getFcmAccessToken(sa: { client_email: string; private_key: string }): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = b64u(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claim = b64u(JSON.stringify({
    iss: sa.client_email,
    scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token',
    exp: now + 3600,
    iat: now,
  }));
  const key = await pemToCryptoKey(sa.private_key);
  const sig = new Uint8Array(
    await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(`${header}.${claim}`))
  );
  const jwt = `${header}.${claim}.${b64u(sig)}`;

  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }).toString(),
  });
  const data = await res.json();
  return data.access_token;
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return jsonResponse({ error: 'Method not allowed' }, 405);

  const { chat_id, sender_id, is_ai, is_encrypted, preview } = await req.json();
  const saRaw = Deno.env.get('FCM_SERVICE_ACCOUNT_JSON');
  if (!saRaw) return jsonResponse({ skipped: 'FCM_SERVICE_ACCOUNT_JSON not configured' });

  const sa = JSON.parse(saRaw);
  const supabase = createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
  );

  const { data: members } = await supabase
    .from('chat_members')
    .select('user_id')
    .eq('chat_id', chat_id);

  const recipientIds = (members ?? [])
    .map((m) => m.user_id)
    .filter((id) => id !== sender_id);

  if (recipientIds.length === 0) return jsonResponse({ sent: 0 });

  const { data: profiles } = await supabase
    .from('profiles')
    .select('id, fcm_token')
    .in('id', recipientIds)
    .not('fcm_token', 'is', null);

  const tokens = (profiles ?? []).map((p) => p.fcm_token).filter(Boolean) as string[];
  if (tokens.length === 0) return jsonResponse({ sent: 0 });

  const accessToken = await getFcmAccessToken(sa);
  const title = is_ai ? 'GENESIS AI' : is_encrypted ? 'GNZ Secret Chat' : 'New GNZ Message';
  const endpoint = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;

  let sent = 0;
  for (const token of tokens) {
    const res = await fetch(endpoint, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        message: {
          token,
          notification: { title, body: String(preview ?? 'New message') },
          data: { chat_id: String(chat_id), is_encrypted: String(Boolean(is_encrypted)) },
          android: { priority: 'HIGH' },
        },
      }),
    });
    if (res.ok) sent++;
  }

  return jsonResponse({ sent, attempted: tokens.length });
});
