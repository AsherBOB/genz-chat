import { corsHeaders, jsonResponse } from '../_shared/cors.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });

  const baseUrl = Deno.env.get('GENESIS_AI_BASE_URL') ?? 'https://genesis-nnir.onrender.com';
  const start = Date.now();
  try {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 15_000);
    const res = await fetch(`${baseUrl}/`, { method: 'GET', signal: controller.signal });
    clearTimeout(timer);
    return jsonResponse({
      warm: true,
      status: res.status,
      elapsed_ms: Date.now() - start,
    });
  } catch (err) {
    return jsonResponse({
      warm: false,
      error: err instanceof Error ? err.message : 'Warmup timeout',
      elapsed_ms: Date.now() - start,
    }, 200);
  }
});
