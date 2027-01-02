import { writeFileSync } from 'node:fs';
import { Session } from 'node:inspector/promises';
import { join } from 'node:path';
import { buildMoonBit, out } from './build.ts';
import { load } from './kernels.ts';

const frames = 120;
const expected = load('MoonBit', buildMoonBit()).kernels.bench_pile(frames);
const { kernels, sha256 } = load('Lyren', join(out, 'profile.wasm'));

function run(count: number) {
  for (let i = 0; i < count; i++) {
    const result = kernels.bench_pile(frames);
    if (!Number.isFinite(result) || result !== expected) {
      throw new Error(`Lyren bench_pile(${frames}) returned ${result}, MoonBit returned ${expected}`);
    }
  }
}

async function sample() {
  const session = new Session();
  session.connect();
  try {
    await session.post('Profiler.enable');
    await session.post('Profiler.setSamplingInterval', { interval: 200 });
    await session.post('Profiler.start');
    run(512);
    return (await session.post('Profiler.stop')).profile;
  } finally {
    session.disconnect();
  }
}

run(12);
const profile = await sample();
const path = join(out, 'pile.cpuprofile');
writeFileSync(path, JSON.stringify(profile));

// V8 can report the same function under several callers. Count only leaf hits.
const hits = new Map<string, number>();
let total = 0;
for (const { callFrame, hitCount } of profile.nodes) {
  if (!callFrame.url.startsWith('wasm://') || !hitCount) continue;
  const name = callFrame.functionName;
  hits.set(name, (hits.get(name) ?? 0) + hitCount);
  total += hitCount;
}
if (!total) throw new Error('No Wasm samples captured');
console.log(`64 circles × ${frames} frames · ${total} Wasm samples · SHA-256 ${sha256}`);
console.table([...hits].sort((a, b) => b[1] - a[1]).map(([name, samples]) => ({
  name, samples, self: (100 * samples / total).toFixed(1) + '%',
})));
console.log(path);
