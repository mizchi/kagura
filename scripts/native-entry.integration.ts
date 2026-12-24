#!/usr/bin/env node
// Games for js and native, built with the native hooks, on the real GPU path.
// Needs a display and a GPU driver: xvfb-run -a node scripts/native-entry.integration.ts
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { PNG } from "pngjs";
import { EXAMPLE_ROOT, REPO_ROOT, findExampleDir } from "./example-dirs.ts";
import { buildNativeEntry } from "./native-entry.ts";
import { buildCaptureConfig } from "./stage-capture-config.ts";
import { diffPng } from "./vlmkit-png.ts";

const out = mkdtempSync(join(tmpdir(), "kagura-native-entry-"));

function capture(example: string, binary: string, name: string, frames: number, state?: string) {
  const config = join(out, "capture.txt");
  const request = join(out, "request.json");
  writeFileSync(config, `${buildCaptureConfig({ outDir: out, name, backend: "gpu" })}request_path=${request}\n`);
  writeFileSync(request, JSON.stringify({ width: 320, height: 240, frames, inputs: [], initial_state: state }));
  execFileSync(binary, [], {
    cwd: findExampleDir(example, [EXAMPLE_ROOT.examples])!,
    env: { ...process.env, KAGURA_CAPTURE_CONFIG: config },
    timeout: 30000,
    stdio: ["ignore", "inherit", "inherit"],
  });
  return join(out, `${name}.png`);
}

try {
  // The atlas goes through web_runtime_hooks. A white frame means that it did
  // not reach the native renderer.
  const sprite = buildNativeEntry(findExampleDir("sprite_anim", [EXAMPLE_ROOT.examples])!);
  for (const [index, cell] of ["red", "green", "blue", "yellow"].entries()) {
    const frame = capture("sprite_anim", sprite, cell, 5 + index * 15);
    const baseline = join(REPO_ROOT, "e2e/frame-vrt-snapshots", `sprite_anim.${cell}.png`);
    assert.equal(diffPng(frame, baseline).diffPixels, 0, `sprite_anim ${cell}`);
  }
  console.log("native entry: a js and native game draws its atlas on the GPU");

  // 3D with shadow and post effect passes, whose meshes are registered.
  const hunter = buildNativeEntry(findExampleDir("hacknslash_3d", [EXAMPLE_ROOT.examples])!);
  const frame = capture("hacknslash_3d", hunter, "hunter", 60, "playing");
  const { skipped_commands: skipped } = JSON.parse(readFileSync(join(out, "hunter.summary.txt"), "utf8"));
  assert.equal(skipped, 0, "hacknslash_3d draws every command");
  const { width, height, data } = PNG.sync.read(readFileSync(frame));
  // The floor covers the middle of the frame. Without 3D only the clear color of
  // the corner is there.
  const pixel = (x: number, y: number) => data.readUInt32BE((y * width + x) * 4);
  let covered = 0;
  for (let y = height >> 2; y < (height * 3) >> 2; y++) {
    for (let x = width >> 2; x < (width * 3) >> 2; x++) covered += Number(pixel(x, y) !== pixel(0, 0));
  }
  const share = covered / ((width / 2) * (height / 2));
  assert.ok(share > 0.95, `the dungeon of hacknslash_3d covers ${share} of the middle`);
  console.log("native entry: a 3D game draws its scene on the GPU");
} finally {
  rmSync(out, { recursive: true, force: true });
}
