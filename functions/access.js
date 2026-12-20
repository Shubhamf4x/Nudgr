const {createHash} = require('node:crypto');

const products = new Map([
  ['nudgr_monthly', 'monthly'],
  ['nudgr_yearly', 'yearly'],
  ['nudgr_lifetime', 'lifetime'],
]);

function access(now, started, purchase) {
  if (!Number.isSafeInteger(started)) throw new Error('Invalid start');
  const end = started + 7 * 86400000;
  if (purchase) return {now, kind: purchase.kind, until: purchase.until};
  return now < end ? {now, kind: 'trial', until: end} : {now, kind: 'expired', until: null};
}

function entitlement(uid, product, data, now) {
  const kind = products.get(product);
  const account = createHash('sha256').update(uid).digest('hex');
  if (!kind) return null;
  if (kind === 'lifetime') {
    if (data.obfuscatedExternalAccountId !== account ||
        data.purchaseStateContext?.purchaseState !== 'PURCHASED' ||
        !data.productLineItem?.some(item => item.productId === product)) return null;
    return {kind, until: null};
  }
  if (data.externalAccountIdentifiers?.obfuscatedExternalAccountId !== account ||
      !['SUBSCRIPTION_STATE_ACTIVE', 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD',
        'SUBSCRIPTION_STATE_CANCELED'].includes(data.subscriptionState)) return null;
  const item = data.lineItems?.find(line => line.productId === product &&
    line.offerDetails?.basePlanId === kind && line.autoRenewingPlan);
  const until = Date.parse(item?.expiryTime);
  return until > now ? {kind, until} : null;
}

module.exports = {products, access, entitlement};
