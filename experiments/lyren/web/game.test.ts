import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { createKagura } from '../wasm.mjs';

const core = createKagura(readFileSync('output/lyren/kagura.wasm'));

test('ECS queries require every component and a reused slot invalidates the old id', () => {
  const ecs = core.ecs(2);
  const a = ecs.spawn({ position: [1, 2], velocity: [-3, 6], tag: 8 });
  const b = ecs.spawn({ position: [4, 3], tag: 8 });
  assert.deepEqual(ecs.query(['position'], 8), [a, b]);
  assert.deepEqual(ecs.query(['position', 'velocity']), [a]);
  assert.throws(() => ecs.spawn({}), RangeError);
  ecs.step(0.5);
  assert.deepEqual(ecs.read(a).position, [-0.5, 5]);
  assert.deepEqual(ecs.read(b).position, [4, 3]);
  ecs.destroy(a);
  const c = ecs.spawn({ velocity: [1, 0], health: 1 });
  assert.notEqual(a, c);
  assert.throws(() => ecs.destroy(a), RangeError);
  assert.throws(() => ecs.read(a), RangeError);
  assert.deepEqual(ecs.query(['health']), [c]);
  assert.deepEqual(ecs.query([], 8), [b]);
  ecs.damage(c, 1);
  ecs.step(1);
  assert.deepEqual(ecs.query([]), [b]);
});

test('ECS sends velocity to a body and reads back the simulated pose', () => {
  const ecs = core.ecs(4);
  const world = core.world2d([core.wasm.circle(1, 1, 0, 0, 1, 1, 0, 0)]);
  const a = ecs.spawn({ velocity: [2, 0], body: 0 });
  ecs.syncTo(world);
  assert.equal(world.read(0)[3], 2);
  world.step(0.1);
  ecs.syncFrom(world);
  assert.deepEqual(ecs.read(a).position, world.read(0).slice(1, 3));
  assert.deepEqual(ecs.read(a).velocity, world.read(0).slice(3, 5));
});

test('Survivor follows the MoonBit idle run through death and retries with a clean world', () => {
  const game = core.survivor();
  const title = game.read();
  assert.equal(title.phase, 'title');
  game.press();
  game.step();
  // Recorded from SurvivorState::new(), Playing and empty_input_snapshot().
  const checkpoints = [
    [120, 0, 10, 0, 1], [240, 0, 10, 0, 2], [241, 10, 10, 0, 1],
    [1440, 100, 10, 0, 2], [1610, 110, 9, 0, 2], [1620, 121, 8, 1, 2],
    [1980, 164, 5, 4, 1], [2408, 194, 0, 4, 2],
  ];
  for (const expected of checkpoints) {
    for (let i = game.read().tick; i < expected[0]; i++) game.step();
    const { tick, score, hp, xp, enemies } = game.read();
    assert.deepEqual([tick, score, hp, xp, enemies], expected);
  }
  assert.equal(game.read().phase, 'over');
  game.press();
  game.step();
  assert.deepEqual(game.read(), { ...title, phase: 'playing' });
});

test('movement collects gems, freezes at upgrade and applies an orbit weapon', () => {
  const game = core.survivor();
  game.press();
  game.step();
  for (let i = 0; i < 1981; i++) {
    const dir = Math.floor(i / 48) % 4;
    game.move([1, 0, -1, 0][dir], [0, 1, 0, -1][dir]);
    game.step();
  }
  const before = game.read();
  assert.equal(before.phase, 'upgrade');
  assert.deepEqual(before.choices, [3, 2, 5]);
  game.step();
  assert.deepEqual(game.read(), before);
  game.press(2);
  game.step();
  assert.equal(game.read().phase, 'playing');
  game.step();
  const list = game.drawList();
  assert(list.some((v, i) => i % 16 === 4 && v === 7 / 16), 'orb sprite');
  assert.throws(() => game.press(4), RangeError);
});

test('Lyren produces a terrain pass, its composite, light and atlas sprites', () => {
  const game = core.survivor(960, 720);
  const list = game.drawList();
  assert(list.length > 240 * 16);
  // Opaque ground, decorations, composite, light and actors should each be contiguous.
  const batches = new Set<string>();
  let last = '';
  for (let i = 0; i < list.length; i += 16) {
    const key = list.slice(i + 12, i + 15).join('/');
    if (key !== last) {
      assert(!batches.has(key));
      batches.add(key);
      last = key;
    }
  }
  assert.equal(batches.size, 5);
  assert.deepEqual([...list.slice(12, 15)], [1, 0, 2]);
  assert.deepEqual([...list.slice(-52, -49)], [2, 0, 0]);
  assert.deepEqual([...list.slice(-36, -33)], [1, 2, 0]);
  assert.deepEqual([...list.slice(-4, -1)], [1, 1, 0]);
  game.press();
  game.step();
  game.move(1, -1);
  game.step();
  assert.equal(game.drawList(0)[list.length - 16], 480);
  const [x, y] = game.drawList(0.5).slice(-16);
  assert.equal(x, 480 + 1 / Math.sqrt(2));
  assert.equal(y, 360 + 1 / Math.sqrt(2));
});
