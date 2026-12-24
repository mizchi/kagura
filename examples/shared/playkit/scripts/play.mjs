#!/usr/bin/env node

/**
 * Play one of the playkit games without a browser and look at the result.
 *
 *   node examples/shared/playkit/scripts/play.mjs tower_defense \
 *     "click start" "at 300 200" "wait 120" --out output/play/td.png
 *
 * Each argument is one line of the script `script.mbt` reads: click, at, drag,
 * hover, key, hold, wait. The clicks go through the game's own hit testing, so
 * a line naming a missing, disabled or covered button is an error here.
 *
 * Writes the last frame as a PNG and its UI snapshot beside it, and prints the
 * game's own state JSON. `--spots` also prints what can be clicked now.
 * `--store file.json` starts from the saves in that file and writes them back,
 * so a long game can be continued.
 */

import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { parseArgs } from "node:util";

import { renderHeadlessFrame } from "../../../../assets/web/kagura-headless-frame.js";
import { prepareBundle } from "../../../../scripts/render-frame.mjs";

const REPO_ROOT = resolve(import.meta.dirname, "../../../..");

const { values, positionals } = parseArgs({
  allowPositionals: true,
  options: {
    out: { type: "string" },
    seed: { type: "string", default: "1" },
    spots: { type: "boolean", default: false },
    store: { type: "string" },
    "no-build": { type: "boolean", default: false },
  },
});
const [name, ...script] = positionals;
if (name == null) {
  console.error('usage: play.mjs <example> [script line ...] [--out file.png] [--seed n] [--store file.json] [--spots] [--no-build]');
  process.exit(2);
}

globalThis.__playkitScript = script;
globalThis.__playkitSeed = Number(values.seed);
globalThis.__playkitErrors = [];
globalThis.__playkitStore =
  values.store && existsSync(values.store) ? JSON.parse(readFileSync(values.store, "utf8")) : {};

const { bundlePath } = prepareBundle(name, { build: !values["no-build"] });
const frame = await renderHeadlessFrame(bundlePath, { frames: Math.max(1, script.length) });

const png = resolve(values.out ?? join(REPO_ROOT, "output", "play", `${name}.png`));
mkdirSync(dirname(png), { recursive: true });
writeFileSync(png, frame.png);
if (frame.uiSnapshotJson != null) {
  writeFileSync(png.replace(/\.png$/, "") + ".snapshot.json", frame.uiSnapshotJson);
}
if (values.store) writeFileSync(values.store, `${JSON.stringify(globalThis.__playkitStore, null, 1)}\n`);
console.log(JSON.stringify(globalThis.playkit.state(), null, 1));
if (values.spots) {
  for (const spot of globalThis.playkit.spots()) {
    console.log(`${spot.enabled ? " " : "x"} ${spot.id}  ${spot.x},${spot.y} ${spot.w}x${spot.h}`);
  }
}
console.log(`${png}  ${frame.drawnTriangles} triangles, ${frame.drawCommands} commands`);
for (const message of globalThis.__playkitErrors) console.error(`script: ${message}`);
process.exit(globalThis.__playkitErrors.length > 0 ? 1 : 0);
