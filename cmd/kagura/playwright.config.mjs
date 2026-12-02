import {defineConfig} from '@playwright/test';
import {chromiumLaunchOptions} from './browser.mjs';
export default defineConfig({
  testDir: './e2e', workers: 1, timeout: 240_000,
  outputDir: '../../test-results/kagura-cli',
  use: {launchOptions: chromiumLaunchOptions()},
});
