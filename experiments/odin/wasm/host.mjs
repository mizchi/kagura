// node host.mjs <module.wasm> fingerprint|bench
//
// Prints the same lines as `../native` and `../moonbit` for the physics scenes.
import { readFile } from 'node:fs/promises';

const WARM_UP_MS = 200;
const SAMPLES = 7;
const SAMPLE_TIME_MS = 10;

const [file, command] = process.argv.slice(2);
const { instance } = await WebAssembly.instantiate(await readFile(file), {
  kagura_host: { sin: Math.sin, cos: Math.cos },
  // What Odin's runtime asks for: panic messages, and a seed for `core:math/rand`.
  odin_env: {
    write: (_fd, pointer, length) => process.stderr.write(text(pointer, length)),
    rand_bytes: (pointer, length) =>
      crypto.getRandomValues(new Uint8Array(wasm.memory.buffer, pointer, Number(length))),
  },
});
const wasm = instance.exports;
wasm._start?.();

function text(pointer, length) {
  return new TextDecoder().decode(new Uint8Array(wasm.memory.buffer, pointer, Number(length)));
}

function* scenes(bench) {
  for (let index = 0; index < wasm.scene_count(bench); index++) {
    wasm.load_scene(bench, index);
    yield text(wasm.scene_name(), wasm.scene_name_length());
  }
}

if (command === 'fingerprint') {
  for (const name of scenes(false)) {
    for (let frame = 1; frame <= wasm.scene_frames(); frame++) {
      wasm.advance();
      if (frame % 30 === 0) {
        const hash = BigInt.asUintN(64, wasm.state_hash()).toString(16).padStart(16, '0');
        console.log(`${name} frame=${frame} contacts=${wasm.contact_count()} asleep=${wasm.sleeping_count()} ${hash}`);
      }
    }
  }
} else if (command === 'bench') {
  const run = iterations => {
    const began = performance.now();
    wasm.reset_and_step(iterations);
    return performance.now() - began;
  };
  for (const name of scenes(true)) {
    for (let frame = 0; frame < wasm.scene_frames(); frame++) wasm.advance();
    wasm.capture();
    for (let warm = 0; warm < WARM_UP_MS;) warm += run(1);
    let iterations = 1;
    for (let took; (took = run(iterations)) < SAMPLE_TIME_MS;)
      iterations = Math.max(iterations * 2, Math.floor(iterations * SAMPLE_TIME_MS / Math.max(took, 0.001)));
    const samples = Array.from({ length: SAMPLES }, () => run(iterations) * 1000 / iterations);
    samples.sort((a, b) => a - b);
    console.log(`${name} ${samples[SAMPLES >> 1].toFixed(4)}`);
  }
} else {
  console.error('usage: node host.mjs <module.wasm> fingerprint|bench');
  process.exit(2);
}
