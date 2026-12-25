// Opens a local page for the work that needs a browser. The page is served from
// this process, pose detection runs in it, and it cannot reach the network.
import { readFile } from "node:fs/promises";
import { createRequire } from "node:module";
import { basename, dirname, resolve } from "node:path";

import { chromium } from "@playwright/test";
import type { Page } from "@playwright/test";
import { build } from "esbuild";

const require = createRequire(import.meta.url);
const ORIGIN = "http://motion.localhost";

/**
 * Run `work(page, share)` in a page. `share(path)` gives the URL under which
 * the page can read that file. `poseModel` may be null when only drawing.
 */
export async function withPage<T>(
  poseModel: string | null,
  work: (page: Page, share: (path: string) => string) => Promise<T>,
): Promise<T> {
  const bundle = await build({
    entryPoints: [resolve(import.meta.dirname, "motion-page.ts")],
    bundle: true,
    format: "esm",
    write: false,
    logLevel: "warning",
  });
  const wasm = resolve(dirname(require.resolve("@mediapipe/tasks-vision")), "wasm");
  const shared = new Map<string, string>();
  const share = (path: string) => {
    const url = `/files/${shared.size}-${encodeURIComponent(basename(path))}`;
    shared.set(url, path);
    return url;
  };
  const browser = await chromium.launch({ args: ["--enable-unsafe-swiftshader"] });
  try {
    const page = await browser.newPage();
    page.setDefaultTimeout(0);
    await page.route("**/*", async (route) => {
      const { origin, pathname } = new URL(route.request().url());
      // MediaPipe reports usage to its maker unless this stops it.
      if (origin !== ORIGIN) return route.abort();
      if (pathname === "/") {
        return route.fulfill({
          contentType: "text/html",
          body: '<!doctype html><script type="module" src="/page.js"></script>',
        });
      }
      if (pathname === "/page.js") {
        return route.fulfill({ contentType: "text/javascript", body: bundle.outputFiles[0].text });
      }
      const path = pathname.startsWith("/wasm/")
        ? resolve(wasm, basename(pathname))
        : pathname === "/pose.task"
          ? poseModel
          : shared.get(pathname);
      if (!path) return route.fulfill({ status: 404 });
      const contentType = /\.js$/.test(path)
        ? "text/javascript"
        : /\.wasm$/.test(path)
          ? "application/wasm"
          : "application/octet-stream";
      return route.fulfill({ contentType, body: await readFile(path) });
    });
    await page.goto(`${ORIGIN}/`);
    await page.waitForFunction(() => typeof window.startDetection === "function");
    return await work(page, share);
  } finally {
    await browser.close();
  }
}
