const {onRequest} = require('firebase-functions/v2/https');
const {getFirestore} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const {getAppCheck} = require('firebase-admin/app-check');
const {GoogleAuth, Impersonated} = require('google-auth-library');
const {products, access, entitlement} = require('./access');

const root = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.nudgr.nudgr/purchases/';
let client;
async function publisher() {
  if (!client) {
    const sourceClient = await new GoogleAuth({scopes: ['https://www.googleapis.com/auth/cloud-platform']}).getClient();
    client = new Impersonated({
      sourceClient,
      targetPrincipal: 'nudgr-play@' + process.env.GCLOUD_PROJECT + '.iam.gserviceaccount.com',
      targetScopes: ['https://www.googleapis.com/auth/androidpublisher'],
    });
  }
  return client;
}

async function verify(uid, receipt) {
  const {product, token} = receipt;
  const lifetime = product === 'nudgr_lifetime';
  const path = (lifetime ? 'productsv2' : 'subscriptionsv2') + '/tokens/' + encodeURIComponent(token);
  const api = await publisher();
  let data;
  try {
    ({data} = await api.request({url: root + path, timeout: 8000}));
  } catch (e) {
    if ([404, 410].includes(e.response?.status)) return null;
    throw e;
  }
  const grant = entitlement(uid, product, data, Date.now());
  if (!grant) return null;
  return {grant, pending: data.acknowledgementState === 'ACKNOWLEDGEMENT_STATE_PENDING'};
}

async function acknowledge({product, token}) {
  const group = product === 'nudgr_lifetime' ? 'products' : 'subscriptions';
  const url = root + group + '/' + product + '/tokens/' + encodeURIComponent(token) + ':acknowledge';
  await (await publisher()).request({method: 'POST', url, data: {}, timeout: 8000});
}

async function resolve(db, uid, incoming, check = verify, ack = acknowledge) {
  const ref = db.collection('users').doc(uid).collection('privateBilling').doc('play');
  const state = await db.runTransaction(async tx => {
    const snap = await tx.get(ref);
    if (snap.exists) return snap.data();
    const initial = {started: Date.now()};
    tx.create(ref, initial);
    return initial;
  });
  let receipt = state.receipt;
  let result = receipt && await check(uid, receipt);
  if (incoming && incoming.token !== receipt?.token && !result) {
    const candidate = await check(uid, incoming);
    if (candidate) {
      await db.runTransaction(async tx => {
        const current = await tx.get(ref);
        const saved = current.get('receipt')?.token;
        if (saved !== receipt?.token && saved !== incoming.token) throw new Error('Retry');
        tx.update(ref, {receipt: incoming});
      });
      receipt = incoming;
      result = candidate;
    }
  }
  if (result?.pending) await ack(receipt);
  return access(Date.now(), state.started, result?.grant);
}

function uidSafe(uid) {
  return typeof uid === 'string' && uid.length > 0 && !uid.includes('/');
}

const playAccess = onRequest({maxInstances: 5, timeoutSeconds: 45}, async (req, res) => {
  res.set('Cache-Control', 'no-store');
  if (req.method !== 'POST') return res.sendStatus(405);
  let uid;
  try {
    const [user, app] = await Promise.all([
      getAuth().verifyIdToken((req.get('Authorization') || '').replace(/^Bearer /, ''), true),
      getAppCheck().verifyToken(req.get('X-Firebase-AppCheck') || ''),
    ]);
    if (!app.appId.includes(':android:') || !uidSafe(user.uid)) return res.sendStatus(403);
    uid = user.uid;
  } catch {
    return res.sendStatus(401);
  }
  const {product, token} = req.body || {};
  if ((product !== undefined || token !== undefined) &&
      (!products.has(product) || typeof token !== 'string' ||
       !/^[a-zA-Z0-9._~+=-]{10,4096}$/.test(token))) return res.sendStatus(400);
  try {
    return res.json(await resolve(getFirestore(), uid, token && {product, token}));
  } catch {
    return res.sendStatus(503);
  }
});

module.exports = {playAccess, resolve};
