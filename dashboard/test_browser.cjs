// Run with Playwright installed and Microsoft Edge available.
const { chromium } = require("playwright");
const { spawn } = require("node:child_process");
const { randomUUID } = require("node:crypto");
const fs = require("node:fs/promises");
const path = require("node:path");
const net = require("node:net");
const assert = require("node:assert/strict");

async function main() {
  const port = await new Promise(resolve => {
    const server = net.createServer();
    server.listen(0, "127.0.0.1", () => {
      const p = server.address().port;
      server.close(() => resolve(p));
    });
  });
  const db = path.join(__dirname, ".venv", "browser-" + randomUUID() + ".db");
  const python = process.env.POS_PYTHON || path.join(__dirname, ".venv", "Scripts", "python.exe");
  const server = spawn(python, ["-m", "uvicorn", "server:app", "--host", "127.0.0.1", "--port", String(port)],
    { cwd: __dirname, windowsHide: true,
      env: { ...process.env, OPENAI_API_KEY: "", OPENAI_MODEL: "",
        DATABASE_URL: "sqlite:///" + db.replaceAll("\\", "/") }, stdio: "ignore" });
  const url = "http://127.0.0.1:" + port;
  let browser;
  try {
    let ready = false;
    for (let i = 0; i < 100; i++) {
      try { ready = (await fetch(url + "/api/workspace")).ok; } catch {}
      if (ready) break;
      await new Promise(r => setTimeout(r, 300));
    }
    assert(ready, "Dashboard service did not start");
    browser = await chromium.launch({ channel: "msedge", headless: true });
    const context = await browser.newContext();
    const page = await context.newPage();
    await page.goto(url);
    await page.evaluate(() => { window.print = () => { window.printRequested = true; }; });
    await page.getByRole("button", { name: "Print report" }).click();
    assert.equal(await page.evaluate(() => window.printRequested), true);
    const now = Date.now();
    const paidOrder = {
      id: "order-cash-1", orderNo: "DIN-20261223-001", channel: "DINE_IN", status: "PAID",
      totalSen: 1700, discountSen: 0, createdAtMillis: now, updatedAtMillis: now,
      statusChangedAtMillis: now,
      lines: [{ foodItemId: "f", itemName: "Ayam", quantity: 1, unitPriceSen: 1700 }],
      payment: { amountSen: 1700, method: "CASH", paidAtMillis: now,
        amountReceivedSen: 2000, changeSen: 300 },
    };
    await page.locator("#import").setInputFiles({
      name: "snapshot.json", mimeType: "application/json",
      buffer: Buffer.from(JSON.stringify({ format: "nasipadang-snapshot", version: 1,
        exportedAtMillis: now, categories: [{ id: "c", name: "Lauk" }],
        foods: [{ id: "f", categoryId: "c", name: "Ayam", priceSen: 600, enabled: true }],
        tables: [], orders: [paidOrder] }))
    });
    // Sales graph with labelled axes is visible without any toggle.
    await page.getByRole("heading", { name: "Sales graph", exact: true }).waitFor();
    assert.ok(await page.locator("svg.chart").count() >= 2, "Expected sales and cash flow graphs");
    // Sales order slips show the cash calculation on the overview.
    await page.getByRole("heading", { name: "Sales order slips", exact: true }).waitFor();
    await page.getByText("Cash received RM20.00 − Total RM17.00 = Change RM3.00", { exact: true }).first().waitFor();
    // Cash Out section (no "Money out" wording).
    await page.getByRole("button", { name: "Cash Out", exact: true }).click();
    await page.getByRole("button", { name: "Add expense" }).click();
    await page.getByLabel("Amount (RM)").fill("12.50");
    await page.getByLabel("Note (optional)").fill("Chicken");
    await page.getByRole("button", { name: "Save expense" }).click();
    await page.getByText("Chicken", { exact: true }).waitFor();
    await page.getByRole("button", { name: "Overview", exact: true }).click();
    await page.getByLabel("Include Cash Out entries in net view").check();
    await page.getByText("Net sales less recorded Cash Out", { exact: false }).waitFor();
    // History shows the order number and the cash calculation in the slip.
    await page.getByRole("button", { name: "History", exact: true }).click();
    await page.getByText("Order DIN-20261223-001", { exact: true }).waitFor();
    await page.getByRole("button", { name: "Details", exact: true }).click();
    await page.locator("#dialog").getByText("Cash received RM20.00", { exact: true }).waitFor();
    await page.locator("#dialog").getByText("Cash received RM20.00 − Total RM17.00 = Change RM3.00", { exact: true }).waitFor();
    await page.locator("#dialog").getByRole("button", { name: "Close" }).click();
    // Assistant shows the OpenAI status and a clear setup message when OpenAI is not configured.
    await page.getByRole("button", { name: "Assistant", exact: true }).click();
    await page.getByText("OpenAI is not set up on the service yet", { exact: false }).waitFor();
    await page.getByLabel("Your question").fill("What should we improve?");
    await page.getByRole("button", { name: "Ask OpenAI" }).click();
    await page.getByText("Set OPENAI_API_KEY", { exact: false }).first().waitFor();
    await page.getByRole("button", { name: "Menu", exact: true }).click();
    await page.getByRole("button", { name: "Edit", exact: true }).click();
    await page.getByLabel("Price (RM)").fill("7.00");
    const photo = await page.evaluate(() => {
      const canvas = document.createElement("canvas"); canvas.width = 32; canvas.height = 32;
      const ctx = canvas.getContext("2d"); ctx.fillStyle = "#f05a28"; ctx.fillRect(0, 0, 32, 32);
      return canvas.toDataURL("image/png").split(",")[1];
    });
    await page.locator("#dialog input[type=file]").setInputFiles({
      name: "food.png", mimeType: "image/png", buffer: Buffer.from(photo, "base64")
    });
    await page.locator("#dialog .food-photo").waitFor();
    await page.getByRole("button", { name: "Save", exact: true }).click();
    await page.getByRole("button", { name: "Save to local service" }).click();
    await page.getByRole("status").filter({ hasText: "Saved to the local service" }).waitFor();
    const data = await (await fetch(url + "/api/workspace")).json();
    assert.equal(data.data.foods[0].priceSen, 700);
    assert.ok(data.data.foods[0].photoBase64);
    assert.equal(data.data.expenses[0].amountSen, 1250);
    const health = await (await fetch(url + "/api/health")).json();
    assert.equal(health.ai, "not configured");
    await page.evaluate(() => navigator.serviceWorker.ready);
    await context.setOffline(true);
    await page.reload();
    await page.getByRole("button", { name: "Menu", exact: true }).click();
    await page.getByText("Ayam · RM7.00").waitFor();
    console.log("Dashboard browser and offline smoke test passed.");
  } finally {
    if (browser) await browser.close();
    server.kill();
    await new Promise(resolve => server.once("exit", resolve));
    await fs.unlink(db).catch(() => {});
  }
}
main().catch(e => { console.error(e); process.exitCode = 1; });
