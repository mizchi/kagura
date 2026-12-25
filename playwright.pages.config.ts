import { defineConfig } from '@playwright/test';

const metal = process.platform === 'darwin';
const explicitUrl = process.env.KAGURA_PAGES_URL;
const localUrl = 'http://127.0.0.1:8082/kagura/';
export default defineConfig({
  testDir: './e2e',
  testMatch: 'pages*.spec.ts',
  timeout: 60_000,
  workers: 1,
  outputDir: 'test-results/pages',
  // An explicit URL is already being served, possibly from GitHub Pages.
  // Otherwise never reuse a server: it could be serving another build.
  ...(explicitUrl ? {} : {webServer: {
    command: 'bash scripts/serve-pages.sh 8082',
    url: localUrl,
    reuseExistingServer: false,
  }}),
  use: {
    baseURL: explicitUrl || localUrl,
    viewport: {width: 1280, height: 900},
    ...(metal ? {channel: 'chrome'} : {}),
    launchOptions: {args: ['--enable-unsafe-webgpu', ...(process.env.KAGURA_PLAYWRIGHT_CHROMIUM_ARGS ??
      (metal ? '--enable-gpu --use-angle=metal' : '--use-angle=swiftshader --enable-unsafe-swiftshader'))
      .split(/\s+/).filter(Boolean)]},
    trace: {mode: 'retain-on-failure', screenshots: false},
  },
});
