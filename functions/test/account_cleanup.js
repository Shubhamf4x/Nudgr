const assert = require('node:assert/strict');
const { setTimeout: delay } = require('node:timers/promises');
const { initializeApp, deleteApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');

async function checkDeletion() {
  for (const key of ['FIRESTORE_EMULATOR_HOST', 'FIREBASE_AUTH_EMULATOR_HOST']) {
    assert.match(process.env[key] ?? '', /^(127\.0\.0\.1|localhost):\d+$/);
  }
  const app = initializeApp({ projectId: 'demo-nudgr' });
  try {
    const db = getFirestore(app);
    const auth = getAuth(app);
    const account = await auth.createUser({});
    const profile = db.collection('users').doc(account.uid);
    const task = profile.collection('tasks').doc('task');
    const claim = db.collection('usernames').doc('test-claim');
    await Promise.all([profile.set({}), task.set({}), claim.set({uid:account.uid})]);
    await auth.deleteUser(account.uid);
    for (let i = 0; i < 60; i++) {
      const docs = await db.getAll(profile, task, claim);
      if (docs.every(doc => !doc.exists)) return;
      await delay(500);
    }
    assert.fail('The deletion trigger did not clean up all three records');
  } finally { await deleteApp(app); }
}
checkDeletion().catch(error => { console.error(error); process.exitCode = 1; });
