import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { createKagura } from '../wasm.mjs';

const core = createKagura(readFileSync('output/lyren/kagura.wasm'));
const { wasm } = core;

test('draw records interpolate one tick, including after multiple substeps', () => {
  const world = core.world2d([
    wasm.static_box(0, -1, 8, 1),
    wasm.circle(2, 3, 4, -1, 0.5, 1, 0.3, 2),
  ], { gravity: [0, 0] });
  world.setPaint(0, 0x102030);
  world.setPaint(1, 0xff562b, 1);
  const list = world.drawList(0);
  assert.deepEqual([...list], [0, -1, 8, 1, 0, 0, 0x102030, 0, 2, 3, 0.5, 0.5, 0, 0.5, 0xff562b, 1]);
  world.step(1 / 60);
  const [, x, y, , , angle] = world.read(1);
  assert.equal(world.drawList(0.5), list);
  assert.deepEqual([...list.slice(8)], [(2 + x) / 2, (3 + y) / 2, 0.5, 0.5, angle / 2, 0.5, 0xff562b, 1]);
  world.step(1 / 60);
  world.step(0);
  assert.equal(world.drawList(0)[8], x);
  assert.equal(world.drawList(1)[8], world.read(1)[1]);
  assert.throws(() => world.drawList(NaN), RangeError);
  assert.throws(() => world.setPaint(0, 0x1000000), RangeError);
});

test('only rotated boxes show their angle', () => {
  const world = core.world2d([
    wasm.rotated_box(0, 0, 0, 0, 1, 0.5, 1, 0.3, 3, 0.25),
    wasm.dynamic_box(9, 0, 0, 0, 1, 0.5, 1, 0.3, 3),
    wasm.static_rotated_box(0, 9, 1, 0.5, -0.5),
  ], { gravity: [0, 0] });
  const angles = (alpha: number) => [4, 12, 20].map(i => world.drawList(alpha)[i]);
  assert.deepEqual(angles(1), [0.25, 0, -0.5]);
  world.step(1 / 60);
  const now = world.read(0)[5];
  assert(now > 0.25);
  assert.deepEqual(angles(0), [0.25, 0, -0.5]);
  assert.deepEqual(angles(1), [now, 0, -0.5]);
});

test('a radial impulse wakes only nearby dynamic bodies', () => {
  const world = core.world2d([
    wasm.static_circle(0, 0, 0.3),
    wasm.circle(1, 0, 0, 0, 0.2, 1, 0, 0),
    wasm.circle(5, 0, 0, 0, 0.2, 1, 0, 0),
  ], { gravity: [0, 0] });
  for (let i = 0; i < 60; i++) world.step(1 / 60);
  assert.equal(world.read(1)[0], 1);
  world.burst(0, 0, 2, 10);
  assert.equal(world.read(0)[3], 0);
  assert.deepEqual(world.read(1).slice(0, 5), [0, 1, 0, 5, 0]);
  assert.equal(world.read(2)[0], 1);
  assert.throws(() => world.burst(0, 0, 0, 10), RangeError);
});
