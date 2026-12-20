import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { corsHeaders, jsonResponse } from '../_shared/cors.ts';

function base64Url(input: Uint8Array | string): string {
  const bytes = typeof input === 'string' ? new TextEncoder().encode(input) : input;
  let str = '';
  for (const b of bytes) str += String.fromCharCode(b);
  return btoa(str).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

async function signHs256(secret: string, data: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign']
  );
  const sig = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(data));
  return base64Url(new Uint8Array(sig));
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });

  const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  const authHeader = req.headers.get('Authorization') ?? '';

  const userClient = createClient(supabaseUrl, Deno.env.get('SUPABASE_ANON_KEY') ?? serviceKey, {
    global: { headers: { Authorization: authHeader } },
  });
  const adminClient = createClient(supabaseUrl, serviceKey);

  const { data: { user } } = await userClient.auth.getUser();
  if (!user) return jsonResponse({ error: 'Unauthorized' }, 401);

  const { data: vnum } = await adminClient
    .from('virtual_numbers')
    .select('id, e164_number')
    .eq('user_id', user.id)
    .eq('status', 'active')
    .maybeSingle();

  if (!vnum) return jsonResponse({ error: 'Active virtual number required for Twilio VoIP' }, 403);

  const accountSid = Deno.env.get('TWILIO_ACCOUNT_SID')!;
  const apiKey = Deno.env.get('TWILIO_API_KEY')!;
  const apiSecret = Deno.env.get('TWILIO_API_SECRET')!;
  const twimlAppSid = Deno.env.get('TWILIO_TWIML_APP_SID')!;
  const pushCredSid = Deno.env.get('TWILIO_PUSH_CREDENTIAL_SID');

  const now = Math.floor(Date.now() / 1000);
  const ttl = 3600;
  const identity = `gnz_${user.id.replace(/-/g, '')}`;

  const voiceGrant: Record<string, unknown> = {
    incoming: { allow: true },
    outgoing: { application_sid: twimlAppSid },
  };
  if (pushCredSid) {
    voiceGrant.push_credential_sid = pushCredSid;
  }

  const header = { typ: 'JWT', alg: 'HS256', cty: 'twilio-fpa;v=1' };
  const payload = {
    jti: `${apiKey}-${now}`,
    iss: apiKey,
    sub: accountSid,
    exp: now + ttl,
    grants: {
      identity,
      voice: voiceGrant,
    },
  };

  const unsigned = `${base64Url(JSON.stringify(header))}.${base64Url(JSON.stringify(payload))}`;
  const signature = await signHs256(apiSecret, unsigned);
  const token = `${unsigned}.${signature}`;

  return jsonResponse({
    token,
    identity,
    caller_id: vnum.e164_number,
    expires_in: ttl,
  });
});
