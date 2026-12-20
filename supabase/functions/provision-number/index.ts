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

  const { data: { user }, error: authErr } = await userClient.auth.getUser();
  if (authErr || !user) return jsonResponse({ error: 'Unauthorized' }, 401);

  const { data: profile } = await adminClient
    .from('profiles')
    .select('tier')
    .eq('id', user.id)
    .single();

  if (!profile || !['premium', 'pro'].includes(profile.tier)) {
    return jsonResponse({ error: 'Active GNZ Premium or Pro subscription required' }, 403);
  }

  const { data: existing } = await adminClient
    .from('virtual_numbers')
    .select('id, e164_number')
    .eq('user_id', user.id)
    .eq('status', 'active')
    .maybeSingle();

  if (existing) {
    return jsonResponse({ error: 'User already holds an active virtual number', number: existing }, 409);
  }

  const { country } = await req.json();
  if (!['US', 'UK', 'CA'].includes(country)) {
    return jsonResponse({ error: 'country must be US, UK, or CA' }, 400);
  }

  const twilioIso = country === 'UK' ? 'GB' : country;
  const accountSid = Deno.env.get('TWILIO_ACCOUNT_SID')!;
  const authToken = Deno.env.get('TWILIO_AUTH_TOKEN')!;
  const twilioAuth = 'Basic ' + btoa(`${accountSid}:${authToken}`);

  // 1. Search available local numbers with SMS & Voice enabled
  const searchUrl = `https://api.twilio.com/2010-04-01/Accounts/${accountSid}/AvailablePhoneNumbers/${twilioIso}/Local.json?SmsEnabled=true&VoiceEnabled=true&PageSize=1`;
  const searchRes = await fetch(searchUrl, { headers: { Authorization: twilioAuth } });
  if (!searchRes.ok) {
    return jsonResponse({ error: 'Twilio availability search failed', detail: await searchRes.text() }, 502);
  }
  const searchJson = await searchRes.json();
  const candidate = searchJson.available_phone_numbers?.[0];
  if (!candidate) {
    return jsonResponse({ error: `No available ${country} numbers found` }, 404);
  }

  // 2. Purchase the number and attach webhook endpoints
  const fnBase = `${supabaseUrl}/functions/v1`;
  const form = new URLSearchParams({
    PhoneNumber: candidate.phone_number,
    SmsUrl: `${fnBase}/twilio-sms-webhook`,
    SmsMethod: 'POST',
    VoiceUrl: `${fnBase}/twilio-voice-webhook`,
    VoiceMethod: 'POST',
    StatusCallback: `${fnBase}/twilio-voice-webhook?status=1`,
    StatusCallbackMethod: 'POST',
  });

  const buyUrl = `https://api.twilio.com/2010-04-01/Accounts/${accountSid}/IncomingPhoneNumbers.json`;
  const buyRes = await fetch(buyUrl, {
    method: 'POST',
    headers: {
      Authorization: twilioAuth,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: form.toString(),
  });
  if (!buyRes.ok) {
    return jsonResponse({ error: 'Twilio purchase failed', detail: await buyRes.text() }, 502);
  }
  const bought = await buyRes.json();

  // 3. Persist in Supabase
  const { data: record, error: insertErr } = await adminClient
    .from('virtual_numbers')
    .insert({
      user_id: user.id,
      twilio_sid: bought.sid,
      e164_number: bought.phone_number,
      country,
      status: 'active',
    })
    .select()
    .single();

  if (insertErr) return jsonResponse({ error: insertErr.message }, 500);

  return jsonResponse({
    virtual_number: record,
    notice: 'Third-party OTP delivery (e.g. WhatsApp, banking apps) is not guaranteed on virtual numbers.',
  });
});
