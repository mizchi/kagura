import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { cpus } from 'node:os';
import { join } from 'node:path';
import { contactGrid, createKagura } from '../wasm.mjs';
import { buildBlood, buildMoonBit, out } from './build.ts';

type Workload = 'bench_rng' | 'bench_path' | 'bench_pile';
type Kernels = Record<Workload, (input: number) => number>;
type Lyren = {
  host_buffer(): [number, number];
  world_strides(): [bigint, bigint];
  cell_node_stride(): bigint;
  bench_rng(seed: number): number;
  bench_path(...args: number[]): [number, number];
  bench_pile(...args: number[]): [number, number];
};

function checked([status, value]: [number, number]): number {
  if (status !== 0) throw new RangeError('Lyren failed with status ' + status);
  return value;
}

function lyren(module: WebAssembly.Module): Kernels {
  const w = createKagura(module).wasm as unknown as Lyren;
  const [base, length] = w.host_buffer();
  const [body, constraint] = w.world_strides().map(Number);
  const cells = 128 * 128;
  const bodies = 67;
  const capacity = 1024;
  const current = base + bodies * body;
  const previous = current + capacity * constraint;
  const grid = contactGrid(previous + capacity * constraint, bodies, Number(w.cell_node_stride()));
  if (cells * 40 > length || grid.end > base + length) {
    throw new RangeError('Lyren benchmark exceeds the host buffer');
  }
  return {
    bench_rng: w.bench_rng,
    // Reuse the same scratch layout as wasm.mjs. Each call initializes its own scene.
    bench_path: goal => checked(w.bench_path(base, cells, base + 4 * cells, cells,
      base + 12 * cells, 2 * cells, base + 36 * cells, cells, goal)),
    bench_pile: frames => checked(w.bench_pile(base, bodies, current, capacity, previous, capacity,
      grid.table, grid.slots, grid.nodes, grid.visits, frames)),
  };
}

function load(name: string, path: string) {
  const bytes = readFileSync(path);
  const module = new WebAssembly.Module(bytes);
  const kernels = name === 'Lyren' ? lyren(module) : new WebAssembly.Instance(module).exports as Kernels;
  return { name, kernels, sha256: createHash('sha256').update(bytes).digest('hex') };
}

const engines = [load('MoonBit', buildMoonBit()), load('Lyren', join(out, 'bench.wasm'))];
const blood = buildBlood();
if (blood) engines.push(load('Blood', blood));
else console.log('Blood skipped. Set BLOOD_KAGURA to include the Blood port.');

const warmups = 3;
const samples = 9;
const workloads: { key: Workload; label: string; inputs: number[] }[] = [
  { key: 'bench_rng', label: 'RNG × 10,000', inputs: Array.from({ length: 768 }, (_, i) => i + 1) },
  { key: 'bench_path', label: 'A* 128×128', inputs: Array.from({ length: 96 }, (_, i) => 16383 - i % 8) },
  { key: 'bench_pile', label: '64 circles × 120 frames', inputs: [120, 120, 120] },
];

function measure({ key, label, inputs }: typeof workloads[number]) {
  const rows = engines.map(({ name, kernels }) => ({
    name, run: kernels[key], values: new Float64Array(inputs.length), times: [] as number[],
  }));
  // Rotate the order to balance warm-up and clock drift across implementations.
  for (let round = 0; round < warmups + samples; round++) {
    for (let j = 0; j < rows.length; j++) {
      const { run, values, times } = rows[(j + round) % rows.length];
      const start = performance.now();
      for (let i = 0; i < inputs.length; i++) values[i] = run(inputs[i]);
      const elapsed = performance.now() - start;
      if (round >= warmups) times.push(elapsed * 1000 / inputs.length);
    }
    // Compare every return value outside the timed region, including warm-ups.
    for (const { name, values } of rows) {
      for (const [i, expected] of rows[0].values.entries()) {
        if (!Number.isFinite(expected) || values[i] !== expected) {
          throw new Error(`${name} ${key}(${inputs[i]}) returned ${values[i]}, MoonBit returned ${expected}`);
        }
      }
    }
  }
  const measurements = rows.map(({ name, times }) => {
    const sorted = times.toSorted((a, b) => a - b);
    return { name, medianUs: sorted[Math.floor(samples / 2)], samplesUs: times };
  });
  return { label, calls: inputs.length, checksum: rows[0].values.reduce((a, b) => a + b), measurements };
}

const results = workloads.map(measure);
const cpu = cpus()[0].model;
console.log(`${process.version} · ${cpu} · ${warmups} warm-ups · ${samples} samples · median µs per call`);
console.table(results.map(({ label, measurements }) => ({
  workload: label,
  ...Object.fromEntries(measurements.map(m => [m.name, Number(m.medianUs.toFixed(2))])),
})));
writeFileSync(join(out, 'bench.json'), JSON.stringify({
  node: process.version, cpu, warmups, samples,
  wasm: Object.fromEntries(engines.map(e => [e.name, e.sha256])),
  results,
}, null, 2) + '\n');
