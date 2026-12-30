import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { delimiter, join, resolve } from 'node:path';

const here = import.meta.dirname;
const out = resolve(here, '../../output/lyren');
const checkout = process.env.LYREN_ROOT ?? resolve(here, '../../../../ubugeeei-prod/lyren');
const boot = join(checkout, '.work/boot-path');
function findCompiler() {
  if (process.env.LYR) return process.env.LYR;
  const local = join(out, 'toolchain/lyr');
  if (!process.env.LYREN_ROOT && existsSync(local)) return local;
  if (existsSync(boot)) return readFileSync(boot, 'utf8').trim();
  return process.env.PATH.split(delimiter).map(dir => join(dir, 'lyr')).find(existsSync);
}
const binary = findCompiler();
if (!binary || !existsSync(binary)) {
  throw new Error(`Run ./x boot in ${checkout}, or set LYR to the path of a bootstrapped lyr`);
}
const lyr = resolve(binary);
const src = join(here, 'src');
mkdirSync(out, { recursive: true });

// Only the last module's functions are exported. Keep one unit, split by concern.
function unit(files) {
  return ['core.lyr', ...files].map(f => '// ' + f + '\n' + readFileSync(join(src, f), 'utf8')).join('\n');
}

function build(name, files, flags) {
  const input = name + '.lyr';
  writeFileSync(join(out, input), unit(files));
  execFileSync(lyr, ['build', '--dialect', 'full', ...flags, input, '--out', name + '.wasm'],
    { cwd: out, stdio: 'inherit' });
}

const loop = ['timestep.lyr', '../frames.lyr'];
switch (process.argv[2]) {
  case '--jspi':
    build('jspi', loop, ['--wasm-jspi', '--js']);
    break;
  case '--poll':
    build('frames', loop, ['--wasm-poll', '--js']);
    break;
  case '--profile':
  case '--bench':
  case undefined: {
    // Per cell: price, two visit words, two three-word heap entries and path index.
    const bytes = 256 * 256 * 40;
    const files = readdirSync(src).filter(f => f !== 'core.lyr' && f.endsWith('.lyr')).sort();
    const name = process.argv[2]?.slice(2) ?? 'kagura';
    if (name !== 'kagura') files.push('../bench/bench.lyr');
    const flags = ['--wasm-core', '--import-memory', '--host-buffer', String(bytes), '--types'];
    if (name === 'profile') flags.push('--names');
    build(name, files, flags);
    break;
  }
  default:
    throw new Error('Usage: node experiments/lyren/build.mjs [--jspi|--poll|--bench|--profile]');
}
