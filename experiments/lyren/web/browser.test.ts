import assert from 'node:assert/strict';
import { test } from 'node:test';
import { chromium, expect, type Locator } from '@playwright/test';
import { PNG } from 'pngjs';
import { preview } from 'vite';

// Measure the visible marbles in the composited WebGPU image. The dark board
// and pale stationary bumpers have much lower brightness or saturation.
async function centerY(canvas: Locator) {
  const { data, width, height } = PNG.sync.read(await canvas.screenshot({ scale: 'css' }));
  let sum = 0, count = 0;
  for (let i = 0; i < data.length; i += 4) {
    const r = data[i], g = data[i + 1], b = data[i + 2];
    const max = Math.max(r, g, b);
    if (max < 145 || max - Math.min(r, g, b) < 90) continue;
    count++;
    sum += Math.floor(i / (4 * width));
  }
  assert(count > width * height * 0.05, 'expected visible colored marbles');
  return sum / (count * height);
}

test('WebGPU presents the Lyren world and responds to gravity and pointer input', async t => {
  const server = await preview({
    configFile: false, build: { outDir: 'output/lyren/web' },
    preview: { host: '127.0.0.1', port: 0 },
  });
  t.after(() => server.close());
  const address = server.httpServer.address();
  assert(address && typeof address !== 'string');
  const url = 'http://127.0.0.1:' + address.port;
  const args = process.env.KAGURA_PLAYWRIGHT_CHROMIUM_ARGS ??
    (process.platform === 'darwin' ? '--enable-gpu --use-angle=metal' : '--use-angle=swiftshader --enable-unsafe-swiftshader');
  const browser = await chromium.launch({ args: ['--enable-unsafe-webgpu', ...args.split(/\s+/).filter(Boolean)] });
  t.after(() => browser.close());
  const errors: string[] = [];
  const page = await browser.newPage({ viewport: { width: 960, height: 720 }, deviceScaleFactor: 1.5 });
  page.on('pageerror', error => errors.push(error.message));
  page.on('console', msg => { if (msg.type() === 'error') errors.push(msg.text()); });
  const modules = new Set<string>();
  page.on('response', res => {
    if (res.ok() && res.url().endsWith('.wasm')) modules.add(res.url());
  });
  await page.goto(url);
  const canvas = page.locator('canvas');
  const button = (name: string) => page.getByRole('button', { name, exact: true });
  await expect(page.getByText('WebGPU', { exact: true })).toBeVisible();
  await expect(page.getByLabel('フレームレート')).toHaveText(/\d+ FPS/);
  assert.equal(modules.size, 2);
  const middle = await centerY(canvas);
  assert(middle > 0.3 && middle < 0.7);
  await button('下向き').click();
  await expect.poll(() => centerY(canvas)).toBeGreaterThan(0.8);
  await button('一時停止').click();
  await expect(button('再生')).toBeVisible();
  await expect(page.getByLabel('フレームレート')).toHaveText('— FPS');
  const rect = await canvas.boundingBox();
  assert(rect);
  // Exclude the composited CSS border. Its antialiasing can vary by one
  // color level between screenshots at fractional device pixel ratios.
  const clip = { x: rect.x + 24, y: rect.y + 24, width: rect.width - 48, height: rect.height - 48 };
  const paused = await page.screenshot({ clip });
  assert(paused.equals(await page.screenshot({ clip })), 'pause must stop motion');
  await button('無重力').click();
  await canvas.click({ position: { x: rect.width / 2, y: rect.height - 5 } });
  await expect(button('一時停止')).toBeVisible();
  await expect.poll(() => centerY(canvas)).toBeLessThan(0.72);
  await button('上向き').click();
  await expect.poll(() => centerY(canvas)).toBeLessThan(0.2);
  await button('リセット').click();
  await expect(button('無重力')).toHaveAttribute('aria-pressed', 'true');
  await expect.poll(() => centerY(canvas)).toBeGreaterThan(0.35);

  await page.setViewportSize({ width: 390, height: 844 });
  await page.reload();
  await expect(page.getByText('WebGPU', { exact: true })).toBeVisible();
  const portrait = await canvas.boundingBox();
  assert(portrait && portrait.height > portrait.width);
  await expect.poll(() => centerY(canvas)).toBeGreaterThan(0.3);
  assert.deepEqual(errors, []);

  await page.addInitScript(() => Object.defineProperty(navigator, 'gpu', { value: undefined }));
  await page.reload();
  await expect(page.getByRole('alert')).toContainText('WebGPU を初期化できません');
  await expect(button('リセット')).toBeDisabled();
});
