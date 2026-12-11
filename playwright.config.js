const { defineConfig } = require("@playwright/test");

module.exports = defineConfig({
  testDir: "./test",
  testMatch: "**/*.spec.js",
  use: {
    baseURL: process.env.APP_URL,
    browserName: process.env.PLAYWRIGHT_BROWSER || "chromium",
    channel: process.env.PLAYWRIGHT_CHANNEL || undefined,
    launchOptions: {
      args: process.env.PLAYWRIGHT_BROWSER === "firefox" ? [] : process.env.PLAYWRIGHT_NATIVE_GPU === "1"
        ? ["--enable-gpu"] : ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"],
    },
  },
});
