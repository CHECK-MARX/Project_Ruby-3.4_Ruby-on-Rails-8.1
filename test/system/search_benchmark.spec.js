const { test, expect } = require("@playwright/test");

test.skip(!process.env.APP_URL || !process.env.BENCHMARK_SNAPSHOT_ID, "Set APP_URL and BENCHMARK_SNAPSHOT_ID.");

test("returns and highlights a symbol search within half a second at the warm median", async ({ page }) => {
  await page.goto("/session/new");
  await page.getByLabel("メールアドレス").fill(process.env.TEST_ADMIN_EMAIL || "browser@example.test");
  await page.getByLabel("パスワード").fill(process.env.TEST_ADMIN_PASSWORD || "browser-test-password");
  await page.getByRole("button", { name: "ログイン" }).click();
  await expect(page.getByRole("heading", { name: "プロジェクト", exact: true })).toBeVisible();
  await page.goto(`/snapshots/${process.env.BENCHMARK_SNAPSHOT_ID}/universe`);
  await expect(page.getByRole("status")).toContainText("1000 ノード", { timeout: 15_000 });

  const search = page.getByLabel("シンボル・パス検索");
  const samples = [];
  for (let i = 0; i < 6; i++) {
    const name = `symbol${8999 - i}`;
    const started = performance.now();
    await search.fill(name);
    await page.getByRole("button", { name, exact: true }).waitFor({ state: "visible" });
    if (i > 0) samples.push(performance.now() - started);
  }
  const median = Math.round(samples.sort((a, b) => a - b)[2]);
  process.stdout.write(`Warm search median: ${median}ms\n`);
  expect(median).toBeLessThanOrEqual(500);
});
