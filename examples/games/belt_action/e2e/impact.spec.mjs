import { test, expect } from '@playwright/test';

test('the attack cues have an audible onset and end inside their hit stop', async ({ page }) => {
  await page.goto('/');
  const renders = await page.evaluate(async () => {
    const { playCue } = await import('/assets/host.mjs');
    const result = [];
    for (const [kind, frames] of [['block', 3], ['hit', 5], ['heavy', 8], ['break', 8]]) {
      const rate = 48000;
      const context = new OfflineAudioContext(1, rate / 4, rate);
      playCue(context, kind);
      const samples = (await context.startRendering()).getChannelData(0);
      const peak = samples.reduce((p, v) => Math.max(p, Math.abs(v)), 0);
      const onset = samples.findIndex(v => Math.abs(v) > .001);
      const end = samples.findLastIndex(v => Math.abs(v) > .001);
      result.push({ kind, frames, peak, onsetMs: onset * 1000 / rate, endMs: end * 1000 / rate });
    }
    return result;
  });
  for (const cue of renders) {
    expect(cue.peak, cue.kind).toBeGreaterThan(.01);
    expect(cue.peak, cue.kind).toBeLessThan(.1);
    expect(cue.onsetMs, cue.kind).toBeGreaterThanOrEqual(0);
    expect(cue.onsetMs, cue.kind).toBeLessThan(6);
    expect(cue.endMs, cue.kind).toBeLessThanOrEqual(cue.frames * 1000 / 60);
  }
});
