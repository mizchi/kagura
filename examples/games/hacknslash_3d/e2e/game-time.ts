import type {Page} from '@playwright/test';

const ticks=(page:Page)=>page.evaluate(()=>globalThis.__hacknslash3dRuntime?.frame??0);

/**
 * Wait until `done` holds, allowing the game `seconds` of its own time.
 *
 * The game runs at most three ticks per drawn frame, so below 20 fps it falls
 * behind the clock on the wall. Software rendering is that slow, and a limit in
 * real seconds then expires before the hunter has walked to the next beacon.
 * If the game stops advancing, the test's own timeout ends the wait.
 */
export async function waitInGame<Arg>(page:Page,done:(arg:Arg)=>boolean,arg:Arg,seconds=10){
  const start=await ticks(page);
  while(!await page.evaluate(done as never,arg as never)){
    if((await ticks(page)-start)/60>seconds)throw new Error(`Not reached in ${seconds} s of game time: ${done} (${JSON.stringify(arg)})`);
    await page.waitForTimeout(50);
  }
}
