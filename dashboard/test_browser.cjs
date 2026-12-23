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
    { cwd: __dirname, windowsHide: true, env: { ...process.env, DATABASE_URL: "sqlite:///" + db.replaceAll("\\", "/") }, stdio: "ignore" });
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
    await page.locator("#import").setInputFiles({
      name: "snapshot.json", mimeType: "application/json",
      buffer: Buffer.from(JSON.stringify({ format: "nasipadang-snapshot", version: 1,
        exportedAtMillis: Date.now(), categories: [{ id: "c", name: "Lauk" }],
        foods: [{ id: "f", categoryId: "c", name: "Ayam", priceSen: 600, enabled: true }],
        tables: [], orders: [] }))
    });
    await page.getByRole("button", { name: "Money out", exact: true }).click();
    await page.getByRole("button", { name: "Add expense" }).click();
    await page.getByLabel("Amount (RM)").fill("12.50");
    await page.getByLabel("Note (optional)").fill("Chicken");
    await page.getByRole("button", { name: "Save expense" }).click();
    await page.getByText("Chicken", { exact: true }).waitFor();
    await page.getByRole("button", { name: "Overview", exact: true }).click();
    await page.getByLabel("Include Money out").check();
    await page.getByText("Net sales less recorded expenses", { exact: false }).waitFor();
    await page.getByLabel("Show sales graph").check();
    await page.getByText("Gross sales by hour", { exact: true }).waitFor();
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
