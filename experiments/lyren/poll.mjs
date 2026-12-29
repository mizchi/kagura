import { presenter } from './frame.mjs';
import { run } from '../../output/lyren/frames.js';

// Named imports share one fuel budget across all polls in a run (Lyren #6667).
// End each run at a frame boundary. Only the scheduler needs a checkpoint:
// the world and input callbacks already live outside the poll instance.
const framesPerRun = 512;
const stop = -1;
const resume = -2;

/**
 * @param {{ step(dt: number): void }} world
 * @param {import('./frame.mjs').FrameOptions} options
 */
export async function runWorld(world, options) {
  let { wasm, signal } = options;
  const present = presenter(world, options);
  if (!wasm) {
    const url = new URL('../../output/lyren/frames.wasm', import.meta.url);
    const response = await fetch(url, { signal });
    if (!response.ok) throw new Error('Cannot load frames.wasm (HTTP ' + response.status + ')');
    wasm = await response.arrayBuffer();
  }
  let checkpoint;
  let lastTick = 0;
  do {
    const saved = checkpoint;
    checkpoint = undefined;
    let restoring = Boolean(saved);
    let presented = 0;
    const imports = {
      restore_tick: () => saved.tick,
      restore_accumulator: () => saved.rest,
      restore_elapsed: () => saved.ms,
      async next_frame(tick, updates, alpha, rest, { signal }) {
        // The initial callback of a fresh instance must not present frame zero twice.
        if (restoring) {
          restoring = false;
          return resume;
        }
        presented++;
        lastTick = tick;
        const ms = await present(tick, updates, alpha, signal);
        if (ms === null) return stop;
        if (presented < framesPerRun) return ms;
        checkpoint = { tick, rest, ms };
        return stop;
      },
    };
    await run({ wasm, imports, signal });
  } while (checkpoint);
  return lastTick;
}
