# Management dashboard

The dashboard displays sales overview cards, a real sales graph with labelled RM axes, a Cash In / Cash Out graph, a cash position summary, sales order slips with the cash calculation, transaction history, menu and an Assistant. Its browser copy remains available offline after the first successful load. Changes are saved in browser storage until you save them to the local service.

## Run locally on Windows

From the `dashboard` folder in PowerShell:

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m uvicorn server:app --host 127.0.0.1 --port 8000
```

Open [the dashboard](http://127.0.0.1:8000). The local database is stored in `data/dashboard.db`. Keep a backup of this file and export snapshots regularly.

Every successful save or tablet sync also writes a JSON backup to `backups/` next to the SQLite database file. The service keeps the newest 30 backup files. For PostgreSQL, set `POS_BACKUP_DIR` to choose the backup folder.

## Service token

Set `POS_API_TOKEN` to a long random value before exposing the service. API calls must then send `Authorization: Bearer <token>`. The dashboard has a **Service token** field in the header; the tablet has a **Service token** field under Data exchange. Keep the token out of commits and chat. `/api/health` stays open for health checks.

## Cloud database (Neon PostgreSQL)

The service already accepts a PostgreSQL address through `DATABASE_URL`.

1. Create a Neon project and copy its connection string (add `sslmode=require` if Neon shows it).
2. Set these environment variables on an HTTPS host:
   - `DATABASE_URL=postgresql://user:password@host/dbname?sslmode=require`
   - `POS_API_TOKEN=<long random token>`
   - `OPENAI_API_KEY` and `OPENAI_MODEL` (optional, for AI advice)
   - `POS_BACKUP_DIR` (optional backup folder)
3. Start the service with `uvicorn server:app --host 0.0.0.0 --port 8000` behind the host's HTTPS proxy.
4. Enter the HTTPS address and token in the tablet's Data exchange screen and tap Sync now.

No cloud database or public HTTPS service is provisioned by this repository. The included service has token protection only when `POS_API_TOKEN` is set. Use HTTPS before sending real sales data over the internet.

## Exchange data

1. On the tablet, open Reports → Data exchange and export a snapshot.
2. On the dashboard, import the snapshot. Save to the local service to keep the imported data there.
3. Edit the menu under Menu. Export the menu and import it on the tablet to apply changes. Existing sales retain their original item names and prices.

Snapshots now include cash movements, cash sessions, archived reporting periods and the audit log. Older snapshots without these fields still import. Expenses are labelled **Cash Out** in the dashboard.

If the service has a newer copy, export your browser snapshot before reloading the service copy. Import the saved snapshot to recover its sales, and choose which menu to retain.

## Automatic exchange

The Flutter tablet app syncs on launch, resume, every 15 minutes while open, and with Sync now. The original Android app schedules background retries. iPadOS can suspend apps. If both sides changed the menu, the tablet asks which copy to keep.

## Optional AI sales advice

Set `OPENAI_API_KEY` and `OPENAI_MODEL` in the service environment, then restart it. The dashboard **Assistant** shows whether OpenAI is configured and has an **Ask OpenAI** button. The Flutter app has **Ask OpenAI** buttons in Sales help. Both send only the question and aggregated sales figures. The service asks OpenAI for a short structured answer (What I noticed, Figures, Why it matters, Recommended action) based only on the supplied figures. Requests can incur API charges. The API key stays on the service.

If OpenAI is not configured, `/api/health` reports `ai: not configured` and the dashboard and app show a clear setup message. Local answers continue to work without AI configuration or internet.

Example for a local Windows PowerShell session (use your own key and a model your account can use):

```powershell
$env:OPENAI_API_KEY = "sk-..."
$env:OPENAI_MODEL = "gpt-4o-mini"
.\.venv\Scripts\python.exe -m uvicorn server:app --host 127.0.0.1 --port 8000
```

## Tests

```powershell
.\.venv\Scripts\python.exe -m unittest -v
```

The optional browser test `test_browser.cjs` needs Playwright (`npm install playwright`) and Microsoft Edge. It checks graphs, order slips, the cash calculation, the OpenAI setup message, saving and offline reload.
