import tempfile
import unittest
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


if __name__ == "__main__":
    unittest.main()
