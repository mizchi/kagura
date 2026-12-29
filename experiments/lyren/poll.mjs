import { run } from '../../output/lyren/frames.js';

// Named imports share one fuel budget across all polls in a run (Lyren #6667).
// End each run at a frame boundary. Only the scheduler needs a checkpoint:
// the world and input callbacks already live outside the poll instance.
const framesPerRun = 512;
const stop = 0xffffffff;
const resume = 0xfffffffe;

export async function runWorld(world, { wasm, beforeStep, nextFrame, signal }) {
  if (!wasm) {
    const url = new URL('../../output/lyren/frames.wasm', import.meta.url);
    const response = await fetch(url, { signal });
    if (!response.ok) throw new Error('Cannot load frames.wasm (HTTP ' + response.status + ')');
    wasm = await response.arrayBuffer();
  }
  const bits = new DataView(new ArrayBuffer(8));
  let remainder = 0;
  let checkpoint;
  let lastTick = 0;
  do {
    const saved = checkpoint;
    checkpoint = undefined;
    let restoring = Boolean(saved);
    let presented = 0;
    const imports = {
      restore_word: i => saved[i],
      async next_frame(tick, updates, low, high, restLow, restHigh, { signal }) {
        // The initial callback of a fresh instance must not present frame zero twice.
        if (restoring) {
          restoring = false;
          return resume;
        }
        presented++;
        lastTick = tick;
        for (let i = updates; i > 0; i--) {
          beforeStep?.((tick - i) >>> 0);
          world.step(1 / 60);
        }
        bits.setUint32(0, low, true);
        bits.setUint32(4, high, true);
        const alpha = bits.getFloat64(0, true);
        const ms = await nextFrame({ tick, updates, alpha, signal });
        if (ms === null) return stop;
        if (!Number.isFinite(ms) || ms < 0) throw new RangeError('Invalid frame duration');
        const exact = Math.min(ms * 1000 + remainder, resume - 1);
        const us = Math.round(exact);
        remainder = exact - us;
        if (presented < framesPerRun) return us;
        checkpoint = [tick, restLow, restHigh, us];
        return stop;
      },
    };
    await run({ wasm, imports, signal });
  } while (checkpoint);
  return lastTick;
}
