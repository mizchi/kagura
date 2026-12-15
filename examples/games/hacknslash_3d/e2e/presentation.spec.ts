import {test, expect} from '@playwright/test';

test('save slots and the four starting builds fit the laptop viewport', async ({page}) => {
  await page.setViewportSize({width:1136, height:686});
  const errors:string[]=[];
  page.on('pageerror', err => errors.push(err.message));
  await page.goto('/?mute=1&seed=42');
  const saves=page.locator('[data-save-slot]');
  await expect(saves.last()).toBeInViewport({ratio:1, timeout:2500});
  await saves.first().click();
  const builds=page.locator('[data-build]');
  await expect(builds.last()).toBeInViewport({ratio:1});
  await builds.nth(1).click();
  await expect(page.locator('#player-emblem')).toBeVisible();
  await expect(page.locator('#player-emblem')).toHaveCSS('--life', '100%');
  expect(errors).toEqual([]);
});
