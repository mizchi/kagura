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
        0, -9.8, dt, 30, 1, 4, 1, 0, false);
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
