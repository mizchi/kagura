#!/usr/bin/env node

/**
 * Play one of the playkit games in a real browser through real mouse events.
 *
 *   node examples/shared/playkit/scripts/browser-check.mjs http://127.0.0.1:8080/ \
 *     "click start" "at 512 168" "wait 60" --out output/play/browser.png
 *
 * The page must already be served (`just dev <example>`). The lines are the ones
 * `play.mjs` takes. Prints the state JSON and fails on page errors or on a line
 * that could not be played. The image is the canvas read back from WebGPU.
 */

import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname } from "node:path";
import { parseArgs } from "node:util";

import { chromium } from "@playwright/test";

import { installStore, playInPage, readGameFrame } from "./browser.mjs";

const { values, positionals } = parseArgs({
  allowPositionals: true,
  options: {
    out: { type: "string" },
    store: { type: "string" },
    width: { type: "string", default: "1280" },
    height: { type: "string", default: "800" },
  },
});
const [url, ...script] = positionals;
if (url == null) {
  console.error("usage: browser-check.mjs <url> [line ...] [--out page.png] [--store file.json] [--width n] [--height n]");
  process.exit(2);
}

const browser = await chromium.launch({
  channel: process.env.KAGURA_PLAYWRIGHT_CHROMIUM_PATH ? undefined : "chromium",
  executablePath: process.env.KAGURA_PLAYWRIGHT_CHROMIUM_PATH || undefined,
  args: [
    "--enable-unsafe-webgpu",
    ...(process.env.KAGURA_PLAYWRIGHT_CHROMIUM_ARGS ?? "").split(/\s+/).filter(Boolean),
  ],
});
const problems = [];
try {
  const page = await browser.newPage({
    viewport: { width: Number(values.width), height: Number(values.height) },
  });
  page.on("pageerror", (error) => problems.push(`page error: ${error.message}`));
  page.on("console", (message) => {
    if (message.type() !== "error" || /favicon/.test(message.location().url)) return;
    problems.push(`console: ${message.text()} ${message.location().url}`);
  });
  if (values.store) await installStore(page, JSON.parse(readFileSync(values.store, "utf8")));
  await page.goto(url);
  try {
    await playInPage(page, script);
  } catch (error) {
    problems.push(error.message);
  }
  console.log(JSON.stringify(await page.evaluate(() => globalThis.playkit?.state()), null, 1));
  if (values.out) {
    mkdirSync(dirname(values.out), { recursive: true });
    const type = /\.jpe?g$/.test(values.out) ? "image/jpeg" : "image/png";
    try {
      writeFileSync(values.out, await readGameFrame(page, { type, quality: 0.85 }));
    } catch (error) {
      problems.push(`${values.out}: ${error.message}`);
    }
  }
} finally {
  await browser.close();
}
for (const problem of problems) console.error(problem);
process.exit(problems.length > 0 ? 1 : 0);
