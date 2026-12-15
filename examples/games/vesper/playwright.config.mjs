import { defineConfig } from "@playwright/test";

const port = Number(process.env.VESPER_PORT || 5196);
const baseURL = "http://127.0.0.1:" + port;
const metal = process.platform === "darwin";
export default defineConfig({
  testDir: "./e2e",
  workers: 1,
  timeout: 45000,
  outputDir: "../../../test-results/vesper",
  use: {
    baseURL,
    viewport: { width: 1280, height: 720 },
    ...(metal ? { channel: "chrome" } : {}),
    launchOptions: {
      args: metal
        ? ["--enable-unsafe-webgpu", "--enable-gpu", "--use-angle=metal"]
        : [
            "--enable-unsafe-webgpu",
            "--use-angle=swiftshader",
            "--enable-unsafe-swiftshader",
          ],
    },
    screenshot: "only-on-failure",
  },
  webServer: {
    command: "node ../../../scripts/dev-server.mjs vesper",
    env: { PORT: String(port) },
    url: baseURL,
    reuseExistingServer: !process.env.CI,
  },
});
