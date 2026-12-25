import assert from 'node:assert/strict';
import { afterEach, beforeEach, test } from 'node:test';
import worker from './worker.js';

const customer = '1e2b24e9-66de-452d-a4af-2e20ed333d4a';
const env = { REVENUECAT_SECRET_KEY: 'secret', WEBHOOK_SECRET: 'hook' };
const original = globalThis.fetch;
let calls, subscriptions, cancelStatus, cancelWorks;

const trial = extra => ({
  store: 'play_store',
  period_type: 'trial',
  unsubscribe_detected_at: null,
  refunded_at: null,
  expires_date: new Date(Date.now() + 6e8).toISOString(),
  store_transaction_id: 'GPA.1-2',
  ...extra,
});

beforeEach(() => {
  calls = [];
  cancelStatus = 200;
  cancelWorks = true;
  subscriptions = { nudgr_monthly: trial() };
  globalThis.fetch = async (url, options) => {
    calls.push(`${options.method} ${new URL(url).pathname}`);
    assert.equal(options.headers.Authorization, 'Bearer secret');
    if (options.method === 'POST') {
      if (cancelStatus !== 200) return new Response('{}', { status: cancelStatus });
      if (cancelWorks) {
        subscriptions.nudgr_monthly.unsubscribe_detected_at = new Date().toISOString();
      }
    }
    return Response.json({ subscriber: { subscriptions } });
  };
});
afterEach(() => { globalThis.fetch = original; });

const post = (path, body, headers = {}, settings = env) =>
  worker.fetch(
    new Request('https://server.test' + path, {
      method: 'POST',
      headers,
      body: typeof body === 'string' ? body : JSON.stringify(body),
    }),
    settings,
  );
const cancels = () => calls.filter(c => c.startsWith('POST'));

test('a new trial is canceled once and confirmed', async () => {
  const response = await post('/stop', { customer });
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { stopped: true });
  assert.deepEqual(cancels(), [
    `POST /v1/subscribers/${customer}/subscriptions/GPA.1-2/cancel`,
  ]);
  await post('/stop', { customer });
  assert.equal(cancels().length, 1);
});

test('paid, expired and other-store subscriptions are never canceled', async () => {
  for (const change of [
    { period_type: 'normal' },
    { period_type: 'intro' },
    { expires_date: '2020-01-01T00:00:00Z' },
    { store: 'app_store' },
    { refunded_at: '2026-01-01T00:00:00Z' },
  ]) {
    subscriptions = { nudgr_monthly: trial(change) };
    assert.equal((await post('/stop', { customer })).status, 200);
  }
  assert.deepEqual(cancels(), []);
});

test('a paid plan beside a trial is left alone', async () => {
  subscriptions.nudgr_yearly = trial({ period_type: 'normal', store_transaction_id: 'GPA.9' });
  await post('/stop', { customer });
  assert.equal(cancels().length, 1);
  assert.match(cancels()[0], /GPA\.1-2/);
});

test('failures are reported so callers retry', async () => {
  cancelStatus = 500;
  assert.equal((await post('/stop', { customer })).status, 502);
  cancelStatus = 200;
  cancelWorks = false;
  assert.equal((await post('/stop', { customer })).status, 503);
  subscriptions = { nudgr_monthly: trial({ store_transaction_id: null }) };
  assert.equal((await post('/stop', { customer })).status, 502);
});

test('readiness needs a working key and never cancels', async () => {
  assert.equal((await post('/ready', { customer })).status, 200);
  assert.deepEqual(cancels(), []);
  assert.equal((await post('/ready', { customer }, {}, {})).status, 503);
  globalThis.fetch = async () => new Response('{}', { status: 401 });
  assert.equal((await post('/ready', { customer })).status, 502);
});

test('bad requests never reach RevenueCat', async () => {
  for (const body of [{}, { customer: '../x' }, { customer: 5 }, 'broken']) {
    assert.equal((await post('/stop', body)).status, 400);
  }
  assert.equal((await worker.fetch(new Request('https://server.test/stop'), env)).status, 405);
  assert.deepEqual(calls, []);
});

test('webhooks need the secret and only act on new Play trials', async () => {
  const event = {
    type: 'INITIAL_PURCHASE', store: 'PLAY_STORE',
    period_type: 'TRIAL', app_user_id: customer,
  };
  for (const headers of [{}, { Authorization: 'wrong' }]) {
    assert.equal((await post('/webhook', { event }, headers)).status, 401);
  }
  assert.equal(
    (await post('/webhook', { event }, { Authorization: 'x' }, { ...env, WEBHOOK_SECRET: undefined })).status,
    401,
  );
  const signed = { Authorization: 'hook' };
  for (const change of [{ period_type: 'NORMAL' }, { type: 'RENEWAL' }, { store: 'APP_STORE' }]) {
    const response = await post('/webhook', { event: { ...event, ...change } }, signed);
    assert.deepEqual(await response.json(), { ignored: true });
  }
  assert.deepEqual(calls, []);
  assert.equal((await post('/webhook', { event }, signed)).status, 200);
  assert.equal(cancels().length, 1);
});

test('busy addresses are limited before RevenueCat is called', async () => {
  const keys = [];
  const LIMIT = {
    limit: async ({ key }) => {
      keys.push(key);
      return { success: keys.length < 2 };
    },
  };
  const headers = { 'CF-Connecting-IP': '203.0.113.5' };
  assert.equal((await post('/ready', { customer }, headers, { ...env, LIMIT })).status, 200);
  assert.equal((await post('/stop', { customer }, headers, { ...env, LIMIT })).status, 429);
  assert.deepEqual(keys, ['203.0.113.5', '203.0.113.5']);
  assert.equal(calls.length, 1);
});
