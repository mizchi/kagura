/** Drive a playkit game in a Playwright page with the lines `script.mbt` reads. */

const LOGICAL = { width: 960, height: 540 };
const STEP_MS = 1000 / 60;
// Long enough for the game to sample a pointer or key edge.
const EDGE_MS = 60;
const KEYS = {
  up: "ArrowUp", down: "ArrowDown", left: "ArrowLeft", right: "ArrowRight",
  enter: "Enter", escape: "Escape", space: "Space", tab: "Tab", backspace: "Backspace",
};

/** @param {import("@playwright/test").Page} page */
export async function waitForGame(page) {
  await page.waitForFunction(() => globalThis.playkit?.spots().length > 0, null, { timeout: 30_000 });
}

/** Play `script`; throws at the first line that names nothing the player could use. */
export async function playInPage(page, script) {
  await waitForGame(page);
  const canvas = page.locator("#app");
  async function move(x, y) {
    const box = await canvas.boundingBox();
    await page.mouse.move(
      box.x + (x / LOGICAL.width) * box.width,
      box.y + (y / LOGICAL.height) * box.height,
    );
    await page.waitForTimeout(EDGE_MS);
  }
  async function spot(id, line) {
    const found = await page.evaluate(
      (wanted) => globalThis.playkit.spots().find((entry) => entry.id === wanted),
      id,
    );
    if (found == null) throw new Error(`${line}: no spot ${id}`);
    if (!found.enabled) throw new Error(`${line}: ${id} is disabled`);
    return [found.x + found.w / 2, found.y + found.h / 2];
  }
  async function press(x, y) {
    await move(x, y);
    await page.mouse.down();
    await page.waitForTimeout(EDGE_MS);
    await page.mouse.up();
    await page.waitForTimeout(EDGE_MS);
  }
  for (const line of script) {
    const [verb, ...rest] = line.split(/\s+/);
    switch (verb) {
      case "click": await press(...(await spot(rest[0], line))); break;
      case "at": await press(Number(rest[0]), Number(rest[1])); break;
      case "hover": await move(...(await spot(rest[0], line))); break;
      case "drag":
        await move(...(await spot(rest[0], line)));
        await page.mouse.down();
        await page.waitForTimeout(EDGE_MS);
        await move(...(await spot(rest[1], line)));
        await page.mouse.up();
        await page.waitForTimeout(EDGE_MS);
        break;
      case "key":
      case "hold":
        await page.keyboard.press(KEYS[rest[0]] ?? rest[0], {
          delay: Math.max(EDGE_MS, Number(rest[1] ?? 1) * STEP_MS),
        });
        await page.waitForTimeout(EDGE_MS);
        break;
      case "wait": await page.waitForTimeout(Number(rest[0]) * STEP_MS); break;
      default: throw new Error(`cannot read: ${line}`);
    }
  }
}

/**
 * The canvas as WebGPU drew it. A canvas screenshot is transparent on Linux, so
 * this takes the bytes of the renderer's own readback.
 */
export async function readGameFrame(page, { type = "image/png", quality } = {}) {
  const data = await page.evaluate(
    async ({ type, quality }) => {
      const original = GPUBuffer.prototype.getMappedRange;
      let pixels = null;
      GPUBuffer.prototype.getMappedRange = function (...range) {
        const mapped = original.apply(this, range);
        if (this.usage & GPUBufferUsage.MAP_READ && mapped.byteLength > 65536) pixels = mapped.slice(0);
        return mapped;
      };
      globalThis.__kaguraVrtReadbackEnabled = true;
      const latest = () => globalThis.__kaguraGfx.lastReadbackSummary();
      const before = latest()?.id ?? 0;
      for (let i = 0; i < 100 && (latest()?.id ?? 0) <= before; i++) {
        await new Promise((done) => setTimeout(done, 50));
      }
      globalThis.__kaguraVrtReadbackEnabled = false;
      GPUBuffer.prototype.getMappedRange = original;
      const summary = latest();
      if (pixels == null || (summary?.id ?? 0) <= before) return null;
      const { width, height, format } = summary;
      const source = new Uint8Array(pixels);
      const stride = source.length / height;
      const [red, blue] = format.startsWith("bgra") ? [2, 0] : [0, 2];
      const image = new ImageData(width, height);
      for (let y = 0; y < height; y++) {
        for (let x = 0; x < width; x++) {
          const from = y * stride + x * 4;
          const to = (y * width + x) * 4;
          image.data[to] = source[from + red];
          image.data[to + 1] = source[from + 1];
          image.data[to + 2] = source[from + blue];
          image.data[to + 3] = 255;
        }
      }
      const copy = document.createElement("canvas");
      copy.width = width;
      copy.height = height;
      copy.getContext("2d").putImageData(image, 0, 0);
      return copy.toDataURL(type, quality).split(",")[1];
    },
    { type, quality },
  );
  if (data == null) throw new Error("the renderer returned no pixels");
  return Buffer.from(data, "base64");
}
