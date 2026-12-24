# Nasi Padang Sungai Udang POS (Johan POS)

An offline-first restaurant POS with a local management dashboard.

## Flutter for iPad and Android

The main shared app is in [flutter_pos](flutter_pos/README.md). It supports:

- order slips with automatic type-based numbers (`DIN`, `TAK`, `QCK`, `EVT`) and a daily sequence plus date
- table occupancy that is separate from payment: red means the customer is still seated, green means the customer has left
- itemised and quick-total orders, discounts, custom charges, event sales and moving orders
- cash payment with cash received, automatic change and a check against short payment
- Cash management: opening cash, Cash In, Cash Out, expected cash, counted cash and discrepancy, with cash sales never double counted
- Sales reports with explained figures, previous-period comparisons, custom dates, real X-Y sales and cash flow graphs, and product performance with share
- local sales answers and optional AI business advice using real POS totals
- admin PIN, audit log, sales period reset that archives instead of deleting, and service token support
- orders, menu photos, reports, expenses, data exchange and optional AI sales advice

An iPad build requires a Mac with Xcode and Apple signing. Export a snapshot from the original Android app before switching devices.

## Android (original app)

The original Kotlin Android app remains in `android` for existing users and data export. It does not include the newer Flutter features (order numbers, cash change calculation, separate table occupancy, Cash management, new reports, PIN, audit log or period reset). Use the Flutter app for new features.

Open `android` in Android Studio and run the app on a tablet. The debug APK is built at `android/app/build/outputs/apk/debug/app-debug.apk`.

- **Order slips** opens first and shows unpaid orders as movable slips.
- **Sales** shows the table layout and counter. A table is occupied while it has an unpaid order.
- **Food menu** manages categories, foods, prices, availability and photos.
- **Sales history** shows paid, cancelled and refunded transactions.
- **Sales reports** shows daily, weekly and monthly sales and optional bar-style graph data.
- **Money out** records spending; voiding keeps the record but removes it from reports.
- **Sales help** answers supported sales questions using local records.

The tablet stores its data locally and continues taking orders without an internet connection. Export a snapshot from Reports → Data exchange to keep a separate copy. Data exchange uses the same snapshot format as the Flutter app; newer cash and audit records are optional.

## Dashboard

See [dashboard setup and data exchange](dashboard/README.md). The local dashboard supports menu editing, reports, history, sales questions and offline browser access. It also supports an optional service token (`POS_API_TOKEN`), automatic JSON backups (newest 30), and a PostgreSQL database through `DATABASE_URL` (for example Neon). No cloud database or public HTTPS service is provisioned here.

## Verification and release status

See [testing notes](TESTING.md). Flutter analysis and tests and dashboard server tests pass. Real iPad/Android device tests, printing, photo/file exchange, a deployed HTTPS service, Neon setup and live OpenAI calls are not verified yet. The included dashboard service is for local development unless it is protected with a token and served over HTTPS.
