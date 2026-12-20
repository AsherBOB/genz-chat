import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { jsonResponse, timingSafeEqual } from '../_shared/cors.ts';

async function hmacSha512Hex(secret: string, payload: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-512' },
    false,
    ['sign']
  );
  const sig = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(payload));
  return Array.from(new Uint8Array(sig))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return jsonResponse({ error: 'Method not allowed' }, 405);

  const secret = Deno.env.get('PAYSTACK_SECRET_KEY') ?? '';
  const signature = req.headers.get('x-paystack-signature') ?? '';
  const rawBody = await req.text();

  if (!secret || !signature) {
    return jsonResponse({ error: 'Missing Paystack signature or secret' }, 401);
  }

  const computed = await hmacSha512Hex(secret, rawBody);
  if (!timingSafeEqual(computed, signature)) {
    return jsonResponse({ error: 'Invalid Paystack signature' }, 401);
  }

  const payload = JSON.parse(rawBody);
  const event: string = payload.event ?? '';
  const data = payload.data ?? {};
  const userId: string | undefined = data.metadata?.user_id;

  if (!userId) {
    return jsonResponse({ received: true, skipped: 'No metadata.user_id' });
  }

  let status: 'active' | 'past_due' | 'cancelled' | 'expired' | null = null;
  if (event === 'charge.success') status = 'active';
  else if (event === 'invoice.payment_failed') status = 'past_due';
  else if (event === 'subscription.disable') status = 'cancelled';

  if (!status) {
    return jsonResponse({ received: true, ignored_event: event });
  }

  const supabase = createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
  );

  const amountNgn = Math.round(Number(data.amount ?? 450000) / 100);
  const reference = String(data.reference ?? data.subscription_code ?? crypto.randomUUID());
  const renewsAt = status === 'active'
    ? new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString()
    : null;

  const { error } = await supabase.from('subscriptions').upsert(
    {
      user_id: userId,
      provider: 'paystack',
      reference,
      plan_code: data.plan?.plan_code ?? (amountNgn >= 8500 ? 'gnz_pro_monthly' : 'gnz_premium_monthly'),
      amount_ngn: amountNgn,
      status,
      renews_at: renewsAt,
    },
    { onConflict: 'reference' }
  );

  if (error) return jsonResponse({ error: error.message }, 500);
  return jsonResponse({ received: true, event, status, amount_ngn: amountNgn });
});
