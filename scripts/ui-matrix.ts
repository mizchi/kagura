#!/usr/bin/env node
import { execFileSync } from 'node:child_process';
import { copyFileSync, existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { prepareBundle } from './render-frame.ts';
import { renderHeadlessFrame } from '../assets/web/kagura-headless-frame.js';
import { toVlmkitElements } from './ui-snapshot-utils.ts';
import { matrixCells, validateMatrixFrame } from './ui-matrix-utils.ts';
import { checkImageIntegrity } from './ui-vlmkit-integrity.ts';
import { blankFrameVerdict, parsePaletteShares } from './frame-vrt-utils.ts';
import { diffPng } from './vlmkit-png.ts';
import { prepareNativeCapture, renderNativeCapture } from './ui-capture-native.ts';
import { UI_MATRIX_EXAMPLES, nativeUiMatrixExamples, GPU_MATRIX_EXAMPLES } from './ui-matrix-manifest.ts';
import type { PreparedBundle } from './render-frame.ts';
import type { HeadlessFrame } from './render-frame-utils.ts';
import type { NativeFrame, PreparedCapture } from './ui-capture-native.ts';
import type { PngDiff } from './vlmkit-png.ts';

export interface MatrixOptions {
  build?: boolean;
  outDir?: string;
  baselineDir?: string;
  update?: boolean;
  /** `js`, `native` or `gpu`; anything else is rejected. */
  backend?: string;
}

/** A cell that failed before it was compared has `error` and no measurements. */
export interface MatrixCellResult {
  cell: string;
  ok: boolean;
  png?: string;
  baseline?: string;
  integrity?: boolean;
  /** Null when no baseline was compared. */
  changedPixels?: number | null;
  /** Reported for the `gpu` backend only. */
  skippedCommands?: number;
  error?: string;
}

export interface MatrixReport {
  example: string;
  backend: string;
  update: boolean;
  updated: boolean;
  results: MatrixCellResult[];
  ok: boolean;
}

function parseMatrixOptions(args: string[]) {
  const options: MatrixOptions = {};
  for (let i = 0; i < args.length; i++) {
    if (args[i] === '--no-build') options.build = false;
    else if (args[i] === '--update') options.update = true;
    else if (args[i] === '--backend' && args[i + 1]) options.backend = args[++i];
    else if (['--out-dir', '--baseline-dir'].includes(args[i]) && args[i + 1]) {
      options[args[i] === '--out-dir' ? 'outDir' : 'baselineDir'] = resolve(args[++i]);
    } else throw Error(`Unknown or incomplete option: ${args[i]}`);
  }
  return options;
}

export async function runMatrix(example: string, { build = true, outDir, baselineDir, update = false, backend = 'js' }: MatrixOptions = {}): Promise<MatrixReport> {
  if (!['js', 'native', 'gpu'].includes(backend)) throw Error('Expected --backend js, native, or gpu');
  if (backend === 'native' && update) throw Error('Update the shared baseline with JS, then compare native to it');
  if (backend === 'gpu' && update) throw Error('GPU matrix does not pin pixel baselines');
  const prepared = backend === 'js' ? prepareBundle(example, { build }) : prepareNativeCapture(example, { build, backend: backend === 'gpu' ? 'gpu' : 'cpu' });
  const { exampleDir, bundlePath } = prepared as PreparedBundle;
  const cells = matrixCells(JSON.parse(readFileSync(resolve(exampleDir, 'editor/verification.json'), 'utf8')));
  const out = outDir ?? resolve(import.meta.dirname,
    backend === 'gpu' ? '../output/ui-matrix-gpu' : backend === 'native' ? '../output/ui-matrix-native' : '../output/ui-matrix',
    example);
  const baselines = baselineDir ?? resolve(import.meta.dirname, '../e2e/ui-matrix-snapshots', example);
  const comparePixels = backend !== 'gpu';
  mkdirSync(out, { recursive: true });
  const results: MatrixCellResult[] = [];
  for (const cell of cells) {
    const dir = resolve(out, cell.name);
    mkdirSync(dir, { recursive: true });
    let skipped: { skippedCommands?: number } = {};
    try {
      const frame: HeadlessFrame | NativeFrame = backend === 'js'
        ? await renderHeadlessFrame(bundlePath, cell)
        : renderNativeCapture(prepared as PreparedCapture, cell, { backend: backend === 'gpu' ? 'gpu' : 'cpu', timeout: backend === 'gpu' ? 120000 : 30000 });
      if (backend === 'gpu') skipped = { skippedCommands: frame.skippedCommands };
      const png = resolve(dir, 'frame.png');
      writeFileSync(png, frame.png);
      if (frame.uiSnapshotJson) writeFileSync(resolve(dir, 'snapshot.json'), frame.uiSnapshotJson);
      validateMatrixFrame(cell, frame);
      const palette = execFileSync('pnpm', ['exec', 'vlmkit', 'check', 'palette', png],
        { cwd: resolve(import.meta.dirname, '..'), encoding: 'utf8' });
      const blank = blankFrameVerdict(parsePaletteShares(palette), {});
      if (!blank.ok) throw Error(blank.reason);
      const elements = resolve(dir, 'elements.json');
      writeFileSync(elements, JSON.stringify(toVlmkitElements(frame.uiSnapshot!)));
      const integrity = checkImageIntegrity(frame.uiSnapshot!, png, dir);
      const baseline = resolve(baselines, `${cell.name}.png`);
      let diff: PngDiff | undefined;
      if (comparePixels && !update) {
        if (!existsSync(baseline)) throw Error(`Missing baseline ${baseline}; inspect captures and use --update for intended changes`);
        diff = diffPng(baseline, png, { elements });
        writeFileSync(resolve(dir, 'diff.json'), JSON.stringify(diff, null, 2));
      }
      results.push({ cell: cell.name, png, baseline, ok: integrity.ok && (!comparePixels || !diff || diff.diffPixels === 0),
        integrity: integrity.ok, changedPixels: diff?.diffPixels ?? null, ...skipped });
    } catch (error) {
      results.push({ cell: cell.name, ok: false, error: (error as Error).message, ...skipped });
    }
  }
  const ok = results.every(cell => cell.ok);
  // Do not partially re-pin a failing matrix.
  if (update && ok) {
    mkdirSync(baselines, { recursive: true });
    for (const result of results) copyFileSync(result.png!, result.baseline!);
  }
  const report = { example, backend, update, updated: update && ok, results, ok };
  writeFileSync(resolve(out, 'report.json'), JSON.stringify(report, null, 2) + '\n');
  return report;
}
async function main(args: string[]) {
  if (args[0] === '--all') {
    args.shift();
    const options = parseMatrixOptions(args);
    const examples = options.backend === 'gpu' ? GPU_MATRIX_EXAMPLES
      : options.backend === 'native' ? nativeUiMatrixExamples()
      : UI_MATRIX_EXAMPLES;
    let ok = true;
    for (const example of examples) {
      const report = await runMatrix(example, options);
      console.log(JSON.stringify(report, null, 2));
      if (!report.ok) ok = false;
    }
    if (!ok) process.exitCode = 1;
    return;
  }
  const example = args.shift();
  if (!example || example === '--help') {
    console.log('Usage: just ui-matrix <example|--all> ["--backend js|native|gpu --update --no-build --out-dir dir --baseline-dir dir"]\nReads states/viewports from editor/verification.json; compares every cell without updating baselines by default.\n--all --backend native skips js-only examples. --backend gpu is native wgpu (3D); it does not pin JS pixel baselines.');
    return;
  }
  const report = await runMatrix(example, parseMatrixOptions(args));
  console.log(JSON.stringify(report, null, 2));
  if (!report.ok) process.exitCode = 1;
}
if (process.argv[1] === new URL(import.meta.url).pathname) main(process.argv.slice(2)).catch(error => {
  console.error(error.message); process.exitCode = 2;
});
