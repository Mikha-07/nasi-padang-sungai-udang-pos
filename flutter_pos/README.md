# J-POS for iPad and Android

This Flutter app shares one interface and local database implementation across iPadOS and Android. The original Android app remains in `../android` so its records can be exported before switching.

## Try it on an iPad

Building and signing an iPad app requires macOS and Xcode. Windows can run the Flutter tests and build Android apps, but cannot produce an iPad build.

1. Install Flutter and Xcode on a Mac. Open Xcode once and complete its setup.
2. In this folder, run `flutter pub get` and `flutter doctor`.
3. Open `ios/Runner.xcworkspace` in Xcode. Under Runner → Signing & Capabilities, choose your Apple team and a unique bundle identifier if needed.
4. Connect the iPad, trust the Mac, and run `flutter devices` followed by `flutter run -d <device-id>`.
5. For distribution, configure signing in Xcode and use `flutter build ipa`. TestFlight distribution requires an Apple Developer account.

The interface adapts to portrait, landscape and narrower windows. Order slips open first by default. Settings can change the opening view to Sales.

## Try it on Android

Install Flutter and the Android SDK, then run `flutter pub get`, `flutter devices` and `flutter run -d <device-id>`. A debug APK can be built with `flutter build apk --debug`. Configure a release signing key before distributing a release APK.

## Move existing records

1. In the original Android app, open Reports → Data exchange and export a snapshot. Keep a backup.
2. Transfer the JSON file to the iPad or Android device using a file-sharing method you trust.
3. In Flutter J-POS, open Data exchange → Import file and select the snapshot. Records are matched by ID.
4. Check the menu, open orders and report totals before using the new app for live sales. Older snapshots may need the floor layout arranged again.

The two apps keep separate local databases. Export a fresh snapshot from the old app after its last sale. The Flutter app can also export snapshots and catalogs.

## Using the app

- **Order slips** shows unpaid orders. Tap a slip to record payment, change its table or type, or cancel with a reason.
- **Sales** shows tables and their open orders. Use Edit layout to add or move tables, and use the zoom controls to adjust the floor. Takeaway and delivery are available at the counter.
- **Food menu** manages categories, prices, availability and optional photos. Order entry supports search, categories and popular foods.
- **Sales history** distinguishes paid, cancelled and refunded orders. Record a full refund from a paid order.
- **Sales reports** supports day, week and month reports, optional graphs and Money out, and printing through the device print dialog.
- **Money out** records expenses and lets you void entries. Include recorded expenses in reports when needed.

## Service sync and AI

The app works locally without a service. To sync, enter the reachable HTTPS dashboard address in Data exchange and tap Sync now. The app retries a saved pending copy on the next sync and syncs on launch, resume and every 15 minutes while open. iPadOS may suspend the app, so closed-app background sync is not guaranteed.

Sales help includes local answers and optional AI advice. Configure `OPENAI_API_KEY` and `OPENAI_MODEL` on the dashboard service to enable AI requests. Each explicit AI request sends the question and aggregated sales figures to the service and OpenAI. API charges may apply. Keep the key on the service. The included dashboard is for local development and has no authenticated access. Arrange a production deployment before using it remotely.

See [dashboard setup](../dashboard/README.md) for the service.

## Checks

Run `flutter analyze` and `flutter test`. The widget tests exercise an iPad-sized order flow and table payment. A real iPad or iOS simulator is still needed to verify printing, photo selection, file exchange and Apple signing.
