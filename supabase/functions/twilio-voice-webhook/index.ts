import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { xmlResponse } from '../_shared/cors.ts';

function escapeXml(str: string): string {
  return str.replace(/[<>&'"]/g, (c) => ({
    '<': '&lt;', '>': '&gt;', '&': '&amp;', "'": '&apos;', '"': '&quot;',
  }[c] ?? c));
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return xmlResponse('<Response></Response>', 405);

  const url = new URL(req.url);
  const isStatusCallback = url.searchParams.get('status') === '1';
  const form = await req.formData();

  const callSid = String(form.get('CallSid') ?? '');
  const to = String(form.get('To') ?? '');
  const from = String(form.get('From') ?? '');
  const callStatus = String(form.get('CallStatus') ?? '');
  const duration = Number(form.get('CallDuration') ?? 0);

  const supabase = createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
  );

  // Status callback update
  if (isStatusCallback && callSid) {
    const mapped =
      callStatus === 'completed' ? 'completed'
      : callStatus === 'in-progress' ? 'active'
      : ['no-answer', 'busy', 'canceled'].includes(callStatus) ? 'missed'
      : callStatus === 'failed' ? 'failed'
      : 'ringing';

    await supabase
      .from('call_logs')
      .update({
        status: mapped,
        duration_seconds: duration,
        ended_at: ['completed', 'missed', 'failed'].includes(mapped) ? new Date().toISOString() : null,
      })
      .eq('twilio_call_sid', callSid);

    return xmlResponse('<Response></Response>');
  }

  // Outbound call from GNZ mobile client (From starts with "client:gnz_")
  if (from.startsWith('client:gnz_')) {
    const cleanUserId = from.replace('client:gnz_', '');
    const uuid = `${cleanUserId.slice(0, 8)}-${cleanUserId.slice(8, 12)}-${cleanUserId.slice(12, 16)}-${cleanUserId.slice(16, 20)}-${cleanUserId.slice(20)}`;

    const { data: vnum } = await supabase
      .from('virtual_numbers')
      .select('id, e164_number')
      .eq('user_id', uuid)
      .eq('status', 'active')
      .maybeSingle();

    if (!vnum) {
      return xmlResponse('<Response><Say>No active virtual number attached to this account.</Say><Hangup/></Response>');
    }

    await supabase.from('call_logs').upsert(
      {
        virtual_number_id: vnum.id,
        caller_id: uuid,
        peer_number: to,
        mode: 'twilio_voip',
        direction: 'outbound',
        status: 'ringing',
        twilio_call_sid: callSid,
      },
      { onConflict: 'twilio_call_sid' }
    );

    return xmlResponse(`<Response>
  <Dial callerId="${escapeXml(vnum.e164_number)}" answerOnBridge="true">
    <Number>${escapeXml(to)}</Number>
  </Dial>
</Response>`);
  }

  // Inbound PSTN call to GNZ virtual number -> ring matching SDK Client identity
  const { data: vnum } = await supabase
    .from('virtual_numbers')
    .select('id, user_id')
    .eq('e164_number', to)
    .eq('status', 'active')
    .maybeSingle();

  if (!vnum) {
    return xmlResponse('<Response><Say>This number is currently unavailable.</Say><Hangup/></Response>');
  }

  const identity = `gnz_${vnum.user_id.replace(/-/g, '')}`;
  await supabase.from('call_logs').upsert(
    {
      virtual_number_id: vnum.id,
      callee_id: vnum.user_id,
      peer_number: from,
      mode: 'twilio_voip',
      direction: 'inbound',
      status: 'ringing',
      twilio_call_sid: callSid,
    },
    { onConflict: 'twilio_call_sid' }
  );

  return xmlResponse(`<Response>
  <Dial timeout="30">
    <Client>${escapeXml(identity)}</Client>
  </Dial>
</Response>`);
});
