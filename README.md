# Nasi Padang Sungai Udang POS

An offline-first Android restaurant POS with a local management dashboard.

## Android

Open `android` in Android Studio and run the app on a tablet. The debug APK is built at `android/app/build/outputs/apk/debug/app-debug.apk`.

- **Tables** opens first. Tap an available table to start a dine-in order, or an occupied table to view its orders and record payment. A table becomes available when all its orders are paid or cancelled. Use Edit floor plan to arrange tables.
- **Counter** on the Tables screen starts and displays takeaway and delivery orders.
- **Order slips** shows unpaid orders as movable slips.
- **Food menu** manages categories, foods, prices and availability. Add, change or remove a food photo when editing an item.
- **Sales history** shows paid, cancelled and refunded transactions. Green means paid, coral means refunded and grey means cancelled.
- **Sales reports** shows daily, weekly and monthly sales and provides data exchange.
- **Sales help** answers supported sales questions using the local records.

Existing orders with a table are classified as dine-in when the database updates. Older orders without a table are classified as takeaway because their delivery type was not recorded.

In the order picker, search by food or category, browse category chips, or use Popular for frequently ordered foods. Tap a food card or its plus button to add it, then review the total before saving.

To print sales, open Reports, select the period and date, then tap Print report. The Android print dialog also offers Save as PDF. The dashboard has a Print report button on Sales overview.

The tablet stores its data locally and continues taking orders without an internet connection. Export a snapshot from Reports → Data exchange to keep a separate copy.

J-POS uses the supplied logo throughout the tablet and dashboard. Food photos appear in the order picker and travel with menu exports and snapshots. Existing foods can remain photo-free.

## Dashboard

See [dashboard setup and data exchange](dashboard/README.md). The local dashboard supports menu editing, reports, history, sales questions and offline browser access.

## Verification and release status

See [testing notes](TESTING.md) for completed checks and remaining device tests. The cloud service and authenticated dashboard have not been provisioned. Automatic exchange requires a reachable service and has not been verified end to end on a physical tablet. The included service is for local development.
