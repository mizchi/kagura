/**
 * @typedef {{
 *   wasm?: ArrayBuffer | Uint8Array,
 *   beforeStep?: (tick: number) => void,
 *   nextFrame: (frame: {tick: number, updates: number, alpha: number, signal: AbortSignal}) =>
 *     number | null | Promise<number | null>,
 *   signal?: AbortSignal
 * }} FrameOptions
 */

/**
 * @param {{ step(dt: number): void }} world
 * @param {FrameOptions} options
 */
export function presenter(world, { beforeStep, nextFrame }) {
  return async (tick, updates, alpha, signal) => {
    for (let i = updates; i > 0; i--) {
      beforeStep?.((tick - i) >>> 0);
      world.step(1 / 60);
    }
    const ms = await nextFrame({ tick, updates, alpha, signal });
    if (ms !== null && (!Number.isFinite(ms) || ms < 0)) throw new RangeError('Invalid frame duration');
    return ms;
  };
}
