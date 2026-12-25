import type {Page} from '@playwright/test';

/** Give the page one standard gamepad with nothing pressed. Call before `goto`. */
export const installPad=(page:Page)=>page.addInitScript(()=>{
  globalThis.__testPad={index:0,id:'Standard test pad',mapping:'standard',connected:true,axes:[0,0,0,0],buttons:Array.from({length:17},()=>({pressed:false,value:0}))};
  globalThis.__testPadReads=0;
  Object.defineProperty(navigator,'getGamepads',{value:()=>{globalThis.__testPadReads++;return [globalThis.__testPad];}});
});

async function setButton(page:Page,button:number,pressed:boolean){
  const reads=await page.evaluate(({button,pressed})=>{
    globalThis.__testPad.buttons[button]={pressed,value:pressed?1:0};
    return globalThis.__testPadReads;
  },{button,pressed});
  await page.waitForTimeout(80);
  await page.waitForFunction(reads=>globalThis.__testPadReads>=reads+2,reads);
}

/**
 * Press and release a button, holding each state until the game has read it.
 * The pad is read once per drawn frame, and under software rendering a frame
 * takes longer than a short press.
 */
export async function pressPad(page:Page,button:number){
  await setButton(page,button,true);
  await setButton(page,button,false);
}
