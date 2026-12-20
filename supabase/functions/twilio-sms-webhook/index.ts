import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { xmlResponse } from '../_shared/cors.ts';

Deno.serve(async (req) => {
  if (req.method !== 'POST') return xmlResponse('<Response></Response>', 405);

  const form = await req.formData();
  const to = String(form.get('To') ?? '');
  const from = String(form.get('From') ?? '');
  const body = String(form.get('Body') ?? '');
  const messageSid = String(form.get('MessageSid') ?? '');

  if (!to || !from || !messageSid) {
    return xmlResponse('<Response></Response>');
  }

  const supabase = createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
  );

  const { data: vnum } = await supabase
    .from('virtual_numbers')
    .select('id, user_id')
    .eq('e164_number', to)
    .eq('status', 'active')
    .maybeSingle();

  if (vnum) {
    await supabase.from('virtual_sms_logs').upsert(
      {
        virtual_number_id: vnum.id,
        direction: 'inbound',
        peer_number: from,
        body,
        twilio_message_sid: messageSid,
      },
      { onConflict: 'twilio_message_sid' }
    );
  }

  return xmlResponse('<Response></Response>');
});
