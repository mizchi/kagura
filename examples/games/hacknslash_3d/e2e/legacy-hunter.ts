import {expect,type Page} from '@playwright/test';

// Pre-road saves have no journey field. Keep exercising the original four-slot
// preset and input mappings independently of the new character tutorial.
export async function openLegacyMage(page:Page) {
  await page.goto('/?mute=1');
  await page.evaluate(()=>{
    const parts=['1','0','3','-','-','-','1','', '1','0','100','0','','focus','tree-v1','','','','','mage','alive','storm','53,84,51,52'];
    localStorage.setItem('hacknslash3d_save',parts.join('|'));
  });
  await page.reload();
  await page.locator('[data-save-slot="0"]').click();
  await expect.poll(()=>page.evaluate(()=>globalThis.__ashenHud?.mode)).toBe('playing');
  expect(await page.evaluate(()=>globalThis.__ashenHud.journey)).toBe('free');
}
