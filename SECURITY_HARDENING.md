# Nudgr security notes

## Access and storage

Firebase Authentication handles email and Google sign-in. A local profile can reopen only if it matches the Firebase session and the user has not signed out. Local records can remain on the device after sign-out.

The Firestore rules restrict profiles to the owner. Private sync collections also require Google sign-in. The profile photo syncs through the profile document. This project does not use Cloud Storage. Its fallback rules deny client access.

**Username privacy remains a limitation.** An exact username lookup returns the email and user ID before sign-in. Listing the collection is denied. Retiring this lookup requires a replacement sign-in flow, migration of existing clients and removal of the public mapping. Do not enable a stricter rule independently of that migration.

The Android release requests Play Integrity for App Check. Verify the acceptance rate for GitHub installations before enabling enforcement. Client initialization alone does not enforce a backend policy.

Android backup is limited to Flutter preferences, which may include personal data. The rules require encryption for cloud backup on supported Android versions. Backup availability varies by device. Device-only records can be lost on uninstall.

Keep signing keys, passwords, administrative credentials, debug logs and local configuration out of Git. The Firebase client configuration ships in the APK. Restrict its API key to the required APIs and Android signing identities.

## Local verification

Use Flutter and Android tooling for the app. Firebase CLI 16 needs Java 25 for the emulators. Use Node 22 for the functions runtime.

```sh
flutter analyze
flutter test
npm --prefix functions ci
npm --prefix functions audit
npm --prefix firebase_tests ci
npm --prefix firebase_tests audit
firebase_tests/node_modules/.bin/firebase emulators:exec --project demo-nudgr --only auth,firestore,functions "npm --prefix firebase_tests test && node functions/test/account_cleanup.js"
```

The emulator tests cover access rules and account cleanup using synthetic users. The cleanup function removes the deleted account's Firestore subtree and matching username claims. Verify deployment separately. Publishing an APK or pushing source does not update Firebase rules, functions or console settings.
