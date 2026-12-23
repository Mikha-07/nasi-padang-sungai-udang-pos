# Nasi Padang Sungai Udang POS

An offline-first restaurant POS with a local management dashboard.

## Flutter for iPad and Android

The shared app is in [flutter_pos](flutter_pos/README.md). It supports order slips, the sales floor, menu photos, reports, expenses, data exchange and optional AI sales advice. The original Android app remains available below.

An iPad build requires a Mac with Xcode and Apple signing. Export a snapshot from the original Android app before switching devices.

## Android

Open `android` in Android Studio and run the app on a tablet. The debug APK is built at `android/app/build/outputs/apk/debug/app-debug.apk`.

- **Order slips** opens first and shows unpaid orders as movable slips. Tap a slip to view it, change its table or order type, cancel it, or record payment.
- **Sales** shows the table layout. Tap an available table to start a dine-in order, or an occupied table to view its orders. A table becomes available when all its orders are paid or cancelled. Use the minus and plus buttons to zoom, and Edit layout to arrange tables.
- **Counter** appears beside the tables on wide screens and below them on narrow screens. Start takeaway or delivery orders here. Delivery orders can be marked GrabFood, ShopeeFood or another named platform.
- **Food menu** manages categories, foods, prices and availability. Add, change or remove a food photo when editing an item.
- **Sales history** shows paid, cancelled and refunded transactions. Green means paid, coral means refunded and grey means cancelled.
- **Sales reports** shows daily, weekly and monthly sales, order and payment breakdowns, and food totals. Show sales graph and Include Money out are optional. These selections also apply to the printed report.
- **Money out** records stock, rent, wages, utilities and other spending. Void an entry to retain its record while removing it from reports. The report subtracts only recorded expenses when enabled.
- **Sales help** answers supported sales questions using the local records.

Existing orders with a table are classified as dine-in when the database updates. Older orders without a table are classified as takeaway when their delivery type was not recorded. Existing delivery orders without a platform remain in the Other category.

To cancel an unpaid order, tap its slip or open it from Sales, choose Cancel order and enter a reason. For a paid order, open Sales history, view its details and choose Record refund.

In the order picker, search by food or category, browse category chips, or use Popular for frequently ordered foods. Tap a food card or its plus button to add it, then review the total before saving.

To print sales, open Reports, select the period and date, then tap Print report. The Android print dialog also offers Save as PDF. The dashboard has a Print report button on Sales overview.

The tablet stores its data locally and continues taking orders without an internet connection. Export a snapshot from Reports → Data exchange to keep a separate copy.

J-POS uses the supplied logo throughout the tablet and dashboard. Food photos appear in the order picker and travel with menu exports and snapshots. Existing foods can remain photo-free.

## Dashboard

See [dashboard setup and data exchange](dashboard/README.md). The local dashboard supports menu editing, reports, history, sales questions and offline browser access.

## Verification and release status

See [testing notes](TESTING.md) for completed checks and remaining device tests. The cloud service and authenticated dashboard have not been provisioned. Automatic exchange requires a reachable service and has not been verified end to end on a physical tablet. The included service is for local development.
