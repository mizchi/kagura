import { presenter } from './frame.mjs';

export const hasJSPI = typeof WebAssembly.Suspending === 'function' && typeof WebAssembly.promising === 'function';

/**
 * @param {Function} stepFixed Lyren's step_fixed_timestep export
 * @param {{ step(dt: number): void }} world
 * @param {import('./frame.mjs').FrameOptions} options
 */
export async function runJSPI(stepFixed, world, options) {
  if (!hasJSPI) throw new Error('WebAssembly JSPI が必要です');
  const { signal = new AbortController().signal } = options;
  signal.throwIfAborted();
  let { wasm } = options;
  if (!wasm) {
    const url = new URL('../../output/lyren/jspi.wasm', import.meta.url);
    const response = await fetch(url, { signal });
    if (!response.ok) throw new Error('Cannot load jspi.wasm (HTTP ' + response.status + ')');
    wasm = await response.arrayBuffer();
  }
  const present = presenter(world, options);
  const next_frame = new WebAssembly.Suspending(async (tick, updates, alpha) => {
    signal.throwIfAborted();
    const pending = Promise.withResolvers();
    const cancel = () => pending.reject(signal.reason);
    signal.addEventListener('abort', cancel, { once: true });
    try {
      present(tick >>> 0, updates, alpha, signal).then(pending.resolve, pending.reject);
      return (await pending.promise) ?? -1;
    } finally {
      signal.removeEventListener('abort', cancel);
    }
  });
  const { instance } = await WebAssembly.instantiate(wasm, {
    kagura: { step_fixed_timestep: stepFixed }, host: { next_frame },
  });
  return (await WebAssembly.promising(instance.exports.run)()) >>> 0;
}
