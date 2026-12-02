import { defineConfig } from "@playwright/test";
import base, { serverFor } from "./playwright.config";

export default defineConfig({
  ...base,
  testMatch: "runtime_smoke_*.spec.ts",
  webServer: serverFor("smoke"),
});
