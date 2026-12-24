# Testing notes

## Completed

- Flutter: `flutter analyze` passed with no issues.
- Flutter: `flutter test` passed all 10 tests. They cover report dates and refunds, cash totals without double counting, order numbering format, table occupancy separate from payment, quick-total orders, cash payment with change, calculation and table freeing, the new Dashboard (figures, graph, sales order slips, slip detail), and order slips inside the Sales page.
- Dashboard: 13 server tests passed. They cover revisions, snapshot validation, idempotent sync, menu conflict, order/expense/cash/tables merging, backups, token protection, AI request data and the OpenAI status in `/api/health`.
- Dashboard: `node --check static/app.js` passed.
- Dashboard browser smoke test passed with Edge and a temporary Playwright install. It checked the always-visible sales and cash flow graphs, sales order slips with cash calculation, Cash Out naming, History slip calculation, the OpenAI setup message in Assistant, saving, and offline reload.
- Earlier Android build checks are recorded below, but the Android app was not changed in this phase and was not rebuilt.

## Not verified yet

- iPad and Android device runs of the new Flutter features (Dashboard, order slips on Sales, cash payment dialog with calculation, cash management, graphs, PIN gate, period reset, audit log, slip printing).
- Real printing, photo selection, file import/export and Apple signing on an iPad.
- Automatic tablet sync against a deployed HTTPS service with a token.
- Neon PostgreSQL connection and HTTPS deployment.
- Live OpenAI advice (tests use a mock for the AI call; the browser smoke test checks the clear setup message when OpenAI is not configured).

## Device verification

On a tablet or simulator with a test database, check:

1. Create a category, food and table. Create a dine-in order: the table turns red and the order number is `DIN-<date>-001`.
2. Create a second dine-in order on the same table, a quick-total order (`QCK-...`), a takeaway order (`TAK-...`) and an event order (`EVT-...`). Check that numbers increase and do not repeat after a restart.
3. Record a cash payment below the total: confirm is blocked. Pay RM18.50 with RM20.00: check the dialog shows the calculation `RM20.00 − RM18.50 = RM1.50`, change is RM1.50 and saved. Open Sales history, tap the order and check the calculation, then use Print slip. Check the table is still red, then use "Customer left (free table)" to turn it green.
4. Record a card or QR payment and check it does not enter the cash drawer.
5. Add an itemised discount and a custom charge. Check totals and that reports show total discounts.
6. In Cash management set opening cash, add Cash In and Cash Out, pay a cash order, enter counted cash and check expected cash and discrepancy. Confirm cash sales are not added again by hand.
7. Open Sales reports: change period to Day, Week, Month and Custom dates; check comparison wording, sales graph axes, cash flow graph, cash flow report and product share.
8. Ask local questions: cash in drawer, spending this month, poor sellers, why sales fell, what to improve.
9. Set an admin PIN, lock the app, and confirm management screens ask for the PIN while Order slips and Sales stay open. Check the PIN survives restart and app pause relocks.
10. Start a new reporting period with name and RESET confirmation. Check archived period totals, audit log entries, and that old orders remain in Sales history.
11. Export a snapshot, import it into the dashboard and save. Confirm backups appear next to the dashboard database. With `POS_API_TOKEN` set, confirm requests without the token get 401 and the dashboard/tablet token fields work.

## Automated checks

From the `flutter_pos` folder:

```powershell
flutter pub get
flutter analyze
flutter test
```

From the `dashboard` folder:

```powershell
.\.venv\Scripts\python.exe -m unittest -v
```

From the `android` folder (legacy Android app, not changed in this phase):

```powershell
.\gradlew.bat :app:assembleDebug :app:testDebugUnitTest :app:assembleDebugAndroidTest
.\gradlew.bat :app:connectedDebugAndroidTest
```

The optional browser test `test_browser.cjs` requires Node.js, Playwright and Microsoft Edge. It starts a separate local service with a temporary test database.
