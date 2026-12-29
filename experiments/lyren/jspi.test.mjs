import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { createKagura } from './wasm.mjs';
import { runJSPI } from './jspi.mjs';

const core = createKagura(readFileSync('output/lyren/kagura.wasm'));
const wasm = readFileSync('output/lyren/jspi.wasm');
const clock = core.wasm.step_fixed_timestep;

test('one JSPI stack keeps fractional time and the world past the poll fuel limit', async () => {
  const module = new WebAssembly.Module(wasm);
  assert.deepEqual(WebAssembly.Module.imports(module), [
    { module: 'lyren:jspi', name: 'next_frame', kind: 'function' },
  ]);
  assert.deepEqual(WebAssembly.Module.exports(module), [{ name: 'main', kind: 'function' }]);
  const body = core.wasm.circle(0, 0, 1, 0, 0.1, 1, 0, 0);
  const actual = core.world2d([body]), reference = core.world2d([body]);
  let total = 0, steps = 0, rest = 0, updates = 0, alpha = 0, frame = 0;
  const end = await runJSPI(actual, {
    wasm,
    beforeStep(i) {
      assert.equal(i, steps++);
      if (i === 511) actual.applyImpulse(0, 1, 0);
    },
    async nextFrame(state) {
      assert.deepEqual([state.tick, state.updates, state.alpha], [total, updates, alpha]);
      if (frame === 20000) return null;
      const ms = [16.6664, 0.0004, 250, 0, 11.501, 21.832][frame++ % 6];
      [updates, alpha, rest, total] = clock(rest, total, ms, 60, 5);
      for (let i = total - updates; i < total; i++) {
        if (i === 511) reference.applyImpulse(0, 1, 0);
        reference.step(1 / 60);
      }
      return ms;
    },
  });
  assert.equal(end, steps);
  assert.equal(steps, total);
  assert.deepEqual(actual.read(0), reference.read(0));
});

test('JSPI propagates errors and cancels an outstanding frame without another tick', async () => {
  const world = { step() { assert.fail('unexpected step'); } };
  await assert.rejects(runJSPI(world, { wasm, nextFrame: () => NaN }), /Invalid frame duration/);
  await assert.rejects(runJSPI(world, { wasm, nextFrame() { throw Error('broken'); } }), /broken/);
  const controller = new AbortController();
  await assert.rejects(runJSPI(world, {
    wasm, signal: controller.signal,
    nextFrame() {
      queueMicrotask(() => controller.abort(new Error('cancelled')));
      return new Promise(() => {});
    },
  }), /cancelled/);
});
