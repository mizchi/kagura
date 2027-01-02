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
 * @param {URL} url Static URL for Vite, which hashes the JS and Wasm separately.
 */
export async function frameHost(world, options, url) {
  const { beforeStep, nextFrame, signal } = options;
  let { wasm } = options;
  if (!wasm) {
    const response = await fetch(url, { signal });
    if (!response.ok) throw new Error('Cannot load ' + url + ' (HTTP ' + response.status + ')');
    wasm = await response.arrayBuffer();
  }
  async function next_frame(tick, updates, alpha, { signal }) {
    for (let i = updates; i > 0; i--) {
      beforeStep?.((tick - i) >>> 0);
      world.step(1 / 60);
    }
    const ms = await nextFrame({ tick, updates, alpha, signal });
    if (ms === null) return -1;
    if (!Number.isFinite(ms) || ms < 0) throw new RangeError('Invalid frame duration');
    return ms;
  }
  return { wasm, imports: { next_frame }, signal };
}
