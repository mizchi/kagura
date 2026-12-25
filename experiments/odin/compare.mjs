// node compare.mjs            does the Odin port produce the MoonBit version's bits?
// node compare.mjs --bench 5  how fast is each, over 5 interleaved rounds?
//
// Needs `moon`, `odin` (or its path in $ODIN) and, for the wasm build, `wasm-ld`.
import { execFile } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '../..');
const out = join(root, 'output/odin');
const odin = process.env.ODIN ?? 'odin';
const moonBuild = target =>
  join(root, `_build/${target}/release/build/mizchi/kagura_experiments/odin/moonbit/moonbit`);

const VARIANTS = {
  'MoonBit native': [`${moonBuild('native')}.exe`],
  'Odin native': [join(out, 'kagura_odin')],
  'MoonBit JS': [process.execPath, `${moonBuild('js')}.js`],
  'Odin wasm': [process.execPath, join(here, 'wasm/host.mjs'), join(out, 'kagura_odin.wasm')],
};
// Each pair takes sin and cos from the same place; see `vector/vector.odin`.
const PAIRS = [['MoonBit native', 'Odin native'], ['MoonBit JS', 'Odin wasm']];

async function exec(file, args) {
  try {
    const { stdout } = await promisify(execFile)(file, args, { cwd: root, maxBuffer: 1 << 26 });
    return stdout;
  } catch (error) {
    if (error.code === 'ENOENT') throw new Error(`${file} is not installed`);
    throw new Error(`${file} ${args.join(' ')}\n${error.stdout ?? ''}${error.stderr ?? error.message}`);
  }
}

const run = (variant, command) => {
  const [file, ...args] = VARIANTS[variant];
  return exec(file, [...args, command]);
};

function build() {
  mkdirSync(out, { recursive: true });
  const flags = ['-o:speed', '-vet', '-strict-style'];
  return Promise.all([
    exec(odin, ['build', join(here, 'native'), ...flags, `-out:${join(out, 'kagura_odin')}`]),
    exec(odin, ['build', join(here, 'wasm'), '-target:js_wasm32', ...flags, `-out:${join(out, 'kagura_odin.wasm')}`]),
    // One after the other: they share a build directory.
    (async () => {
      for (const target of ['native', 'js'])
        await exec('moon', ['build', 'experiments/odin/moonbit', '--target', target, '--release']);
    })(),
  ]);
}

const parse = text => new Map(text.trim().split('\n').map(line => {
  const words = line.split(' ');
  return [words[1]?.startsWith('frame=') ? `${words[0]} ${words[1]}` : words[0], line];
}));

async function fingerprints() {
  const names = Object.keys(VARIANTS);
  const lines = new Map((await Promise.all(names.map(name => run(name, 'fingerprint'))))
    .map((text, i) => [names[i], parse(text)]));
  let failed = false;
  for (const [reference, port] of PAIRS) {
    const expected = lines.get(reference);
    const actual = lines.get(port);
    // The wasm host runs only the physics scenes, whose keys have a frame in them.
    const keys = [...expected.keys()].filter(key => port !== 'Odin wasm' || key.includes(' '));
    const wrong = keys.filter(key => actual.get(key) !== expected.get(key));
    if (!keys.length || actual.size !== keys.length || wrong.length) {
      failed = true;
      console.log(`FAIL  ${port} differs from ${reference} at ${wrong.length} of ${keys.length} checkpoints`);
      for (const key of wrong.slice(0, 3))
        console.log(`        ${expected.get(key)}\n      ≠ ${actual.get(key) ?? '(missing)'}`);
    } else {
      console.log(`ok    ${port} = ${reference}, bit for bit, at ${keys.length} checkpoints`);
    }
  }
  return !failed;
}

async function bench(rounds) {
  const times = {};
  for (let round = 0; round < rounds; round++)
    for (const name of Object.keys(VARIANTS)) // one process at a time, or they slow each other down
      for (const line of (await run(name, 'bench')).trim().split('\n')) {
        const [scene, time] = line.split(' ');
        ((times[scene] ??= {})[name] ??= []).push(Number(time));
      }
  const cell = values =>
    `${Math.min(...values).toFixed(1)} (–${Math.max(...values).toFixed(1)})`;
  const row = cells => `| ${cells.join(' | ')} |`;
  console.log(`\nµs per step: fastest of ${rounds} rounds (–slowest)\n`);
  console.log(row(['scene', ...Object.keys(VARIANTS), ...PAIRS.map(([, port]) => `${port} is faster by`)]));
  console.log(row(Array(1 + Object.keys(VARIANTS).length + PAIRS.length).fill('---')));
  for (const [scene, by] of Object.entries(times)) {
    // Other work on the machine only ever makes a run slower, so compare the quietest rounds.
    // Even so, a ratio means something only if every round of one beats every round of the other.
    const ratios = PAIRS.map(([reference, port]) =>
      Math.min(...by[reference]) > Math.max(...by[port]) || Math.max(...by[reference]) < Math.min(...by[port])
        ? `${(Math.min(...by[reference]) / Math.min(...by[port])).toFixed(1)}x` : 'overlapping');
    console.log(row([scene, ...Object.keys(VARIANTS).map(name => cell(by[name])), ...ratios]));
  }
}

const [flag, rounds = '5'] = process.argv.slice(2);
try {
  if ((flag && flag !== '--bench') || !(Number(rounds) >= 1))
    throw new Error('usage: node compare.mjs [--bench [rounds]]');
  await build();
  if (!await fingerprints()) process.exitCode = 1;
  // Times of something that computes a different result are not worth comparing.
  else if (flag) await bench(Number(rounds));
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
