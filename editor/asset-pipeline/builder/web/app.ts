import { type Effect, createCompiler, paint, presetJSON, projectJSON, recipeJSON, variation } from "kagura-fx-builder";

const names = { Slash: "斬撃", Rays: "火花", Ring: "衝撃波", Cloud: "煙", Bolt: "稲妻", Star: "閃光", Seal: "魔法陣" };
const hex = (color: number) => "#" + color.toString(16).padStart(6, "0");
const sliders = [
  ["start", "遅延", 0, 24, "f"], ["frames", "長さ", 1, 32, "f"],
  ["x", "位置 X", -48, 48, "px"], ["y", "位置 Y", -48, 48, "px"],
  ["angle", "角度", -180, 180, "°"], ["scale", "大きさ", 10, 160, "%"],
  ["weight", "太さ", 10, 220, "%"],
] as const;

type SliderKey = typeof sliders[number][0];
type Cell = { kind: keyof typeof names; color: number } & Record<SliderKey, number>;
type Project = { format: string; fps: number; seed: number; layers: Cell[] };
type LoadOptions = { layer?: number; position?: number; record?: boolean; refresh?: boolean };

function $(id: "preview"): HTMLCanvasElement;
function $(id: "counter"): HTMLOutputElement;
function $(id: "kind"): HTMLSelectElement;
function $(id: "onion" | "scrub" | "color" | "file" | "fps" | "seed" | SliderKey): HTMLInputElement;
function $(id: "remove" | "front" | "rear" | "add" | "duplicate" | "undo"): HTMLButtonElement;
function $(id: string): HTMLElement;
function $(id: string) { return document.getElementById(id)!; }

const openEffect = createCompiler();
const history: ReturnType<typeof snapshot>[] = [];
const size = $("preview").width;
const columns = 8;
const sheet = canvas();
const ready = new Set<number>();
let effect: Effect, project: Project, selected: number, duration: number, frame = 4;
let playing = false, epoch: number, animation: number;
let gesture: HTMLInputElement | null = null;
const snapshot = () => ({ raw: projectJSON(effect), selected, frame });

function message(text: string) {
  const alert = document.querySelector<HTMLElement>('[role="alert"]')!;
  alert.textContent = text;
  alert.hidden = !text;
}

function canvas() {
  const el = document.createElement("canvas");
  el.width = el.height = size;
  return el;
}

function draw(ctx: CanvasRenderingContext2D, source: Effect, index: number, tint?: string) {
  let last: number | undefined;
  paint(source, index, (x, y, w, color, alpha) => {
    if (color !== last) ctx.fillStyle = tint || hex(color);
    last = color;
    ctx.globalAlpha = tint ? alpha * 0.26 : alpha;
    ctx.fillRect(x, y, w, 1);
  });
  ctx.globalAlpha = 1;
}

// One composite per visited frame for the current document. The strip and
// preview read from the same sheet we export, with guide layers kept separate.
function composite(index: number, target?: CanvasRenderingContext2D) {
  const x = size * (index % columns);
  const y = size * Math.floor(index / columns);
  if (!ready.has(index)) {
    const ctx = sheet.getContext("2d")!;
    ctx.setTransform(1, 0, 0, 1, x, y);
    draw(ctx, effect, index);
    ready.add(index);
  }
  target?.drawImage(sheet, x, y, size, size, 0, 0, size, size);
}

function showFrame(index: number) {
  frame = Math.max(0, Math.min(duration - 1, index));
  const ctx = $("preview").getContext("2d")!;
  ctx.clearRect(0, 0, size, size);
  if (!playing && $("onion").checked) {
    draw(ctx, effect, frame - 1, "#ff596e");
    draw(ctx, effect, frame + 1, "#4ef6bf");
  }
  composite(frame, ctx);
  $("scrub").valueAsNumber = frame;
  $("counter").value = `${frame + 1} / ${duration}`;
  $("layers").style.setProperty("--playhead", (frame + 0.5) / duration * 100 + "%");
  for (const tile of $("strip").querySelectorAll("button")) {
    tile.setAttribute("aria-pressed", String(Number(tile.value) === frame));
  }
}

function seek(index: number) {
  playing = false;
  cancelAnimationFrame(animation);
  $("play").textContent = "▶︎ 再生";
  showFrame(index);
}

function tick(now: number) {
  if (!playing) return;
  const next = Math.floor(Math.max(0, now - epoch) * project.fps / 1000) % duration;
  if (next !== frame) showFrame(next);
  animation = requestAnimationFrame(tick);
}

$("play").onclick = () => {
  if (playing) return seek(frame);
  playing = true;
  $("play").textContent = "Ⅱ 停止";
  epoch = performance.now() - frame * 1000 / project.fps;
  showFrame(frame);
  animation = requestAnimationFrame(tick);
};
$("scrub").oninput = () => seek($("scrub").valueAsNumber);
$("back").onclick = () => seek((frame + duration - 1) % duration);
$("next").onclick = () => seek((frame + 1) % duration);
$("onion").onchange = () => seek(frame);
document.addEventListener("keydown", e => {
  if (e.target !== document.body) return;
  const button = { Space: "play", ArrowLeft: "back", ArrowRight: "next" }[e.code];
  if (button) {
    e.preventDefault();
    $(button).click();
  }
});
for (const swatch of document.querySelectorAll<HTMLButtonElement>(".swatches button")) {
  swatch.onclick = () => {
    $("stage").dataset.bg = swatch.dataset.bg;
    for (const b of swatch.parentElement!.children) b.setAttribute("aria-pressed", String(swatch === b));
  };
}

function contactStrip() {
  const n = Math.min(duration, 8);
  $("strip").replaceChildren();
  for (let i = 0; i < n; i++) {
    const index = Math.round(i * (duration - 1) / Math.max(1, n - 1));
    const tile = document.createElement("button");
    const image = canvas();
    composite(index, image.getContext("2d")!);
    const number = document.createElement("span");
    number.textContent = String(index + 1);
    tile.append(image, number);
    tile.value = String(index);
    tile.setAttribute("aria-label", `${index + 1}コマ目`);
    tile.onclick = () => seek(index);
    $("strip").append(tile);
  }
}

function inspect() {
  const layers = project.layers;
  const cell = layers[selected];
  $("layers").replaceChildren();
  $("count").textContent = `${layers.length} / 8`;
  for (let i = layers.length - 1; i >= 0; i--) {
    const layer = layers[i];
    const row = document.createElement("button");
    row.setAttribute("aria-pressed", String(selected === i));
    row.style.setProperty("--ink", hex(layer.color));
    row.style.setProperty("--from", layer.start / duration * 100 + "%");
    row.style.setProperty("--length", layer.frames / duration * 100 + "%");
    const track = document.createElement("span");
    track.className = "track";
    row.append(document.createElement("i"), names[layer.kind], track);
    row.onclick = () => { selected = i; inspect(); };
    $("layers").append(row);
  }
  $("remove").disabled = layers.length === 1;
  $("front").disabled = selected === layers.length - 1;
  $("rear").disabled = selected === 0;
  $("add").disabled = $("duplicate").disabled = layers.length === 8;
  $("kind").value = cell.kind;
  $("hex").textContent = $("color").value = hex(cell.color);
  for (const [key, , , , unit] of sliders) {
    $(key).valueAsNumber = cell[key];
    $(key).nextElementSibling!.textContent = cell[key] + unit;
  }
}

function timeline(layers: Cell[]) {
  const first = Math.min(...layers.map(c => c.start));
  const end = Math.max(...layers.map(c => c.start + c.frames));
  const poster = first + Math.min(4, Math.floor((end - first) / 4));
  const visible = layers.some(c => c.start <= poster && poster < c.start + c.frames);
  return { end, poster: visible ? poster : first };
}

function load(raw: string, { layer, position, record = true, refresh = false }: LoadOptions = {}) {
  const error = openEffect(raw, compiled => {
    if (effect && record) {
      history.push(snapshot());
      if (history.length > 40) history.shift();
    }
    const oldFps = project?.fps;
    const oldDuration = duration;
    effect = compiled;
    const canonical = projectJSON(effect);
    project = JSON.parse(canonical);
    selected = layer ?? project.layers.length - 1;
    const { end, poster } = timeline(project.layers);
    duration = end;
    ready.clear();
    sheet.width = size * Math.min(duration, columns);
    sheet.height = size * Math.ceil(duration / columns);
    $("scrub").max = String(duration - 1);
    $("fps").valueAsNumber = project.fps;
    $("seed").valueAsNumber = project.seed;
    $("undo").disabled = !history.length;
    inspect();
    contactStrip();
    showFrame(position ?? poster);
    if (playing && (position == null || oldFps !== project.fps || oldDuration !== duration)) {
      epoch = performance.now() - frame * 1000 / project.fps;
    }
    for (const tile of document.querySelectorAll<HTMLButtonElement>(".tiles button")) {
      tile.setAttribute("aria-pressed", String(tile.value === canonical));
    }
    if (refresh) variants();
  });
  message(error && "編集データを読み込めませんでした。 " + error);
}

function edit(update: (cell: Cell, layers: Cell[], doc: Project) => void, layer = selected, record = true) {
  const next = structuredClone(project);
  update(next.layers[selected], next.layers, next);
  load(JSON.stringify(next), { layer, position: frame, record });
}

$("undo").onclick = () => {
  const { raw, selected, frame } = history.pop()!;
  load(raw, { layer: selected, position: frame, record: false });
};
$("add").onclick = () => edit((_, layers) => layers.push({
  kind: "Rays", color: 0xffd58f, start: 0, frames: 16, x: 0, y: 0, angle: 0, scale: 100, weight: 100,
}), project.layers.length);
$("duplicate").onclick = () => edit((cell, layers) => layers.splice(selected + 1, 0, cell), selected + 1);
$("remove").onclick = () => edit((_, layers) => layers.splice(selected, 1), Math.max(0, selected - 1));
function move(to: number) {
  edit((cell, layers) => {
    layers.splice(selected, 1);
    layers.splice(to, 0, cell);
  }, to);
}
$("front").onclick = () => move(selected + 1);
$("rear").onclick = () => move(selected - 1);
for (const [kind, name] of Object.entries(names)) $("kind").add(new Option(name, kind));
$("kind").onchange = () => edit(c => { c.kind = $("kind").value as Cell["kind"]; });
for (const key of ["seed", "fps"] as const) {
  const input = $(key);
  input.onchange = () => {
    if (!input.value || !input.checkValidity()) {
      input.valueAsNumber = project[key];
      return;
    }
    edit((_, layers, doc) => { doc[key] = input.valueAsNumber; });
  };
}

// One undo point per drag, even when the browser emits many input events.
function liveInput(key: SliderKey | "color", input: HTMLInputElement, value: () => number) {
  input.oninput = () => {
    edit(c => { c[key] = value(); }, selected, gesture !== input);
    gesture = input;
  };
  input.onchange = input.onblur = () => { gesture = null; };
}
liveInput("color", $("color"), () => parseInt($("color").value.slice(1), 16));
for (const [key, name, min, max] of sliders) {
  const label = document.createElement("label");
  const input = Object.assign(document.createElement("input"), { id: key, type: "range", min: String(min), max: String(max) });
  input.setAttribute("aria-label", name);
  liveInput(key, input, () => input.valueAsNumber);
  label.append(name, input, document.createElement("output"));
  $("sliders").append(label);
}

function choice(container: HTMLElement, raw: string, name?: string) {
  const tile = document.createElement("button");
  const image = canvas();
  createCompiler()(raw, preview => {
    const layers = JSON.parse(projectJSON(preview)).layers;
    draw(image.getContext("2d")!, preview, timeline(layers).poster);
  });
  tile.value = raw;
  tile.append(image);
  if (name) tile.append(name);
  else tile.setAttribute("aria-label", `別案 ${container.childElementCount + 1}`);
  tile.onclick = () => load(raw, { refresh: !!name });
  container.append(tile);
}

function variants() {
  const raw = projectJSON(effect);
  $("variations").replaceChildren();
  for (let i = 0; i < 4; i++) {
    choice($("variations"), variation(raw, Math.floor(Math.random() * 1000000)));
  }
}
$("vary").onclick = variants;

function download(name: string, blob: Blob) {
  const link = document.createElement("a");
  link.download = name;
  link.href = URL.createObjectURL(blob);
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 1000);
}
$("save").onclick = () => download("effect.fx.json", new Blob([JSON.stringify(project, null, 2)], { type: "application/json" }));
$("recipe").onclick = () => download("recipe.json", new Blob([recipeJSON(effect)], { type: "application/json" }));
$("sheet").onclick = () => {
  const filename = `effect-${duration}f-${project.fps}fps.png`;
  for (let i = 0; i < duration; i++) composite(i);
  sheet.toBlob(blob => {
    if (blob) download(filename, blob);
    else message("PNG を書き出せませんでした。");
  });
};
$("open").onclick = () => $("file").click();
$("file").onchange = async () => {
  const file = $("file").files?.[0];
  if (!file) return;
  $("file").value = "";
  load(await file.text(), { refresh: true });
};

["交差斬り", "爆発", "雷撃", "魔法陣", "きらめき", "煙"].forEach((name, i) => choice($("presets"), presetJSON(i), name));
load(presetJSON(0), { refresh: true });
