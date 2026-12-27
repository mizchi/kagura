import { defineConfig } from "@playwright/test";

const baseURL = "http://127.0.0.1:5198";
export default defineConfig({
  testMatch: "builder.spec.ts",
  outputDir: "../../../test-results/fx-builder",
  use: { baseURL },
  webServer: { command: "just fx-builder 5198", cwd: "../../..", url: baseURL },
});
