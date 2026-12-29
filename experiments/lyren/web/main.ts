/// <reference types="vite/client" />
import { createKagura } from '../wasm.mjs';
import { runWorld } from '../poll.mjs';
import { createWebGPU } from './webgpu.ts';
import material from './glass.wgsl?raw';

const portrait = matchMedia('(max-width: 650px) and (orientation: portrait)').matches;
const [width, height] = portrait ? [10, 15] : [18, 10];
const panel = document.querySelector('main')!;
const canvas = document.querySelector('canvas')!;
const controls = document.querySelector('fieldset')!;
const pause = document.querySelector<HTMLButtonElement>('#pause')!;
const reset = document.querySelector<HTMLButtonElement>('#reset')!;
const modes = document.querySelectorAll<HTMLButtonElement>('[data-gravity]');
const backend = document.querySelector('#backend')!;
const fps = document.querySelector('#fps')!;
const ring = document.querySelector<HTMLElement>('#ring')!;
const message = document.querySelector<HTMLElement>('#message')!;

type Core = ReturnType<typeof createKagura>;
function playground(core: Core) {
  const shapes = core.wasm;
  const rng = core.rng(42);
  const cx = width / 2, cy = height / 2;
  const bodies = [
    shapes.static_box(cx, -0.5, cx + 1, 0.5), shapes.static_box(cx, height + 0.5, cx + 1, 0.5),
    shapes.static_box(-0.5, cy, 0.5, cy + 1), shapes.static_box(width + 0.5, cy, 0.5, cy + 1),
  ];
  const pins = [[cx / 2, cy], [cx, cy / 2], [cx, cy * 1.5], [cx * 1.5, cy]];
  for (const [x, y] of pins) bodies.push(shapes.static_circle(x, y, 0.52));
  const first = bodies.length;
  const columns = Math.round(width / 1.75), rows = Math.round(height / 1.75);
  for (let j = 0; j < rows; j++) {
    for (let i = 0; i < columns; i++) {
      const x = (i + 0.5) * width / columns + rng.between(-0.2, 0.2);
      const y = (j + 0.5) * height / rows + rng.between(-0.2, 0.2);
      const radius = rng.between(0.23, 0.6);
      if (pins.some(([px, py]) => Math.hypot(x - px, y - py) < radius + 0.54)) continue;
      bodies.push(shapes.circle(x, y, rng.between(-3, 3), rng.between(-3, 3), radius, 1, 0.04, 0));
    }
  }
  const world = core.world2d(bodies, { gravity: [0, 0], hertz: 60, velocityIterations: 3 });
  const colors = [0xff6248, 0x48dfcf, 0xffc43b, 0x8e82ff, 0xff72b7, 0x5eb5ff];
  for (let i = 0; i < bodies.length; i++) {
    world.setRestitution(i, 0.96);
    if (i < 4) world.setPaint(i, 0x141931);
    else if (i < first) world.setPaint(i, 0xb1c4ff, 2);
    else world.setPaint(i, colors[i % colors.length], 1);
  }
  return world;
}

async function start() {
  if (portrait) panel.classList.add('portrait');
  const response = await fetch(new URL('../../../output/lyren/kagura.wasm', import.meta.url));
  if (!response.ok) throw new Error('kagura.wasm HTTP ' + response.status);
  const core = createKagura(await response.arrayBuffer());
  const renderer = await createWebGPU('#game', width, height, { material, onError: fail });
  const backdrop = new Float64Array([width / 2, height / 2, width / 2, height / 2, 0, 0, 0x0d1023, 3]);
  let world = playground(core);
  let paused: PromiseWithResolvers<void> | undefined;
  let clock = new AbortController();
  const lifetime = new AbortController();
  const { signal } = lifetime;

  function stop() {
    lifetime.abort();
    clock.abort();
    paused?.resolve();
    renderer.dispose();
  }

  function fail(error: Error) {
    if (signal.aborted) return;
    stop();
    showError(error);
  }

  function play() {
    const session = clock.signal;
    let last = 0, measured = 0, frames = 0;
    runWorld(world, {
      signal: session,
      async nextFrame({ alpha }) {
        renderer.draw(backdrop, world.drawList(alpha));
        const now = await new Promise<number>(requestAnimationFrame);
        if (session.aborted) return null;
        // Keep the last image on screen without submitting idle GPU work.
        if (paused) {
          await paused.promise;
          last = measured = frames = 0;
          return session.aborted ? null : 0;
        }
        if (!measured) measured = now;
        frames++;
        if (now - measured >= 500) {
          fps.textContent = Math.round(frames * 1000 / (now - measured)) + ' FPS';
          frames = 0;
          measured = now;
        }
        const elapsed = !last ? 0 : now - last;
        last = now;
        return elapsed;
      },
    }).catch((error: Error) => { if (!session.aborted) fail(error); });
  }

  function setPaused(value: boolean) {
    if (value) {
      paused ??= Promise.withResolvers<void>();
      fps.textContent = '— FPS';
    } else {
      paused?.resolve();
      paused = undefined;
    }
    panel.dataset.state = value ? 'paused' : 'running';
    const label = value ? '再生' : '一時停止';
    pause.setAttribute('aria-label', label);
    pause.title = label + ' (Space)';
  }

  function gravity(value: number) {
    world.setGravity(0, value);
    for (const mode of modes) mode.setAttribute('aria-pressed', String(Number(mode.dataset.gravity) === value));
  }

  function restart() {
    clock.abort();
    clock = new AbortController();
    world = playground(core);
    gravity(0);
    setPaused(false);
    play();
  }

  function burst(x: number, y: number) {
    world.burst(x, y, 5, 13);
    setPaused(false);
    ring.style.left = x / width * 100 + '%';
    ring.style.top = (1 - y / height) * 100 + '%';
    ring.animate([{ transform: 'scale(0.08)', opacity: 0.9 }, { transform: 'scale(1.5)', opacity: 0 }],
      { duration: 350, easing: 'ease-out' });
  }

  for (const mode of modes) mode.addEventListener('click', () => gravity(Number(mode.dataset.gravity)), { signal });
  canvas.addEventListener('pointerdown', event => {
    if (event.button === 0) burst(...renderer.point(event.clientX, event.clientY));
  }, { signal });
  pause.addEventListener('click', () => setPaused(!paused), { signal });
  reset.addEventListener('click', restart, { signal });
  window.addEventListener('keydown', event => {
    if (event.repeat || event.altKey || event.ctrlKey || event.metaKey) return;
    if (event.code === 'KeyR') restart();
    if (event.target instanceof HTMLButtonElement) return;
    if (event.code === 'Enter') burst(width / 2, height / 2);
    if (event.code === 'Space') {
      event.preventDefault();
      setPaused(!paused);
    }
  }, { signal });
  window.addEventListener('pagehide', event => { if (!event.persisted) stop(); }, { signal });
  controls.disabled = false;
  backend.textContent = 'WebGPU';
  setPaused(false);
  play();
}

function showError(error: Error) {
  controls.disabled = true;
  panel.dataset.state = 'error';
  backend.textContent = '停止';
  message.hidden = false;
  message.textContent = error.message;
}
start().catch(showError);
