import { defineConfig } from "@playwright/test";

const e2ePort = Number.parseInt(process.env.PORT ?? "4173", 10);
const e2eBaseURL = `http://127.0.0.1:${e2ePort}`;
const chromiumArgs = [
  "--enable-unsafe-webgpu",
  // Headless Chromium on macOS needs Metal for WebGPU canvas readback.
  ...(process.env.KAGURA_PLAYWRIGHT_CHROMIUM_ARGS ??
    (process.platform === "darwin" ? "--enable-gpu --use-angle=metal" : ""))
    .split(/\s+/)
    .filter(Boolean),
];

export function serverFor(suite: "all" | "smoke" | "vrt") {
  return {
    command: `node scripts/serve-wasm-smoke.mjs ${suite}`,
    env: { PORT: String(e2ePort) },
    url: `${e2eBaseURL}/healthz/${suite}`,
    timeout: 120_000,
    reuseExistingServer: process.env.PLAYWRIGHT_REUSE_SERVER === "1",
  };
}

export default defineConfig({
  testDir: "./e2e",
  // Public release pages use playwright.pages.config.mjs and a static site.
  testIgnore: ["pages*.spec.ts", "**/runtime-session/**"],
  timeout: 30_000,
  retries: process.env.CI ? 2 : 0,
  use: {
    baseURL: e2eBaseURL,
    browserName: "chromium",
    headless: true,
    launchOptions: {
      args: chromiumArgs,
      // Escape hatch for sandboxes that ship a Chromium the pinned Playwright
      // did not download. Unset in CI, where `playwright install` provides one.
      ...(process.env.KAGURA_PLAYWRIGHT_CHROMIUM_PATH
        ? { executablePath: process.env.KAGURA_PLAYWRIGHT_CHROMIUM_PATH }
        : {}),
    },
  },
  webServer: serverFor("all"),
});
