# J-POS for iPad and Android

This Flutter app is the main Johan POS app for iPadOS and Android. The original native Android app remains in `../android` as a legacy app so old records can be exported.

## Try it on an iPad

Building and signing an iPad app requires macOS and Xcode. Windows can run the Flutter tests and build Android apps, but cannot produce an iPad build.

1. Install Flutter and Xcode on a Mac. Open Xcode once and complete its setup.
2. In this folder, run `flutter pub get` and `flutter doctor`.
3. Open `ios/Runner.xcworkspace` in Xcode. Under Runner → Signing & Capabilities, choose your Apple team and a unique bundle identifier if needed.
4. Connect the iPad, trust the Mac, and run `flutter devices` followed by `flutter run -d <device-id>`.
5. For distribution, configure signing in Xcode and use `flutter build ipa`. TestFlight distribution requires an Apple Developer account.

The interface adapts to portrait, landscape and narrower windows. Dashboard opens first by default. Settings can change the opening view to Dashboard, Order slips or Sales.

## Try it on Android

Install Flutter and the Android SDK, then run `flutter pub get`, `flutter devices` and `flutter run -d <device-id>`. A debug APK can be built with `flutter build apk --debug`. Configure a release signing key before distributing a release APK.

## Move existing records

1. In the original Android app, open Reports → Data exchange and export a snapshot. Keep a backup.
2. Transfer the JSON file to the iPad or Android device using a file-sharing method you trust.
3. In Flutter J-POS, open Data exchange → Import file and select the snapshot. Records are matched by ID. New records such as cash sessions are optional in older snapshots.
4. Check the menu, open orders and report totals before using the new app for live sales. Older snapshots may need the floor layout arranged again.

The two apps have separate local databases. Export a fresh snapshot from the old app after its last sale. The Flutter app can also export snapshots and catalogs. Snapshots now include cash movements, cash sessions, archived reporting periods and the audit log.

## Using the app

- **Dashboard** shows today's real figures: total sales, orders, average order, cash and non-cash sales, discounts, refunds, net sales and expected cash in the drawer. It also shows a sales graph with labelled axes, the cash position, and the latest sales order slips. Cash slips show `Cash received − Total = Change`. Tap a slip to open it or print it.
- **Order slips** shows unpaid orders with clear numbers. Numbers use a type prefix and a daily sequence: `DIN-20261223-001` (dine-in), `TAK-...` (takeaway or delivery), `QCK-...` (quick total), `EVT-...` (event). The date in the number keeps old numbers unique when the daily sequence restarts.
- **Sales** shows tables, open orders and an **Order slips** tab with the same unpaid slips. **Red** means the customer is still seated. **Green** means the customer has left. Paying an order does not free the table. When all orders on a table are settled, tap the table and choose **Customer left (free table)**. Order type includes Event for event sales.
- **New order** supports itemised orders, quick-total orders, discounts on itemised orders, and extra charges.
- **Payments** ask for cash received when the method is Cash, offer quick amount buttons, show the calculation (`RM20.00 − RM17.00 = RM3.00`), and block payment when cash is too low. Received cash and change are saved with the payment and shown on the slip and in Sales history. Print slip prints an 80 mm order slip. Non-cash payments do not enter physical cash.
- **Cash management** tracks one day at a time: opening cash, cash sales (from paid cash orders, never added again by hand), other Cash In (deposits), Cash In total, cash refunds, Cash Out (expenses, purchases, withdrawals), Cash Out total, expected cash in the drawer, counted cash and discrepancy. Old expense records recorded in "Money out" still count as Cash Out.
- **Sales reports** supports Day, Week, Month and Custom dates, previous-period comparisons with explained increase or decrease, a real X-Y sales line graph with labelled RM axes, a cash flow report and graph (Cash In above zero, Cash Out below zero), payment method and order type breakdowns, and product performance with quantity, revenue and share.
- **Sales help** answers local questions offline, including cash in the drawer, spending, poor sellers, why sales fell and what to improve. OpenAI advice is labelled **Ask OpenAI** and needs the service address from Data exchange.
- **Settings** sets a 4–8 digit admin PIN, starts a new reporting period with explicit confirmation, shows archived periods and the audit log.
- **Admin PIN**: when set, Food menu, Cash management, Sales history, Sales reports, Sales help, Data exchange and Settings ask for the PIN. Order slips and Sales stay open for cashiers. The PIN is stored as a salted hash on the device.
- **Sales period reset**: the current totals are archived with the operator name, a new reporting period starts, and no records are deleted.
- **Data exchange**: export/import files, set the service address and optional service token, and sync. If both sides changed the menu, the app asks which copy to keep.

## Service sync and AI

The app works locally without a service. Enter the reachable dashboard address and optional service token in Data exchange and tap Sync now. Use HTTPS for internet addresses; local addresses such as `http://192.168.1.20:8000` and `http://127.0.0.1:8000` are also accepted. Sync also runs on launch, resume and every 15 minutes while open. iPadOS may suspend the app, so closed-app background sync is not guaranteed.

OpenAI advice is optional. Set the service address in Data exchange, then configure `OPENAI_API_KEY` and `OPENAI_MODEL` on the dashboard service and restart it. If OpenAI is not configured, the app shows a clear setup message instead of a generic error. An OpenAI request sends the question and aggregated figures only (totals, previous-period comparison, payment breakdown, top and low foods, expenses, peak period and cash position). The server asks for a structured answer: What I noticed, Figures, Why it matters, Recommended action. API charges may apply. Keep the key on the service.

## Checks

Run `flutter analyze` and `flutter test`. The tests cover reports, cash totals, order numbering, table occupancy, a quick-total order, cash payment with change and calculation, table freeing, the Dashboard, and order slips on the Sales page. A real iPad or iOS simulator is still needed to verify printing, photo selection, file exchange and Apple signing.
