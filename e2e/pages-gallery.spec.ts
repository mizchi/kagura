import {test, expect} from '@playwright/test';
import {mkdirSync, writeFileSync} from 'node:fs';
import {readFile} from 'node:fs/promises';
import {join} from 'node:path';
import {catalog} from '../scripts/example-catalog.ts';
import {DEMO_PAGES} from '../scripts/web-demo-data.ts';

for (const width of [1440, 768, 390]) {
  test(`top page has complete thumbnails and working routes at ${width}px`, async ({page, request}, info) => {
    await page.setViewportSize({width, height: 900});
    const response = await page.goto('./');
    expect(response?.ok()).toBe(true);
    await expect(page.getByRole('heading', {level: 1})).toHaveText('Kagura Playground');
    const items = catalog.filter(item => item.gallery);
    for (const [section, kind] of [['#games', 'game'], ['#demos', 'demo']])
      await expect(page.locator(`${section} .game-card`)).toHaveCount(items.filter(item => item.kind === kind).length);
    for (const item of items) {
      const card = page.locator(`#${item.id}`);
      await card.scrollIntoViewIfNeeded();
      const img = card.locator('img');
      await expect(img).toHaveAttribute('alt', item.gallery!.thumbnailAlt);
      await expect.poll(() => img.evaluate((image: HTMLImageElement) => image.complete && image.naturalWidth > 0)).toBe(true);
    }
    // Follow every relative link as emitted, under /kagura/ rather than the domain root.
    const targets = await page.locator('a[href^="./"]').evaluateAll(links => [...new Set(links.map(link => (link as HTMLAnchorElement).href.split('#')[0]))]);
    for (const demo of DEMO_PAGES) expect(targets.some(target => target.endsWith(`/kagura/${demo.name}/`)), demo.name).toBe(true);
    for (const target of targets) expect((await request.get(target)).ok(), target).toBe(true);
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);

    await page.getByRole('navigation', {name: 'Sections'}).getByRole('link', {name: /^Technical Demos/}).click();
    await expect(page).toHaveURL(/#demos$/);
    await page.getByRole('link', {name: 'Open Flappy Bird', exact: true}).focus();
    await page.keyboard.press('Enter');
    await expect(page).toHaveURL(/\/flappy_bird\/$/);
    // The way back is visible without opening the guide and returns to the same card.
    await page.getByRole('link', {name: 'Gallery'}).click();
    await expect(page).toHaveURL(/\/kagura\/#flappy_bird$/);
    await expect(page.locator('#flappy_bird')).toBeInViewport();
    await page.evaluate(() => window.scrollTo({top: 0, behavior: 'instant'}));
    await page.screenshot({path: info.outputPath(`landing-${width}.png`), fullPage: true});
  });
}

test('the former gallery URL opens the top page', async ({page}) => {
  await page.goto('./examples/');
  await expect(page).toHaveURL(/\/kagura\/$/);
  await expect(page.getByRole('heading', {level: 1})).toHaveText('Kagura Playground');
});

test('FX Builder previews and exports under the Pages prefix and links home', async ({page}) => {
  await page.goto('./#studio');
  await page.getByRole('link', {name: 'FX Builder'}).click();
  await expect(page).toHaveURL(/\/kagura\/fx-builder\/$/);
  await page.getByRole('button', {name: '雷撃'}).click();
  await expect(page.locator('#counter')).toHaveText('5 / 17');
  expect(await page.locator('#preview').evaluate((canvas: HTMLCanvasElement) =>
    canvas.getContext('2d')!.getImageData(0, 0, 96, 96).data.some(channel => channel > 0)
  )).toBe(true);
  const pending = page.waitForEvent('download');
  await page.getByRole('button', {name: /レシピを書き出す/}).click();
  const recipe = JSON.parse(await readFile(await (await pending).path(), 'utf8'));
  expect(recipe.layers).toHaveLength(5);
  expect(recipe.layers[0].brush[0]).toBe('Flipbook');
  await page.getByRole('link', {name: 'Gallery'}).click();
  await expect(page).toHaveURL(/\/kagura\/#studio$/);
});

test('ASHEN REALMS and IRON YARD show a way back', async ({page}) => {
  for (const [path, id] of [['./hacknslash_3d/', 'hacknslash_3d'], ['./studio/games/iron-yard/', 'iron_yard']]) {
    await page.goto(path);
    await page.getByRole('link', {name: 'Gallery'}).click();
    await expect(page).toHaveURL(new RegExp(`/kagura/#${id}$`));
  }
});

test('Studio opens the example named in the URL and links home', async ({page}) => {
  await page.goto('./');
  await page.getByRole('link', {name: 'Open Scene Demo in Studio', exact: true}).click();
  // Opening starts the game, so the status line moves on from "Opened project".
  await expect(page.locator('.project-current')).toHaveText('Scene Demo', {timeout: 30_000});
  await page.goto('./studio/?example=missing');
  await expect(page.getByRole('status')).toContainText('Unknown example: missing');
  await page.getByRole('link', {name: 'Gallery'}).click();
  await expect(page).toHaveURL(/\/kagura\/#studio$/);
});

// Hold the linked example at each stage of loading while the user opens a folder.
for (const held of ['catalog.json', 'flappy_bird/files.json']) {
  test(`a folder opened while ${held} loads is not replaced by the linked example`, async ({page}, info) => {
    const folder = info.outputPath('local_project');
    mkdirSync(folder, {recursive: true});
    writeFileSync(join(folder, 'local.kgrprj'), JSON.stringify({
      format: 'kagura.project', version: 1, name: 'Local Project', scene: 'main.json', resources: {},
    }));
    let release = () => {};
    const gate = new Promise<void>(resolve => { release = resolve; });
    const url = `**/studio/examples/${held}`;
    await page.route(url, async route => { await gate; await route.continue(); });
    const request = page.waitForRequest(url);
    await page.goto('./studio/?example=flappy_bird');
    await request;
    writeFileSync(join(folder, 'main.json'), await page.evaluate(() => JSON.stringify(globalThis.kagura!.snapshot().document)));
    await page.locator('.project-controls input[type=file]').setInputFiles(folder);
    const status = page.getByRole('status');
    await expect(status).toContainText('Opened project · Local Project', {timeout: 10_000});
    const response = page.waitForResponse(url);
    release();
    await response;
    // The Examples menu is usable again only after the linked example has been handled.
    await expect(page.getByLabel('Examples', {exact: true})).toBeEnabled();
    await page.waitForTimeout(1500);
    await expect(status).not.toContainText('Flappy');
    await expect(page.locator('.project-current')).toHaveText('Local Project');
  });
}

test('links to the former demo index still resolve', async ({page}) => {
  await page.goto('./#technical-demos');
  await expect(page.getByRole('heading', {level: 2, name: 'Technical Demos'})).toBeInViewport();
});
