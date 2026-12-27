import {execFileSync} from 'node:child_process';
import {copyFileSync, readFileSync, writeFileSync} from 'node:fs';
import {join, resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {buildSync} from 'esbuild';

const root = resolve(import.meta.dirname, '..');
const pkg = 'editor/asset-pipeline/builder';
const web = join(root, pkg, 'web');

function compilerOptions() {
  execFileSync('moon', ['build', pkg, '--target', 'js', '--release'], {cwd: root, stdio: 'inherit'});
  return {
    alias: {'kagura-fx-builder': join(root, '_build/js/release/build/mizchi/kagura', pkg, 'builder.js')},
    bundle: true,
    format: 'esm' as const,
    minify: true,
  };
}

function buildKit(outdir: string) {
  const factory = join(outdir, 'factory');
  buildSync({
    entryPoints: [join(root, pkg, 'fx-builder.mts')],
    ...compilerOptions(),
    outfile: join(factory, 'fx-builder.mjs'),
  });
  execFileSync('pnpm', [
    'exec', 'tsc', '--ignoreConfig', '--strict', '--skipLibCheck', '--module', 'NodeNext', '--types', 'node',
    '--declaration', '--emitDeclarationOnly', '--rootDir', pkg, '--outDir', factory,
    join(pkg, 'fx-builder.mts'), join(web, 'builder.d.ts'),
  ], {cwd: root, stdio: 'inherit'});
  const files = [
    'effect.fx.json', 'factory/recipe.json', 'factory/project.json', 'factory/effects.json',
    'main.mbt.template', 'moon.pkg.template', 'web.ts.template', 'README.md.template',
  ];
  for (const file of files) {
    copyFileSync(join(root, 'editor/asset-pipeline/example/builder', file), join(outdir, file));
  }
  files.push('factory/fx-builder.mjs', 'factory/fx-builder.d.mts');
  writeFileSync(join(outdir, 'kit.json'), JSON.stringify({version: 1, files}, null, 2) + '\n');
}

// Both standalone preview and Pages serve the same static, self-contained bundle.
export function buildFxBuilder(outdir: string, {gallery, cacheBust}: {gallery?: string; cacheBust?: string} = {}) {
  buildSync({
    entryPoints: [join(web, 'app.ts'), join(web, 'style.css')],
    ...compilerOptions(),
    outdir,
  });
  let html = readFileSync(join(web, 'index.html'), 'utf8');
  if (gallery) html = html.replace('<!-- gallery -->', `<a href="${gallery}" aria-label="Gallery">← Gallery</a>`);
  if (cacheBust) html = html.replace(/\.\/(style\.css|app\.js)"/g, `./$1?v=${cacheBust}"`);
  writeFileSync(join(outdir, 'index.html'), html);
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  if (process.argv[2] === '--kit') buildKit(join(root, 'output/fx-builder-kit'));
  else buildFxBuilder(join(root, 'output/fx-builder'));
}
