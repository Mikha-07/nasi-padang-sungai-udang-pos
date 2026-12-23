# Nasi Padang Sungai Udang POS

An offline-first Android restaurant POS with a local management dashboard.

## Android

Open `android` in Android Studio and run the app on a tablet. The debug APK is built at `android/app/build/outputs/apk/debug/app-debug.apk`.

- **Board** shows unpaid orders and supports itemised orders, quick totals and payments.
- **Menu** manages categories, foods, prices and availability. Add, change or remove a food photo when editing an item.
- **Tables** manages the floor plan and occupancy.
- **History** shows completed, cancelled and refunded transactions.
- **Reports** shows daily, weekly and monthly sales and provides data exchange.
- **Ask** answers supported sales questions using the local records.

The tablet stores its data locally and continues taking orders without an internet connection. Export a snapshot from Reports → Data exchange to keep a separate copy.

J-POS uses the supplied logo throughout the tablet and dashboard. Food photos appear in the order picker and travel with menu exports and snapshots. Existing foods can remain photo-free.

## Dashboard

See [dashboard setup and data exchange](dashboard/README.md). The local dashboard supports menu editing, reports, history, sales questions and offline browser access.

## Verification and release status

See [testing notes](TESTING.md) for completed checks and remaining device tests. The cloud service and authenticated dashboard have not been provisioned. Automatic exchange requires a reachable service and has not been verified end to end on a physical tablet. The included service is for local development.
