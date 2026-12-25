import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { existsSync, globSync, readFileSync } from 'node:fs';
import { dirname, join, posix, resolve } from 'node:path';
import test from 'node:test';

import { REPO_ROOT } from './example-dirs.ts';
import { parseMoonPkgImports } from './moon-boundary-utils.ts';
import { manifestPathFor, readModuleManifest } from './moon-mod-manifest.ts';
import { catalogPath, entries, markdown } from './module-catalog.ts';

test('each first-party package appears once under its nearest module name', () => {
  const files = globSync([
    'moon.pkg',
    '{benchmarks,cmd,core,editor,engine,experiments,game,platform,platform_*,playkit}/**/moon.pkg',
  ], {
    cwd: REPO_ROOT,
    exclude: ['**/{_build,node_modules,dist,output,target,fixtures,examples,public}/**', 'editor/asset-pipeline/sample/**'],
  });
  const expected = files.map(file => {
    const path = dirname(file).replaceAll('\\', '/');
    let root = path;
    while (root !== '.' && !existsSync(manifestPathFor(join(REPO_ROOT, root)))) {
      root = posix.dirname(root);
    }
    const { name } = readModuleManifest(join(REPO_ROOT, root));
    return [path, posix.join(name, posix.relative(root, path))];
  });
  const actual = entries().filter(row => row.name.startsWith('mizchi/'));
  assert.deepEqual(actual.map(row => [row.path, row.name]).sort(), expected.sort());
});

test('experimental API labels match the Tier C list', () => {
  const tiers = readFileSync(join(REPO_ROOT, 'docs/architecture/api-tiers.md'), 'utf8');
  const experimental = tiers.split('## Tier C')[1].split('## Tier D')[0];
  const names = [...experimental.matchAll(/^\| `([^`]+)` \|/gm)].map(match => match[1]);
  const labeled = entries().filter(row => row.usage.startsWith('実験API。'));
  assert.deepEqual(labeled.map(row => posix.basename(row.name)).sort(), names.sort());
});

test('catalog links and section shortcuts resolve', () => {
  const sections = new Set([...markdown.matchAll(/^## (.+)$/gm)]
    .map(([, title]) => '#' + title.toLowerCase().replaceAll(' ', '-')));
  for (const [, href] of markdown.matchAll(/\]\(([^)]+)\)/g)) {
    if (href.startsWith('#')) assert.ok(sections.has(href), href);
    else assert.ok(existsSync(resolve(REPO_ROOT, dirname(catalogPath), href)), href);
  }
});

test('linked examples directly import the recommended package', () => {
  for (const { name, links } of entries()) {
    assert.ok(links.length, name);
    for (const link of links) {
      if (!link.split('/').includes('examples')) continue;
      const file = join(REPO_ROOT, link, 'moon.pkg');
      const imports = parseMoonPkgImports(readFileSync(file, 'utf8'));
      assert.ok(imports.some(dep => dep.path === name), `${link} should import ${name}`);
    }
  }
});

test('search by purpose, partial package name, and multiple terms', () => {
  const search = (...words: string[]) => execFileSync(process.execPath, ['scripts/module-catalog.ts', ...words],
    { cwd: REPO_ROOT, encoding: 'utf8' });
  assert.match(search(), /チュートリアルと装備/);
  assert.match(search('スキル'), /mizchi\/kagura_game\/loadout/);
  assert.match(search('キャンセル', '先行入力'), /mizchi\/kagura_game\/action_timing/);
  assert.match(search('ヒットストップ'), /mizchi\/kagura_game\/hitstop/);
  assert.match(search('慣性'), /mizchi\/anim3d\/spring/);
  assert.match(search('残光'), /mizchi\/kagura_engine\/fx3d/);
  const particles = search('Particle3D');
  assert.match(particles, /mizchi\/kagura_core\/particle3d/);
  assert.match(particles, /mizchi\/kagura_engine\/particle3d/);
  const demo = search('particle3d', 'particle_demo');
  assert.match(demo, /examples\/demos-3d\/particle_demo/);
  assert.doesNotMatch(demo, /kagura_core/);
});
