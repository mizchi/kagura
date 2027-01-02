import { frameHost } from './frame.mjs';
import { run } from '../../output/lyren/frames.js';

/**
 * @param {{ step(dt: number): void }} world
 * @param {import('./frame.mjs').FrameOptions} options
 */
export async function runWorld(world, options) {
  const url = new URL('../../output/lyren/frames.wasm', import.meta.url);
  const host = await frameHost(world, options, url);
  // Poll returns the entry result as a line of text. JSPI returns the number directly.
  const output = await run({ ...host, fuel: 'per-poll' });
  const match = /^value (\d+)\n$/.exec(output);
  if (!match) throw new Error('Unexpected frame result: ' + output);
  return Number(match[1]);
}
