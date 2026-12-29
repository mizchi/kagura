import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { run } from '../../output/lyren/frames.js';
import { createKagura } from './wasm.mjs';
import { runWorld } from './poll.mjs';

const wasm = readFileSync(new URL('../../output/lyren/frames.wasm', import.meta.url));
const frames = [];
// Cross one tick by a single microsecond, hit the catch-up limit, then resume.
const intervals = [16.666, 0.001, 0, 200, 16.666, 0.001];
const result = await run({
  wasm,
  imports: {
    async next_frame(tick, updates) {
      frames.push([tick, updates]);
      return intervals.shift() ?? -1;
    },
  },
});
assert.deepEqual(frames, [[0, 0], [0, 0], [1, 1], [1, 0], [6, 5], [6, 0], [7, 1]]);
assert.equal(result, 'value 7\n');
console.log('ok wasm-poll', frames.length - 1, 'frames');

// A render frame may cover multiple ticks. Compare every presented state with
// stepping the same world synchronously, including the f64 interpolation value.
const core = createKagura(readFileSync(new URL('../../output/lyren/kagura.wasm', import.meta.url)));
const bodies = [
  core.wasm.static_box(0, -0.5, 8, 0.5),
  core.wasm.dynamic_box(0, 0.5, 0, 0, 0.4, 0.5, 2, 0.3, 0),
  core.wasm.circle(0, 2, 0, 0, 0.4, 1, 0.3, 0),
];
const world = core.world2d(bodies);
const reference = core.world2d(bodies);
function update(target, tick) {
  if (tick === 0) target.applyForce(2, 12, -3);
  if (tick === 45) target.applyImpulse(1, 0.4, 1);
  if (tick === 70) target.setGravity(3, -7);
}
let rest = 0, tick = 0, updates = 0, alpha = 0, seen = 0;
const inputs = [0, 16.666, 0.001, 0, 250, 16.666, 0.001,
  ...Array.from({ length: 1050 }, (_, i) => i % 2 ? 11.501 : 21.832)];
// Keep fractional carry through catch-up and zero-duration frames.
inputs[510] = 4.215125;
inputs[511] = 80.00103125;
inputs[1023] = 0;
let advanced = 0;
const finalTick = await runWorld(world, {
  wasm,
  beforeStep(i) {
    assert.equal(i, advanced++);
    update(world, i);
  },
  async nextFrame(frame) {
    assert.deepEqual([frame.tick, frame.updates, frame.alpha], [tick, updates, alpha]);
    bodies.forEach((_, i) => assert.deepEqual(world.read(i), reference.read(i)));
    if (seen === inputs.length) return null;
    const ms = inputs[seen++];
    [updates, alpha, rest, tick] = core.wasm.step_fixed_timestep(rest, tick, ms, 60, 5);
    for (let i = tick - updates; i < tick; i++) {
      update(reference, i);
      reference.step(1 / 60);
    }
    return ms;
  },
});
assert.equal(finalTick, tick);
assert.equal(advanced, tick);
assert.equal(seen, inputs.length);
console.log('ok wasm-poll world2d', seen, 'frames', tick, 'ticks');

// The total fuel budget used to end this loop before the host asked it to stop.
let calls = 0;
const longRun = await runWorld({ step() {} }, {
  wasm,
  nextFrame: () => calls++ < 20000 ? 1000 / 60 : null,
});
assert.equal(calls, 20001);
assert.equal(longRun, 20000);
console.log('ok wasm-poll long run', longRun, 'ticks');

// Rounding each of these frame durations independently would lose one tick.
const fractions = [16.6664, 0.0004];
const precision = await runWorld(core.world2d([]), {
  wasm,
  nextFrame: () => fractions.shift() ?? null,
});
assert.equal(precision, 1);
await assert.rejects(runWorld(core.world2d([]), { wasm, nextFrame: () => -1 }), /Invalid frame duration/);

const controller = new AbortController();
let pending;
await assert.rejects(runWorld(world, {
  wasm,
  signal: controller.signal,
  nextFrame({ signal }) {
    pending = signal;
    controller.abort(new Error('cancelled'));
    return 100;
  },
}), /cancelled/);
assert(pending.aborted);
