import { renderHunterPage } from "../examples/games/hacknslash_3d/web/page.mjs";
import { existsSync, readdirSync, statSync } from "node:fs";
import { join } from "node:path";
import {renderWebRuntimeImportMap} from './web-runtime-assets.ts';
import {DEMO_PAGES, GITHUB_BLOB_ROOT, type DemoPage} from './web-demo-data.ts';

/** A font to load before the game: the path the game asks for, and its URL. */
export type FontEntry = [key: string, url: string];

export interface LoaderOptions {
  fontEntries: FontEntry[];
  scriptPath: string;
  libPrefix: string;
}

export interface DemoHtmlOptions {
  demo: DemoPage;
  scriptTag: string;
  homeHref?: string;
  homeLabel?: string;
  libPrefix?: string;
}

const DEMO_PAGE_MAP = new Map(DEMO_PAGES.map((demo) => [demo.name, demo]));

export function getDemoPage(name: string) {
  const demo = DEMO_PAGE_MAP.get(name);
  if (!demo) {
    throw new Error(`Unknown demo: ${name}`);
  }
  return demo;
}

export function resolveDemoPage(name: string): DemoPage {
  if (DEMO_PAGE_MAP.has(name)) {
    return getDemoPage(name);
  }
  const sourcePath = resolveExampleSourcePath(name);
  const title = humanizeName(name);
  return {
    name,
    title,
    group: "Local Example",
    summary: "Local example build for development.",
    start: "Open the stage and use the controls implemented in source.",
    controls: [
      "Open the example source for control details",
    ],
    tags: ["Local"],
    sourcePath,
    githubHref: `${GITHUB_BLOB_ROOT}/${sourcePath}`,
  };
}

function resolveExampleSourcePath(name: string) {
  if (name.endsWith("_studio")) {
    return `editor/effect-studio/examples/${name}/src`;
  }
  if (name.endsWith("_authoring")) {
    return `editor/modeling3d/examples/${name}/src`;
  }
  const examplesRoot = "examples";
  if (existsSync(examplesRoot)) {
    for (const category of readdirSync(examplesRoot)) {
      const categoryPath = join(examplesRoot, category);
      if (!statSync(categoryPath).isDirectory()) continue;
      if (
        existsSync(join(categoryPath, name, "moon.mod.json")) ||
        existsSync(join(categoryPath, name, "moon.mod"))
      ) {
        return `examples/${category}/${name}/src`;
      }
    }
  }
  return `examples/${name}/src`;
}

export function detectFontEntries(exampleDir: string) {
  const assetsDir = join(exampleDir, "assets");
  if (!existsSync(assetsDir)) {
    return [];
  }
  return readdirSync(assetsDir)
    .filter((file) => file.endsWith(".ttf") || file.endsWith(".otf"))
    .sort()
    .map((file): FontEntry => [`assets/${file}`, `./assets/${file}`]);
}

export function renderLoaderModule({ fontEntries, scriptPath, libPrefix }: LoaderOptions) {
  const fontSnippet = fontEntries.length > 0
    ? `  await loadFonts(${JSON.stringify(fontEntries)});\n`
    : "";
  return `import { initWebGPU, setupGlobalState, loadFonts, loadGameScript, showStartupError } from "${libPrefix}/kagura-init.js";
import { installAudioHelpers } from "${libPrefix}/kagura-audio.js";
import { installGfxHelpers } from "${libPrefix}/kagura-gfx.js";

async function init() {
  const result = await initWebGPU("#app");
  if (!result) {
    showStartupError(
      "#app",
      "WebGPU only demo",
      "Kagura browser demos currently require WebGPU.",
    );
    return;
  }
  setupGlobalState(result.canvas, result.device, result.format, result.context);
  installAudioHelpers();
  installGfxHelpers();
${fontSnippet}  try {
    await loadGameScript(${JSON.stringify(scriptPath)});
  } catch (e) {
    showStartupError(
      "#app",
      "Failed to load game script",
      e && e.message ? e.message : String(e),
    );
  }
}

init().catch((e) => {
  showStartupError(
    "#app",
    "Unexpected runtime error",
    e && e.message ? e.message : String(e),
  );
});
`;
}

export function renderDemoHtml({
  demo,
  scriptTag,
  homeHref = "../",
  homeLabel = "Gallery",
  libPrefix = "../lib",
}: DemoHtmlOptions) {
  if (demo.name === "hacknslash_3d") return renderHunterPage({ scriptTag, homeHref, homeLabel, libPrefix });
  const controlsHtml = demo.controls.map((control) => `<li>${escapeHtml(control)}</li>`).join('');
  return `<!doctype html>
<html lang="ja">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
  <title>${escapeHtml(demo.title)} - Kagura</title>${demo.icon ? `\n  <link rel="icon" href="${escapeAttr(demo.icon)}">` : ''}
  <style>
    :root { color-scheme: dark; font: 14px system-ui, sans-serif; color: #eef4ff; background: #08101a; }
    * { box-sizing: border-box; }
    html, body { width: 100%; height: 100%; }
    body { margin: 0; min-height: 100dvh; overflow: hidden; }
    .stage-canvas { display: block; background: #000; touch-action: none; ${demo.pixelArt ? 'image-rendering: pixelated;' : ''} }
    .presentation-tools { position: fixed; inset: 0 0 auto; height: 48px; z-index: 10;
      display: flex; align-items: center; justify-content: space-between; gap: 8px;
      padding: 4px max(8px, env(safe-area-inset-right)) 4px max(8px, env(safe-area-inset-left));
      background: #101b2a; border-bottom: 1px solid #304357; }
    .page-heading { display: flex; align-items: center; gap: 12px; min-width: 0; }
    .home-link { flex-shrink: 0; padding: 8px 4px; color: #a2e2ff; text-decoration: none; }
    .home-link:hover { text-decoration: underline; }
    .game-title { margin: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-size: 15px; }
    .tool-actions { display: flex; align-items: center; gap: 8px; flex-shrink: 0; }
    button, summary { min-height: 36px; border: 1px solid #536c83; border-radius: 6px;
      background: #203246; padding: 8px 12px; color: #eef4ff; font: inherit; cursor: pointer; }
    :focus-visible { outline: 2px solid #ffe082; outline-offset: 2px; }
    details > summary { list-style: none; }
    details > summary::-webkit-details-marker { display: none; }
    details:not([open]) .guide { display: none; }
    .guide { position: absolute; right: 8px; top: 48px; width: min(400px, calc(100vw - 16px));
      max-height: calc(100dvh - 64px); overflow: auto; padding: 20px; border: 1px solid #536c83;
      border-radius: 8px; background: #101b2a; box-shadow: 0 12px 32px #0008; line-height: 1.6; }
    .guide h2 { margin: 0; font-size: 17px; }
    .guide p { color: #b7c8da; }
    .guide ul { padding-left: 20px; }
    .guide a { color: #a2e2ff; }
    #display-status { margin: 0; color: #ffe082; }
  </style>
</head>
<body>
  <canvas id="app" class="stage-canvas" width="${demo.width || 320}" height="${demo.height || 240}"
    data-kagura-presentation="fullscreen" data-kagura-inset-top="48" tabindex="0"
    aria-label="${escapeAttr(demo.title)} ゲーム画面"></canvas>
  <nav class="presentation-tools" data-kagura-overlay aria-label="表示と操作">
    <div class="page-heading">
      <a class="home-link" href="${escapeAttr(homeHref)}"><span aria-hidden="true">←</span> ${escapeHtml(homeLabel)}</a>
      <h1 class="game-title">${escapeHtml(demo.title)}</h1>
    </div>
    <div class="tool-actions">
      <button id="fullscreen" type="button" aria-pressed="false">全画面</button>
      <details id="game-guide"><summary>操作ガイド</summary><section class="guide">
        <h2>Controls</h2>
        <p>${escapeHtml(demo.summary)}</p>
        <p>${escapeHtml(demo.start)}</p>
        <ul>${controlsHtml}</ul>
        <p><a href="${escapeAttr(demo.githubHref)}">Source</a></p>
        <p id="display-status" role="status"></p>
      </section></details>
    </div>
  </nav>
  <script>
    const canvas = document.querySelector('#app');
    const tools = document.querySelector('.presentation-tools');
    const fullscreen = document.querySelector('#fullscreen');
    const guide = document.querySelector('#game-guide');
    const status = document.querySelector('#display-status');
    canvas.addEventListener('contextmenu', event => event.preventDefault());
    for (const type of ['mousedown', 'mouseup', 'pointerdown', 'pointerup', 'touchstart', 'touchend', 'keydown', 'keyup']) {
      tools.addEventListener(type, event => event.stopPropagation());
    }
    fullscreen.addEventListener('click', async () => {
      try {
        const entered = document.fullscreenElement ? (await document.exitFullscreen(), true)
          : await globalThis.__kaguraPresentation?.requestFullscreen();
        status.textContent = entered ? '' : 'このブラウザでは全画面表示を使用できません。';
        if (!entered) guide.open = true;
      } catch {
        status.textContent = '全画面表示を開始できませんでした。';
        guide.open = true;
      }
      canvas.focus({preventScroll: true});
    });
    document.addEventListener('fullscreenchange', () => {
      fullscreen.textContent = document.fullscreenElement ? '全画面を終了' : '全画面';
      fullscreen.setAttribute('aria-pressed', String(Boolean(document.fullscreenElement)));
    });
    document.addEventListener('pointerdown', event => {
      if (guide.open && !tools.contains(event.target)) guide.open = false;
    });
    guide.addEventListener('keydown', event => {
      if (event.key === 'Escape') { guide.open = false; canvas.focus({preventScroll: true}); }
    });
  </script>
  ${renderWebRuntimeImportMap(libPrefix)}
  ${scriptTag}
</body>
</html>
`;
}

function humanizeName(name: string) {
  return name
    .split("_")
    .map((part) => part.charAt(0).toUpperCase() + part.slice(1))
    .join(" ");
}

function escapeHtml(value: string) {
  return String(value)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

function escapeAttr(value: string) {
  return escapeHtml(value);
}
