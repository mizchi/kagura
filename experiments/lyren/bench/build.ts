import { execFileSync, spawnSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';

const here = import.meta.dirname;
export const out = resolve(here, '../../../output/lyren');

export function buildMoonBit(): string {
  const json = execFileSync('moon', [
    'build', 'experiments/lyren/bench', '--target', 'wasm', '--release', '--output-json',
  ], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit'] });
  for (const line of json.trim().split('\n')) {
    const item = JSON.parse(line);
    if (item.$message_type === 'artifact' && item.package === 'mizchi/kagura_experiments/lyren/bench') {
      return item.path;
    }
  }
  throw new Error('Missing MoonBit Wasm artifact');
}

// Apple clang lacks the wasm32 target. Prefer explicit overrides on all hosts.
function bloodEnv(): NodeJS.ProcessEnv {
  const env = { ...process.env };
  if (process.platform === 'darwin' && !env.BLOOD_CC) {
    const prefix = spawnSync('brew', ['--prefix', 'llvm'], { encoding: 'utf8' }).stdout?.trim();
    if (prefix && existsSync(join(prefix, 'bin/clang'))) env.BLOOD_CC = join(prefix, 'bin/clang');
  }
  if (!env.BLOOD_WASM_LD) {
    const lib = spawnSync('rustup', ['run', 'stable', 'rustc', '--print', 'target-libdir'],
      { encoding: 'utf8' }).stdout?.trim();
    if (lib) {
      const linker = resolve(lib, '../bin/gcc-ld/wasm-ld');
      if (existsSync(linker)) env.BLOOD_WASM_LD = linker;
    }
  }
  return env;
}

export function buildBlood(): string | undefined {
  const config = join(out, 'blood-kagura.path');
  const source = process.env.BLOOD_KAGURA ?? (existsSync(config) ? readFileSync(config, 'utf8').trim() : '');
  if (!source) return;
  if (!existsSync(join(source, 'package.blood'))) {
    throw new Error('BLOOD_KAGURA must point to the directory containing Kagura’s package.blood');
  }

  // Blood requires path dependencies to be members of the same workspace.
  const cwd = mkdtempSync(join(out, 'blood-'));
  const wasm = join(out, 'blood.wasm');
  try {
    writeFileSync(join(cwd, 'workspace.blood'), 'Workspace { members: ["blood", "kagura"] }\n');
    cpSync(source, join(cwd, 'kagura'), { recursive: true });
    mkdirSync(join(cwd, 'blood'));
    for (const file of ['bench.blood', 'package.blood']) {
      cpSync(join(here, file), join(cwd, 'blood', file));
    }
    execFileSync('blood', [
      'build', 'compare', '--emit', 'cdylib', '--target', 'wasm32-unknown-unknown',
      '--release', '--opt', '3', '-o', wasm,
    ], { cwd, env: bloodEnv(), stdio: 'inherit' });
    return wasm;
  } finally {
    rmSync(cwd, { recursive: true });
  }
}
