const test = require('node:test');
const assert = require('node:assert/strict');
const {createHash} = require('node:crypto');
const {access, entitlement} = require('../access');
const {resolve} = require('../billing');

const uid = 'test-user';
const account = createHash('sha256').update(uid).digest('hex');
const week = 604800000;
const now = Date.now();
const sub = {
  externalAccountIdentifiers: {obfuscatedExternalAccountId: account},
  subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE',
  lineItems: [{
    productId: 'nudgr_monthly', offerDetails: {basePlanId: 'monthly'},
    expiryTime: new Date(now + week).toISOString(), autoRenewingPlan: {},
  }],
};
const lifetime = {
  obfuscatedExternalAccountId: account,
  productLineItem: [{productId: 'nudgr_lifetime'}],
  purchaseStateContext: {purchaseState: 'PURCHASED'},
};

test('exactly seven days starting at first use', () => {
  assert.equal(access(now + week - 1, now).kind, 'trial');
  assert.equal(access(now + week, now).kind, 'expired');
  assert.equal(access(now + week, now, {kind:'lifetime', until:null}).kind, 'lifetime');
});

test('subscriptions require matching owner, product, base plan and paid time', () => {
  const check = (patch) => entitlement(uid, 'nudgr_monthly', {...sub,...patch}, now);
  assert.deepEqual(check({}), {kind:'monthly',until:now+week});
  assert.equal(entitlement('other', 'nudgr_monthly', sub, now),null);
  assert.equal(entitlement(uid, 'nudgr_yearly', sub, now),null);
  assert.equal(entitlement(uid, 'nudgr_monthly', sub, now + week),null);
  assert.equal(check({lineItems:[{...sub.lineItems[0],offerDetails:{basePlanId:'other'}}]}),null);
  for (const state of ['CANCELED','IN_GRACE_PERIOD']) {
    assert.equal(check({subscriptionState:'SUBSCRIPTION_STATE_'+state}).kind,'monthly');
  }
  for (const state of ['PENDING','PAUSED','ON_HOLD','EXPIRED']) {
    assert.equal(check({subscriptionState:'SUBSCRIPTION_STATE_'+state}),null);
  }
  const year = {...sub.lineItems[0],productId:'nudgr_yearly',offerDetails:{basePlanId:'yearly'}};
  assert.equal(entitlement(uid,'nudgr_yearly',{...sub,lineItems:[year]},now).kind,'yearly');
});

test('pending, revoked and unrelated lifetime payments are denied', () => {
  assert.equal(entitlement(uid,'nudgr_lifetime',lifetime,now).kind,'lifetime');
  assert.equal(entitlement('other','nudgr_lifetime',lifetime,now),null);
  assert.equal(entitlement(uid,'other',lifetime,now),null);
  for (const purchaseState of ['PENDING','CANCELLED']) {
    assert.equal(entitlement(uid,'nudgr_lifetime',{...lifetime,purchaseStateContext:{purchaseState}},now),null);
  }
});

test('a reinstall restores access, interrupted acknowledgement retries after storage, refunds revoke', async () => {
  let record;
  const db = {
    collection:()=>db,doc:()=>db,
    runTransaction:fn=>fn({
      get:async()=>({exists:!!record,data:()=>record,get:k=>record[k]}),
      create:(_,value)=>{record=value;},
      update:(_,value)=>Object.assign(record,value),
    }),
  };
  const receipt = {product:'nudgr_lifetime',token:'test'};
  const check = async()=>({grant:{kind:'lifetime',until:null},pending:true});
  assert.equal((await resolve(db,uid)).kind,'trial');
  record.started -= week;
  assert.equal((await resolve(db,uid)).kind,'expired');
  await assert.rejects(resolve(db,uid,receipt,check,async()=>{throw Error('offline');}));
  assert.deepEqual(record.receipt,receipt);
  let acks=0;
  assert.equal((await resolve(db,uid,null,check,async()=>{acks++;})).kind,'lifetime');
  assert.equal(acks,1);
  assert.equal((await resolve(db,uid,null,async()=>null)).kind,'expired');
});
