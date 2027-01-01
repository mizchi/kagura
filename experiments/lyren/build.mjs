import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync } from 'node:fs';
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

// Fetch the library at the commit in xlibs.commit. It cannot be a submodule, because its
// repository uses SHA-256 and this one SHA-1. Lyren only takes packages inside the workspace.
const xlibs = join(here, 'xlibs');
const pinned = readFileSync(join(here, 'xlibs.commit'), 'utf8').trim();
const git = (...args) => execFileSync('git', ['-C', xlibs, ...args],
  { encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit'] }).trim();
function fetchLibrary() {
  if (!existsSync(join(xlibs, '.git'))) {
    mkdirSync(xlibs, { recursive: true });
    git('init', '-q', '--object-format=sha256');
    git('remote', 'add', 'origin', 'https://github.com/lyren-lang/xlibs');
  }
  // No commit at all means that an earlier fetch failed.
  if (git('log', '--all', '-1', '--format=%H')) {
    const branch = git('branch', '--show-current');
    if (branch || git('status', '--porcelain')) {
      console.warn(`Using the local xlibs${branch && ' on ' + branch}, not the pinned ${pinned.slice(0, 10)}`);
      return;
    }
    if (git('rev-parse', 'HEAD') === pinned) return;
  }
  git('fetch', '-q', '--depth', '1', 'origin', pinned);
  git('checkout', '-q', '--detach', pinned);
}
fetchLibrary();

mkdirSync(out, { recursive: true });

// The workspace in .config.lyr resolves the imports of each entry file.
function build(name, entry, flags) {
  execFileSync(lyr, ['build', '--dialect', 'full', ...flags, entry, '--out', join(out, name + '.wasm')],
    { cwd: here, stdio: 'inherit' });
}

switch (process.argv[2]) {
  case '--jspi':
    build('jspi', 'frames.lyr', ['--wasm-jspi', '--js']);
    break;
  case '--poll':
    build('frames', 'frames.lyr', ['--wasm-poll', '--js']);
    break;
  case '--profile':
  case '--bench':
  case undefined: {
    // Per cell: price, two visit words, two three-word heap entries and path index.
    const bytes = 256 * 256 * 40;
    const name = process.argv[2]?.slice(2) ?? 'kagura';
    const entry = name === 'kagura' ? 'src/kagura.lyr' : 'bench/bench.lyr';
    const flags = ['--wasm-core', '--import-memory', '--host-buffer', String(bytes), '--types'];
    if (name === 'profile') flags.push('--names');
    build(name, entry, flags);
    break;
  }
  default:
    throw new Error('Usage: node experiments/lyren/build.mjs [--jspi|--poll|--bench|--profile]');
}
