// Replay the first light attack through the sample's actual input, update and draw.
import assert from 'node:assert/strict';
import { mkdirSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { renderHeadlessFrame } from '../../../../assets/web/kagura-headless-frame.js';
import { prepareMoonDeps } from '../../../../scripts/prepare-moon-deps.mjs';
import { prepareBundle } from '../../../../scripts/render-frame.mjs';
import { diffPng } from '../../../../scripts/vlmkit-png.mjs';

const gameDir = resolve(import.meta.dirname, '..');
const out = resolve(gameDir, '../../../output/belt_action/impact');
mkdirSync(out, { recursive: true });
prepareMoonDeps(gameDir);
const { bundlePath } = prepareBundle('belt_action');
const inputs = Array.from({ length: 67 }, (_, i) => ({
  keys: i === 0 ? [13] : i < 55 ? [68] : [74], // Enter, approach, strike
}));
const states = {};
for (const [name, frames] of [['startup', 58], ['contact', 60], ['hold', 64], ['release', 67]]) {
  const frame = await renderHeadlessFrame(bundlePath, { inputs, frames });
  assert.equal(frame.skippedCommands, 0);
  assert.ok(frame.drawnTriangles > 0);
  const s = JSON.parse(frame.uiSnapshot.state);
  states[name] = { frames, tick: s.tick, age: s.player.age, hits: s.hits, hitStop: s.hitStop, sound: s.sound };
  writeFileSync(resolve(out, name + '.png'), frame.png);
}
assert.equal(states.startup.hits, 0);
assert.equal(states.contact.hits, 1);
assert.equal(states.contact.sound, 'hit');
assert.ok(states.contact.hitStop > states.hold.hitStop && states.hold.hitStop > 0);
assert.equal(states.contact.age, states.hold.age);
assert.equal(states.contact.tick, states.hold.tick);
assert.ok(states.release.tick > states.hold.tick);
const diff = diffPng(resolve(out, 'contact.png'), resolve(out, 'hold.png'));
assert.ok(diff.diffPixels > 0);
const report = { states, diffPixels: diff.diffPixels, totalPixels: diff.totalPixels };
writeFileSync(resolve(out, 'report.json'), JSON.stringify(report, null, 2) + '\n');
console.log(report);
