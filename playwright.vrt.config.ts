import { defineConfig } from "@playwright/test";
import base, { serverFor } from "./playwright.config.ts";

export default defineConfig({
  ...base,
  testMatch: "vrt.spec.ts",
  webServer: serverFor("vrt"),
});
