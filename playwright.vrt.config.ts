import { defineConfig } from "@playwright/test";
import base, { serverFor } from "./playwright.config";

export default defineConfig({
  ...base,
  testMatch: "vrt.spec.ts",
  webServer: serverFor("vrt"),
});
