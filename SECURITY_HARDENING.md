# Nudgr security notes

## Access and storage

Firebase Authentication handles email and Google sign-in. A local profile can reopen only if it matches the Firebase session and the user has not signed out. Local records can remain on the device after sign-out.

The Firestore rules restrict profiles to the owner. Private sync collections also require Google sign-in. The profile photo syncs through the profile document. This project does not use Cloud Storage. Its fallback rules deny client access.

Username sign-in resolves an exact, unique saved password profile locally. Firebase verifies the password and the app checks that the resulting ID matches the saved account. First sign-in on another device requires email or Google. Existing sessions retain their Firebase identity.

Firestore denies listing username claims and reading another account’s claim. A signed-in user can check an unclaimed name. Older records may retain an email, accessible only to their owner and administrators. New claims contain only an owner ID and creation date. Deploy the rules after distributing the updated app. Older clients must use email or Google for fresh sign-ins once public lookup closes.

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
