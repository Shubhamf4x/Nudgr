# Nudgr on Google Play

Google Play handles payment. RevenueCat verifies purchases. Firebase Spark stores a random customer ID. A small Cloudflare Worker turns off trial renewal. Billing uses no Cloud Functions. GitHub downloads remain free. Apple billing is disabled.

## 1. Create the two accounts

1. Enroll in [Play Console](https://play.google.com/console/signup), verify your identity and set up your merchant payments profile. Create Nudgr as a free download with in-app purchases. Use Android package `com.nudgr.nudgr`.
2. Create a [RevenueCat account](https://app.revenuecat.com/signup) and a project called **Nudgr**. Under Apps & providers add a Google Play app with that package. Use the Google Play app for these steps, even if RevenueCat also creates a Test Store.
3. Under **API keys** find the Google Play **public SDK key** beginning with `goog_`. This is the only key needed to build the app. Never put private service accounts, passwords or secret API keys in the app, chat or Git.
4. Follow [RevenueCat’s Google Play credentials guide](https://www.revenuecat.com/docs/service-credentials/creating-play-service-credentials). Create a dedicated service account, grant the documented permissions for Nudgr and upload its private JSON directly to the RevenueCat dashboard. Store it outside the project. Check the credential status. Allow time for Google to activate it. Leave Firebase on Spark.

## 2. Prepare the first internal build

From the project root on Windows, run the following with the existing Android signing configuration and Firebase configuration installed. The helper prompts for the public SDK key and builds version 1.7.0. Set the trial server address from section 4 first. Without it, the build works but hides the 7 days trial link. Increase the number for each upload.

```powershell
./tool/build-play.ps1 -BuildNumber 54019 -TrialServer https://YOUR_WORKER_ADDRESS
```

The output is `build/app/outputs/bundle/release/app-release.aab`. Use build 54019 or newer. A build made without the SDK key cannot run checkout. Ordinary builds omit the Play flag and stay free.

Use [Play App Signing](https://developer.android.com/studio/publish/app-signing) with the existing Nudgr app signing key through Google's secure import process before accepting any default key. A different signing certificate prevents in-place upgrades from the current GitHub APK. Add the Play app signing SHA-1 and SHA-256 to the Android app in Firebase, retaining existing fingerprints. Check Google sign-in and App Check. Upload the bundle to internal testing. Both editions have the same package, so installing a Play update over a GitHub installation switches that installation to the paid edition.

## 3. Match products in both dashboards

Create and activate [Google Play products](https://www.revenuecat.com/docs/getting-started/entitlements/android-products) with the following exact IDs. Use a single auto-renewing base plan for each subscription. Set the final India prices and review each additional region before enabling it.

| Play product ID | Type | Base plan ID | India | RevenueCat package |
| --- | --- | --- | --- | --- |
| `nudgr_monthly` | Monthly subscription | `monthly` | ₹79 | Monthly |
| `nudgr_yearly` | Yearly subscription | `yearly` | ₹499 | Annual |
| `nudgr_lifetime` | One-time non-consumable | — | ₹999 | Lifetime |

Add one offer to `nudgr_monthly`: offer ID `trial-7d`, new customer acquisition, a single free phase of seven days. Yearly has no offer. RevenueCat may display subscriptions as `nudgr_monthly:monthly` and `nudgr_yearly:yearly`.

1. Import all three products into the RevenueCat product catalog.
2. Create one [entitlement](https://www.revenuecat.com/docs/getting-started/entitlements) named `nudgr_pro` and attach all three products. This tells Nudgr which purchases unlock access.
3. Under Offerings create `default`, make it current and add the three standard package types shown above. Connect each package to its product. Use in-app Google Play checkout.
4. Under [restore behavior](https://www.revenuecat.com/docs/projects/restore-behavior) select **Keep with original App User ID**. Purchases stay with the original Nudgr account. Help users recover that account before deleting it. Deletion does not stop Play renewals.
5. Review [RevenueCat pricing](https://www.revenuecat.com/pricing/) and set a reminder to monitor monthly tracked revenue. Google Play fees are separate. No Firebase billing upgrade is required for these purchases.

## 4. Set up the trial server

Google Play renews a free trial at the monthly price unless it is canceled. The Worker in `trial-server` cancels renewal right after a trial starts. It only cancels Google Play subscriptions that RevenueCat reports as active free trials. It keeps no data and has no dependencies.

1. Create a free [Cloudflare account](https://dash.cloudflare.com/sign-up).
2. In RevenueCat, open **API keys** and create a **secret** key for API version **V1**. Enter it only in the Worker prompt below. Never put it in the app, chat or Git.
3. From the `trial-server` folder run the following. The first opens a browser sign-in, the second prints the server address, and the last two ask for a value.

```powershell
npx wrangler login
npx wrangler deploy
npx wrangler secret put REVENUECAT_SECRET_KEY
npx wrangler secret put WEBHOOK_SECRET
```

For `WEBHOOK_SECRET`, enter a long random password of your own.

4. As a backup for phones that lose their connection after checkout, add a [RevenueCat webhook](https://www.revenuecat.com/docs/integrations/webhooks) to `https://YOUR_WORKER_ADDRESS/webhook`. Set its authorization header to the `WEBHOOK_SECRET` value.
5. Build with the server address, as shown in section 2.

The **7 days trial** link always shows for a Nudgr account that never had a plan or trial. If Google Play sends no trial offer, or the server is unavailable, the link opens a ₹0 confirmation inside Nudgr instead. That trial needs no payment details, never renews, and is limited to one per Nudgr account. Google Play hides `trial-7d` from any Google account that has already subscribed.

The app checks that the server and its key work before it opens a trial checkout. If renewal is still on afterwards, the app shows a notice with a link to Google Play and retries every minute while open, and on each launch.

## 5. Deploy the database rules

Deploy the reviewed rules before anyone installs build 54019 or newer. Email sync, NutriTracker sync and in-app cloud deletion need them. Compare the live rules first. This command replaces the project's Firestore rules.

```powershell
./firebase_tests/node_modules/.bin/firebase.cmd deploy --only firestore:rules --project YOUR_PROJECT_ID
```

The first signed-in Play session creates `users/{uid}/playTrial/access`, which holds the customer ID. Only its owner can read it, and the owner can delete it only within ten minutes of signing in again. Access is checked on launch, resume, expiry and purchase. Offline access is cached for at most 24 hours and ends earlier at a known expiry. The access gate protects the standard Play app experience. It does not restrict cloud data by subscription.

## 6. Test before release

Use [license testers on the internal track](https://developer.android.com/google/play/billing/test) and choose **Test card, always approves**. Google shortens a free trial to about three minutes for license testers.

Test the trial first, because Google does not document how an API cancellation affects a trial:

1. Tap **7 days trial** and confirm that Google Play shows ₹0 today.
2. Confirm that Nudgr opens. In Google Play subscriptions, the trial must show as canceled with an end date.
3. Confirm that access lasts until that date, then the subscription page returns without the trial link.
4. Confirm in Play Console that the order has no charge.

If access ends as soon as renewal is canceled, or any charge appears, deactivate `trial-7d` in Play Console. Trials then start inside Nudgr and paid plans keep working.

Then test each product with separate accounts. Verify pending, declined, renewed, canceled, refunded and restored purchases, both sign-in methods, reinstall, account switching, and local records before and after upgrading. Verify the original account keeps its purchases when another account tries to restore. Keep production on hold until these tests pass.

Review Play Data safety and deletion disclosures. Meal logs and nutrition targets now sync, so declare them. Deleting an account in the app removes its Firebase records. Delete RevenueCat customer records manually on request.
