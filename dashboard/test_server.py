import tempfile
import unittest
from unittest.mock import patch
from pathlib import Path

from fastapi.testclient import TestClient
from server import create_app


def snapshot():
    return {"format": "nasipadang-snapshot", "version": 1, "exportedAtMillis": 1,
            "categories": [{"id": "c", "name": "Lauk"}],
            "foods": [{"id": "f", "categoryId": "c", "name": "Ayam", "priceSen": 600, "enabled": True}],
            "tables": [], "orders": []}


class WorkspaceTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        path = (Path(self.temp.name) / "test.db").as_posix()
        self.client = TestClient(create_app(f"sqlite:///{path}"))
        self.client.__enter__()

    def tearDown(self):
        self.client.__exit__(None, None, None)
        self.temp.cleanup()

    def test_revision_prevents_overwriting_newer_data(self):
        self.assertEqual(self.client.get("/api/workspace").json(), {"revision": 0, "data": None})
        body = {"revision": 0, "data": snapshot()}
        self.assertEqual(self.client.put("/api/workspace", json=body).json(), {"revision": 1})
        self.assertEqual(self.client.put("/api/workspace", json=body).status_code, 409)
        self.assertEqual(self.client.get("/api/workspace").json()["data"], snapshot())

    def test_invalid_snapshot_is_rejected(self):
        data = snapshot()
        data["foods"][0]["priceSen"] = -1
        self.assertEqual(self.client.put("/api/workspace", json={"revision": 0, "data": data}).status_code, 422)

    def test_offline_shell_is_served(self):
        for path in ("/", "/sw.js", "/static/app.js", "/static/manifest.webmanifest"):
            self.assertEqual(self.client.get(path).status_code, 200)

    def test_tablet_retries_are_idempotent(self):
        body = {"eventId": "event-1", "deviceId": "tablet-1", "baseCatalogRevision": None,
                "catalogChanged": True, "snapshot": snapshot()}
        first = self.client.post("/api/tablet-sync", json=body)
        self.assertEqual(first.status_code, 200)
        self.assertEqual(first.json()["catalogRevision"], 1)
        self.assertEqual(self.client.post("/api/tablet-sync", json=body).json(), first.json())
        self.assertEqual(self.client.get("/api/workspace").json()["revision"], 1)

    def test_conflicting_menu_is_preserved_and_sales_are_merged(self):
        initial = {"eventId": "event-1", "deviceId": "tablet-1", "baseCatalogRevision": None,
                   "catalogChanged": True, "snapshot": snapshot()}
        self.client.post("/api/tablet-sync", json=initial)
        workspace = self.client.get("/api/workspace").json()
        workspace["data"]["foods"][0]["priceSen"] = 700
        self.assertEqual(self.client.put("/api/workspace", json=workspace).status_code, 200)
        incoming = snapshot()
        incoming["foods"][0]["priceSen"] = 800
        incoming["orders"] = [{"id": "order-1", "status": "PAID"}]
        response = self.client.post("/api/tablet-sync", json={**initial, "eventId": "event-2",
            "baseCatalogRevision": 1, "snapshot": incoming}).json()
        self.assertTrue(response["catalogConflict"])
        self.assertEqual(response["catalogRevision"], 2)
        data = self.client.get("/api/workspace").json()["data"]
        self.assertEqual(data["foods"][0]["priceSen"], 700)
        self.assertEqual(data["orders"][0]["status"], "PAID")

    def test_old_unpaid_snapshot_does_not_replace_refund(self):
        data = snapshot()
        data["orders"] = [{"id": "order-1", "status": "REFUNDED"}]
        self.client.put("/api/workspace", json={"revision": 0, "data": data})
        data["orders"] = [{"id": "order-1", "status": "UNPAID"}]
        response = self.client.post("/api/tablet-sync", json={"eventId": "event-1", "deviceId": "tablet-1",
            "baseCatalogRevision": 1, "catalogChanged": False, "snapshot": data})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(self.client.get("/api/workspace").json()["data"]["orders"][0]["status"], "REFUNDED")

    def test_expenses_merge_and_voids_reach_tablets(self):
        expense = {"id": "expense-1", "category": "STOCK", "amountSen": 2500,
                   "date": "2026-12-23", "note": "Chicken", "voided": False, "updatedAtMillis": 1}
        initial = snapshot()
        initial["expenses"] = [expense]
        body = {"eventId": "event-1", "deviceId": "tablet-1", "baseCatalogRevision": None,
                "catalogChanged": True, "snapshot": initial}
        self.assertEqual(self.client.post("/api/tablet-sync", json=body).status_code, 200)
        newer = snapshot()
        newer["expenses"] = [{**expense, "voided": True, "updatedAtMillis": 2}]
        response = self.client.post("/api/tablet-sync", json={**body, "eventId": "event-2",
            "deviceId": "tablet-2", "catalogChanged": False, "snapshot": newer})
        self.assertTrue(response.json()["expenses"][0]["voided"])
        stale = self.client.post("/api/tablet-sync", json={**body, "eventId": "event-3", "catalogChanged": False})
        self.assertTrue(stale.json()["expenses"][0]["voided"])
        self.assertTrue(self.client.get("/api/workspace").json()["data"]["expenses"][0]["voided"])

    def test_invalid_expense_is_rejected(self):
        data = snapshot()
        data["expenses"] = [{"id": "e", "category": "STOCK", "amountSen": -1,
                             "date": "2026-12-23", "updatedAtMillis": 1}]
        self.assertEqual(self.client.put("/api/workspace", json={"revision": 0, "data": data}).status_code, 422)

    def test_tablet_receives_latest_orders_and_tables(self):
        data = snapshot()
        data["orders"] = [{"id": "o", "status": "UNPAID", "tableId": "t", "updatedAtMillis": 20}]
        data["tables"] = [{"id": "t", "number": "1", "positionX": 30, "updatedAtMillis": 20}]
        body = {"eventId": "first", "deviceId": "tablet", "baseCatalogRevision": None,
                "catalogChanged": True, "snapshot": data}
        self.assertEqual(self.client.post("/api/tablet-sync", json=body).status_code, 200)
        stale = snapshot()
        stale["orders"] = [{"id": "o", "status": "UNPAID", "tableId": "old", "updatedAtMillis": 10}]
        stale["tables"] = [{"id": "t", "number": "2", "positionX": 5, "updatedAtMillis": 10}]
        response = self.client.post("/api/tablet-sync", json={**body, "eventId": "second",
            "catalogChanged": False, "snapshot": stale}).json()
        self.assertEqual(response["orders"][0]["tableId"], "t")
        self.assertEqual(response["tables"][0]["positionX"], 30)

    def test_ai_advice_requires_configuration_and_uses_summary(self):
        body = {"question": "What should we focus on?", "period": "DAY", "dateRange": "2026-12-23",
                "grossSen": 1850, "refundSen": 0, "netSen": 1850, "payments": 1,
                "byChannel": {"Takeaway": 1850}, "byMethod": {"Cash": 1850}, "topFoods": {"Ayam": 1},
                "discountSen": 50, "cashSalesSen": 1850, "nonCashSalesSen": 0,
                "previousNetSen": 1200, "expensesSen": 400, "byExpense": {"Stock / ingredients": 400},
                "lowFoods": {"Sayur": 1}, "peakHour": "12:00",
                "cash": {"opening": 20000, "expected": 21850, "counted": 21800, "discrepancy": -50}}
        with patch.dict("os.environ", {"OPENAI_API_KEY": "", "OPENAI_MODEL": ""}):
            self.assertEqual(self.client.post("/api/sales-advice", json=body).status_code, 503)
        with patch.dict("os.environ", {"OPENAI_API_KEY": "test", "OPENAI_MODEL": "test-model"}), \
                patch("server.generate_sales_advice", return_value="What I noticed: ...") as generate:
            response = self.client.post("/api/sales-advice", json=body)
            self.assertEqual(response.json()["answer"], "What I noticed: ...")
            sent = generate.call_args.args[0]
            self.assertEqual(sent.grossSen, 1850)
            self.assertEqual(sent.previousNetSen, 1200)
            self.assertEqual(sent.cash["discrepancy"], -50)

    def test_new_cash_records_sync_merge_and_get_backed_up(self):
        data = snapshot()
        data["cashMovements"] = [{"id": "m1", "direction": "OUT", "category": "PURCHASE",
                                  "amountSen": 300, "date": "2026-12-23", "note": "", "voided": False,
                                  "updatedAtMillis": 10}]
        data["cashSessions"] = [{"id": "2026-12-23", "openingCashSen": 20000, "updatedAtMillis": 10}]
        data["auditLog"] = [{"id": "a1", "action": "CASH_OPENING", "detail": "Opening",
                             "actor": "Staff", "atMillis": 10}]
        body = {"eventId": "cash-1", "deviceId": "tablet-1", "baseCatalogRevision": None,
                "catalogChanged": True, "snapshot": data}
        first = self.client.post("/api/tablet-sync", json=body)
        self.assertEqual(first.status_code, 200)
        self.assertEqual(first.json()["cashMovements"][0]["id"], "m1")
        newer = snapshot()
        newer["cashMovements"] = [{**data["cashMovements"][0], "voided": True, "updatedAtMillis": 20}]
        newer["cashSessions"] = [{**data["cashSessions"][0], "countedCashSen": 19700, "updatedAtMillis": 20}]
        second = self.client.post("/api/tablet-sync", json={**body, "eventId": "cash-2",
            "catalogChanged": False, "snapshot": newer}).json()
        self.assertTrue(second["cashMovements"][0]["voided"])
        self.assertEqual(second["cashSessions"][0]["countedCashSen"], 19700)
        self.assertEqual(second["auditLog"][0]["id"], "a1")
        saved = self.client.get("/api/workspace").json()["data"]
        self.assertTrue(saved["cashMovements"][0]["voided"])
        backups = list((Path(self.temp.name) / "backups").glob("workspace-*.json"))
        self.assertTrue(backups)

    def test_service_token_protects_api_when_configured(self):
        with patch.dict("os.environ", {"POS_API_TOKEN": "secret-token"}):
            self.assertEqual(self.client.get("/api/workspace").status_code, 401)
            ok = self.client.get("/api/workspace", headers={"Authorization": "Bearer secret-token"})
            self.assertEqual(ok.status_code, 200)
            self.assertEqual(self.client.get("/api/health").status_code, 200)

    def test_health_reports_openai_status(self):
        with patch.dict("os.environ", {"OPENAI_API_KEY": "", "OPENAI_MODEL": ""}):
            self.assertEqual(self.client.get("/api/health").json()["ai"], "not configured")
        with patch.dict("os.environ", {"OPENAI_API_KEY": "test", "OPENAI_MODEL": "test-model"}):
            self.assertEqual(self.client.get("/api/health").json()["ai"], "configured")


if __name__ == "__main__":
    unittest.main()
