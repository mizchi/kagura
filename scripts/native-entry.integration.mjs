#!/usr/bin/env node
// Games for js and native, built with the native hooks, on the real GPU path.
// Needs a display and a GPU driver: xvfb-run -a node scripts/native-entry.integration.mjs
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { EXAMPLE_ROOT, REPO_ROOT, findExampleDir } from "./example-dirs.mjs";
import { buildNativeEntry } from "./native-entry.mjs";
import { buildCaptureConfig } from "./stage-capture-config.mjs";
import { diffPng } from "./vlmkit-png.mjs";

const out = mkdtempSync(join(tmpdir(), "kagura-native-entry-"));

function capture(example, binary, name, frames) {
  const config = join(out, "capture.txt");
  const request = join(out, "request.json");
  writeFileSync(config, `${buildCaptureConfig({ outDir: out, name, backend: "gpu" })}request_path=${request}\n`);
  writeFileSync(request, JSON.stringify({ width: 320, height: 240, frames, inputs: [] }));
  execFileSync(binary, [], {
    cwd: findExampleDir(example, [EXAMPLE_ROOT.examples]),
    env: { ...process.env, KAGURA_CAPTURE_CONFIG: config },
    timeout: 30000,
    stdio: ["ignore", "inherit", "inherit"],
  });
  return join(out, `${name}.png`);
}

try {
  // The atlas goes through web_runtime_hooks. A white frame means that it did
  // not reach the native renderer.
  const sprite = buildNativeEntry(findExampleDir("sprite_anim", [EXAMPLE_ROOT.examples]));
  for (const [index, cell] of ["red", "green", "blue", "yellow"].entries()) {
    const frame = capture("sprite_anim", sprite, cell, 5 + index * 15);
    const baseline = join(REPO_ROOT, "e2e/frame-vrt-snapshots", `sprite_anim.${cell}.png`);
    assert.equal(diffPng(frame, baseline).diffPixels, 0, `sprite_anim ${cell}`);
  }
  console.log("native entry: a js and native game draws its atlas on the GPU");
} finally {
  rmSync(out, { recursive: true, force: true });
}
