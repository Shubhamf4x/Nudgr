# Nudgr on Google Play

The signed Play edition requires a working verification service. Keep it on an internal track until the checks below pass. Ordinary Flutter builds, including GitHub downloads, remain free. No Apple setup is involved.

## 1. Store account and signing

1. Enroll in [Google Play Console](https://play.google.com/console/signup), complete verification and set up a merchant payments profile. Create Nudgr as a free download with in-app purchases. The package is `com.nudgr.nudgr`.
2. Before rolling out a build, configure [Play App Signing](https://developer.android.com/studio/publish/app-signing) with the existing Nudgr release signing key using Google's secure import process. A different app signing certificate prevents in-place upgrades from the current GitHub release. Keep the key and all passwords private. An upload key can be separate.
3. Use the internal testing track. The two editions share a package and cannot be installed side by side. A store update over a GitHub installation switches it to the trial policy. Keep version codes above all previous APK variants and bundles.
4. Add the Play app signing SHA-1 and SHA-256 in Firebase for Google sign-in and [App Check](https://firebase.google.com/docs/app-check/android/play-integrity-provider). Link Play Integrity to the Firebase project's Google Cloud project. Keep existing fingerprints. Avoid changing enforcement for the free edition.

## 2. Products

Create and activate these exact IDs and final India prices. Use one base plan per subscription. Enable only regions whose prices you have reviewed. The app uses Play's localized price and disables an INR product if it differs from this table.

| Product | Type | Base plan ID | India |
| --- | --- | --- | --- |
| `nudgr_monthly` | Monthly auto-renewing subscription | `monthly` | ₹79 |
| `nudgr_yearly` | Yearly auto-renewing subscription | `yearly` | ₹499 |
| `nudgr_lifetime` | One-time, non-consumable buy option | — | ₹999 |

Do not add a separate Play trial or introductory offer. The first verified signed-in Play session starts 168 hours per Firebase UID, including existing accounts. No payment method is needed for the trial. Checkout opens only after expiry. Deletion does not cancel Play renewals. Purchases are bound to the original Nudgr account.

## 3. Verification service

1. Enable [Firebase Blaze](https://firebase.google.com/docs/functions/quotas) and configure billing alerts. Review costs first. Enable Google Play Android Developer API and IAM Service Account Credentials API in the same Cloud project.
2. Create a dedicated service account named `nudgr-play` in that project. Do not generate a JSON key. In Play Console invite its email with [billing API permissions](https://developers.google.com/android-publisher/getting_started) for Nudgr only. Grant “View financial data, orders, and cancellation survey responses” and “Manage orders and subscriptions”.
3. On the nudgr-play service account itself, grant the Cloud Functions v2 runtime identity Service Account Token Creator. The default runtime identity is usually `PROJECT_NUMBER-compute@developer.gserviceaccount.com`. Confirm the actual identity. It needs Firestore read/write access and Firebase Auth user lookup for revoked-token checks. Do not grant project-wide Token Creator.
4. From the repo root with Node 22, Firebase CLI and the correct signed-in project administrator, run the following after approval.

```sh
npm --prefix functions ci
node --test functions/test/billing.test.js
firebase deploy --only functions:playAccess --project YOUR_PROJECT_ID
```

The HTTPS endpoint in us-central1 accepts requests from the Android app and checks Firebase Auth and App Check itself. No billing data belongs in client-readable Firestore fields. The current rules deny all client access to `users/{uid}/privateBilling/play`. Confirm that the account deletion trigger is deployed separately if automatic cleanup is required. Update the store privacy and data safety disclosures before release.

## 4. Build and validate

```sh
flutter pub get
flutter analyze
flutter test
flutter build appbundle --release --build-name=1.7.0 --build-number=44012 --dart-define=NUDGR_PLAY=true
```

Add [license testers](https://developer.android.com/google/play/billing/test) as internal testers too. Install through the internal track. Use isolated test accounts and Play test payment methods. Verify sign-in, first trial, reinstall, a second account and prior local records. To test expiry early, an administrator can backdate only a disposable tester's numeric `started` field by 604800000 milliseconds in Firestore. Never change production customer dates.

Test each product separately. Check pending, declined, completed, acknowledged, canceled, renewed, refunded, restore on a second device and account mismatch. Verify access after cancellation through the paid period. Check that expired users can still copy their local records. Confirm in-place upgrades on a test device without uninstalling.

The app rechecks on launch, resume, purchase and expiry. Offline access lasts up to 24 hours from verification and ends earlier at a trial or subscription deadline. Verification and acknowledgement rely on the app reaching the server. There is no background Play notification processor in this version. Reopen and restore after interrupted payments. Keep production rollout on hold until live sandbox checks pass.
