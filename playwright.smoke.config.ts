import { defineConfig } from "@playwright/test";
import base, { serverFor } from "./playwright.config.ts";

export default defineConfig({
  ...base,
  testMatch: "runtime_smoke_*.spec.ts",
  webServer: serverFor("smoke"),
});
