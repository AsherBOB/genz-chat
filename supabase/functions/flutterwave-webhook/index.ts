import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { jsonResponse, timingSafeEqual } from '../_shared/cors.ts';

Deno.serve(async (req) => {
  if (req.method !== 'POST') return jsonResponse({ error: 'Method not allowed' }, 405);

  const secretHash = Deno.env.get('FLUTTERWAVE_SECRET_HASH') ?? '';
  const incomingHash = req.headers.get('verif-hash') ?? '';

  if (!secretHash || !incomingHash || !timingSafeEqual(secretHash, incomingHash)) {
    return jsonResponse({ error: 'Invalid Flutterwave verif-hash' }, 401);
  }

  const payload = await req.json();
  const event: string = payload.event ?? '';
  const data = payload.data ?? {};
  const userId: string | undefined = data.meta?.user_id ?? data.customer?.meta?.user_id;

  if (!userId) {
    return jsonResponse({ received: true, skipped: 'Missing meta.user_id' });
  }

  let status: 'active' | 'past_due' | 'cancelled' | 'expired' | null = null;
  if (event === 'charge.completed' && data.status === 'successful') status = 'active';
  else if (event === 'charge.completed' && data.status === 'failed') status = 'past_due';
  else if (event === 'subscription.cancelled') status = 'cancelled';

  if (!status) {
    return jsonResponse({ received: true, ignored_event: event });
  }

  const supabase = createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
  );

  const amountNgn = Math.round(Number(data.amount ?? 4500));
  const reference = String(data.tx_ref ?? data.flw_ref ?? crypto.randomUUID());
  const renewsAt = status === 'active'
    ? new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString()
    : null;

  const { error } = await supabase.from('subscriptions').upsert(
    {
      user_id: userId,
      provider: 'flutterwave',
      reference,
      plan_code: data.payment_plan ? String(data.payment_plan) : (amountNgn >= 8500 ? 'gnz_pro_monthly' : 'gnz_premium_monthly'),
      amount_ngn: amountNgn,
      status,
      renews_at: renewsAt,
    },
    { onConflict: 'reference' }
  );

  if (error) return jsonResponse({ error: error.message }, 500);
  return jsonResponse({ received: true, event, status, amount_ngn: amountNgn });
});
