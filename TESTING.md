# Testing notes

## Completed

- Android debug APK, unit tests and instrumentation APK built successfully.
- Dashboard data tests passed, including retry handling, conflicting menus, preserving completed transactions and merging voided expenses.
- Browser smoke test passed for importing a snapshot, editing a price, recording an expense, opening report options, saving and reopening the dashboard offline.

## Device verification

An earlier Pixel Tablet run booted and installed both APKs, but instrumentation attempts failed during process startup while Android reported widespread startup delays. The current build's device tests remain unverified.

On a working tablet or emulator, check the following with a test database.

1. Create a category and food, then create and move a table.
2. Create an itemised order and a quick-total order. Record cash and other supported payments.
3. Cancel an unpaid order and fully refund a paid order. Check history, reasons and report totals.
4. Restart the app without connectivity and confirm that the data remains available.
5. Export a snapshot, import it into the dashboard and verify the menu and totals. Export a changed menu and import it on the tablet.
6. With a configured service, check a sync, a retry after disconnection and a simultaneous menu edit. Confirm the conflict choice and resulting menu on both sides.
7. Check that Order slips opens first, Sales places Counter on the right on a wide screen, and the table zoom controls work.
8. Create GrabFood, ShopeeFood and Other delivery orders. Cancel an unpaid order and check its history colour.
9. Record and void a Money out entry. Check the report with expenses and the graph both enabled and disabled, including the print preview.

## Automated checks

From the `android` folder on Windows:

```powershell
.\gradlew.bat :app:assembleDebug :app:testDebugUnitTest :app:assembleDebugAndroidTest
.\gradlew.bat :app:connectedDebugAndroidTest
```

From the `dashboard` folder after installing its requirements:

```powershell
.\.venv\Scripts\python.exe -m unittest -v
```

The optional browser test `test_browser.cjs` requires Node.js, Playwright and Microsoft Edge. It starts a separate local service with a temporary test database.
