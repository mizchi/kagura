import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { contactGrid, createKagura } from '../wasm.mjs';

export type Workload = 'bench_rng' | 'bench_path' | 'bench_pile';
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

export function load(name: 'MoonBit' | 'Lyren' | 'Blood', path: string) {
  const bytes = readFileSync(path);
  const module = new WebAssembly.Module(bytes);
  const kernels = name === 'Lyren' ? lyren(module) : new WebAssembly.Instance(module).exports as Kernels;
  return { name, kernels, sha256: createHash('sha256').update(bytes).digest('hex') };
}
