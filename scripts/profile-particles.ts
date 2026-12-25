// Use the same particle_demo fixture and profiler for both release builds.
import {readFileSync} from 'node:fs';
import {join} from 'node:path';
import {parseArgs} from 'node:util';
import {profileWeb} from './profile-web.ts';
import type {FrameSample} from '../cmd/kagura/performance.ts';

const {values} = parseArgs({options: {
  url: {type: 'string', default: 'http://localhost:8080/'},
  'baseline-url': {type: 'string'},
  'out-dir': {type: 'string', default: 'output/particle-profile'},
  counts: {type: 'string', default: '256,4096,16384'},
  samples: {type: 'string', default: '120'},
  reverse: {type: 'boolean', default: false},
}});
const counts = values.counts.split(',').map(Number);
if (!counts.every(n => Number.isInteger(n) && n >= 1 && n <= 65536)) {
  throw new RangeError('counts must be integers in 1..65536');
}
const builds = [['current', values.url]];
if (values['baseline-url']) builds.unshift(['baseline', values['baseline-url']]);
if (values.reverse) builds.reverse();
const results = [];
for (const particles of counts) {
  for (const [build, address] of builds) {
    const url = new URL(address);
    url.searchParams.set('particles', String(particles));
    const outDir = join(values['out-dir'], String(particles), build);
    const summary = await profileWeb({
      url: url.href, outDir, samples: Number(values.samples), profileMs: 500,
      viewport: {width: 640, height: 480}, metadata: {game: 'particle_demo', particles, build},
    });
    const frames: FrameSample[] = JSON.parse(readFileSync(join(outDir, 'samples.json'), 'utf8'));
    if (!frames.every(frame => frame.indexCount === particles * 6 && frame.drawCalls === Math.min(particles, 8))) {
      throw new Error(`Unexpected submitted workload for ${particles} particles (${build})`);
    }
    results.push({particles, build, drawCalls: frames[0].drawCalls,
      buildP95Ms: summary.timings.drawCallbackMs.p95, submitP95Ms: summary.timings.renderCommandsMs.p95,
      engineP95Ms: summary.frameLoad.engineCpu.p95Ms, intervalP95Ms: summary.frameLoad.interval.p95Ms,
      cpuOverBudget: summary.frameLoad.engineCpu.overBudget});
  }
}
console.table(results);
