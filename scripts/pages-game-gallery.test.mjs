import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtempSync, mkdirSync, readFileSync, writeFileSync, existsSync, rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {catalog} from './example-catalog.mjs';
import {DEMO_GROUPS, DEMO_PAGES, NATIVE_DEMOS} from './web-demo-data.mjs';
import {galleryExamples, emitGameGallery, linkStudioToGallery, renderLandingHtml} from './pages-game-gallery.mjs';

function temporarySite(t) {
  const site = mkdtempSync(join(tmpdir(), 'kagura-gallery-'));
  t.after(() => rmSync(site, {recursive: true, force: true}));
  return site;
}
const section = (html, id) => html.split(/<section class="collection" id="/).find(part => part.startsWith(`${id}"`)) ?? '';

test('every catalog game has a thumbnail and an existing Pages build destination', () => {
  const games = galleryExamples(catalog);
  assert.deepEqual(games.map(game => game.id).sort(), catalog.filter(item => item.gallery).map(item => item.id).sort());
  for (const game of games) {
    assert.ok(game.gallery.description);
    assert.ok(game.gallery.thumbnailAlt);
    assert.ok(['2D', '3D'].includes(game.gallery.dimension));
    assert.ok(existsSync(new URL(`../assets/pages/thumbnails/${game.id}.jpg`, import.meta.url)), game.id);
    assert.ok(DEMO_PAGES.some(demo => demo.name === game.id) || game.gallery.playPath === 'studio/games/iron-yard/', game.id);
  }
});

test('the top page is a complete static list that works under a project subpath', t => {
  const site = temporarySite(t);
  emitGameGallery({site, catalog});
  const html = readFileSync(join(site, 'index.html'), 'utf8');
  assert.match(html, /lang="en"/);
  assert.doesNotMatch(html, /WebGPU only|require WebGPU|Chrome or Edge|undefined/i);
  assert.doesNotMatch(html, /<(script|canvas|iframe)\b/);
  assert.doesNotMatch(html, /(?:href|src)="\//);
  const games = section(html, 'games');
  const demos = section(html, 'demos');
  for (const game of galleryExamples(catalog)) {
    const [own, other] = game.kind === 'game' ? [games, demos] : [demos, games];
    assert.ok(own.includes(`href="./${game.gallery.playPath ?? `${game.id}/`}"`), game.id);
    assert.ok(own.includes(`src="./examples/thumbnails/${game.id}.jpg"`), game.id);
    assert.ok(!other.includes(`id="${game.id}"`), game.id);
    assert.ok(existsSync(join(site, `examples/thumbnails/${game.id}.jpg`)), game.id);
  }
  assert.ok(existsSync(join(site, 'examples/examples.css')));
});

test('each published example appears exactly once, in a listed group', () => {
  const html = renderLandingHtml({catalog, demos: DEMO_PAGES});
  const names = [...DEMO_PAGES, ...NATIVE_DEMOS].map(demo => demo.name);
  for (const name of names) assert.equal(html.split(`id="${name}"`).length, 2, name);
  const illustrated = new Set(galleryExamples(catalog).map(item => item.id));
  // An unknown group would silently drop the page from the list.
  for (const demo of DEMO_PAGES) assert.ok(illustrated.has(demo.name) || DEMO_GROUPS.includes(demo.group), demo.name);
  for (const demo of NATIVE_DEMOS) assert.ok(!html.includes(`href="./${demo.name}/"`), demo.name);
  assert.doesNotMatch(html, /gltf_viewer|obj_viewer|_authoring/);
});

test('the top page leads to Studio presets and the documentation', () => {
  const html = renderLandingHtml({catalog, demos: DEMO_PAGES});
  assert.match(html, /href="\.\/studio\/"/);
  assert.match(html, /href="\.\/studio\/\?mode=modeling&amp;model=kawaiko"/);
  assert.match(html, /href="\.\/studio\/\?example=model_assets"/);
  for (const [, file] of html.matchAll(/blob\/main\/(docs\/[^"]+)"/g))
    assert.ok(existsSync(new URL(`../${file}`, import.meta.url)), file);
  assert.match(html, /docs\/user\/getting_started_ja\.md/);
});

test('the former gallery URL forwards to the top page', t => {
  const site = temporarySite(t);
  emitGameGallery({site, catalog});
  const html = readFileSync(join(site, 'examples/index.html'), 'utf8');
  assert.match(html, /http-equiv="refresh" content="0; url=\.\.\/"/);
  assert.match(html, /<a href="\.\.\/">/);
});

test('Studio and IRON YARD link home only in the Pages build', t => {
  const studio = temporarySite(t);
  mkdirSync(join(studio, 'games/iron-yard'), {recursive: true});
  writeFileSync(join(studio, 'index.html'), '<head></head>');
  assert.throws(() => linkStudioToGallery(studio));
  writeFileSync(join(studio, 'index.html'), '<head></head>');
  writeFileSync(join(studio, 'games/iron-yard/index.html'), '<nav><button id="reset"></button></nav>');
  linkStudioToGallery(studio);
  assert.match(readFileSync(join(studio, 'index.html'), 'utf8'), /name="kagura-gallery" content="\.\.\/#studio"/);
  assert.match(readFileSync(join(studio, 'games/iron-yard/index.html'), 'utf8'), /href="\.\.\/\.\.\/\.\.\/#iron_yard"/);
});
