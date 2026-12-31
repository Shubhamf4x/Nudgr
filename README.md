# Nudgr

Plan tasks, take notes, run focus sessions, and track steps and nutrition in one app. Android builds are available now. The iOS version is in development.

[Download Nudgr for Android](https://github.com/Shubhamf4x/Nudgr/releases/latest)

Choose **arm64-v8a** for most phones, **armeabi-v7a** for older 32-bit ARM devices, or **x86_64** for Intel devices and emulators.

The GitHub edition is free. If you use a Google Play subscription, install updates through Google Play. Sync before changing devices. Android local encryption keys stay on your device. Installing an update over your current copy preserves them.

## Features

- Organize tasks and notes, schedule reminders, and see upcoming work on the calendar.
- Run a focus timer and review completed sessions.
- Track daily steps against a goal on phones with a step sensor.
- Log meals in NutriTracker and review calories, protein, carbs, and fat by date.

From version 1.7, Google and email accounts sync tasks, notes, focus history, steps, meal logs, nutrition targets, and your profile across devices. Theme preferences stay on the device.

On a new device, sign in with your existing email and password or Google account. You can also use a saved username on a familiar device.

## Development

Built with Flutter and Firebase. To run a development copy, place your Firebase client configuration in `android/app/google-services.json` and run the following commands.

```sh
flutter pub get
flutter run
```

### iOS 15 and later

On a Mac with Xcode, Flutter and CocoaPods, place the Firebase iOS configuration in `ios/Runner/GoogleService-Info.plist`. Use the same Firebase project as Android and the bundle ID `com.nudgr.nudgr`. Run these commands from the repository root.

```sh
sh ios/configure.sh
flutter pub get
flutter build ios --simulator --debug
open ios/Runner.xcworkspace
```

Select the Runner target and your Apple signing team for a physical iPhone. Register the app for DeviceCheck in Firebase before enforcing App Check. Keep the plist and generated GoogleSignIn.xcconfig local. The iOS GitHub workflow uses placeholder values to check compilation only.

Verify Google and password sign-in, cross-device sync, reminders, photo selection and cropping on a device. Allow Motion & Fitness and walk with the phone locked. Reopen Nudgr to refresh the daily total. Core Motion supplies recent totals and, when available, pace for estimated active minutes. The ongoing notification and hourly breakdown are Android features.

All rights reserved © 2026 woods.
