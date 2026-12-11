const { test, expect } = require("@playwright/test");

test.skip(!process.env.APP_URL || !process.env.TEST_MOUNT_PATH, "Set APP_URL and TEST_MOUNT_PATH.");

test("registers a mounted Git repository, analyzes two commits, and displays the comparison", async ({ page }) => {
  const mountPath = process.env.TEST_MOUNT_PATH;
  const projectName = `Git E2E ${Date.now()}`;
  await page.goto("/session/new");
  await page.getByLabel("メールアドレス").fill(process.env.TEST_ADMIN_EMAIL || "browser@example.test");
  await page.getByLabel("パスワード").fill(process.env.TEST_ADMIN_PASSWORD || "browser-test-password");
  await page.getByRole("button", { name: "ログイン" }).click();
  await page.getByRole("link", { name: "管理", exact: true }).click();
  await expect(page.getByRole("heading", { name: "管理設定" })).toBeVisible();
  if (await page.getByText(mountPath, { exact: true }).count() === 0) {
    await page.getByLabel("ソース名", { exact: true }).fill("E2E Git fixture");
    await page.getByLabel("許可済みルートからの相対パス").fill(mountPath);
    await page.getByRole("button", { name: "ソースを登録" }).click();
    await expect(page.getByText("読み取り専用ソースを登録しました。")).toBeVisible();
  }
  await page.getByRole("link", { name: "プロジェクト一覧" }).click();
  await page.getByRole("link", { name: "プロジェクトを作成" }).click();
  await expect(page).toHaveURL(/\/projects\/new$/);
  await page.getByLabel("プロジェクト名").fill(projectName);
  await page.getByLabel("入力元").selectOption("mounted");
  await page.getByLabel("登録済みディレクトリ", { exact: true }).selectOption({ label: "E2E Git fixture" });
  await page.getByRole("button", { name: "作成", exact: true }).click();
  await expect(page).toHaveURL(/\/projects\/\d+$/);

  const analyze = page.getByRole("button", { name: "このコミットを解析" });
  await expect(analyze).toHaveCount(2);
  await analyze.last().click();
  await expect(analyze).toHaveCount(1, { timeout: 20_000 });
  await analyze.first().click();
  await expect(analyze).toHaveCount(0, { timeout: 20_000 });

  await page.getByRole("link", { name: "スナップショットを比較" }).click();
  await expect(page.getByRole("heading", { name: "スナップショット比較" })).toBeVisible();
  for (const name of ["added.rb", "changed.rb", "removed.rb"]) {
    await expect(page.getByRole("link", { name, exact: true })).toBeVisible();
  }
});
