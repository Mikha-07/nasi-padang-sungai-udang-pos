# Management dashboard

The dashboard displays sales, transaction history and menu information. Its browser copy remains available offline after the first successful load. Changes are saved in browser storage until you save them to the local service.

## Run locally on Windows

From the `dashboard` folder in PowerShell:

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m uvicorn server:app --host 127.0.0.1 --port 8000
```

Open [the dashboard](http://127.0.0.1:8000). The local database is stored in `data/dashboard.db`. Keep a backup of this file and export snapshots regularly. The service can also use a PostgreSQL database through the `DATABASE_URL` environment variable.

## Exchange data

1. On the tablet, open Reports → Data exchange and export a snapshot.
2. On the dashboard, import the snapshot. Save to the local service to keep the imported data there.
3. Edit the menu under Menu. Export the menu and import it on the tablet to apply changes. Existing sales retain their original item names and prices.

When adding or editing a food, choose an optional photo. Photos are resized and included in menu exports.

If the service has a newer copy, export your browser snapshot before reloading the service copy. Import the saved snapshot to recover its sales, and choose which menu to retain.

## Automatic exchange

The tablet can exchange snapshots with a running service using the address entered under Data exchange. The original Android app schedules background retries. Flutter syncs on launch, resume and every 15 minutes while open, and supports Sync now. iPadOS can suspend the app. If both sides changed the menu, the tablet asks which copy to keep.

The local service is intended for development. A cloud database and a remotely accessible service have not been provisioned. The service does not include authenticated access and should remain local until a production setup is provided. Automatic tablet exchange requires a reachable HTTPS service, so the local loopback address cannot be used directly from the tablet.

## Optional AI sales advice

Set `OPENAI_API_KEY` and `OPENAI_MODEL` in the dashboard service environment, then restart it. Install the updated requirements first. The Flutter app sends a question and aggregated sales figures only when someone taps an AI button in Sales help. Requests can incur API charges. The API key stays on the service.

The local answers continue to work without AI configuration. The bundled service has no authenticated access. Keep it local until an appropriate production deployment is arranged.

## Tests

```powershell
.\.venv\Scripts\python.exe -m unittest -v
```
