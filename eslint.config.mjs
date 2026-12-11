import js from "@eslint/js";
import globals from "globals";

export default [
  {
    ignores: ["app/assets/builds/**", "test/fixtures/**", "test-results/**", "playwright-report/**"],
  },
  {
    files: ["app/javascript/**/*.{js,mjs}"],
    ...js.configs.recommended,
    languageOptions: { globals: globals.browser },
  },
  {
    files: ["test/**/*.{js,mjs,cjs}", "playwright.config.js"],
    ...js.configs.recommended,
    languageOptions: { globals: { ...globals.node, ...globals.browser } },
  },
];
