const { request } = require("@playwright/test");
const assert = require("node:assert/strict");

async function run() {
  const baseURL = process.env.APP_URL;
  const snapshot = process.env.BENCHMARK_SNAPSHOT_ID;
  assert(baseURL && snapshot, "Set APP_URL and BENCHMARK_SNAPSHOT_ID");
  const api = await request.newContext({ baseURL, timeout: 10000 });
  try {
    const login = await api.get("/session/new");
    const token = (await login.text()).match(/name="authenticity_token" value="([^"]+)"/)?.[1];
    assert(token, "Missing CSRF form token");
    const response = await api.post("/session", {
      form: { authenticity_token: token, email_address: process.env.TEST_ADMIN_EMAIL || "browser@example.test",
        password: process.env.TEST_ADMIN_PASSWORD || "browser-test-password" },
    });
    assert(response.ok(), "Login request failed");
    const path = `/api/v1/snapshots/${snapshot}/graph`;
    const warmed = await api.get(`${path}?level=symbol`);
    assert(warmed.ok(), "Graph API request failed");
    const { data } = await warmed.json();
    assert.equal(data.nodes.length, 1000);
    assert.equal(data.links.length, 2000);
    assert.equal(data.truncated, true);
    const fileView = await api.get(`${path}?level=file`);
    assert(fileView.ok(), "File graph warm-up failed");
    await fileView.body();

    const elapsed = await Promise.all(Array.from({ length: 10 }, async () => {
      const started = performance.now();
      const result = await api.get(`${path}?level=file`);
      assert(result.ok(), "Graph API response failed");
      await result.body();
      return performance.now() - started;
    }));
    elapsed.sort((a, b) => a - b);
    const p95 = Math.round(elapsed[Math.ceil(elapsed.length * 0.95) - 1]);
    process.stdout.write(`10 concurrent graph requests, p95 ${p95}ms\n`);
    assert(p95 <= 1000, "Graph API p95 exceeds one second");
  } finally {
    await api.dispose();
  }
}

run().catch(error => {
  process.stderr.write(`${error.message}\n`);
  process.exitCode = 1;
});
