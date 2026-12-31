import assert from 'node:assert/strict';
import test from 'node:test';
import worker from './worker.js';

for (const path of ['/ready', '/stop', '/webhook', '/']) {
  test(path + ' cannot initiate or change Play billing', async () => {
    const env = new Proxy({}, {get() { throw Error('No credentials needed'); }});
    const response = await worker.fetch(new Request('https://example.test' + path, {
      method: 'POST', body: JSON.stringify({customer: 'private'}),
    }), env);
    assert.equal(response.status, 410);
    assert.equal(response.headers.get('Cache-Control'), 'no-store');
    assert.deepEqual(await response.json(), {error: 'trial_service_retired'});
  });
}

test('missing auth and invalid account stop before any lookup', async () => {
  for (const headers of [{}, {'X-Nudgr-Uid':'../other','Authorization':'Bearer '+'a'.repeat(50)}]) {
    const request = new Request('https://example.test/v1/access',{method:'POST',headers});
    assert.equal((await worker.fetch(request,{})).status,401);
  }
});

test('only the billing ID read with owner permissions is checked', async t => {
  const headers = {'X-Nudgr-Uid':'example','Authorization':'Bearer '+'a'.repeat(50)};
  const env = {LIMIT:{limit:async()=>({success:true})},REVENUECAT_SECRET_KEY:'test'};
  const id = '12345678-1234-4321-8123-123456789abc';
  const request = new Request('https://example.test/v1/access',{method:'POST',headers});
  let calls = 0;
  t.mock.method(globalThis,'fetch',async(url,opts)=>{
    calls++;
    assert.equal(opts.redirect,'error');
    if (calls===1) {
      assert.match(url,/users\/example\/playTrial\/access/);
      assert.equal(opts.headers.Authorization,headers.Authorization);
      return Response.json({fields:{customer:{stringValue:id}}});
    }
    assert.equal(url,'https://api.revenuecat.com/v1/subscribers/'+id);
    assert.equal(opts.headers.Authorization,'Bearer test');
    return Response.json({subscriber:{entitlements:{nudgr_pro:{product_identifier:'nudgr_lifetime',expires_date:null}}}});
  });
  assert.deepEqual(await (await worker.fetch(request,env)).json(),{active:true});
  assert.equal(calls,2);
});

test('rejected Firebase authentication never contacts billing',async t=>{
  const stub=t.mock.method(globalThis,'fetch',async()=>new Response(null,{status:403}));
  const request=new Request('https://example.test/v1/access',{method:'POST',headers:{'X-Nudgr-Uid':'example',Authorization:'Bearer '+'a'.repeat(50)}});
  assert.equal((await worker.fetch(request,{LIMIT:{limit:async()=>({success:true})}})).status,403);
  assert.equal(stub.mock.callCount(),1);
});

test('expired subscriptions, grace periods and empty replies',async()=>{
  const {active}=await import('./worker.js');
  const pro={product_identifier:'nudgr_monthly:monthly',expires_date:'2026-01-01T00:00:00Z'};
  const response={entitlements:{nudgr_pro:pro}};
  const now=Date.parse(pro.expires_date);
  assert.equal(active(response,now),false);
  pro.grace_period_expires_date='2026-01-02T00:00:00Z';
  assert.equal(active(response,now),true);
  assert.equal(active({},now),null);
});
