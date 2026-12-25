const API = 'https://api.revenuecat.com/v1/subscribers/';
const CUSTOMER = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;

const reply = (status, body) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  });

async function revenueCat(env, path, method = 'GET') {
  const response = await fetch(API + path, {
    method,
    headers: { Authorization: `Bearer ${env.REVENUECAT_SECRET_KEY}` },
    signal: AbortSignal.timeout(12000),
  });
  if (!response.ok) throw new Error(`RevenueCat ${response.status}`);
  return (await response.json()).subscriber;
}

export function renewingTrials(subscriber, now = Date.now()) {
  return Object.values(subscriber?.subscriptions ?? {}).filter(
    s =>
      s.store === 'play_store' &&
      s.period_type === 'trial' &&
      !s.unsubscribe_detected_at &&
      !s.refunded_at &&
      Date.parse(s.expires_date) > now,
  );
}

export async function stopTrials(env, customer) {
  const id = encodeURIComponent(customer);
  let subscriber = await revenueCat(env, id);
  const trials = renewingTrials(subscriber);
  for (const trial of trials) {
    if (!trial.store_transaction_id) throw new Error('Missing transaction');
    await revenueCat(
      env,
      `${id}/subscriptions/${encodeURIComponent(trial.store_transaction_id)}/cancel`,
      'POST',
    );
  }
  if (trials.length) subscriber = await revenueCat(env, id);
  return renewingTrials(subscriber).length === 0;
}

async function digest(value) {
  return new Uint8Array(
    await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value)),
  );
}

async function matches(given, expected) {
  if (!given || !expected) return false;
  const [a, b] = await Promise.all([digest(given), digest(expected)]);
  return a.reduce((diff, byte, i) => diff | (byte ^ b[i]), 0) === 0;
}

async function handle(request, env) {
  const { pathname } = new URL(request.url);
  if (request.method !== 'POST') return reply(405, { error: 'method' });
  if (!env.REVENUECAT_SECRET_KEY) return reply(503, { error: 'setup' });
  if (Number(request.headers.get('Content-Length')) > 65536) return reply(413, { error: 'size' });
  if (env.LIMIT && pathname !== '/webhook') {
    const key = request.headers.get('CF-Connecting-IP') ?? 'unknown';
    if (!(await env.LIMIT.limit({ key })).success) return reply(429, { error: 'rate' });
  }
  const text = await request.text();
  if (text.length > 65536) return reply(413, { error: 'size' });

  if (pathname === '/webhook') {
    if (!(await matches(request.headers.get('Authorization'), env.WEBHOOK_SECRET))) {
      return reply(401, { error: 'authorization' });
    }
    const event = JSON.parse(text).event ?? {};
    if (event.store !== 'PLAY_STORE' || event.period_type !== 'TRIAL' ||
        !['INITIAL_PURCHASE', 'UNCANCELLATION'].includes(event.type) ||
        !CUSTOMER.test(event.app_user_id ?? '')) {
      return reply(200, { ignored: true });
    }
    const stopped = await stopTrials(env, event.app_user_id);
    return reply(stopped ? 200 : 503, { stopped });
  }

  const { customer } = JSON.parse(text);
  if (typeof customer !== 'string' || !CUSTOMER.test(customer)) {
    return reply(400, { error: 'customer' });
  }
  if (pathname === '/ready') {
    await revenueCat(env, customer);
    return reply(200, { ready: true });
  }
  if (pathname === '/stop') {
    const stopped = await stopTrials(env, customer);
    return reply(stopped ? 200 : 503, { stopped });
  }
  return reply(404, { error: 'path' });
}

export default {
  async fetch(request, env) {
    try {
      return await handle(request, env);
    } catch (error) {
      const invalid = error instanceof SyntaxError;
      if (!invalid) console.error(error.message);
      return reply(invalid ? 400 : 502, { error: invalid ? 'body' : 'upstream' });
    }
  },
};
