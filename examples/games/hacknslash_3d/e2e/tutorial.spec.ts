import {test,expect,type Page} from '@playwright/test';
import {waitInGame} from './game-time';

const hud=(page:Page)=>page.evaluate(()=>globalThis.__ashenHud);
const stage=(page:Page,id:string)=>waitInGame(page,id=>globalThis.__ashenHud?.journey===id,id);
const slots=(page:Page)=>page.evaluate(()=>globalThis.__ashenHud.skills.map(s=>s.key));

async function holdUntil(page:Page,key:string,id:string){
  await page.keyboard.down(key);
  try { await stage(page,id); } finally { await page.keyboard.up(key); }
}
async function resume(page:Page,id:string){
  await page.reload();
  await page.locator('[data-save-slot="0"]').click();
  await stage(page,id);
}

for(const [build,art] of [['melee',50],['mage',53],['ranger',54],['summoner',57]] as const){
  test(`${build} learns only its own art and chooses a third action in the road`,async({page})=>{
    const errors:string[]=[];
    page.on('pageerror',e=>errors.push(e.message));
    await page.goto('/?mute=1&seed=42');
    await page.locator('[data-save-slot="0"]').click();
    await page.locator(`[data-build="${build}"]`).click();
    await stage(page,'beacon');
    await expect(page.locator('#road')).toContainText('灯守の参道');
    await expect(page.locator('#dodge-button')).toBeHidden();
    await expect(page.locator('.skill:visible')).toHaveCount(1);
    expect(await slots(page)).toEqual([74,0,0,0]);
    for(const key of ['Space','Digit2','KeyT','KeyV','Digit9'])await page.keyboard.press(key);
    await holdUntil(page,'KeyW','strike');
    expect((await hud(page)).arts.targeting).toBe(false);
    expect((await hud(page)).dodge).toBe(0);
    expect((await hud(page)).skill_points).toBe(0);
    await holdUntil(page,'Digit1','dodge');
    await expect(page.locator('#dodge-button')).toBeVisible();
    await page.keyboard.press('Space');
    await stage(page,'court');
    await holdUntil(page,'KeyW','art');
    expect(await slots(page)).toEqual([74,art,0,0]);
    await page.keyboard.down('Digit2');
    try { await waitInGame(page,ids=>ids.includes(globalThis.__ashenHud.journey),['clear','bind']); }
    finally { await page.keyboard.up('Digit2'); }
    await holdUntil(page,'KeyJ','bind');
    if(build==='mage')await resume(page,'bind');
    await page.locator('#road-edit').click();
    await expect(page.locator('.road-choice [data-selection]')).toHaveCount(3);
    await page.locator('.road-choice [data-selection="86"]').click();
    await stage(page,'pack');
    expect(await slots(page)).toEqual([74,art,86,0]);
    const select=(i:number)=>page.locator(`[data-hunter-slot="${i}"]`);
    await select(3).selectOption('70');
    await expect(select(3)).toHaveValue('70');
    await select(2).selectOption('70');
    await expect(select(3)).toHaveValue('86');
    await select(3).selectOption('0');
    await expect.poll(()=>slots(page)).toEqual([74,art,70,0]);
    await resume(page,'pack');
    expect(await slots(page)).toEqual([74,art,70,0]);
    expect((await hud(page)).remaining).toBe(3);
    if(build==='melee'){
      await page.keyboard.down('KeyW');
      await waitInGame(page,z=>globalThis.__ashenHud.map_z<=z,21);
      await page.keyboard.up('KeyW');
      await holdUntil(page,'Digit2','gate');
      await holdUntil(page,'KeyW','adventure');
      await expect(page.locator('#road')).toBeHidden();
      expect((await hud(page)).skill_points).toBe(1);
      expect((await hud(page)).atlas.name).toBe('灰の森');
      await resume(page,'adventure');
      expect(await slots(page)).toEqual([74,art,70,0]);
      expect((await hud(page)).skill_points).toBe(1);
      await page.keyboard.press('KeyK');
      await expect(page.locator('[data-tree-node]')).toHaveCount(19);
      await page.locator('[data-tree-node="7"]').click();
      await page.locator('.tree-allocate').click();
      await page.getByRole('button',{name:'4枠目に分裂火弾をセット'}).click();
      await expect.poll(()=>slots(page)).toEqual([74,art,70,51]);
      expect((await hud(page)).skill_points).toBe(0);
      await select(0).selectOption('84');
      await expect.poll(()=>slots(page)).toEqual([84,art,70,51]);
      await page.keyboard.press('Escape');
      await expect(page.locator('#hunter-panel')).toBeHidden();
      await page.keyboard.press('Digit1');
      await expect(page.locator('#target-surface')).toBeVisible();
    }
    expect(errors).toEqual([]);
  });
}
