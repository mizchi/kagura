import {cpSync, mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {DEMO_GROUPS, DEMO_PAGES, NATIVE_DEMOS} from './web-demo-data.mjs';

const ASSETS = new URL('../assets/pages/', import.meta.url);
const REPOSITORY = 'https://github.com/mizchi/kagura';
const DOCS = `${REPOSITORY}/blob/main/docs/user`;
const escape = value => String(value).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

// Catalog owns presentation metadata; this build-time template performs no runtime loading.
export function galleryExamples(catalog) {
  return catalog.filter(item => item.gallery).sort((a, b) => a.gallery.order - b.gallery.order);
}

/** The site root is the only list of examples. `/examples/` keeps old links alive. */
export function emitGameGallery({site, catalog, demos = DEMO_PAGES}) {
  const destination = join(site, 'examples');
  mkdirSync(join(destination, 'thumbnails'), {recursive: true});
  cpSync(new URL('examples.css', ASSETS), join(destination, 'examples.css'));
  for (const game of galleryExamples(catalog)) {
    // Missing screenshots must fail the build instead of publishing broken cards.
    cpSync(new URL(`thumbnails/${game.id}.jpg`, ASSETS), join(destination, 'thumbnails', `${game.id}.jpg`));
  }
  writeFileSync(join(site, 'index.html'), renderLandingHtml({catalog, demos}));
  writeFileSync(join(destination, 'index.html'), renderRedirect('../'));
}

/** Studio and IRON YARD also run outside Pages, so only the Pages build knows their way home. */
export function linkStudioToGallery(studio) {
  edit(join(studio, 'index.html'), '</head>', html => `<meta name="kagura-gallery" content="../#studio">\n${html}`);
  edit(join(studio, 'games/iron-yard/index.html'), '<button id="reset"', html =>
    `<a href="../../../#iron_yard" target="_top">← Gallery</a>${html}`);
}

function edit(path, anchor, replace) {
  const html = readFileSync(path, 'utf8');
  if (html.split(anchor).length !== 2) throw new Error(`${path}: expected exactly one ${anchor}`);
  writeFileSync(path, html.replace(anchor, replace));
}

function renderRedirect(target) {
  return `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>Kagura Playground</title>
  <link rel="canonical" href="${target}">
  <script>location.replace(${JSON.stringify(target)} + location.hash)</script>
  <meta http-equiv="refresh" content="0; url=${target}">
</head>
<body><p>The gallery has moved to the <a href="${target}">Kagura Playground top page</a>.</p></body>
</html>
`;
}

export function renderLandingHtml({catalog, demos = DEMO_PAGES}) {
  const items = galleryExamples(catalog);
  const games = items.filter(item => item.kind === 'game');
  const featured = items.filter(item => item.kind === 'demo');
  const illustrated = new Set(items.map(item => item.id));
  const editable = new Set(catalog.map(item => item.id));
  const features = demos.filter(demo => !illustrated.has(demo.name));
  const demoCount = featured.length + features.length;
  const groups = DEMO_GROUPS.map(group => [group, features.filter(demo => demo.group === group)]).filter(([, list]) => list.length);
  const categories = [
    ['games', 'Games', games.length],
    ['demos', 'Technical Demos', demoCount],
    ['studio', 'Studio'],
    ['docs', 'Documentation'],
  ];
  return `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
  <meta name="description" content="Games and technical demos built with Kagura, a MoonBit game engine. Play them in the browser, open them in Studio, or read the source.">
  <meta name="color-scheme" content="dark">
  <title>Kagura Playground | Games, Demos &amp; Studio</title>
  <link rel="stylesheet" href="./examples/examples.css">
</head>
<body>
  <a class="skip-link" href="#examples">Skip to examples</a>
  <header class="site-header">
    <a class="brand" href="./"><span class="brand-mark" aria-hidden="true">K</span>KAGURA <span class="brand-sub">PLAYGROUND</span></a>
    <nav aria-label="Main navigation">
      <a href="./studio/">Studio</a>
      <a href="${DOCS}/getting_started.md">Docs</a>
      <a href="${REPOSITORY}">GitHub</a>
    </nav>
  </header>
  <main id="examples">
    <section class="intro" aria-labelledby="gallery-title">
      <h1 id="gallery-title">Kagura Playground</h1>
      <p class="intro-copy">Kagura is a 2D and 3D game engine written in MoonBit. The games and demos below run in the browser, except those listed as desktop only.</p>
      <nav class="collection-nav" aria-label="Sections">
        ${categories.map(([id, title, count]) => `<a href="#${id}">${title}${count === undefined ? '' : ` <span>${count}</span>`}</a>`).join('\n        ')}
      </nav>
    </section>
    <section class="collection" id="games" aria-labelledby="heading-games">
      <div class="section-heading"><h2 id="heading-games">Games</h2><p>Games with combat, exploration, and progression.</p></div>
      <div class="game-grid">${games.map((game, index) => renderCard(game, index < 3)).join('\n')}</div>
    </section>
    <span id="technical-demos"></span><!-- Fragment used by links to the previous site. -->
    <section class="collection" id="demos" aria-labelledby="heading-demos">
      <div class="section-heading"><h2 id="heading-demos">Technical Demos</h2><p>Small examples of individual engine features.</p></div>
      <div class="game-grid">${featured.map(game => renderCard(game, false)).join('\n')}</div>
      ${groups.map(([group, list]) => `<section class="demo-group" aria-labelledby="group-${slug(group)}">
        <h3 id="group-${slug(group)}">${escape(group)}</h3>
        <div class="demo-grid">${list.map(demo => renderDemo(demo, editable.has(demo.name))).join('\n')}</div>
      </section>`).join('\n      ')}
      <section class="demo-group" aria-labelledby="group-desktop">
        <h3 id="group-desktop">Desktop only</h3>
        <p class="group-note">These examples use the native renderer and do not run in the browser. Clone the repository and run the command shown.</p>
        <div class="demo-grid">${NATIVE_DEMOS.map(renderNativeDemo).join('\n')}</div>
      </section>
    </section>
    <section class="collection" id="studio" aria-labelledby="heading-studio">
      <div class="section-heading"><h2 id="heading-studio">Studio</h2><p>Edit scenes, models and animations in the browser.</p></div>
      <div class="demo-grid">
        ${renderLinkCard('./studio/', 'Kagura Studio', 'The scene editor. Open any example from its Examples menu.')}
        ${renderLinkCard('./studio/?mode=modeling&model=kawaiko', 'Model kawaiko', 'Start the 3D modeling editor with the editable kawaiko model.')}
        ${renderLinkCard('./studio/?example=model_assets', 'Model Assets', 'Preview the bundled GLB, glTF and OBJ models.')}
      </div>
    </section>
    <section class="collection" id="docs" aria-labelledby="heading-docs">
      <div class="section-heading"><h2 id="heading-docs">Documentation</h2><p>Guides for building your own game. Hosted on GitHub.</p></div>
      <div class="demo-grid">
        ${renderLinkCard(`${DOCS}/getting_started.md`, 'Getting started', 'Install the toolchain and create a project. Also in <a href="' + DOCS + '/getting_started_ja.md">Japanese</a>.')}
        ${renderLinkCard(`${DOCS}/tutorials.md`, 'Tutorials', 'Build small games step by step. Also in <a href="' + DOCS + '/tutorials_ja.md">Japanese</a>.')}
        ${renderLinkCard(`${DOCS}/api_guide.md`, 'API guide', 'The main packages and how they fit together. Also in <a href="' + DOCS + '/api_guide_ja.md">Japanese</a>.')}
        ${renderLinkCard(`${DOCS}/module_catalog_ja.md`, 'Module catalog', 'Find a package by what you want to build. In Japanese.')}
      </div>
    </section>
  </main>
  <footer><span>KAGURA / MoonBit Game Engine</span><a href="${REPOSITORY}/tree/main/examples">Example source code</a></footer>
</body>
</html>
`;
}

const slug = value => value.toLowerCase().replace(/[^a-z0-9]+/g, '-');
const studioLink = (id, title) => `<a class="source-link" href="./studio/?example=${escape(id)}" aria-label="Open ${escape(title)} in Studio">Studio</a>`;
const sourceLink = (href, title) => `<a class="source-link" href="${escape(href)}" aria-label="Source code for ${escape(title)}">Source</a>`;

function renderCard(game, eager) {
  const {gallery} = game;
  const playHref = `./${gallery.playPath ?? `${game.id}/`}`;
  const action = game.kind === 'game' ? 'Play' : 'Open';
  return `<article class="game-card" id="${escape(game.id)}" aria-labelledby="title-${escape(game.id)}">
    <a class="thumbnail-link" href="${escape(playHref)}" tabindex="-1">
      <img src="./examples/thumbnails/${escape(game.id)}.jpg" alt="${escape(gallery.thumbnailAlt)}" width="960" height="600" loading="${eager ? 'eager' : 'lazy'}" decoding="async">
      <span class="image-label">${escape(gallery.dimension)} / ${escape(gallery.genre)}</span>
    </a>
    <div class="card-body">
      <h3 id="title-${escape(game.id)}"><a href="${escape(playHref)}">${escape(game.title)}</a></h3>
      <p class="description">${escape(gallery.description)}</p>
      <p class="input">${escape(gallery.input)}</p>
      <div class="card-actions"><a class="play-link" href="${escape(playHref)}" aria-label="${action} ${escape(game.title)}">${game.kind === 'game' ? 'Play game' : 'Open demo'}</a><span class="card-links">${studioLink(game.id, game.title)}${sourceLink(`${REPOSITORY}/tree/main/examples/${game.category}/${game.id}`, game.title)}</span></div>
    </div>
  </article>`;
}

function renderDemo(demo, editable) {
  const href = `./${demo.name}/`;
  return `<article class="demo-card" id="${escape(demo.name)}">
    <h4><a href="${escape(href)}">${escape(demo.title)}</a></h4>
    <p class="description">${escape(demo.summary)}</p>
    <p class="input">${escape(demo.controls[0])}</p>
    <div class="card-links"><a class="source-link open-link" href="${escape(href)}" aria-label="Open ${escape(demo.title)}">Open demo</a>${editable ? studioLink(demo.name, demo.title) : ''}${sourceLink(demo.githubHref, demo.title)}</div>
  </article>`;
}

function renderNativeDemo(demo) {
  return `<article class="demo-card" id="${escape(demo.name)}">
    <h4>${escape(demo.title)}</h4>
    <p class="description">${escape(demo.summary)}</p>
    <code>just run-native ${escape(demo.name)}</code>
    <div class="card-links">${sourceLink(demo.githubHref, demo.title)}</div>
  </article>`;
}

// `body` is trusted markup written in this file.
function renderLinkCard(href, title, body) {
  return `<article class="demo-card"><h3><a href="${escape(href)}">${escape(title)}</a></h3><p class="description">${body}</p></article>`;
}
