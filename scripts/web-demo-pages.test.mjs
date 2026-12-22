import test from "node:test";
import assert from "node:assert/strict";

import {
  getDemoPage,
  renderDemoHtml,
  renderLoaderModule,
} from "./web-demo-pages.mjs";
import { DEMO_PAGES } from "./web-demo-data.mjs";

test("demo page includes responsive layout and control guidance", () => {
  const html = renderDemoHtml({
    demo: getDemoPage("particle_demo"),
    scriptTag: '<script type="module" src="./loader.js?v=test"></script>',
  });

  assert.match(html, /name="viewport"/i);
  assert.match(html, /Controls/i);
  assert.match(html, /Gallery/i);
  assert.match(html, /stage-canvas/);
  assert.doesNotMatch(html, /WebGPU only|require WebGPU|Chrome or Edge/i);
});

test("loader tells users that browser demos are WebGPU only", () => {
  const moduleCode = renderLoaderModule({
    fontEntries: [],
    scriptPath: "./survivor.js?v=test",
    libPrefix: "../lib",
  });

  assert.match(moduleCode, /WebGPU only/i);
});

test("every game opens in fullscreen presentation with reachable display controls", () => {
  for (const demo of DEMO_PAGES.filter(demo => demo.sourcePath.startsWith('examples/games/'))) {
    const html = renderDemoHtml({ demo, scriptTag: '' });
    assert.match(html, /data-kagura-presentation="fullscreen"/, demo.name);
    assert.match(html, /id="fullscreen"[^>]*type="button"/, demo.name);
    assert.match(html, /data-kagura-overlay/, demo.name);
    assert.doesNotMatch(html, /class="hero"|class="stage-panel"/, demo.name);
  }
});

test("Ember Ascent scales its pixel font without smoothing other games", () => {
  const cardGame = renderDemoHtml({demo: getDemoPage('card_game'), scriptTag: ''});
  assert.match(cardGame, /image-rendering:\s*pixelated/);
  const otherGame = renderDemoHtml({demo: getDemoPage('survivor'), scriptTag: ''});
  assert.doesNotMatch(otherGame, /image-rendering:\s*pixelated/);
});

test("every demo page shows a link home outside the collapsed guide", () => {
  for (const demo of DEMO_PAGES) {
    const html = renderDemoHtml({ demo, scriptTag: "", homeHref: `../#${demo.name}`, homeLabel: "Gallery" });
    const visible = html.replace(/<details[\s\S]*?<\/details>/g, "");
    assert.match(visible, new RegExp(`<a[^>]*href="\\.\\./#${demo.name}"`), demo.name);
  }
});
