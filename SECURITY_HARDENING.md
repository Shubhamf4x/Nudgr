# Nudgr security notes

## Access and storage

Firebase Authentication handles email and Google sign-in. A local profile can reopen only if it matches the Firebase session and the user has not signed out. Local records can remain on the device after sign-out.

The Firestore rules restrict profiles to the owner. Private sync collections also require Google or password sign-in. The profile photo syncs through the profile document. This project does not use Cloud Storage or Cloud Functions.

Username sign-in resolves an exact, unique saved password profile locally. Firebase verifies the password and the app checks that the resulting ID matches the saved account. First sign-in on another device requires email or Google. Existing sessions retain their Firebase identity.

Firestore denies listing username claims and reading another account’s claim. A signed-in user can check an unclaimed name. Older records may retain an email, accessible only to their owner and administrators. New claims contain only an owner ID and creation date. Deploy the rules after distributing the updated app. Older clients must use email or Google for fresh sign-ins once public lookup closes.

The Android release requests Play Integrity for App Check. Verify the acceptance rate for GitHub installations before enabling enforcement. Client initialization alone does not enforce a backend policy.

Android stores private Flutter records using AES-GCM with a device-bound Android Keystore key. Migration decrypts and compares each encrypted record before replacing the original. Task reminders use the same reader. Android backups are disabled because the key cannot transfer. Sync before changing devices. The live step counter, temporary daily sensor buffer, some settings and the Firestore SDK cache are outside this record encryption layer.

Google Play access uses the Firebase account's existing RevenueCat ID. The access worker reads the owner-only document with the user's Firebase token, then checks RevenueCat without sending the Firebase token to RevenueCat. Keep the RevenueCat key in the Worker secret store. On a service outage the app can use a verified SDK entitlement or existing time-limited secure cache. The free GitHub edition shares these accounts, so Firestore sync remains owner-authorized independently of payment status.

Firebase starts a trial only on confirmation. The first timestamp is preserved under a hashed account ID when the Play app checks a prior trial. Rules validate server time, prevent replacement, and check expiration. Deleting the profile retains this minimal anti-abuse record. An entirely new Firebase UID is a separate account.

Keep signing keys, passwords, administrative credentials, debug logs and local configuration out of Git. The Firebase client configuration ships in the APK. Restrict its API key to the required APIs and Android signing identities.

## Local verification

Use Flutter and Android tooling for the app. Firebase CLI 16 needs Java 25 for the emulators.

```sh
flutter analyze
flutter test
npm --prefix firebase_tests ci
npm --prefix firebase_tests audit
firebase_tests/node_modules/.bin/firebase emulators:exec --project demo-nudgr --only firestore "npm --prefix firebase_tests test"
```

The emulator tests cover the access rules using synthetic users. The app itself deletes an account's Firestore records and username claim before removing the sign-in. Verify deployment separately. Publishing an APK or pushing source does not update Firebase rules or console settings.
