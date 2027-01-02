import assert from 'node:assert/strict';
import { test, type TestContext } from 'node:test';
import { readdirSync } from 'node:fs';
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

async function setup(t: TestContext, outDir: string) {
  const server = await preview({
    configFile: false, build: { outDir },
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
  const canvas = page.locator('canvas');
  const button = (name: string) => page.getByRole('button', { name, exact: true });
  return { page, url, canvas, button, modules, errors };
}

test('WebGPU presents the Lyren world and responds to gravity and pointer input', async t => {
  const { page, url, canvas, button, modules, errors } = await setup(t, 'output/lyren/web');
  await page.goto(url);
  await expect(page.getByText('WebGPU', { exact: true })).toBeVisible();
  await expect(page.getByLabel('フレームレート')).toHaveText(/\d+ FPS/);
  await expect(page.getByText('JSPI', { exact: true })).toBeVisible();
  assert.equal(modules.size, 2);
  assert([...modules].some(url => url.includes('/jspi-')));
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
  modules.clear();
  await page.addInitScript(() => Object.defineProperty(WebAssembly, 'Suspending', { value: undefined }));
  await page.reload();
  await expect(page.locator('#loop')).toHaveText('poll');
  await expect(page.getByText('WebGPU', { exact: true })).toBeVisible();
  const portrait = await canvas.boundingBox();
  assert(portrait && portrait.height > portrait.width);
  await expect.poll(() => centerY(canvas)).toBeGreaterThan(0.3);
  assert([...modules].some(url => url.includes('/frames-')));
  assert.deepEqual(errors, []);

  await page.addInitScript(() => Object.defineProperty(navigator, 'gpu', { value: undefined }));
  await page.reload();
  await expect(page.getByRole('alert')).toContainText('WebGPU を初期化できません');
  await expect(button('リセット')).toBeDisabled();
});

test('JSPI-only Survivor renders the forest, shoots, pauses, restarts and scrolls on drag', async t => {
  const out = 'output/lyren/jspi-web';
  assert(!readdirSync(out + '/assets').some(name => /^(poll|frames)-/.test(name)));
  const { page, url, canvas, button, modules, errors } = await setup(t, out);
  await page.goto(url + '/?game=survivor');
  await expect(button('スタート')).toBeVisible();
  await expect(page.locator('#loop')).toHaveText('JSPI');
  assert.equal(modules.size, 2);
  assert([...modules].some(url => url.includes('/jspi-')));
  await button('スタート').click();
  const score = page.getByLabel('得点');
  await expect(score).toHaveText('0 点');
  const shot = PNG.sync.read(await canvas.screenshot({ scale: 'css' }));
  // Check the sprite, a corner of the offscreen terrain and the additive light.
  const pixel = (x: number, y: number) => {
    const i = 4 * (Math.floor(shot.height * y) * shot.width + Math.floor(shot.width * x));
    return [...shot.data.subarray(i, i + 3)];
  };
  const [red, green, blue] = pixel(0.5, 0.48);
  assert(red > 200 && green > 120 && blue < 180, 'yellow hood');
  assert(pixel(0.2, 0.65)[1] > 30, 'non-black terrain');
  assert(pixel(0.60, 0.50)[0] > pixel(0.2, 0.65)[0], 'light around player');
  await expect(score).toHaveText('10 点', { timeout: 12500 });
  await page.keyboard.press('Space');
  await expect(button('再生')).toBeVisible();
  await page.keyboard.press('Space');
  await expect(button('一時停止')).toBeVisible();
  await page.keyboard.press('r');
  await expect(button('スタート')).toBeVisible();
  await page.setViewportSize({ width: 390, height: 844 });
  await page.reload();
  await button('スタート').click();
  await expect(score).toHaveText('0 点');
  const rect = await canvas.boundingBox();
  assert(rect && rect.height > rect.width);
  const x = rect.x + rect.width / 2, y = rect.y + rect.height / 2;
  const terrain = { x: rect.x + 14, y: rect.y + rect.height * 0.7, width: 120, height: 84 };
  const before = await page.screenshot({ clip: terrain });
  await page.mouse.move(x, y);
  await page.mouse.down();
  await page.mouse.move(x + 65, y);
  await expect.poll(async () => before.equals(await page.screenshot({ clip: terrain }))).toBe(false);
  await page.mouse.up();
  await page.getByRole('link', { name: '物理デモ' }).click();
  await expect(button('無重力')).toBeEnabled();
  await page.addInitScript(() => Object.defineProperty(WebAssembly, 'promising', { value: undefined }));
  await page.reload();
  await expect(page.getByRole('alert')).toContainText('WebAssembly JSPI');
  assert.deepEqual(errors, []);
});
