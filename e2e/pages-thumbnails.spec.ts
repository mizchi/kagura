import {test, expect} from '@playwright/test';
import {mkdirSync, writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {catalog} from '../scripts/example-catalog.ts';
import {startCardGameAdventure, clickCardGameNode, waitForCardGameState} from './helpers/card-game-pages.ts';
import {captureGameFrame} from '../scripts/capture-web.ts';
import {PLAYKIT_SCENES} from '../examples/shared/playkit-scenes.mjs';
import {installStore, playInPage, readGameFrame, type PlaykitScene} from './helpers/playkit-page.ts';

// Explicit maintenance task: never overwrite checked-in artwork in ordinary E2E runs.
test.skip(process.env.KAGURA_UPDATE_THUMBNAILS !== '1', 'Run just pages-thumbnails to refresh gameplay captures');
test.use({viewport: {width: 960, height: 600}});

for (const game of catalog.filter(item => item.gallery)) {
  test(`capture gameplay thumbnail: ${game.id}`, async ({page}) => {
    const errors: string[] = [];
    page.on('pageerror', error => errors.push(error.message));
    const path = game.gallery!.playPath ?? `${game.id}/`;
    const query = game.id === 'hacknslash_3d' ? '?snapshot=site&site=ruins&seed=42&mute=1'
      : game.id === 'emberwing' ? '?encounter=swarm'
      : game.id in PLAYKIT_SCENES ? '?seed=1' : '';
    await installStore(page, (PLAYKIT_SCENES as Record<string, PlaykitScene>)[game.id]?.store);
    expect((await page.goto(`./${path}${query}`))?.ok()).toBe(true);
    const canvas = page.locator('#app');
    await expect(canvas).toBeVisible();
    if (game.id === 'dungeon_rpg') {
      await page.getByRole('button', {name: '迷宮へ入る →', exact: true}).click();
      await expect.poll(() => page.evaluate(() => globalThis.fathom?.read().mode)).toBe('explore');
      await page.evaluate(() => { for (const action of ['right', 'forward', 'forward']) globalThis.fathom!.command(action); });
    } else if (game.id === 'belt_action') {
      await page.locator('#shift-start').click();
      await canvas.focus();
      await page.keyboard.down('d');
      await page.waitForTimeout(600);
      await page.keyboard.up('d');
      await expect.poll(() => page.evaluate(() => globalThis.aftershift?.snapshot().enemies.some(e => e.action === 'windup'))).toBe(true);
      await page.evaluate(() => globalThis.kaguraSceneRuntime!.pause(true));
    } else if (game.id === 'card_game') {
      await startCardGameAdventure(page);
      await clickCardGameNode(page, 'map_node_0');
      await waitForCardGameState(page, 'battle');
    } else if (game.id === 'iron_yard') {
      await expect(page.getByRole('button', {name: '出撃する', exact: true})).toBeEnabled();
      await page.getByRole('button', {name: '出撃する', exact: true}).click();
      await expect(page.getByRole('dialog', {name: '出撃メニュー'})).not.toBeVisible();
    } else if (game.id in PLAYKIT_SCENES) {
      test.setTimeout(120_000);
      await playInPage(page, (PLAYKIT_SCENES as Record<string, PlaykitScene>)[game.id].script);
      // Pictures that could not be read.
      errors.push(...await page.evaluate(() => globalThis.__playkitErrors ?? []));
    } else if (game.id === 'vesper') {
      await page.waitForFunction(() => globalThis.vesper?.state?.tick! > 0);
    } else if (game.id === 'emberwing') {
      await page.getByRole('button', {name: '飛び立つ ↗', exact: true}).click();
      await expect.poll(() => page.evaluate(() => globalThis.emberwing?.snapshot().mode)).toBe('playing');
      await expect.poll(() => page.evaluate(() => globalThis.emberwing?.snapshot().targets.length)).toBeGreaterThan(0);
    } else {
      await expect.poll(() => page.evaluate(() => globalThis.__kaguraGfx?.lastRenderCpuMs?.() ?? 0)).toBeGreaterThan(0);
      if (['flappy_bird', 'survivor', 'arena3d'].includes(game.id)) {
        await canvas.focus();
        await page.keyboard.press('Space', {delay: 100});
      }
    }
    if (game.id === 'flappy_bird') {
      // Keep the bird in flight until pipes enter the stage.
      for (let flap = 0; flap < 5; flap++) {
        await page.waitForTimeout(580);
        await page.keyboard.press('Space', {delay: 40});
      }
    }
    // Let the first gameplay frame, animation and GPU present settle before capture.
    await page.waitForTimeout(['survivor', 'arena3d'].includes(game.id) ? 3000 : game.id === 'flappy_bird' ? 100 : 500);
    expect(errors).toEqual([]);
    const directory = 'assets/pages/thumbnails';
    mkdirSync(directory, {recursive: true});
    const destination = join(directory, `${game.id}.jpg`);
    if (game.id in PLAYKIT_SCENES) {
      writeFileSync(destination, await readGameFrame(page, {type: 'image/jpeg', quality: 0.85}));
    } else if (['card_game', 'dungeon_rpg'].includes(game.id)) {
      await captureGameFrame(page, {path: destination});
    } else if (['emberwing', 'hacknslash_3d', 'iron_yard', 'vesper'].includes(game.id)) {
      await page.screenshot({path: destination, type: 'jpeg', quality: 85});
    } else {
      await canvas.screenshot({path: destination, type: 'jpeg', quality: 85});
    }
  });
}
