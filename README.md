# Nasi Padang Sungai Udang POS

An offline-first Android restaurant POS with a local management dashboard.

## Android

Open `android` in Android Studio and run the app on a tablet. The debug APK is built at `android/app/build/outputs/apk/debug/app-debug.apk`.

- **Floor plan** opens first. Tap a vacant table to start an order, or an occupied table to see its open orders and record payment. Use Arrange tables to edit the layout.
- **Paper board** shows unpaid orders as movable slips. The floor plan also offers orders without a table.
- **Menu** manages categories, foods, prices and availability. Add, change or remove a food photo when editing an item.
- **History** shows completed, cancelled and refunded transactions.
- **Reports** shows daily, weekly and monthly sales and provides data exchange.
- **Ask** answers supported sales questions using the local records.

In the order picker, search by food or category, browse category chips, or use Popular for frequently ordered foods. Tap a food card or its plus button to add it, then review the total before saving.

To print sales, open Reports, select the period and date, then tap Print report. The Android print dialog also offers Save as PDF. The dashboard has a Print report button on Sales overview.

The tablet stores its data locally and continues taking orders without an internet connection. Export a snapshot from Reports → Data exchange to keep a separate copy.

J-POS uses the supplied logo throughout the tablet and dashboard. Food photos appear in the order picker and travel with menu exports and snapshots. Existing foods can remain photo-free.

## Dashboard

See [dashboard setup and data exchange](dashboard/README.md). The local dashboard supports menu editing, reports, history, sales questions and offline browser access.

## Verification and release status

See [testing notes](TESTING.md) for completed checks and remaining device tests. The cloud service and authenticated dashboard have not been provisioned. Automatic exchange requires a reachable service and has not been verified end to end on a physical tablet. The included service is for local development.
