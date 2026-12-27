import {execFileSync} from 'node:child_process';
import {readFileSync, writeFileSync} from 'node:fs';
import {join, resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {buildSync} from 'esbuild';

const root = resolve(import.meta.dirname, '..');
const pkg = 'editor/asset-pipeline/builder';
const web = join(root, pkg, 'web');

// Both standalone preview and Pages serve the same static, self-contained bundle.
export function buildFxBuilder(outdir: string, {gallery, cacheBust}: {gallery?: string; cacheBust?: string} = {}) {
  execFileSync('moon', ['build', pkg, '--target', 'js', '--release'], {cwd: root, stdio: 'inherit'});
  buildSync({
    entryPoints: [join(web, 'app.ts'), join(web, 'style.css')],
    alias: {'kagura-fx-builder': join(root, '_build/js/release/build/mizchi/kagura', pkg, 'builder.js')},
    bundle: true,
    format: 'esm',
    minify: true,
    outdir,
  });
  let html = readFileSync(join(web, 'index.html'), 'utf8');
  if (gallery) html = html.replace('<!-- gallery -->', `<a href="${gallery}" aria-label="Gallery">← Gallery</a>`);
  if (cacheBust) html = html.replace(/\.\/(style\.css|app\.js)"/g, `./$1?v=${cacheBust}"`);
  writeFileSync(join(outdir, 'index.html'), html);
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  buildFxBuilder(join(root, 'output/fx-builder'));
}
