// Lyren's Library mode preserves slices and multi-value returns across the Wasm boundary.
// See lyren/coda/README.md and coda/graph/README.md in ubugeeei-prod/lyren.
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, readdirSync, realpathSync, writeFileSync } from 'node:fs';
import { delimiter, dirname, join, resolve } from 'node:path';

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
const tools = dirname(realpathSync(lyr));
const src = join(here, 'src');
mkdirSync(out, { recursive: true });

// Only the last module's functions are exported. Keep one unit, split by concern.
function unit(files) {
  return ['core.lyr', ...files].map(f => '// ' + f + '\n' + readFileSync(join(src, f), 'utf8')).join('\n');
}

if (process.argv.includes('--poll')) {
  const loop = unit(['timestep.lyr', '../poll.lyr']);
  writeFileSync(join(out, 'frames.lyr'), loop);
  execFileSync(lyr, ['build', '--dialect', 'full', '--wasm-poll', '--js', 'frames.lyr', '--out', 'frames.wasm'],
    { cwd: out, stdio: 'inherit' });
  process.exit(0);
}

const source = unit(readdirSync(src).filter(f => f !== 'core.lyr' && f.endsWith('.lyr')).sort());
writeFileSync(join(out, 'kagura.lyr'), source);
execFileSync(lyr, ['check', 'kagura.lyr'], { cwd: out, stdio: 'inherit' });

function filter(name, ...parts) {
  try {
    return execFileSync(join(tools, name), [], {
      input: Buffer.concat(parts.map(part => Buffer.from(part))), maxBuffer: 32 << 20,
    });
  } catch (error) {
    throw new Error(name + ': ' + (error.stdout?.toString() || error.message));
  }
}

const tree = filter('lsp_parse', 'I', source);
const marks = filter('lsp_check', 'M', tree);
const verdict = filter('lsp_settle', 'C', marks, tree).toString().trim();
if (verdict !== 'accepted') throw new Error(verdict);
const coda = filter('next_coda', marks, tree);
// Larger units can exceed one optimization pass budget. A "some" response
// includes both the remaining passes and their input (coda/graph/groups.md).
let optimized = filter('optimize', 'all\n', coda);
while (optimized.toString('ascii', 0, 5) === 'some ') {
  optimized = filter('optimize', optimized);
}
const wasm = filter('compile_wasi', optimized);
const module = new WebAssembly.Module(wasm);
if (WebAssembly.Module.imports(module).length) throw new Error('Unexpected host imports');
writeFileSync(join(out, 'kagura.wasm'), wasm);
console.log('output/lyren/kagura.wasm (' + wasm.length + ' bytes)');
