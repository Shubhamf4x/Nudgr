const customerId = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const reply = (status, data) => Response.json(data, {status, headers: {'Cache-Control':'no-store'}});
const unavailable = () => reply(503, {error:'unavailable'});

export function active(subscriber, now) {
  if (!subscriber || !subscriber.entitlements) return null;
  const pro = subscriber.entitlements.nudgr_pro;
  if (!pro) return false;
  if (typeof pro.product_identifier !== 'string') return null;
  const product = pro.product_identifier.split(':')[0];
  if (product === 'nudgr_lifetime') return pro.expires_date === null;
  if (!['nudgr_monthly','nudgr_yearly'].includes(product)) return null;
  const end = Date.parse(pro.expires_date);
  if (!Number.isFinite(end)) return null;
  return end > now || Date.parse(pro.grace_period_expires_date) > now;
}

export default {
  async fetch(request, env) {
    if (new URL(request.url).pathname !== '/v1/access') {
      return reply(410, {error:'trial_service_retired'});
    }
    if (request.method !== 'POST') return reply(405, {error:'method'});
    const uid = request.headers.get('X-Nudgr-Uid') || '';
    const authorization = request.headers.get('Authorization') || '';
    if (!/^[a-zA-Z0-9_-]{1,128}$/.test(uid) ||
        !/^Bearer [A-Za-z0-9_.-]{30,8192}$/.test(authorization)) return reply(401, {error:'unauthorized'});
    try {
      const limit = await env.LIMIT.limit({key:request.headers.get('CF-Connecting-IP') || 'unknown'});
      if (!limit.success) return reply(429, {error:'retry'});
      const headers = {Authorization:authorization};
      const appCheck = request.headers.get('X-Firebase-AppCheck');
      if (appCheck) headers['X-Firebase-AppCheck'] = appCheck;
      const options = {redirect:'error',signal:AbortSignal.timeout(6000),cache:'no-store'};
      const account = await fetch('https://firestore.googleapis.com/v1/projects/nudgr-d0911/databases/(default)/documents/users/'+uid+'/playTrial/access?mask.fieldPaths=customer',
        {...options,headers});
      if ([401,403,404].includes(account.status)) return reply(403,{error:'unauthorized'});
      if (!account.ok || !env.REVENUECAT_SECRET_KEY) return unavailable();
      const id = (await account.json()).fields?.customer?.stringValue;
      if (!customerId.test(id)) return unavailable();
      const record = await fetch('https://api.revenuecat.com/v1/subscribers/'+id, {
        ...options,headers:{Authorization:'Bearer '+env.REVENUECAT_SECRET_KEY}
      });
      if (!record.ok) return unavailable();
      const allowed = active((await record.json()).subscriber,Date.now());
      return allowed === null ? unavailable() : reply(200,{active:allowed});
    } catch {
      return unavailable();
    }
  }
};
