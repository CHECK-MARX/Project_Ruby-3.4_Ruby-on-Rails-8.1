const { test, expect } = require("@playwright/test");
const path = require("node:path");

test.skip(!process.env.APP_URL, "Set APP_URL to the Rails test application.");

async function analyzeFixture(page) {
  await page.goto("/session/new");
  await page.getByLabel("メールアドレス").fill(process.env.TEST_ADMIN_EMAIL || "browser@example.test");
  await page.getByLabel("パスワード").fill(process.env.TEST_ADMIN_PASSWORD || "browser-test-password");
  await page.getByRole("button", { name: "ログイン" }).click();
  await page.getByRole("link", { name: "プロジェクトを作成" }).click();
  await expect(page).toHaveURL(/\/projects\/new$/);
  await page.getByLabel("プロジェクト名").fill(`Browser fixture ${Date.now()}`);
  await page.getByLabel("入力元").selectOption("archive");
  await page.getByLabel("ZIP ファイル", { exact: true }).setInputFiles(
    path.join(__dirname, "../fixtures/files/sample-multilang.zip"),
  );
  await page.getByRole("button", { name: "作成", exact: true }).click();
  await expect(page).toHaveURL(/\/projects\/\d+$/);
  await page.getByRole("button", { name: "解析を開始" }).click();
  const link = page.getByRole("link", { name: "宇宙ビュー" }).first();
  await expect(link).toBeVisible({ timeout: 30_000 });
  await link.click();
}

test("opens the WebGL graph, filters, selects a symbol and shows its source", async ({ page }) => {
  await analyzeFixture(page);
  await expect(page.locator("#universe-canvas canvas")).toBeVisible();
  await page.getByRole("button", { name: "視点リセット" }).click();
  await page.getByLabel("言語", { exact: true }).selectOption("java");
  await page.keyboard.press("/");
  await expect(page.getByLabel("シンボル・パス検索")).toBeFocused();
  await page.getByLabel("シンボル・パス検索").fill("UserService");
  await page.getByRole("button", { name: "UserService", exact: true }).first().click();
  await expect(page.locator("#universe-inspector")).toContainText("services.UserService");
  await expect(page.locator("#universe-inspector .source-code")).toContainText("class UserService");
  if (process.env.BROWSER_EVIDENCE) await page.screenshot({ path: process.env.BROWSER_EVIDENCE, fullPage: true });
  await page.keyboard.press("Escape");
  await expect(page.locator("#universe-inspector")).toContainText("ノードを選択");
});

test("imports SARIF, escapes its message and jumps to the precise line", async ({ page }) => {
  await analyzeFixture(page);
  await page.getByRole("link", { name: "SARIF 検出結果" }).click();
  await expect(page.getByText("診断未取込", { exact: true })).toBeVisible();
  await page.getByLabel("SARIF 2.1.0 ファイル").setInputFiles(
    path.join(__dirname, "../fixtures/files/sample.sarif"),
  );
  await page.getByRole("button", { name: "取り込む" }).click();
  await expect(page.getByText("SARIF の取り込みを受け付けました。")).toBeVisible();
  await expect.poll(async () => {
    const id = new URL(page.url()).pathname.split("/")[2];
    const result = await page.request.get(`/api/v1/snapshots/${id}/findings`);
    return (await result.json()).meta.scan_status;
  }).toBe("imported");
  await page.reload();
  await expect(page.getByText("<script>window.sarifExecuted = true</script>")).toBeVisible();
  await page.getByRole("link", { name: "services/UserService.java:6" }).click();
  await expect(page.locator("#universe-inspector .code-line.marked")).toContainText("User find()");
  expect(await page.evaluate(() => window.sarifExecuted)).toBeUndefined();
});

test("shows the accessible list and source if WebGL is unavailable", async ({ page }) => {
  await page.addInitScript(() => {
    const original = HTMLCanvasElement.prototype.getContext;
    HTMLCanvasElement.prototype.getContext = function (type, ...args) {
      if (type.startsWith("webgl")) return null;
      return original.call(this, type, ...args);
    };
  });
  await analyzeFixture(page);
  await expect(page.getByText("WebGL を利用できないため、一覧を表示しています。")).toBeVisible();
  await page.getByRole("button", { name: "user.rb", exact: true }).first().click();
  await expect(page.locator("#universe-inspector .source-code")).toContainText("module Accounts");
  await expect(page.locator("#universe-inspector .source-code")).toContainText("<script>window.sourceExecuted = true</script>");
  expect(await page.evaluate(() => window.sourceExecuted)).toBeUndefined();
});
