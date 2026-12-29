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
