import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { createKagura } from './wasm.mjs';

const bytes = readFileSync('output/lyren/kagura.wasm');
const module = new WebAssembly.Module(bytes);

test('the core imports only memory and exports its host range without a command entry', () => {
  assert.deepEqual(WebAssembly.Module.imports(module), [
    { module: 'env', name: 'memory', kind: 'memory' },
  ]);
  const { wasm } = createKagura(bytes);
  assert(!('main' in wasm));
  const [base, length] = wasm.host_buffer();
  assert.equal(length, 256 * 256 * 40);
  assert.equal(base + length, wasm.memory.buffer.byteLength);
  assert.throws(() => createKagura(bytes, {
    memory: new WebAssembly.Memory({ initial: 1 }),
  }), WebAssembly.LinkError);
});

test('a 256 by 256 path fits and scratch views follow the caller’s memory after growth', () => {
  const [layout] = WebAssembly.Module.customSections(module, 'lyren.memory');
  const initial = new DataView(layout).getUint32(0, true);
  const memory = new WebAssembly.Memory({ initial, maximum: initial + 1 });
  const core = createKagura(module, { memory });
  assert.equal(core.wasm.memory, memory);
  function path(width) {
    const cells = new Uint8Array(width * width).fill(1);
    return core.findPath(width, cells, 0, cells.length - 1);
  }
  const route = path(256);
  assert.equal(route.length, 511);
  assert.equal(route[0], 0);
  assert.equal(route.at(-1), 65535);
  for (const [i, cell] of route.entries()) {
    if (i) assert([1, 256].includes(cell - route[i - 1]));
  }
  assert.throws(() => path(257), RangeError);
  const reach = core.spread(3, [1, 1, 1], 0);
  memory.grow(1);
  assert.equal(path(257).length, 513);
  assert.deepEqual(reach.path(2), [1, 2]);
  assert.deepEqual(core.pack(1, 1, [[1, 1]]), [[0, 0]]);
  assert.deepEqual(path(256), route);
});

test('multi-cell contacts keep the reference order, including hash collisions and oversized walls', () => {
  const { wasm: w, world2d } = createKagura(module);
  const [base] = w.host_buffer();
  const [bodyBytes, constraintBytes] = w.world_strides().map(Number);
  for (const half of [2, 1_000_000]) {
    // The two groups hash to the same slots. The wider floors exhaust the
    // grid budget and must take the all-pairs path without losing contacts.
    const bodies = [0, 256].flatMap(x => [
      w.static_box(x, -0.5, half, 0.5),
      w.circle(x - 0.25, 0.55, 0, 0, 0.7, 1, 0.4, 0),
      w.circle(x + 0.7, 0.55, 0, 0, 0.7, 1, 0.4, 0),
      w.circle(x, 1.6, 0, 0, 0.7, 1, 0.4, 0),
    ]);
    const world = world2d(bodies);
    const size = bodies.length;
    bodies.forEach((body, i) => assert.equal(w.put_body(base, size, i, ...body), 0));
    const capacity = size * (size - 1) / 2;
    let current = base + size * bodyBytes;
    let old = current + capacity * constraintBytes;
    let contacts = 0;
    for (let frame = 0; frame < 60; frame++) {
      const dt = frame === 4 ? 0 : 1 / 60;
      const [status, count] = w.step_2d(base, size, current, capacity, old, contacts,
        0, 0, 0, -9.8, dt, 30, 1, 4, 1, 0, false);
      assert.equal(status, 0);
      assert.equal(world.step(dt), count);
      if (frame === 0) assert.equal(count, half === 2 ? 10 : 14);
      for (let i = 0; i < size; i++) {
        assert.deepEqual([0, ...world.read(i)], w.read_body(base, size, i));
      }
      contacts = count;
      [old, current] = [current, old];
    }
  }
});

test('a rod holds its length, a pin holds its point and the order of the two does not matter', () => {
  const { wasm: w, world2d } = createKagura(module);
  const bodies = [
    w.static_circle(0, 5, 0.1),
    w.circle(2, 5, 0, 0, 0.2, 1, 0.4, 0),
    w.circle(3, 5, 0, 0, 0.2, 1, 0.4, 0),
  ];
  const rod = w.distance_joint(0, 1, 0, 0, 0, 0, 2, 0, 0);
  const pin = w.revolute_joint(1, 2, 0.5, 0, -0.5, 0, 0, 0);
  const worlds = [[rod, pin], [pin, rod]].map(joints => world2d(bodies, { joints }));
  const view = worlds[0].drawList();
  for (let frame = 0; frame < 240; frame++) {
    for (const world of worlds) world.step(1 / 60);
    const [[, ax, ay], [, bx, by, , , turnB], [, cx, cy, , , turnC]] = [0, 1, 2].map(worlds[0].read);
    assert(Math.abs(Math.hypot(bx - ax, by - ay) - 2) < 0.05);
    const gap = Math.hypot(bx + 0.5 * Math.cos(turnB) - cx + 0.5 * Math.cos(turnC),
      by + 0.5 * Math.sin(turnB) - cy + 0.5 * Math.sin(turnC));
    assert(gap < 0.05, `frame ${frame}: ${gap}`);
    for (const i of [1, 2]) assert.deepEqual(worlds[1].read(i), worlds[0].read(i));
  }
  assert.equal(worlds[0].drawList(), view);
  const joints = (...list) => () => world2d(bodies, { joints: list });
  assert.throws(joints(w.distance_joint(0, 3, 0, 0, 0, 0, 2, 0, 0)), RangeError);
  assert.throws(joints(w.distance_joint(1, 1, 0, 0, 0, 0, 2, 0, 0)), RangeError);
  assert.throws(joints(w.distance_joint(0, 1, 0, 0, 0, 0, -2, 0, 0)), RangeError);
  assert.throws(joints(w.revolute_joint(0, 1, 0, 0, 0, 0, -1, 0)), RangeError);
  assert.throws(joints(w.revolute_joint(0, 1, NaN, 0, 0, 0, 0, 0)), TypeError);
  assert.throws(joints(bodies[1]), TypeError);
});

test('a rotated box slides down a ramp that holds it up, and comes to rest on a flat side', () => {
  const { wasm: w, world2d } = createKagura(module);
  const ramp = world2d([
    w.static_rotated_box(0, 0, 10, 0.5, -0.5),
    w.rotated_box(-3, 3, 0, 0, 0.5, 0.5, 1, 0, 0, -0.5),
  ]);
  for (let i = 0; i < 90; i++) ramp.step(1 / 60);
  const [, x, y] = ramp.read(1);
  assert(x > 0);
  const height = x * Math.sin(0.5) + y * Math.cos(0.5);
  assert(Math.abs(height - 1) < 0.1, String(height));

  const floor = world2d([
    w.static_box(0, -0.5, 9, 0.5),
    w.rotated_box(0, 2, 0, 0, 0.5, 0.5, 1, 0.5, 0, 0.4),
  ]);
  for (let i = 0; i < 600; i++) floor.step(1 / 60);
  const [sleeping, , rest, , , angle] = floor.read(1);
  const tilt = Math.abs(angle / (Math.PI / 2) - Math.round(angle / (Math.PI / 2)));
  assert.equal(sleeping, 1);
  assert(Math.abs(rest - 0.5) < 0.05 && tilt < 0.05, `${rest} ${angle}`);
});

test('a board of walls keeps its cells, answers in tiles of any size and rejects bad input', () => {
  const core = createKagura(module);
  const cells = [1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1];
  const walls = core.walls(4, cells, 16);
  const other = core.walls(1, [0]);
  assert(walls.at(40, 24));
  assert(!walls.at(8, 8));
  assert(walls.at(-0.1, 8) && walls.at(64, 8) && other.at(0, 0));
  assert(walls.touches(24, 24, 18) && !walls.touches(24, 24, 14));
  assert.deepEqual(walls.slide(24, 20, 6, 5, 8), [24, 25]);
  assert(!walls.sees([8, 8], [56, 40]));
  assert.equal(walls.nearestVisible([8, 8], [[56, 40], null, [24, 40]], 64), 2);
  assert.equal(walls.nearestVisible([8, 8], [[56, 40]], 64), null);
  assert.equal(walls.nearestVisible([8, 8], [], 64), null);

  walls.block(8, 24, 8);
  assert.deepEqual(Array.from(walls.cells(), cell => cell && 1), [0, 1, 1, 1, 0, 0, 0, 1, 0, 1, 1, 1]);
  walls.set(5, 2);
  assert(!walls.at(24, 24));
  assert.equal(cells[0], 1);
  assert.deepEqual(core.findPath(4, walls.cells(), 1, 9), [1, 5, 9]);

  assert.throws(() => core.walls(4, [1, 1, 1]), RangeError);
  assert.throws(() => core.walls(1, [1], 0), RangeError);
  assert.throws(() => walls.touches(0, 0, -1), RangeError);
  assert.throws(() => walls.at(NaN, 0), TypeError);
  assert.throws(() => walls.set(12, 1), RangeError);
});

test('a platform without mass carries a body and moves only when it is told to', () => {
  const { wasm: w, world2d } = createKagura(module);
  const world = world2d([w.static_box(0, 0, 3, 0.5), w.circle(0, 1, 0, 0, 0.5, 1, 1, 0)]);
  world.setVelocity(0, 1, 0);
  for (let i = 1; i <= 60; i++) {
    world.setPose(0, i / 60, 0);
    world.step(1 / 60);
  }
  assert(world.read(1)[1] > 0.2);
  world.step(1 / 60);
  assert.deepEqual(world.read(0).slice(1, 3), [1, 0]);
  assert.throws(() => world.setPose(0, 0, 0, NaN), RangeError);
  assert.throws(() => world.setSpin(2, 1), RangeError);
});

test('sine and cosine stay accurate and bounded past the range that matches MoonBit', () => {
  const { wasm } = createKagura(module);
  for (const x of [823550, 1e6, -12345678.9, 1e9]) {
    const [s, c] = wasm.sin_cos(x);
    const error = Math.abs(x) * 2 ** -51;
    assert(Math.abs(s - Math.sin(x)) < error && Math.abs(c - Math.cos(x)) < error, String(x));
  }
  for (const x of [1e16, -1e22, 1e300]) {
    const [s, c] = wasm.sin_cos(x);
    assert(Math.abs(s * s + c * c - 1) < 1e-12, String(x));
  }
  for (const x of [Infinity, -Infinity, NaN]) assert.deepEqual(wasm.sin_cos(x), [NaN, NaN]);
});

test('large sparse worlds retain valid draw views and detect the last pair', () => {
  const { wasm, world2d } = createKagura(module);
  const bodies = Array.from({ length: 1024 }, (_, i) => wasm.circle(i * 8, 0, 0, 0, 0.5, 1, 0, 0));
  bodies.push(wasm.circle(1023 * 8 + 0.9, 0, 0, 0, 0.5, 1, 0, 0));
  const world = world2d(bodies);
  const view = world.drawList();
  assert.equal(world.step(1 / 60), 1);
  assert.equal(world.drawList(), view);
  assert.equal(view[1], world.read(0)[2]);
  assert.ok(world.read(1024)[3] > 0);
});

test('a 3D world grows for a wide floor and refuses one that covers too many cells', () => {
  const { wasm, world3d } = createKagura(module);
  const ball = wasm.ball(20, 0.5, -20, 0, 0, 0, 0.5, 1, 0.4, 0, 0, 0);
  const world = world3d([wasm.static_block(0, -0.5, 0, 50, 0.5, 50), ball]);
  const contacts = Array.from({ length: 60 }, () => world.step(1 / 60));
  assert.equal(Math.max(...contacts), 1);
  assert.equal(contacts.at(-1), 0); // The ball sleeps.
  assert.equal(world.read(1)[0], 1);
  assert(Math.abs(world.read(1)[2] - 0.5) < 0.01);

  const vast = world3d([wasm.static_block(0, -0.5, 0, 5000, 0.5, 5000), ball]);
  const before = vast.read(1);
  assert.throws(() => vast.step(1 / 60), RangeError);
  assert.deepEqual(vast.read(1), before);
  const coarse = world3d([wasm.static_block(0, -0.5, 0, 5000, 0.5, 5000), ball], { cell: 100 });
  coarse.step(1 / 60);
  assert.equal(coarse.step(1 / 60), 1);
});

test('a 3D world checks its input and wakes for a push but not for an empty one', () => {
  const { wasm, world3d } = createKagura(module);
  const ball = wasm.ball(0, 0, 0, 0, 0, 0, 0.5, 1, 0, 0, 0, 0);
  const world = world3d([ball], { gravity: [0, 0, 0] });
  for (let i = 0; i < 60; i++) world.step(1 / 60);
  world.applyForce(0, [0, 0, 0]);
  assert.equal(world.read(0)[0], 1);
  world.applyTorque(0, [0, 1, 0]);
  world.step(1 / 60);
  assert.equal(world.read(0)[0], 0);
  assert(world.read(0)[12] > 0);
  assert.equal(world.step(0), 0);
  assert.throws(() => world3d([ball], { cell: 0 }), RangeError);
  assert.throws(() => world3d([ball], { substeps: 0 }), RangeError);
  assert.throws(() => world3d([[1, 2, 3]]), TypeError);
  assert.throws(() => world.applyForce(1, [1, 0, 0]), RangeError);
  assert.throws(() => world.setVelocity(0, [NaN, 0, 0]), TypeError);
  assert.throws(() => world.setRestitution(0, 2), RangeError);
  assert.throws(() => world.step(-1), RangeError);
});

test('a crate in a 3D world comes to lie on a face, slides down a slope and makes room', () => {
  const { wasm, world3d } = createKagura(module);
  const floor = wasm.static_block(0, -0.5, 0, 10, 0.5, 10);
  const half = Math.sin(0.25), turn = [0, 0, half, Math.cos(0.25)];
  const crate = (x, y) => wasm.crate(x, y, 0, 0, 0, 0, 0.5, 0.5, 0.5, 1, 0.3, ...turn, 0, 0, 0);

  const world = world3d([floor, crate(0, 2)]);
  for (let i = 0; i < 300; i++) world.step(1 / 60);
  const rest = world.read(1);
  assert(Math.abs(rest[2] - 0.5) < 0.02);
  assert(Math.hypot(...rest.slice(4, 7), ...rest.slice(11)) < 0.05);

  const slope = world3d([wasm.static_crate(0, 0, 0, 10, 0.5, 10, ...turn), crate(0, 1.2)]);
  for (let i = 0; i < 60; i++) slope.step(1 / 60);
  assert(slope.read(1)[1] < -0.5);
  assert(slope.read(1)[2] < 1);

  // One pair of bodies has more contacts than there are pairs.
  const pair = world3d([crate(0, 0), crate(0.1, 0.9)], { gravity: [0, 0, 0] });
  assert(pair.step(1 / 60) > 1);
  assert.throws(() => world3d([crate(0, 0).slice(1)]), TypeError);
});

test('3D joints hold bodies together in any order and refuse bodies that do not exist', () => {
  const { wasm: w, world3d } = createKagura(module);
  const ball = (x, y) => w.ball(x, y, 0, 0, 0, 0, 0.3, 1, 0.3, 0, 0, 0);
  const bodies = [w.static_ball(0, 5, 0, 0.1), ball(2, 5), ball(3, 5)];
  const rod = w.distance_joint3(0, 1, 0, 0, 0, 0, 0, 0, 2, 0, 0);
  const pin = w.ball_joint3(1, 2, 0.5, 0, 0, -0.5, 0, 0, 0, 0);
  const worlds = [[rod, pin], [pin, rod]].map(joints => world3d(bodies, { joints }));
  for (const world of worlds) for (let i = 0; i < 120; i++) world.step(1 / 60);
  const [first, second] = worlds.map(world => bodies.map((_, i) => world.read(i)));
  assert.deepEqual(first, second);
  const [, x, y, z] = first[1];
  assert(Math.abs(Math.hypot(x, y - 5, z) - 2) < 0.05);

  const joints = (...list) => () => world3d(bodies, { joints: list });
  assert.throws(joints(w.distance_joint3(0, 3, 0, 0, 0, 0, 0, 0, 2, 0, 0)), RangeError);
  assert.throws(joints(w.distance_joint3(1, 1, 0, 0, 0, 0, 0, 0, 2, 0, 0)), RangeError);
  assert.throws(joints(w.distance_joint3(0, 1, 0, 0, 0, 0, 0, 0, -2, 0, 0)), RangeError);
  assert.throws(joints(w.ball_joint3(0, 1, 0, 0, 0, 0, 0, 0, -1, 0)), RangeError);
  assert.throws(joints(w.ball_joint3(0, 1, NaN, 0, 0, 0, 0, 0, 0, 0)), TypeError);
  assert.throws(joints(bodies[1]), TypeError);
});
