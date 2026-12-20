const functions = require('firebase-functions/v1');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');

initializeApp();

exports.eraseDeletedAccount = functions
  .runWith({ failurePolicy: true, timeoutSeconds: 540 })
  .auth.user()
  .onDelete(async ({ uid }) => {
    const db = getFirestore();
    await db.recursiveDelete(db.collection('users').doc(uid));

    const claims = await db.collection('usernames').where('uid', '==', uid).get();
    for (const claim of claims.docs) {
      await db.runTransaction(async transaction => {
        const current = await transaction.get(claim.ref);
        if (current.exists && current.get('uid') === uid) {
          transaction.delete(claim.ref);
        }
      });
    }
  });
exports.playAccess = require('./billing').playAccess;
