import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { corsHeaders, jsonResponse } from '../_shared/cors.ts';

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

  const { to, body } = await req.json();
  if (!to || !body) return jsonResponse({ error: 'to and body are required' }, 400);

  const { data: vnum } = await adminClient
    .from('virtual_numbers')
    .select('id, e164_number')
    .eq('user_id', user.id)
    .eq('status', 'active')
    .maybeSingle();

  if (!vnum) return jsonResponse({ error: 'No active virtual number found' }, 403);

  const accountSid = Deno.env.get('TWILIO_ACCOUNT_SID')!;
  const authToken = Deno.env.get('TWILIO_AUTH_TOKEN')!;
  const twilioAuth = 'Basic ' + btoa(`${accountSid}:${authToken}`);

  const form = new URLSearchParams({
    From: vnum.e164_number,
    To: String(to),
    Body: String(body),
  });

  const res = await fetch(`https://api.twilio.com/2010-04-01/Accounts/${accountSid}/Messages.json`, {
    method: 'POST',
    headers: {
      Authorization: twilioAuth,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: form.toString(),
  });

  const data = await res.json();
  if (!res.ok) return jsonResponse({ error: data.message ?? 'Twilio SMS send failed' }, 502);

  const { data: logged } = await adminClient
    .from('virtual_sms_logs')
    .insert({
      virtual_number_id: vnum.id,
      direction: 'outbound',
      peer_number: String(to),
      body: String(body),
      twilio_message_sid: data.sid,
    })
    .select()
    .single();

  return jsonResponse({ message: logged });
});
