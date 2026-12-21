# Nudgr on Google Play

Google Play handles payment. RevenueCat verifies purchases. Firebase Spark stores the trial start and a random customer ID. Billing uses no Cloud Functions. GitHub downloads remain free. Apple billing is disabled.

## 1. Create the two accounts

1. Enroll in [Play Console](https://play.google.com/console/signup), verify your identity and set up your merchant payments profile. Create Nudgr as a free download with in-app purchases. Use Android package `com.nudgr.nudgr`.
2. Create a [RevenueCat account](https://app.revenuecat.com/signup) and a project called **Nudgr**. Under Apps & providers add a Google Play app with that package. Use the Google Play app for these steps, even if RevenueCat also creates a Test Store.
3. Under **API keys** find the Google Play **public SDK key** beginning with `goog_`. This is the only key needed to build the app. Never put private service accounts, passwords or secret API keys in the app, chat or Git.
4. Follow [RevenueCat’s Google Play credentials guide](https://www.revenuecat.com/docs/service-credentials/creating-play-service-credentials). Create a dedicated service account, grant the documented permissions for Nudgr and upload its private JSON directly to the RevenueCat dashboard. Store it outside the project. Check the credential status. Allow time for Google to activate it. Leave Firebase on Spark.

## 2. Prepare the first internal build

From the project root on Windows, run the following with the existing Android signing configuration and Firebase configuration installed. The helper prompts for the public SDK key and builds version 1.7.0 (54014). Increase the number for each subsequent upload.

```powershell
./tool/build-play.ps1 -BuildNumber 54014
```

The output is `build/app/outputs/bundle/release/app-release.aab`. Use build 54014 or newer for internal testing. Earlier bundles predate the latest GitHub release and have lower version codes. A build made without the SDK key cannot run checkout. Ordinary builds omit the Play flag and stay free.

Use [Play App Signing](https://developer.android.com/studio/publish/app-signing) with the existing Nudgr app signing key through Google's secure import process before accepting any default key. A different signing certificate prevents in-place upgrades from the current GitHub APK. Add the Play app signing SHA-1 and SHA-256 to the Android app in Firebase, retaining existing fingerprints. Check Google sign-in and App Check. Upload the bundle to internal testing. Both editions have the same package, so installing a Play update over a GitHub installation switches that installation to the Play trial.

## 3. Match products in both dashboards

Create and activate [Google Play products](https://www.revenuecat.com/docs/getting-started/entitlements/android-products) with the following exact IDs. Use a single auto-renewing base plan for each subscription. Set the final India prices and review each additional region before enabling it.

| Play product ID | Type | Base plan ID | India | RevenueCat package |
| --- | --- | --- | --- | --- |
| `nudgr_monthly` | Monthly subscription | `monthly` | ₹79 | Monthly |
| `nudgr_yearly` | Yearly subscription | `yearly` | ₹499 | Annual |
| `nudgr_lifetime` | One-time non-consumable | — | ₹999 | Lifetime |

Do not add an introductory offer or a second store trial. RevenueCat may display subscriptions as `nudgr_monthly:monthly` and `nudgr_yearly:yearly`.

1. Import all three products into the RevenueCat product catalog.
2. Create one [entitlement](https://www.revenuecat.com/docs/getting-started/entitlements) named `nudgr_pro` and attach all three products. This tells Nudgr which purchases unlock access.
3. Under Offerings create `default`, make it current and add the three standard package types shown above. Connect each package to its product. Use in-app Google Play checkout.
4. Under [restore behavior](https://www.revenuecat.com/docs/projects/restore-behavior) select **Keep with original App User ID**. Purchases stay with the original Nudgr account. Help users recover that account before deleting it. Deletion does not stop Play renewals.
5. Review [RevenueCat pricing](https://www.revenuecat.com/pricing/) and set a reminder to monitor monthly tracked revenue. Google Play fees are separate. No Firebase billing upgrade is required for these purchases.

## 4. Enable and verify the trial

Deploy the reviewed rules to the existing Firebase project before anyone signs in to the internal build. Check the project and compare the live rules first. This command replaces the project's Firestore rules.

```powershell
./firebase_tests/node_modules/.bin/firebase.cmd deploy --only firestore:rules --project YOUR_PROJECT_ID
```

The first signed-in Play session creates `users/{uid}/playTrial/access`. Only its owner can read it. Its start must match Firestore server time. Clients cannot change or delete it. Each Firebase account gets 168 hours, including existing accounts. Checkout requires an explicit purchase after expiry. The trial uses the RevenueCat request time for comparison. The app checks access on launch, resume, expiry and purchase. Offline access is cached for at most 24 hours and ends earlier at a known expiry. If the free Firestore quota is exhausted, new sessions may need to retry. The free GitHub edition remains available. The access gate protects the standard Play app experience. It does not restrict cloud data by subscription.

Use [license testers on the internal track](https://developer.android.com/google/play/billing/test) and Play test payment methods. Check both sign-in methods, trial expiry, reinstall, account switching, and local records before and after upgrading. To reach checkout early, a Firebase administrator can move only a disposable tester's `startedAt` timestamp back eight days, then fully restart the app. Never edit the customer ID or real users' dates.

Test each product with separate accounts. Verify pending, declined, acknowledged, renewed, canceled, refunded and restored purchases, including restoration on another phone. Verify the original account retains its purchases when another account tries to restore. Check RevenueCat's customer records and Play order status. Keep production on hold until these tests pass.

Review Play Data safety and deletion disclosures. On Spark the separate legacy account-cleanup Cloud Function cannot be deployed. Handle cloud deletion requests manually, including associated RevenueCat records where appropriate. Do not promise automatic server cleanup.
