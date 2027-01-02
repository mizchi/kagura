import type { createKagura } from '../wasm.mjs';
import type { createWebGPU } from './webgpu.ts';
import atlas from './forest.svg?url';

type Game = ReturnType<ReturnType<typeof createKagura>['survivor']>;
const upgrades = ['連射速度', '弾の威力', '衛星追加', '高速衛星', '衝撃波の範囲', '衝撃波の威力', 'HP 回復', '移動速度'];

export async function mountSurvivor(game: Game, gpu: Awaited<ReturnType<typeof createWebGPU>>,
  canvas: HTMLCanvasElement, width: number, height: number, signal: AbortSignal) {
  const image = new Image();
  image.src = atlas;
  await image.decode();
  const source = document.createElement('canvas');
  source.width = image.naturalWidth;
  source.height = image.naturalHeight;
  const context = source.getContext('2d')!;
  context.drawImage(image, 0, 0);
  gpu.upload(1, source.width, source.height, context.getImageData(0, 0, source.width, source.height).data);
  gpu.renderTarget(2, width * 2, height * 2);

  const hud = document.querySelector<HTMLElement>('#hud')!;
  const info = document.querySelector<HTMLElement>('#info')!;
  const title = document.querySelector<HTMLElement>('#title')!;
  const prompt = document.querySelector<HTMLElement>('#prompt')!;
  const start = document.querySelector<HTMLButtonElement>('#start')!;
  const choices = [...document.querySelectorAll<HTMLButtonElement>('#choices button')];
  const hp = document.querySelector<HTMLProgressElement>('#hp')!;
  const xp = document.querySelector<HTMLProgressElement>('#xp')!;
  const level = document.querySelector<HTMLElement>('#level')!;
  const score = document.querySelector<HTMLElement>('#score')!;
  const time = document.querySelector<HTMLElement>('#time')!;
  const keys = new Set<string>();
  let phase = '', pointer: number | undefined;
  let drag: [number, number] | undefined;

  function move() {
    const down = (arrow: string, key: string) => Number(keys.has('Arrow' + arrow) || keys.has('Key' + key));
    const dx = down('Right', 'D') - down('Left', 'A');
    const dy = down('Down', 'S') - down('Up', 'W');
    if (drag && Math.hypot(...drag) > 5) game.move(...drag);
    else game.move(dx, dy);
  }
  const origin = [0, 0];
  function release() {
    drag = pointer = undefined;
    move();
  }
  canvas.addEventListener('pointerdown', e => {
    if (phase !== 'playing' || pointer !== undefined || e.button !== 0) return;
    pointer = e.pointerId;
    canvas.setPointerCapture(pointer);
    origin[0] = e.clientX;
    origin[1] = e.clientY;
  }, { signal });
  canvas.addEventListener('pointermove', e => {
    if (pointer !== e.pointerId) return;
    drag = [e.clientX - origin[0], e.clientY - origin[1]];
    move();
  }, { signal });
  canvas.addEventListener('lostpointercapture', e => {
    if (pointer === e.pointerId) release();
  }, { signal });
  window.addEventListener('blur', () => { keys.clear(); release(); }, { signal });
  window.addEventListener('keydown', e => {
    if (e.metaKey || e.altKey || e.ctrlKey) return;
    if (/^(Arrow(Up|Down|Left|Right)|Key[WASD])$/.test(e.code)) {
      e.preventDefault();
      keys.add(e.code);
      move();
    } else if (!e.repeat && phase === 'upgrade' && /^Digit[123]$/.test(e.code)) {
      game.press(Number(e.code.at(-1)));
    } else if (!e.repeat && (phase === 'title' || phase === 'over') &&
               (e.code === 'Enter' || e.code === 'Space') && !(e.target instanceof HTMLButtonElement)) {
      e.preventDefault();
      game.press();
    }
  }, { signal });
  window.addEventListener('keyup', e => { if (keys.delete(e.code)) move(); }, { signal });
  start.addEventListener('click', () => game.press(), { signal });
  choices.forEach((el, i) => el.addEventListener('click', () => game.press(i + 1), { signal }));
  return {
    reset() {
      keys.clear();
      release();
      game.reset();
    },
    draw(alpha: number) {
      const s = game.read();
      if (phase === s.phase && phase !== 'playing') return false;
      gpu.sprites(game.drawList(s.phase === 'playing' ? alpha : 1));
      const seconds = Math.floor(s.tick / 60);
      const clock = Math.floor(seconds / 60) + ':' + String(seconds % 60).padStart(2, '0');
      if (phase !== s.phase) {
        phase = s.phase;
        hud.hidden = phase !== 'playing';
        info.hidden = phase === 'playing';
        start.hidden = phase === 'upgrade';
        title.textContent = phase === 'over' ? 'Game over' : phase === 'upgrade' ? 'Level ' + s.level : 'Survivor';
        prompt.textContent = phase === 'over' ? clock + ' ／ ' + s.score + ' 点' :
          phase === 'upgrade' ? '強化をひとつ選択' : '敵をかわして、緑の宝石を集めよう';
        start.textContent = phase === 'over' ? 'もう一度' : 'スタート';
        choices.forEach((el, i) => {
          el.hidden = phase !== 'upgrade';
          if (!el.hidden) el.textContent = (i + 1) + '　' + upgrades[s.choices[i]];
        });
      }
      if (phase !== 'playing') return false;
      hp.value = s.hp;
      xp.max = s.next;
      xp.value = s.xp;
      level.textContent = 'Lv.' + s.level;
      score.textContent = s.score + ' 点';
      if (time.textContent !== clock) time.textContent = clock;
      return true;
    },
  };
}
