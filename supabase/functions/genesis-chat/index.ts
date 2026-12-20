import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { corsHeaders, jsonResponse } from '../_shared/cors.ts';

const DAILY_LIMITS: Record<string, number> = {
  basic: 25,
  premium: 250,
  pro: 1000,
};

async function callGenesisWithRetry(
  url: string,
  payload: unknown,
  apiKey?: string
): Promise<Record<string, unknown>> {
  const headers: Record<string, string> = { 'Content-Type': 'application/json' };
  if (apiKey) headers['Authorization'] = `Bearer ${apiKey}`;

  for (let attempt = 1; attempt <= 2; attempt++) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 60_000);
    try {
      const res = await fetch(url, {
        method: 'POST',
        headers,
        body: JSON.stringify(payload),
        signal: controller.signal,
      });
      clearTimeout(timer);
      if (!res.ok) throw new Error(`GENESIS AI HTTP ${res.status}: ${await res.text()}`);
      return await res.json();
    } catch (err) {
      clearTimeout(timer);
      if (attempt === 2) throw err;
      // Render free-tier cold start retry delay
      await new Promise((r) => setTimeout(r, 2500));
    }
  }
  throw new Error('GENESIS AI unreachable');
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return jsonResponse({ error: 'Method not allowed' }, 405);

  const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  const authHeader = req.headers.get('Authorization') ?? '';

  const userClient = createClient(supabaseUrl, Deno.env.get('SUPABASE_ANON_KEY') ?? serviceKey, {
    global: { headers: { Authorization: authHeader } },
  });
  const adminClient = createClient(supabaseUrl, serviceKey);

  const { data: { user } } = await userClient.auth.getUser();
  if (!user) return jsonResponse({ error: 'Unauthorized' }, 401);

  const { chat_id, message, history = [] } = await req.json();
  if (!chat_id || !message) {
    return jsonResponse({ error: 'chat_id and message are required' }, 400);
  }

  // Verify membership in target chat
  const { data: member } = await adminClient
    .from('chat_members')
    .select('chat_id')
    .eq('chat_id', chat_id)
    .eq('user_id', user.id)
    .maybeSingle();
  if (!member) return jsonResponse({ error: 'Not a member of this chat' }, 403);

  const { data: profile } = await adminClient
    .from('profiles')
    .select('tier')
    .eq('id', user.id)
    .single();
  const tier = profile?.tier ?? 'basic';
  const limit = DAILY_LIMITS[tier] ?? 25;

  const since = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString();
  const { count } = await adminClient
    .from('genesis_usage_logs')
    .select('id', { count: 'exact', head: true })
    .eq('user_id', user.id)
    .gte('created_at', since);

  if ((count ?? 0) >= limit) {
    return jsonResponse({ error: `Daily GENESIS AI quota reached (${limit}/day on ${tier})` }, 429);
  }

  const baseUrl = Deno.env.get('GENESIS_AI_BASE_URL') ?? 'https://genesis-nnir.onrender.com';
  const chatPath = Deno.env.get('GENESIS_AI_CHAT_PATH') ?? '/api/chat';
  const apiKey = Deno.env.get('GENESIS_AI_API_KEY') || undefined;

  const t0 = Date.now();
  const json = await callGenesisWithRetry(
    `${baseUrl}${chatPath}`,
    { user_id: user.id, tier, message, history },
    apiKey
  );
  const responseMs = Date.now() - t0;

  const replyText = String(
    json.reply ?? json.response ?? json.message ?? json.text ?? 'GENESIS AI returned an empty response.'
  );

  const { data: inserted, error: insertErr } = await adminClient
    .from('messages')
    .insert({
      chat_id,
      sender_id: null,
      is_ai: true,
      body: replyText,
    })
    .select()
    .single();

  if (insertErr) return jsonResponse({ error: insertErr.message }, 500);

  await adminClient.from('genesis_usage_logs').insert({
    user_id: user.id,
    chat_id,
    prompt_tokens: Math.ceil(String(message).length / 4),
    response_ms: responseMs,
  });

  return jsonResponse({ reply: replyText, message: inserted, response_ms: responseMs });
});
