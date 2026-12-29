import { frameHost } from './frame.mjs';
import { run } from '../../output/lyren/jspi.js';

export const hasJSPI = typeof WebAssembly.Suspending === 'function' && typeof WebAssembly.promising === 'function';

/**
 * @param {{ step(dt: number): void }} world
 * @param {import('./frame.mjs').FrameOptions} options
 */
export async function runJSPI(world, options) {
  if (!hasJSPI) throw new Error('WebAssembly JSPI が必要です');
  const url = new URL('../../output/lyren/jspi.wasm', import.meta.url);
  return run(await frameHost(world, options, url));
}
